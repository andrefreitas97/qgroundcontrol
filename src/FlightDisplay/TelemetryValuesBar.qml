/****************************************************************************
 *
 *   (c) 2009-2016 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick                      2.12
import QtQuick.Layouts              1.12

import QGroundControl               1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Vehicle       1.0
import QGroundControl.Controls      1.0
import QGroundControl.Palette       1.0

Rectangle {
    id:                 telemetryPanel
    height:             telemetryLayout.height + (_toolsMargin * 2)
    width:              telemetryLayout.width + (_toolsMargin * 2)
    // Same dark surface as the camera rail and the video stream selector, light text on it
    color:              Qt.rgba(0.05, 0.06, 0.07, 0.62)
    radius:             ScreenTools.defaultFontPixelHeight / 2

    property bool       bottomMode: true
    // Link lost: the values are the last ones received, so dim them and say so
    property var        _activeVehicle: QGroundControl.multiVehicleManager.activeVehicle
    property bool       _linkLost:      _activeVehicle ? _activeVehicle.vehicleLinkManager.communicationLost : false

    DeadMouseArea { anchors.fill: parent }

    ColumnLayout {
        id:                 telemetryLayout
        anchors.margins:    _toolsMargin
        anchors.bottom:     parent.bottom
        anchors.left:       parent.left

         RowLayout {
            visible: mouseArea.containsMouse || valueArea.settingsUnlocked

            QGCColoredImage {
                source:             "/res/layout-bottom.svg"
                mipmap:             true
                width:              ScreenTools.minTouchPixels * 0.75
                height:             width
                sourceSize.width:   width
                color:              "white"
                fillMode:           Image.PreserveAspectFit
                visible:            !bottomMode

                QGCMouseArea {
                    fillItem:   parent
                    onClicked:  bottomMode = true
                }
            }

            QGCColoredImage {
                source:             "/res/layout-right.svg"
                mipmap:             true
                width:              ScreenTools.minTouchPixels * 0.75
                height:             width
                sourceSize.width:   width
                color:              "white"
                fillMode:           Image.PreserveAspectFit
                visible:            bottomMode

                QGCMouseArea {
                    fillItem:   parent
                    onClicked:  bottomMode = false
                }
            }

            QGCColoredImage {
                source:             valueArea.settingsUnlocked ? "/res/LockOpen.svg" : "/res/pencil.svg"
                mipmap:             true
                width:              ScreenTools.minTouchPixels * 0.75
                height:             width
                sourceSize.width:   width
                color:              "white"
                fillMode:           Image.PreserveAspectFit

                QGCMouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    valueArea.settingsUnlocked = !valueArea.settingsUnlocked
                }
            }
        }

        QGCMouseArea {
            id:                         mouseArea
            x:                          telemetryLayout.x
            y:                          telemetryLayout.y
            width:                      telemetryLayout.width
            height:                     telemetryLayout.height
            hoverEnabled:               !ScreenTools.isMobile
            propagateComposedEvents:    true

            onClicked: {
                if (ScreenTools.isMobile && !valueArea.settingsUnlocked) {
                    valueArea.settingsUnlocked = true
                    mouse.accepted = true
                } else {
                    mouse.accepted = false
                }
            }
        }

        HorizontalFactValueGrid {
            id:                     valueArea
            userSettingsGroup:      telemetryBarUserSettingsGroup
            defaultSettingsGroup:   telemetryBarDefaultSettingsGroup
            opacity:                _linkLost ? 0.4 : 1
        }
    }

    Rectangle {     // "LINK LOST · last values", across the top edge
        visible:                    _linkLost
        anchors.horizontalCenter:   parent.horizontalCenter
        anchors.verticalCenter:     parent.top
        width:                      linkLostLabel.width + ScreenTools.defaultFontPixelWidth * 2
        height:                     linkLostLabel.height + ScreenTools.defaultFontPixelHeight * 0.3
        radius:                     height / 2
        color:                      "#c92a2a"
        QGCLabel {
            id:                 linkLostLabel
            anchors.centerIn:   parent
            text:               qsTr("LINK LOST · last values")
            color:              "white"
            font.pointSize:     ScreenTools.smallFontPointSize
            font.bold:          true
        }
    }
}
