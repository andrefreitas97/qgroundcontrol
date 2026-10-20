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

    readonly property bool  _hasCamera:     camera !== null && camera !== undefined
    readonly property bool  _connected:     _hasCamera && camera.connected
    readonly property real  _unit:          ScreenTools.defaultFontPixelHeight
    readonly property color _surface:       Qt.rgba(0.05, 0.06, 0.07, 0.62)
    readonly property color _accent:        "#ffcf3d"
    readonly property color _recRed:        "#ff3b30"
    readonly property bool  _mavlinkGimbal: gimbalController !== null && gimbalController !== undefined
                                            && gimbalController.activeGimbal !== null && gimbalController.activeGimbal !== undefined

    // Thermal measurement tool picked on the rail: "", "global", "point", "box"
    property string thermalTool: ""

    visible: _hasCamera

    onCameraChanged: {
        drawer.close()
        thermalTool = ""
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

    // ------------------------------------------------------------------
    // Thermal overlay (below the controls so taps on buttons win)
    SiYiThermalOverlay {
        anchors.fill:       parent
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
            QGCLabel {
                visible:    root._connected && (camera.sdCardMissing || camera.recordState === SiYiSdkCamera.RecordDataLoss)
                anchors.verticalCenter: parent.verticalCenter
                text:       root._connected && camera.sdCardMissing ? qsTr("⚠ No SD card") : qsTr("⚠ SD data loss")
                color:      root._accent
                font.bold:  true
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

    // ------------------------------------------------------------------
    // Right rail
    Rectangle {
        id:                     rail
        anchors.right:          parent.right
        anchors.rightMargin:    root.rightInset
        anchors.verticalCenter: parent.verticalCenter
        width:                  railColumn.width + _unit * 0.6
        height:                 railColumn.height + _unit * 0.8
        radius:                 width / 2
        color:                  root._surface

        Column {
            id:                 railColumn
            anchors.centerIn:   parent
            spacing:            _unit * 0.35

            SiYiRailButton {
                iconSource: "/InstrumentValueIcons/cog.svg"
                checked:    drawer.opened
                accent:     root._accent
                onClicked:  drawer.opened ? drawer.close() : drawer.open()
            }

            // --- Zoom ---------------------------------------------------
            Item {      // zoom controls; a tap while disabled explains why
                visible:    root._connected && camera.hasZoom
                width:      zoomColumn.width
                height:     zoomColumn.height
                anchors.horizontalCenter: parent.horizontalCenter
                Column {
                    id:         zoomColumn
                    enabled:    root._connected && camera.zoomAvailable
                    opacity:    enabled ? 1 : 0.35
                    spacing:    _unit * 0.2
                    anchors.horizontalCenter: parent.horizontalCenter

                    SiYiRailButton {
                        id:         zoomInButton
                        iconSource: "/InstrumentValueIcons/zoom-in.svg"
                        accent:     root._accent
                        onPressedChanged: pressed ? camera.zoomIn() : camera.zoomStop()
                    }
                    Slider {
                        id:             zoomSlider
                        anchors.horizontalCenter: parent.horizontalCenter
                        orientation:    Qt.Vertical
                        height:         _unit * 6
                        width:          _unit * 1.6
                        from:           1
                        to:             root._connected && camera.maxZoom > 1 ? camera.maxZoom : 6
                        stepSize:       0.1
                        snapMode:       Slider.SnapAlways
                        // Follow the camera unless the user is dragging
                        Binding on value {
                            when:  !zoomSlider.pressed
                            value: root._connected ? camera.zoom : 1
                        }
                        onPressedChanged: if (!pressed) camera.setZoom(value)
                        background: Rectangle {
                            x: zoomSlider.leftPadding + zoomSlider.availableWidth / 2 - width / 2
                            y: zoomSlider.topPadding
                            width: _unit * 0.22; height: zoomSlider.availableHeight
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
                            width: _unit * 1.0; height: width; radius: width / 2
                            color: "white"
                            border.color: root._accent; border.width: zoomSlider.pressed ? 3 : 0
                        }
                        ToolTip {
                            parent:  zoomSlider.handle
                            visible: zoomSlider.pressed
                            x:       -width - _unit * 0.4
                            y:       (parent.height - height) / 2
                            text:    zoomSlider.value.toFixed(1) + "×"
                        }
                    }
                    SiYiRailButton {
                        iconSource: "/InstrumentValueIcons/zoom-out.svg"
                        accent:     root._accent
                        onPressedChanged: pressed ? camera.zoomOut() : camera.zoomStop()
                    }
                }
                MouseArea {
                    anchors.fill:   parent
                    visible:        !zoomColumn.enabled
                    onClicked:      toast.show(qsTr("No digital zoom while recording in 4K. Choose 2K or lower in camera settings."), SiYiSdkCamera.NoticeWarning)
                }
            }

            // --- Gimbal -------------------------------------------------
            Rectangle { visible: centerButton.visible; width: _unit * 1.6; height: 1; color: Qt.rgba(1,1,1,0.2); anchors.horizontalCenter: parent.horizontalCenter }
            SiYiRailButton {
                id:         centerButton
                visible:    root._connected && camera.hasGimbal
                iconSource: "/InstrumentValueIcons/target.svg"
                text:       qsTr("Center")
                onClicked:  root.centerGimbal()
            }
            SiYiRailButton {
                visible:    centerButton.visible
                iconSource: "/InstrumentValueIcons/arrow-thick-down.svg"
                text:       qsTr("Down")
                onClicked:  root.pointDown()
            }

            // --- Capture ------------------------------------------------
            Rectangle { width: _unit * 1.6; height: 1; color: Qt.rgba(1,1,1,0.2); anchors.horizontalCenter: parent.horizontalCenter }
            SiYiRailButton {
                visible:    root._connected && camera.hasPhoto
                iconSource: "/InstrumentValueIcons/camera.svg"
                onClicked:  camera.takePhoto()
            }
            Item {      // Record: big shutter-style button
                id:         recordButton
                width:      _unit * (ScreenTools.isMobile ? 3.1 : 2.8)
                height:     width
                anchors.horizontalCenter: parent.horizontalCenter
                enabled:    root._connected
                opacity:    enabled ? 1 : 0.35
                readonly property bool rec: root._connected && camera.recording

                Rectangle {
                    anchors.fill:   parent
                    radius:         width / 2
                    color:          "transparent"
                    border.color:   "white"
                    border.width:   Math.max(2, _unit * 0.15)
                }
                Rectangle {
                    anchors.centerIn: parent
                    width:  recordButton.rec ? parent.width * 0.38 : parent.width * 0.72
                    height: width
                    radius: recordButton.rec ? _unit * 0.2 : width / 2
                    color:  recMouse.pressed ? Qt.darker(root._recRed, 1.3) : root._recRed
                    Behavior on width  { NumberAnimation { duration: 120 } }
                    Behavior on radius { NumberAnimation { duration: 120 } }
                }
                MouseArea {
                    id:             recMouse
                    anchors.fill:   parent
                    onClicked:      camera.toggleRecording()
                }
            }

            // --- Thermal tools ------------------------------------------
            Rectangle { visible: thermalButton.visible; width: _unit * 1.6; height: 1; color: Qt.rgba(1,1,1,0.2); anchors.horizontalCenter: parent.horizontalCenter }
            SiYiRailButton {
                id:         thermalButton
                visible:    root._connected && camera.hasThermal
                iconSource: "/InstrumentValueIcons/thermometer.svg"
                checked:    thermalMenu.visible || root.thermalTool !== ""
                accent:     root._accent
                onClicked:  thermalMenu.visible = !thermalMenu.visible
            }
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
