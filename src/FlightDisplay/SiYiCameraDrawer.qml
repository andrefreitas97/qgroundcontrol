/****************************************************************************
 *
 * Settings drawer for a SIYI camera (ZT6 gimbal or R1M FPV), opened from the
 * cog on the camera rail. Every SDK function that is not a flight-time
 * one-tap action lives here.
 *
 ****************************************************************************/

import QtQuick 2.12
import QtQuick.Controls 2.12

import QGroundControl 1.0

import QGroundControl.ScreenTools 1.0
import QGroundControl.Controls 1.0

import SiYi.Object 1.0

Rectangle {
    id: drawer

    property var    camera:     null
    property var    overlay:    null            // SiYiCameraOverlay (for gimbal helpers)
    property real   rightEdge:  parent ? parent.width : 0
    readonly property bool opened: _open

    readonly property real  _unit:      ScreenTools.defaultFontPixelHeight
    readonly property bool  _ok:        camera !== null && camera !== undefined && camera.connected
    readonly property bool  _showCableOutputs: false
    // A8 mini: separate recording / live stream controls (independent on that camera);
    // the ZT6 gets one combined row because it copies the live settings into recording
    // Stream settings depend on what the main stream shows (measured on the ZT6, camera fw 0.2.4):
    //  - A8 mini, and ZT6 in Zoom mode (optical only): recording and live stream are independent,
    //    applied at once, kept after a restart, 2K / 4K recording works;
    //  - ZT6 in Split mode: one combined image, recording and live share one setting, 1080p max;
    //  - ZT6 in Thermal mode: recording and live are the thermal sensor's 640 x 512, fixed.
    readonly property bool  _zt6:             _ok && camera.family === "ZT6"
    readonly property bool  _separateStreams: _ok && (camera.family === "A8" || (_zt6 && camera.imageMode === 3))
    readonly property bool  _fixedThermal:    _zt6 && (camera.imageMode === 7 || camera.imageMode === 8)
    // Cameras on SIYI's older protocol (R1 / R1M) only support recording; hide the SDK settings
    readonly property bool  _sdk:       _ok && !camera.legacyProtocol
    readonly property bool  _canReboot: _ok && camera.rebootSupport !== 0
    // Flip setting of the stream on screen. The FPV camera (R1M) is a SiYi camera too, so this drawer
    // also opens with the FPV stream on screen. Unknown stream: no switch.
    readonly property var   _flipFact: {
        var vs = QGroundControl.settingsManager.videoSettings
        var url = vs.rtspUrl.value
        if (url === vs.rtspUrlFPV.value)     return vs.videoFlip_FPV
        if (url === vs.rtspUrlZT6Main.value) return vs.videoFlip_GimbalZT6Main
        if (url === vs.rtspUrlZT6Sub.value)  return vs.videoFlip_GimbalZT6Sub
        if (url === vs.rtspUrlA8.value)      return vs.videoFlip_GimbalA8
        return null
    }
    readonly property bool  _apGimbal:  overlay !== null && overlay !== undefined && overlay._mavlinkGimbal
    readonly property bool  _isZt6:     _ok && camera.hasThermal
    readonly property color _accent:    "#c2e76b"
    readonly property color _muted:     Qt.rgba(1, 1, 1, 0.55)
    property bool _open: false

    function open()  { _open = true;  if (_ok) camera.refreshAll() }
    function close() { _open = false }

    width:      Math.min(_unit * 24, (parent ? parent.width : _unit * 24) * 0.5)
    x:          rightEdge - width
    visible:    opacity > 0
    opacity:    _open ? 1 : 0
    color:      Qt.rgba(0.07, 0.08, 0.09, 0.92)
    radius:     _unit * 0.6
    Behavior on opacity { NumberAnimation { duration: 140 } }

    // Swallow clicks so they do not reach the video / map underneath
    MouseArea { anchors.fill: parent; onWheel: wheel.accepted = true }

    // ---- Header ---------------------------------------------------------------
    Item {
        id:         header
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height:     _unit * 3.6
        // Brand header: Pantone 309 C (#003b4a), square bottom corners
        Rectangle {
            anchors.fill:   parent
            radius:         drawer.radius
            color:          "#003b4a"
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
        }
        Column {
            anchors.left:           parent.left
            anchors.leftMargin:     _unit * 0.8
            anchors.verticalCenter: parent.verticalCenter
            QGCLabel {
                text:       drawer.camera ? (drawer._ok ? drawer.camera.model : drawer.camera.role) + qsTr(" camera") : ""
                color:      "white"
                font.bold:  true
                font.pointSize: ScreenTools.mediumFontPointSize
            }
            QGCLabel {
                text: drawer.camera ? drawer.camera.ip + "  •  " + (drawer._ok ? qsTr("connected") : qsTr("not responding")) : ""
                color: drawer._ok ? "#34c759" : drawer._muted
                font.pointSize: ScreenTools.smallFontPointSize
            }
        }
        Rectangle {
            anchors.right:          parent.right
            anchors.rightMargin:    _unit * 0.5
            anchors.verticalCenter: parent.verticalCenter
            width: _unit * 2.2; height: width; radius: width / 2
            color: closeMouse.pressed ? Qt.rgba(1,1,1,0.2) : "transparent"
            // Drawn, not a font glyph: Open Sans on Android has no "X" symbol
            Repeater {
                model: [45, -45]
                Rectangle {
                    anchors.centerIn: parent
                    width:      parent.width * 0.45
                    height:     Math.max(2, _unit * 0.14)
                    radius:     height / 2
                    rotation:   modelData
                    color:      "white"
                }
            }
            MouseArea { id: closeMouse; anchors.fill: parent; onClicked: drawer.close() }
        }
    }

    // ---- Body -------------------------------------------------------------------
    Flickable {
        id:                 flick
        anchors.top:        header.bottom
        anchors.left:       parent.left
        anchors.right:      parent.right
        anchors.bottom:     parent.bottom
        anchors.margins:    _unit * 0.8
        anchors.topMargin:  0
        contentHeight:      body.height
        clip:               true
        boundsBehavior:     Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
            id:         body
            width:      flick.width - _unit * 0.4
            spacing:    _unit * 0.5

            QGCLabel {
                visible:    !drawer._ok
                width:      parent.width
                wrapMode:   Text.WordWrap
                color:      drawer._muted
                text:       qsTr("The camera is not answering on %1 (SIYI SDK, UDP port 37260). Check that it is powered and that the stream address in Video settings points to it.").arg(drawer.camera ? drawer.camera.ip : "")
            }

            // ================= IMAGE ==================================================
            SiYiDrawerHeader { text: qsTr("Image"); visible: drawer._isZt6 }
            QGCLabel { visible: drawer._isZt6; text: qsTr("Main stream shows"); color: "white" }
            SiYiSegmented {
                visible:    drawer._isZt6
                width:      parent.width
                accent:     drawer._accent
                model: [
                    { text: qsTr("Zoom"),    value: 3 },
                    { text: qsTr("Split"),   value: 0 },
                    { text: qsTr("Thermal"), value: 7 }
                ]
                current:    drawer._ok ? drawer.camera.imageMode : -1
                onActivated: drawer.camera.setImageMode(value)
            }
            QGCLabel {
                visible:    drawer._isZt6 && [0, 3, 7, -1].indexOf(drawer.camera.imageMode) < 0
                text:       qsTr("Current mode: %1").arg(drawer._ok ? drawer.camera.imageMode : "")
                color:      drawer._muted
                font.pointSize: ScreenTools.smallFontPointSize
            }
            SiYiSwitchRow {
                // Only matters when both images are on screen (split image modes 0 / 1)
                visible:    drawer._isZt6 && (drawer.camera.imageMode === 0 || drawer.camera.imageMode === 1)
                text:       qsTr("Sync thermal zoom with optical zoom")
                checked:    drawer._ok && drawer.camera.zoomLinkage === 1
                known:      drawer._ok && drawer.camera.zoomLinkage >= 0
                accent:     drawer._accent
                onToggled:  drawer.camera.toggleZoomLinkage()
            }

            // ================= RECORDING & STREAMS ==================================
            SiYiDrawerHeader { text: qsTr("Recording & streams"); visible: drawer._ok }
            // QGC's own flip of the stream on screen (was in the video selector's settings)
            SiYiSwitchRow {
                visible:    drawer._ok && !!drawer._flipFact
                text:       qsTr("Flip video on screen")
                hint:       qsTr("Turns the picture upside down in QGC only, not in the recording")
                checked:    !!drawer._flipFact && drawer._flipFact.rawValue === true
                accent:     drawer._accent
                onToggled:  drawer._flipFact.rawValue = on
            }
            QGCLabel {
                visible:    drawer._ok && !drawer._sdk
                width:      parent.width
                wrapMode:   Text.WordWrap
                color:      drawer._muted
                font.pointSize: ScreenTools.smallFontPointSize
                text:       qsTr("This camera uses SIYI's older control protocol: QGC can start and stop recording and show the settings below. Change them in the SIYI FPV app.")
            }
            // One video setting for recording and live stream (confirmed on the ZT6, camera fw 0.2.4):
            // the camera keeps only the live (main) stream settings across a restart, and at start-up
            // the recording copies them (resolution, encoding and bitrate). Recording-only changes are
            // lost at the next restart. So both streams are set together; the SDK only accepts
            // 1080p / 720p (SDK update log, 0x21) - 2K / 4K come from SIYI's own app.
            QGCLabel { visible: drawer._sdk && !drawer._separateStreams && !drawer._fixedThermal; text: qsTr("Video (recording and live stream)"); color: "white" }
            Row {
                visible:    drawer._sdk && !drawer._separateStreams && !drawer._fixedThermal
                width:      parent.width
                spacing:    _unit * 0.4
                readonly property var live: drawer._ok ? drawer.camera.mainCodec : ({})
                readonly property var rec:  drawer._ok ? drawer.camera.recordCodec : ({})
                SiYiSegmented {
                    width:   (parent.width - parent.spacing) * 0.55
                    accent:  drawer._accent
                    model:   [ { text: "1080p", value: 1080 }, { text: "720p", value: 720 } ]
                    current: parent.live.height ? parent.live.height : -1
                    onActivated: drawer._setVideo(value, parent.live.enc ? parent.live.enc : 2)
                }
                SiYiSegmented {
                    width:   (parent.width - parent.spacing) * 0.45
                    accent:  drawer._accent
                    model:   [ { text: "H.264", value: 1 }, { text: "H.265", value: 2 } ]
                    current: parent.live.enc ? parent.live.enc : -1
                    onActivated: drawer._setVideo(parent.live.height === 720 ? 720 : 1080, value)
                }
            }
            // A8 mini (measured): recording and live stream are independent, both are kept across a
            // restart, and 2K / 4K recording is accepted through the SDK and applied at once.
            QGCLabel { visible: drawer._sdk && drawer._separateStreams; text: qsTr("Recording resolution"); color: "white" }
            SiYiSegmented {
                visible:    drawer._sdk && drawer._separateStreams
                width:      parent.width
                accent:     drawer._accent
                model:      [ { text: "4K", value: 2160 }, { text: "2K", value: 1440 }, { text: "1080p", value: 1080 }, { text: "720p", value: 720 } ]
                current:    drawer._ok && drawer.camera.recordCodec.height ? drawer.camera.recordCodec.height : -1
                onActivated: {
                    var c = drawer.camera.recordCodec
                    var widths = { 2160: 3840, 1440: 2560, 1080: 1920, 720: 1280 }
                    // A8 manual: 4K / 2K 20 Mbps, 1080p / 720p 15 Mbps
                    drawer.camera.setCodec(SiYiSdkCamera.StreamRecord, c.enc ? c.enc : 2, widths[value], value, value >= 1440 ? 20000 : 15000)
                }
            }
            QGCLabel { visible: drawer._sdk && drawer._separateStreams; text: qsTr("Live stream"); color: "white" }
            Row {
                visible:    drawer._sdk && drawer._separateStreams
                width:      parent.width
                spacing:    _unit * 0.4
                readonly property var live: drawer._ok ? drawer.camera.mainCodec : ({})
                SiYiSegmented {
                    width:   (parent.width - parent.spacing) * 0.55
                    accent:  drawer._accent
                    model:   [ { text: "1080p", value: 1080 }, { text: "720p", value: 720 } ]
                    current: parent.live.height ? parent.live.height : -1
                    onActivated: drawer.camera.setCodec(SiYiSdkCamera.StreamMain, parent.live.enc ? parent.live.enc : 2,
                                                        value === 1080 ? 1920 : 1280, value, parent.live.bitrate ? parent.live.bitrate : 4000)
                }
                SiYiSegmented {
                    width:   (parent.width - parent.spacing) * 0.45
                    accent:  drawer._accent
                    model:   [ { text: "H.264", value: 1 }, { text: "H.265", value: 2 } ]
                    current: parent.live.enc ? parent.live.enc : -1
                    onActivated: drawer.camera.setCodec(SiYiSdkCamera.StreamMain, value,
                                                        parent.live.width ? parent.live.width : 1920, parent.live.height ? parent.live.height : 1080,
                                                        parent.live.bitrate ? parent.live.bitrate : 4000)
                }
            }
            QGCLabel {
                visible:    drawer._ok && drawer.camera.recordCodec.width !== undefined
                text:       drawer._ok ? qsTr("Recording") + "   " + drawer._codecText(drawer.camera.recordCodec) : ""
                color:      drawer._muted
                font.pointSize: ScreenTools.smallFontPointSize
            }
            QGCLabel {
                visible:    drawer._ok && drawer.camera.mainCodec.width !== undefined
                text:       drawer._ok ? qsTr("Live stream") + "   " + drawer._codecText(drawer.camera.mainCodec) : ""
                color:      drawer._muted
                font.pointSize: ScreenTools.smallFontPointSize
            }
            QGCLabel {
                visible:    drawer._sdk
                width:      parent.width
                wrapMode:   Text.WordWrap
                color:      drawer._muted
                font.pointSize: ScreenTools.smallFontPointSize
                text:       drawer._fixedThermal
                            ? qsTr("Thermal mode: recording and live stream use the thermal sensor's 640 \u00d7 512. Switch to Zoom for optical recording up to 4K.")
                            : drawer._separateStreams
                              ? (drawer._zt6
                                 ? qsTr("Zoom mode: recording and live stream are set separately and kept after a restart.")
                                 : qsTr("The A8 mini keeps recording and live stream settings separately and remembers them after a restart."))
                              : drawer._zt6
                                ? qsTr("Split mode: recording and live stream share one setting (1080p max). Switch to Zoom for separate settings and 2K / 4K recording.")
                                : qsTr("Sets recording and live stream together.")
            }
            QGCLabel {
                visible:    drawer._ok && drawer.camera.family === "A8"
                width:      parent.width
                wrapMode:   Text.WordWrap
                color:      drawer._muted
                font.pointSize: ScreenTools.smallFontPointSize
                text:       qsTr("A8 mini digital zoom depends on the recording resolution: none in 4K, up to 3.5\u00d7 in 2K, 5.5\u00d7 in 1080p, 6\u00d7 in 720p.")
            }

            // HDMI / CVBS cable outputs on the gimbal: hidden on purpose (not used on this drone; QGC's
            // video comes over Ethernet). Set _showCableOutputs to true to bring them back.
            QGCLabel { visible: drawer._showCableOutputs && drawer._ok && drawer.camera.hasVideoOutput; text: qsTr("Video output port"); color: "white" }
            SiYiSegmented {
                visible:    drawer._showCableOutputs && drawer._ok && drawer.camera.hasVideoOutput
                width:      parent.width
                accent:     drawer._accent
                model:      [ { text: "HDMI", value: 0 }, { text: "CVBS", value: 1 }, { text: qsTr("Off"), value: 2 } ]
                current:    drawer._ok ? drawer.camera.videoOutput : -1
                onActivated: drawer.camera.setVideoOutput(value)
            }
            SiYiSwitchRow {
                visible:    drawer._showCableOutputs && drawer._ok && drawer.camera.hdmiOsd >= 0
                text:       qsTr("Flight data OSD on HDMI output")
                checked:    drawer._ok && drawer.camera.hdmiOsd === 1
                accent:     drawer._accent
                onToggled:  drawer.camera.setHdmiOsd(on)
            }

            // ================= THERMAL ================================================
            SiYiDrawerHeader { text: qsTr("Thermal"); visible: drawer._isZt6 }
            QGCLabel { visible: drawer._isZt6; text: qsTr("Palette"); color: "white" }
            Grid {
                id:         paletteGrid
                visible:    drawer._isZt6
                width:      parent.width
                columns:    3
                spacing:    _unit * 0.35
                Repeater {
                    // Swatches approximate each SIYI palette
                    model: [
                        { id: 0,  name: qsTr("White hot"), stops: ["#000000", "#ffffff"] },
                        { id: 10, name: qsTr("Black hot"), stops: ["#ffffff", "#000000"] },
                        { id: 3,  name: qsTr("Ironbow"),   stops: ["#0b0016", "#5b0a8a", "#d0213c", "#ff8a00", "#fff8b0"] },
                        { id: 4,  name: qsTr("Rainbow"),   stops: ["#1a1aff", "#00d2ff", "#2bd92b", "#ffe600", "#ff1a1a"] },
                        { id: 7,  name: qsTr("Red hot"),   stops: ["#1d1d1d", "#9a9a9a", "#ff2a00"] },
                        { id: 2,  name: qsTr("Sepia"),     stops: ["#1e130a", "#8a5a32", "#f3e1c1"] },
                        { id: 5,  name: qsTr("Night"),     stops: ["#001400", "#0d7a1f", "#b8ffb0"] },
                        { id: 6,  name: qsTr("Aurora"),    stops: ["#05103a", "#0f7f8f", "#5ef08a", "#f6ff9a"] },
                        { id: 8,  name: qsTr("Jungle"),    stops: ["#04220f", "#2f7d1d", "#c7d42a", "#ff9b2f"] },
                        { id: 9,  name: qsTr("Medical"),   stops: ["#e34fd0", "#3b2fd6", "#18c3e3", "#3fd33a", "#ffe100", "#ff3a1a"] },   // magenta lows (ZT6 manual 4.x)
                        { id: 11, name: qsTr("Glory hot"), stops: ["#120a3a", "#7a1fa2", "#ff5c8a", "#ffe28a"] }
                    ]
                    delegate: Rectangle {
                        readonly property bool selected: drawer._ok && drawer.camera.palette === modelData.id
                        width:  (paletteGrid.width - paletteGrid.spacing * 2) / 3
                        height: _unit * 2.9
                        radius: _unit * 0.35
                        color:  "transparent"
                        border.width: selected ? 2 : 1
                        border.color: selected ? drawer._accent : Qt.rgba(1, 1, 1, 0.15)
                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                            anchors.margins: 3
                            height: _unit * 0.9
                            radius: _unit * 0.2
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0;  color: drawer._ramp(modelData.stops, 0.0) }
                                GradientStop { position: 0.25; color: drawer._ramp(modelData.stops, 0.25) }
                                GradientStop { position: 0.5;  color: drawer._ramp(modelData.stops, 0.5) }
                                GradientStop { position: 0.75; color: drawer._ramp(modelData.stops, 0.75) }
                                GradientStop { position: 1.0;  color: drawer._ramp(modelData.stops, 1.0) }
                            }
                        }
                        QGCLabel {
                            anchors.bottom: parent.bottom; anchors.bottomMargin: _unit * 0.15
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.name
                            color: parent.selected ? drawer._accent : "white"
                            font.pointSize: ScreenTools.smallFontPointSize
                        }
                        MouseArea { anchors.fill: parent; onClicked: drawer.camera.setPalette(modelData.id) }
                    }
                }
            }

            QGCLabel { visible: drawer._isZt6; text: qsTr("Temperature range (gain)"); color: "white" }
            SiYiSegmented {
                visible:    drawer._isZt6
                width:      parent.width
                accent:     drawer._accent
                model: [
                    { text: qsTr("High gain  −20…150°C"), value: 1 },
                    { text: qsTr("Low gain  50…550°C"),       value: 0 }
                ]
                current:    drawer._ok ? drawer.camera.irGain : -1
                onActivated: drawer.camera.setIrGain(value)
            }
            // Hot/cold and the other measurements are on the rail's thermometer menu
            SiYiActionButton {
                visible:    drawer._isZt6
                width:      parent.width
                text:       qsTr("Calibrate shutter")
                onTriggered: drawer.camera.refreshShutter()
            }

            // Environment correction
            SiYiSwitchRow {
                visible:    drawer._isZt6
                text:       qsTr("Environment correction")
                hint:       qsTr("Compensates temperature readings for distance, emissivity and atmosphere")
                checked:    drawer._ok && drawer.camera.envCorrection === 1
                known:      drawer._ok && drawer.camera.envCorrection >= 0
                accent:     drawer._accent
                onToggled:  drawer.camera.setEnvCorrection(on)
            }
            Column {
                id:         envFields
                visible:    drawer._isZt6 && drawer.camera.envCorrection === 1
                width:      parent.width
                spacing:    _unit * 0.2
                SiYiNumberField { id: envDist; label: qsTr("Target distance"); unit: "m";  from: 0;   to: 655; decimals: 1; value: drawer._ok ? drawer.camera.envDistance : 0 }
                SiYiNumberField { id: envEms;  label: qsTr("Emissivity");      unit: "%";  from: 1;   to: 100; decimals: 0; value: drawer._ok ? drawer.camera.envEmissivity : 95 }
                SiYiNumberField { id: envHum;  label: qsTr("Humidity");        unit: "%";  from: 0;   to: 100; decimals: 0; value: drawer._ok ? drawer.camera.envHumidity : 50 }
                SiYiNumberField { id: envTa;   label: qsTr("Air temperature"); unit: "°C"; from: -40; to: 120; decimals: 1; value: drawer._ok ? drawer.camera.envAirTemp : 20 }
                SiYiNumberField { id: envTu;   label: qsTr("Reflected temperature"); unit: "°C"; from: -40; to: 120; decimals: 1; value: drawer._ok ? drawer.camera.envReflectedTemp : 20 }
                SiYiActionButton {
                    width:  parent.width
                    text:   qsTr("Apply correction values")
                    onTriggered: drawer.camera.setEnvParams(envDist.edited, envEms.edited, envHum.edited, envTa.edited, envTu.edited)
                }
            }
            QGCLabel { visible: drawer._isZt6; text: qsTr("Thermal output"); color: "white" }
            SiYiSegmented {
                visible:    drawer._isZt6
                width:      parent.width
                accent:     drawer._accent
                model: [
                    { text: qsTr("30 fps"),               value: 0 },
                    { text: qsTr("25 fps + temp. data"),  value: 1 }
                ]
                current:    drawer._ok ? drawer.camera.thermalOutputMode : -1
                onActivated: drawer.camera.setThermalOutputMode(value)
            }

            // ================= GIMBAL =================================================
            SiYiDrawerHeader { text: qsTr("Gimbal"); visible: drawer._ok && drawer.camera.hasGimbal }
            QGCLabel {
                visible:    drawer._ok && drawer.camera.hasGimbal && drawer.camera.attitudeValid
                text:       drawer._ok ? qsTr("Yaw %1°   Pitch %2°   Roll %3°").arg(drawer.camera.yaw.toFixed(1)).arg(drawer.camera.pitch.toFixed(1)).arg(drawer.camera.roll.toFixed(1)) : ""
                color:      "white"
                font.family: ScreenTools.fixedFontFamily
            }
            // ArduPilot (MNT1_TYPE 8) re-sends Lock/Follow to the gimbal every second and never uses
            // FPV, so with an autopilot gimbal the switch sets ArduPilot's yaw lock instead.
            QGCLabel { visible: drawer._ok && drawer.camera.hasGimbal; text: drawer._apGimbal ? qsTr("Yaw") : qsTr("Motion mode"); color: "white" }
            SiYiSegmented {
                visible:    drawer._ok && drawer.camera.hasGimbal && drawer._apGimbal
                width:      parent.width
                accent:     drawer._accent
                model: [
                    { text: qsTr("Follow"), value: 0 },
                    { text: qsTr("Lock"),   value: 1 }
                ]
                current:    drawer._apGimbal ? (drawer.overlay._yawLock ? 1 : 0) : -1
                onActivated: drawer.overlay.setYawLock(value === 1)
            }
            SiYiSegmented {
                visible:    drawer._ok && drawer.camera.hasGimbal && !drawer._apGimbal
                width:      parent.width
                accent:     drawer._accent
                model: [
                    { text: qsTr("Lock"),   value: 0 },
                    { text: qsTr("Follow"), value: 1 },
                    { text: qsTr("FPV"),    value: 2 }
                ]
                current:    drawer._ok ? drawer.camera.motionMode : -1
                onActivated: drawer.camera.setMotionMode(value)
            }
            QGCLabel {
                visible:    drawer._ok && drawer.camera.hasGimbal
                width:      parent.width
                wrapMode:   Text.WordWrap
                color:      drawer._muted
                font.pointSize: ScreenTools.smallFontPointSize
                text:       drawer._apGimbal
                            ? qsTr("Follow: the camera turns with the drone. Lock: it holds its compass heading. Set through ArduPilot, same as the RC Mount Lock switch.")
                            : qsTr("Set directly on the gimbal (no autopilot gimbal detected).")
            }
            // Center / Down are on the rail
            QGCLabel {
                visible:    drawer._ok && drawer.camera.mountingDir > 0
                text:       drawer._ok ? qsTr("Mounting: %1   \u2022   Yaw range \u00b1%2\u00b0, pitch \u221290\u2026+25\u00b0").arg(drawer.camera.mountingDir === 2 ? qsTr("upside down") : qsTr("normal")).arg(drawer.camera.yawLimit) : ""
                color:      drawer._muted
                font.pointSize: ScreenTools.smallFontPointSize
            }

            // ================= STORAGE & SYSTEM =====================================
            SiYiDrawerHeader { text: qsTr("Storage & system"); visible: drawer._sdk }
            QGCLabel {
                visible:    drawer._sdk
                text: {
                    if (!drawer._ok) return ""
                    switch (drawer.camera.recordState) {
                    case SiYiSdkCamera.RecordNoCard:    return qsTr("SD card: not inserted")
                    case SiYiSdkCamera.RecordDataLoss:  return qsTr("SD card: data loss while recording")
                    case SiYiSdkCamera.RecordOn:        return qsTr("SD card: recording")
                    case SiYiSdkCamera.RecordOff:       return qsTr("SD card: ready")
                    default:                            return qsTr("SD card: unknown")
                    }
                }
                color: drawer._ok && (drawer.camera.sdCardMissing || drawer.camera.recordState === SiYiSdkCamera.RecordDataLoss) ? drawer._accent : "white"
            }
            Repeater {
                model: drawer._ok ? [
                    { type: 0, label: qsTr("Photo file names"), current: drawer.camera.photoNaming, show: drawer.camera.hasPhoto },
                    { type: 2, label: qsTr("Video file names"), current: drawer.camera.videoNaming, show: true }
                ] : []
                delegate: Column {
                    visible:    modelData.show && modelData.current >= 0
                    width:      body.width
                    spacing:    _unit * 0.3
                    QGCLabel { text: modelData.label; color: "white" }
                    SiYiSegmented {
                        width:   parent.width
                        accent:  drawer._accent
                        model:   [ { text: qsTr("Sequence number"), value: SiYiSdkCamera.NamingIndex }, { text: qsTr("Date & time"), value: SiYiSdkCamera.NamingTimestamp } ]
                        current: modelData.current
                        onActivated: drawer.camera.setFileNaming(modelData.type, value)
                    }
                }
            }
            Row {
                visible:    drawer._sdk
                width:      parent.width
                spacing:    _unit * 0.4
                SiYiActionButton {
                    width:   (parent.width - parent.spacing) / 2
                    text:    qsTr("Format SD card")
                    confirm: true
                    danger:  true
                    enabled: drawer._ok && !drawer.camera.recording
                    onTriggered: drawer.camera.formatSdCard()
                }
                SiYiActionButton {
                    width:   (parent.width - parent.spacing) / 2
                    text:    qsTr("Sync clock")
                    onTriggered: drawer.camera.syncTime(true)
                }
            }
            // Hidden once the camera has ignored a restart command (firmware without SDK soft restart)
            Row {
                visible:    drawer._sdk && drawer._canReboot
                width:      parent.width
                spacing:    _unit * 0.4
                SiYiActionButton {
                    width:   drawer._ok && drawer.camera.hasGimbal ? (parent.width - parent.spacing) / 2 : parent.width
                    text:    qsTr("Restart camera")
                    confirm: true
                    onTriggered: drawer.camera.reboot(true, false)
                }
                SiYiActionButton {
                    visible: drawer._ok && drawer.camera.hasGimbal
                    width:   (parent.width - parent.spacing) / 2
                    text:    qsTr("Restart gimbal")
                    confirm: true
                    onTriggered: drawer.camera.reboot(false, true)
                }
            }

            // ================= ABOUT ==================================================
            SiYiDrawerHeader { text: qsTr("About"); visible: drawer._ok }
            Grid {
                visible:        drawer._ok
                columns:        2
                columnSpacing:  _unit
                rowSpacing:     _unit * 0.15
                Repeater {
                    model: drawer._ok ? [
                        qsTr("Model"),           drawer.camera.model,
                        qsTr("Hardware ID"),     drawer.camera.hardwareId || "—",
                        qsTr("Camera firmware"), drawer.camera.cameraFirmware || "—",
                        qsTr("Gimbal firmware"), drawer.camera.gimbalFirmware || "—",
                        qsTr("Zoom firmware"),   drawer.camera.zoomFirmware || "—",
                        qsTr("Address"),         drawer.camera.ip,
                        qsTr("Protocol"),        drawer.camera.legacyProtocol ? qsTr("older SIYI protocol (TCP 37256)") : qsTr("SIYI SDK (UDP 37260)")
                    ] : []
                    QGCLabel {
                        text:   modelData
                        color:  index % 2 === 0 ? drawer._muted : "white"
                        font.pointSize: ScreenTools.smallFontPointSize
                    }
                }
            }
            Item { width: 1; height: _unit }
        }
    }

    // Colour at position p (0..1) of an evenly spaced list of colour stops
    function _ramp(stops, p) {
        var n = stops.length - 1
        var f = p * n
        var i = Math.min(Math.floor(f), n - 1)
        var t = f - i
        var a = Qt.lighter(stops[i], 1.0), b = Qt.lighter(stops[i + 1], 1.0)
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1)
    }

    // Live (main) stream: saved by the camera, used for recording after a restart.
    // Recording stream: applied now so it matches straight away (its encoding cannot be
    // changed through the SDK, so it keeps its own until the restart copies the live one).
    // Bitrates: the camera picks its own live bitrate; recording uses the manuals' rate.
    function _setVideo(height, enc) {
        var width = height === 720 ? 1280 : 1920
        var live = camera.mainCodec, rec = camera.recordCodec
        camera.setCodec(SiYiSdkCamera.StreamMain, enc, width, height, live.bitrate ? live.bitrate : (height === 720 ? 2000 : 4000))
        if (rec.height !== height) {
            camera.setCodec(SiYiSdkCamera.StreamRecord, rec.enc ? rec.enc : enc, width, height, camera.family === "R1" ? 12000 : 15000)
        }
    }

    function _codecText(c) {
        if (!c || c.width === undefined) return ""
        return (c.enc === 2 ? "H.265" : "H.264") + "  " + c.width + "×" + c.height
                + (c.fps ? "  " + c.fps + " fps" : "") + (c.bitrate ? "  " + (c.bitrate / 1000).toFixed(1) + " Mbps" : "")
    }
}
