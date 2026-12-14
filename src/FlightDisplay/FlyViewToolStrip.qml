/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick 2.12

import QGroundControl               1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Controls      1.0
import QGroundControl.FlightDisplay 1.0

// Fly view tool strip, in the look of the camera rail / telemetry bar: one dark panel, plain
// icons, thin dividers between groups (an action with `groupStart: true` starts a group).
// Buttons keep their slot: an action that can't be used now is dimmed, not removed. An action
// with `active: true` (the drone is returning / landing / paused) is shown highlighted.
// The Plan view keeps the generic ToolStrip.
Rectangle {
    id:         _root
    width:      _buttonWidth + _pad * 2
    height:     Math.min(maxHeight, buttonColumn.height + _pad * 2)
    radius:     ScreenTools.defaultFontPixelHeight / 2
    color:      Qt.rgba(0.05, 0.06, 0.07, 0.62)     // the camera rail / telemetry bar colour

    property real maxHeight     ///< Maximum height; the strip scrolls when it doesn't fit

    signal displayPreFlightChecklist

    readonly property color _accent:        "#c2e76b"   // selection colour, as in the Application Settings (QGCPalette buttonHighlight)
    readonly property color _openColor:     "#0a4f5f"   // teal: the button whose panel is open (confirm bar, action list, payload)

    // A button is "open" while what it opened is showing: its slide-to-confirm bar, the action list,
    // or (actions with an `open` property, e.g. Payloads) whatever that property says.
    function _isOpen(action) {
        if (!action) {
            return false
        }
        if (action.open !== undefined) {
            return !!action.open
        }
        var g = globals.guidedControllerFlyView
        if (!g || action.actionID === undefined) {
            return false
        }
        if (action.actionID === g.actionActionList) {
            return !!g.actionList && g.actionList.visible
        }
        return !!g.confirmDialog && g.confirmDialog.visible && g.confirmDialog.action === action.actionID
    }
    readonly property real  _pad:           ScreenTools.defaultFontPixelWidth * 0.25
    readonly property real  _labelPad:      ScreenTools.defaultFontPixelWidth * 0.15
    // Just wide enough for the widest label on this screen's font (labelSizer). Not held to QGC's
    // 10 mm touch size, which made the strip much wider than its labels; the height keeps most of
    // it so the buttons stay easy to hit.
    readonly property real  _buttonWidth:   Math.ceil(labelSizer.width + _labelPad * 2)
    readonly property real  _buttonHeight:  Math.ceil(Math.max(ScreenTools.isMobile ? ScreenTools.minTouchPixels * 0.8 : 0, _buttonWidth * 0.85))

    // Invisible copy of every label the buttons can show (their current texts plus the
    // highlighted ones), to measure the widest. Kept at opacity 0: a hidden Column would not lay
    // out, and its width would be 0.
    Column {
        id:         labelSizer
        opacity:    0
        enabled:    false
        Repeater {
            model: {
                var texts = [ qsTr("Returning…"), qsTr("Landing…"), qsTr("Paused") ]
                for (var i = 0; i < _actions.length; i++) { texts.push(_actions[i].text) }
                return texts
            }
            QGCLabel {
                text:           modelData
                font.pointSize: ScreenTools.smallFontPointSize
            }
        }
    }

    FlyViewToolStripActionList {
        id: flyViewToolStripActionList
        onDisplayPreFlightChecklist: _root.displayPreFlightChecklist()
    }

    property var _actions: flyViewToolStripActionList.model

    // A divider goes above a group's first button only when a button above it is shown
    function _visibleBefore(index) {
        for (var i = 0; i < index; i++) {
            if (_actions[i].visible) { return true }
        }
        return false
    }

    DeadMouseArea {
        anchors.fill: parent
    }

    QGCFlickable {
        anchors.fill:       parent
        anchors.margins:    _pad
        contentHeight:      buttonColumn.height
        flickableDirection: Flickable.VerticalFlick
        clip:               true

        Column {
            id:     buttonColumn
            width:  _buttonWidth

            Repeater {
                model: _actions

                Column {
                    width:      _buttonWidth
                    visible:    modelData.visible

                    Item {
                        width:      _buttonWidth
                        height:     ScreenTools.defaultFontPixelHeight * 0.7
                        visible:    !!modelData.groupStart && _root._visibleBefore(index)
                        Rectangle {
                            anchors.centerIn:   parent
                            width:              _buttonWidth * 0.55
                            height:             1
                            color:              Qt.rgba(0.247, 0.561, 0.624, 0.55)     // teal divider
                        }
                    }

                    Item {
                        id: button

                        readonly property bool _active: !!modelData.active    // the drone is doing this
                        readonly property bool _open:   !_active && _root._isOpen(modelData)

                        width:  _buttonWidth
                        height: _buttonHeight

                        Rectangle {
                            anchors.fill:       parent
                            anchors.margins:    ScreenTools.defaultFontPixelWidth * 0.2
                            radius:             ScreenTools.defaultFontPixelHeight * 0.4
                            color:              button._active ? _accent
                                              : mouse.pressed && modelData.enabled ? Qt.rgba(1, 1, 1, 0.18)
                                              : button._open ? _openColor
                                              : "transparent"
                        }

                        Column {
                            anchors.centerIn:   parent
                            spacing:            ScreenTools.defaultFontPixelHeight * 0.15
                            opacity:            modelData.enabled || button._active ? 1 : 0.3

                            QGCColoredImage {
                                anchors.horizontalCenter:   parent.horizontalCenter
                                width:                      _buttonHeight * 0.4
                                height:                     width
                                sourceSize.height:          height
                                source:                     modelData.iconSource
                                color:                      button._active ? "black" : "white"
                                fillMode:                   Image.PreserveAspectFit
                                smooth:                     true
                                mipmap:                     true
                            }
                            QGCLabel {
                                anchors.horizontalCenter:   parent.horizontalCenter
                                width:                      _buttonWidth - _labelPad
                                horizontalAlignment:        Text.AlignHCenter
                                elide:                      Text.ElideRight
                                text:                       modelData.text
                                color:                      button._active ? "black" : "white"
                                font.pointSize:             ScreenTools.smallFontPointSize
                            }
                        }

                        MouseArea {
                            id:             mouse
                            anchors.fill:   parent
                            enabled:        modelData.enabled
                            onClicked:      modelData.triggered(button)
                        }
                    }
                }
            }
        }
    }
}
