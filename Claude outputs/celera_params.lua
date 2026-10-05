--[[
   CELERA camera parameters for ArduPilot (Copter 4.6.x)

   This script does not talk to the camera. Its only job is to declare two
   vehicle parameters and keep them within their valid range:

      CELERA_MODE      image mode      valid values: 0 or 2
      CELERA_POL       polarization    valid values: 0 .. 13
      CELERA_TRIGGER   photos asked   incremented by QGC, one photo per step
      CELERA_SHOTS     photos taken   incremented by the Pi after each capture
      CELERA_REC       record?        0/1, written by QGC
      CELERA_RECACK    recording?     0/1, written by the Pi

   Data flow:
      QGroundControl  --PARAM_SET-->  flight controller  <--PARAM_REQUEST_READ--  Raspberry Pi
                                      (values stored here)     --PARAM_VALUE-->

   QGC's Celera stream settings dropdowns (VideoStreamSourceSelector.qml) write
   these parameters; the Raspberry Pi reads them over MAVLink and drives the
   camera accordingly.

   CELERA_TRIGGER is a counter, not a flag. QGC's shutter button increments it
   and is its only writer; the Pi remembers the last value it saw and takes one
   photo per increment. Two quick presses are therefore two photos, and nothing
   has to be written back.

   CELERA_SHOTS is the acknowledgement, and it has exactly one writer too: the
   Pi increments it after each photo it actually took. QGC shows the pair as
   "taken / asked" next to the shutter, so the two counters drifting apart is
   visible to the operator. Nothing here writes it.

   CELERA_REC / CELERA_RECACK are the video recording pair. Recording is a
   state rather than an event, so these are plain flags and not counters: QGC
   asserts the state the operator wants and the Pi reports the state it is
   actually in. One writer each, same as the photo pair. Pressing Record twice
   is harmless because the request is idempotent.

   Both counters and both recording flags are reset to 0 at every boot, so they read as counts for the
   current flight and never approach the wrap limit. If the Pi is powered
   separately and stays up across an autopilot reboot it will see CELERA_TRIGGER
   go backwards; it treats any decrease as a resync, not as a capture, so the
   reset cannot fire a stray photo. Do not remove that guard - it lives in the
   Pi-side listener, not here.

   Install:
      1. Set SCR_ENABLE = 1 and reboot the autopilot.
      2. Copy this file to APM/scripts/celera_params.lua on the SD card.
      3. Reboot again. The parameters appear once the script has run;
         in QGC use Parameters -> Tools -> Refresh if they don't show up.

   Notes:
      * The script must run on every boot - the parameters only exist while it
        is loaded. Their *values* are held in the autopilot's persistent
        storage, so they survive a reboot.
      * Parameters created by Lua are stored as floats. The Pi should round
        the value it reads before using it as an integer.
      * PARAM_TABLE_KEY must be unique across every Lua script on the vehicle.
        If another script already uses 72, change it here.
--]]

-- ---------------------------------------------------------------------------
-- Configuration
-- ---------------------------------------------------------------------------

local PARAM_TABLE_KEY    = 72          -- unique key, 0..200, one per script
local PARAM_TABLE_PREFIX = "CELERA_"   -- full name = prefix .. param name (16 chars max)

local UPDATE_INTERVAL_MS = 2000        -- nothing local acts on these, so poll slowly

local MODE_VALID   = { [0] = true, [2] = true }
local MODE_DEFAULT = 0
local POL_MIN      = 0
local POL_MAX      = 13
local POL_DEFAULT  = 0

local MAV_SEVERITY_ERROR   = 3
local MAV_SEVERITY_WARNING = 4
local MAV_SEVERITY_INFO    = 6

-- ---------------------------------------------------------------------------
-- Parameter table
-- ---------------------------------------------------------------------------

assert(param:add_table(PARAM_TABLE_KEY, PARAM_TABLE_PREFIX, 6),
       "CELERA: could not add parameter table (key " .. PARAM_TABLE_KEY .. " already in use?)")

-- CELERA_MODE : Celera image mode. 0 or 2. Read by the companion computer.
assert(param:add_param(PARAM_TABLE_KEY, 1, "MODE", MODE_DEFAULT),
       "CELERA: could not add CELERA_MODE")

-- CELERA_POL : Celera polarization. 0 .. 13. Read by the companion computer.
assert(param:add_param(PARAM_TABLE_KEY, 2, "POL", POL_DEFAULT),
       "CELERA: could not add CELERA_POL")

-- CELERA_TRIGGER : photos asked for. QGC increments it; the companion computer
-- takes one photo per increment and never writes to it.
assert(param:add_param(PARAM_TABLE_KEY, 3, "TRIGGER", 0),
       "CELERA: could not add CELERA_TRIGGER")

-- CELERA_SHOTS : photos actually taken. The companion computer increments it
-- after each successful capture. Nothing else writes it.
assert(param:add_param(PARAM_TABLE_KEY, 4, "SHOTS", 0),
       "CELERA: could not add CELERA_SHOTS")

-- CELERA_REC : 1 = record, 0 = stop. Written by QGC only.
assert(param:add_param(PARAM_TABLE_KEY, 5, "REC", 0),
       "CELERA: could not add CELERA_REC")

-- CELERA_RECACK : 1 = the companion computer is recording. Written by it only.
assert(param:add_param(PARAM_TABLE_KEY, 6, "RECACK", 0),
       "CELERA: could not add CELERA_RECACK")

local CELERA_MODE    = Parameter()
local CELERA_POL     = Parameter()
local CELERA_TRIGGER = Parameter()
local CELERA_SHOTS   = Parameter()
local CELERA_REC     = Parameter()
local CELERA_RECACK  = Parameter()

assert(CELERA_MODE:init(PARAM_TABLE_PREFIX .. "MODE"),       "CELERA: could not bind CELERA_MODE")
assert(CELERA_POL:init(PARAM_TABLE_PREFIX .. "POL"),         "CELERA: could not bind CELERA_POL")
assert(CELERA_TRIGGER:init(PARAM_TABLE_PREFIX .. "TRIGGER"), "CELERA: could not bind CELERA_TRIGGER")
assert(CELERA_SHOTS:init(PARAM_TABLE_PREFIX .. "SHOTS"),     "CELERA: could not bind CELERA_SHOTS")
assert(CELERA_REC:init(PARAM_TABLE_PREFIX .. "REC"),         "CELERA: could not bind CELERA_REC")
assert(CELERA_RECACK:init(PARAM_TABLE_PREFIX .. "RECACK"),   "CELERA: could not bind CELERA_RECACK")

-- Start every flight from zero. Both counters must be reset together or the
-- "taken / asked" readout in QGC starts the flight already mismatched.
CELERA_TRIGGER:set_and_save(0)
CELERA_SHOTS:set_and_save(0)

-- Never come back from a reboot already recording.
CELERA_REC:set_and_save(0)
CELERA_RECACK:set_and_save(0)

-- ---------------------------------------------------------------------------
-- Validation loop
--
-- Rejects out-of-range writes so the Raspberry Pi never reads a value it
-- cannot map to a camera setting. Also announces changes on the GCS message
-- stream, which makes the QGC dropdown -> autopilot path easy to verify.
-- ---------------------------------------------------------------------------

local last_mode = nil
local last_pol  = nil
local last_trig = nil
local last_shot = nil
local last_rec  = nil

local function read_int(p)
   local v = p:get()
   if v == nil then
      return nil
   end
   return math.floor(v + 0.5)
end

local function update()
   -- CELERA_MODE ----------------------------------------------------------
   local mode = read_int(CELERA_MODE)
   if mode ~= nil and mode ~= last_mode then
      if MODE_VALID[mode] then
         last_mode = mode
         gcs:send_text(MAV_SEVERITY_INFO, string.format("CELERA_MODE = %d", mode))
      else
         local revert = last_mode or MODE_DEFAULT
         gcs:send_text(MAV_SEVERITY_WARNING,
                       string.format("CELERA: CELERA_MODE=%d invalid (0 or 2), reverting to %d",
                                     mode, revert))
         CELERA_MODE:set_and_save(revert)
      end
   end

   -- CELERA_POL -----------------------------------------------------------
   local pol = read_int(CELERA_POL)
   if pol ~= nil and pol ~= last_pol then
      if pol >= POL_MIN and pol <= POL_MAX then
         last_pol = pol
         gcs:send_text(MAV_SEVERITY_INFO, string.format("CELERA_POL = %d", pol))
      else
         local revert = last_pol or POL_DEFAULT
         gcs:send_text(MAV_SEVERITY_WARNING,
                       string.format("CELERA: CELERA_POL=%d out of range %d..%d, reverting to %d",
                                     pol, POL_MIN, POL_MAX, revert))
         CELERA_POL:set_and_save(revert)
      end
   end

   -- CELERA_TRIGGER -------------------------------------------------------
   -- Nothing to validate: both are counters owned by someone else, zeroed at
   -- boot above. Reported so the shutter -> autopilot -> Pi path is visible in
   -- the GCS messages without having to watch the QGC readout.
   local trig = read_int(CELERA_TRIGGER)
   if trig ~= nil and trig ~= last_trig then
      if last_trig ~= nil then
         gcs:send_text(MAV_SEVERITY_INFO, string.format("CELERA: photo %d requested", trig))
      end
      last_trig = trig
   end

   local shot = read_int(CELERA_SHOTS)
   if shot ~= nil and shot ~= last_shot then
      if last_shot ~= nil then
         gcs:send_text(MAV_SEVERITY_INFO, string.format("CELERA: photo %d taken", shot))
      end
      last_shot = shot
   end

   -- CELERA_REC / CELERA_RECACK -------------------------------------------
   -- Reported so the operator can see the recording state change in the GCS
   -- message stream. Nothing here writes either of them.
   local rec = read_int(CELERA_REC)
   if rec ~= nil and rec ~= last_rec then
      if last_rec ~= nil then
         gcs:send_text(MAV_SEVERITY_INFO,
                       rec == 1 and "CELERA: recording requested" or "CELERA: stop requested")
      end
      last_rec = rec
   end

   return update, UPDATE_INTERVAL_MS
end

-- Wrap in pcall so a runtime error reports to the GCS instead of silently
-- killing the script and taking the parameters with it.
local function protected_wrapper()
   local ok, err = pcall(update)
   if not ok then
      gcs:send_text(MAV_SEVERITY_ERROR, "CELERA: internal error: " .. tostring(err))
      return protected_wrapper, 1000
   end
   return protected_wrapper, UPDATE_INTERVAL_MS
end

gcs:send_text(MAV_SEVERITY_INFO, "CELERA: parameters ready (MODE, POL, TRIGGER, SHOTS, REC)")

return protected_wrapper()
