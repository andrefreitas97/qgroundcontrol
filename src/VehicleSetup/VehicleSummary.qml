/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/


import QtQuick                  2.3
import QtQuick.Controls         1.2

import QGroundControl                       1.0
import QGroundControl.FactSystem            1.0
import QGroundControl.Controls              1.0
import QGroundControl.ScreenTools           1.0
import QGroundControl.MultiVehicleManager   1.0
import QGroundControl.Palette               1.0

// Vehicle Setup summary, in the app's style: a teal header with the drone's name, how many pages need
// checking and the firmware, then a card per setup page with its key values (the page's summary) and an
// OK / CHECK tag. A page that needs setup gets an orange header and outline. Tap a card to open its page.
Rectangle {
    id:             _summaryRoot
    anchors.fill:   parent
    anchors.rightMargin: ScreenTools.defaultFontPixelWidth
    anchors.leftMargin:  ScreenTools.defaultFontPixelWidth
    color:          qgcPal.window

    readonly property color _teal:          "#003b4a"
    readonly property color _tealLabel:     "#7fb6c1"
    readonly property color _orange:        "#ff9f43"
    readonly property color _green:         "#40c463"
    readonly property color _dim:           "#9aa0a6"
    readonly property color _card:          "#2a2c2f"
    readonly property color _warnHeader:    "#4a3418"

    readonly property real  _gap:           ScreenTools.defaultFontPixelWidth
    readonly property real  _pad:           ScreenTools.defaultFontPixelWidth
    readonly property real  _minCardWidth:  ScreenTools.isTinyScreen ? ScreenTools.defaultFontPixelWidth * 28 : ScreenTools.defaultFontPixelWidth * 34
    readonly property int   _columns:       Math.max(1, Math.floor((width + _gap) / (_minCardWidth + _gap)))
    readonly property real  _cardWidth:     (width - _gap * (_columns - 1)) / _columns
    readonly property real  _titleHeight:   ScreenTools.defaultFontPixelHeight * 1.6

    property var    _vehicle:       QGroundControl.multiVehicleManager.activeVehicle
    property var    _components:    _vehicle ? _vehicle.autopilot.vehicleComponents : []

    // Joystick: not a vehicle component, so it gets its own card (shown like its page button)
    property var    _joystick:      joystickManager.activeJoystick
    property bool   _joystickShown: !!_vehicle && !!_joystick && joystickManager.joysticks.length !== 0 && QGroundControl.corePlugin.showAdvancedUI
    property bool   _joystickOk:    !!_joystick && (_joystick.calibrated || _joystick.axisCount == 0)

    // Pages that need setup (shown in the header)
    property int    _toCheck: {
        var n = (_joystickShown && !_joystickOk) ? 1 : 0
        for (var i = 0; i < _components.length; i++) {
            if (_shown(_components[i]) && _needsCheck(_components[i])) {
                n++
            }
        }
        return n
    }

    // All cards get the height of the tallest summary, so they line up in a grid
    property real   _bodyHeight: {
        var h = ScreenTools.defaultFontPixelHeight * 3
        if (_joystickShown) {
            h = Math.max(h, joystickRows.implicitHeight)
        }
        for (var i = 0; i < cardRepeater.count; i++) {
            var card = cardRepeater.itemAt(i)
            if (card && card.visible) {
                h = Math.max(h, card.bodyNeeded)
            }
        }
        return h
    }

    function _shown(component) {
        return component.summaryQmlSource.toString() !== "" && (component.requiresAdvancedUI ? QGroundControl.corePlugin.showAdvancedUI : true)
    }

    function _needsCheck(component) {
        return component.requiresSetup && !component.setupComplete
    }

    function _vehicleName() {
        if (!_vehicle) {
            return qsTr("no vehicle")
        }
        var name = _vehicle.droneModelName !== "" ? _vehicle.droneModelName : qsTr("Vehicle")
        return name + " #" + (_vehicle.droneUnit > 0 ? ("00" + _vehicle.droneUnit).slice(-3) : _vehicle.id)
    }

    function _firmwareText() {
        if (!_vehicle || _vehicle.firmwareMajorVersion < 0) {
            return ""
        }
        return _vehicle.firmwareTypeString + " " + _vehicle.firmwareMajorVersion + "." + _vehicle.firmwareMinorVersion + "." + _vehicle.firmwarePatchVersion
    }

    // Height of a summary's content: its children (usually one Column) by their own content height
    function _contentHeight(item) {
        var h = 0
        for (var i = 0; i < item.children.length; i++) {
            var child = item.children[i]
            if (child.visible) {
                h = Math.max(h, child.implicitHeight)
            }
        }
        return h
    }

    QGCPalette {
        id:                 qgcPal
        colorGroupEnabled:  enabled
    }

    QGCFlickable {
        clip:               true
        anchors.fill:       parent
        contentHeight:      summaryColumn.height
        contentWidth:       _summaryRoot.width
        flickableDirection: Flickable.VerticalFlick

        Column {
            id:         summaryColumn
            width:      _summaryRoot.width
            spacing:    _gap

            // ---- Header ----
            Column {
                width: parent.width

                Rectangle {
                    width:  parent.width
                    height: headerTitle.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.6
                    radius: ScreenTools.defaultFontPixelHeight * 0.35
                    color:  _teal
                    Rectangle {     // square bottom corners
                        anchors.left:   parent.left
                        anchors.right:  parent.right
                        anchors.bottom: parent.bottom
                        height:         parent.radius
                        color:          parent.color
                    }
                    QGCLabel {
                        id:                     headerTitle
                        x:                      _pad
                        anchors.verticalCenter: parent.verticalCenter
                        text:                   qsTr("VEHICLE SETUP · %1").arg(_vehicleName().toUpperCase())
                        color:                  "white"
                        font.bold:              true
                        font.letterSpacing:     1
                    }
                    QGCLabel {
                        anchors.right:          parent.right
                        anchors.rightMargin:    _pad
                        anchors.verticalCenter: parent.verticalCenter
                        text:                   _toCheck === 0 ? qsTr("All set") : (_toCheck === 1 ? qsTr("1 page to check") : qsTr("%1 pages to check").arg(_toCheck))
                        color:                  _toCheck === 0 ? "white" : _orange
                        font.bold:              true
                        font.pointSize:         ScreenTools.smallFontPointSize
                    }
                }
                Rectangle {
                    width:  parent.width
                    height: headerSub.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.5
                    radius: ScreenTools.defaultFontPixelHeight * 0.35
                    color:  "#2b2d30"
                    Rectangle {     // square top corners
                        anchors.left:   parent.left
                        anchors.right:  parent.right
                        anchors.top:    parent.top
                        height:         parent.radius
                        color:          parent.color
                    }
                    QGCLabel {
                        id:                     headerSub
                        x:                      _pad
                        width:                  parent.width - _pad * 2
                        anchors.verticalCenter: parent.verticalCenter
                        text:                   qsTr("Tap a card to open its page.") + (_firmwareText() !== "" ? "  ·  " + qsTr("Firmware %1").arg(_firmwareText()) : "")
                        color:                  _dim
                        font.pointSize:         ScreenTools.smallFontPointSize
                        elide:                  Text.ElideRight
                    }
                }
            }

            // ---- Cards ----
            Flow {
                width:      _summaryRoot.width
                spacing:    _gap

                // ---- Joystick card (same look as the page cards below) ----
                Rectangle {
                    id:         joystickCard
                    width:      _cardWidth
                    height:     _titleHeight + _bodyHeight + joystickFooter.height + _pad * 1.5
                    visible:    _joystickShown
                    radius:     ScreenTools.defaultFontPixelHeight * 0.35
                    color:      _card
                    clip:       true

                    Rectangle {
                        width:  parent.width
                        height: _titleHeight
                        color:  _joystickOk ? _teal : _warnHeader

                        QGCLabel {
                            x:                      _pad
                            anchors.verticalCenter: parent.verticalCenter
                            text:                   qsTr("JOYSTICK")
                            color:                  "white"
                            font.bold:              true
                            font.letterSpacing:     1
                            font.pointSize:         ScreenTools.smallFontPointSize
                        }
                        Row {
                            anchors.right:          parent.right
                            anchors.rightMargin:    _pad
                            anchors.verticalCenter: parent.verticalCenter
                            spacing:                ScreenTools.defaultFontPixelWidth * 0.4
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width:                  ScreenTools.defaultFontPixelHeight * 0.4
                                height:                 width
                                radius:                 width / 2
                                color:                  _joystickOk ? _green : _orange
                            }
                            QGCLabel {
                                text:           _joystickOk ? qsTr("OK") : qsTr("CHECK")
                                color:          _joystickOk ? _green : _orange
                                font.bold:      true
                                font.pointSize: ScreenTools.smallFontPointSize
                            }
                        }
                    }

                    Column {
                        id:     joystickRows
                        x:      _pad
                        y:      _titleHeight + _pad * 0.5
                        width:  parent.width - _pad * 2

                        VehicleSummaryRow {
                            labelText: qsTr("Joystick")
                            valueText: _joystick ? _joystick.name : ""
                        }
                        VehicleSummaryRow {
                            labelText: qsTr("Input")
                            valueText: _vehicle && _vehicle.joystickEnabled ? qsTr("Enabled") : qsTr("Disabled")
                        }
                        VehicleSummaryRow {
                            labelText: qsTr("Calibration")
                            valueText: !_joystick ? "" : (_joystick.axisCount == 0 ? qsTr("Not needed") : (_joystick.calibrated ? qsTr("Done") : qsTr("Setup required")))
                        }
                        VehicleSummaryRow {
                            labelText: qsTr("Axes · buttons")
                            valueText: _joystick ? _joystick.axisCount + " · " + _joystick.totalButtonCount : ""
                        }
                    }

                    QGCLabel {
                        id:                     joystickFooter
                        anchors.right:          parent.right
                        anchors.rightMargin:    _pad
                        anchors.bottom:         parent.bottom
                        anchors.bottomMargin:   _pad * 0.4
                        text:                   qsTr("Open ›")
                        color:                  _dim
                        font.pointSize:         ScreenTools.smallFontPointSize
                    }

                    Rectangle {
                        anchors.fill:   parent
                        radius:         parent.radius
                        color:          "transparent"
                        border.color:   _orange
                        border.width:   2
                        visible:        !_joystickOk
                    }

                    MouseArea {
                        anchors.fill:   parent
                        onClicked:      setupView.showPanel(joystickButton, "JoystickConfig.qml")
                    }
                }

                Repeater {
                    id:     cardRepeater
                    model:  _components

                    Rectangle {
                        id:             card
                        width:          _cardWidth
                        height:         _titleHeight + _bodyHeight + footer.height + _pad * 1.5
                        visible:        _shown(modelData)
                        radius:         ScreenTools.defaultFontPixelHeight * 0.35
                        color:          _card
                        clip:           true

                        readonly property bool  _warn:      _needsCheck(modelData)
                        readonly property bool  _canOpen:   modelData.setupSource.toString() !== ""
                        readonly property real  bodyNeeded: summaryLoader.item ? _contentHeight(summaryLoader.item) : 0

                        // Title: page name and OK / CHECK
                        Rectangle {
                            id:     titleBar
                            width:  parent.width
                            height: _titleHeight
                            color:  card._warn ? _warnHeader : _teal

                            QGCLabel {
                                x:                      _pad
                                anchors.verticalCenter: parent.verticalCenter
                                text:                   modelData.name.toUpperCase()
                                color:                  "white"
                                font.bold:              true
                                font.letterSpacing:     1
                                font.pointSize:         ScreenTools.smallFontPointSize
                            }
                            Row {
                                anchors.right:          parent.right
                                anchors.rightMargin:    _pad
                                anchors.verticalCenter: parent.verticalCenter
                                spacing:                ScreenTools.defaultFontPixelWidth * 0.4
                                visible:                modelData.requiresSetup

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width:                  ScreenTools.defaultFontPixelHeight * 0.4
                                    height:                 width
                                    radius:                 width / 2
                                    color:                  card._warn ? _orange : _green
                                }
                                QGCLabel {
                                    text:           card._warn ? qsTr("CHECK") : qsTr("OK")
                                    color:          card._warn ? _orange : _green
                                    font.bold:      true
                                    font.pointSize: ScreenTools.smallFontPointSize
                                }
                            }
                        }

                        // The page's summary (its own QML)
                        Loader {
                            id:         summaryLoader
                            x:          _pad
                            y:          _titleHeight + _pad * 0.5
                            width:      parent.width - _pad * 2
                            height:     _bodyHeight
                            source:     modelData.summaryQmlSource

                            property var vehicleComponent: modelData
                        }

                        QGCLabel {
                            id:                     footer
                            anchors.right:          parent.right
                            anchors.rightMargin:    _pad
                            anchors.bottom:         parent.bottom
                            anchors.bottomMargin:   _pad * 0.4
                            text:                   card._canOpen ? qsTr("Open ›") : " "
                            color:                  _dim
                            font.pointSize:         ScreenTools.smallFontPointSize
                        }

                        // Orange outline when the page needs checking (drawn on top of the header)
                        Rectangle {
                            anchors.fill:   parent
                            radius:         parent.radius
                            color:          "transparent"
                            border.color:   _orange
                            border.width:   2
                            visible:        card._warn
                        }

                        MouseArea {
                            anchors.fill:   parent
                            enabled:        card._canOpen
                            onClicked:      setupView.showVehicleComponentPanel(modelData)
                        }
                    }
                }
            }
        }
    }
}
