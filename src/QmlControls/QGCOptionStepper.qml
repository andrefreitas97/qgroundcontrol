import QtQuick 2.12

import QGroundControl.ScreenTools 1.0
import QGroundControl.Controls 1.0

// Compact selector for a long ordered list of options: ‹ value ›.
// model: [{ text: "...", value: <any> }, ...] in order; `current` is the selected value (-1/undefined = none).
// A tap steps one option, holding keeps stepping; `activated(value)` asks for the new value.
Rectangle {
    id: control

    property var    model:      []
    property var    current:    undefined
    property color  accent:     "#ffcf3d"
    signal activated(var value)

    readonly property real _unit:   ScreenTools.defaultFontPixelHeight
    readonly property int  _index: {
        for (var i = 0; i < model.length; i++) {
            if (model[i].value === current) return i
        }
        return -1
    }
    property int _pending: -1       // index asked for, until `current` follows (fast stepping)
    on_IndexChanged: _pending = -1

    function _step(d) {
        var from = _pending >= 0 ? _pending : _index
        var i = from < 0 ? (d > 0 ? 0 : model.length - 1) : Math.max(0, Math.min(model.length - 1, from + d))
        if (i === from) return
        _pending = i
        activated(model[i].value)
    }

    implicitHeight: _unit * 2.2
    radius:         _unit * 0.4
    color:          Qt.rgba(1, 1, 1, 0.08)
    opacity:        enabled ? 1 : 0.4

    Repeater {
        model: [ -1, 1 ]
        delegate: Rectangle {
            readonly property bool atEnd: modelData < 0 ? (control._index === 0) : (control._index === control.model.length - 1)
            x:      modelData < 0 ? 2 : control.width - width - 2
            y:      2
            width:  control._unit * 2.6
            height: control.height - 4
            radius: control.radius - 1
            color:  stepMouse.pressed ? Qt.rgba(control.accent.r, control.accent.g, control.accent.b, 0.9) : Qt.rgba(1, 1, 1, 0.1)
            opacity: atEnd ? 0.35 : 1
            QGCLabel {
                anchors.centerIn:   parent
                text:               modelData < 0 ? "‹" : "›"
                color:              stepMouse.pressed ? "black" : "white"
                font.bold:          true
                font.pointSize:     ScreenTools.largeFontPointSize
            }
            MouseArea {
                id:             stepMouse
                anchors.fill:   parent
                onClicked:      control._step(modelData)
                onPressAndHold: repeat.start()
                onReleased:     repeat.stop()
                onCanceled:     repeat.stop()
                Timer { id: repeat; interval: 250; repeat: true; onTriggered: control._step(modelData) }
            }
        }
    }
    QGCLabel {
        anchors.centerIn:   parent
        text:               control._pending >= 0 ? control.model[control._pending].text
                          : (control._index >= 0 ? control.model[control._index].text : "—")
        color:              control._index >= 0 && control._pending < 0 ? control.accent : "white"
        font.bold:          true
    }
}
