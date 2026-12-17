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

/// Joystick Config
SetupPage {
    id:                 joystickPage
    pageComponent:      pageComponent
    pageName:           qsTr("Joystick")
    // Header: the joystick's name, its state on the line below and the Enabled switch on the right
    headerTitle:        qsTr("JOYSTICK") + (_joystick ? "  ·  " + _joystick.name.toUpperCase() : "")
    pageDescription:    !_joystick ? "" :
                        ((_joystick.axisCount === 0 ? qsTr("Buttons only") : (_joystick.calibrated ? qsTr("Calibrated") : qsTr("Not calibrated: calibrate before enabling")))
                         + "  ·  " + qsTr("%1 axes").arg(_joystick.axisCount) + "  ·  " + qsTr("%1 buttons").arg(_joystick.totalButtonCount))
    headerRightComponent: enableComponent

    readonly property real  _maxButtons:         64
    readonly property real  _attitudeLabelWidth: ScreenTools.defaultFontPixelWidth * 12

    property var  _joystick:                joystickManager.activeJoystick
    property bool _joystickNeedsCalibration: _joystick ? (!_joystick.calibrated && _joystick.axisCount !== 0) : true

    // Enable switch (was the "Enable joystick input" checkbox on the General tab)
    Component {
        id: enableComponent

        Row {
            spacing: ScreenTools.defaultFontPixelWidth * 0.8

            QGCLabel {
                anchors.verticalCenter: parent.verticalCenter
                text:                   _joystickNeedsCalibration ? qsTr("CALIBRATE FIRST") : (enabledSwitch.checked ? qsTr("ENABLED") : qsTr("DISABLED"))
                color:                  _joystickNeedsCalibration ? "#ff9f43" : "white"
                font.bold:              true
                font.pointSize:         ScreenTools.smallFontPointSize
            }
            QGCSwitch {
                id:                     enabledSwitch
                anchors.verticalCenter: parent.verticalCenter
                enabled:                !_joystickNeedsCalibration
                onClicked: {
                    globals.activeVehicle.joystickEnabled = checked
                    globals.activeVehicle.saveJoystickSettings()
                }
                Component.onCompleted: {
                    checked = globals.activeVehicle.joystickEnabled
                }
                Connections {
                    target: globals.activeVehicle
                    onJoystickEnabledChanged: {
                        enabledSwitch.checked = globals.activeVehicle.joystickEnabled
                    }
                }
                Connections {
                    target: joystickManager
                    onActiveJoystickChanged: {
                        if(_joystick) {
                            enabledSwitch.checked = Qt.binding(function() { return _joystick.calibrated && globals.activeVehicle.joystickEnabled })
                        }
                    }
                }
            }
        }
    }

    Connections {
        target: joystickManager
        onAvailableJoysticksChanged: {
            if(joystickManager.joysticks.length === 0) {
                summaryButton.checked = true
                setupView.showSummaryPanel()
            }
        }
    }

    Component {
        id: pageComponent
        Item {
            width:  availableWidth
            height: bar.height + joyLoader.height + ScreenTools.defaultFontPixelHeight * 0.5

            readonly property real  labelToMonitorMargin:   ScreenTools.defaultFontPixelWidth * 3

            property var  _activeJoystick:          joystickManager.activeJoystick
            property bool _allowJoystickSelection:  QGroundControl.corePlugin.options.allowJoystickSelection

            function setupPageCompleted() {
                controller.start()
            }

            JoystickConfigController {
                id:             controller
            }

            QGCTabBar {
                id:             bar
                width:          parent.width
                Component.onCompleted: {
                    if (_activeJoystick) {
                        if (_activeJoystick.axisCount == 0) {
                            currentIndex = _allowJoystickSelection ? 0 : 1
                        } else {
                            currentIndex = _activeJoystick.calibrated ? 0 : 2
                        }
                    } else {
                        currentIndex = 0
                    }
                }
                anchors.top:    parent.top
                spacing:        ScreenTools.defaultFontPixelWidth * 0.6
                QGCTabButton {
                    text:       qsTr("General")
                    visible:    _allowJoystickSelection
                }
                QGCTabButton {
                    text:       qsTr("Buttons")
                }
                QGCTabButton {
                    text:       qsTr("Calibration")
                    visible:    _activeJoystick.axisCount != 0
                }
                QGCTabButton {
                    text:       qsTr("Advanced")
                    visible:    _activeJoystick.axisCount != 0
                }
            }

            property var pages:  ["JoystickConfigGeneral.qml", "JoystickConfigButtons.qml", "JoystickConfigCalibration.qml", "JoystickConfigAdvanced.qml"]

            Loader {
                id:             joyLoader
                source:         pages[bar.currentIndex]
                width:          parent.width
                anchors.top:    bar.bottom
                anchors.topMargin: ScreenTools.defaultFontPixelHeight * 0.5
            }
        }
    }
}


