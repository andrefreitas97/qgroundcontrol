/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick          2.11
import QtQuick.Controls 2.2

import QGroundControl               1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Palette       1.0
import QGroundControl.Controls      1.0

Rectangle {
    id:         _root
    color:      Qt.rgba(0.05, 0.06, 0.07, 0.62)     // fly view panel colour (as FlyViewToolStrip)
    width:      _idealWidth < repeater.contentWidth ? repeater.contentWidth : _idealWidth
    height:     Math.min(maxHeight, toolStripColumn.height + (flickable.anchors.margins * 2))
    radius:     ScreenTools.defaultFontPixelHeight / 2

    property alias  model:              repeater.model
    property real   maxHeight           ///< Maximum height for control, determines whether text is hidden to make control shorter
    property alias  title:              titleLabel.text
    property var    fontSize:           ScreenTools.smallFontPointSize

    property var _dropPanel: dropPanel

    function simulateClick(buttonIndex) {
        var button = repeater.itemAt(buttonIndex).button
        if (button.checkable) {
            button.checked = !button.checked
        }
        button.clicked()
    }

    // Ensure we don't get narrower than content
    property real _idealWidth: (ScreenTools.isMobile ? ScreenTools.minTouchPixels : ScreenTools.defaultFontPixelWidth * 8) + toolStripColumn.anchors.margins * 2

    signal dropped(int index)

    DeadMouseArea {
        anchors.fill: parent
    }

    QGCFlickable {
        id:                 flickable
        anchors.margins:    ScreenTools.defaultFontPixelWidth * 0.4
        anchors.top:        parent.top
        anchors.left:       parent.left
        anchors.right:      parent.right
        height:             parent.height - anchors.margins * 2
        contentHeight:      toolStripColumn.height
        flickableDirection: Flickable.VerticalFlick
        clip:               true

        Column {
            id:             toolStripColumn
            anchors.left:   parent.left
            anchors.right:  parent.right
            spacing:        ScreenTools.defaultFontPixelWidth * 0.25

            QGCLabel {
                id:                     titleLabel
                anchors.left:           parent.left
                anchors.right:          parent.right
                horizontalAlignment:    Text.AlignHCenter
                font.pointSize:         ScreenTools.smallFontPointSize
                visible:                title != ""
            }

            Repeater {
                id: repeater

                // A teal divider above the button when its action has `groupStart: true` (as in FlyViewToolStrip)
                Column {
                    anchors.left:       toolStripColumn.left
                    anchors.right:      toolStripColumn.right
                    visible:            modelData.visible

                    property alias button: buttonTemplate

                    Item {
                        width:      parent.width
                        height:     ScreenTools.defaultFontPixelHeight * 0.6
                        visible:    !!modelData.groupStart && index > 0
                        Rectangle {
                            anchors.centerIn:   parent
                            width:              parent.width * 0.55
                            height:             1
                            color:              Qt.rgba(0.247, 0.561, 0.624, 0.55)
                        }
                    }

                    ToolStripHoverButton {
                        id:                 buttonTemplate
                        width:              parent.width
                        height:             width
                        radius:             ScreenTools.defaultFontPixelHeight * 0.4
                        fontPointSize:      _root.fontSize
                        toolStripAction:    modelData
                        dropPanel:          _dropPanel
                        onDropped:          _root.dropped(index)

                        onCheckedChanged: {
                            // We deal with exclusive check state manually since usinug autoExclusive caused all sorts of crazt problems
                            if (checked) {
                                for (var i=0; i<repeater.count; i++) {
                                    if (i != index) {
                                        var button = repeater.itemAt(i).button
                                        if (button.checked) {
                                            button.checked = false
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    DropPanel {
        id:         dropPanel
        toolStrip:  _root
    }
}
