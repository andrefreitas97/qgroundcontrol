/****************************************************************************
 *
 * SiYi camera controls over the video (official SIYI SDK, see SiYiSdkCamera).
 *
 *  - status pill (top centre): camera, REC timer, zoom, gimbal angles, warnings
 *  - right rail: settings, zoom (+ / slider / -), centre, point down, photo, record,
 *    thermal measurement tools
 *  - thermal temperature overlay (global min/max, tap point, drag box)
 *  - settings drawer (SiYiCameraDrawer)
 *
 ****************************************************************************/

import QtQuick 2.12
import QtQuick.Controls 2.12

import QGroundControl 1.0
import QGroundControl.ScreenTools 1.0
import QGroundControl.Controls 1.0

import SiYi.Object 1.0

Item {
    id: root

    property var    camera:             SiYi.activeCamera          // SiYiSdkCamera or null
    property var    gimbalController:   null                        // vehicle.gimbalController (MAVLink), optional
    property real   rightInset:         ScreenTools.defaultFontPixelWidth   // keep clear of right-side panels
    property real   topInset:           ScreenTools.defaultFontPixelHeight / 2
    property real   bottomInset:        ScreenTools.defaultFontPixelHeight / 2   // keep the drawer above bottom panels
    property real   videoAspectRatio:   QGroundControl.videoManager ? QGroundControl.videoManager.aspectRatio : 16 / 9
    property bool   subStream:          false                       // ZT6 sub stream on screen (not the main one)

    readonly property bool  _hasCamera:     camera !== null && camera !== undefined
    readonly property bool  _connected:     _hasCamera && camera.connected
    readonly property real  _unit:          ScreenTools.defaultFontPixelHeight
    readonly property color _surface:       Qt.rgba(0.05, 0.06, 0.07, 0.62)
    readonly property color _accent:        "#ffcf3d"
    readonly property color _recRed:        "#ff3b30"
    readonly property bool  _mavlinkGimbal: gimbalController !== null && gimbalController !== undefined
                                            && gimbalController.activeGimbal !== null && gimbalController.activeGimbal !== undefined

    // For other fly view panels sharing the screen (follow rail flyout): FlyViewWidgetLayer
    // keeps only one of them open at a time. Covers the settings drawer and the thermal tool
    // menu; closing the menu only hides the list, the picked thermal tool stays active.
    readonly property bool settingsOpen: drawer.opened || thermalMenu.visible
    function closeSettings() {
        drawer.close()
        thermalMenu.visible = false
    }

    // Thermal measurement tool picked on the rail: "", "global", "point", "box"
    property string thermalTool: ""

    visible: _hasCamera

    onCameraChanged: {
        drawer.close()
        thermalTool = ""
        railCollapsed = false
        collapseTimer.restart()
    }

    // ------------------------------------------------------------------
    // Auto-collapse: after a while without touching the rail it shrinks to a small
    // tab at the screen edge; tapping the tab brings it back. Never while the
    // settings drawer or the thermal menu is open.
    property bool railCollapsed: false
    readonly property int _collapseAfterMs: 10000
    function _railTouched() {
        railCollapsed = false
        collapseTimer.restart()
    }
    Timer {
        id:         collapseTimer
        interval:   root._collapseAfterMs
        running:    root.visible && !root.railCollapsed && !drawer.opened && !thermalMenu.visible
        onTriggered: root.railCollapsed = true
    }

    function _fmtTime(seconds) {
        var m = Math.floor(seconds / 60), s = seconds % 60
        var h = Math.floor(m / 60); m = m % 60
        return (h > 0 ? h + ":" + (m < 10 ? "0" : "") : "") + m + ":" + (s < 10 ? "0" : "") + s
    }
    function _signed(v) { return (v > 0 ? "+" : (v < 0 ? "−" : "")) + Math.abs(v).toFixed(0) }

    function centerGimbal() {
        if (_mavlinkGimbal) gimbalController.centerGimbal()
        else camera.center(SiYiSdkCamera.CenterReturn)
    }
    function pointDown() {
        if (_mavlinkGimbal) gimbalController.sendPitchBodyYaw(-90, 0)
        else camera.center(SiYiSdkCamera.DownOnly)
    }
    // Follow / Lock while ArduPilot drives the gimbal: sets ArduPilot's yaw lock (like the RC
    // "Mount Lock" switch). The gimbal's own motion mode would be overwritten by ArduPilot.
    readonly property bool  _yawLock:       _mavlinkGimbal && gimbalController.activeGimbal.yawLock
    function setYawLock(lock) {
        if (_mavlinkGimbal) gimbalController.setRcYawLock(lock)
    }

    // ------------------------------------------------------------------
    // Thermal overlay (below the controls so taps on buttons win)
    SiYiThermalOverlay {
        id:                 thermalOverlay
        anchors.fill:       parent
        subStream:          root.subStream
        camera:             root.camera
        tool:               root.thermalTool
        videoAspectRatio:   root.videoAspectRatio
        topReserve:         statusPill.y + statusPill.height + _unit * 3
        visible:            root._connected && camera.hasThermal
    }

    // ------------------------------------------------------------------
    // Status pill
    Rectangle {
        id:                         statusPill
        anchors.top:                parent.top
        anchors.topMargin:          root.topInset
        anchors.horizontalCenter:   parent.horizontalCenter
        height:                     _unit * 1.9
        width:                      statusRow.width + _unit * 1.2
        radius:                     height / 2
        color:                      root._surface

        Row {
            id:                 statusRow
            anchors.centerIn:   parent
            spacing:            _unit * 0.7

            Rectangle {     // link dot
                width: _unit * 0.55; height: width; radius: width / 2
                anchors.verticalCenter: parent.verticalCenter
                color: root._connected ? "#34c759" : "#8e8e93"
            }
            QGCLabel {
                anchors.verticalCenter: parent.verticalCenter
                text:   root._hasCamera ? (root._connected ? camera.model : camera.role + qsTr(" not responding")) : ""
                color:  "white"
                font.bold: true
            }
            Rectangle {     // REC badge
                visible:    root._connected && camera.recording
                anchors.verticalCenter: parent.verticalCenter
                height:     _unit * 1.3
                width:      recRow.width + _unit * 0.8
                radius:     height / 2
                color:      root._recRed
                Row {
                    id: recRow
                    anchors.centerIn: parent
                    spacing: _unit * 0.3
                    Rectangle {
                        width: _unit * 0.45; height: width; radius: width / 2; color: "white"
                        anchors.verticalCenter: parent.verticalCenter
                        SequentialAnimation on opacity {
                            running: root._connected && camera.recording
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.2; duration: 600 }
                            NumberAnimation { to: 1.0; duration: 600 }
                        }
                    }
                    QGCLabel {
                        text: "REC " + root._fmtTime(root._connected ? camera.recordingSeconds : 0)
                        color: "white"; font.bold: true
                        font.family: ScreenTools.fixedFontFamily
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
            QGCLabel {
                visible:    root._connected && camera.hasZoom
                anchors.verticalCenter: parent.verticalCenter
                text:       root._connected ? (camera.zoomAvailable ? camera.zoom.toFixed(1) + "×" : qsTr("4K · no zoom")) : ""
                color:      "white"
                font.family: ScreenTools.fixedFontFamily
            }
            QGCLabel {
                visible:    root._connected && camera.hasGimbal && camera.attitudeValid
                anchors.verticalCenter: parent.verticalCenter
                text:       root._connected ? qsTr("P %1°  Y %2°").arg(root._signed(camera.pitch)).arg(root._signed(camera.yaw)) : ""
                color:      "white"
                font.family: ScreenTools.fixedFontFamily
            }
            Row {
                visible:    root._connected && (camera.sdCardMissing || camera.recordState === SiYiSdkCamera.RecordDataLoss)
                spacing:    _unit * 0.25
                anchors.verticalCenter: parent.verticalCenter
                QGCColoredImage {
                    anchors.verticalCenter: parent.verticalCenter
                    width:      _unit * 0.9
                    height:     width
                    source:     "/InstrumentValueIcons/exclamation-solid.svg"
                    color:      root._accent
                }
                QGCLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    text:       root._connected && camera.sdCardMissing ? qsTr("No SD card") : qsTr("SD data loss")
                    color:      root._accent
                    font.bold:  true
                }
            }
        }
    }

    // ------------------------------------------------------------------
    // Toast
    Rectangle {
        id:                         toast
        anchors.top:                statusPill.bottom
        anchors.topMargin:          _unit * 0.5
        anchors.horizontalCenter:   parent.horizontalCenter
        width:                      toastLabel.width + _unit * 1.6
        height:                     toastLabel.height + _unit * 0.8
        radius:                     _unit * 0.5
        color:                      _level === SiYiSdkCamera.NoticeError ? Qt.rgba(0.75, 0.12, 0.1, 0.9)
                                  : _level === SiYiSdkCamera.NoticeWarning ? Qt.rgba(0.75, 0.5, 0.0, 0.9)
                                  : _level === SiYiSdkCamera.NoticeSuccess ? Qt.rgba(0.12, 0.5, 0.22, 0.9)
                                  : root._surface
        opacity:                    0
        visible:                    opacity > 0
        property int _level: 0

        QGCLabel { id: toastLabel; anchors.centerIn: parent; color: "white" }

        SequentialAnimation {
            id: toastAnim
            NumberAnimation { target: toast; property: "opacity"; to: 1; duration: 120 }
            PauseAnimation  { duration: 2600 }
            NumberAnimation { target: toast; property: "opacity"; to: 0; duration: 400 }
        }
        function show(text, level) {
            toastLabel.text = text
            _level = level
            toastAnim.restart()
        }
    }
    Connections {
        target:         root._hasCamera ? root.camera : null
        ignoreUnknownSignals: true
        function onNotice(text, level) { toast.show(text, level) }
    }
    Connections {
        target:         root._mavlinkGimbal ? root.gimbalController : null
        ignoreUnknownSignals: true
        function onRcYawLockResult(lock, accepted) {
            if (accepted)
                toast.show(lock ? qsTr("Gimbal yaw: Lock (holds its heading)") : qsTr("Gimbal yaw: Follow (turns with the drone)"), SiYiSdkCamera.NoticeSuccess)
            else
                toast.show(qsTr("This ArduPilot version can't switch Follow/Lock from the GCS. Use the RC Mount Lock switch (RCx_OPTION 163)."), SiYiSdkCamera.NoticeWarning)
        }
    }

    // ------------------------------------------------------------------
    // Right rail
    //
    // Fits the height available (Herelink screens are short): one column if it
    // fits, otherwise two columns side by side (zoom | gimbal + capture), then
    // without captions, then scaled down (>= 70%).
    // Heights are computed from the layout constants below, not measured, so the
    // choice never feeds back into itself.
    readonly property real  _railTop:       statusPill.y + statusPill.height + _unit * 0.5
    // bottomInset keeps the rail above QGC's telemetry bar, which is wide on small screens
    readonly property real  _railBottom:    height - Math.max(_unit * 0.5, bottomInset)
    readonly property real  _railAvail:     _railBottom - _railTop - _unit * 0.8               // minus rail padding
    readonly property real  _btnU:          ScreenTools.isMobile ? 2.2 : 2.0     // button size in text heights
    readonly property real  _recU:          _btnU          // record button: same size as the others
    readonly property real  _spU:           0.35
    readonly property real  _zoomSpU:       0.2
    readonly property real  _capH:          captionProbe.implicitHeight
    readonly property bool  _showZoom:      _connected && camera.hasZoom
    readonly property bool  _showGimbal:    _connected && camera.hasGimbal
    readonly property bool  _showPhoto:     _connected && camera.hasPhoto
    // Thermal tools only while a thermal image is on screen (split or thermal view)
    readonly property bool  _showThermal:   _connected && camera.hasThermal && thermalOverlay.thermalVisible
    on_ShowThermalChanged: {
        if (!_showThermal) {
            thermalTool = ""            // also stops any running measurement
            thermalMenu.visible = false
        }
    }

    // Height in pixels of the zoom side (A) and the action side (B) for a layout
    // Zoom slider between zoom in / zoom out (test). Set to false to remove it again.
    readonly property bool  _zoomSliderEnabled: true
    function _colA(s, sliderU) {
        var u = _unit * s, h = _btnU * u                                    // cog
        if (_showZoom) h += _spU * u + 2 * _btnU * u + _zoomSpU * u         // zoom in, zoom out
        if (_showZoom && _zoomSliderEnabled) h += _zoomSpU * u + sliderU * u
        return h
    }
    function _colB(captions, s, twoCol) {
        var u = _unit * s, cap = captions ? _capH : 0, n = 0, h = 0
        if (_showGimbal) { h += 2 * (_btnU * u + cap); n += 2 }               // Center, Down
        if (_showGimbal && !twoCol) { h += 1; n += 1 }                        // separator above them
        h += 1; n += 1                                                        // separator
        if (_showPhoto) { h += _btnU * u; n += 1 }
        h += _recU * u; n += 1                                                // record
        if (_showThermal) { h += 1 + _btnU * u; n += 2 }                      // separator, thermometer
        return h + (n - 1) * _spU * u
    }
    readonly property var _railLayout: {
        var avail = _railAvail
        var gap = _spU * _unit
        if (_colA(1, 5) + gap + _colB(true, 1, false) <= avail)     return { twoCol: false, captions: true,  sliderU: 5,   scale: 1 }
        if (Math.max(_colA(1, 5), _colB(true, 1, true)) <= avail)  return { twoCol: true,  captions: true,  sliderU: 5,   scale: 1 }
        if (Math.max(_colA(1, 3.5), _colB(false, 1, true)) <= avail) return { twoCol: true, captions: false, sliderU: 3.5, scale: 1 }
        var need = Math.max(_colA(1, 3), _colB(false, 1, true))
        return { twoCol: true, captions: false, sliderU: 3, scale: Math.max(0.7, Math.min(1, avail / need)) }
    }
    readonly property real  _railScale: _railLayout.scale
    readonly property real  _railU:     _unit * _railScale

    QGCLabel {      // measures the caption height used under Center / Down
        id:             captionProbe
        visible:        false
        text:           "Ag"
        font.pointSize: ScreenTools.smallFontPointSize * 0.9
    }

    Rectangle {
        id:                     rail
        anchors.right:          parent.right
        anchors.rightMargin:    root.rightInset
        // centred in the space below the status pill
        y:                      root._railTop + Math.max(0, (root._railBottom - root._railTop - height) / 2)
        width:                  railGrid.width + _railU * 0.6
        height:                 railGrid.height + _railU * 0.8
        radius:                 Math.min(width, height) / 2
        color:                  root._surface
        opacity:                root.railCollapsed ? 0 : 1
        visible:                opacity > 0
        Behavior on opacity { NumberAnimation { duration: 180 } }

        // Sees every press on the rail (keeps it open) and lets it through to the buttons
        MouseArea {
            anchors.fill:   parent
            z:              10
            onPressed:      { root._railTouched(); mouse.accepted = false }
        }

        Grid {
            id:                     railGrid
            anchors.centerIn:       parent
            columns:                root._railLayout.twoCol ? 2 : 1
            rowSpacing:             _railU * root._spU
            columnSpacing:          _railU * root._spU
            horizontalItemAlignment: Grid.AlignHCenter
            verticalItemAlignment:  Grid.AlignVCenter

            // ---- Side A: settings + zoom -------------------------------------
            Column {
                id:         railColumnA
                spacing:    _railU * root._spU

                SiYiRailButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    diameter:   root._btnU * _railU
                    iconSource: "/InstrumentValueIcons/cog.svg"
                    checked:    drawer.opened
                    accent:     root._accent
                    onClicked:  drawer.opened ? drawer.close() : drawer.open()
                }

                Item {      // zoom controls; a tap while disabled explains why
                    visible:    root._showZoom
                    width:      zoomColumn.width
                    height:     zoomColumn.height
                    anchors.horizontalCenter: parent.horizontalCenter
                    Column {
                        id:         zoomColumn
                        enabled:    root._connected && camera.zoomAvailable
                        opacity:    enabled ? 1 : 0.35
                        spacing:    _railU * root._zoomSpU
                        anchors.horizontalCenter: parent.horizontalCenter

                        SiYiRailButton {
                            id:         zoomInButton
                            anchors.horizontalCenter: parent.horizontalCenter
                            diameter:   root._btnU * _railU
                            iconSource: "/InstrumentValueIcons/zoom-in.svg"
                            accent:     root._accent
                            onPressedChanged: { zoomSlider.cancelHold(); pressed ? camera.zoomIn() : camera.zoomStop() }
                        }
                        // Drag to a zoom level; sent as absolute zoom (0x0F) when released.
                        // The handle follows the camera's zoom, except while dragging and
                        // after release until the camera arrives at the target (or stops
                        // moving short of it), so it does not jump back and forth.
                        Slider {
                            id:             zoomSlider
                            visible:        root._zoomSliderEnabled
                            anchors.horizontalCenter: parent.horizontalCenter
                            orientation:    Qt.Vertical
                            height:         _railU * root._railLayout.sliderU
                            width:          _railU * 1.6
                            from:           1
                            to:             root._connected && camera.maxZoom > 1 ? camera.maxZoom : 6
                            stepSize:       0.1
                            snapMode:       Slider.SnapAlways
                            value:          1
                            readonly property real cameraZoom: root._connected ? camera.zoom : 1
                            property real _target: -1           // zoom sent on release, until reached
                            function follow() {
                                if (pressed) return
                                if (_target >= 0) {
                                    if (Math.abs(cameraZoom - _target) > 0.15) return   // still on its way
                                    cancelHold()
                                }
                                value = cameraZoom
                            }
                            function cancelHold() {
                                _target = -1
                                stalled.stop()
                                giveUp.stop()
                            }
                            onCameraZoomChanged: {
                                if (_target >= 0) stalled.restart()     // still moving
                                follow()
                            }
                            onToChanged:         follow()
                            Component.onCompleted: follow()
                            onPressedChanged: {
                                if (pressed) {
                                    cancelHold()
                                } else {
                                    _target = value
                                    camera.setZoom(value)
                                    stalled.restart()
                                    giveUp.restart()
                                }
                            }
                            // Camera stopped changing before reaching the target (e.g. its limit)
                            Timer {
                                id:         stalled
                                interval:   2500
                                onTriggered: { zoomSlider.cancelHold(); zoomSlider.follow() }
                            }
                            // Never hold longer than this
                            Timer {
                                id:         giveUp
                                interval:   10000
                                onTriggered: { zoomSlider.cancelHold(); zoomSlider.follow() }
                            }
                            background: Rectangle {
                                x: zoomSlider.leftPadding + zoomSlider.availableWidth / 2 - width / 2
                                y: zoomSlider.topPadding
                                width: _railU * 0.22; height: zoomSlider.availableHeight
                                radius: width / 2
                                color: Qt.rgba(1, 1, 1, 0.25)
                                Rectangle {
                                    width: parent.width; radius: width / 2
                                    anchors.bottom: parent.bottom
                                    height: (1 - zoomSlider.visualPosition) * parent.height
                                    color: root._accent
                                }
                            }
                            handle: Rectangle {
                                x: zoomSlider.leftPadding + zoomSlider.availableWidth / 2 - width / 2
                                y: zoomSlider.topPadding + zoomSlider.visualPosition * (zoomSlider.availableHeight - height)
                                width: _railU * 0.9; height: width; radius: width / 2
                                color: "white"
                                border.color: root._accent; border.width: zoomSlider.pressed ? 3 : 0
                            }
                            // Value bubble to the left of the handle while dragging
                            Rectangle {
                                visible:    zoomSlider.pressed
                                x:          -width - _unit * 0.4
                                y:          zoomSlider.handle.y + (zoomSlider.handle.height - height) / 2
                                width:      bubbleText.width + _unit * 0.8
                                height:     bubbleText.height + _unit * 0.4
                                radius:     height / 2
                                color:      root._surface
                                QGCLabel {
                                    id:                 bubbleText
                                    anchors.centerIn:   parent
                                    text:               zoomSlider.value.toFixed(1) + "\u00d7"
                                    color:              "white"
                                }
                            }
                        }
                        SiYiRailButton {
                            anchors.horizontalCenter: parent.horizontalCenter
                            diameter:   root._btnU * _railU
                            iconSource: "/InstrumentValueIcons/zoom-out.svg"
                            accent:     root._accent
                            onPressedChanged: { zoomSlider.cancelHold(); pressed ? camera.zoomOut() : camera.zoomStop() }
                        }
                    }
                    MouseArea {
                        anchors.fill:   parent
                        visible:        !zoomColumn.enabled
                        onClicked:      toast.show(qsTr("No digital zoom while recording in 4K. Choose 2K or lower in camera settings."), SiYiSdkCamera.NoticeWarning)
                    }
                }
            }

            // ---- Side B: gimbal, capture, thermal ----------------------------
            Column {
                id:         railColumnB
                spacing:    _railU * root._spU

                Rectangle { visible: root._showGimbal && !root._railLayout.twoCol; width: _railU * 1.6; height: 1; color: Qt.rgba(1,1,1,0.2); anchors.horizontalCenter: parent.horizontalCenter }
                SiYiRailButton {
                    id:         centerButton
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible:    root._showGimbal
                    diameter:   root._btnU * _railU
                    iconSource: "/InstrumentValueIcons/target.svg"
                    text:       root._railLayout.captions ? qsTr("Center") : ""
                    onClicked:  root.centerGimbal()
                }
                SiYiRailButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible:    root._showGimbal
                    diameter:   root._btnU * _railU
                    iconSource: "/InstrumentValueIcons/arrow-thick-down.svg"
                    text:       root._railLayout.captions ? qsTr("Down") : ""
                    onClicked:  root.pointDown()
                }

                Rectangle { width: _railU * 1.6; height: 1; color: Qt.rgba(1,1,1,0.2); anchors.horizontalCenter: parent.horizontalCenter }
                SiYiRailButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible:    root._showPhoto
                    diameter:   root._btnU * _railU
                    iconSource: "/InstrumentValueIcons/camera.svg"
                    onClicked:  camera.takePhoto()
                }
                Item {      // Record: same footprint as the other buttons, symbol sized like their icons
                    id:         recordButton
                    width:      _railU * root._recU
                    height:     width
                    anchors.horizontalCenter: parent.horizontalCenter
                    enabled:    root._connected
                    opacity:    enabled ? 1 : 0.35
                    readonly property bool rec: root._connected && camera.recording

                    Rectangle {     // pressed feedback, like SiYiRailButton
                        anchors.fill:   parent
                        radius:         width / 2
                        color:          recMouse.pressed ? Qt.rgba(1, 1, 1, 0.28) : "transparent"
                    }
                    Rectangle {     // ring: same size as the other icons (half the button)
                        id:             recRing
                        anchors.centerIn: parent
                        width:          parent.width * 0.5
                        height:         width
                        radius:         width / 2
                        color:          "transparent"
                        border.color:   "white"
                        border.width:   Math.max(1.5, width * 0.09)
                    }
                    Rectangle {     // red dot, square while recording
                        anchors.centerIn: parent
                        width:  recordButton.rec ? recRing.width * 0.42 : recRing.width * 0.66
                        height: width
                        radius: recordButton.rec ? width * 0.18 : width / 2
                        color:  root._recRed
                        Behavior on width  { NumberAnimation { duration: 120 } }
                        Behavior on radius { NumberAnimation { duration: 120 } }
                    }
                    MouseArea {
                        id:             recMouse
                        anchors.fill:   parent
                        anchors.margins: -ScreenTools.defaultFontPixelHeight * 0.15
                        onClicked:      camera.toggleRecording()
                    }
                }

                Rectangle { visible: root._showThermal; width: _railU * 1.6; height: 1; color: Qt.rgba(1,1,1,0.2); anchors.horizontalCenter: parent.horizontalCenter }
                SiYiRailButton {
                    id:         thermalButton
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible:    root._showThermal
                    diameter:   root._btnU * _railU
                    iconSource: "/InstrumentValueIcons/thermometer.svg"
                    checked:    thermalMenu.visible || root.thermalTool !== ""
                    accent:     root._accent
                    onClicked:  thermalMenu.visible = !thermalMenu.visible
                }
            }
        }
    }

    // Collapsed rail: a small tab at the screen edge (red dot while recording)
    Rectangle {
        id:                     railTab
        anchors.right:          parent.right
        anchors.rightMargin:    root.rightInset
        y:                      rail.y + (rail.height - height) / 2
        width:                  _unit * 1.5
        height:                 _unit * 3.4
        radius:                 width / 2
        color:                  root._surface
        opacity:                root.railCollapsed ? 1 : 0
        visible:                opacity > 0
        Behavior on opacity { NumberAnimation { duration: 180 } }

        Rectangle {
            visible:            root._connected && camera.recording
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top:        parent.top
            anchors.topMargin:  _unit * 0.4
            width:              _unit * 0.5
            height:             width
            radius:             width / 2
            color:              root._recRed
        }
        QGCColoredImage {
            anchors.centerIn:   parent
            width:              parent.width * 0.75
            height:             width
            sourceSize.height:  height
            source:             "/InstrumentValueIcons/cheveron-left.svg"
            color:              "white"
        }
        MouseArea {
            anchors.fill:       parent
            anchors.margins:    -_unit * 0.5        // easy to hit on a small screen
            onClicked:          root._railTouched()
        }
    }

    // Thermal tool flyout, to the left of the rail
    Rectangle {
        id:             thermalMenu
        visible:        false
        anchors.right:  rail.left
        anchors.rightMargin: _unit * 0.5
        y:              Math.min(rail.y + rail.height - height, parent.height - height - _unit)
        width:          thermalMenuColumn.width + _unit
        height:         thermalMenuColumn.height + _unit
        radius:         _unit * 0.6
        color:          root._surface

        Column {
            id:                 thermalMenuColumn
            anchors.centerIn:   parent
            spacing:            _unit * 0.3
            Repeater {
                model: [
                    { tool: "global", label: qsTr("Hottest / coldest") },
                    { tool: "point",  label: qsTr("Tap a point") },
                    { tool: "box",    label: qsTr("Drag a box") },
                    { tool: "",       label: qsTr("Off") }
                ]
                delegate: Rectangle {
                    width:  _unit * 9
                    height: _unit * 2
                    radius: _unit * 0.4
                    color:  root.thermalTool === modelData.tool ? Qt.rgba(1, 0.81, 0.24, 0.25)
                                                               : (toolMouse.pressed ? Qt.rgba(1,1,1,0.15) : "transparent")
                    border.width: root.thermalTool === modelData.tool ? 1 : 0
                    border.color: root._accent
                    QGCLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        x: _unit * 0.6
                        text: modelData.label
                        color: root.thermalTool === modelData.tool ? root._accent : "white"
                    }
                    MouseArea {
                        id: toolMouse
                        anchors.fill: parent
                        onClicked: {
                            root.thermalTool = modelData.tool
                            thermalMenu.visible = false
                        }
                    }
                }
            }
        }
    }

    // Hint for the active thermal tool
    Rectangle {
        visible:                    root.thermalTool === "point" || root.thermalTool === "box"
        anchors.bottom:             parent.bottom
        anchors.bottomMargin:       _unit * 6
        anchors.horizontalCenter:   parent.horizontalCenter
        width:                      hintLabel.width + _unit
        height:                     hintLabel.height + _unit * 0.6
        radius:                     height / 2
        color:                      root._surface
        QGCLabel {
            id: hintLabel
            anchors.centerIn: parent
            color: "white"
            text: root.thermalTool === "point" ? qsTr("Tap the thermal image to measure a point")
                                               : qsTr("Drag on the thermal image to measure an area")
        }
    }

    // ------------------------------------------------------------------
    SiYiCameraDrawer {
        id:             drawer
        camera:         root.camera
        overlay:        root
        anchors.top:    statusPill.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin:      _unit * 0.5
        anchors.bottomMargin:   Math.max(_unit * 0.5, root.bottomInset)
        rightEdge:      rail.x - _unit * 0.5
    }
}
