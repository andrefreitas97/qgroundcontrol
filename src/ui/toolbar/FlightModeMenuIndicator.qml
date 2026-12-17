/****************************************************************************
 *
 * (c) 2009-2022 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick 2.11
import QtQuick.Layouts 1.11

import QGroundControl 1.0
import QGroundControl.Controls 1.0
import QGroundControl.MultiVehicleManager 1.0
import QGroundControl.ScreenTools 1.0
import QGroundControl.Palette 1.0

Item {
    id:                     _root
    Layout.preferredWidth:  rowLayout.width

    QGCPalette { id: qgcPal }    // own palette (it used the toolbar's)

    property real fontPointSize: ScreenTools.largeFontPointSize
    property var activeVehicle: QGroundControl.multiVehicleManager.activeVehicle

    // Flight modes hidden from the drop-down unless Advanced UI is enabled
    property var _advancedFlightModes: [
        "Acro", "Drift", "Sport", "Flip", "Autotune", "Position Hold",
        "Throw", "Avoid ADSB", "Guided No GPS", "Flow Hold", "ZigZag",
        "SystemID", "AutoRotate", "AutoRTL", "Turtle"
    ]

    // ---- Mode menu: dark panel, teal header with the current mode, modes in groups with a hint ----
    // Return / land modes have an orange edge. Modes not in a group (only shown in Advanced Mode)
    // go under "Other".
    readonly property var _modeGroups: [
        { title: qsTr("Manual"),        returnGroup: false, modes: [ "Stabilize", "Altitude Hold", "Position Hold", "Acro", "Sport", "Drift" ] },
        { title: qsTr("Hold & fly"),    returnGroup: false, modes: [ "Loiter", "Brake", "Circle", "Guided", "Follow", "Flow Hold", "Guided No GPS", "ZigZag", "Throw" ] },
        { title: qsTr("Mission"),       returnGroup: false, modes: [ "Auto" ] },
        { title: qsTr("Return & land"), returnGroup: true,  modes: [ "RTL", "Smart RTL", "Land", "AutoRTL" ] }
    ]
    readonly property var _modeHints: ({
        "Stabilize":        qsTr("Manual, self-levelling"),
        "Altitude Hold":    qsTr("Holds height, drifts with wind"),
        "Position Hold":    qsTr("Holds position, manual feel"),
        "Acro":             qsTr("Manual rates, no self-levelling"),
        "Sport":            qsTr("Rate control, holds height"),
        "Drift":            qsTr("Car-like steering"),
        "Loiter":           qsTr("Holds position and height"),
        "Brake":            qsTr("Stops at once"),
        "Circle":           qsTr("Circles a point"),
        "Guided":           qsTr("Goes to a point you tap"),
        "Follow":           qsTr("Follows the target"),
        "Flow Hold":        qsTr("Holds position with optical flow"),
        "Guided No GPS":    qsTr("Guided attitude, no GPS"),
        "Auto":             qsTr("Flies the mission"),
        "RTL":              qsTr("Flies home and lands"),
        "Smart RTL":        qsTr("Flies home along its track"),
        "Land":             qsTr("Lands where it is"),
        "AutoRTL":          qsTr("Returns when the mission ends"),
        "Autotune":         qsTr("Tunes the controller in flight")
    })
    function _menuSections() {
        if (!activeVehicle) {
            return []
        }
        var modes = activeVehicle.flightModes
        if (!QGroundControl.corePlugin.showAdvancedUI) {
            modes = modes.filter(function(m) { return _advancedFlightModes.indexOf(m) === -1 })
        }
        var used = []
        var sections = []
        for (var g = 0; g < _modeGroups.length; g++) {
            var inGroup = _modeGroups[g].modes.filter(function(m) { return modes.indexOf(m) !== -1 })
            used = used.concat(inGroup)
            if (inGroup.length > 0) {
                sections.push({ title: _modeGroups[g].title, returnGroup: _modeGroups[g].returnGroup, modes: inGroup })
            }
        }
        var other = modes.filter(function(m) { return used.indexOf(m) === -1 })
        if (other.length > 0) {
            sections.push({ title: qsTr("Other"), returnGroup: false, modes: other })
        }
        return sections
    }

    Component {
        id: flightModeMenu

        Rectangle {
            id:     modeMenu
            width:  ScreenTools.defaultFontPixelWidth * 32
            height: menuHeader.height + menuFlick.height
            radius: ScreenTools.defaultFontPixelHeight * 0.5
            color:  Qt.rgba(0.05, 0.06, 0.07, 0.95)
            clip:   true

            readonly property color _lime:      "#c2e76b"
            readonly property color _teal:      "#003b4a"
            readonly property color _tealLabel: "#7fb6c1"
            readonly property color _orange:    "#ff9f43"
            readonly property color _rowColor:  "#1d1f21"
            readonly property color _hintColor: "#9aa0a6"
            readonly property real  _pad:       ScreenTools.defaultFontPixelWidth

            // Teal header: rounded top, square bottom
            Rectangle {
                id:     menuHeader
                width:  parent.width
                height: headerRow.height + ScreenTools.defaultFontPixelHeight * 0.7
                radius: modeMenu.radius
                color:  modeMenu._teal
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }

                RowLayout {
                    id:                     headerRow
                    anchors.left:           parent.left
                    anchors.right:          parent.right
                    anchors.margins:        modeMenu._pad * 1.2
                    anchors.verticalCenter: parent.verticalCenter
                    spacing:                modeMenu._pad * 0.7

                    QGCLabel {
                        text:               qsTr("FLIGHT MODE")
                        color:              "white"
                        font.bold:          true
                        font.letterSpacing: 0.6
                    }
                    Item { Layout.fillWidth: true }
                    QGCLabel {
                        text:               qsTr("NOW")
                        color:              modeMenu._tealLabel
                        font.bold:          true
                        font.pointSize:     ScreenTools.smallFontPointSize
                        font.letterSpacing: 0.6
                    }
                    QGCLabel {
                        text:               activeVehicle ? activeVehicle.flightMode : ""
                        color:              modeMenu._lime
                        font.bold:          true
                    }
                }
            }

            QGCFlickable {
                id:                 menuFlick
                anchors.top:        menuHeader.bottom
                width:              parent.width
                // Scrolls when taller than the window (more modes in Advanced Mode)
                height:             Math.min(menuColumn.height, mainWindow.contentItem.height - (indicatorPopup.padding * 2) - menuHeader.height - ScreenTools.defaultFontPixelHeight * 2)
                contentHeight:      menuColumn.height
                contentWidth:       width
                flickableDirection: Flickable.VerticalFlick
                clip:               true

                Column {
                    id:         menuColumn
                    x:          modeMenu._pad
                    width:      parent.width - modeMenu._pad * 2
                    spacing:    ScreenTools.defaultFontPixelHeight * 0.25
                    bottomPadding: modeMenu._pad

                    Repeater {
                        model: _menuSections()

                        Column {
                            width:      menuColumn.width
                            spacing:    ScreenTools.defaultFontPixelHeight * 0.25

                            property var _section: modelData

                            QGCLabel {
                                topPadding:         ScreenTools.defaultFontPixelHeight * 0.35
                                leftPadding:        ScreenTools.defaultFontPixelWidth * 0.2
                                text:               _section.title.toUpperCase()
                                color:              _section.returnGroup ? modeMenu._orange : modeMenu._tealLabel
                                font.bold:          true
                                font.pointSize:     ScreenTools.smallFontPointSize
                                font.letterSpacing: 1.2
                            }

                            Repeater {
                                model: _section.modes

                                Rectangle {
                                    width:  parent.width
                                    height: modeText.height + ScreenTools.defaultFontPixelHeight * 0.55
                                    radius: ScreenTools.defaultFontPixelHeight * 0.3
                                    color:  _current ? modeMenu._lime : (modeMouse.pressed ? "#2b2d30" : modeMenu._rowColor)
                                    clip:   true

                                    property bool _current: !!activeVehicle && activeVehicle.flightMode === modelData

                                    // Orange edge on return / land modes
                                    Rectangle {
                                        visible:    _section.returnGroup && !parent._current
                                        width:      Math.max(3, Math.round(ScreenTools.defaultFontPixelWidth * 0.4))
                                        height:     parent.height
                                        color:      modeMenu._orange
                                    }

                                    Column {
                                        id:                     modeText
                                        anchors.left:           parent.left
                                        anchors.right:          tick.left
                                        anchors.leftMargin:     modeMenu._pad * 1.2
                                        anchors.rightMargin:    modeMenu._pad * 0.5
                                        anchors.verticalCenter: parent.verticalCenter

                                        QGCLabel {
                                            text:       modelData
                                            color:      parent.parent._current ? "#111111" : "white"
                                            font.bold:  true
                                        }
                                        QGCLabel {
                                            visible:        text !== ""
                                            width:          parent.width
                                            elide:          Text.ElideRight
                                            text:           _modeHints[modelData] !== undefined ? _modeHints[modelData] : ""
                                            color:          parent.parent._current ? "#33401a" : modeMenu._hintColor
                                            font.pointSize: ScreenTools.smallFontPointSize
                                        }
                                    }

                                    // Tick on the current mode (drawn: "✓" is missing from the Android font)
                                    Canvas {
                                        id:                     tick
                                        anchors.right:          parent.right
                                        anchors.rightMargin:    modeMenu._pad * 1.2
                                        anchors.verticalCenter: parent.verticalCenter
                                        width:                  Math.round(ScreenTools.defaultFontPixelHeight * 0.8)
                                        height:                 Math.round(width * 0.75)
                                        visible:                parent._current
                                        onPaint: {
                                            var c = getContext("2d")
                                            var lw = Math.max(1.5, height * 0.2)
                                            c.reset()
                                            c.strokeStyle = "#111111"
                                            c.lineWidth = lw
                                            c.lineCap = "round"
                                            c.lineJoin = "round"
                                            c.beginPath()
                                            c.moveTo(lw / 2, height * 0.52)
                                            c.lineTo(width * 0.38, height - lw / 2)
                                            c.lineTo(width - lw / 2, lw / 2)
                                            c.stroke()
                                        }
                                    }

                                    MouseArea {
                                        id:             modeMouse
                                        anchors.fill:   parent
                                        onClicked: {
                                            activeVehicle.flightMode = modelData
                                            mainWindow.hideIndicatorPopup()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Small "MODE" caption over the mode name; one size on the ground and in flight
    RowLayout {
        id:         rowLayout
        spacing:    0
        height:     parent.height

        Column {
            Layout.alignment:   Qt.AlignVCenter

            QGCLabel {
                text:               qsTr("MODE")
                color:              Qt.rgba(1, 1, 1, 0.6)  // the fly view toolbar is dark in both colour schemes
                font.pointSize:     ScreenTools.smallFontPointSize
                font.bold:          true
                font.letterSpacing: 1
            }
            Row {
                spacing: ScreenTools.defaultFontPixelWidth * 0.6
                QGCLabel {
                    id:                 modeName
                    text:               activeVehicle ? activeVehicle.flightMode : qsTr("N/A", "No data to display")
                    color:              "white"
                    font.pointSize:     fontPointSize
                    font.bold:          true
                }
                Canvas {
                    // Down chevron, drawn: the "▾" character is missing from the Android font
                    width:          Math.round(ScreenTools.defaultFontPixelHeight * 0.55)
                    height:         Math.round(width * 0.6)
                    property color color: Qt.rgba(1, 1, 1, 0.6)
                    onColorChanged: requestPaint()
                    onPaint: {
                        var c = getContext("2d")
                        var lw = Math.max(1.5, height * 0.3)
                        c.reset()
                        c.strokeStyle = color
                        c.lineWidth = lw
                        c.lineCap = "round"
                        c.lineJoin = "round"
                        c.beginPath()
                        c.moveTo(lw / 2, lw / 2)
                        c.lineTo(width / 2, height - lw / 2)
                        c.lineTo(width - lw / 2, lw / 2)
                        c.stroke()
                    }
                    anchors.verticalCenter: modeName.verticalCenter
                }
            }
        }
    }

    QGCMouseArea {
        anchors.fill:   parent
        onClicked:      mainWindow.showIndicatorPopup(_root, flightModeMenu)
    }
}