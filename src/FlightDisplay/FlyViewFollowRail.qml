/****************************************************************************
 *
 * Follow mode shortcuts for the fly view.
 *
 * Loaded by FlyViewWidgetLayer only while the vehicle is in Follow mode. Same look and
 * auto-collapse as the SiYi camera rail (SiYiCameraOverlay.qml), mirrored to the left
 * edge (next to the tool strip) so the two never overlap.
 *
 *  - rail: position button (opens the flyout), orbit ccw / cw, closer / farther, up / down
 *  - flyout: position diagram (where the vehicle should be and where it is), offsets readout,
 *    write status, presets
 *    (collapses together with the rail after 10 s without a touch)
 *  - bubble beside the rail: the offsets after each tap, or why a tap did nothing
 *
 * The buttons change FOLL_OFS_X / Y / Z, the same parameters the Follow setup page
 * (APMFollowComponent.qml) writes; ArduPilot applies them live while in Follow mode.
 * Taps are collected for a short time and written once, and distance / height are limited
 * by FOLL_DIST_MAX through FollowMath.js, exactly like the setup page sliders.
 *
 ****************************************************************************/

import QtQuick 2.12
import QtPositioning 5.3

import QGroundControl               1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Controls      1.0
import QGroundControl.Controllers   1.0
import QGroundControl.FactSystem    1.0

import "qrc:/qml/QGroundControl/FlightDisplay/FollowMath.js" as FollowMath

Item {
    id: root

    property real leftInset:    ScreenTools.defaultFontPixelWidth     // keep clear of the tool strip
    property real topInset:     ScreenTools.defaultFontPixelHeight / 2
    property real bottomInset:  ScreenTools.defaultFontPixelHeight / 2

    // Same look as the SiYi rail
    readonly property real  _unit:      ScreenTools.defaultFontPixelHeight
    readonly property color _surface:   Qt.rgba(0.05, 0.06, 0.07, 0.62)
    readonly property color _accent:    "#c2e76b"
    readonly property color _warnFill:  Qt.rgba(0.62, 0.42, 0.04, 0.92)
    readonly property color _okGreen:   "#40c463"
    // Panel look shared with the rest of the app (teal header, dark card, light-teal labels)
    readonly property color _teal:      "#003b4a"
    readonly property color _tealLabel: "#7fb6c1"
    readonly property color _orange:    "#ff9f43"
    readonly property color _dim:       "#9aa0a6"
    readonly property color _panel:     Qt.rgba(0.05, 0.06, 0.07, 0.86)
    readonly property real  _btnD:      _unit * (ScreenTools.isMobile ? 2.2 : 2.0)
    readonly property real  _spacing:   _unit * 0.3

    // ------------------------------------------------------------------
    // Vehicle parameters

    APMFollowComponentController { id: controller }

    // getParameterFact returns null when the parameter is missing
    property Fact _ofsX:    controller.getParameterFact(-1, "FOLL_OFS_X",    false /* reportMissing */)
    property Fact _ofsY:    controller.getParameterFact(-1, "FOLL_OFS_Y",    false /* reportMissing */)
    property Fact _ofsZ:    controller.getParameterFact(-1, "FOLL_OFS_Z",    false /* reportMissing */)
    property Fact _ofsType: controller.getParameterFact(-1, "FOLL_OFS_TYPE", false /* reportMissing */)
    property Fact _altType: controller.getParameterFact(-1, "FOLL_ALT_TYPE", false /* reportMissing */)
    property Fact _distMax: controller.getParameterFact(-1, "FOLL_DIST_MAX", false /* reportMissing */)
    property Fact _yawBehave: controller.getParameterFact(-1, "FOLL_YAW_BEHAVE", false /* reportMissing */)
    // FOLL_YAW_BEHAVE 1: the drone points at the target (drawn pointing at you in the diagram)
    property bool _facesTarget: !!_yawBehave && _yawBehave.rawValue == 1

    readonly property bool _rover:      controller.roverFirmware
    readonly property bool _paramsOk:   !!_ofsX && !!_ofsY && !!_ofsType && (_rover || !!_ofsZ)
    // The angle only means "around the target" with offsets relative to the target heading,
    // and the height only means "above the target" with relative altitude (same check as the setup page)
    readonly property bool _supportedSetup: _paramsOk && _ofsType.rawValue == 1 && (_rover || !_altType || _altType.rawValue == 1)

    // All offsets zero = "Maintain Current Offsets": ArduPilot keeps the offset the vehicle had
    // when Follow started, but only in its own memory, so there is nothing here to step from.
    property bool _maintain: false

    // Working values: updated at once on every tap, written to the vehicle by writeTimer
    property real _angle:       0
    property real _distance:    0
    property real _height:      0

    readonly property real _safeSlant:      FollowMath.safeSlantDistance(_distMax ? _distMax.rawValue : 0)
    readonly property real _distanceMax:    FollowMath.distanceMax(_safeSlant, _rover ? 0 : _height)
    readonly property real _heightMax:      FollowMath.heightMax(_safeSlant, _distance, controller.maxheight.rawValue)

    // Why the buttons can't change anything right now ("" when they can)
    readonly property string _blocked: !_paramsOk       ? qsTr("Follow parameters not available on this vehicle") :
                                       !_supportedSetup ? qsTr("Follow setup not supported. Check Vehicle Setup > Follow.") :
                                       _maintain        ? qsTr("Maintaining the offsets from when Follow started. Choose Specify Offsets in Vehicle Setup > Follow to use these controls.") :
                                                          ""
    readonly property bool _adjustable: _blocked === ""

    readonly property bool _sending: writeTimer.running || (!!controller.vehicle && controller.vehicle.parameterManager.pendingWrites)

    readonly property string _readout: _maintain ? qsTr("Maintaining offsets")
                                                 : Math.round(_angle) + "° · " + Math.round(_distance) + " m"
                                                   + (_rover ? "" : " · " + Math.round(_height) + " m")

    property bool _writing: false   // true while _writeOffsets() sets the facts

    // For other fly view panels sharing the screen (SiYi camera settings / thermal menu):
    // FlyViewWidgetLayer keeps only one side open at a time. panelOpen is true while the rail
    // (and possibly the flyout) is out; collapse() folds everything down to the tab.
    readonly property bool panelOpen: !railCollapsed
    function collapse() {
        flyout.visible = false
        railCollapsed  = true
    }

    // ------------------------------------------------------------------
    // Where the vehicle actually is, in the same frame ArduPilot uses: around the GCS position
    // and heading that FollowMe last sent it (QGroundControl.followMe), height above home
    // (QGC sends the home altitude as the target altitude).
    readonly property var  _followMe:       QGroundControl.followMe
    readonly property var  _vehicle:        controller.vehicle
    readonly property bool _actualValid:    !!_followMe && _followMe.targetValid && _followMe.targetPosition.isValid
                                            && !!_vehicle && _vehicle.coordinate.isValid
    readonly property real _actualDistance: _actualValid ? _followMe.targetPosition.distanceTo(_vehicle.coordinate) : 0
    readonly property real _actualAngle:    _actualValid ? FollowMath.normalizeHeading(_followMe.targetPosition.azimuthTo(_vehicle.coordinate) - _followMe.targetHeading) : 0
    readonly property real _actualHeight:   _vehicle ? _vehicle.altitudeRelative.rawValue : 0
    // The drone's real heading in the diagram (up = the direction you face)
    readonly property real _actualHeadingRel: _actualValid ? FollowMath.normalizeHeading(_vehicle.heading.rawValue - _followMe.targetHeading) : 0

    // FollowMe.HeadingSource: 0 none (front = north), 1 moving, 2 stopped (last direction held)
    readonly property int  _headingSource:  _followMe ? _followMe.headingSource : 0

    readonly property string _actualReadout: !_actualValid ? qsTr("Actual: no GCS position")
                                                           : qsTr("Actual ") + Math.round(_actualAngle) + "\u00B0 \u00B7 " + Math.round(_actualDistance) + " m"
                                                             + (_rover ? "" : " \u00B7 " + Math.round(_actualHeight) + " m")
    // Preset name for a heading around you ("" when it isn't one of the presets)
    function _presetName(heading) {
        var h = Math.round(FollowMath.normalizeHeading(heading))
        return h === 180 ? qsTr("Behind") : h === 0 ? qsTr("Front") : h === 270 ? qsTr("Left") : h === 90 ? qsTr("Right") : ""
    }

    readonly property string _headingNote:  _headingSource === 0 ? qsTr("No direction of travel yet: front is north") :
                                            _headingSource === 2 ? qsTr("Stopped: front is your last direction") : ""

    Component.onCompleted: {
        _loadFromParams()
        _updateDiagramRange(true)
        _updateHeightRange(true)
    }

    // ------------------------------------------------------------------
    // Diagram zoom: the circle's edge is a round distance that fits the set and actual positions,
    // so the dots don't crowd the centre at short distances. Round steps plus hysteresis (grow at
    // 85% of the edge, shrink only below 50%) so GPS jitter doesn't keep rescaling it.
    readonly property var _diagramRanges: [ 20, 30, 50, 75, 100, 150, 200, 300, 500, 750, 1000 ]
    property real _diagramRange: 50     // metres at the edge of the circle

    // What the diagram draws: the scale animates between ranges so the distance rings visibly
    // spread out (zoom in) or close in (zoom out); the distances animate separately so a step or
    // GPS jitter moves a dot smoothly. Kept apart so a dot and the rings always move together.
    property real _displayRange:        _diagramRange
    property real _shownDistance:       _distance
    property real _shownActualDistance: _actualDistance
    Behavior on _displayRange           { NumberAnimation { duration: 450; easing.type: Easing.InOutQuad } }
    Behavior on _shownDistance          { NumberAnimation { duration: 250 } }
    Behavior on _shownActualDistance    { NumberAnimation { duration: 250 } }

    // Fixed distance rings (metres); the ones that fit the current scale are drawn
    readonly property var _diagramRings: [ 5, 10, 20, 50, 100, 200, 500, 1000 ]

    // Height bar scale: same idea as the circle (round steps, hysteresis, animated)
    readonly property var _heightRanges: [ 30, 50, 75, 100, 150, 200, 300, 500 ]
    property real _heightRange:             50
    property real _displayHeightRange:      _heightRange
    property real _shownHeight:             _height
    property real _shownActualHeight:       Math.max(0, _actualHeight)
    Behavior on _displayHeightRange         { NumberAnimation { duration: 450; easing.type: Easing.InOutQuad } }
    Behavior on _shownHeight                { NumberAnimation { duration: 250 } }
    Behavior on _shownActualHeight          { NumberAnimation { duration: 250 } }

    function _updateHeightRange(force) {
        var high = Math.max(_height, _actualValid ? _actualHeight : 0, FollowMath.heightMin)
        if (!force && high <= _heightRange * 0.85 && high >= _heightRange * 0.5) {
            return
        }
        var wanted = high / 0.8
        var range  = _heightRanges[_heightRanges.length - 1]
        for (var i = 0; i < _heightRanges.length; i++) {
            if (_heightRanges[i] >= wanted) {
                range = _heightRanges[i]
                break
            }
        }
        _heightRange = range
    }
    on_HeightChanged:           _updateHeightRange(false)
    on_ActualHeightChanged:     _updateHeightRange(false)

    function _updateDiagramRange(force) {
        var far = Math.max(_distance, _actualValid ? _actualDistance : 0)
        if (!force && far <= _diagramRange * 0.85 && far >= _diagramRange * 0.5) {
            return
        }
        var wanted = far / 0.8      // keep the dots inside 80% of the edge
        var range  = _diagramRanges[_diagramRanges.length - 1]
        for (var i = 0; i < _diagramRanges.length; i++) {
            if (_diagramRanges[i] >= wanted) {
                range = _diagramRanges[i]
                break
            }
        }
        _diagramRange = range
    }
    on_DistanceChanged:         _updateDiagramRange(false)
    on_ActualDistanceChanged:   _updateDiagramRange(false)
    on_ActualValidChanged:      { _updateDiagramRange(false); _updateHeightRange(false) }
    Component.onDestruction: {
        // Leaving Follow mode right after a tap: still send what the pilot asked for
        if (writeTimer.running) {
            writeTimer.stop()
            _writeOffsets()
        }
    }

    function _loadFromParams() {
        if (!_paramsOk) {
            return
        }
        var z = _rover ? 0 : _ofsZ.rawValue
        _maintain = _ofsX.rawValue == 0 && _ofsY.rawValue == 0 && z == 0
        var polar = FollowMath.polarFromOffsets(_ofsX.rawValue, _ofsY.rawValue)
        _angle    = polar.angle
        _distance = polar.distance
        _height   = Math.round(-z)
    }

    // Our own writes change the facts too; only reload when nothing of ours is pending
    function _paramsChangedElsewhere() {
        if (!_writing && !writeTimer.running) {
            _loadFromParams()
        }
    }
    Connections { target: root._ofsX; onRawValueChanged: root._paramsChangedElsewhere() }
    Connections { target: root._ofsY; onRawValueChanged: root._paramsChangedElsewhere() }
    Connections { target: root._ofsZ; onRawValueChanged: root._paramsChangedElsewhere() }

    // Several fast taps (orbit 3 x 15 deg) become one move instead of three jerky ones
    Timer {
        id:             writeTimer
        interval:       300
        onTriggered:    root._writeOffsets()
    }

    function _setIfChanged(fact, value) {
        if (Math.abs(fact.rawValue - value) > 0.001) {
            fact.rawValue = value
        }
    }

    function _writeOffsets() {
        if (!_adjustable) {
            return
        }
        var offsets = FollowMath.offsetsFromPolar(_angle, _distance)
        _writing = true
        _setIfChanged(_ofsX, offsets.x)
        _setIfChanged(_ofsY, offsets.y)
        if (!_rover) {
            _setIfChanged(_ofsZ, -_height)
        }
        _writing = false
        // Keep the setup page's last used values in step
        controller.angle.rawValue    = _angle
        controller.distance.rawValue = _distance
        if (!_rover) {
            controller.height.rawValue = _height
        }
    }

    function _changed() {
        writeTimer.restart()
        _showBubble("")
    }

    function _refuse() {
        if (!_adjustable) {
            if (!flyout.visible) {      // the open flyout already explains it
                _showBubble(_blocked)
            }
            return true
        }
        return false
    }

    function stepAngle(delta) {
        _railTouched()
        if (_refuse()) {
            return
        }
        _angle = FollowMath.normalizeHeading(_angle + delta)
        _changed()
    }

    function setAngle(heading) {
        _railTouched()
        if (_refuse()) {
            return
        }
        _angle = heading
        _changed()
    }

    function stepDistance(delta) {
        _railTouched()
        if (_refuse()) {
            return
        }
        var wanted  = Math.max(0, _distance + delta)
        var warning = ""
        if (delta > 0 && wanted > _distanceMax) {
            // Go up to the limit, never past it (and never pull back if already past it)
            wanted  = Math.max(_distanceMax, Math.min(_distance, wanted))
            warning = qsTr("Distance limit reached (FOLL_DIST_MAX)")
        }
        if (wanted === _distance) {
            _showBubble(warning)
            return
        }
        _distance = wanted
        writeTimer.restart()
        _showBubble(warning)
    }

    function stepHeight(delta) {
        _railTouched()
        if (_refuse()) {
            return
        }
        var wanted  = _height + delta
        var warning = ""
        if (delta > 0 && wanted > _heightMax) {
            wanted  = Math.max(_heightMax, Math.min(_height, wanted))
            warning = qsTr("Height limit reached")
        } else if (delta < 0 && wanted < FollowMath.heightMin) {
            wanted  = Math.min(FollowMath.heightMin, Math.max(_height, wanted))
            warning = qsTr("Minimum height is %1 m").arg(FollowMath.heightMin)
        }
        if (wanted === _height) {
            _showBubble(warning)
            return
        }
        _height = wanted
        writeTimer.restart()
        _showBubble(warning)
    }

    // ------------------------------------------------------------------
    // Auto-collapse, like the SiYi rail: after a while without touching the rail or the
    // flyout, both go away and the rail shrinks to a small tab at the edge; tapping the tab
    // brings the rail back. Every touch on the rail or the flyout restarts the countdown.
    // (Don't add conditions such as "flyout closed" to `running`: restart() in _railTouched()
    // would start the timer regardless of them.)
    property bool railCollapsed: false
    readonly property int _collapseAfterMs: 10000
    function _railTouched() {
        railCollapsed = false
        collapseTimer.restart()
    }
    Timer {
        id:             collapseTimer
        interval:       root._collapseAfterMs
        running:        root.visible && !root.railCollapsed
        onTriggered: {
            flyout.visible     = false
            root.railCollapsed = true
        }
    }

    // ------------------------------------------------------------------
    // Rail
    Rectangle {
        id:         rail
        x:          root.leftInset
        // At mid screen height, so resizing the small map / video window doesn't move it; pushed up
        // only when that window grows tall enough to reach it, and never above the top inset
        y:          Math.max(root.topInset, Math.min((root.height - height) / 2, root.height - root.bottomInset - height))
        width:      _railW
        height:     railHeader.height + railColumn.height + _unit * 0.5
        radius:     _unit * 0.5
        color:      root._surface
        clip:       true
        opacity:    root.railCollapsed ? 0 : 1
        visible:    opacity > 0
        Behavior on opacity { NumberAnimation { duration: 180 } }

        // Panel in the app's style: teal "FOLLOW" header (green dot: Follow is active), then labelled
        // buttons in pairs with teal dividers, like the tool strip
        readonly property real _btnW:   _unit * 3.3
        readonly property real _railW:  _btnW * 2 + _unit * 0.6

        // Presses between the buttons stop here instead of reaching the map
        MouseArea { anchors.fill: parent; z: -1 }

        // Sees every press on the rail (keeps it open) and lets it through to the buttons
        MouseArea {
            anchors.fill:   parent
            z:              10
            onPressed:      { root._railTouched(); mouse.accepted = false }
        }

        Rectangle {
            id:     railHeader
            width:  parent.width
            height: railHeaderLabel.implicitHeight + _unit * 0.45
            color:  root._teal
            // clip doesn't follow rounded corners: round the header's top itself, square its bottom
            radius: parent.radius
            Rectangle {
                anchors.left:   parent.left
                anchors.right:  parent.right
                anchors.bottom: parent.bottom
                height:         parent.radius
                color:          parent.color
            }
            Row {
                x:                      _unit * 0.45
                anchors.verticalCenter: parent.verticalCenter
                spacing:                _unit * 0.3
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width:                  _unit * 0.4
                    height:                 width
                    radius:                 width / 2
                    color:                  root._okGreen
                }
                QGCLabel {
                    id:             railHeaderLabel
                    text:           qsTr("FOLLOW")
                    color:          "white"
                    font.bold:      true
                    font.letterSpacing: 1
                    font.pointSize: ScreenTools.smallFontPointSize
                }
            }
        }

        Column {
            id:         railColumn
            x:          _unit * 0.3
            y:          railHeader.height + _unit * 0.25
            width:      parent.width - x * 2
            spacing:    _unit * 0.2

            // Position: opens the panel; lime while it is open
            Rectangle {
                width:  parent.width
                height: positionContent.height + _unit * 0.4
                radius: _unit * 0.35
                color:  flyout.visible ? root._accent : (positionMouse.pressed ? Qt.rgba(1, 1, 1, 0.15) : "transparent")

                Column {
                    id:                 positionContent
                    anchors.centerIn:   parent
                    spacing:            _unit * 0.1
                    QGCColoredImage {
                        anchors.horizontalCenter:   parent.horizontalCenter
                        width:                      _unit * 1.6
                        height:                     width
                        sourceSize.height:          height
                        source:                     "/res/follow_position.svg"
                        color:                      flyout.visible ? "#111111" : "white"
                    }
                    QGCLabel {
                        anchors.horizontalCenter:   parent.horizontalCenter
                        text:                       qsTr("Position")
                        color:                      flyout.visible ? "#111111" : "white"
                        font.bold:                  true
                        font.pointSize:             ScreenTools.smallFontPointSize
                    }
                }
                MouseArea {
                    id:             positionMouse
                    anchors.fill:   parent
                    onClicked:      flyout.visible = !flyout.visible
                }
            }

            // Pairs: around you, distance, height (height hidden on rovers)
            Repeater {
                model: [
                    { a: "ccw",     aIcon: "/res/follow_orbit_ccw.svg", aLabel: qsTr("Left"),
                      b: "cw",      bIcon: "/res/follow_orbit_cw.svg",  bLabel: qsTr("Right") },
                    { a: "closer",  aIcon: "/res/follow_closer.svg",    aLabel: qsTr("Closer"),
                      b: "farther", bIcon: "/res/follow_farther.svg",   bLabel: qsTr("Farther") },
                    { a: "up",      aIcon: "/res/follow_up.svg",        aLabel: qsTr("Up"),
                      b: "down",    bIcon: "/res/follow_down.svg",      bLabel: qsTr("Down") }
                ]

                Column {
                    width:      railColumn.width
                    spacing:    _unit * 0.2
                    visible:    modelData.a !== "up" || !root._rover

                    Rectangle {
                        width:  parent.width - _unit * 0.3
                        x:      _unit * 0.15
                        height: 1
                        color:  Qt.rgba(0.247, 0.561, 0.624, 0.55)     // teal divider, as on the tool strip
                    }

                    Row {
                        Repeater {
                            model: [ { key: modelData.a, icon: modelData.aIcon, label: modelData.aLabel },
                                     { key: modelData.b, icon: modelData.bIcon, label: modelData.bLabel } ]

                            Rectangle {
                                width:      railColumn.width / 2
                                height:     btnContent.height + _unit * 0.35
                                radius:     _unit * 0.35
                                color:      btnMouse.pressed ? Qt.rgba(1, 1, 1, 0.15) : "transparent"
                                opacity:    root._adjustable ? 1 : 0.35

                                Column {
                                    id:                 btnContent
                                    anchors.centerIn:   parent
                                    spacing:            _unit * 0.1
                                    QGCColoredImage {
                                        anchors.horizontalCenter:   parent.horizontalCenter
                                        width:                      _unit * 1.8
                                        height:                     width
                                        sourceSize.height:          height
                                        source:                     modelData.icon
                                        color:                      "white"
                                    }
                                    QGCLabel {
                                        anchors.horizontalCenter:   parent.horizontalCenter
                                        text:                       modelData.label
                                        color:                      "white"
                                        font.bold:                  true
                                        font.pointSize:             ScreenTools.smallFontPointSize
                                    }
                                }
                                MouseArea {
                                    id:             btnMouse
                                    anchors.fill:   parent
                                    onClicked: {
                                        switch (modelData.key) {
                                        case "ccw":     root.stepAngle(-FollowMath.angleStep);       break
                                        case "cw":      root.stepAngle(FollowMath.angleStep);        break
                                        case "closer":  root.stepDistance(-FollowMath.distanceStep); break
                                        case "farther": root.stepDistance(FollowMath.distanceStep);  break
                                        case "up":      root.stepHeight(FollowMath.heightStep);      break
                                        case "down":    root.stepHeight(-FollowMath.heightStep);     break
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

    // Collapsed rail: a small tab at the edge (green dot: Follow is active)
    Rectangle {
        id:         railTab
        x:          root.leftInset
        // Its own mid-screen position: following the (hidden) full rail made the tab move up as soon as
        // the small map / video window got near where the open rail would be
        y:          Math.max(root.topInset, Math.min((root.height - height) / 2, root.height - root.bottomInset - height))
        width:      _unit * 1.5
        height:     _unit * 3.4
        radius:     _unit * 0.4
        color:      root._surface
        opacity:    root.railCollapsed ? 1 : 0
        visible:    opacity > 0
        Behavior on opacity { NumberAnimation { duration: 180 } }

        Rectangle {
            anchors.horizontalCenter:   parent.horizontalCenter
            anchors.top:                parent.top
            anchors.topMargin:          _unit * 0.4
            width:                      _unit * 0.5
            height:                     width
            radius:                     width / 2
            color:                      root._okGreen
        }
        QGCColoredImage {
            anchors.centerIn:   parent
            width:              parent.width * 0.75
            height:             width
            sourceSize.height:  height
            source:             "/InstrumentValueIcons/cheveron-right.svg"
            color:              "white"
        }
        MouseArea {
            anchors.fill:       parent
            anchors.margins:    -_unit * 0.5        // easy to hit on a small screen
            onClicked:          root._railTouched()
        }
    }

    // ------------------------------------------------------------------
    // Flyout: diagram, readout, status and presets, to the right of the rail
    Rectangle {
        id:         flyout
        visible:    false
        x:          rail.x + rail.width + _unit * 0.5
        y:          Math.max(root.topInset, Math.min(rail.y, root.height - root.bottomInset - height))
        width:      flyoutColumn.width + _unit
        height:     flyoutHeader.height + flyoutColumn.height + _unit * 1.1
        radius:     _unit * 0.5
        color:      root._panel
        clip:       true

        // Teal header: title and whether the last change reached the drone
        Rectangle {
            id:     flyoutHeader
            width:  parent.width
            height: titleLabel.implicitHeight + _unit * 0.6
            color:  root._teal
            // clip doesn't follow rounded corners: round the header's top itself, square its bottom
            radius: parent.radius
            Rectangle {
                anchors.left:   parent.left
                anchors.right:  parent.right
                anchors.bottom: parent.bottom
                height:         parent.radius
                color:          parent.color
            }

            QGCLabel {
                id:                     titleLabel
                x:                      _unit * 0.5
                anchors.verticalCenter: parent.verticalCenter
                text:                   qsTr("FOLLOW POSITION")
                color:                  "white"
                font.bold:              true
                font.letterSpacing:     1
                font.pointSize:         ScreenTools.smallFontPointSize
            }
            Row {
                anchors.right:          parent.right
                anchors.rightMargin:    _unit * 0.5
                anchors.verticalCenter: parent.verticalCenter
                spacing:                _unit * 0.25
                visible:                root._adjustable
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width:                  _unit * 0.4
                    height:                 width
                    radius:                 width / 2
                    color:                  root._sending ? root._accent : root._okGreen
                }
                QGCLabel {
                    text:           root._sending ? qsTr("SENDING…") : qsTr("APPLIED")
                    color:          root._sending ? root._accent : root._okGreen
                    font.bold:      true
                    font.pointSize: ScreenTools.smallFontPointSize
                }
            }
        }

        // Opening it counts as a touch. Not on close: the collapse itself closes it.
        onVisibleChanged: if (visible) root._railTouched()

        MouseArea { anchors.fill: parent; z: -1 }
        MouseArea {
            anchors.fill:   parent
            z:              10
            onPressed:      { root._railTouched(); mouse.accepted = false }
        }

        Column {
            id:                 flyoutColumn
            x:                  _unit * 0.5
            y:                  flyoutHeader.height + _unit * 0.5
            width:              _unit * 11.5
            spacing:            _unit * 0.4

            // Top view (circle) and height (bar) side by side, in a dark box
            Rectangle {
                width:          parent.width
                height:         diagramRow.height + _unit * 0.4
                radius:         _unit * 0.4
                color:          "#1d1f21"
                border.color:   Qt.rgba(1, 1, 1, 0.08)
                border.width:   1

            Row {
                id:                         diagramRow
                anchors.centerIn:           parent
                spacing:                    _unit * 0.2

                // You (target) in the centre, the vehicle around you; up = the direction you face
                Item {
                    id:                         diagram
                    width:                      _unit * 8.5
                    height:                     width

                    // Radius of the edge of the scale: dots, rings and limit are all drawn against it
                    readonly property real _R: width / 2 - _unit * 0.6

                    // Faint front/back and left/right lines
                    Rectangle {
                        anchors.centerIn:   parent
                        width:              diagram._R * 2
                        height:             1
                        color:              Qt.rgba(1, 1, 1, 0.1)
                    }
                    Rectangle {
                        anchors.centerIn:   parent
                        width:              1
                        height:             diagram._R * 2
                        color:              Qt.rgba(1, 1, 1, 0.1)
                    }

                    // Distance rings at fixed distances: they move as the scale changes, which is what
                    // makes zooming visible. They fade out as they crowd the centre or reach the edge.
                    Repeater {
                        model: root._diagramRings
                        delegate: Item {
                            anchors.fill:   parent
                            property real _r: diagram._R * modelData / Math.max(1, root._displayRange)
                            property real _f: _r / diagram._R
                            opacity:        Math.max(0, Math.min(1, (_f - 0.1) / 0.1, (0.97 - _f) / 0.07))
                            visible:        opacity > 0.01

                            Rectangle {
                                anchors.centerIn:   parent
                                width:              parent._r * 2
                                height:             width
                                radius:             width / 2
                                color:              "transparent"
                                border.width:       1
                                border.color:       Qt.rgba(1, 1, 1, 0.14)
                            }
                            // Label on the front-right diagonal, the least used position
                            QGCLabel {
                                x:              parent.width / 2 + parent._r * 0.707 + 1
                                y:              parent.height / 2 - parent._r * 0.707 - height + 1
                                text:           modelData
                                color:          Qt.rgba(1, 1, 1, 0.45)
                                font.pointSize: ScreenTools.smallFontPointSize * 0.85
                            }
                        }
                    }

                    // Edge of the scale
                    Rectangle {
                        anchors.centerIn:   parent
                        width:              diagram._R * 2
                        height:             width
                        radius:             width / 2
                        color:              "transparent"
                        border.width:       1
                        border.color:       Qt.rgba(1, 1, 1, 0.3)
                    }
                    QGCLabel {
                        anchors.horizontalCenter:   parent.horizontalCenter
                        anchors.top:                parent.top
                        text:                       root._headingSource === 0 ? qsTr("North") : qsTr("Front")
                        color:                      Qt.rgba(1, 1, 1, 0.55)
                        font.pointSize:             ScreenTools.smallFontPointSize
                    }
                    // FOLL_DIST_MAX limit (horizontal, at the set height), when it falls inside the view
                    Rectangle {
                        property real _r: diagram._R * root._distanceMax / Math.max(1, root._displayRange)
                        anchors.centerIn:   parent
                        width:              _r * 2
                        height:             width
                        radius:             width / 2
                        visible:            root._paramsOk && root._distanceMax > 0 && _r < diagram._R
                        color:              "transparent"
                        border.width:       1
                        border.color:       Qt.rgba(1, 0.81, 0.24, 0.6)
                    }
                    // Scale: distance at the edge of the circle. In the corner, outside the circle,
                    // so it never sits under a dot (behind = bottom of the circle is the usual spot)
                    // Briefly highlighted when the scale changes, as an extra zoom cue
                    QGCLabel {
                        id:                         scaleLabel
                        anchors.right:              parent.right
                        anchors.bottom:             parent.bottom
                        text:                       root._diagramRange + " m"
                        color:                      _flash ? root._accent : Qt.rgba(1, 1, 1, 0.55)
                        font.pointSize:             ScreenTools.smallFontPointSize
                        font.bold:                  _flash

                        property bool _flash: false
                        Behavior on color { ColorAnimation { duration: 300 } }

                        Timer {
                            id:             scaleFlashTimer
                            interval:       1200
                            onTriggered:    scaleLabel._flash = false
                        }
                        Connections {
                            target:                 root
                            on_DiagramRangeChanged: { scaleLabel._flash = true; scaleFlashTimer.restart() }
                        }
                    }
                    // You (the target): a person, in the centre
                    Item {
                        anchors.centerIn:   parent
                        width:              _unit * 0.9
                        height:             _unit * 1.25
                        Rectangle {
                            anchors.horizontalCenter:   parent.horizontalCenter
                            y:                          0
                            width:                      parent.width * 0.5
                            height:                     width
                            radius:                     width / 2
                            color:                      "white"
                        }
                        Rectangle {
                            anchors.bottom:             parent.bottom
                            width:                      parent.width
                            height:                     parent.height * 0.5
                            radius:                     width * 0.45
                            color:                      "white"
                            // Square bottom of the body
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.height * 0.4; color: parent.color }
                        }
                    }
                    Item {
                        id:             vehicleHolder
                        anchors.fill:   parent
                        visible:        !root._maintain && root._paramsOk

                        // Drawn to the diagram scale (_displayRange at the edge)
                        property real _r: diagram._R * Math.min(1, root._shownDistance / Math.max(1, root._displayRange))

                        transform: Rotation {
                            id:         vehicleRotation
                            origin.x:   vehicleHolder.width / 2
                            origin.y:   vehicleHolder.height / 2
                            angle:      root._angle
                            Behavior on angle { RotationAnimation { duration: 150; direction: RotationAnimation.Shortest } }
                        }

                        Rectangle {
                            x:          vehicleHolder.width / 2 - width / 2
                            y:          vehicleHolder.height / 2 - vehicleHolder._r
                            width:      2
                            height:     vehicleHolder._r
                            color:      Qt.rgba(1, 1, 1, 0.5)
                        }
                        // The drone: the vehicle arrow of the map. It points at you when the drone is set
                        // to point at the target (FOLL_YAW_BEHAVE 1), otherwise up (the way you face)
                        QGCColoredImage {
                            width:              _unit * 1.3
                            height:             width
                            x:                  vehicleHolder.width / 2 - width / 2
                            y:                  vehicleHolder.height / 2 - vehicleHolder._r - height / 2
                            source:             "/qmlimages/vehicleArrowSentinela.svg"
                            sourceSize.height:  height
                            fillMode:           Image.PreserveAspectFit
                            mipmap:             true
                            color:              root._accent
                            // Undo the holder's rotation, so the arrow keeps pointing up
                            transform: Rotation { origin.x: _unit * 0.65; origin.y: _unit * 0.65; angle: root._facesTarget ? 180 : -vehicleRotation.angle }
                        }
                    }

                    // Where the vehicle is: a white outline arrow pointing the way the drone really faces,
                    // drawn at the edge when beyond the circle (the set position is the lime arrow)
                    Item {
                        id:             actualHolder
                        anchors.fill:   parent
                        visible:        root._actualValid

                        property real _r: diagram._R * Math.min(1, root._shownActualDistance / Math.max(1, root._displayRange))

                        transform: Rotation {
                            id:         actualRotation
                            origin.x:   actualHolder.width / 2
                            origin.y:   actualHolder.height / 2
                            angle:      root._actualAngle
                            Behavior on angle { RotationAnimation { duration: 250; direction: RotationAnimation.Shortest } }
                        }

                        Canvas {
                            id:             actualArrow
                            width:          _unit * 1.3
                            height:         width
                            x:              actualHolder.width / 2 - width / 2
                            y:              actualHolder.height / 2 - actualHolder._r - height / 2
                            // Undo the holder's rotation, then turn to the drone's heading
                            transform: Rotation {
                                origin.x:   actualArrow.width / 2
                                origin.y:   actualArrow.height / 2
                                angle:      root._actualHeadingRel - actualRotation.angle
                            }
                            onWidthChanged: requestPaint()
                            // Same shape as the vehicle arrow of the map (vehicleArrowSentinela.svg, 40 x 40)
                            onPaint: {
                                var c = getContext("2d")
                                var k = width / 40
                                c.reset()
                                c.lineJoin = "round"
                                c.beginPath()
                                c.moveTo(20 * k, 4 * k)
                                c.lineTo(33 * k, 34 * k)
                                c.lineTo(20 * k, 26.5 * k)
                                c.lineTo(7 * k, 34 * k)
                                c.closePath()
                                c.fillStyle = Qt.rgba(1, 1, 1, 0.15)
                                c.fill()
                                c.lineWidth = Math.max(1.5, 2.5 * k)
                                c.strokeStyle = "white"
                                c.stroke()
                            }
                        }
                    }
                }

                // Height bar: set height (yellow dot), actual height (white ring) and the height
                // limit at the set distance (amber line). Heights are above home: see the note below.
                Item {
                    id:         heightBar
                    visible:    !root._rover
                    width:      _unit * 2.2
                    height:     diagram.height

                    readonly property real _top:    _unit * 0.6
                    readonly property real _bottom: height - _unit * 1.9      // room for "above home" under it
                    readonly property real _trackX: width * 0.68
                    function _y(h) {
                        return _bottom - (_bottom - _top) * Math.max(0, Math.min(1, h / Math.max(1, root._displayHeightRange)))
                    }

                    // Track, 0 (home) at the bottom
                    Rectangle {
                        x:          heightBar._trackX - width / 2
                        y:          heightBar._top
                        width:      3
                        height:     heightBar._bottom - heightBar._top
                        radius:     width / 2
                        color:      Qt.rgba(1, 1, 1, 0.18)
                    }
                    // Ticks with labels at fixed heights; they move as the scale changes
                    Repeater {
                        model: [ 10, 20, 50, 100, 200, 500 ]
                        delegate: Item {
                            property real _f: modelData / Math.max(1, root._displayHeightRange)
                            visible:    opacity > 0.01
                            opacity:    Math.max(0, Math.min(1, (_f - 0.12) / 0.1, (0.97 - _f) / 0.07))
                            x:          0
                            y:          heightBar._y(modelData)
                            width:      heightBar.width
                            height:     1

                            Rectangle {
                                x:      heightBar._trackX - _unit * 0.3
                                width:  _unit * 0.6
                                height: 1
                                color:  Qt.rgba(1, 1, 1, 0.3)
                            }
                            QGCLabel {
                                anchors.right:          parent.left
                                anchors.rightMargin:    -heightBar._trackX + _unit * 0.45
                                anchors.verticalCenter: parent.verticalCenter
                                text:                   modelData
                                color:                  Qt.rgba(1, 1, 1, 0.45)
                                font.pointSize:         ScreenTools.smallFontPointSize * 0.85
                            }
                        }
                    }
                    // Scale at the top, highlighted when it changes (like the circle's)
                    QGCLabel {
                        id:                         heightScaleLabel
                        anchors.horizontalCenter:   parent.horizontalCenter
                        y:                          0
                        text:                       root._heightRange + " m"
                        color:                      _flash ? root._accent : Qt.rgba(1, 1, 1, 0.55)
                        font.pointSize:             ScreenTools.smallFontPointSize * 0.85
                        font.bold:                  _flash
                        z:                          -1

                        property bool _flash: false
                        Behavior on color { ColorAnimation { duration: 300 } }
                        Timer { id: heightFlashTimer; interval: 1200; onTriggered: heightScaleLabel._flash = false }
                        Connections {
                            target:                 root
                            on_HeightRangeChanged:  { heightScaleLabel._flash = true; heightFlashTimer.restart() }
                        }
                    }
                    // Height limit at the set distance (FOLL_DIST_MAX and Maximum Height)
                    Rectangle {
                        visible:    root._paramsOk && root._heightMax < root._displayHeightRange
                        x:          heightBar._trackX - _unit * 0.55
                        y:          heightBar._y(root._heightMax)
                        width:      _unit * 1.1
                        height:     2
                        color:      Qt.rgba(1, 0.81, 0.24, 0.8)
                    }
                    // Set height
                    Rectangle {
                        visible:    !root._maintain && root._paramsOk
                        width:      _unit * 0.9
                        height:     width
                        radius:     width / 2
                        x:          heightBar._trackX - width / 2
                        y:          heightBar._y(root._shownHeight) - height / 2
                        color:      root._accent
                    }
                    // Actual height
                    Rectangle {
                        visible:        !!root._vehicle
                        width:          _unit * 1.0
                        height:         width
                        radius:         width / 2
                        x:              heightBar._trackX - width / 2
                        y:              heightBar._y(root._shownActualHeight) - height / 2
                        color:          Qt.rgba(1, 1, 1, 0.15)
                        border.width:   2
                        border.color:   "white"
                    }
                    // Right under the bar: what the heights are measured from
                    QGCLabel {
                        anchors.horizontalCenter:   parent.horizontalCenter
                        anchors.bottom:             parent.bottom
                        horizontalAlignment:        Text.AlignHCenter
                        text:                       qsTr("above\nhome")
                        color:                      Qt.rgba(1, 1, 1, 0.8)
                        font.bold:                  true
                        font.pointSize:             ScreenTools.smallFontPointSize * 0.85
                        lineHeight:                 0.9
                    }
                }
            }

            } // diagram box

            // Set (lime) and actual (white) position, distance and height
            Column {
                width:      parent.width
                spacing:    _unit * 0.1

                readonly property real _labelW: _unit * 3.6
                readonly property real _colW:   (width - _labelW) / 2

                Row {
                    Item { width: parent.parent._labelW; height: 1 }
                    Row {
                        width:      parent.parent._colW
                        spacing:    _unit * 0.25
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: _unit * 0.45; height: width; radius: width / 2; color: root._accent }
                        QGCLabel { text: qsTr("SET"); color: root._dim; font.bold: true; font.pointSize: ScreenTools.smallFontPointSize }
                    }
                    Row {
                        width:      parent.parent._colW
                        spacing:    _unit * 0.25
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: _unit * 0.45; height: width; radius: width / 2; color: "transparent"; border.width: 1.5; border.color: "white" }
                        QGCLabel { text: qsTr("ACTUAL"); color: root._dim; font.bold: true; font.pointSize: ScreenTools.smallFontPointSize }
                    }
                }

                Repeater {
                    model: [ "position", "distance", "height" ]

                    Row {
                        visible: modelData !== "height" || !root._rover

                        QGCLabel {
                            width:  parent.parent._labelW
                            text:   modelData === "position" ? qsTr("Position") : modelData === "distance" ? qsTr("Distance") : qsTr("Height")
                            color:  root._tealLabel
                        }
                        QGCLabel {
                            width:      parent.parent._colW
                            font.bold:  true
                            color:      root._accent
                            elide:      Text.ElideRight
                            text: {
                                if (root._maintain) {
                                    return modelData === "position" ? qsTr("Current offsets") : "—"
                                }
                                if (modelData === "position") {
                                    // the preset's name when it is one, else the angle
                                    var name = root._presetName(root._angle)
                                    return name !== "" ? name : Math.round(root._angle) + "°"
                                }
                                return Math.round(modelData === "distance" ? root._distance : root._height) + " m"
                            }
                        }
                        QGCLabel {
                            width:  parent.parent._colW
                            color:  "white"
                            elide:  Text.ElideRight
                            text: {
                                if (modelData === "height") {
                                    return root._vehicle ? Math.round(root._actualHeight) + " m" : "—"
                                }
                                if (!root._actualValid) {
                                    return modelData === "position" ? qsTr("no GCS position") : "—"
                                }
                                return modelData === "position" ? Math.round(root._actualAngle) + "°" : Math.round(root._actualDistance) + " m"
                            }
                        }
                    }
                }
            }

            // Heights are measured from home because QGC sends the home altitude as the follow
            // target altitude (APMFirmwarePlugin::_sendGCSMotionReport), not the GCS altitude
            QGCLabel {
                width:                  parent.width
                visible:                !root._rover
                wrapMode:               Text.WordWrap
                text:                   qsTr("Heights are above take-off, not above you")
                color:                  root._dim
                font.pointSize:         ScreenTools.smallFontPointSize * 0.9
            }
            QGCLabel {
                width:                      parent.width
                visible:                    root._headingNote !== ""
                text:                       root._headingNote
                color:                      root._accent
                wrapMode:                   Text.WordWrap
                font.pointSize:             ScreenTools.smallFontPointSize
            }

            // Presets as one segmented bar, the current one in lime
            Row {
                width:      parent.width
                spacing:    -1
                opacity:    root._adjustable ? 1 : 0.35
                Repeater {
                    model: [
                        { heading: 180, label: qsTr("Behind") },
                        { heading: 0,   label: qsTr("Front") },
                        { heading: 270, label: qsTr("Left") },
                        { heading: 90,  label: qsTr("Right") }
                    ]
                    delegate: Rectangle {
                        property bool _selected: root._adjustable && root._angle === modelData.heading
                        width:          (parent.width + 3) / 4
                        height:         _unit * 1.8
                        radius:         _unit * 0.25
                        color:          _selected ? root._accent : (presetMouse.pressed ? Qt.rgba(1, 1, 1, 0.15) : "#1d1f21")
                        border.width:   1
                        border.color:   Qt.rgba(1, 1, 1, 0.15)
                        QGCLabel {
                            anchors.centerIn:   parent
                            text:               modelData.label
                            color:              parent._selected ? "#111111" : "white"
                            font.bold:          true
                        }
                        MouseArea {
                            id:             presetMouse
                            anchors.fill:   parent
                            onClicked:      root.setAngle(modelData.heading)
                        }
                    }
                }
            }
            Rectangle {
                width:          parent.width
                height:         blockedLabel.implicitHeight + _unit * 0.5
                visible:        !root._adjustable
                radius:         _unit * 0.3
                color:          Qt.rgba(1, 0.62, 0.26, 0.12)
                border.color:   root._orange
                border.width:   1
                QGCLabel {
                    id:                     blockedLabel
                    x:                      _unit * 0.4
                    width:                  parent.width - x * 2
                    anchors.verticalCenter: parent.verticalCenter
                    text:                   root._blocked
                    color:                  root._orange
                    font.bold:              true
                    wrapMode:               Text.WordWrap
                    font.pointSize:         ScreenTools.smallFontPointSize
                }
            }
        }
    }

    // ------------------------------------------------------------------
    // Bubble beside the rail: the offsets after each tap, or why a tap did nothing
    property bool   _bubbleWarn:    false
    property string _bubbleWarning: ""

    function _showBubble(warning) {
        _bubbleWarn    = warning !== ""
        _bubbleWarning = warning
        bubble.shown   = true
        bubbleTimer.interval = _bubbleWarn ? 4000 : 2500
        bubbleTimer.restart()
    }

    Rectangle {
        id:         bubble
        x:          rail.x + rail.width + _unit * 0.5
        y:          Math.min(flyout.visible ? flyout.y + flyout.height + _unit * 0.4 : rail.y + (rail.height - height) / 2,
                             root.height - root.bottomInset - height)
        width:      bubbleLabel.width + _unit * 0.8
        height:     bubbleLabel.height + _unit * 0.4
        radius:     Math.min(height / 2, _unit * 0.6)
        color:          root._panel
        border.color:   root._bubbleWarn ? root._orange : "transparent"
        border.width:   root._bubbleWarn ? 1.5 : 0
        opacity:    shown && !root.railCollapsed && (root._bubbleWarn || !flyout.visible) ? 1 : 0
        visible:    opacity > 0
        Behavior on opacity { NumberAnimation { duration: 150 } }

        property bool shown: false

        QGCLabel {
            id:                 bubbleLabel
            anchors.centerIn:   parent
            width:              Math.min(implicitWidth, _unit * 14)
            wrapMode:           Text.WordWrap
            text:               root._bubbleWarn ? "! " + root._bubbleWarning : root._readout
            color:              root._bubbleWarn ? root._orange : "white"
            font.bold:          true
        }

        Timer {
            id:             bubbleTimer
            interval:       2500
            onTriggered:    bubble.shown = false
        }
    }
}
