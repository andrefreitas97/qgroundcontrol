/****************************************************************************
 *
 * SiYi camera controls over the video (official SIYI SDK, see SiYiSdkCamera).
 *
 *  - status pill (top centre): camera, REC timer, zoom, warnings, with photo and record
 *    always at hand on its left; tapping the status opens the camera controls
 *  - camera controls row under the pill: zoom (- / presets / +), centre, point down, object
 *    detection (ZIO) or thermal measurement tools, settings. Folds back after a while unused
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

    property var    camera:             SiYi.activeCamera          // SiYiSdkCamera, ZioCamera or null
    property var    gimbalController:   null                        // vehicle.gimbalController (MAVLink), optional
    property real   rightInset:         ScreenTools.defaultFontPixelWidth   // keep clear of right-side panels
    property real   topInset:           ScreenTools.defaultFontPixelHeight / 2
    property real   bottomInset:        ScreenTools.defaultFontPixelHeight / 2   // keep the drawer above bottom panels
    property real   videoAspectRatio:   QGroundControl.videoManager ? QGroundControl.videoManager.aspectRatio : 16 / 9
    property real   videoTopExtra:      0       // the video extends this far above this overlay (under the toolbar)
    property bool   subStream:          false                       // ZT6 sub stream on screen (not the main one)
    // Unavailable (greyed, no taps) until the vehicle is ready, like the video stream selector
    property bool   ready:              true
    onReadyChanged: if (!ready) { siyiDrawer.close(); zioDrawer.close(); controlsOpen = false }

    readonly property bool  _hasCamera:     camera !== null && camera !== undefined
    readonly property bool  _connected:     _hasCamera && camera.connected
    // Gremsy ZIO (Vehicle.zioCamera, MAVLink): same pill and controls, its own settings drawer, no thermal tools
    readonly property bool  _isZio:         _hasCamera && camera.isZio === true
    readonly property var   _siyiCamera:    _isZio ? null : camera
    readonly property real  _unit:          ScreenTools.defaultFontPixelHeight
    readonly property color _surface:       Qt.rgba(0.05, 0.06, 0.07, 0.62)
    readonly property color _accent:        "#c2e76b"
    readonly property color _warnYellow:    "#ffcf3d"   // warnings (SD card), not the selection colour
    readonly property color _recRed:        "#ff3b30"
    readonly property bool  _mavlinkGimbal: gimbalController !== null && gimbalController !== undefined
                                            && gimbalController.activeGimbal !== null && gimbalController.activeGimbal !== undefined

    // For other fly view panels sharing the screen (follow rail flyout): FlyViewWidgetLayer
    // keeps only one of them open at a time. Covers the settings drawer and the thermal tool
    // menu; closing the menu only hides the list, the picked thermal tool stays active.
    readonly property bool settingsOpen: drawer.opened || thermalMenu.visible
    // Settings drawer of the camera on screen
    readonly property var  drawer:       _isZio ? zioDrawer : siyiDrawer
    function closeSettings() {
        drawer.close()
        thermalMenu.visible = false
    }

    // Thermal measurement tool picked from the controls row: "", "global", "point", "box"
    property string thermalTool: ""

    visible: _hasCamera

    onCameraChanged: {
        siyiDrawer.close()
        zioDrawer.close()
        thermalTool = ""
        controlsOpen = false
    }

    // ------------------------------------------------------------------
    // Camera controls row under the status pill: opened by tapping the pill, folds back after a
    // while without touching it. Never while the settings drawer or the thermal menu is open.
    property bool controlsOpen: false
    readonly property int _collapseAfterMs: 10000
    function _controlsTouched() { collapseTimer.restart() }
    function _toggleControls() {
        controlsOpen = !controlsOpen
        collapseTimer.restart()
    }
    Timer {
        id:         collapseTimer
        interval:   root._collapseAfterMs
        running:    root.visible && root.controlsOpen && !drawer.opened && !thermalMenu.visible
        onTriggered: root.controlsOpen = false
    }

    function _fmtTime(seconds) {
        var m = Math.floor(seconds / 60), s = seconds % 60
        var h = Math.floor(m / 60); m = m % 60
        return (h > 0 ? h + ":" + (m < 10 ? "0" : "") : "") + m + ":" + (s < 10 ? "0" : "") + s
    }

    // ZIO without an ArduPilot gimbal: its own modes (GB_MODE 4 return home, 3 mapping = straight down)
    function centerGimbal() {
        if (_mavlinkGimbal) gimbalController.centerGimbal()
        else if (_isZio) camera.resetGimbal()
        else camera.center(SiYiSdkCamera.CenterReturn)
    }
    function pointDown() {
        if (_mavlinkGimbal) gimbalController.sendPitchBodyYaw(-90, 0)
        else if (_isZio) camera.setSetting("GB_MODE", 3)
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
        camera:             root._siyiCamera
        tool:               root.thermalTool
        videoAspectRatio:   root.videoAspectRatio
        videoTopExtra:      root.videoTopExtra
        topReserve:         statusPill.y + statusPill.height + _unit * 3
        visible:            root._connected && !root._isZio && camera.hasThermal
    }

    // ------------------------------------------------------------------
    // Status pill: photo and record on the left, always at hand; tap the camera status (the rest
    // of the pill) to open / close the camera controls underneath
    readonly property real  _btnD:  _unit * 2.1         // pill / controls buttons

    Rectangle {
        id:                         statusPill
        anchors.top:                parent.top
        anchors.topMargin:          root.topInset
        anchors.horizontalCenter:   parent.horizontalCenter
        height:                     root._btnD + _unit * 0.5
        width:                      pillRow.width + _unit * 0.5
        radius:                     height / 2
        color:                      root._surface

        Row {
            id:                 pillRow
            anchors.centerIn:   parent
            spacing:            _unit * 0.3

            SiYiRailButton {       // photo, to the left of record
                anchors.verticalCenter: parent.verticalCenter
                visible:    root._showPhoto
                enabled:    root.ready
                diameter:   root._btnD
                iconSource: "/InstrumentValueIcons/camera.svg"
                checked:    root._connected && camera.timelapseRunning === true     // ZIO time lapse running
                onClicked:  camera.takePhoto()
            }

            Item {      // Record: white ring, red dot (square while recording)
                id:         recordButton
                visible:    root._connected
                width:      root._btnD
                height:     width
                anchors.verticalCenter: parent.verticalCenter
                enabled:    root._connected && root.ready
                opacity:    enabled ? 1 : 0.35
                readonly property bool rec: root._connected && camera.recording

                Rectangle {     // pressed feedback, like SiYiRailButton
                    anchors.fill:   parent
                    radius:         width / 2
                    color:          recMouse.pressed ? Qt.rgba(1, 1, 1, 0.28) : "transparent"
                }
                Rectangle {
                    id:             recRing
                    anchors.centerIn: parent
                    width:          parent.width * 0.62
                    height:         width
                    radius:         width / 2
                    color:          "transparent"
                    border.color:   "white"
                    border.width:   Math.max(1.5, width * 0.09)
                }
                Rectangle {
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

            Item {      // camera status; a tap opens / closes the controls row
                id:         statusArea
                width:      statusRow.width + _unit * 0.6
                height:     statusPill.height
                anchors.verticalCenter: parent.verticalCenter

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
                    text:       root._connected ? (camera.zoomAvailable ? root._zoomText(camera.zoom) : qsTr("4K · no zoom")) : ""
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
                        color:      root._warnYellow
                    }
                    QGCLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        text:       root._connected && camera.sdCardMissing ? qsTr("No SD card") : qsTr("SD data loss")
                        color:      root._warnYellow
                        font.bold:  true
                    }
                }

                    Canvas {        // chevron: down = controls closed, up = open
                        visible:    root._connected
                        width:      Math.round(_unit * 0.55)
                        height:     Math.round(width * 0.6)
                        anchors.verticalCenter: parent.verticalCenter
                        property bool up: root.controlsOpen
                        onUpChanged: requestPaint()
                        onPaint: {
                            var c = getContext("2d")
                            var lw = Math.max(1.5, height * 0.3)
                            c.reset()
                            c.strokeStyle = Qt.rgba(1, 1, 1, 0.6)
                            c.lineWidth = lw
                            c.lineCap = "round"
                            c.lineJoin = "round"
                            c.beginPath()
                            if (up) {
                                c.moveTo(lw / 2, height - lw / 2); c.lineTo(width / 2, lw / 2); c.lineTo(width - lw / 2, height - lw / 2)
                            } else {
                                c.moveTo(lw / 2, lw / 2); c.lineTo(width / 2, height - lw / 2); c.lineTo(width - lw / 2, lw / 2)
                            }
                            c.stroke()
                        }
                    }
                }
                MouseArea {
                    anchors.fill:   parent
                    enabled:        root._connected && root.ready
                    onClicked:      root._toggleControls()
                }
            }

        }
    }

    // ------------------------------------------------------------------
    // Camera controls row, under the pill: zoom (- / presets / +) | Center, Down | object detection
    // or thermal tools | settings. When too wide for the space between the side panels it wraps into
    // two rows (zoom on top), and only then shrinks a little (not below 80 %) to fit.
    readonly property real  _controlsAvail:     root.width - 2 * root.rightInset - _unit
    readonly property bool  _controlsTwoRows:   root._showZoom &&
                                                zoomGroup.width + actionsRow.width + _unit * 0.35 * 2 + 1 + _unit * 0.7 > _controlsAvail
    Rectangle {
        id:                         controlsBar
        anchors.top:                statusPill.bottom
        anchors.topMargin:          _unit * 0.35
        anchors.horizontalCenter:   parent.horizontalCenter
        width:                      controlsRow.width + _unit * 0.7
        height:                     controlsRow.height + _unit * 0.5
        radius:                     Math.min(height / 2, _unit * 1.3)     // softer corners when it wraps into two rows
        color:                      root._surface
        visible:                    root.controlsOpen && root._connected
        enabled:                    root.ready
        transformOrigin:            Item.Top
        scale:                      Math.max(0.8, Math.min(1, root._controlsAvail / Math.max(1, width)))

        // Sees every press on the row (keeps it open) and lets it through to the buttons
        MouseArea {
            anchors.fill:   parent
            z:              10
            onPressed:      { root._controlsTouched(); mouse.accepted = false }
        }

        Grid {
            id:                     controlsRow
            anchors.centerIn:       parent
            columns:                root._controlsTwoRows ? 1 : 3
            rowSpacing:             _unit * 0.3
            columnSpacing:          _unit * 0.35
            horizontalItemAlignment: Grid.AlignHCenter
            verticalItemAlignment:  Grid.AlignVCenter

            Item {      // zoom; a tap while disabled explains why
                id:         zoomGroup
                visible:    root._showZoom
                width:      zoomRow.width
                height:     zoomRow.height

                Row {
                    id:         zoomRow
                    enabled:    root._connected && camera.zoomAvailable
                    opacity:    enabled ? 1 : 0.35
                    spacing:    _unit * 0.25

                    SiYiRailButton {
                        anchors.verticalCenter: parent.verticalCenter
                        diameter:   root._btnD
                        iconSource: "/InstrumentValueIcons/zoom-out.svg"
                        accent:     root._accent
                        onPressedChanged: { root._presetTarget = -1; pressed ? camera.zoomOut() : camera.zoomStop() }
                    }
                    // Zoom presets, 1x first: a tap zooms straight to that factor (SiYi: absolute zoom;
                    // ZIO: its exact zoom levels). The one the camera is at is filled; the one pressed is
                    // outlined until the camera arrives.
                    Repeater {
                        model: root._zoomPresets

                        Rectangle {
                            readonly property real  preset:  modelData
                            readonly property bool  current: root._connected && Math.abs(camera.zoom - preset) <= preset * 0.08
                            readonly property bool  pending: root._presetTarget === preset && !current
                            anchors.verticalCenter: parent.verticalCenter
                            width:          Math.max(_unit * 2.0, presetLabel.implicitWidth + _unit * 0.7)
                            height:         _unit * 1.5
                            radius:         height / 2
                            color:          current ? root._accent : (presetMouse.pressed ? Qt.rgba(1, 1, 1, 0.3) : Qt.rgba(1, 1, 1, 0.12))
                            border.color:   root._accent
                            border.width:   pending ? 2 : 0
                            onCurrentChanged: if (current && root._presetTarget === preset) root._presetTarget = -1

                            QGCLabel {
                                id:                 presetLabel
                                anchors.centerIn:   parent
                                text:               (parent.preset >= 10 ? parent.preset.toFixed(0) : parent.preset.toString()) + "\u00d7"
                                color:              parent.current ? "black" : "white"
                                font.bold:          true
                                font.pointSize:     ScreenTools.smallFontPointSize
                            }
                            MouseArea {
                                id:             presetMouse
                                anchors.fill:   parent
                                onClicked: {
                                    root._presetTarget = parent.preset
                                    presetTimeout.restart()
                                    camera.setZoom(parent.preset)
                                }
                            }
                        }
                    }
                    SiYiRailButton {
                        anchors.verticalCenter: parent.verticalCenter
                        diameter:   root._btnD
                        iconSource: "/InstrumentValueIcons/zoom-in.svg"
                        accent:     root._accent
                        onPressedChanged: { root._presetTarget = -1; pressed ? camera.zoomIn() : camera.zoomStop() }
                    }
                }
                MouseArea {
                    anchors.fill:   parent
                    visible:        !zoomRow.enabled
                    onClicked:      toast.show(qsTr("No digital zoom while recording in 4K. Choose 2K or lower in camera settings."), SiYiSdkCamera.NoticeWarning)
                }
                // Stop outlining a preset the camera never reaches (e.g. limited zoom)
                Timer {
                    id:         presetTimeout
                    interval:   8000
                    onTriggered: root._presetTarget = -1
                }
            }

            Rectangle { visible: root._showZoom && !root._controlsTwoRows; width: 1; height: _unit * 1.6; color: Qt.rgba(1, 1, 1, 0.2) }

            Row {       // gimbal, detection / thermal, settings
                id:         actionsRow
                spacing:    _unit * 0.35

                SiYiRailButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible:    root._showGimbal
                    diameter:   root._btnD
                    iconSource: "/InstrumentValueIcons/target.svg"
                    onClicked:  root.centerGimbal()
                }
                SiYiRailButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible:    root._showGimbal
                    diameter:   root._btnD
                    iconSource: "/InstrumentValueIcons/arrow-thick-down.svg"
                    onClicked:  root.pointDown()
                }

                Rectangle { visible: root._showGimbal && (root._showDetect || root._showThermal); width: 1; height: _unit * 1.6; color: Qt.rgba(1, 1, 1, 0.2); anchors.verticalCenter: parent.verticalCenter }

                // ZIO object detection on / off (highlighted while on)
                SiYiRailButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible:    root._showDetect
                    diameter:   root._btnD
                    iconSource: "/InstrumentValueIcons/view-show.svg"
                    checked:    root._detectOn
                    accent:     root._accent
                    onClicked: {
                        var on = !root._detectOn
                        camera.setSetting("TRACK_MODE", on ? 1 : 0)
                        toast.show(on ? qsTr("Object detection on") : qsTr("Object detection off"), SiYiSdkCamera.NoticeSuccess)
                    }
                }
                // SiYi thermal measurement tools (opens the menu under it)
                SiYiRailButton {
                    id:         thermalButton
                    anchors.verticalCenter: parent.verticalCenter
                    visible:    root._showThermal
                    diameter:   root._btnD
                    iconSource: "/InstrumentValueIcons/thermometer.svg"
                    checked:    thermalMenu.visible || root.thermalTool !== ""
                    accent:     root._accent
                    onClicked: {
                        if (!thermalMenu.visible) {
                            var p = thermalButton.mapToItem(root, thermalButton.width / 2, 0)
                            thermalMenu.x = Math.max(_unit * 0.5, Math.min(root.width - thermalMenu.width - _unit * 0.5, p.x - thermalMenu.width / 2))
                        }
                        thermalMenu.visible = !thermalMenu.visible
                    }
                }

                Rectangle { width: 1; height: _unit * 1.6; color: Qt.rgba(1, 1, 1, 0.2); anchors.verticalCenter: parent.verticalCenter }

                SiYiRailButton {        // settings drawer
                    anchors.verticalCenter: parent.verticalCenter
                    diameter:   root._btnD
                    iconSource: "/InstrumentValueIcons/cog.svg"
                    checked:    drawer.opened
                    accent:     root._accent
                    onClicked:  drawer.opened ? drawer.close() : drawer.open()
                }
            }
        }
    }

    // ------------------------------------------------------------------
    // Toast
    Rectangle {
        id:                         toast
        anchors.top:                controlsBar.visible ? controlsBar.bottom : statusPill.bottom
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
    // Which camera controls the pill and its controls row show
    readonly property bool  _showZoom:      _connected && camera.hasZoom
    // Center / Down: the ZIO reports no gimbal of its own but is aimed through ArduPilot (or its own modes)
    readonly property bool  _showGimbal:    _connected && (camera.hasGimbal || _isZio)
    readonly property bool  _showPhoto:     _connected && camera.hasPhoto
    // ZIO: object detection shortcut (same setting as the switch in its menu, TRACK_MODE 1 = on)
    readonly property bool  _showDetect:    _connected && _isZio
    readonly property bool  _detectOn:      _showDetect && camera.settings["TRACK_MODE"] === 1
    // Thermal tools only while a thermal image is on screen (split or thermal view)
    readonly property bool  _showThermal:   _connected && camera.hasThermal && thermalOverlay.thermalVisible
    on_ShowThermalChanged: {
        if (!_showThermal) {
            thermalTool = ""            // also stops any running measurement
            thermalMenu.visible = false
        }
    }

    // Zoom presets between zoom in / zoom out, like a phone camera: the steps up to the camera's
    // maximum, plus the maximum itself when it is well past the last step (e.g. a 6x camera: 1 2 5 6).
    // Six at most: above 30x a wider set replaces the fine
    // steps. The ZIO gives its own (camera.zoomPresets: its exact zoom levels, 1 2 6 10 20 30 / 1 10 40 80 120 240).
    readonly property var   _zoomSteps:     [ 1, 2, 5, 10, 20, 30 ]
    readonly property var   _zoomStepsWide: [ 1, 10, 30, 60, 120, 240 ]
    readonly property var   _zoomPresets: {
        var max = _connected ? camera.maxZoom : 0
        if (!(max > 1)) return []
        // ZIO: its own zoom levels (exact), from ZioCamera
        var steps = (_isZio && camera.zoomPresets && camera.zoomPresets.length) ? camera.zoomPresets
                  : (max > 30.5 ? _zoomStepsWide : _zoomSteps)
        var list = []
        for (var i = 0; i < steps.length; i++) {
            if (steps[i] <= max + 0.01) list.push(steps[i])
        }
        if (max > list[list.length - 1] * 1.15) list.push(Math.round(max * 10) / 10)
        return list
    }
    // Zoom shown in the status pill: one decimal up to 30x; above (digital zoom, where the lens moves in
    // coarse steps) whole numbers, and the preset itself when within 1 % of it (119.4x shows as 120x)
    function _zoomText(zoom) {
        if (zoom < 30) return zoom.toFixed(1) + "×"
        for (var i = 0; i < _zoomPresets.length; i++) {
            if (Math.abs(zoom - _zoomPresets[i]) <= _zoomPresets[i] * 0.01) return _zoomPresets[i] + "×"
        }
        return Math.round(zoom) + "×"
    }
    property real           _presetTarget:  -1      // preset pressed, until the camera gets there

    // Thermal tool flyout, under the thermometer button of the controls row (x set when opened)
    Rectangle {
        id:             thermalMenu
        visible:        false
        anchors.top:    controlsBar.bottom
        anchors.topMargin: _unit * 0.4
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
                    color:  root.thermalTool === modelData.tool ? Qt.rgba(0.76, 0.91, 0.42, 0.25)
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
        id:             siyiDrawer
        // Opening the settings folds the controls row, so the drawer gets the space under the pill
        onOpenedChanged: if (opened) root.controlsOpen = false
        camera:         root._siyiCamera
        overlay:        root
        // Below the pill (and the controls row, which stays open while a drawer is), centred on the screen like the pill
        anchors.top:    root.controlsOpen ? controlsBar.bottom : statusPill.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin:      _unit * 0.5
        anchors.bottomMargin:   Math.max(_unit * 0.5, root.bottomInset)
        rightEdge:      (root.width + width) / 2
    }
    ZioCameraDrawer {
        id:             zioDrawer
        // Opening the settings folds the controls row, so the drawer gets the space under the pill
        onOpenedChanged: if (opened) root.controlsOpen = false
        camera:         root._isZio ? root.camera : null
        overlay:        root
        // Below the pill (and the controls row, which stays open while a drawer is), centred on the screen like the pill
        anchors.top:    root.controlsOpen ? controlsBar.bottom : statusPill.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin:      _unit * 0.5
        anchors.bottomMargin:   Math.max(_unit * 0.5, root.bottomInset)
        rightEdge:      (root.width + width) / 2
    }
}
