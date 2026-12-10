/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick          2.12
import QtQuick.Layouts  1.12

import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0

// Title strip of a settings group: Pantone 309 C (#003b4a), joined to the grey box below it.
// The strip is drawn joinGap lower than its slot, so it closes the column's spacing gap and
// touches the box (Column / ColumnLayout spacing cannot be removed per item).
Item {
    id: control

    property alias text:    label.text
    property real  joinGap: parent && parent.spacing !== undefined ? parent.spacing : 0

    Layout.fillWidth:   true
    implicitWidth:      label.implicitWidth + ScreenTools.defaultFontPixelWidth * 2
    implicitHeight:     label.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.6

    Rectangle {
        y:      control.joinGap
        width:  control.width
        height: control.height
        color:  "#003b4a"

        QGCLabel {
            id:                     label
            x:                      ScreenTools.defaultFontPixelWidth
            anchors.verticalCenter: parent.verticalCenter
            color:                  "white"
            font.bold:              true
            font.pointSize:         ScreenTools.smallFontPointSize
            font.letterSpacing:     1
            font.capitalization:    Font.AllUppercase
        }
    }
}
