import QtQuick 2.12

import QGroundControl.ScreenTools 1.0
import QGroundControl.Controls 1.0

// A temperature marker centred on `position` with a label that stays on screen.
Item {
    id: marker

    property point  position:   Qt.point(0, 0)
    property color  color:      "red"
    property string label:      ""
    property bool   crosshair:  false

    readonly property real _unit: ScreenTools.defaultFontPixelHeight
    readonly property real _size: _unit * 1.1

    x:      position.x - _size / 2
    y:      position.y - _size / 2
    width:  _size
    height: _size

    // Dot with a dark outline so it reads on any palette
    Rectangle {
        visible:        !marker.crosshair
        anchors.centerIn: parent
        width:          marker._size * 0.7
        height:         width
        radius:         width / 2
        color:          marker.color
        border.color:   Qt.rgba(0, 0, 0, 0.8)
        border.width:   2
    }
    // Crosshair for a user-picked point
    Item {
        visible:        marker.crosshair
        anchors.fill:   parent
        Rectangle { anchors.centerIn: parent; width: parent.width; height: 2; color: marker.color }
        Rectangle { anchors.centerIn: parent; width: 2; height: parent.height; color: marker.color }
        Rectangle { anchors.centerIn: parent; width: parent.width * 0.55; height: width; radius: width / 2; color: "transparent"; border.color: marker.color; border.width: 2 }
    }

    Rectangle {
        id:         tag
        visible:    marker.label !== ""
        // Flip to the left / above when too close to the right / bottom edge
        readonly property bool flipX: marker.parent && (marker.x + marker.width + width + _unit) > marker.parent.width
        readonly property bool flipY: marker.parent && (marker.y + marker.height + height + _unit) > marker.parent.height
        x:          flipX ? -width - _unit * 0.2 : marker.width + _unit * 0.2
        y:          flipY ? -height : marker.height * 0.2
        width:      tagText.width + _unit * 0.6
        height:     tagText.height + _unit * 0.25
        radius:     _unit * 0.25
        color:      Qt.rgba(0, 0, 0, 0.65)
        border.color: marker.color
        border.width: 1
        QGCLabel {
            id:                 tagText
            anchors.centerIn:   parent
            text:               marker.label
            color:              "white"
            font.bold:          true
            font.family:        ScreenTools.fixedFontFamily
        }
    }
}
