import QtQuick 2.12

import QGroundControl.ScreenTools 1.0
import QGroundControl.Controls 1.0

// Flat drawer button. With `confirm: true` the first tap arms it ("Tap again to
// confirm") and only a second tap within 3 s triggers.
Rectangle {
    id: control

    property string text:       ""
    property bool   confirm:    false
    property bool   danger:     false
    property color  accent:     "#c2e76b"
    signal triggered()

    readonly property real _unit: ScreenTools.defaultFontPixelHeight
    property bool _armed: false

    implicitHeight: _unit * 2.2
    implicitWidth:  label.implicitWidth + _unit * 1.6
    radius:         _unit * 0.4
    opacity:        enabled ? 1 : 0.4
    color:          mouse.pressed ? Qt.rgba(1, 1, 1, 0.25)
                  : _armed ? (danger ? "#c0392b" : Qt.rgba(accent.r, accent.g, accent.b, 0.85))
                  : Qt.rgba(1, 1, 1, 0.12)
    border.width:   danger && !_armed ? 1 : 0
    border.color:   "#ff6b5e"

    QGCLabel {
        id:                 label
        anchors.centerIn:   parent
        width:              Math.min(implicitWidth, control.width - control._unit * 0.6)
        elide:              Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
        text:               control._armed ? qsTr("Tap again to confirm") : control.text
        color:              control._armed && !control.danger ? "black" : (control.danger ? "#ffb4ab" : "white")
        font.bold:          control._armed
    }
    Timer { id: disarm; interval: 3000; onTriggered: control._armed = false }
    MouseArea {
        id: mouse
        anchors.fill: parent
        onClicked: {
            if (control.confirm && !control._armed) {
                control._armed = true
                disarm.restart()
                return
            }
            control._armed = false
            disarm.stop()
            control.triggered()
        }
    }
}
