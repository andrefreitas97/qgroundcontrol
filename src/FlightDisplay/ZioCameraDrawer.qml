/****************************************************************************
 *
 * Settings drawer for the Gremsy ZIO (Vehicle.zioCamera, MAVLink camera 101),
 * opened from the cog on the camera rail. Same look as SiYiCameraDrawer.
 *
 * Settings are Gremsy named values (PayloadSdk zio_sdk.h), limited to what the
 * ZIO camera settings menu offers (docs.gremsy.com, ZIO > Camera Settings Menu).
 * A row shows no selection until the ZIO has reported that value.
 *
 ****************************************************************************/

import QtQuick 2.12
import QtQuick.Controls 2.12

import QGroundControl 1.0

import QGroundControl.ScreenTools 1.0
import QGroundControl.Controls 1.0

Rectangle {
    id: drawer

    property var    camera:     null            // ZioCamera
    property var    overlay:    null            // SiYiCameraOverlay (gimbal helpers)
    property real   rightEdge:  parent ? parent.width : 0
    readonly property bool opened: _open

    readonly property real  _unit:      ScreenTools.defaultFontPixelHeight
    readonly property bool  _ok:        camera !== null && camera !== undefined && camera.connected
    readonly property bool  _apGimbal:  overlay !== null && overlay !== undefined && overlay._mavlinkGimbal
    readonly property color _accent:    "#c2e76b"
    readonly property color _muted:     Qt.rgba(1, 1, 1, 0.55)
    readonly property var   _s:         _ok ? camera.settings : ({})     // re-evaluates on settingsChanged
    property bool _open: false

    function open()  { _open = true;  if (_ok) camera.refreshAll() }
    function close() { _open = false }

    // Current value of a ZIO setting, -1 until reported
    function _v(name) { return _s[name] !== undefined ? _s[name] : -1 }
    // Setting values follow the ZIO's camera definition file (Gremsy_ZIO Payload_012.xml, ZIO 3.0.1),
    // which QGC downloads from the ZIO; Gremsy's PayloadSdk headers are out of date for several of them
    readonly property int  _ae: _v("C_V_AE")
    readonly property bool _hs: _v("C_V_HS") === 2      // high sensitivity: own gain / bright ranges
    // Long option lists for QGCOptionStepper (camera definition values)
    readonly property var  _shutterSpeeds: {
        var t = [ "1 s", "2/3 s", "1/2", "1/3", "1/4", "1/6", "1/8", "1/10", "1/15", "1/20", "1/30", "1/50", "1/60",
                  "1/90", "1/100", "1/125", "1/180", "1/250", "1/350", "1/500", "1/725", "1/1000", "1/1500", "1/2000",
                  "1/3000", "1/4000", "1/6000", "1/10000" ]
        var list = []
        for (var i = 0; i < t.length; i++) list.push({ text: t[i], value: 6 + i })     // C_V_SP 6 = 1 s .. 33 = 1/10000
        return list
    }
    readonly property var  _minShutterSpeeds: _shutterSpeeds.filter(function(o) { return o.value >= 13 && o.value <= 29 })  // C_V_MinSP 1/10 .. 1/2000
    readonly property var  _irisValues: [
        { text: "F2.0", value: 25 }, { text: "F2.2", value: 24 }, { text: "F2.4", value: 23 }, { text: "F2.6", value: 22 },
        { text: "F2.8", value: 21 }, { text: "F3.1", value: 20 }, { text: "F3.4", value: 19 }, { text: "F4.0", value: 17 },
        { text: "F5.2", value: 14 }, { text: "F6.8", value: 11 }, { text: "F7.3", value: 10 }, { text: "F8.7", value: 8 },
        { text: "F9.6", value: 7 },  { text: "F10",  value: 6 },  { text: "F11",  value: 5 }
    ]
    readonly property var  _gainValues: {       // 1 = 0 dB, 3 dB steps: to 48 dB with high sensitivity, 36 dB without
        var list = []
        for (var v = 1; v <= (_hs ? 17 : 13); v++) list.push({ text: ((v - 1) * 3) + " dB", value: v })
        return list
    }
    // Night mode (ICR, IR-cut filter removed: black and white, sees infrared): C_V_ICR 2 auto / 3 manual,
    // C_V_ICR_MAN 2 on / 3 off in manual. Shown as one control: 0 off, 1 on, 2 auto (-1 unknown)
    readonly property int  _icr: _v("C_V_ICR") === 2 ? 2
                               : (_v("C_V_ICR") === 3 ? (_v("C_V_ICR_MAN") === 2 ? 1 : (_v("C_V_ICR_MAN") === 3 ? 0 : -1)) : -1)
    function _setIcr(mode) {
        if (mode === 2) {
            camera.setSetting("C_V_ICR", 2)
            return
        }
        if (_v("C_V_ICR") !== 3) {
            camera.setSetting("C_V_ICR", 3)     // manual first, then on / off
        }
        camera.setSetting("C_V_ICR_MAN", mode === 1 ? 2 : 3)
    }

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
                text:       drawer.camera ? drawer.camera.model + qsTr(" camera") : ""
                color:      "white"
                font.bold:  true
                font.pointSize: ScreenTools.mediumFontPointSize
            }
            QGCLabel {
                text:   drawer._ok ? qsTr("MAVLink camera %1  •  connected").arg(drawer.camera.componentId) : qsTr("MAVLink  •  not responding")
                color:  drawer._ok ? "#34c759" : drawer._muted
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
                text:       qsTr("No answer from the ZIO over MAVLink. Check that it is powered and connected to a flight controller MAVLink port, and that ArduPilot forwards its messages (camera component 101).")
            }

            // ================= ZOOM & FOCUS ===========================================
            SiYiDrawerHeader { text: qsTr("Zoom & focus"); visible: drawer._ok }
            QGCLabel { visible: drawer._ok; text: qsTr("Zoom range"); color: "white" }
            SiYiSegmented {
                visible:    drawer._ok
                width:      parent.width
                accent:     drawer._accent
                // Super Resolution: Sony's mode, up to 30x, best image. Combine: optical + digital, up to 240x
                model: [
                    { text: qsTr("Super resolution 30×"), value: 2 },
                    { text: qsTr("Combine 240×"),         value: 0 }
                ]
                current:    drawer._v("C_V_ZM_MODE")
                onActivated: drawer.camera.setSetting("C_V_ZM_MODE", value)
            }
            QGCLabel { visible: drawer._ok; text: qsTr("Focus"); color: "white" }
            SiYiSegmented {
                visible:    drawer._ok
                width:      parent.width
                accent:     drawer._accent
                model: [
                    { text: qsTr("Auto"),     value: 1 },
                    { text: qsTr("One push"), value: 2 },     // focuses once, then holds
                    { text: qsTr("Manual"),   value: 0 }
                ]
                current:    drawer._v("C_V_FM")
                onActivated: drawer.camera.setSetting("C_V_FM", value)
            }
            // Auto focus: continuous, or only after each zoom change
            SiYiSegmented {
                visible:    drawer._ok && drawer._v("C_V_FM") === 1
                width:      parent.width
                accent:     drawer._accent
                model: [
                    { text: qsTr("Continuous"),   value: 0 },
                    { text: qsTr("Zoom trigger"), value: 2 }
                ]
                current:    drawer._v("C_V_FA")
                onActivated: drawer.camera.setSetting("C_V_FA", value)
            }
            // Manual focus: lens position 0..61440 (the ZIO's own scale)
            Row {
                visible:    drawer._ok && drawer._v("C_V_FM") === 0
                width:      parent.width
                spacing:    _unit * 0.4
                SiYiNumberField {
                    id:         focusValueField
                    width:      parent.width * 0.62
                    label:      qsTr("Focus value")
                    from:       0; to: 61440; decimals: 0
                    value:      Math.max(0, drawer._v("C_V_FV"))
                }
                SiYiActionButton {
                    width:      parent.width - focusValueField.width - parent.spacing
                    text:       qsTr("Set")
                    onTriggered: drawer.camera.setSetting("C_V_FV", Math.round(focusValueField.edited))
                }
            }
            SiYiActionButton {
                visible:    drawer._ok
                width:      parent.width
                text:       qsTr("Focus now")
                onTriggered: drawer.camera.autoFocus()
            }

            // ================= OBJECT DETECTION =======================================
            // TRACK_MODE (the ZIO's camera definition: "Object Detection"): 1 on, 0 off
            SiYiSwitchRow {
                visible:    drawer._ok
                text:       qsTr("Object detection")
                hint:       qsTr("The ZIO's automatic object detection, marked on its video")
                checked:    drawer._v("TRACK_MODE") === 1
                known:      drawer._v("TRACK_MODE") >= 0
                accent:     drawer._accent
                onToggled:  drawer.camera.setSetting("TRACK_MODE", on ? 1 : 0)
            }

            // ================= PHOTO ==================================================
            // The ZIO's interval capture (time lapse), used by the rail's photo button
            SiYiDrawerHeader { text: qsTr("Photo"); visible: drawer._ok }
            QGCLabel { visible: drawer._ok; text: qsTr("Photo mode"); color: "white" }
            SiYiSegmented {
                visible:    drawer._ok
                width:      parent.width
                accent:     drawer._accent
                enabled:    drawer._ok && !drawer.camera.timelapseRunning
                model: [
                    { text: qsTr("Single"),     value: 0 },
                    { text: qsTr("Time lapse"), value: 1 }
                ]
                current:    drawer._ok ? (drawer.camera.timelapse ? 1 : 0) : -1
                onActivated: drawer.camera.timelapse = (value === 1)
            }
            SiYiNumberField {
                visible:    drawer._ok && drawer.camera.timelapse
                enabled:    !(drawer._ok && drawer.camera.timelapseRunning)
                width:      parent.width
                label:      qsTr("Interval")
                unit:       qsTr("s")
                from:       1; to: 3600; decimals: 1
                value:      drawer._ok ? drawer.camera.timelapseInterval : 5
                onCommitted: drawer.camera.timelapseInterval = value
            }
            SiYiNumberField {
                visible:    drawer._ok && drawer.camera.timelapse
                enabled:    !(drawer._ok && drawer.camera.timelapseRunning)
                width:      parent.width
                label:      qsTr("Photos")
                from:       0; to: 9999; decimals: 0
                value:      drawer._ok ? drawer.camera.timelapseCount : 0
                onCommitted: drawer.camera.timelapseCount = Math.round(value)
            }
            QGCLabel {
                visible:    drawer._ok && drawer.camera.timelapse
                width:      parent.width
                wrapMode:   Text.WordWrap
                color:      drawer._ok && drawer.camera.timelapseRunning ? drawer._accent : drawer._muted
                font.pointSize: ScreenTools.smallFontPointSize
                text:       drawer._ok && drawer.camera.timelapseRunning
                            ? qsTr("Time lapse running. Press the photo button to stop it.")
                            : qsTr("The photo button starts it. 0 photos = until you press it again.")
            }

            // ================= IMAGE ==================================================
            SiYiDrawerHeader { text: qsTr("Image"); visible: drawer._ok }
            QGCLabel { visible: drawer._ok; text: qsTr("Defog"); color: "white" }
            SiYiSegmented {
                visible:    drawer._ok
                width:      parent.width
                accent:     drawer._accent
                // The ZIO menu only offers On / Off. Values from the ZIO's camera definition file
                // (3 off, 2 on, like flip), not PayloadSdk zio_sdk.h (0 / 1)
                model: [
                    { text: qsTr("Off"), value: 3 },
                    { text: qsTr("On"),  value: 2 }
                ]
                current:    drawer._v("C_V_DEFOG")
                onActivated: drawer.camera.setSetting("C_V_DEFOG", value)
            }
            // Defog strength: only used while defog is on (the camera definition excludes it when off)
            QGCLabel { visible: drawer._ok && drawer._v("C_V_DEFOG") === 2; text: qsTr("Defog level"); color: "white" }
            SiYiSegmented {
                visible:    drawer._ok && drawer._v("C_V_DEFOG") === 2
                width:      parent.width
                accent:     drawer._accent
                model: [
                    { text: qsTr("Lowest"), value: 0 },
                    { text: qsTr("Low"),    value: 1 },
                    { text: qsTr("Mid"),    value: 2 },
                    { text: qsTr("High"),   value: 3 }
                ]
                current:    drawer._v("C_V_DEFOG_LV")
                onActivated: drawer.camera.setSetting("C_V_DEFOG_LV", value)
            }
            QGCLabel { visible: drawer._ok; text: qsTr("Night mode (ICR)"); color: "white" }
            SiYiSegmented {
                visible:    drawer._ok
                width:      parent.width
                accent:     drawer._accent
                model: [
                    { text: qsTr("Off"),  value: 0 },
                    { text: qsTr("On"),   value: 1 },
                    { text: qsTr("Auto"), value: 2 }     // switches by itself when it gets dark
                ]
                current:    drawer._icr
                onActivated: drawer._setIcr(value)
            }
            QGCLabel {
                visible:    drawer._ok
                width:      parent.width
                wrapMode:   Text.WordWrap
                color:      drawer._muted
                font.pointSize: ScreenTools.smallFontPointSize
                text:       qsTr("Removes the infrared filter: black and white image that sees in the dark. Best with High sensitivity.")
            }
            // Auto: the light level where it switches (0..255, the ZIO's own scale)
            Row {
                visible:    drawer._ok && drawer._icr === 2
                width:      parent.width
                spacing:    _unit * 0.4
                SiYiNumberField {
                    id:         icrThresholdField
                    width:      parent.width * 0.62
                    label:      qsTr("Switch threshold")
                    from:       0; to: 255; decimals: 0
                    value:      Math.max(0, drawer._v("C_V_ICR_THR"))
                }
                SiYiActionButton {
                    width:      parent.width - icrThresholdField.width - parent.spacing
                    text:       qsTr("Set")
                    onTriggered: drawer.camera.setSetting("C_V_ICR_THR", Math.round(icrThresholdField.edited))
                }
            }
            SiYiSwitchRow {
                visible:    drawer._ok
                text:       qsTr("High sensitivity")
                hint:       qsTr("More gain for low light: brighter at night, more grain")
                checked:    drawer._hs
                known:      drawer._v("C_V_HS") >= 0
                accent:     drawer._accent
                onToggled:  drawer.camera.setSetting("C_V_HS", on ? 2 : 3)
            }
            QGCLabel { visible: drawer._ok; text: qsTr("White balance"); color: "white" }
            SiYiSegmented {
                visible:    drawer._ok
                width:      parent.width
                accent:     drawer._accent
                model: [
                    { text: qsTr("Auto"),    value: 0 },
                    { text: qsTr("Indoor"),  value: 1 },
                    { text: qsTr("Outdoor"), value: 2 }
                ]
                current:    drawer._v("C_V_WB")
                onActivated: drawer.camera.setSetting("C_V_WB", value)
            }
            SiYiSegmented {
                visible:    drawer._ok
                width:      parent.width
                accent:     drawer._accent
                model: [
                    { text: qsTr("One push"), value: 3 },     // measures once from the current scene
                    { text: qsTr("ATW"),      value: 4 },     // auto tracing: wider colour range than Auto
                    { text: qsTr("Manual"),   value: 5 }
                ]
                current:    drawer._v("C_V_WB")
                onActivated: drawer.camera.setSetting("C_V_WB", value)
            }
            // Manual white balance: red and blue gains (0..255)
            Row {
                visible:    drawer._ok && drawer._v("C_V_WB") === 5
                width:      parent.width
                spacing:    _unit * 0.4
                SiYiNumberField {
                    id:         redGainField
                    width:      parent.width * 0.62
                    label:      qsTr("Red gain")
                    from:       0; to: 255; decimals: 0
                    value:      Math.max(0, drawer._v("C_V_RGAIN"))
                }
                SiYiActionButton {
                    width:      parent.width - redGainField.width - parent.spacing
                    text:       qsTr("Set")
                    onTriggered: drawer.camera.setSetting("C_V_RGAIN", Math.round(redGainField.edited))
                }
            }
            Row {
                visible:    drawer._ok && drawer._v("C_V_WB") === 5
                width:      parent.width
                spacing:    _unit * 0.4
                SiYiNumberField {
                    id:         blueGainField
                    width:      parent.width * 0.62
                    label:      qsTr("Blue gain")
                    from:       0; to: 255; decimals: 0
                    value:      Math.max(0, drawer._v("C_V_BGAIN"))
                }
                SiYiActionButton {
                    width:      parent.width - blueGainField.width - parent.spacing
                    text:       qsTr("Set")
                    onTriggered: drawer.camera.setSetting("C_V_BGAIN", Math.round(blueGainField.edited))
                }
            }
            QGCLabel { visible: drawer._ok; text: qsTr("Exposure"); color: "white" }
            SiYiSegmented {
                visible:    drawer._ok
                width:      parent.width
                accent:     drawer._accent
                model: [
                    { text: qsTr("Full auto"), value: 0 },
                    { text: qsTr("Shutter"),   value: 10 },     // shutter speed priority
                    { text: qsTr("Iris"),      value: 11 }      // iris priority
                ]
                current:    drawer._ae
                onActivated: drawer.camera.setSetting("C_V_AE", value)
            }
            SiYiSegmented {
                visible:    drawer._ok
                width:      parent.width
                accent:     drawer._accent
                model: [
                    { text: qsTr("Gain"),      value: 14 },     // gain priority
                    { text: qsTr("Bright"),    value: 13 },
                    { text: qsTr("Manual"),    value: 3 }
                ]
                current:    drawer._ae
                onActivated: drawer.camera.setSetting("C_V_AE", value)
            }
            // Full auto: the slowest shutter the ZIO may pick (against motion blur in flight)
            QGCLabel { visible: drawer._ok && drawer._ae === 0; text: qsTr("Slowest shutter"); color: "white" }
            QGCOptionStepper {
                visible:    drawer._ok && drawer._ae === 0
                width:      parent.width
                accent:     drawer._accent
                model:      drawer._minShutterSpeeds
                current:    drawer._v("C_V_MinSP")
                onActivated: drawer.camera.setSetting("C_V_MinSP", value)
            }
            // Shutter priority / manual
            QGCLabel { visible: drawer._ok && (drawer._ae === 10 || drawer._ae === 3); text: qsTr("Shutter"); color: "white" }
            QGCOptionStepper {
                visible:    drawer._ok && (drawer._ae === 10 || drawer._ae === 3)
                width:      parent.width
                accent:     drawer._accent
                model:      drawer._shutterSpeeds
                current:    drawer._v("C_V_SP")
                onActivated: drawer.camera.setSetting("C_V_SP", value)
            }
            // Iris priority / manual
            QGCLabel { visible: drawer._ok && (drawer._ae === 11 || drawer._ae === 3); text: qsTr("Iris"); color: "white" }
            QGCOptionStepper {
                visible:    drawer._ok && (drawer._ae === 11 || drawer._ae === 3)
                width:      parent.width
                accent:     drawer._accent
                model:      drawer._irisValues
                current:    drawer._v("C_V_IrP")
                onActivated: drawer.camera.setSetting("C_V_IrP", value)
            }
            // Gain priority / manual: up to 48 dB with high sensitivity, 36 dB without (separate settings)
            QGCLabel { visible: drawer._ok && (drawer._ae === 14 || drawer._ae === 3); text: qsTr("Gain"); color: "white" }
            QGCOptionStepper {
                visible:    drawer._ok && (drawer._ae === 14 || drawer._ae === 3)
                width:      parent.width
                accent:     drawer._accent
                model:      drawer._gainValues
                current:    drawer._v(drawer._hs ? "C_V_GAIN_HS" : "C_V_GAIN_LS")
                onActivated: drawer.camera.setSetting(drawer._hs ? "C_V_GAIN_HS" : "C_V_GAIN_LS", value)
            }
            // Bright: 0..41 with high sensitivity, 0..37 without (separate settings)
            Row {
                visible:    drawer._ok && drawer._ae === 13
                width:      parent.width
                spacing:    _unit * 0.4
                SiYiNumberField {
                    id:         brightField
                    width:      parent.width * 0.62
                    label:      qsTr("Brightness")
                    from:       0; to: drawer._hs ? 41 : 37; decimals: 0
                    value:      Math.max(0, drawer._v(drawer._hs ? "C_V_BrP_HS" : "C_V_BrP_LS"))
                }
                SiYiActionButton {
                    width:      parent.width - brightField.width - parent.spacing
                    text:       qsTr("Set")
                    onTriggered: drawer.camera.setSetting(drawer._hs ? "C_V_BrP_HS" : "C_V_BrP_LS", Math.round(brightField.edited))
                }
            }
            SiYiSwitchRow {
                visible:    drawer._ok
                text:       qsTr("Flip image")
                hint:       qsTr("For a ZIO mounted upside down")
                checked:    drawer._v("C_V_FLIP") === 2
                known:      drawer._v("C_V_FLIP") >= 0
                accent:     drawer._accent
                onToggled:  drawer.camera.setSetting("C_V_FLIP", on ? 2 : 3)
            }
            // QGC's own flip of the ZIO stream on screen (was in the video selector's settings)
            SiYiSwitchRow {
                visible:    drawer._ok
                text:       qsTr("Flip video on screen")
                hint:       qsTr("In QGC only, not in the recording. \"Flip image\" above flips the camera itself")
                checked:    QGroundControl.settingsManager.videoSettings.videoFlip_GimbalZIO.rawValue === true
                accent:     drawer._accent
                onToggled:  QGroundControl.settingsManager.videoSettings.videoFlip_GimbalZIO.rawValue = on
            }
            SiYiSwitchRow {
                visible:    drawer._ok
                text:       qsTr("Freeze image")
                hint:       qsTr("Holds the current picture on the video until turned off")
                checked:    drawer._v("C_V_FREEZE") === 2
                known:      drawer._v("C_V_FREEZE") >= 0
                accent:     drawer._accent
                onToggled:  drawer.camera.setSetting("C_V_FREEZE", on ? 2 : 3)
            }
            // On-screen display drawn into the video by the ZIO (also on the Ethernet stream QGC shows).
            // OSD_MODE (Gremsy PayloadSdk): 0 off, 1 debug, 2 status
            QGCLabel { visible: drawer._ok; text: qsTr("On-screen display"); color: "white" }
            SiYiSegmented {
                visible:    drawer._ok
                width:      parent.width
                accent:     drawer._accent
                model: [
                    { text: qsTr("Off"),    value: 0 },
                    { text: qsTr("Status"), value: 2 },
                    { text: qsTr("Debug"),  value: 1 }
                ]
                current:    drawer._v("OSD_MODE")
                onActivated: drawer.camera.setSetting("OSD_MODE", value)
            }

            // ================= GIMBAL =================================================
            SiYiDrawerHeader { text: qsTr("Gimbal"); visible: drawer._ok }
            QGCLabel { visible: drawer._ok; text: qsTr("Yaw"); color: "white" }
            // Through ArduPilot when it controls the gimbal (same as the RC Mount Lock switch),
            // otherwise the ZIO's own mode
            SiYiSegmented {
                visible:    drawer._ok && drawer._apGimbal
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
                visible:    drawer._ok && !drawer._apGimbal
                width:      parent.width
                accent:     drawer._accent
                model: [
                    { text: qsTr("Follow"),  value: 2 },
                    { text: qsTr("Lock"),    value: 1 },
                    { text: qsTr("Mapping"), value: 3 }     // points straight down
                ]
                current:    drawer._v("GB_MODE")
                onActivated: drawer.camera.setSetting("GB_MODE", value)
            }
            // With ArduPilot driving the gimbal: the ZIO's own mapping mode (ArduPilot's aiming may override it)
            SiYiSwitchRow {
                visible:    drawer._ok && drawer._apGimbal
                text:       qsTr("Mapping mode")
                hint:       qsTr("The ZIO points straight down. ArduPilot's RC aiming may override it")
                checked:    drawer._v("GB_MODE") === 3
                known:      drawer._v("GB_MODE") >= 0
                accent:     drawer._accent
                onToggled:  drawer.camera.setSetting("GB_MODE", on ? 3 : 2)
            }
            // GB_MODE: 4 = return home (centre), 0 = motors off
            Row {
                visible:    drawer._ok
                width:      parent.width
                spacing:    _unit * 0.4
                SiYiActionButton {
                    width:      (parent.width - parent.spacing) / 2
                    text:       qsTr("Reset gimbal (center)")
                    onTriggered: drawer.camera.resetGimbal()
                }
                SiYiActionButton {
                    readonly property bool motorsOff: drawer._v("GB_MODE") === 0
                    width:      (parent.width - parent.spacing) / 2
                    text:       motorsOff ? qsTr("Gimbal motors on") : qsTr("Gimbal motors off")
                    confirm:    !motorsOff
                    danger:     !motorsOff
                    onTriggered: drawer.camera.setSetting("GB_MODE", motorsOff ? 2 : 0)
                }
            }
            QGCLabel {
                visible:    drawer._ok && drawer._v("GB_MODE") === 0
                width:      parent.width
                wrapMode:   Text.WordWrap
                color:      "#ff6b5e"
                font.pointSize: ScreenTools.smallFontPointSize
                text:       qsTr("Gimbal motors are off: the camera hangs loose")
            }
            QGCLabel {
                visible:    drawer._ok
                width:      parent.width
                wrapMode:   Text.WordWrap
                color:      drawer._muted
                font.pointSize: ScreenTools.smallFontPointSize
                text:       drawer._apGimbal
                            ? qsTr("Follow: the camera turns with the drone. Lock: it holds its compass heading. Aiming stays on the RC.")
                            : qsTr("Set directly on the ZIO (no autopilot gimbal detected). Aiming stays on the RC.")
            }

            // ================= STORAGE ================================================
            SiYiDrawerHeader { text: qsTr("Storage & system"); visible: drawer._ok }
            QGCLabel {
                visible:    drawer._ok
                text: {
                    if (!drawer._ok) return ""
                    switch (drawer.camera.storageStatus) {
                    case 0:  return qsTr("SD card: not inserted")
                    case 1:  return qsTr("SD card: not formatted")
                    case 2:  return qsTr("SD card: %1 GB free of %2 GB").arg((drawer.camera.storageFreeMiB / 1024).toFixed(1)).arg((drawer.camera.storageTotalMiB / 1024).toFixed(1))
                    case 3:  return qsTr("SD card: not supported")
                    default: return qsTr("SD card: unknown")
                    }
                }
                color: drawer._ok && drawer.camera.storageStatus === 0 ? drawer._accent : "white"
            }
            QGCLabel {
                visible:    drawer._ok && drawer.camera.recording
                text:       qsTr("Recording")
                color:      "#ff3b30"
            }
            // Both done by the ZIO, each needs a second tap to confirm
            Row {
                visible:    drawer._ok
                width:      parent.width
                spacing:    _unit * 0.4
                SiYiActionButton {
                    width:   (parent.width - parent.spacing) / 2
                    text:    qsTr("Format SD card")
                    confirm: true
                    danger:  true
                    enabled: drawer._ok && !drawer.camera.recording && drawer.camera.storageStatus !== 0
                    onTriggered: drawer.camera.formatStorage()
                }
                SiYiActionButton {
                    width:   (parent.width - parent.spacing) / 2
                    text:    qsTr("Reset camera settings")
                    confirm: true
                    onTriggered: drawer.camera.resetSettings()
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
                        qsTr("Model"),      drawer.camera.model,
                        qsTr("Vendor"),     drawer.camera.vendor || "—",
                        qsTr("Payload app"), drawer.camera.firmware ? "v" + drawer.camera.firmware : "—",
                        qsTr("Gimbal firmware"), drawer.camera.gimbalFirmware ? "v" + drawer.camera.gimbalFirmware : "—",
                        qsTr("Connection"), qsTr("MAVLink, camera component %1").arg(drawer.camera.componentId)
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
}
