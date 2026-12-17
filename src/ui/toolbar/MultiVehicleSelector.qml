/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick                              2.11
import QtQuick.Controls                     2.4
import QtQuick.Layouts                      1.11

import QGroundControl                       1.0
import QGroundControl.Controls              1.0
import QGroundControl.MultiVehicleManager   1.0
import QGroundControl.ScreenTools           1.0
import QGroundControl.Palette               1.0

//-------------------------------------------------------------------------
//-- Vehicle selector (right end of the toolbar)
// A dark chip with the drone model and its unit number from BRD_SERIAL_NUM ("Bravo #026"),
// "Connecting…" until the model is known. Tap: with one drone, its ID card (serial, firmware,
// payloads, link); with several, the list of drones (model, unit, battery, link) to pick from.
Item {
    id:             _root
    width:          chip.width
    anchors.top:    parent.top
    anchors.bottom: parent.bottom

    property bool showIndicator: QGroundControl.multiVehicleManager.vehicles.count > 0

    property var    _activeVehicle:     QGroundControl.multiVehicleManager.activeVehicle
    property int    _vehicleCount:      QGroundControl.multiVehicleManager.vehicles.count
    property bool   _connecting:        !!_activeVehicle && (!_activeVehicle.initialConnectComplete || _activeVehicle.droneFamily === "")
    property bool   _popupOpen:         false

    readonly property color _lime:      "#c2e76b"
    readonly property color _teal:      "#003b4a"
    readonly property color _tealLabel: "#7fb6c1"
    readonly property color _grey:      "#aeb4b9"
    readonly property color _green:     "#40c463"
    readonly property color _orange:    "#ff9f43"
    readonly property color _red:       "#ff6b5e"
    readonly property color _panel:     Qt.rgba(0.05, 0.06, 0.07, 0.95)

    // ---- Helpers shared by the chip, the ID card and the list ----
    function modelOf(vehicle) {
        return vehicle && vehicle.droneModelName !== "" ? vehicle.droneModelName : qsTr("Vehicle")
    }
    // "#026" from the serial; the MAVLink system id when the serial isn't set
    function unitOf(vehicle) {
        if (!vehicle) {
            return ""
        }
        if (vehicle.droneUnit > 0) {
            return "#" + ("00" + vehicle.droneUnit).slice(-3)
        }
        return "#" + vehicle.id
    }
    // Two drones with the same unit number (shouldn't happen): add the system id to tell them apart
    function clashSuffix(vehicle) {
        var vehicles = QGroundControl.multiVehicleManager.vehicles
        for (var i = 0; i < vehicles.count; i++) {
            var other = vehicles.get(i)
            if (other !== vehicle && other.droneFamily === vehicle.droneFamily && other.droneUnit === vehicle.droneUnit) {
                return " (" + vehicle.id + ")"
            }
        }
        return ""
    }
    function firmwareOf(vehicle) {
        if (!vehicle || vehicle.firmwareMajorVersion < 0) {
            return "—"
        }
        var name = vehicle.apmFirmware ? (vehicle.multiRotor ? "ArduCopter" : vehicle.vehicleTypeString) : vehicle.firmwareTypeString
        var type = vehicle.firmwareVersionTypeString
        return name + " " + vehicle.firmwareMajorVersion + "." + vehicle.firmwareMinorVersion + "." + vehicle.firmwarePatchVersion
                + (type !== "" && type !== "Official" ? " " + type : "")
    }
    // Payload choices are kept by QGC (Config menu); each model only reads what it can carry
    function frontPayloadOf(vehicle) {
        var app = QGroundControl.settingsManager.appSettings
        if (!vehicle || vehicle.droneFamily !== "bravo") {
            return qsTr("None")
        }
        if (app.gimbalCameraZT6.value) return "ZT6"
        if (app.gimbalCameraZIO.value) return "ZIO"
        if (app.gimbalCameraA8.value)  return "A8"
        return qsTr("None")
    }
    function rearPayloadOf(vehicle) {
        var app = QGroundControl.settingsManager.appSettings
        if (!vehicle) {
            return qsTr("None")
        }
        if (vehicle.droneFamily === "bravo" && app.payloadgripper.value === true) return qsTr("Gripper")
        if ((vehicle.droneFamily === "bravo" || vehicle.droneFamily === "petrel") && app.payloadEelSdr.value === true) return qsTr("Eel SDR")
        return qsTr("None")
    }
    function batteryOf(vehicle) {
        return vehicle && vehicle.batteries.count > 0 ? vehicle.batteries.get(0) : null
    }

    QGCPalette { id: qgcPal }

    // ---- The chip ----
    Rectangle {
        id:                     chip
        anchors.verticalCenter: parent.verticalCenter
        width:                  chipRow.width + ScreenTools.defaultFontPixelWidth * 2
        height:                 Math.min(parent.height * 0.75, ScreenTools.defaultFontPixelHeight * 2.2)
        radius:                 ScreenTools.defaultFontPixelHeight * 0.4
        color:                  "#23262a"
        border.width:           1
        border.color:           _popupOpen ? _lime : Qt.rgba(1, 1, 1, 0.18)

        Row {
            id:                 chipRow
            anchors.centerIn:   parent
            spacing:            ScreenTools.defaultFontPixelWidth * 0.8

            // While connecting: the drone icon (same as the Vehicle Setup tool) pulsing in lime
            QGCColoredImage {
                id:                     connectingIcon
                anchors.verticalCenter: parent.verticalCenter
                visible:                _connecting
                width:                  ScreenTools.defaultFontPixelHeight * 1.1
                height:                 width
                sourceSize.height:      height
                fillMode:               Image.PreserveAspectFit
                source:                 "/qmlimages/Quad.svg"
                color:                  _lime

                SequentialAnimation on opacity {
                    running:    _connecting && _root.visible
                    loops:      Animation.Infinite
                    onRunningChanged: if (!running) connectingIcon.opacity = 1
                    NumberAnimation { from: 1.0;  to: 0.25; duration: 700; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.25; to: 1.0;  duration: 700; easing.type: Easing.InOutSine }
                }
            }
            QGCLabel {
                anchors.verticalCenter: parent.verticalCenter
                visible:                _connecting
                text:                   qsTr("Connecting…")
                color:                  "#dddddd"
                font.bold:              true
            }

            QGCLabel {
                anchors.verticalCenter: parent.verticalCenter
                visible:                !_connecting
                text:                   modelOf(_activeVehicle)
                font.bold:              true
                font.pointSize:         ScreenTools.mediumFontPointSize
            }
            QGCLabel {
                anchors.verticalCenter: parent.verticalCenter
                visible:                !_connecting
                text:                   _activeVehicle ? unitOf(_activeVehicle) + clashSuffix(_activeVehicle) : ""
                color:                  _grey
                font.bold:              true
            }
            // Chevron, drawn: the "▾" character is missing from the Android font (as in the mode menu)
            Canvas {
                anchors.verticalCenter: parent.verticalCenter
                visible:                !_connecting
                width:                  Math.round(ScreenTools.defaultFontPixelHeight * 0.55)
                height:                 Math.round(width * 0.6)
                rotation:               _popupOpen ? 180 : 0
                property color color:   _grey
                onColorChanged:         requestPaint()
                onPaint: {
                    var c = getContext("2d")
                    var lw = Math.max(1.5, height * 0.3)
                    c.reset()
                    c.strokeStyle = color
                    c.lineWidth = lw
                    c.lineCap = "round"
                    c.lineJoin = "round"
                    c.beginPath()
                    c.moveTo(lw / 2, lw / 2)
                    c.lineTo(width / 2, height - lw / 2)
                    c.lineTo(width - lw / 2, lw / 2)
                    c.stroke()
                }
            }
        }

        MouseArea {
            anchors.fill:   parent
            enabled:        !!_activeVehicle
            onClicked:      mainWindow.showIndicatorPopup(_root, _vehicleCount > 1 ? vehicleListPopup : idCardPopup)
        }
    }

    // ---- One drone: its ID card ----
    Component {
        id: idCardPopup

        Rectangle {
            width:      ScreenTools.defaultFontPixelWidth * 40
            height:     cardColumn.height
            radius:     ScreenTools.defaultFontPixelHeight / 2
            color:      _panel
            clip:       true

            Component.onCompleted:      _root._popupOpen = true
            Component.onDestruction:    _root._popupOpen = false

            property var  _v:       _activeVehicle
            property bool _lost:    !!_v && _v.vehicleLinkManager.communicationLost

            Column {
                id:     cardColumn
                width:  parent.width

                Rectangle {
                    width:  parent.width
                    height: cardHeader.height + ScreenTools.defaultFontPixelHeight * 0.6
                    color:  _teal
                    // Rounded top corners like the popup (clip does not clip to a radius), square bottom
                    radius: ScreenTools.defaultFontPixelHeight * 0.5
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
                    RowLayout {
                        id:                     cardHeader
                        anchors.left:           parent.left
                        anchors.right:          parent.right
                        anchors.margins:        ScreenTools.defaultFontPixelWidth * 1.2
                        anchors.verticalCenter: parent.verticalCenter
                        QGCLabel {
                            text:           modelOf(_v).toUpperCase()
                            font.bold:      true
                            font.pointSize: ScreenTools.mediumFontPointSize
                        }
                        QGCLabel {
                            text:       unitOf(_v)
                            color:      _tealLabel
                            font.bold:  true
                        }
                        Item { Layout.fillWidth: true }
                        // State dot (drawn, not a "●" character: the Android font may not have it) and label
                        Rectangle {
                            width:      ScreenTools.defaultFontPixelHeight * 0.45
                            height:     width
                            radius:     width / 2
                            color:      stateLabel.color
                        }
                        QGCLabel {
                            id:                 stateLabel
                            text:               _connecting ? qsTr("CONNECTING") : (_lost ? qsTr("LINK LOST") : qsTr("CONNECTED"))
                            color:              _connecting ? _orange : (_lost ? _red : _green)
                            font.bold:          true
                            font.pointSize:     ScreenTools.smallFontPointSize
                        }
                    }
                }

                GridLayout {
                    x:              ScreenTools.defaultFontPixelWidth * 1.2
                    width:          parent.width - x * 2
                    columns:        2
                    columnSpacing:  ScreenTools.defaultFontPixelWidth * 2
                    rowSpacing:     ScreenTools.defaultFontPixelHeight * 0.35

                    Item { Layout.columnSpan: 2; height: ScreenTools.defaultFontPixelHeight * 0.2; width: 1 }

                    QGCLabel { text: qsTr("Model");         color: "#9aa0a6" }
                    QGCLabel { text: modelOf(_v);           font.bold: true }
                    QGCLabel { text: qsTr("Serial");        color: "#9aa0a6" }
                    QGCLabel { text: _v && _v.droneSerial > 0 ? _v.droneSerial : qsTr("Not set"); font.bold: true }
                    QGCLabel { text: qsTr("Unit");          color: "#9aa0a6"; visible: !!_v && _v.droneUnit > 0 }
                    QGCLabel { text: _v ? unitOf(_v) + qsTr(" · built 20%1").arg(("0" + _v.droneYear).slice(-2)) : ""; font.bold: true; visible: !!_v && _v.droneUnit > 0 }
                    QGCLabel { text: qsTr("Firmware");      color: "#9aa0a6" }
                    QGCLabel { text: firmwareOf(_v);        font.bold: true }
                    QGCLabel { text: qsTr("Front payload"); color: "#9aa0a6" }
                    QGCLabel { text: frontPayloadOf(_v);    font.bold: true }
                    QGCLabel { text: qsTr("Rear payload");  color: "#9aa0a6" }
                    QGCLabel { text: rearPayloadOf(_v);     font.bold: true }
                    QGCLabel { text: qsTr("Link");          color: "#9aa0a6" }
                    QGCLabel {
                        Layout.fillWidth:   true
                        elide:              Text.ElideRight
                        text:               _v ? _v.vehicleLinkManager.primaryLinkName : ""
                        font.bold:          true
                    }
                    QGCLabel { text: qsTr("System ID");     color: "#9aa0a6" }
                    QGCLabel { text: _v ? _v.id : "";       font.bold: true }

                    Item { Layout.columnSpan: 2; height: ScreenTools.defaultFontPixelHeight * 0.3; width: 1 }
                }
            }
        }
    }

    // ---- Several drones: pick one ----
    Component {
        id: vehicleListPopup

        Rectangle {
            width:      ScreenTools.defaultFontPixelWidth * 42
            height:     listColumn.height + ScreenTools.defaultFontPixelHeight * 0.3
            radius:     ScreenTools.defaultFontPixelHeight / 2
            color:      _panel
            clip:       true

            Component.onCompleted:      _root._popupOpen = true
            Component.onDestruction:    _root._popupOpen = false

            Column {
                id:     listColumn
                width:  parent.width

                Rectangle {
                    width:  parent.width
                    height: listTitle.height + ScreenTools.defaultFontPixelHeight * 0.6
                    color:  _teal
                    // Rounded top corners like the popup (clip does not clip to a radius), square bottom
                    radius: ScreenTools.defaultFontPixelHeight * 0.5
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
                    QGCLabel {
                        id:                     listTitle
                        x:                      ScreenTools.defaultFontPixelWidth * 1.2
                        anchors.verticalCenter: parent.verticalCenter
                        text:                   qsTr("VEHICLES · %1").arg(_vehicleCount)
                        font.bold:              true
                        font.letterSpacing:     1
                        font.pointSize:         ScreenTools.smallFontPointSize
                    }
                }

                Repeater {
                    model: QGroundControl.multiVehicleManager.vehicles

                    Rectangle {
                        id:     vehicleRow
                        x:      ScreenTools.defaultFontPixelWidth * 0.4
                        width:  parent.width - x * 2
                        height: rowLayout.height + ScreenTools.defaultFontPixelHeight * 0.6
                        radius: ScreenTools.defaultFontPixelHeight * 0.35
                        color:  _active ? _lime : "transparent"

                        property var    _v:         object
                        property bool   _active:    object === _activeVehicle
                        property bool   _lost:      object.vehicleLinkManager.communicationLost
                        property var    _battery:   batteryOf(object)
                        property real   _pct:       _battery ? _battery.percentRemaining.rawValue : NaN
                        property real   _volts:     _battery ? _battery.voltage.rawValue : NaN
                        property color  _ink:       _active ? "#111111" : "white"

                        RowLayout {
                            id:                     rowLayout
                            anchors.left:           parent.left
                            anchors.right:          parent.right
                            anchors.margins:        ScreenTools.defaultFontPixelWidth
                            anchors.verticalCenter: parent.verticalCenter
                            spacing:                ScreenTools.defaultFontPixelWidth

                            QGCLabel {
                                text:           modelOf(_v)
                                color:          _ink
                                font.bold:      true
                            }
                            QGCLabel {
                                Layout.fillWidth:   true
                                text:               unitOf(_v) + clashSuffix(_v)
                                color:              _ink
                                opacity:            0.7
                                font.bold:          true
                            }
                            // Battery: percent when the drone reports it, else the pack voltage (small drawn cell before it)
                            Rectangle {
                                width:      ScreenTools.defaultFontPixelHeight * 0.32
                                height:     ScreenTools.defaultFontPixelHeight * 0.6
                                radius:     1
                                color:      batteryLabel.color
                            }
                            QGCLabel {
                                id:   batteryLabel
                                text: !isNaN(vehicleRow._pct) && vehicleRow._pct > 0 ? Math.round(vehicleRow._pct) + "%"
                                    : (!isNaN(vehicleRow._volts) && vehicleRow._volts > 0 ? vehicleRow._volts.toFixed(1) + " V" : "—")
                                color: vehicleRow._active ? "#111111"
                                     : (isNaN(vehicleRow._pct) || vehicleRow._pct <= 0) ? "#8a9096"
                                     : (vehicleRow._pct > 40 ? _green : (vehicleRow._pct > 20 ? _orange : _red))
                                font.bold:      true
                                font.pointSize: ScreenTools.smallFontPointSize
                            }
                            // Link: drawn dot and LINK / LOST
                            Rectangle {
                                width:      ScreenTools.defaultFontPixelHeight * 0.45
                                height:     width
                                radius:     width / 2
                                color:      linkLabel.color
                            }
                            QGCLabel {
                                id:             linkLabel
                                text:           vehicleRow._lost ? qsTr("LOST") : qsTr("LINK")
                                color:          vehicleRow._active ? "#111111" : (vehicleRow._lost ? _red : _green)
                                font.bold:      true
                                font.pointSize: ScreenTools.smallFontPointSize
                            }
                        }

                        MouseArea {
                            anchors.fill:   parent
                            onClicked: {
                                QGroundControl.multiVehicleManager.activeVehicle = vehicleRow._v
                                mainWindow.hideIndicatorPopup()
                            }
                        }
                    }
                }
            }
        }
    }
}
