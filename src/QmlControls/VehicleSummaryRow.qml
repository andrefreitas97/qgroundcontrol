import QtQuick          2.3
import QtQuick.Controls 1.2
import QtQuick.Layouts  1.2

RowLayout {
    property string labelText: "Label"
    property string valueText: "value"

    width: parent.width

    // SENTINELA style: light-teal label (no trailing colon), bold value
    QGCLabel {
        id:     label
        text:   labelText.replace(/:\s*$/, "")
        color:  "#7fb6c1"
    }
    QGCLabel {
        text:                   valueText
        font.bold:              true
        elide:                  Text.ElideRight
        horizontalAlignment:    Text.AlignRight
        Layout.fillWidth:       true
    }
}
