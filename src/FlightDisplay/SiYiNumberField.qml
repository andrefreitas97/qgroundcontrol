import QtQuick 2.12
import QtQuick.Controls 2.12

import QGroundControl.ScreenTools 1.0
import QGroundControl.Controls 1.0

// Labelled numeric field for the drawer
Item {
    id: control

    property string label:      ""
    property string unit:       ""
    property real   value:      0
    property real   from:       0
    property real   to:         100
    property int    decimals:   1
    readonly property real  edited: { var v = parseFloat(field.text); return isNaN(v) ? value : Math.min(to, Math.max(from, v)) }
    readonly property real _unit: ScreenTools.defaultFontPixelHeight
    signal committed(real value)        // typing finished (Enter / Done / focus moved away)

    implicitHeight: _unit * 2.2
    width: parent ? parent.width : 0

    function reset() { field.text = value.toFixed(decimals) }
    onValueChanged: if (!field.activeFocus) reset()
    // Let go of the focus when the field is greyed out or hidden: otherwise Qt hands it back when the
    // field comes back, and Android pops the keyboard up (e.g. when a ZIO time lapse stops)
    onEnabledChanged: if (!enabled) field.focus = false
    onVisibleChanged: if (!visible) field.focus = false
    Component.onCompleted: reset()

    QGCLabel {
        anchors.left:           parent.left
        anchors.verticalCenter: parent.verticalCenter
        text:                   control.label
        color:                  "white"
    }
    TextField {
        id:                     field
        anchors.right:          unitLabel.left
        anchors.rightMargin:    _unit * 0.3
        anchors.verticalCenter: parent.verticalCenter
        width:                  _unit * 5
        height:                 _unit * 1.9
        horizontalAlignment:    TextInput.AlignRight
        inputMethodHints:       Qt.ImhFormattedNumbersOnly
        validator:              DoubleValidator { bottom: control.from; top: control.to; decimals: control.decimals }
        color:                  "white"
        font.pointSize:         ScreenTools.defaultFontPointSize
        background: Rectangle { radius: _unit * 0.3; color: Qt.rgba(1, 1, 1, 0.1); border.width: field.activeFocus ? 1 : 0; border.color: "#c2e76b" }
        onEditingFinished:      { text = control.edited.toFixed(control.decimals); control.committed(control.edited); focus = false }
    }
    QGCLabel {
        id:                     unitLabel
        anchors.right:          parent.right
        anchors.verticalCenter: parent.verticalCenter
        width:                  _unit * 1.6
        text:                   control.unit
        color:                  Qt.rgba(1, 1, 1, 0.6)
    }
}
