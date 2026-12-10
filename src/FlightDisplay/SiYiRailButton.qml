import QtQuick 2.12

import QGroundControl.ScreenTools 1.0
import QGroundControl.Controls 1.0

// Round icon button for the SiYi camera rail.
Item {
    id: control

    property alias  iconSource:     icon.source
    property string text:           ""          // optional caption under the icon
    property bool   checked:        false
    property color  accent:         "#c2e76b"   // checked / pressed colour
    property color  fill:           "transparent"
    property real   diameter:       ScreenTools.defaultFontPixelHeight * (ScreenTools.isMobile ? 2.6 : 2.3)
    property real   iconScale:      0.5
    readonly property alias pressed: mouse.pressed

    signal clicked()

    implicitWidth:  diameter
    implicitHeight: diameter + (caption.visible ? caption.height : 0)
    opacity:        enabled ? 1 : 0.35

    Rectangle {
        id:             disc
        width:          control.diameter
        height:         width
        radius:         width / 2
        anchors.horizontalCenter: parent.horizontalCenter
        color:          mouse.pressed ? Qt.rgba(1, 1, 1, 0.28)
                                      : (control.checked ? Qt.rgba(control.accent.r, control.accent.g, control.accent.b, 0.22)
                                                         : control.fill)
        border.width:   control.checked ? 2 : 0
        border.color:   control.accent
        Behavior on color { ColorAnimation { duration: 90 } }

        QGCColoredImage {
            id:                 icon
            anchors.centerIn:   parent
            width:              parent.width * control.iconScale
            height:             width
            sourceSize.height:  height
            color:              control.checked ? control.accent : "white"
        }
    }

    QGCLabel {
        id:                         caption
        anchors.top:                disc.bottom
        anchors.horizontalCenter:   parent.horizontalCenter
        visible:                    control.text !== ""
        text:                       control.text
        color:                      "white"
        font.pointSize:             ScreenTools.smallFontPointSize * 0.9
    }

    MouseArea {
        id:             mouse
        anchors.fill:   disc
        // Generous touch target on tablets
        anchors.margins: -ScreenTools.defaultFontPixelHeight * 0.15
        onClicked:      control.clicked()
    }
}
