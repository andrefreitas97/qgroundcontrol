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
import QGroundControl.FactSystem    1.0
import QGroundControl.FactControls  1.0
import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Controllers   1.0

// Vibration (ArduPilot VIBRATION message), in the app's style: one bar per axis coloured by level
// (green below 30 m/s², orange 30–60, red above), dashed lines at 30 and 60, the value under each bar,
// and the clipping count of each accelerometer in large numbers.
AnalyzePage {
    id:                 vibrationPage
    pageComponent:      pageComponent
    allowPopout:        true

    property var    _activeVehicle: QGroundControl.multiVehicleManager.activeVehicle ? QGroundControl.multiVehicleManager.activeVehicle : QGroundControl.multiVehicleManager.offlineEditingVehicle
    property bool   _available:     !isNaN(_activeVehicle.vibration.xAxis.rawValue)
    property real   _barWidth:      ScreenTools.defaultFontPixelWidth * 7
    property real   _barHeight:     ScreenTools.defaultFontPixelHeight * 10

    readonly property real _barMaximum:     90.0
    readonly property real _barBadValue:    60.0
    readonly property real _barMidValue:    30.0

    readonly property color _teal:      "#003b4a"
    readonly property color _green:     "#40c463"
    readonly property color _orange:    "#ff9f43"
    readonly property color _red:       "#ff6b5e"
    readonly property color _dim:       "#9aa0a6"

    function _levelColor(value) {
        if (isNaN(value)) return _dim
        return value < _barMidValue ? _green : (value < _barBadValue ? _orange : _red)
    }

    function _vehicleName() {
        var v = QGroundControl.multiVehicleManager.activeVehicle
        if (!v) {
            return ""
        }
        var name = v.droneModelName !== "" ? v.droneModelName : qsTr("Vehicle")
        return name + " #" + (v.droneUnit > 0 ? ("00" + v.droneUnit).slice(-3) : v.id)
    }

    QGCPalette { id:qgcPal; colorGroupEnabled: true }

    Component {
        id: pageComponent

        ColumnLayout {
            width:      availableWidth
            spacing:    0

            Rectangle {
                Layout.fillWidth:       true
                Layout.preferredHeight: titleLabel.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.5
                color:                  _teal
                QGCLabel {
                    id:                     titleLabel
                    x:                      ScreenTools.defaultFontPixelWidth
                    anchors.verticalCenter: parent.verticalCenter
                    text:                   _vehicleName() !== "" ? qsTr("VIBRATION · %1").arg(_vehicleName().toUpperCase()) : qsTr("VIBRATION")
                    color:                  "white"
                    font.bold:              true
                    font.letterSpacing:     1
                    font.pointSize:         ScreenTools.smallFontPointSize
                }
            }

            Rectangle {
                Layout.fillWidth:       true
                Layout.preferredHeight: content.implicitHeight + ScreenTools.defaultFontPixelHeight * 1.5
                color:                  qgcPal.windowShade

                RowLayout {
                    id:                 content
                    anchors.left:       parent.left
                    anchors.right:      parent.right
                    anchors.top:        parent.top
                    anchors.margins:    ScreenTools.defaultFontPixelHeight * 0.75
                    spacing:            ScreenTools.defaultFontPixelWidth * 3

                    // ---- The three axes ----
                    Repeater {
                        model: [ [ "X", _activeVehicle.vibration.xAxis ], [ "Y", _activeVehicle.vibration.yAxis ], [ "Z", _activeVehicle.vibration.zAxis ] ]

                        ColumnLayout {
                            Layout.alignment:   Qt.AlignTop
                            spacing:            ScreenTools.defaultFontPixelHeight * 0.3

                            property real _value: modelData[1].rawValue

                            Rectangle {
                                Layout.alignment:       Qt.AlignHCenter
                                Layout.preferredWidth:  _barWidth
                                Layout.preferredHeight: _barHeight
                                radius:                 ScreenTools.defaultFontPixelHeight * 0.3
                                color:                  Qt.rgba(1, 1, 1, 0.07)
                                clip:                   true

                                Rectangle {     // the level
                                    anchors.bottom: parent.bottom
                                    width:          parent.width
                                    height:         isNaN(parent.parent._value) ? 0 : parent.height * Math.min(_barMaximum, parent.parent._value) / _barMaximum
                                    color:          _levelColor(parent.parent._value)
                                }

                                // Dashed limit lines: 30 (orange) and 60 (red)
                                Repeater {
                                    model: [ [ _barMidValue, _orange ], [ _barBadValue, _red ] ]
                                    Row {
                                        y:          parent.height * (1 - modelData[0] / _barMaximum)
                                        spacing:    3
                                        property color dashColor: modelData[1]
                                        Repeater {
                                            model: Math.ceil(_barWidth / 7)
                                            Rectangle { width: 4; height: 2; color: parent.dashColor }
                                        }
                                    }
                                }
                            }

                            QGCLabel {
                                Layout.alignment:   Qt.AlignHCenter
                                text:               isNaN(parent._value) ? "—" : parent._value.toFixed(0)
                                color:              _levelColor(parent._value)
                                font.bold:          true
                                font.pointSize:     ScreenTools.largeFontPointSize
                            }
                            QGCLabel {
                                Layout.alignment:   Qt.AlignHCenter
                                text:               qsTr("%1 · m/s²").arg(modelData[0])
                                color:              _dim
                                font.bold:          true
                                font.pointSize:     ScreenTools.smallFontPointSize
                            }
                        }
                    }

                    // ---- Key and clipping ----
                    ColumnLayout {
                        Layout.alignment:   Qt.AlignTop
                        Layout.fillWidth:   true
                        spacing:            ScreenTools.defaultFontPixelHeight * 0.3

                        QGCLabel { textFormat: Text.StyledText; text: qsTr("<font color='%1'><b>Below 30</b></font> good").arg(_green) }
                        QGCLabel { textFormat: Text.StyledText; text: qsTr("<font color='%1'><b>30–60</b></font> check props and mounting").arg(_orange) }
                        QGCLabel { textFormat: Text.StyledText; text: qsTr("<font color='%1'><b>Above 60</b></font> don't fly").arg(_red) }

                        Item { Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 0.5; width: 1 }

                        QGCLabel {
                            text:               qsTr("CLIPPING")
                            color:              _dim
                            font.bold:          true
                            font.letterSpacing: 1
                            font.pointSize:     ScreenTools.smallFontPointSize
                        }
                        Row {
                            spacing: ScreenTools.defaultFontPixelWidth * 3
                            Repeater {
                                model: [ [ qsTr("Accel 1"), _activeVehicle.vibration.clipCount1 ],
                                         [ qsTr("Accel 2"), _activeVehicle.vibration.clipCount2 ],
                                         [ qsTr("Accel 3"), _activeVehicle.vibration.clipCount3 ] ]
                                Column {
                                    property real _count: modelData[1].rawValue
                                    QGCLabel {
                                        anchors.horizontalCenter:   parent.horizontalCenter
                                        text:                       isNaN(parent._count) ? "—" : parent._count
                                        color:                      isNaN(parent._count) ? _dim : (parent._count > 0 ? _red : _green)
                                        font.bold:                  true
                                        font.pointSize:             ScreenTools.largeFontPointSize
                                    }
                                    QGCLabel {
                                        anchors.horizontalCenter:   parent.horizontalCenter
                                        text:                       modelData[0]
                                        color:                      _dim
                                        font.pointSize:             ScreenTools.smallFontPointSize
                                    }
                                }
                            }
                        }
                        QGCLabel {
                            Layout.fillWidth:   true
                            wrapMode:           Text.WordWrap
                            color:              "#cfd3d6"
                            font.pointSize:     ScreenTools.smallFontPointSize
                            text:               qsTr("Clipping should stay at 0; any rise means the accelerometer saw more than it can measure.")
                        }
                    }
                }

                // No VIBRATION message from the vehicle
                Rectangle {
                    anchors.fill:   parent
                    color:          qgcPal.windowShade
                    opacity:        0.85
                    visible:        !_available
                    QGCLabel {
                        anchors.centerIn:   parent
                        text:               qsTr("Not Available")
                        font.bold:          true
                        font.pointSize:     ScreenTools.largeFontPointSize
                    }
                }
            }
        }
    }
}
