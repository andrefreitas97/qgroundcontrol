/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick          2.3
import QtQuick.Controls 1.2
import QtQuick.Dialogs  1.2
import QtQuick.Layouts  1.2

import QGroundControl               1.0
import QGroundControl.FactSystem    1.0
import QGroundControl.FactControls  1.0
import QGroundControl.Palette       1.0
import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Controllers   1.0

/// Base view control for all Setup pages
Item {
    id:             setupView
    enabled:        !_disableDueToArmed && !_disableDueToFlying

    property alias  pageComponent:          pageLoader.sourceComponent
    property string pageName:               vehicleComponent ? vehicleComponent.name : ""
    property string pageDescription:        vehicleComponent ? vehicleComponent.description : ""
    property real   availableWidth:         width - pageLoader.x
    property real   availableHeight:        height - pageLoader.y
    property bool   showAdvanced:           false
    property alias  advanced:               advancedCheckBox.checked

    property bool   _vehicleIsRover:        globals.activeVehicle ? globals.activeVehicle.rover : false
    property bool   _vehicleArmed:          globals.activeVehicle ? globals.activeVehicle.armed : false
    property bool   _vehicleFlying:         globals.activeVehicle ? globals.activeVehicle.flying : false
    property bool   _disableDueToArmed:     vehicleComponent ? (!vehicleComponent.allowSetupWhileArmed && _vehicleArmed) : false
    // FIXME: The _vehicleIsRover checkl is a hack to work around https://github.com/PX4/Firmware/issues/10969
    property bool   _disableDueToFlying:    vehicleComponent ? (!_vehicleIsRover && !vehicleComponent.allowSetupWhileFlying && _vehicleFlying) : false
    property string _disableReason:         _disableDueToArmed ? qsTr("armed") : qsTr("flying")
    property real   _margins:               ScreenTools.defaultFontPixelHeight * 0.5
    property string _pageTitle:             qsTr("%1 Setup").arg(pageName)
    /// Title in the header strip; by default the page and the drone ("SENSORS · BRAVO #026")
    property string headerTitle:            pageName.toUpperCase() + (_vehicleName() !== "" ? "  ·  " + _vehicleName().toUpperCase() : "")
    /// Optional controls on the right of the header strip (e.g. the joystick's Enabled switch)
    property Component headerRightComponent: null

    function _vehicleName() {
        var v = globals.activeVehicle
        if (!v || !v.droneModelName) {
            return ""
        }
        return v.droneModelName + " #" + (v.droneUnit > 0 ? ("00" + v.droneUnit).slice(-3) : v.id)
    }

    Component.onCompleted: {
        if(pageLoader.item && pageLoader.item.setupPageCompleted) {
            pageLoader.item.setupPageCompleted()
        }
    }

    QGCFlickable {
        anchors.fill:   parent
        contentWidth:   Math.max(availableWidth, pageLoader.x + pageLoader.item.width)
        contentHeight:  Math.max(availableHeight, pageLoader.y + pageLoader.item.height)
        clip:           true

        // Header in the app's style: a teal strip with the page and the drone (or the page's own headerTitle),
        // optional controls on the right (headerRightComponent, the Advanced checkbox), the reason when the page
        // is locked (armed / flying), then the page description on a dark line below
        Column {
            id:     headingRow
            width:  availableWidth

            Rectangle {
                width:  parent.width
                height: Math.max(titleLabel.implicitHeight, headerRight.height) + ScreenTools.defaultFontPixelHeight * 0.5
                radius: ScreenTools.defaultFontPixelHeight * 0.35
                color:  "#003b4a"
                Rectangle {     // square bottom corners when the description line follows
                    anchors.left:   parent.left
                    anchors.right:  parent.right
                    anchors.bottom: parent.bottom
                    height:         parent.radius
                    color:          parent.color
                    visible:        descriptionLine.visible
                }

                QGCLabel {
                    id:                     titleLabel
                    x:                      _margins
                    width:                  parent.width - x - headerRight.width - _margins * 2
                    anchors.verticalCenter: parent.verticalCenter
                    text:                   headerTitle
                    color:                  "white"
                    font.bold:              true
                    font.letterSpacing:     1
                    elide:                  Text.ElideRight
                }

                Row {
                    id:                     headerRight
                    anchors.right:          parent.right
                    anchors.rightMargin:    _margins
                    anchors.verticalCenter: parent.verticalCenter
                    spacing:                _margins

                    QGCLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        text:                   qsTr("Disabled while the vehicle is %1").arg(_disableReason)
                        color:                  "#ff9f43"
                        font.bold:              true
                        font.pointSize:         ScreenTools.smallFontPointSize
                        visible:                !setupView.enabled
                    }
                    Loader {
                        anchors.verticalCenter: parent.verticalCenter
                        sourceComponent:        headerRightComponent
                    }
                    QGCCheckBox {
                        id:                     advancedCheckBox
                        anchors.verticalCenter: parent.verticalCenter
                        text:                   qsTr("Advanced")
                        visible:                showAdvanced
                    }
                }
            }

            Rectangle {
                id:         descriptionLine
                width:      parent.width
                height:     descriptionLabel.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.45
                radius:     ScreenTools.defaultFontPixelHeight * 0.35
                color:      "#2b2d30"
                visible:    pageDescription !== ""
                Rectangle {     // square top corners
                    anchors.left:   parent.left
                    anchors.right:  parent.right
                    anchors.top:    parent.top
                    height:         parent.radius
                    color:          parent.color
                }
                QGCLabel {
                    id:                     descriptionLabel
                    x:                      _margins
                    width:                  parent.width - _margins * 2
                    anchors.verticalCenter: parent.verticalCenter
                    text:                   pageDescription
                    color:                  "#9aa0a6"
                    font.pointSize:         ScreenTools.smallFontPointSize
                    wrapMode:               Text.WordWrap
                }
            }
        }
        Loader {
            id:                 pageLoader
            anchors.topMargin:  _margins
            anchors.top:        headingRow.bottom
        }
        // Overlay to display when vehicle is armed and this setup page needs
        // to be disabled
        Rectangle {
            visible:            !setupView.enabled
            anchors.fill:       parent
            color:              "black"
            opacity:            0.5
        }
    }
}
