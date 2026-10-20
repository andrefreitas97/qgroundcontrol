import QtQuick 2.12

import QGroundControl.ScreenTools 1.0
import QGroundControl.Controls 1.0

// Section title for the SiYi camera drawer
Item {
    property alias text: label.text
    width:          parent ? parent.width : 0
    implicitHeight: label.height + ScreenTools.defaultFontPixelHeight * 0.9
    QGCLabel {
        id:             label
        anchors.bottom: parent.bottom
        anchors.bottomMargin: ScreenTools.defaultFontPixelHeight * 0.2
        color:          "#ffcf3d"
        font.bold:      true
        font.pointSize: ScreenTools.smallFontPointSize
        font.capitalization: Font.AllUppercase
        font.letterSpacing: 1
    }
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.15) }
}
