import QtQuick 2.12

import QGroundControl.ScreenTools 1.0
import QGroundControl.Controls 1.0

// Label + toggle. `checked` mirrors the camera; `known: false` shows it greyed.
Item {
    id: control

    property string text:       ""
    property string hint:       ""
    property bool   checked:    false
    property bool   known:      true
    property color  accent:     "#ffcf3d"
    signal toggled(bool on)

    readonly property real _unit: ScreenTools.defaultFontPixelHeight
    width:          parent ? parent.width : 0
    implicitHeight: Math.max(_unit * 2.2, textCol.height + _unit * 0.6)
    opacity:        enabled ? 1 : 0.4

    Column {
        id:                     textCol
        anchors.left:           parent.left
        anchors.right:          track.left
        anchors.rightMargin:    _unit * 0.5
        anchors.verticalCenter: parent.verticalCenter
        QGCLabel { width: parent.width; text: control.text; color: "white"; wrapMode: Text.WordWrap }
        QGCLabel { width: parent.width; text: control.hint; visible: text !== ""; color: Qt.rgba(1,1,1,0.55); wrapMode: Text.WordWrap; font.pointSize: ScreenTools.smallFontPointSize }
    }
    Rectangle {
        id:                     track
        anchors.right:          parent.right
        anchors.verticalCenter: parent.verticalCenter
        width:                  _unit * 2.6
        height:                 _unit * 1.4
        radius:                 height / 2
        color:                  control.known && control.checked ? control.accent : Qt.rgba(1, 1, 1, 0.2)
        Rectangle {
            width: parent.height - 4; height: width; radius: width / 2
            y: 2
            x: control.known && control.checked ? parent.width - width - 2 : 2
            color: "white"
            Behavior on x { NumberAnimation { duration: 100 } }
        }
    }
    MouseArea { anchors.fill: parent; onClicked: control.toggled(!(control.known && control.checked)) }
}
