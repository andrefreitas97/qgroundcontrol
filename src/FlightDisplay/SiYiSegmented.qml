import QtQuick 2.12

import QGroundControl.ScreenTools 1.0
import QGroundControl.Controls 1.0

// Segmented selector. model: [{ text: "...", value: <any> }, ...]
// `current` is the value reported by the camera (-1/undefined = unknown).
Rectangle {
    id: control

    property var    model:      []
    property var    current:    undefined
    property color  accent:     "#c2e76b"
    property var    disabledValues: []      // segments shown dimmed and not selectable
    signal activated(var value)

    readonly property real _unit: ScreenTools.defaultFontPixelHeight

    implicitHeight: _unit * 2.2
    radius:         _unit * 0.4
    color:          Qt.rgba(1, 1, 1, 0.08)
    opacity:        enabled ? 1 : 0.4

    Row {
        anchors.fill:       parent
        anchors.margins:    2
        Repeater {
            model: control.model
            delegate: Rectangle {
                readonly property bool selected: control.current === modelData.value
                readonly property bool segEnabled: control.disabledValues.indexOf(modelData.value) < 0
                opacity: segEnabled ? 1 : 0.35
                width:  (control.width - 4) / control.model.length
                height: parent.height
                radius: control.radius - 1
                color:  selected ? Qt.rgba(control.accent.r, control.accent.g, control.accent.b, 0.9)
                                 : (segMouse.pressed ? Qt.rgba(1, 1, 1, 0.15) : "transparent")
                QGCLabel {
                    anchors.centerIn:   parent
                    width:              parent.width - _unit * 0.3
                    horizontalAlignment: Text.AlignHCenter
                    elide:              Text.ElideRight
                    text:               modelData.text
                    color:              parent.selected ? "black" : "white"
                    font.bold:          parent.selected
                    font.pointSize:     ScreenTools.smallFontPointSize
                }
                MouseArea {
                    id: segMouse
                    anchors.fill: parent
                    enabled: parent.segEnabled
                    onClicked: control.activated(modelData.value)
                }
            }
        }
    }
}
