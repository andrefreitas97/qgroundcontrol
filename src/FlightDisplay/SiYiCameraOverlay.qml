/****************************************************************************
 *
 * SiYi camera controls over the video (official SIYI SDK, see SiYiSdkCamera).
 *
 *  - status pill (top centre): camera, REC timer, zoom, gimbal angles, warnings
 *  - right rail: settings, zoom (+ / presets / -), centre, point down, photo, record,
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

    property var    camera:             SiYi.activeCamera          // SiYiSdkCamera, ZioCamera or null
    property var    gimbalController:   null                        // vehicle.gimbalController (MAVLink), optional
    property real   rightInset:         ScreenTools.defaultFontPixelWidth   // keep clear of right-side panels
    property real   topInset:           ScreenTools.defaultFontPixelHeight / 2
    property real   bottomInset:        ScreenTools.defaultFontPixelHeight / 2   // keep the drawer above bottom panels
    property real   videoAspectRatio:   QGroundControl.videoManager ? QGroundControl.videoManager.aspectRatio : 16 / 9
    property bool   subStream:          false                       // ZT6 sub stream on screen (not the main one)
    // Unavailable (greyed, no taps) until the vehicle is ready, like the video stream selector
    property bool   ready:              true
    onReadyChanged: if (!ready) { siyiDrawer.close(); zioDrawer.close() }

    readonly property bool  _hasCamera:     camera !== null && camera !== undefined
    readonly property bool  _connected:     _hasCamera && camera.connected
    // Gremsy ZIO (Vehicle.zioCamera, MAVLink): same rail, its own settings drawer, no thermal tools
    readonly property bool  _isZio:         _hasCamera && camera.isZio === true
    readonly property var   _siyiCamera:    _isZio ? null : camera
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
    // Settings drawer of the camera on screen
    readonly property var  drawer:       _isZio ? zioDrawer : siyiDrawer
    function closeSettings() {
        drawer.close()
        thermalMenu.visible = false
    }

    // Thermal measurement tool picked on the rail: "", "global", "point", "box"
    property string thermalTool: ""

    visible: _hasCamera

    onCameraChanged: {
        siyiDrawer.close()
        zioDrawer.close()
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
        topReserve:         statusPill.y + statusPill.height + _unit * 3
        visible:            root._connected && !root._isZio && camera.hasThermal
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
                text:       root._connected ? (camera.zoomAvailable ? root._zoomText(camera.zoom) : qsTr("4K · no zoom")) : ""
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
    // Laid out two per row to keep the rail short. Six at most: above 30x a wider set replaces the fine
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
    readonly property int   _presetCols:    Math.min(2, _zoomPresets.length)
    readonly property int   _presetRows:    Math.ceil(_zoomPresets.length / _presetCols)
    readonly property real  _presetSpU:     0.15
    property real           _presetTarget:  -1      // preset pressed, until the camera gets there

    // Height in pixels of the zoom side (A) and the action side (B) for a layout
    // In two columns the settings cog moves to the top of side B, so the zoom side gets shorter, and
    // Center / Down go below the zoom when that balances the columns (the ZIO has many action buttons)
    function _colA(s, presetU, withCog, gimbal, captions) {
        var u = _unit * s, h = withCog ? _btnU * u : 0                      // cog
        if (_showZoom) h += (withCog ? _spU * u : 0) + 2 * _btnU * u + _zoomSpU * u   // zoom in, zoom out
        if (_showZoom && _presetRows > 0) h += _zoomSpU * u + _presetRows * presetU * u + (_presetRows - 1) * _presetSpU * u
        if (gimbal && _showGimbal) h += 1 + 2 * (_btnU * u + (captions ? _capH : 0)) + 3 * _spU * u   // separator, Center, Down
        return h
    }
    function _colB(captions, s, twoCol, gimbal) {
        var u = _unit * s, cap = captions ? _capH : 0, n = 0, h = 0
        if (twoCol) { h += _btnU * u; n += 1 }                                // cog
        if (gimbal && _showGimbal) { h += 2 * (_btnU * u + cap); n += 2 }     // Center, Down
        if (gimbal && _showGimbal && !twoCol) { h += 1; n += 1 }              // separator above them
        h += 1; n += 1                                                        // separator
        if (_showPhoto) { h += _btnU * u; n += 1 }
        h += _recU * u; n += 1                                                // record
        if (_showDetect) { h += _btnU * u; n += 1 }                           // object detection
        if (_showThermal) { h += 1 + _btnU * u; n += 2 }                      // separator, thermometer
        return h + (n - 1) * _spU * u
    }
    // Two columns: Center / Down on the side that gives the shorter rail
    function _twoCol(captions, presetU) {
        var inB = Math.max(_colA(1, presetU, false, false, captions), _colB(captions, 1, true, true))
        var inA = Math.max(_colA(1, presetU, false, true, captions),  _colB(captions, 1, true, false))
        return inA < inB ? { h: inA, gimbalA: true } : { h: inB, gimbalA: false }
    }
    readonly property bool  _gimbalOnA:     _showGimbal && _railLayout.twoCol && _railLayout.gimbalA
    readonly property var _railLayout: {
        var avail = _railAvail
        var gap = _spU * _unit
        // presetU: height of one zoom preset button, in text heights
        if (_colA(1, 1.1, true, false, true) + gap + _colB(true, 1, false, true) <= avail)
            return { twoCol: false, captions: true, presetU: 1.1, scale: 1, gimbalA: false }
        var t = _twoCol(true, 1.1)
        if (t.h <= avail) return { twoCol: true, captions: true,  presetU: 1.1, scale: 1, gimbalA: t.gimbalA }
        t = _twoCol(false, 0.9)
        if (t.h <= avail) return { twoCol: true, captions: false, presetU: 0.9, scale: 1, gimbalA: t.gimbalA }
        t = _twoCol(false, 0.8)
        return { twoCol: true, captions: false, presetU: 0.8, scale: Math.max(0.7, Math.min(1, avail / t.h)), gimbalA: t.gimbalA }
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
        // Rounded like a single-column pill: a full half-width radius on the wider two-column rail
        // cut into its corners and the cog at the top of the right column sat half outside
        radius:                 Math.min(width / 2, height / 2, (root._btnU * 0.5 + 0.3) * _railU)
        color:                  root._surface
        opacity:                root.railCollapsed ? 0 : (root.ready ? 1 : 0.5)
        visible:                opacity > 0
        enabled:                root.ready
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

                SiYiRailButton {        // settings: here in one column, at the top of side B in two
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible:    !root._railLayout.twoCol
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
                            onPressedChanged: { root._presetTarget = -1; pressed ? camera.zoomIn() : camera.zoomStop() }
                        }
                        // Zoom presets: a tap zooms straight to that factor (SiYi: absolute zoom;
                        // ZIO: zoom range, corrected until it gets there). The one the camera is at
                        // is filled; the one pressed is outlined until the camera arrives.
                        Grid {
                            id:             zoomPresets
                            visible:        root._zoomPresets.length > 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            columns:        root._presetCols
                            rowSpacing:     _railU * root._presetSpU
                            columnSpacing:  _railU * root._presetSpU

                            Repeater {
                                // Highest at the top, next to zoom in; 1x at the bottom, next to zoom out
                                model: root._zoomPresets.slice().reverse()

                                Rectangle {
                                    readonly property real  preset:  modelData
                                    readonly property bool  current: root._connected && Math.abs(camera.zoom - preset) <= preset * 0.08
                                    readonly property bool  pending: root._presetTarget === preset && !current
                                    width:          _railU * (root._presetCols > 1 ? 1.85 : 2.0)     // room for "240x"
                                    height:         Math.max(_railU * root._railLayout.presetU, presetLabel.implicitHeight + _railU * 0.12)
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
                                        font.bold:          parent.current
                                        // scales with the rail when it is shrunk to fit a short screen
                                        font.pointSize:     ScreenTools.smallFontPointSize * root._railScale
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
                            // Stop outlining a preset the camera never reaches (e.g. limited zoom)
                            Timer {
                                id:         presetTimeout
                                interval:   8000
                                onTriggered: root._presetTarget = -1
                            }
                        }
                        SiYiRailButton {
                            anchors.horizontalCenter: parent.horizontalCenter
                            diameter:   root._btnU * _railU
                            iconSource: "/InstrumentValueIcons/zoom-out.svg"
                            accent:     root._accent
                            onPressedChanged: { root._presetTarget = -1; pressed ? camera.zoomOut() : camera.zoomStop() }
                        }
                    }
                    MouseArea {
                        anchors.fill:   parent
                        visible:        !zoomColumn.enabled
                        onClicked:      toast.show(qsTr("No digital zoom while recording in 4K. Choose 2K or lower in camera settings."), SiYiSdkCamera.NoticeWarning)
                    }
                }

                // Center / Down here in two columns when that balances them (see _twoCol)
                Rectangle { visible: root._gimbalOnA; width: _railU * 1.6; height: 1; color: Qt.rgba(1,1,1,0.2); anchors.horizontalCenter: parent.horizontalCenter }
                SiYiRailButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible:    root._gimbalOnA
                    diameter:   root._btnU * _railU
                    iconSource: "/InstrumentValueIcons/target.svg"
                    text:       root._railLayout.captions ? qsTr("Center") : ""
                    onClicked:  root.centerGimbal()
                }
                SiYiRailButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible:    root._gimbalOnA
                    diameter:   root._btnU * _railU
                    iconSource: "/InstrumentValueIcons/arrow-thick-down.svg"
                    text:       root._railLayout.captions ? qsTr("Down") : ""
                    onClicked:  root.pointDown()
                }
            }

            // ---- Side B: gimbal, capture, thermal ----------------------------
            Column {
                id:         railColumnB
                spacing:    _railU * root._spU

                SiYiRailButton {        // settings, in two columns (keeps the zoom side short)
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible:    root._railLayout.twoCol
                    diameter:   root._btnU * _railU
                    iconSource: "/InstrumentValueIcons/cog.svg"
                    checked:    drawer.opened
                    accent:     root._accent
                    onClicked:  drawer.opened ? drawer.close() : drawer.open()
                }

                Rectangle { visible: root._showGimbal && !root._railLayout.twoCol; width: _railU * 1.6; height: 1; color: Qt.rgba(1,1,1,0.2); anchors.horizontalCenter: parent.horizontalCenter }
                SiYiRailButton {
                    id:         centerButton
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible:    root._showGimbal && !root._gimbalOnA
                    diameter:   root._btnU * _railU
                    iconSource: "/InstrumentValueIcons/target.svg"
                    text:       root._railLayout.captions ? qsTr("Center") : ""
                    onClicked:  root.centerGimbal()
                }
                SiYiRailButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible:    root._showGimbal && !root._gimbalOnA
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
                    checked:    root._connected && camera.timelapseRunning === true     // ZIO time lapse running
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
                // ZIO object detection on / off (highlighted while on)
                SiYiRailButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible:    root._showDetect
                    diameter:   root._btnU * _railU
                    iconSource: "/InstrumentValueIcons/view-show.svg"
                    checked:    root._detectOn
                    accent:     root._accent
                    onClicked: {
                        var on = !root._detectOn
                        camera.setSetting("TRACK_MODE", on ? 1 : 0)
                        toast.show(on ? qsTr("Object detection on") : qsTr("Object detection off"), SiYiSdkCamera.NoticeSuccess)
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
        opacity:                root.railCollapsed ? (root.ready ? 1 : 0.5) : 0
        visible:                opacity > 0
        enabled:                root.ready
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
        id:             siyiDrawer
        camera:         root._siyiCamera
        overlay:        root
        anchors.top:    statusPill.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin:      _unit * 0.5
        anchors.bottomMargin:   Math.max(_unit * 0.5, root.bottomInset)
        rightEdge:      rail.x - _unit * 0.5
    }
    ZioCameraDrawer {
        id:             zioDrawer
        camera:         root._isZio ? root.camera : null
        overlay:        root
        anchors.top:    statusPill.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin:      _unit * 0.5
        anchors.bottomMargin:   Math.max(_unit * 0.5, root.bottomInset)
        rightEdge:      rail.x - _unit * 0.5
    }
}
