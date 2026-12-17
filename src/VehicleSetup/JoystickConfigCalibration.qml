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

// Joystick Calibration tab, in the app's style: a card with the two sticks (where to move them), the current
// instruction in large text and Skip / Cancel / Next; then a card with every raw axis (drag one sideways to
// set its deadband when Deadbands is on in Advanced).
Item {
    width:  parent ? parent.width : 0
    height: calCol.height + ScreenTools.defaultFontPixelHeight

    readonly property color _lime:      "#c2e76b"
    readonly property color _tealLabel: "#7fb6c1"
    readonly property color _dim:       "#9aa0a6"

    Column {
        id:         calCol
        width:      parent.width
        spacing:    ScreenTools.defaultFontPixelHeight * 0.5

        SetupCard {
            width:      parent.width
            title:      qsTr("Calibration")
            titleRight: controller.calibrating ? qsTr("IN PROGRESS") : (_activeJoystick.calibrated ? qsTr("CALIBRATED") : qsTr("NOT CALIBRATED"))
            titleRightColor: controller.calibrating ? _lime : (_activeJoystick.calibrated ? "#40c463" : "#ff9f43")

            Row {
                width:      parent.width
                spacing:    ScreenTools.defaultFontPixelWidth * 2

                // The two sticks: where each one is now
                Rectangle {
                    id:             sticksPanel
                    width:          Math.min(Math.round(ScreenTools.defaultFontPixelWidth * 40), parent.width * 0.45)
                    height:         Math.round(width * 0.5)
                    radius:         ScreenTools.defaultFontPixelHeight * 0.5
                    color:          "#1d1f21"
                    border.color:   Qt.rgba(1, 1, 1, 0.12)
                    border.width:   1
                    property bool hasStickPositions: controller.stickPositions.length === 4

                    Repeater {
                        model: 2
                        Item {
                            anchors.fill: parent
                            Rectangle {     // stick area
                                width:          parent.width * 0.36
                                height:         width
                                radius:         width * 0.5
                                color:          "transparent"
                                border.color:   "#555555"
                                border.width:   1
                                x:              (parent.width  * (index === 0 ? 0.25 : 0.75)) - (width  * 0.5)
                                y:              (parent.height * 0.5)  - (height * 0.5)
                            }
                            Rectangle {     // cross
                                width: 1; height: parent.height * 0.36; color: "#444444"
                                x: parent.width * (index === 0 ? 0.25 : 0.75); y: parent.height * 0.32
                            }
                            Rectangle {
                                height: 1; width: parent.height * 0.36; color: "#444444"
                                y: parent.height * 0.5; x: parent.width * (index === 0 ? 0.25 : 0.75) - width / 2
                            }
                            Rectangle {     // stick position
                                color:          _lime
                                width:          sticksPanel.width * 0.05
                                height:         width
                                radius:         width * 0.5
                                border.color:   Qt.rgba(0.76, 0.906, 0.42, 0.3)
                                border.width:   3
                                visible:        sticksPanel.hasStickPositions
                                x:              (parent.width  * controller.stickPositions[index === 0 ? 0 : 2]) - (width  * 0.5)
                                y:              (parent.height * controller.stickPositions[index === 0 ? 1 : 3]) - (height * 0.5)
                            }
                        }
                    }
                }

                // Instruction and buttons
                Column {
                    width:                  parent.width - sticksPanel.width - parent.spacing
                    anchors.verticalCenter: parent.verticalCenter
                    spacing:                ScreenTools.defaultFontPixelHeight * 0.6

                    QGCLabel {
                        width:          parent.width
                        wrapMode:       Text.WordWrap
                        text:           controller.statusText !== "" ? controller.statusText :
                                        (_activeJoystick.requiresCalibration ? qsTr("Tap Start, then follow the steps here.") : qsTr("This joystick doesn't need calibration."))
                        font.pointSize: ScreenTools.mediumFontPointSize
                        font.bold:      true
                    }

                    Row {
                        spacing:    ScreenTools.defaultFontPixelWidth
                        visible:    _activeJoystick.requiresCalibration
                        QGCButton {
                            id:         skipButton
                            text:       qsTr("Skip")
                            enabled:    controller.calibrating ? controller.skipEnabled : false
                            width:      ScreenTools.defaultFontPixelWidth * 10
                            onClicked:  controller.skipButtonClicked()
                        }
                        QGCButton {
                            text:       qsTr("Cancel")
                            width:      ScreenTools.defaultFontPixelWidth * 10
                            enabled:    controller.calibrating
                            onClicked: {
                                if(controller.calibrating)
                                    controller.cancelButtonClicked()
                            }
                        }
                        QGCButton {
                            id:         nextButton
                            primary:    true
                            enabled:    controller.calibrating ? controller.nextEnabled : true
                            text:       controller.calibrating ? qsTr("Next") : qsTr("Start")
                            width:      ScreenTools.defaultFontPixelWidth * 10
                            onClicked:  controller.nextButtonClicked()
                        }
                    }
                }
            }
        }

        // Every raw axis of the joystick
        SetupCard {
            width:  parent.width
            title:  qsTr("Axes · raw")

            Connections {
                target: controller
                onAxisValueChanged: (axis, value) => {
                    if (axisMonitorRepeater.itemAt(axis)) {
                        axisMonitorRepeater.itemAt(axis).axis.axisValue = value
                    }
                }
                onAxisDeadbandChanged: {
                    if (axisMonitorRepeater.itemAt(axis)) {
                        axisMonitorRepeater.itemAt(axis).axis.deadbandValue = value
                    }
                }
            }

            Repeater {
                id:             axisMonitorRepeater
                model:          _activeJoystick ? _activeJoystick.axisCount : 0

                Row {
                    spacing:    ScreenTools.defaultFontPixelWidth
                    // Need this to get to loader from Connections above
                    property Item axis: theAxis
                    QGCLabel {
                        id:     axisLabel
                        width:  ScreenTools.defaultFontPixelWidth * 7
                        text:   qsTr("Axis %1").arg(modelData)
                        color:  _tealLabel
                    }
                    AxisMonitor {
                        id:                     theAxis
                        anchors.verticalCenter: axisLabel.verticalCenter
                        height:                 ScreenTools.defaultFontPixelHeight
                        width:                  Math.min(ScreenTools.defaultFontPixelWidth * 40, calCol.width - ScreenTools.defaultFontPixelWidth * 12)
                        narrowIndicator:        true
                        mapped:                 true
                        reversed:               false
                        MouseArea {
                            id:                 deadbandMouseArea
                            anchors.fill:       parent.item
                            enabled:            controller.deadbandToggle
                            preventStealing:    true
                            property real startX
                            property real direction
                            onPressed: {
                                startX = mouseX
                                direction = startX > width/2 ? 1 : -1
                                parent.item.deadbandColor = "#3C6315"
                            }
                            onPositionChanged: {
                                var mouseToDeadband = 32768/(width/2) // Factor to have deadband follow the mouse movement
                                var newValue = parent.item.deadbandValue + direction*(mouseX - startX)*mouseToDeadband
                                if ((newValue > 0) && (newValue <32768)){parent.item.deadbandValue=newValue;}
                                startX = mouseX
                            }
                            onReleased: {
                                controller.setDeadbandValue(modelData,parent.item.deadbandValue)
                                parent.item.deadbandColor = "#8c161a"
                            }
                        }
                    }
                }
            }
        }
    }
}
