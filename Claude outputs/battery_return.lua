--[[
   battery_return.lua  -  DJI-style battery return for ArduCopter 4.6.x

   (Not related to ArduPilot's SmartRTL mode: this script decides WHEN to
   return; the return itself is a normal RTL.)

   Runs on the flight controller. Once a second it works out how much battery
   the copter needs to fly home and land from where it is now, and when the
   battery left only covers the trip home (+ reserve), it warns, counts down
   BRET_COUNTDOWN seconds and switches to RTL.

   It never lands the copter itself: landing on low / critical battery is left
   to ArduPilot's battery failsafes (BATT_FS_LOW_ACT / BATT_FS_CRT_ACT with the
   percentage, mAh or voltage thresholds). The script reads the percentage and
   mAh thresholds so it can plan around them (see "Reserve" below).

   It also streams its estimate to the ground station as NAMED_VALUE_FLOAT
   messages (BR_*), which the QGC battery / RTH bar displays, and writes it to
   the onboard flight log as BRET messages (see the end of this header).

   ---------------------------------------------------------------------------
   Smart batteries only
   ---------------------------------------------------------------------------
   The estimate starts from the battery's own state of charge, so the script
   only runs with a battery that measures it:
     BATT_MONITOR = 5 Solo, 7 SMBus-Generic, 13 SUI3, 14 SUI6, 15 NeoDesign,
                    16 Maxell, 19 Rotoye, or
                    8 DroneCAN when the battery sends BatteryInfoAux (remaining
                    capacity) and BATT_OPTIONS bit 0 (Ignore DroneCAN SoC) is off.
   Analog / ESC / plain power monitors count mAh from zero at boot and assume a
   full pack, which is wrong if a part-charged pack is plugged in. With those
   the script stays inactive: no estimate, no mode changes, no bar in QGC.
   It checks continuously, so a DroneCAN battery is picked up once it reports.

   ---------------------------------------------------------------------------
   How the estimate works
   ---------------------------------------------------------------------------
   ArduPilot's analog battery monitors don't estimate remaining flight time,
   so this script does:

     battery left   = BATT_CAPACITY - mAh used (as reported by the smart battery)
     current draw   = battery current, smoothed while flying (~20 s)
     return trip    = climb to RTL_ALT (or RTL_CLIMB_MIN above now) at WPNAV_SPEED_UP
                    + fly home at RTL_SPEED (or WPNAV_SPEED), slowed by the EKF
                      wind estimate when it is a headwind
                    + RTL_LOIT_TIME over home
                    + descend at LAND_SPEED_HIGH / WPNAV_SPEED_DN to LAND_ALT_LOW,
                      then LAND_SPEED to the ground
     energy         = time x current (x BRET_CLIMB_K when climbing, x0.85 descending)
                      x (1 + BRET_MARGIN %)
     "H" (return)   = reserve + energy for the return trip
     "red"          = battery level where ArduPilot's failsafe lands the copter
                      (see below), shown on the QGC bar; "Fly" time = time until then

   ---------------------------------------------------------------------------
   Reserve and the battery failsafes
   ---------------------------------------------------------------------------
   The script plans to arrive home with BRET_RESERVE % of BATT_CAPACITY left.
   If a battery failsafe whose action lands the copter where it is (Land,
   Brake or Land, Terminate) would trigger above that, the copter would land
   short of home on a long return. So the reserve is raised automatically to
   1 % above the highest such failsafe level:
     failsafe level = BATT_LOW_PCT / BATT_CRT_PCT (if present; compared as a
                      whole number rounded down, so 20 % triggers below 21 %)
                      or BATT_LOW_MAH / BATT_CRT_MAH, whichever is higher
   Failsafes that return home (RTL, SmartRTL, ...) don't raise it. Voltage
   thresholds can't be expressed in mAh and are not used. Without GPS every
   failsafe action counts as landing (ArduPilot falls back to LAND).
   The "red" level is that landing failsafe level, or the critical level if no
   failsafe lands; a low failsafe that doesn't land is shown as a tick.

   Without GPS (no home, or position lost) there is no return estimate: the
   script says once "No GPS, battery return can't estimate the way home" and
   only reports the failsafe level and flight time. ArduPilot's failsafe
   still lands the copter (an RTL failsafe falls back to LAND without GPS).

   The return path is assumed to be a straight line home. With SmartRTL or
   terrain-following RTL the real path can be longer: raise BRET_MARGIN.

   Messages (one per event, never repeated; QGC reads them aloud unless muted):
     "Return home in 1 minute"                       BRET_WARN_TIME before the return point
     "Low battery, returning home in 10 seconds..."  countdown starts
     "Low battery, returning home"                   switched to RTL
     "Return cancelled"                              pilot / GCS cancelled
     "Battery low, return home now"                  return point reached in warn-only mode
     "No GPS, battery return can't estimate the way home"   flying without a position

   ---------------------------------------------------------------------------
   Pilot authority
   ---------------------------------------------------------------------------
     * During the countdown, changing flight mode (RC switch or GCS) cancels the
       return. The script then won't trigger RTL again this flight, but it keeps
       warning.
     * After the script has switched to RTL, switching to any other mode also
       counts as a cancel.
     * Setting BRET_CANCEL to 1 (QGC's "Cancel" button) cancels the countdown,
       or an RTL the script started, and goes back to the previous mode.

   ArduPilot's battery failsafes do the landing, and keep working if this
   script stops or is disabled. Keep a conservative BATT_CRT_VOLT as well: a
   cold, aged or weak pack can collapse in voltage while still reporting charge.

   ---------------------------------------------------------------------------
   Install
   ---------------------------------------------------------------------------
     1. SCR_ENABLE = 1, reboot
     2. copy this file to APM/scripts/ on the SD card, reboot
     3. set BATT_CAPACITY, check the BRET_* parameters
     4. test in SITL first:  sim_vehicle.py -v ArduCopter --console --map
        (SITL battery: SIM_BATT_CAP_AH, wind: SIM_WIND_SPD / SIM_WIND_DIR)

   ---------------------------------------------------------------------------
   Telemetry sent once a second (NAMED_VALUE_FLOAT)
   ---------------------------------------------------------------------------
     BR_SEQ    counter, changes every message (lets the GCS detect the script)
     BR_ST     state, see STATE below
               (only BR_SEQ and BR_ST are sent while disabled or without a smart battery)
     BR_T      seconds until the return point is reached (-1 = no estimate)
     BR_FT     seconds until the "red" failsafe level is reached (-1 = none)
     BR_CAP    battery capacity, mAh (BATT_CAPACITY)
     BR_REM    mAh left
     BR_H      mAh needed to return and land, incl. reserve
     BR_R      "red": mAh left where ArduPilot's failsafe lands (or the critical level)
     BR_FS     mAh left where a low failsafe that doesn't land triggers (-1 = none)
     BR_CD     countdown seconds left (0 when not counting down)
     BR_S      seconds an RTL would take from here
     BR_HW     headwind on the way home, m/s (negative = tailwind)
     BR_I      smoothed current, A

   ---------------------------------------------------------------------------
   Flight log (BRET message, once a second, written while the script runs)
   ---------------------------------------------------------------------------
     St     state, see STATE below
     TRth   s until the return point (-1 = no estimate)       = BR_T
     TFly   s until the "red" failsafe level                  = BR_FT
     TRet   s an RTL would take from here                     = BR_S
     Cd     countdown s left                                  = BR_CD
     Cap    battery capacity                                  = BR_CAP
     Rem    battery left                                      = BR_REM
     H      needed to return and land, incl. reserve          = BR_H
     R      "red": where the failsafe lands (or critical)     = BR_R
     FS     low failsafe level that doesn't land (-1 = none)  = BR_FS
     HW     headwind on the way home, m/s                     = BR_HW
     Curr   smoothed current, A                               = BR_I
   Cap / Rem / H / R / FS are stored in mAh and tagged like ArduPilot's own BAT.CurrTot,
   so log viewers can show them in mAh or A.s. Mode changes made by the script
   appear in the MODE log with reason "Scripting", and its messages in MSG.
--]]

---@diagnostic disable: param-type-mismatch

local SCRIPT_NAME     = "Battery return"
local PARAM_TABLE_KEY = 73          -- unique per script (celera_params.lua uses 72)
local PARAM_PREFIX    = "BRET_"
local LOOP_MS         = 500
local TELEM_MS        = 1000
local DEBOUNCE_S      = 2.0         -- a trigger condition must hold this long
local MIN_FLYING_S    = 10.0        -- don't act in the first seconds after takeoff
local CURRENT_TAU_S   = 20.0        -- smoothing time constant for the current draw
local DESCENT_K       = 0.85        -- current factor while descending

local SEV_CRITICAL = 2
local SEV_WARNING  = 4
local SEV_INFO     = 6

-- ArduCopter mode numbers
local MODE_AUTO      = 3
local MODE_LOITER    = 5
local MODE_RTL       = 6
local MODE_LAND      = 9
local MODE_SMART_RTL = 21
local MODE_AUTO_RTL  = 27

local STATE = {
    DISABLED    = 0,    -- BRET_ENABLE = 0
    IDLE        = 1,    -- disarmed / on the ground
    NO_ESTIMATE = 2,    -- flying, but no estimate yet (no home, no current, learning)
    OK          = 3,
    WARN        = 4,    -- return point is less than BRET_WARN_TIME away
    COUNTDOWN   = 5,    -- about to switch to RTL
    RETURNING   = 6,    -- in RTL (started by this script or not)
    CANCELLED   = 7,    -- pilot cancelled the return, warnings only
    LANDING     = 8,    -- in LAND (pilot or ArduPilot failsafe)
    -- 9 was CRITICAL (the script no longer lands); kept free so the numbers stay stable
    NO_SMART_BATTERY = 10,  -- battery monitor doesn't report its own charge: inactive
    NO_POSITION = 11,   -- flying without GPS: no return estimate
}

-- ---------------------------------------------------------------------------
-- Parameters
-- ---------------------------------------------------------------------------
assert(param:add_table(PARAM_TABLE_KEY, PARAM_PREFIX, 9), SCRIPT_NAME .. ": could not add param table")

local function add_param(index, name, default)
    assert(param:add_param(PARAM_TABLE_KEY, index, name, default), SCRIPT_NAME .. ": could not add " .. PARAM_PREFIX .. name)
    return Parameter(PARAM_PREFIX .. name)
end

--[[
  // @Param: BRET_ENABLE
  // @DisplayName: Battery return enable
  // @Description: 0: off. 1: estimate and warn only. 2: estimate, warn, and switch to RTL automatically.
  // @Values: 0:Disabled,1:Warn only,2:Warn and act
  // @User: Standard
--]]
local BRET_ENABLE      = add_param(1, "ENABLE", 2)
--[[
  // @Param: BRET_RESERVE
  // @DisplayName: Battery return landing reserve
  // @Description: Battery that should be left after landing at home, as % of BATT_CAPACITY. Raised automatically to 1% above any battery failsafe level whose action lands the copter.
  // @Units: %
  // @Range: 0 50
  // @User: Standard
--]]
local BRET_RESERVE     = add_param(2, "RESERVE", 15)
--[[
  // @Param: BRET_MARGIN
  // @DisplayName: Battery return safety margin
  // @Description: Extra % added to the estimated energy for the return.
  // @Units: %
  // @Range: 0 100
  // @User: Standard
--]]
local BRET_MARGIN      = add_param(3, "MARGIN", 20)
--[[
  // @Param: BRET_COUNTDOWN
  // @DisplayName: Battery return countdown
  // @Description: Seconds of warning before switching to RTL. Changing mode during the countdown cancels the return. 0 = switch immediately.
  // @Units: s
  // @Range: 0 30
  // @User: Standard
--]]
local BRET_COUNTDOWN   = add_param(4, "COUNTDOWN", 10)
-- index 5 was LAND_RETRIG (removed): left unused so the other parameters keep their stored values
--[[
  // @Param: BRET_CLIMB_K
  // @DisplayName: Battery return climb current factor
  // @Description: Current draw while climbing, relative to the average current.
  // @Range: 1 2
  // @User: Advanced
--]]
local BRET_CLIMB_K     = add_param(6, "CLIMB_K", 1.3)
--[[
  // @Param: BRET_BATT_IDX
  // @DisplayName: Battery return battery instance
  // @Description: Battery monitor instance to use (0 = first battery). Reboot after changing.
  // @Range: 0 8
  // @User: Advanced
--]]
local BRET_BATT_IDX    = add_param(7, "BATT_IDX", 0)
--[[
  // @Param: BRET_CANCEL
  // @DisplayName: Battery return cancel
  // @Description: Set to 1 to cancel the countdown, or an RTL started by this script. Resets to 0.
  // @Values: 0:Idle,1:Cancel
  // @User: Standard
--]]
local BRET_CANCEL      = add_param(8, "CANCEL", 0)
--[[
  // @Param: BRET_WARN_TIME
  // @DisplayName: Battery return early warning
  // @Description: Warn this many seconds before the return point is reached. 0 = no early warning.
  // @Units: s
  // @Range: 0 300
  // @User: Standard
--]]
local BRET_WARN_TIME   = add_param(9, "WARN_TIME", 60)

-- ArduCopter parameters used by the estimate (bound once; missing ones fall back to defaults)
local function bind(name)
    local p = Parameter()
    if p:init(name) then
        return p
    end
    return nil
end

local function pget(p, default)
    if p then
        local v = p:get()
        if v then
            return v
        end
    end
    return default
end

local batt_idx   = math.floor(BRET_BATT_IDX:get() or 0)
local batt_pfx   = (batt_idx == 0) and "BATT_" or ("BATT" .. tostring(batt_idx + 1) .. "_")

local P_RTL_ALT       = bind("RTL_ALT")
local P_RTL_SPEED     = bind("RTL_SPEED")
local P_RTL_CLIMB_MIN = bind("RTL_CLIMB_MIN")
local P_RTL_LOIT_TIME = bind("RTL_LOIT_TIME")
local P_WP_SPEED      = bind("WPNAV_SPEED")
local P_WP_SPEED_UP   = bind("WPNAV_SPEED_UP")
local P_WP_SPEED_DN   = bind("WPNAV_SPEED_DN")
local P_LAND_SPEED    = bind("LAND_SPEED")
local P_LAND_SPD_HIGH = bind("LAND_SPEED_HIGH")
local P_LAND_ALT_LOW  = bind("LAND_ALT_LOW")
local P_BATT_LOW_MAH  = bind(batt_pfx .. "LOW_MAH")
local P_BATT_CRT_MAH  = bind(batt_pfx .. "CRT_MAH")
local P_BATT_LOW_PCT  = bind(batt_pfx .. "LOW_PCT")     -- custom firmware parameters; nil on stock ArduPilot
local P_BATT_CRT_PCT  = bind(batt_pfx .. "CRT_PCT")
local P_FS_LOW_ACT    = bind(batt_pfx .. "FS_LOW_ACT")
local P_FS_CRT_ACT    = bind(batt_pfx .. "FS_CRT_ACT")
local P_BATT_MONITOR  = bind(batt_pfx .. "MONITOR")
local P_BATT_OPTIONS  = bind(batt_pfx .. "OPTIONS")

-- BATT_MONITOR types that measure the battery's own state of charge
local SMART_BATTERY_TYPES = {
    [5]  = "Solo",
    [7]  = "SMBus-Generic",
    [8]  = "DroneCAN",      -- only when it reports remaining capacity, see below
    [13] = "SMBus-SUI3",
    [14] = "SMBus-SUI6",
    [15] = "NeoDesign",
    [16] = "SMBus-Maxell",
    [19] = "Rotoye",
}
local DRONECAN_TYPE           = 8
local OPT_IGNORE_DRONECAN_SOC = 1   -- BATT_OPTIONS bit 0

-- Battery failsafe actions (BATT_FS_*_ACT) that land the copter where it is:
-- 1 Land, 5 Terminate, 7 Brake or Land. (2 RTL, 3/4 SmartRTL, 6 DO_LAND_START return home.)
local LANDING_ACTIONS = { [1] = true, [5] = true, [7] = true }

-- mAh left at which a failsafe level triggers, 0 if not set. ArduPilot compares the percentage
-- as a whole number rounded down, so e.g. 20 % triggers as soon as the battery is below 21 %.
local function fs_level_mah(capacity, p_pct, p_mah)
    local level = 0
    local pct = math.floor(pget(p_pct, 0))
    if pct > 0 then
        level = capacity * (pct + 1) / 100
    end
    local mah = pget(p_mah, 0)
    if mah > 0 then
        level = math.max(level, mah)
    end
    return level
end

-- Returns: red (mAh where a failsafe lands the copter, or the critical level), tick (a low
-- failsafe level that doesn't land, 0 = none), reserve (mAh to arrive home with) and whether the
-- reserve was raised above BRET_RESERVE to stay clear of a landing failsafe.
-- Without a position every failsafe action lands: ArduPilot falls back to LAND when RTL / SmartRTL
-- can't run.
local function failsafe_levels(capacity, has_position)
    local low_act = math.floor(pget(P_FS_LOW_ACT, 0))
    local crt_act = math.floor(pget(P_FS_CRT_ACT, 0))
    local low = (low_act ~= 0) and fs_level_mah(capacity, P_BATT_LOW_PCT, P_BATT_LOW_MAH) or 0
    local crt = (crt_act ~= 0) and fs_level_mah(capacity, P_BATT_CRT_PCT, P_BATT_CRT_MAH) or 0
    local function lands(act)
        return act ~= 0 and (LANDING_ACTIONS[act] or not has_position)
    end

    local land = math.max(lands(low_act) and low or 0, lands(crt_act) and crt or 0)
    local red  = (land > 0) and land or crt
    local tick = (low > 0 and low ~= red) and low or 0

    local reserve = capacity * math.max(BRET_RESERVE:get(), 0) / 100
    local min_reserve = land + capacity * 0.01
    if land > 0 and reserve < min_reserve then
        return red, tick, min_reserve, true
    end
    return red, tick, reserve, false
end

-- Returns true if the battery reports its own charge, or false and the reason
local function smart_battery_check()
    local monitor = math.floor(pget(P_BATT_MONITOR, 0))
    if not SMART_BATTERY_TYPES[monitor] then
        return false, string.format("%sMONITOR=%d is not a smart battery", batt_pfx, monitor)
    end
    if monitor == DRONECAN_TYPE then
        if (math.floor(pget(P_BATT_OPTIONS, 0)) & OPT_IGNORE_DRONECAN_SOC) ~= 0 then
            return false, batt_pfx .. "OPTIONS ignores the DroneCAN state of charge"
        end
        -- BatteryInfoAux carries the remaining capacity (and the cycle count): without it
        -- ArduPilot counts mAh from boot like an analog monitor
        if not battery:get_cycle_count(batt_idx) then
            return false, "DroneCAN battery is not reporting its remaining capacity"
        end
    end
    return true, nil
end

-- ---------------------------------------------------------------------------
-- State
-- ---------------------------------------------------------------------------
local state             = STATE.IDLE
local avg_current       = nil   -- A
local current_samples   = 0
local last_ms           = nil
local flying_since_ms   = nil
local below_home_s      = 0     -- how long remaining <= H
local countdown_end_ms  = nil
local countdown_mode    = nil
local rtl_by_us         = false
local mode_before_rtl   = nil
local rth_cancelled     = false
local early_warned      = false
local said              = {}    -- one-shot messages already sent this flight
local last_telem_ms     = 0
local seq               = 0
local no_est_reason     = nil
local no_est_reported   = nil
local not_smart_reason  = nil   -- last reason reported for being inactive
local reported_reserve  = nil   -- raised reserve (%) last reported

-- Flight messages: one per event, never repeated. QGC reads Warning/Critical messages aloud.
local function say(severity, text)
    gcs:send_text(severity, text)
end

-- Setup / error messages, tagged so it is clear where they come from
local function say_tagged(severity, text)
    gcs:send_text(severity, SCRIPT_NAME .. ": " .. text)
end

-- Say a message only the first time `key` is used this flight
local function say_once(key, severity, text)
    if not said[key] then
        said[key] = true
        say(severity, text)
    end
end

-- Times for messages QGC reads aloud ("1:30" is not spoken well)
local function fmt_spoken(s)
    if not s or s < 0 then
        return "unknown time"
    end
    if s >= 90 then
        return string.format("%d minutes", math.floor(s / 60 + 0.5))
    elseif s >= 55 then
        return "1 minute"
    end
    return string.format("%d seconds", math.max(math.floor(s / 5 + 0.5) * 5, 5))
end

local function reset_flight()
    avg_current      = nil
    current_samples  = 0
    flying_since_ms  = nil
    below_home_s     = 0
    countdown_end_ms = nil
    countdown_mode   = nil
    rtl_by_us        = false
    mode_before_rtl  = nil
    rth_cancelled    = false
    early_warned     = false
    said             = {}
    no_est_reported  = nil
end

local function is_returning(mode)
    return mode == MODE_RTL or mode == MODE_SMART_RTL or mode == MODE_AUTO_RTL
end

-- ---------------------------------------------------------------------------
-- Estimate
-- ---------------------------------------------------------------------------
local function estimate(dt, flying)
    local est = { valid = false }

    if not battery:healthy(batt_idx) then
        no_est_reason = "battery monitor not healthy"
        return est
    end
    local capacity = battery:pack_capacity_mah(batt_idx)
    local consumed = battery:consumed_mah(batt_idx)
    if not capacity or capacity <= 0 then
        no_est_reason = batt_pfx .. "CAPACITY not set"
        return est
    end
    if not consumed then
        no_est_reason = "no current sensor (mAh used unknown)"
        return est
    end
    est.capacity  = capacity
    est.remaining = math.max(capacity - consumed, 0)

    -- learn the average current while flying
    local current = battery:current_amps(batt_idx)
    if flying and current and current > 0.5 then
        if avg_current then
            local alpha = 1 - math.exp(-dt / CURRENT_TAU_S)
            avg_current = avg_current + alpha * (current - avg_current)
        else
            avg_current = current
        end
        current_samples = current_samples + 1
    end
    if not avg_current or current_samples < 10 then
        no_est_reason = "learning current draw"
        return est
    end

    -- speeds in m/s, altitudes in m
    local v_horiz = pget(P_RTL_SPEED, 0)
    if v_horiz <= 0 then
        v_horiz = pget(P_WP_SPEED, 1000)
    end
    v_horiz = math.max(v_horiz / 100, 0.5)
    local v_up        = math.max(pget(P_WP_SPEED_UP, 250) / 100, 0.1)
    local v_down      = math.max(pget(P_WP_SPEED_DN, 150) / 100, 0.1)
    local land_low    = math.max(pget(P_LAND_SPEED, 50) / 100, 0.1)
    local land_high   = pget(P_LAND_SPD_HIGH, 0)
    land_high         = (land_high > 0) and (land_high / 100) or v_down
    land_high         = math.max(land_high, land_low)   -- ArduPilot never descends slower than LAND_SPEED up high
    local land_alt_lo = math.max(pget(P_LAND_ALT_LOW, 1000), 100) / 100
    local loiter_s    = math.max(pget(P_RTL_LOIT_TIME, 5000), 0) / 1000

    local function descent_time(h)
        return math.max(h - land_alt_lo, 0) / land_high + math.min(h, land_alt_lo) / land_low
    end

    local mah_per_s = avg_current / 3.6
    local margin    = 1 + math.max(BRET_MARGIN:get(), 0) / 100
    local home_set = ahrs:home_is_set()
    local loc  = home_set and ahrs:get_location() or nil
    local home = home_set and ahrs:get_home() or nil
    local has_position = (loc ~= nil) and (home ~= nil)

    local red_mah, tick_mah, reserve, raised = failsafe_levels(capacity, has_position)
    local reserve_pct = math.floor(reserve / capacity * 100 + 0.5)
    if raised and reserve_pct ~= reported_reserve then
        reported_reserve = reserve_pct
        say_tagged(SEV_INFO, string.format("reserve raised to %d%% to stay above the landing failsafe", reserve_pct))
    elseif not raised then
        reported_reserve = nil
    end
    local climb_k   = math.max(BRET_CLIMB_K:get(), 1)

    -- Failsafe level and the time until it is reached: no position needed
    est.red_mah     = red_mah
    est.tick_mah    = tick_mah
    est.t_fly       = (red_mah > 0) and math.max(est.remaining - red_mah, 0) / mah_per_s or nil
    est.fs_valid    = true

    -- Return home: needs a position
    if not has_position then
        est.no_position = true
        no_est_reason   = "no GPS position"
        return est
    end

    local pos_d       = ahrs:get_relative_position_D_home()
    local alt         = math.max(pos_d and -pos_d or 0, 0)

    local return_alt  = math.max(pget(P_RTL_ALT, 1500) / 100,
                                 alt + math.max(pget(P_RTL_CLIMB_MIN, 0), 0) / 100,
                                 2)

    local dist        = loc:get_distance(home)
    local headwind    = 0
    if dist > 1 then
        local bearing = loc:get_bearing(home)          -- radians, towards home
        local wind    = ahrs:wind_estimate()           -- NED, direction the air is moving
        if wind then
            headwind = -(wind:x() * math.cos(bearing) + wind:y() * math.sin(bearing))
        end
    end
    local v_ground = math.max(v_horiz - headwind, v_horiz * 0.3, 0.5)

    local t_climb   = math.max(return_alt - alt, 0) / v_up
    local t_cruise  = dist / v_ground
    local t_descent = descent_time(return_alt)

    est.home_mah    = reserve + mah_per_s * (climb_k * t_climb + t_cruise + loiter_s + DESCENT_K * t_descent) * margin
    est.t_rth       = math.max(est.remaining - est.home_mah, 0) / mah_per_s
    est.t_return    = t_climb + t_cruise + loiter_s + t_descent
    est.headwind    = headwind
    est.dist        = dist
    est.valid       = true
    no_est_reason   = nil
    return est
end

-- ---------------------------------------------------------------------------
-- Actions
-- ---------------------------------------------------------------------------
local function do_rtl(mode)
    if vehicle:set_mode(MODE_RTL) then
        rtl_by_us        = true
        mode_before_rtl  = mode
        countdown_end_ms = nil
        state            = STATE.RETURNING
        say(SEV_CRITICAL, "Low battery, returning home")
        return true
    end
    -- ArduPilot refused RTL (e.g. no good position estimate). Tell the pilot once and don't try
    -- again this flight: retrying would spam messages and could take control unexpectedly later.
    countdown_end_ms = nil
    rth_cancelled    = true
    state            = STATE.CANCELLED
    say_once("rtl_failed", SEV_CRITICAL, "Low battery, RTL not available. Fly home manually")
    return false
end

-- Go back to the mode the pilot was in, or LOITER if that fails
local function restore_mode(prev)
    if prev and prev ~= MODE_RTL and prev ~= MODE_LAND and vehicle:set_mode(prev) then
        return
    end
    vehicle:set_mode(MODE_LOITER)
end

local function cancel(mode)
    if countdown_end_ms then
        countdown_end_ms = nil
        rth_cancelled    = true
        state            = STATE.CANCELLED
        say(SEV_WARNING, "Return cancelled")
    elseif rtl_by_us and mode == MODE_RTL then
        rtl_by_us     = false
        rth_cancelled = true
        state         = STATE.CANCELLED
        restore_mode(mode_before_rtl)
        say(SEV_WARNING, "Return cancelled")
    end
end

-- ---------------------------------------------------------------------------
-- Telemetry
-- ---------------------------------------------------------------------------
local function send_telemetry(now, est)
    if now - last_telem_ms < TELEM_MS then
        return
    end
    last_telem_ms = now
    seq = (seq + 1) % 10000

    gcs:send_named_float("BR_SEQ", seq)
    gcs:send_named_float("BR_ST",  state)

    local valid = est and est.valid
    local fs    = est and est.fs_valid
    local cd    = countdown_end_ms and math.max((countdown_end_ms - now) / 1000, 0) or 0

    -- flight log: same values as the telemetry, -1 where there is none
    logger:write("BRET", "St,TRth,TFly,TRet,Cd,Cap,Rem,H,R,FS,HW,Curr", "Bfffffffffff", "-ssssiiiiinA", "-0000!!!!!00",
                 state,
                 valid and est.t_rth or -1,
                 fs and est.t_fly or -1,
                 valid and est.t_return or -1,
                 cd,
                 (est and est.capacity) or -1,
                 (est and est.remaining) or -1,
                 valid and est.home_mah or -1,
                 fs and est.red_mah > 0 and est.red_mah or -1,
                 fs and est.tick_mah > 0 and est.tick_mah or -1,
                 valid and est.headwind or 0,
                 avg_current or -1)

    if not est then
        return      -- disabled / no smart battery: the GCS only needs to know the script is there
    end
    gcs:send_named_float("BR_T",   valid and est.t_rth or -1)
    gcs:send_named_float("BR_FT",  fs and est.t_fly or -1)
    gcs:send_named_float("BR_CAP", est.capacity or -1)
    gcs:send_named_float("BR_REM", est.remaining or -1)
    gcs:send_named_float("BR_H",   valid and est.home_mah or -1)
    gcs:send_named_float("BR_R",   fs and est.red_mah > 0 and est.red_mah or -1)
    gcs:send_named_float("BR_FS",  fs and est.tick_mah > 0 and est.tick_mah or -1)
    gcs:send_named_float("BR_CD",  cd)
    gcs:send_named_float("BR_S",   valid and est.t_return or -1)
    gcs:send_named_float("BR_HW",  valid and est.headwind or 0)
    gcs:send_named_float("BR_I",   avg_current or -1)
end

-- ---------------------------------------------------------------------------
-- Main loop
-- ---------------------------------------------------------------------------
local function update()
    local now = millis():tofloat()
    local dt  = last_ms and math.min((now - last_ms) / 1000, 5) or (LOOP_MS / 1000)
    last_ms   = now

    local enable = BRET_ENABLE:get() or 0
    local mode   = vehicle:get_mode()

    -- QGC cancel button
    if (BRET_CANCEL:get() or 0) ~= 0 then
        BRET_CANCEL:set(0)
        cancel(mode)
    end

    if enable <= 0 then
        reset_flight()
        state = STATE.DISABLED
        send_telemetry(now, nil)
        return
    end

    local smart, why = smart_battery_check()
    if not smart then
        if why ~= not_smart_reason then
            not_smart_reason = why
            -- only worth a spoken warning if it happens in flight (e.g. a DroneCAN battery stops reporting)
            local was_active = arming:is_armed() and state ~= STATE.NO_SMART_BATTERY and state ~= STATE.IDLE
            say_tagged(was_active and SEV_WARNING or SEV_INFO, "inactive, " .. why)
        end
        reset_flight()
        state = STATE.NO_SMART_BATTERY
        send_telemetry(now, nil)
        return
    end
    if not_smart_reason then
        not_smart_reason = nil
        say_tagged(SEV_INFO, "smart battery detected, active")
    end

    if not arming:is_armed() then
        reset_flight()
        state = STATE.IDLE
        send_telemetry(now, estimate(dt, false))
        return
    end

    local flying = vehicle:get_likely_flying()
    if flying then
        flying_since_ms = flying_since_ms or now
    else
        flying_since_ms = nil
    end

    local est = estimate(dt, flying)

    -- track pilot overrides of modes we set (a switch to LAND / another return mode, e.g. by
    -- ArduPilot's own failsafe, is not a cancel)
    if rtl_by_us and mode ~= MODE_RTL then
        rtl_by_us = false
        if mode ~= MODE_LAND and not is_returning(mode) then
            rth_cancelled = true
            say(SEV_WARNING, "Return cancelled")
        end
    end

    if not est.fs_valid or not flying then
        if flying and no_est_reason and no_est_reason ~= no_est_reported and no_est_reason ~= "learning current draw" then
            no_est_reported = no_est_reason
            say_tagged(SEV_WARNING, "no estimate, " .. no_est_reason)
        end
        countdown_end_ms = nil
        state = flying and STATE.NO_ESTIMATE or STATE.IDLE
        send_telemetry(now, est)
        return
    end

    local airborne_s = flying_since_ms and (now - flying_since_ms) / 1000 or 0
    local can_act    = enable >= 2 and airborne_s >= MIN_FLYING_S

    below_home_s = (est.valid and est.remaining <= est.home_mah) and (below_home_s + dt) or 0

    -- No GPS: there is no return estimate (and RTL wouldn't work); ArduPilot's failsafe still lands
    if not est.valid then
        countdown_end_ms = nil
        say_once("no_gps", SEV_WARNING, "No GPS, battery return can't estimate the way home")
        if is_returning(mode) then
            state = STATE.RETURNING
        elseif mode == MODE_LAND then
            state = STATE.LANDING
        else
            state = STATE.NO_POSITION
        end
        send_telemetry(now, est)
        return
    end

    -- 1. Countdown to RTL in progress
    if countdown_end_ms then
        if mode ~= countdown_mode and (mode == MODE_LAND or is_returning(mode)) then
            countdown_end_ms = nil      -- already heading home / landing (pilot or failsafe)
            state = (mode == MODE_LAND) and STATE.LANDING or STATE.RETURNING
        elseif mode ~= countdown_mode then
            cancel(mode)
        elseif now >= countdown_end_ms then
            do_rtl(mode)
        else
            state = STATE.COUNTDOWN
        end
        send_telemetry(now, est)
        return
    end

    -- 2. Already returning / landing (by us, the pilot, or a failsafe)
    if is_returning(mode) then
        state = STATE.RETURNING
    elseif mode == MODE_LAND then
        state = STATE.LANDING

    -- 3. Battery only covers the trip home
    elseif below_home_s >= DEBOUNCE_S then
        if rth_cancelled then
            state = STATE.CANCELLED
        elseif can_act then
            local countdown = math.max(BRET_COUNTDOWN:get() or 0, 0)
            if countdown <= 0 then
                do_rtl(mode)
            else
                countdown_end_ms = now + countdown * 1000
                countdown_mode   = mode
                state            = STATE.COUNTDOWN
                say(SEV_CRITICAL, string.format("Low battery, returning home in %d seconds. Change mode to cancel", math.floor(countdown)))
            end
        else
            state = STATE.WARN
            say_once("return_now", SEV_CRITICAL, "Battery low, return home now")
        end

    -- 4. Early warning
    else
        local warn_s = BRET_WARN_TIME:get() or 0
        if warn_s > 0 and est.t_rth <= warn_s then
            state = rth_cancelled and STATE.CANCELLED or STATE.WARN
            if not early_warned then
                early_warned = true
                say(SEV_WARNING, "Return home in " .. fmt_spoken(est.t_rth))
            end
        else
            state = rth_cancelled and STATE.CANCELLED or STATE.OK
        end
    end

    send_telemetry(now, est)
end

-- Keep running even if something unexpected throws: a safety script that dies silently is worse than none
local function protected_update()
    local ok, err = pcall(update)
    if not ok then
        gcs:send_text(3, SCRIPT_NAME .. " error: " .. tostring(err))
        return protected_update, 1000
    end
    return protected_update, LOOP_MS
end

say_tagged(SEV_INFO, "loaded (battery " .. tostring(batt_idx) .. ", " .. batt_pfx .. "CAPACITY " .. tostring(battery:pack_capacity_mah(batt_idx)) .. " mAh)")

return protected_update, 1000
