/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick 2.3

import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0

// Card for the setup pages, in the app's style (as the Config menu and Summary cards): a dark card with a
// teal title strip (orange-brown when "warn"), optional text on the right of the strip, and the content
// stacked below it. Set the width; the height follows the content.
Rectangle {
    id: card

    property string title
    property string titleRight
    property color  titleRightColor:    "white"
    property bool   warn:               false
    property real   padding:            ScreenTools.defaultFontPixelWidth
    property real   spacing:            ScreenTools.defaultFontPixelHeight * 0.4
    default property alias contents:    body.data
    /// Extra controls on the right of the title strip (e.g. an enable switch), after titleRight
    property alias titleControls:       titleRightRow.data

    height:     titleBar.height + body.height + padding * 2
    radius:     ScreenTools.defaultFontPixelHeight * 0.35
    color:      "#2a2c2f"
    clip:       true

    Rectangle {
        id:     titleBar
        width:  parent.width
        height: Math.max(titleLabel.implicitHeight, titleRightRow.height) + ScreenTools.defaultFontPixelHeight * 0.5
        color:  card.warn ? "#4a3418" : "#003b4a"

        QGCLabel {
            id:                     titleLabel
            x:                      card.padding
            anchors.verticalCenter: parent.verticalCenter
            text:                   card.title.toUpperCase()
            color:                  "white"
            font.bold:              true
            font.letterSpacing:     1
            font.pointSize:         ScreenTools.smallFontPointSize
        }
        QGCLabel {
            anchors.right:          titleRightRow.left
            anchors.rightMargin:    titleRightRow.children.length > 0 ? card.padding : 0
            anchors.verticalCenter: parent.verticalCenter
            text:                   card.titleRight
            color:                  card.titleRightColor
            font.bold:              true
            font.pointSize:         ScreenTools.smallFontPointSize
            visible:                text !== ""
        }
        Row {
            id:                     titleRightRow
            anchors.right:          parent.right
            anchors.rightMargin:    card.padding
            anchors.verticalCenter: parent.verticalCenter
            spacing:                card.padding
        }
    }

    Column {
        id:         body
        x:          card.padding
        y:          titleBar.height + card.padding
        width:      parent.width - card.padding * 2
        spacing:    card.spacing
    }

    Rectangle {     // orange outline when warn
        anchors.fill:   parent
        radius:         parent.radius
        color:          "transparent"
        border.color:   "#ff9f43"
        border.width:   2
        visible:        card.warn
    }
}
