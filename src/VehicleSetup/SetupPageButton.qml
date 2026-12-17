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

import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0

// Page button in the Vehicle Setup list, in the app's style (as Analyze Tools and Application Settings):
// a dark row, lime while its page is open, and an orange dot when the page needs setup.
// Same properties as the SubMenuButton it replaces, so SetupView keeps its selection logic.
Rectangle {
    id: control

    property string         text
    property bool           checked:        false
    property bool           setupIndicator: false
    property bool           setupComplete:  true
    property string         imageResource                   // not shown (kept so the list reads as before)
    property ExclusiveGroup exclusiveGroup: null

    signal clicked()

    onExclusiveGroupChanged: {
        if (exclusiveGroup) {
            exclusiveGroup.bindCheckable(control)
        }
    }

    implicitWidth:  Math.max(ScreenTools.defaultFontPixelWidth * 16, label.implicitWidth + ScreenTools.defaultFontPixelWidth * 4.5)
    implicitHeight: label.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.9
    radius:         ScreenTools.defaultFontPixelHeight * 0.35
    color:          checked ? "#c2e76b" : (mouseArea.pressed ? Qt.rgba(1, 1, 1, 0.14) : "#2a2c2f")

    QGCLabel {
        id:                     label
        x:                      ScreenTools.defaultFontPixelWidth
        width:                  parent.width - x - ScreenTools.defaultFontPixelWidth * 2.5
        anchors.verticalCenter: parent.verticalCenter
        text:                   control.text
        color:                  control.checked ? "#111111" : "white"
        font.bold:              true
        elide:                  Text.ElideRight
    }

    Rectangle {
        anchors.right:          parent.right
        anchors.rightMargin:    ScreenTools.defaultFontPixelWidth
        anchors.verticalCenter: parent.verticalCenter
        width:                  ScreenTools.defaultFontPixelHeight * 0.45
        height:                 width
        radius:                 width / 2
        visible:                control.setupIndicator && !control.setupComplete     // only when the page needs setup (no green dot)
        color:                  control.setupComplete ? "#40c463" : "#ff9f43"
        border.color:           control.checked ? "#111111" : "transparent"
        border.width:           1
    }

    MouseArea {
        id:             mouseArea
        anchors.fill:   parent
        onClicked:      control.clicked()
    }
}
