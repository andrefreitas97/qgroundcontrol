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
    readonly property color _okGreen:   "#34c759"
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

    // FollowMe.HeadingSource: 0 none (front = north), 1 moving, 2 stopped (last direction held)
    readonly property int  _headingSource:  _followMe ? _followMe.headingSource : 0

    readonly property string _actualReadout: !_actualValid ? qsTr("Actual: no GCS position")
                                                           : qsTr("Actual ") + Math.round(_actualAngle) + "\u00B0 \u00B7 " + Math.round(_actualDistance) + " m"
                                                             + (_rover ? "" : " \u00B7 " + Math.round(_actualHeight) + " m")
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
        // centred in the space between the top and bottom insets
        y:          root.topInset + Math.max(0, (root.height - root.topInset - root.bottomInset - height) / 2)
        width:      railColumn.width + _unit * 0.6
        height:     railColumn.height + _unit * 0.8
        radius:     Math.min(width, height) / 2
        color:      root._surface
        opacity:    root.railCollapsed ? 0 : 1
        visible:    opacity > 0
        Behavior on opacity { NumberAnimation { duration: 180 } }

        // Presses between the buttons stop here instead of reaching the map
        MouseArea { anchors.fill: parent; z: -1 }

        // Sees every press on the rail (keeps it open) and lets it through to the buttons
        MouseArea {
            anchors.fill:   parent
            z:              10
            onPressed:      { root._railTouched(); mouse.accepted = false }
        }

        Column {
            id:                 railColumn
            anchors.centerIn:   parent
            spacing:            root._spacing

            SiYiRailButton {
                anchors.horizontalCenter: parent.horizontalCenter
                diameter:   root._btnD
                iconSource: "/res/follow_position.svg"
                checked:    flyout.visible
                accent:     root._accent
                onClicked:  flyout.visible = !flyout.visible
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width:  root._btnD * 1.6
                height: 1
                color:  Qt.rgba(1, 1, 1, 0.2)
            }

            Grid {
                anchors.horizontalCenter: parent.horizontalCenter
                columns:        2
                rowSpacing:     root._spacing
                columnSpacing:  root._spacing

                SiYiRailButton {
                    diameter:   root._btnD
                    iconSource: "/res/follow_orbit_ccw.svg"
                    opacity:    root._adjustable ? 1 : 0.35
                    onClicked:  root.stepAngle(-FollowMath.angleStep)
                }
                SiYiRailButton {
                    diameter:   root._btnD
                    iconSource: "/res/follow_orbit_cw.svg"
                    opacity:    root._adjustable ? 1 : 0.35
                    onClicked:  root.stepAngle(FollowMath.angleStep)
                }
                SiYiRailButton {
                    diameter:   root._btnD
                    iconSource: "/res/follow_closer.svg"
                    opacity:    root._adjustable ? 1 : 0.35
                    onClicked:  root.stepDistance(-FollowMath.distanceStep)
                }
                SiYiRailButton {
                    diameter:   root._btnD
                    iconSource: "/res/follow_farther.svg"
                    opacity:    root._adjustable ? 1 : 0.35
                    onClicked:  root.stepDistance(FollowMath.distanceStep)
                }
                SiYiRailButton {
                    visible:    !root._rover
                    diameter:   root._btnD
                    iconSource: "/InstrumentValueIcons/arrow-thick-up.svg"
                    iconScale:  0.42
                    opacity:    root._adjustable ? 1 : 0.35
                    onClicked:  root.stepHeight(FollowMath.heightStep)
                }
                SiYiRailButton {
                    visible:    !root._rover
                    diameter:   root._btnD
                    iconSource: "/InstrumentValueIcons/arrow-thick-down.svg"
                    iconScale:  0.42
                    opacity:    root._adjustable ? 1 : 0.35
                    onClicked:  root.stepHeight(-FollowMath.heightStep)
                }
            }
        }
    }

    // Collapsed rail: a small tab at the edge (green dot: Follow is active)
    Rectangle {
        id:         railTab
        x:          root.leftInset
        y:          rail.y + (rail.height - height) / 2
        width:      _unit * 1.5
        height:     _unit * 3.4
        radius:     width / 2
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
        height:     flyoutColumn.height + _unit
        radius:     _unit * 0.6
        color:      root._surface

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
            anchors.centerIn:   parent
            width:              _unit * 11
            spacing:            _unit * 0.4

            Item {
                width:  parent.width
                height: titleLabel.height

                QGCLabel {
                    id:         titleLabel
                    text:       qsTr("Follow position")
                    color:      "white"
                    font.bold:  true
                }
                QGCLabel {
                    anchors.right:  parent.right
                    visible:        root._adjustable
                    text:           root._sending ? qsTr("Sending") : qsTr("Applied")
                    color:          root._sending ? root._accent : root._okGreen
                    font.pointSize: ScreenTools.smallFontPointSize
                }
            }

            // Top view (circle) and height (bar) side by side
            Row {
                anchors.horizontalCenter:   parent.horizontalCenter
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
                    Image {
                        anchors.centerIn:   parent
                        source:             "/res/QGCLogoArrow"
                        mipmap:             true
                        fillMode:           Image.PreserveAspectFit
                        height:             _unit * 1.4
                        sourceSize.height:  height
                    }
                    Item {
                        id:             vehicleHolder
                        anchors.fill:   parent
                        visible:        !root._maintain && root._paramsOk

                        // Drawn to the diagram scale (_displayRange at the edge)
                        property real _r: diagram._R * Math.min(1, root._shownDistance / Math.max(1, root._displayRange))

                        transform: Rotation {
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
                        Rectangle {
                            width:      _unit * 0.9
                            height:     width
                            radius:     width / 2
                            x:          vehicleHolder.width / 2 - width / 2
                            y:          vehicleHolder.height / 2 - vehicleHolder._r - height / 2
                            color:      root._accent
                        }
                    }

                    // Where the vehicle is: white ring, drawn at the edge when beyond the circle
                    Item {
                        id:             actualHolder
                        anchors.fill:   parent
                        visible:        root._actualValid

                        property real _r: diagram._R * Math.min(1, root._shownActualDistance / Math.max(1, root._displayRange))

                        transform: Rotation {
                            origin.x:   actualHolder.width / 2
                            origin.y:   actualHolder.height / 2
                            angle:      root._actualAngle
                            Behavior on angle { RotationAnimation { duration: 250; direction: RotationAnimation.Shortest } }
                        }

                        Rectangle {
                            width:          _unit * 1.0
                            height:         width
                            radius:         width / 2
                            x:              actualHolder.width / 2 - width / 2
                            y:              actualHolder.height / 2 - actualHolder._r - height / 2
                            color:          Qt.rgba(1, 1, 1, 0.15)
                            border.width:   2
                            border.color:   "white"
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

            // Heights are measured from home because QGC sends the home altitude as the follow
            // target altitude (APMFirmwarePlugin::_sendGCSMotionReport), not the GCS altitude
            QGCLabel {
                width:                  parent.width
                visible:                !root._rover
                horizontalAlignment:    Text.AlignHCenter
                wrapMode:               Text.WordWrap
                text:                   qsTr("Heights are above take-off, not above you")
                color:                  Qt.rgba(1, 1, 1, 0.6)
                font.pointSize:         ScreenTools.smallFontPointSize * 0.9
            }

            // Legend
            Row {
                anchors.horizontalCenter:   parent.horizontalCenter
                spacing:                    _unit * 0.4
                Rectangle { width: _unit * 0.6; height: width; radius: width / 2; color: root._accent; anchors.verticalCenter: parent.verticalCenter }
                QGCLabel { text: qsTr("Set"); color: "white"; font.pointSize: ScreenTools.smallFontPointSize }
                Item { width: _unit * 0.4; height: 1 }
                Rectangle { width: _unit * 0.6; height: width; radius: width / 2; color: "transparent"; border.width: 2; border.color: "white"; anchors.verticalCenter: parent.verticalCenter }
                QGCLabel { text: qsTr("Actual"); color: "white"; font.pointSize: ScreenTools.smallFontPointSize }
            }

            QGCLabel {
                anchors.horizontalCenter:   parent.horizontalCenter
                text:                       root._readout
                color:                      "white"
                font.bold:                  true
            }

            QGCLabel {
                anchors.horizontalCenter:   parent.horizontalCenter
                text:                       root._actualReadout
                color:                      Qt.rgba(1, 1, 1, 0.75)
                font.pointSize:             ScreenTools.smallFontPointSize
            }

            QGCLabel {
                width:                      parent.width
                visible:                    root._headingNote !== ""
                horizontalAlignment:        Text.AlignHCenter
                text:                       root._headingNote
                color:                      root._accent
                wrapMode:                   Text.WordWrap
                font.pointSize:             ScreenTools.smallFontPointSize
            }

            Grid {
                anchors.horizontalCenter:   parent.horizontalCenter
                columns:                    2
                spacing:                    _unit * 0.3

                Repeater {
                    model: [
                        { heading: 180, label: qsTr("Behind") },
                        { heading: 0,   label: qsTr("In front") },
                        { heading: 270, label: qsTr("Left") },
                        { heading: 90,  label: qsTr("Right") }
                    ]
                    delegate: Rectangle {
                        property bool _selected: root._adjustable && root._angle === modelData.heading

                        width:          _unit * 5.35
                        height:         _unit * 1.8
                        radius:         _unit * 0.4
                        opacity:        root._adjustable ? 1 : 0.35
                        color:          _selected ? Qt.rgba(0.76, 0.91, 0.42, 0.25)
                                                  : (presetMouse.pressed ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(1, 1, 1, 0.06))
                        border.width:   _selected ? 1 : 0
                        border.color:   root._accent

                        QGCLabel {
                            anchors.centerIn:   parent
                            text:               modelData.label
                            color:              parent._selected ? root._accent : "white"
                        }
                        MouseArea {
                            id:             presetMouse
                            anchors.fill:   parent
                            onClicked:      root.setAngle(modelData.heading)
                        }
                    }
                }
            }

            QGCLabel {
                width:      parent.width
                visible:    !root._adjustable
                text:       root._blocked
                color:      root._accent
                wrapMode:   Text.WordWrap
                font.pointSize: ScreenTools.smallFontPointSize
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
        color:      root._bubbleWarn ? root._warnFill : root._surface
        opacity:    shown && !root.railCollapsed && (root._bubbleWarn || !flyout.visible) ? 1 : 0
        visible:    opacity > 0
        Behavior on opacity { NumberAnimation { duration: 150 } }

        property bool shown: false

        QGCLabel {
            id:                 bubbleLabel
            anchors.centerIn:   parent
            width:              Math.min(implicitWidth, _unit * 14)
            wrapMode:           Text.WordWrap
            text:               root._bubbleWarn ? root._bubbleWarning : root._readout
            color:              "white"
            font.bold:          !root._bubbleWarn
        }

        Timer {
            id:             bubbleTimer
            interval:       2500
            onTriggered:    bubble.shown = false
        }
    }
}
