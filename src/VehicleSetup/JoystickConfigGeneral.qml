/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick                      2.11
import QtQuick.Controls             2.4
import QtQuick.Dialogs              1.3
import QtQuick.Layouts              1.11

import QGroundControl               1.0
import QGroundControl.Palette       1.0
import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Controllers   1.0
import QGroundControl.FactSystem    1.0
import QGroundControl.FactControls  1.0

// Joystick General tab, in the app's style: a Joystick card (which joystick, RC mode) and live cards with
// the two sticks, the four axes and the buttons. (Enable is the switch in the page header.)
Item {
    width:  parent ? parent.width : mainCol.width
    height: mainCol.height + ScreenTools.defaultFontPixelHeight

    readonly property color _lime:      "#c2e76b"
    readonly property color _tealLabel: "#7fb6c1"
    readonly property color _dim:       "#9aa0a6"
    readonly property real  _padSize:   ScreenTools.defaultFontPixelHeight * 6.5

    property bool _buttonsOnly:         _activeJoystick.axisCount == 0

    // Live stick values, -1..1 (throttle: -1 = stick down, 1 = up)
    property real _roll:        0
    property real _pitch:       0
    property real _yaw:         0
    property real _throttle:    -1

    Connections {
        target:             _activeJoystick
        onAxisValues: (roll, pitch, yaw, throttle) => {
            _roll       = roll
            _pitch      = pitch
            _yaw        = yaw
            _throttle   = _activeJoystick.negativeThrust ? throttle : (2 * throttle - 1)
        }
    }

    // Which stick each axis is on for the RC mode (1: yaw/pitch left, 2: yaw/throttle left,
    // 3: roll/pitch left, 4: roll/throttle left); x right = positive, y returned as stick up = positive
    function _leftX()  { return controller.transmitterMode >= 3 ? _roll : _yaw }
    function _rightX() { return controller.transmitterMode >= 3 ? _yaw : _roll }
    function _leftY()  { return (controller.transmitterMode === 2 || controller.transmitterMode === 4) ? _throttle : -_pitch }
    function _rightY() { return (controller.transmitterMode === 2 || controller.transmitterMode === 4) ? -_pitch : _throttle }
    function _leftLabel() {
        return (controller.transmitterMode >= 3 ? qsTr("Roll") : qsTr("Yaw")) + " · " +
               ((controller.transmitterMode === 2 || controller.transmitterMode === 4) ? qsTr("Throttle") : qsTr("Pitch"))
    }
    function _rightLabel() {
        return (controller.transmitterMode >= 3 ? qsTr("Yaw") : qsTr("Roll")) + " · " +
               ((controller.transmitterMode === 2 || controller.transmitterMode === 4) ? qsTr("Pitch") : qsTr("Throttle"))
    }

    Column {
        id:         mainCol
        width:      parent.width
        spacing:    ScreenTools.defaultFontPixelHeight * 0.5

        // ---- Which joystick, RC mode ----
        SetupCard {
            width:  parent.width
            title:  qsTr("Joystick")

            Item {
                width:  parent.width
                height: joystickCombo.height
                QGCLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    text:                   qsTr("Active joystick")
                    color:                  _tealLabel
                }
                QGCComboBox {
                    id:                     joystickCombo
                    anchors.right:          parent.right
                    width:                  Math.min(ScreenTools.defaultFontPixelWidth * 34, parent.width * 0.6)
                    model:                  joystickManager.joystickNames
                    onActivated:            joystickManager.activeJoystickName = textAt(index)
                    Component.onCompleted: {
                        var index = joystickCombo.find(joystickManager.activeJoystickName)
                        if (index === -1) {
                            console.warn(qsTr("Active joystick name not in combo"), joystickManager.activeJoystickName)
                        } else {
                            joystickCombo.currentIndex = index
                        }
                    }
                    Connections {
                        target: joystickManager
                        onAvailableJoysticksChanged: {
                            var index = joystickCombo.find(joystickManager.activeJoystickName)
                            if (index >= 0) {
                                joystickCombo.currentIndex = index
                            }
                        }
                    }
                }
            }

            Item {
                width:      parent.width
                height:     modeRow.height
                visible:    !_buttonsOnly
                QGCLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    text:                   qsTr("RC mode")
                    color:                  _tealLabel
                }
                // Segmented 1-4
                Row {
                    id:             modeRow
                    anchors.right:  parent.right
                    spacing:        -1
                    Repeater {
                        model: 4
                        Rectangle {
                            readonly property int  _mode:       index + 1
                            readonly property bool _selected:   controller.transmitterMode === _mode
                            width:          ScreenTools.defaultFontPixelHeight * 2
                            height:         ScreenTools.defaultFontPixelHeight * 1.7
                            color:          _selected ? _lime : "#1d1f21"
                            border.color:   Qt.rgba(1, 1, 1, 0.15)
                            border.width:   1
                            radius:         ScreenTools.defaultFontPixelHeight * 0.2
                            opacity:        controller.calibrating ? 0.4 : 1
                            QGCLabel {
                                anchors.centerIn:   parent
                                text:               parent._mode
                                color:              parent._selected ? "#111111" : "white"
                                font.bold:          true
                            }
                            MouseArea {
                                anchors.fill:   parent
                                enabled:        !controller.calibrating
                                onClicked:      controller.transmitterMode = parent._mode
                            }
                        }
                    }
                }
            }
        }

        // ---- Sticks, live ----
        SetupCard {
            width:      parent.width
            title:      qsTr("Sticks · live")
            visible:    !_buttonsOnly

            Row {
                width:      parent.width
                spacing:    ScreenTools.defaultFontPixelWidth * 2

                // The two sticks as pads
                Repeater {
                    model: 2
                    Column {
                        spacing: ScreenTools.defaultFontPixelHeight * 0.2
                        Rectangle {
                            width:          _padSize
                            height:         _padSize
                            radius:         ScreenTools.defaultFontPixelHeight * 0.5
                            color:          "#1d1f21"
                            border.color:   Qt.rgba(1, 1, 1, 0.12)
                            border.width:   1
                            Rectangle { x: parent.width / 2; y: parent.height * 0.06; width: 1; height: parent.height * 0.88; color: "#444444" }
                            Rectangle { y: parent.height / 2; x: parent.width * 0.06; height: 1; width: parent.width * 0.88; color: "#444444" }
                            Rectangle {
                                readonly property real _sx: index === 0 ? _leftX() : _rightX()
                                readonly property real _sy: index === 0 ? _leftY() : _rightY()
                                width:      ScreenTools.defaultFontPixelHeight * 0.9
                                height:     width
                                radius:     width / 2
                                color:      _lime
                                border.color: Qt.rgba(0.76, 0.906, 0.42, 0.3)
                                border.width: 3
                                x:          parent.width  / 2 + Math.max(-1, Math.min(1, _sx)) * parent.width  * 0.42 - width  / 2
                                y:          parent.height / 2 - Math.max(-1, Math.min(1, _sy)) * parent.height * 0.42 - height / 2
                            }
                        }
                        QGCLabel {
                            anchors.horizontalCenter:   parent.horizontalCenter
                            text:                       index === 0 ? _leftLabel() : _rightLabel()
                            color:                      _dim
                            font.pointSize:             ScreenTools.smallFontPointSize
                        }
                    }
                }

                // The four axes as bars, with the mapping state
                Column {
                    width:                  parent.width - (_padSize + parent.spacing) * 2
                    anchors.verticalCenter: parent.verticalCenter
                    spacing:                ScreenTools.defaultFontPixelHeight * 0.45

                    Repeater {
                        model: [
                            { name: globals.activeVehicle.sub ? qsTr("Lateral") : qsTr("Roll"),     key: "roll" },
                            { name: globals.activeVehicle.sub ? qsTr("Forward") : qsTr("Pitch"),    key: "pitch" },
                            { name: qsTr("Yaw"),                                                     key: "yaw" },
                            { name: qsTr("Throttle"),                                                key: "throttle" }
                        ]

                        Row {
                            spacing: ScreenTools.defaultFontPixelWidth

                            readonly property bool _mapped: modelData.key === "roll" ? controller.rollAxisMapped :
                                                            modelData.key === "pitch" ? controller.pitchAxisMapped :
                                                            modelData.key === "yaw" ? controller.yawAxisMapped : controller.throttleAxisMapped
                            readonly property real _value:  modelData.key === "roll" ? _roll :
                                                            modelData.key === "pitch" ? -_pitch :
                                                            modelData.key === "yaw" ? _yaw : _throttle

                            QGCLabel {
                                width:  ScreenTools.defaultFontPixelWidth * 9
                                text:   modelData.name
                                color:  _tealLabel
                            }
                            Item {
                                width:                  parent.parent.width - ScreenTools.defaultFontPixelWidth * 17
                                height:                 ScreenTools.defaultFontPixelHeight * 0.55
                                anchors.verticalCenter: parent.verticalCenter
                                Rectangle {
                                    anchors.fill:   parent
                                    radius:         height / 2
                                    color:          Qt.rgba(1, 1, 1, 0.1)
                                }
                                Rectangle {
                                    readonly property real _v:  Math.max(-1, Math.min(1, parent.parent._value))
                                    visible:    parent.parent._mapped
                                    x:          parent.width / 2 + Math.min(0, _v) * parent.width / 2
                                    width:      Math.abs(_v) * parent.width / 2
                                    height:     parent.height
                                    radius:     height / 2
                                    color:      _lime
                                }
                                Rectangle {
                                    x:          parent.width / 2 - 1
                                    y:          -2
                                    width:      2
                                    height:     parent.height + 4
                                    color:      "#888888"
                                }
                            }
                            QGCLabel {
                                width:                  ScreenTools.defaultFontPixelWidth * 6
                                horizontalAlignment:    Text.AlignRight
                                text:                   parent._mapped ? Math.round(parent._value * 100) + "%" : qsTr("Not mapped")
                                color:                  parent._mapped ? "white" : _dim
                                font.bold:              parent._mapped
                                font.pointSize:         parent._mapped ? ScreenTools.defaultFontPointSize : ScreenTools.smallFontPointSize
                            }
                        }
                    }
                }
            }
        }

        // ---- Buttons, live ----
        SetupCard {
            width:  parent.width
            title:  qsTr("Buttons · live")

            Flow {
                width:      parent.width
                spacing:    ScreenTools.defaultFontPixelWidth * 0.5
                Connections {
                    target:     _activeJoystick
                    onRawButtonPressedChanged: {
                        if (buttonMonitorRepeater.itemAt(index)) {
                            buttonMonitorRepeater.itemAt(index).pressed = pressed
                        }
                    }
                }
                Repeater {
                    id:         buttonMonitorRepeater
                    model:      _activeJoystick ? _activeJoystick.totalButtonCount : []
                    Rectangle {
                        width:          ScreenTools.defaultFontPixelHeight * 1.6
                        height:         width
                        radius:         ScreenTools.defaultFontPixelHeight * 0.3
                        color:          pressed ? _lime : "#1d1f21"
                        border.color:   pressed ? _lime : Qt.rgba(1, 1, 1, 0.2)
                        border.width:   1
                        property bool pressed
                        QGCLabel {
                            anchors.centerIn:   parent
                            color:              pressed ? "#111111" : "white"
                            font.bold:          true
                            text:               modelData
                        }
                    }
                }
            }
        }
    }
}
