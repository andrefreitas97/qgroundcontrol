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

// Joystick Advanced tab, in the app's style: Throttle and Response cards, and an Expert card whose settings
// only show once its switch is on (as the "careful!" checkbox before). Same settings and logic as before.
Item {
    width:  parent ? parent.width : 0
    height: advCol.height + ScreenTools.defaultFontPixelHeight

    readonly property color _tealLabel: "#7fb6c1"
    readonly property color _dim:       "#9aa0a6"
    readonly property real  _rowHeight: ScreenTools.defaultFontPixelHeight * 1.8

    Column {
        id:         advCol
        width:      parent.width
        spacing:    ScreenTools.defaultFontPixelHeight * 0.5

        // ---- Throttle ----
        SetupCard {
            width:  parent.width
            title:  qsTr("Throttle")

            QGCRadioButton {
                text:               qsTr("Full down stick is zero throttle")
                checked:            _activeJoystick ? _activeJoystick.throttleMode === 1 : false
                onClicked:          _activeJoystick.throttleMode = 1
            }
            QGCRadioButton {
                text:               qsTr("Center stick is zero throttle")
                checked:            _activeJoystick ? _activeJoystick.throttleMode === 0 : false
                onClicked:          _activeJoystick.throttleMode = 0
            }
            Item {
                width:      parent.width
                height:     _rowHeight
                visible:    _activeJoystick ? _activeJoystick.throttleMode === 0 : false
                QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Spring loaded throttle smoothing"); color: _tealLabel }
                QGCSwitch {
                    anchors.right:          parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    checked:                _activeJoystick ? _activeJoystick.accumulator : false
                    onClicked:              _activeJoystick.accumulator = checked
                }
            }
            Item {
                width:      parent.width
                height:     _rowHeight
                visible:    globals.activeVehicle.supportsNegativeThrust
                QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Allow negative Thrust"); color: _tealLabel }
                QGCSwitch {
                    anchors.right:          parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    enabled:                globals.activeVehicle.supportsNegativeThrust
                    checked:                _activeJoystick ? _activeJoystick.negativeThrust : false
                    onClicked:              _activeJoystick.negativeThrust = checked
                }
            }
        }

        // ---- Response ----
        SetupCard {
            width:  parent.width
            title:  qsTr("Response")

            Item {
                width:  parent.width
                height: _rowHeight
                QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Exponential"); color: _tealLabel }
                Row {
                    anchors.right:          parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing:                ScreenTools.defaultFontPixelWidth
                    QGCSlider {
                        id:             expoSlider
                        width:          ScreenTools.defaultFontPixelWidth * 20
                        minimumValue:   0
                        maximumValue:   0.75
                        Component.onCompleted: value = -_activeJoystick.exponential
                        onValueChanged: _activeJoystick.exponential = -value
                    }
                    QGCLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        width:                  ScreenTools.defaultFontPixelWidth * 5
                        text:                   expoSlider.value.toFixed(2)
                        font.bold:              true
                    }
                }
            }
        }

        // ---- Expert ----
        SetupCard {
            width:  parent.width
            title:  qsTr("Expert settings")

            Item {
                width:  parent.width
                height: _rowHeight
                QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Enable further advanced settings (careful!)"); color: _tealLabel }
                QGCSwitch {
                    id:                     advancedSettings
                    anchors.right:          parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    checked:                globals.activeVehicle.joystickMode !== 0
                    onClicked: {
                        if (!checked) {
                            globals.activeVehicle.joystickMode = 0
                        }
                    }
                }
            }
            Item {
                width:      parent.width
                height:     _rowHeight
                visible:    advancedSettings.checked
                QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Axis frequency (Hz)"); color: _tealLabel }
                QGCTextField {
                    anchors.right:          parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width:                  ScreenTools.defaultFontPixelWidth * 10
                    text:                   _activeJoystick.axisFrequencyHz
                    enabled:                advancedSettings.checked
                    validator:              DoubleValidator { bottom: _activeJoystick.minAxisFrequencyHz; top: _activeJoystick.maxAxisFrequencyHz; }
                    inputMethodHints:       Qt.ImhFormattedNumbersOnly
                    onEditingFinished: {
                        _activeJoystick.axisFrequencyHz = parseFloat(text)
                    }
                }
            }
            Item {
                width:      parent.width
                height:     _rowHeight
                visible:    advancedSettings.checked
                QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Button repeat frequency (Hz)"); color: _tealLabel }
                QGCTextField {
                    anchors.right:          parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width:                  ScreenTools.defaultFontPixelWidth * 10
                    text:                   _activeJoystick.buttonFrequencyHz
                    enabled:                advancedSettings.checked
                    validator:              DoubleValidator { bottom: _activeJoystick.minButtonFrequencyHz; top: _activeJoystick.maxButtonFrequencyHz; }
                    inputMethodHints:       Qt.ImhFormattedNumbersOnly
                    onEditingFinished: {
                        _activeJoystick.buttonFrequencyHz = parseFloat(text)
                    }
                }
            }
            Item {
                width:      parent.width
                height:     _rowHeight
                visible:    advancedSettings.checked
                QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Enable circle correction"); color: _tealLabel }
                QGCSwitch {
                    anchors.right:          parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    checked:                globals.activeVehicle.joystickMode !== 0
                    enabled:                advancedSettings.checked
                    Component.onCompleted: {
                        checked = _activeJoystick.circleCorrection
                    }
                    onClicked: {
                        _activeJoystick.circleCorrection = checked
                    }
                }
            }
            Item {
                width:      parent.width
                height:     _rowHeight
                visible:    advancedSettings.checked
                QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Deadbands"); color: _tealLabel }
                QGCSwitch {
                    anchors.right:          parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    enabled:                advancedSettings.checked
                    checked:                controller.deadbandToggle
                    onClicked:              controller.deadbandToggle = checked
                }
            }
            QGCLabel {
                width:              parent.width
                font.pointSize:     ScreenTools.smallFontPointSize
                wrapMode:           Text.WordWrap
                color:              _dim
                visible:            advancedSettings.checked
                text:   qsTr("Deadband can be set during the first ") +
                        qsTr("step of calibration by gently wiggling each axis. ") +
                        qsTr("Deadband can also be adjusted by clicking and ") +
                        qsTr("dragging vertically on the corresponding axis monitor.")
            }
        }
    }
}
