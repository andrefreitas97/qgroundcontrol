# SiYi cameras – official SDK integration

QGC talks to the SIYI cameras with the **official SIYI Gimbal Camera SDK** over
UDP port 37260 (`SiYiSdkCamera`), one connection per camera:

| Slot | Camera | Default address | Taken from setting |
|------|--------|-----------------|--------------------|
| Gimbal | ZT6 **or** A8 mini (swapped on the same mount) | ZT6 192.168.144.27, A8 mini 192.168.144.26 | host of `rtspUrlZT6Main` or `rtspUrlA8`, whichever gimbal stream was selected last |
| FPV    | R1M | 192.168.144.25 | host of `rtspUrlFPV` |

The camera identifies itself (firmware type byte / hardware ID); the selected
stream only gives the expected model until it answers.

The previous client (`SiYiCamera`, undocumented protocol on TCP 37256) is still
compiled but no longer connects (`SIYI_LEGACY_CLIENT_ENABLED` in `SiYi.cc`).

## R1 / R1M: older protocol

The R1 / R1M recording camera is not in the SDK's support list and does not
answer UDP 37260. When the FPV slot gets no SDK answer for 4 s, `SiYiSdkCamera`
falls back to SIYI's older protocol (`SiYiLegacyLink`, TCP 37256, STX
`0x5566AABB`, CRC32 poly `0x04C11DB7`, the protocol of the previous client and
the SIYI FPV app). Over it QGC reads the camera type and firmware (`0x94`),
recording state (`0x80`, also the heartbeat), recording/live resolution
(`0x83`) and starts/stops recording (`0x81`). SDK-only settings are hidden in
the drawer for such a camera. If the SDK starts answering, QGC switches to it.

## Files

| File | What |
|------|------|
| `SiYiSdkProtocol.*` | Frame packing/parsing, CRC16 |
| `SiYiSdkCamera.*` | One camera: polling, state, every SDK command |
| `SiYi.*` | Singleton: `gimbal` (alias `zt6`), `fpv`, `activeCamera`, `setStreamUrls()` |
| `FlightDisplay/SiYiCameraOverlay.qml` | Status pill, right rail, toasts |
| `FlightDisplay/SiYiCameraDrawer.qml` | Settings drawer (cog on the rail) |
| `FlightDisplay/SiYiThermalOverlay.qml` | Hot/cold, point and box temperature |
| `test/SiYi/*` | Protocol + end-to-end tests, simulated ZT6 (not built into QGC) |

## Behaviour notes

* **Gimbal aiming stays with the RC/Herelink.** ArduPilot also drives the ZT6
  (MNT1_TYPE 8). *Center* and *Down* on the rail therefore go through QGC's
  MAVLink gimbal controller when the vehicle reports a gimbal, and only fall
  back to the SDK otherwise. QGC never sends attitude/GPS to the gimbal (the
  autopilot does that over serial).
* **Follow / Lock** goes through ArduPilot too (`GimbalController::setRcYawLock`,
  `MAV_CMD_DO_GIMBAL_MANAGER_PITCHYAW` with NaN angles/rates = RC Mount Lock
  state). ArduPilot's SIYI driver re-sends Lock/Follow to the gimbal every
  second and never uses FPV, so the SDK motion modes (Lock/Follow/FPV) are only
  offered when no autopilot gimbal is detected. Older ArduPilot rejects the
  NaN form; QGC then says to use the RC switch.
* Recording uses SDK `0x0C/2`, which *toggles*; QGC checks the camera's
  recording state first so a double tap cannot stop a recording by accident.
* The camera clock is set from the GCS clock once per connection (`0x30`).
* Stream/recording resolution changes need a camera restart (confirmed on the
  ZT6: the camera accepts `0x21` but keeps reporting the old values until it
  restarts). The drawer shows the chosen value with "Until restart:" under it
  and a "Restart camera now" button until the camera reports the new settings.

## Per-model differences

| | ZT6 | A8 mini | R1M |
|---|---|---|---|
| Thermal (palette, gain, temperatures, image modes) | yes | – | – |
| Zoom | 6× digital (+ thermal 2×) | 6× digital: none in 4K, 3.5× 2K, 5.5× 1080p, 6× 720p | – |
| Gimbal yaw / pitch | ±270° / −90…+25° | ±135° / −90…+25° | – |
| Recording | 4K/2K/1080p/720p, 15 Mbps | 4K/2K 20 Mbps, 1080p/720p 15 Mbps, 25 fps | 1080p/720p |
| Live sub stream | yes | – | – |
| HDMI / CVBS output, HDMI OSD | yes | yes | – |

HDMI OSD and file naming (sequence number / date & time) only appear in the
drawer when the camera answers those commands (SDK update log v0.1.1,
`0x4B/0x4C`, `0x49/0x4A`).

## Verify on the real hardware

These points are ambiguous in SIYI's documents and could not be tested
without the camera:

1. **Temperature coordinates** (confirmed on the ZT6): thermal-only image uses
   thermal sensor pixels (640 × 512, pillar-boxed in the 16:9 frame); split
   image uses pixels of the whole main-stream frame (1920 × 1080), thermal on
   the right half. Mapping is in `_toScreen()` / `_toCamera()` in
   `SiYiThermalOverlay.qml`; markers that fall off the thermal image are hidden.
2. **Environment correction** follows the SDK guide v0.1.0 and the SDK update
   log v0.1.1, which agree: parameters on `0x39/0x3A`, switch on `0x3B/0x3C`,
   1 = on. (The ZT6 user manual v1.3 swaps the IDs and inverts the switch; that
   is an error in the manual. The client still checks reply lengths, so a
   firmware following the manual would also work for the IDs.)
3. **Model detection.** The type byte comes from the top byte of the camera
   firmware version (0x82 = ZT6, 0x72 = A8 mini, 0x71 = R1M, as the old client
   used), falling back to the hardware ID (0x73 = A8 mini). If the R1M ever shows zoom/gimbal buttons, check
   the type code in the log (`SiYiSdkLog`).
4. **System info byte 6/7** (video output, zoom linkage) are only documented
   in one of the two documents; unknown values are shown as "unknown".
5. One example frame in the SDK guide (set codec, 720p) has a wrong CRC in
   the document; the implementation matches the other 50 examples.
6. **Current zoom (`0x18`)** (confirmed on the ZT6): integer byte + tenths
   byte, exact at rest (`01 00` = 1x, `06 00` = 6x). While the zoom is moving
   the ZT6 puts values above 9 in the tenths byte (e.g. `01 b2`), so those
   replies are skipped; the manual-zoom ACKs (`0x05`, zoom x10) show the value
   meanwhile.

Not exposed because the public SDK has no command for them (UniGCS uses a
private protocol): thermal super-resolution, electronic dehaze, night mode,
photo resolution, auto-record, video stabilisation, AI tracking (needs the AI
module) and laser ranging (ZT30 only). Camera IP change (`0x82`) and the
ArduPilot-debug commands (weak control, motor voltages) are deliberately left
out.

## Tests (desktop, outside QGC)

```
cd test/SiYi
g++ -std=c++17 -fPIC -I../../src/SiYi $(pkg-config --cflags Qt5Core) \
    sdk_protocol_test.cc ../../src/SiYi/SiYiSdkProtocol.cc $(pkg-config --libs Qt5Core) -o sdk_protocol_test
./sdk_protocol_test           # 51 example frames from both SIYI documents
```

`sdk_camera_test.cc` runs the real client against `FakeSiYiGimbal` over UDP
on localhost (needs Qt5Network/Qt5Test and `moc` on the headers).

Enable `SiYiSdkLog` in Analyze Tools > Console > Set Logging to see link,
type detection and every zoom reply.
