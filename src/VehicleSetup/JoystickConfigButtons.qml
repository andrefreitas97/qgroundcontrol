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

// Joystick Buttons tab, in the app's style: one dark row per button with its number (lit while the button is
// pressed, to find which number a physical button is), its function and Repeat. Firmware with joystick button
// parameters (ArduSub) also gets the shift function, as before.
Item {
    width:  parent ? parent.width : 0
    height: card.height + ScreenTools.defaultFontPixelHeight

    readonly property color _lime:      "#c2e76b"
    readonly property color _tealLabel: "#7fb6c1"
    readonly property color _dim:       "#9aa0a6"
    readonly property real  _badgeSize: ScreenTools.defaultFontPixelHeight * 1.5
    readonly property real  _repeatW:   ScreenTools.defaultFontPixelWidth * 9

    Connections {
        target: _activeJoystick
        onRawButtonPressedChanged: (index, pressed) => {
            if (buttonActionRepeater.itemAt(index)) {
                buttonActionRepeater.itemAt(index).pressed = pressed
            }
            if (jsButtonActionRepeater.itemAt(index)) {
                jsButtonActionRepeater.itemAt(index).pressed = pressed
            }
        }
    }

    SetupCard {
        id:         card
        width:      parent.width
        title:      qsTr("Buttons")
        spacing:    ScreenTools.defaultFontPixelHeight * 0.2

        // Column titles
        Row {
            x:          ScreenTools.defaultFontPixelWidth * 0.5
            spacing:    ScreenTools.defaultFontPixelWidth
            QGCLabel { width: _badgeSize; text: "#"; color: _dim; font.bold: true; font.pointSize: ScreenTools.smallFontPointSize; horizontalAlignment: Text.AlignHCenter }
            QGCLabel {
                width:          globals.activeVehicle.supportsJSButton ? ScreenTools.defaultFontPixelWidth * 26 : card.width - _badgeSize - _repeatW - ScreenTools.defaultFontPixelWidth * 6
                text:           qsTr("FUNCTION")
                color:          _dim
                font.bold:      true
                font.pointSize: ScreenTools.smallFontPointSize
            }
            QGCLabel {
                text:           globals.activeVehicle.supportsJSButton ? qsTr("WITH SHIFT") : qsTr("REPEAT")
                color:          _dim
                font.bold:      true
                font.pointSize: ScreenTools.smallFontPointSize
            }
        }

        // ---- QGC button actions (ArduCopter and the rest) ----
        Repeater {
            id:             buttonActionRepeater
            model:          !globals.activeVehicle.supportsJSButton && _activeJoystick ? Math.min(_activeJoystick.totalButtonCount, _maxButtons) : []

            Rectangle {
                width:      card.width - card.padding * 2
                height:     buttonRow.height + ScreenTools.defaultFontPixelHeight * 0.3
                radius:     ScreenTools.defaultFontPixelHeight * 0.25
                color:      pressed ? Qt.rgba(0.76, 0.906, 0.42, 0.1) : (index % 2 ? Qt.rgba(1, 1, 1, 0.03) : "transparent")

                property bool pressed
                property var  currentAssignableAction: _activeJoystick ? _activeJoystick.assignableActions.get(buttonActionCombo.currentIndex) : null

                Row {
                    id:                     buttonRow
                    x:                      ScreenTools.defaultFontPixelWidth * 0.5
                    anchors.verticalCenter: parent.verticalCenter
                    spacing:                ScreenTools.defaultFontPixelWidth

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width:                  _badgeSize
                        height:                 width
                        radius:                 ScreenTools.defaultFontPixelHeight * 0.3
                        color:                  parent.parent.pressed ? _lime : "#1d1f21"
                        border.color:           parent.parent.pressed ? _lime : Qt.rgba(1, 1, 1, 0.2)
                        border.width:           1
                        QGCLabel {
                            anchors.centerIn:   parent
                            color:              parent.parent.parent.pressed ? "#111111" : "white"
                            font.bold:          true
                            text:               modelData
                        }
                    }
                    QGCComboBox {
                        id:                         buttonActionCombo
                        anchors.verticalCenter:     parent.verticalCenter
                        width:                      card.width - _badgeSize - _repeatW - ScreenTools.defaultFontPixelWidth * 6
                        model:                      _activeJoystick ? _activeJoystick.assignableActionTitles : []

                        function _findCurrentButtonAction() {
                            if(_activeJoystick) {
                                var i = find(_activeJoystick.buttonActions[modelData])
                                if(i < 0) i = 0
                                currentIndex = i
                            }
                        }

                        Component.onCompleted:  _findCurrentButtonAction()
                        onModelChanged:         _findCurrentButtonAction()
                        onActivated:            _activeJoystick.setButtonAction(modelData, textAt(index))
                    }
                    Item {
                        width:                  _repeatW
                        height:                 repeatSwitch.height
                        anchors.verticalCenter: parent.verticalCenter
                        QGCSwitch {
                            id:                     repeatSwitch
                            anchors.verticalCenter: parent.verticalCenter
                            enabled:                currentAssignableAction && _activeJoystick.calibrated && currentAssignableAction.canRepeat
                            onClicked: {
                                _activeJoystick.setButtonRepeat(modelData, checked)
                            }
                            Component.onCompleted: {
                                if(_activeJoystick) {
                                    checked = _activeJoystick.getButtonRepeat(modelData)
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---- Firmware button functions (ArduSub: BTNn_FUNCTION / BTNn_SFUNCTION) ----
        Repeater {
            id:     jsButtonActionRepeater
            model:  globals.activeVehicle.supportsJSButton && _activeJoystick ? Math.min(_activeJoystick.totalButtonCount, _maxButtons) : 0

            Rectangle {
                width:      card.width - card.padding * 2
                height:     jsRow.height + ScreenTools.defaultFontPixelHeight * 0.3
                radius:     ScreenTools.defaultFontPixelHeight * 0.25
                color:      pressed ? Qt.rgba(0.76, 0.906, 0.42, 0.1) : (index % 2 ? Qt.rgba(1, 1, 1, 0.03) : "transparent")

                property var parameterName: `BTN${index}_FUNCTION`
                property var parameterShiftName: `BTN${index}_SFUNCTION`
                property bool hasFirmwareSupport: controller.parameterExists(-1, parameterName)

                property bool pressed
                property var  currentAssignableAction: _activeJoystick ? _activeJoystick.assignableActions.get(buttonActionCombo.currentIndex) : null

                Row {
                    id:                     jsRow
                    x:                      ScreenTools.defaultFontPixelWidth * 0.5
                    anchors.verticalCenter: parent.verticalCenter
                    spacing:                ScreenTools.defaultFontPixelWidth

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width:                  _badgeSize
                        height:                 width
                        radius:                 ScreenTools.defaultFontPixelHeight * 0.3
                        color:                  parent.parent.pressed ? _lime : "#1d1f21"
                        border.color:           parent.parent.pressed ? _lime : Qt.rgba(1, 1, 1, 0.2)
                        border.width:           1
                        QGCLabel {
                            anchors.centerIn:   parent
                            color:              parent.parent.parent.pressed ? "#111111" : "white"
                            font.bold:          true
                            text:               modelData
                        }
                    }

                    QGCComboBox {
                        id:                         buttonActionCombo
                        anchors.verticalCenter:     parent.verticalCenter
                        width:                      ScreenTools.defaultFontPixelWidth * 26
                        property Fact fact:         controller.parameterExists(-1, parameterName) ? controller.getParameterFact(-1, parameterName) : null
                        property Fact fact_shift:   controller.parameterExists(-1, parameterShiftName) ? controller.getParameterFact(-1, parameterShiftName) : null
                        property var factOptions:   fact ? fact.enumStrings : [];
                        property var qgcActions:    _activeJoystick.assignableActionTitles.filter(
                            function(s) {
                                return [
                                    s.includes("Camera")
                                    , s.includes("Stream")
                                    , s.includes("Stream")
                                    , s.includes("Zoom")
                                    , s.includes("Gimbal")
                                    , s.includes("No Action")
                                ].some(Boolean)
                            }
                        )

                        model:                      [...qgcActions, ...factOptions]
                        property var isFwAction:    currentIndex >= qgcActions.length

                        function _findCurrentButtonAction() {
                            // Find the index in the dropdown of the current action, checks FW and QGC actions
                            if(_activeJoystick) {
                                if (fact && fact.value > 0) {
                                    // This is a firmware function
                                    currentIndex = qgcActions.length + fact.enumIndex
                                    // For sanity reasons, make sure qgc is set to "no action" if the firmware is set to do something
                                    _activeJoystick.setButtonAction(modelData, "No Action")
                                } else {
                                    // If there is not firmware function, check QGC ones
                                    currentIndex = find(_activeJoystick.buttonActions[modelData])
                                }
                            }
                        }

                        Component.onCompleted:  _findCurrentButtonAction()
                        onModelChanged:         _findCurrentButtonAction()
                        onActivated:            function (optionIndex) {
                            var func = textAt(optionIndex)
                            if (factOptions.indexOf(func) > -1) {
                                // This is a FW action, set parameter to the action and set QGC's handler to No Action
                                fact.enumStringValue = func
                                _activeJoystick.setButtonAction(modelData, "No Action")
                            } else {
                                // This is a QGC action, set parameters to Disabled and QGC to the desired action
                                _activeJoystick.setButtonAction(modelData, func)
                                fact.value = 0
                                fact_shift.value = 0
                            }
                        }
                    }

                    FactComboBox {
                        id:                     shiftJSButtonActionCombo
                        anchors.verticalCenter: parent.verticalCenter
                        width:                  ScreenTools.defaultFontPixelWidth * 26
                        fact:                   controller.parameterExists(-1, parameterShiftName) ? controller.getParameterFact(-1, parameterShiftName) : null;
                        indexModel:             false
                        visible:                buttonActionCombo.isFwAction
                    }

                    QGCLabel {
                        text:                   qsTr("QGC functions do not support shift actions")
                        color:                  _dim
                        font.pointSize:         ScreenTools.smallFontPointSize
                        visible:                hasFirmwareSupport && !buttonActionCombo.isFwAction
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    QGCLabel {
                        text:                   qsTr("No firmware support")
                        color:                  _dim
                        font.pointSize:         ScreenTools.smallFontPointSize
                        visible:                !hasFirmwareSupport
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }

        QGCLabel {
            width:          parent.width
            wrapMode:       Text.WordWrap
            color:          _dim
            font.pointSize: ScreenTools.smallFontPointSize
            text:           qsTr("Press a button on the joystick to find its row (its number lights up). Buttons with the same function must be pressed together.")
        }
    }
}
