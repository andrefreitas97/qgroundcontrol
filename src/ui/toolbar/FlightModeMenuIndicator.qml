/****************************************************************************
 *
 * (c) 2009-2022 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick 2.11
import QtQuick.Layouts 1.11

import QGroundControl 1.0
import QGroundControl.Controls 1.0
import QGroundControl.MultiVehicleManager 1.0
import QGroundControl.ScreenTools 1.0
import QGroundControl.Palette 1.0

Item {
    id:                     _root
    Layout.preferredWidth:  rowLayout.width

    QGCPalette { id: qgcPal }    // own palette (it used the toolbar's)

    property real fontPointSize: ScreenTools.largeFontPointSize
    property var activeVehicle: QGroundControl.multiVehicleManager.activeVehicle

    // Flight modes hidden from the drop-down unless Advanced UI is enabled
    property var _advancedFlightModes: [
        "Acro", "Drift", "Sport", "Flip", "Autotune", "Position Hold",
        "Throw", "Avoid ADSB", "Guided No GPS", "Flow Hold", "ZigZag",
        "SystemID", "AutoRotate", "AutoRTL", "Turtle"
    ]

    Component {
        id: flightModeMenu

        Rectangle {
            width: flickable.width + (ScreenTools.defaultFontPixelWidth * 2)
            height: flickable.height + (ScreenTools.defaultFontPixelWidth * 2)
            radius: ScreenTools.defaultFontPixelHeight * 0.5
            color: qgcPal.window
            border.color: qgcPal.text

            QGCFlickable {
                id: flickable
                anchors.margins: ScreenTools.defaultFontPixelWidth
                anchors.top: parent.top
                anchors.left: parent.left
                width: mainLayout.width
                height: _fullWindowHeight <= mainLayout.height ? _fullWindowHeight : mainLayout.height
                flickableDirection: Flickable.VerticalFlick
                contentHeight: mainLayout.height
                contentWidth: mainLayout.width

                property real _fullWindowHeight: mainWindow.contentItem.height - (indicatorPopup.padding * 2) - (ScreenTools.defaultFontPixelWidth * 2)

                ColumnLayout {
                    id: mainLayout
                    spacing: ScreenTools.defaultFontPixelWidth / 2

                    Repeater {
                        model: {
                            if (!activeVehicle) return []
                            var modes = activeVehicle.flightModes
                            if (QGroundControl.corePlugin.showAdvancedUI) return modes
                            return modes.filter(function(m) { return _advancedFlightModes.indexOf(m) === -1 })
                        }

                        QGCButton {
                            text: modelData
                            Layout.fillWidth: true
                            onClicked: {
                                activeVehicle.flightMode = text
                                mainWindow.hideIndicatorPopup()
                            }
                        }
                    }
                }
            }
        }
    }

    // Small "MODE" caption over the mode name; one size on the ground and in flight
    RowLayout {
        id:         rowLayout
        spacing:    0
        height:     parent.height

        Column {
            Layout.alignment:   Qt.AlignVCenter

            QGCLabel {
                text:               qsTr("MODE")
                color:              Qt.rgba(1, 1, 1, 0.6)  // the fly view toolbar is dark in both colour schemes
                font.pointSize:     ScreenTools.smallFontPointSize
                font.bold:          true
                font.letterSpacing: 1
            }
            Row {
                spacing: ScreenTools.defaultFontPixelWidth * 0.6
                QGCLabel {
                    id:                 modeName
                    text:               activeVehicle ? activeVehicle.flightMode : qsTr("N/A", "No data to display")
                    color:              "white"
                    font.pointSize:     fontPointSize
                    font.bold:          true
                }
                Canvas {
                    // Down chevron, drawn: the "▾" character is missing from the Android font
                    width:          Math.round(ScreenTools.defaultFontPixelHeight * 0.55)
                    height:         Math.round(width * 0.6)
                    property color color: Qt.rgba(1, 1, 1, 0.6)
                    onColorChanged: requestPaint()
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
                    anchors.verticalCenter: modeName.verticalCenter
                }
            }
        }
    }

    QGCMouseArea {
        anchors.fill:   parent
        onClicked:      mainWindow.showIndicatorPopup(_root, flightModeMenu)
    }
}