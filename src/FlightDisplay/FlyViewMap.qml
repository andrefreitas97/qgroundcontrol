/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick                      2.11
import QtQuick.Controls             2.4
import QtLocation                   5.3
import QtPositioning                5.3
import QtQuick.Dialogs              1.2
import QtQuick.Layouts              1.11

import QGroundControl               1.0
import QGroundControl.Controllers   1.0
import QGroundControl.Controls      1.0
import QGroundControl.FlightDisplay 1.0
import QGroundControl.FlightMap     1.0
import QGroundControl.Palette       1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Vehicle       1.0

FlightMap {
    id:                         _root
    allowGCSLocationCenter:     true
    allowVehicleLocationCenter: !_keepVehicleCentered
    planView:                   false
    zoomLevel:                  QGroundControl.flightMapZoom
    center:                     QGroundControl.flightMapPosition

    property Item pipState: _pipState
    QGCPipState {
        id:         _pipState
        pipOverlay: _pipOverlay
        isDark:     _isFullWindowItemDark
    }

    property var    rightPanelWidth
    property var    planMasterController
    property bool   pipMode:                    false   // true: map is shown in a small pip mode
    property var    toolInsets                          // Insets for the center viewport area
    property real   topOverlap:     0                   // Map top under the toolbar (insets are relative to the widget layer below it)

    property var    _activeVehicle:             QGroundControl.multiVehicleManager.activeVehicle
    property var    _planMasterController:      planMasterController
    property var    _geoFenceController:        planMasterController.geoFenceController
    property var    _rallyPointController:      planMasterController.rallyPointController
    property var    _activeVehicleCoordinate:   _activeVehicle ? _activeVehicle.coordinate : QtPositioning.coordinate()
    property real   _toolButtonTopMargin:       parent.height - mainWindow.height + (ScreenTools.defaultFontPixelHeight / 2)
    property real   _toolsMargin:               ScreenTools.defaultFontPixelWidth * 0.75
    property var    _flyViewSettings:           QGroundControl.settingsManager.flyViewSettings
    property bool   _keepMapCenteredOnVehicle:  _flyViewSettings.keepMapCenteredOnVehicle.rawValue

    property bool   _disableVehicleTracking:    false
    property bool   _keepVehicleCentered:       pipMode ? true : false
    property bool   _saveZoomLevelSetting:      true

    function _adjustMapZoomForPipMode() {
        _saveZoomLevelSetting = false
        if (pipMode) {
            if (QGroundControl.flightMapZoom > 3) {
                zoomLevel = QGroundControl.flightMapZoom - 3
            }
        } else {
            zoomLevel = QGroundControl.flightMapZoom
        }
        _saveZoomLevelSetting = true
    }

    onPipModeChanged: _adjustMapZoomForPipMode()

    onVisibleChanged: {
        if (visible) {
            // Synchronize center position with Plan View
            center = QGroundControl.flightMapPosition
        }
    }

    onZoomLevelChanged: {
        if (_saveZoomLevelSetting) {
            QGroundControl.flightMapZoom = zoomLevel
        }
    }
    onCenterChanged: {
        QGroundControl.flightMapPosition = center
    }

    // We track whether the user has panned or not to correctly handle automatic map positioning
    Connections {
        target: gesture

        function onPanStarted() {       _disableVehicleTracking = true }
        function onFlickStarted() {     _disableVehicleTracking = true }
        function onPanFinished() {      panRecenterTimer.restart() }
        function onFlickFinished() {    panRecenterTimer.restart() }
    }

    function pointInRect(point, rect) {
        return point.x > rect.x &&
                point.x < rect.x + rect.width &&
                point.y > rect.y &&
                point.y < rect.y + rect.height;
    }

    property real _animatedLatitudeStart
    property real _animatedLatitudeStop
    property real _animatedLongitudeStart
    property real _animatedLongitudeStop
    property real animatedLatitude
    property real animatedLongitude

    onAnimatedLatitudeChanged: _root.center = QtPositioning.coordinate(animatedLatitude, animatedLongitude)
    onAnimatedLongitudeChanged: _root.center = QtPositioning.coordinate(animatedLatitude, animatedLongitude)

    NumberAnimation on animatedLatitude { id: animateLat; from: _animatedLatitudeStart; to: _animatedLatitudeStop; duration: 1000 }
    NumberAnimation on animatedLongitude { id: animateLong; from: _animatedLongitudeStart; to: _animatedLongitudeStop; duration: 1000 }

    function animatedMapRecenter(fromCoord, toCoord) {
        _animatedLatitudeStart = fromCoord.latitude
        _animatedLongitudeStart = fromCoord.longitude
        _animatedLatitudeStop = toCoord.latitude
        _animatedLongitudeStop = toCoord.longitude
        animateLat.start()
        animateLong.start()
    }

    // returns the rectangle formed by the four center insets
    // used for checking if vehicle is under ui, and as a target for recentering the view
    function _insetCenterRect() {
        return Qt.rect(toolInsets.leftEdgeCenterInset,
                       topOverlap + toolInsets.topEdgeCenterInset,
                       _root.width - toolInsets.leftEdgeCenterInset - toolInsets.rightEdgeCenterInset,
                       _root.height - topOverlap - toolInsets.topEdgeCenterInset - toolInsets.bottomEdgeCenterInset)
    }

    // returns the four rectangles formed by the 8 corner insets
    // used for detecting if the vehicle has flown under the instrument panel, virtual joystick etc
    function _insetCornerRects() {
        var rects = {
        "topleft":      Qt.rect(0,0,
                               toolInsets.leftEdgeTopInset,
                               topOverlap + toolInsets.topEdgeLeftInset),
        "topright":     Qt.rect(_root.width-toolInsets.rightEdgeTopInset,0,
                               toolInsets.rightEdgeTopInset,
                               topOverlap + toolInsets.topEdgeRightInset),
        "bottomleft":   Qt.rect(0,_root.height-toolInsets.bottomEdgeLeftInset,
                               toolInsets.leftEdgeBottomInset,
                               toolInsets.bottomEdgeLeftInset),
        "bottomright":  Qt.rect(_root.width-toolInsets.rightEdgeBottomInset,_root.height-toolInsets.bottomEdgeRightInset,
                               toolInsets.rightEdgeBottomInset,
                               toolInsets.bottomEdgeRightInset)}
        return rects
    }

    function recenterNeeded() {
        var vehiclePoint = _root.fromCoordinate(_activeVehicleCoordinate, false /* clipToViewport */)
        var centerRect = _insetCenterRect()
        //return !pointInRect(vehiclePoint,insetRect)

        // If we are outside the center inset rectangle, recenter
        if(!pointInRect(vehiclePoint, centerRect)){
            return true
        }

        // if we are inside the center inset rectangle
        // then additionally check if we are underneath one of the corner inset rectangles
        var cornerRects = _insetCornerRects()
        if(pointInRect(vehiclePoint, cornerRects["topleft"])){
            return true
        } else if(pointInRect(vehiclePoint, cornerRects["topright"])){
            return true
        } else if(pointInRect(vehiclePoint, cornerRects["bottomleft"])){
            return true
        } else if(pointInRect(vehiclePoint, cornerRects["bottomright"])){
            return true
        }

        // if we are inside the center inset rectangle, and not under any corner elements
        return false
    }

    function updateMapToVehiclePosition() {
        if (animateLat.running || animateLong.running) {
            return
        }
        // We let FlightMap handle first vehicle position
        if (!_keepMapCenteredOnVehicle && firstVehiclePositionReceived && _activeVehicleCoordinate.isValid && !_disableVehicleTracking) {
            if (_keepVehicleCentered) {
                _root.center = _activeVehicleCoordinate
            } else {
                if (firstVehiclePositionReceived && recenterNeeded()) {
                    // Move the map such that the vehicle is centered within the inset area
                    var vehiclePoint = _root.fromCoordinate(_activeVehicleCoordinate, false /* clipToViewport */)
                    var centerInsetRect = _insetCenterRect()
                    var centerInsetPoint = Qt.point(centerInsetRect.x + centerInsetRect.width / 2, centerInsetRect.y + centerInsetRect.height / 2)
                    var centerOffset = Qt.point((_root.width / 2) - centerInsetPoint.x, (_root.height / 2) - centerInsetPoint.y)
                    var vehicleOffsetPoint = Qt.point(vehiclePoint.x + centerOffset.x, vehiclePoint.y + centerOffset.y)
                    var vehicleOffsetCoord = _root.toCoordinate(vehicleOffsetPoint, false /* clipToViewport */)
                    animatedMapRecenter(_root.center, vehicleOffsetCoord)
                }
            }
        }
    }

    on_ActiveVehicleCoordinateChanged: {
        if (_keepMapCenteredOnVehicle && _activeVehicleCoordinate.isValid && !_disableVehicleTracking) {
            _root.center = _activeVehicleCoordinate
        }
    }

    Timer {
        id:         panRecenterTimer
        interval:   10000
        running:    false
        onTriggered: {
            _disableVehicleTracking = false
            updateMapToVehiclePosition()
        }
    }

    Timer {
        interval:       500
        running:        true
        repeat:         true
        onTriggered:    updateMapToVehiclePosition()
    }

    QGCMapPalette { id: mapPal; lightColors: isSatelliteMap }

    Connections {
        target:                 _missionController
        ignoreUnknownSignals:   true
        function onNewItemsFromVehicle() {
            var visualItems = _missionController.visualItems
            if (visualItems && visualItems.count !== 1) {
                mapFitFunctions.fitMapViewportToMissionItems()
                firstVehiclePositionReceived = true
            }
        }
    }

    MapFitFunctions {
        id:                         mapFitFunctions // The name for this id cannot be changed without breaking references outside of this code. Beware!
        map:                        _root
        usePlannedHomePosition:     false
        planMasterController:       _planMasterController
    }

    ObstacleDistanceOverlayMap {
        id: obstacleDistance
        showText: !pipMode
    }

    // ---- Flight trail ----
    // Lime (the selection colour) on a dark casing, so it reads on satellite imagery; red read as a
    // warning. The whole trail is drawn faded and the most recent part at full strength, so the
    // latest track stands out from where the drone was earlier.
    readonly property int   _recentTrailPoints: 80                         // trajectory points are ~2 m apart
    readonly property color _trailColor:        "#c2e76b"

    MapPolyline {
        id:         trajectoryCasing
        line.width: 7
        line.color: Qt.rgba(0, 0, 0, 0.45)
        z:          QGroundControl.zOrderTrajectoryLines
        visible:    !pipMode
    }
    MapPolyline {
        id:         trajectoryPolyline
        line.width: 4
        line.color: Qt.rgba(_trailColor.r, _trailColor.g, _trailColor.b, 0.45)
        z:          QGroundControl.zOrderTrajectoryLines + 0.1
        visible:    !pipMode
    }
    MapPolyline {
        id:         trajectoryRecent
        line.width: 4
        line.color: _trailColor
        z:          QGroundControl.zOrderTrajectoryLines + 0.2
        visible:    !pipMode
    }

    function _setTrail(points) {
        trajectoryCasing.path   = points
        trajectoryPolyline.path = points
        trajectoryRecent.path   = points.slice(Math.max(0, points.length - _recentTrailPoints))
    }

    Connections {
        target:                 QGroundControl.multiVehicleManager
        function onActiveVehicleChanged(activeVehicle) {
            _setTrail(_activeVehicle ? _activeVehicle.trajectoryPoints.list() : [])
        }
    }

    Connections {
        target:                 _activeVehicle ? _activeVehicle.trajectoryPoints : null
        onPointAdded: {
            trajectoryCasing.addCoordinate(coordinate)
            trajectoryPolyline.addCoordinate(coordinate)
            trajectoryRecent.addCoordinate(coordinate)
            while (trajectoryRecent.pathLength() > _recentTrailPoints) {
                trajectoryRecent.removeCoordinate(0)
            }
        }
        onUpdateLastPoint: {
            trajectoryCasing.replaceCoordinate(trajectoryCasing.pathLength() - 1, coordinate)
            trajectoryPolyline.replaceCoordinate(trajectoryPolyline.pathLength() - 1, coordinate)
            trajectoryRecent.replaceCoordinate(trajectoryRecent.pathLength() - 1, coordinate)
        }
        onPointsCleared:        _setTrail([])
    }

    // ---- Home: orange "H" (as on the instrument) and a line to the drone with the distance ----
    // Replaces the plan's "L" launch marker in the fly view (hidden in PlanMapItems).
    readonly property color _homeColor:     "#ff9f43"
    readonly property real  _homeDisc:      pipMode ? ScreenTools.defaultFontPixelHeight * 0.9 : ScreenTools.defaultFontPixelHeight * 1.5
    property var    _homeCoord:     _activeVehicle && _activeVehicle.homePosition.isValid ? _activeVehicle.homePosition : QtPositioning.coordinate()
    property var    _vehCoord:      _activeVehicle ? _activeVehicle.coordinate : QtPositioning.coordinate()
    property real   _homeDistM:     _homeCoord.isValid && _vehCoord.isValid ? _homeCoord.distanceTo(_vehCoord) : 0
    property bool   _homeLineShown: !pipMode && _homeDistM > 5
    property string _homeDistText: {
        if (!_activeVehicle) {
            return ""
        }
        var d = _activeVehicle.distanceToHome.value
        var u = _activeVehicle.distanceToHome.units
        if (isNaN(d)) {
            return ""
        }
        return (u === "m" && d >= 1000) ? (d / 1000).toFixed(1) + " km" : Math.round(d) + " " + u
    }

    // Line from home to the drone: solid orange at 60%, thinner-looking than the trail so it reads as a
    // direction, not a path flown. The H marker and the drone icon are drawn over its ends.
    MapPolyline {
        id:         homeLine
        visible:    _homeLineShown
        line.width: Math.max(2, Math.round(ScreenTools.defaultFontPixelHeight * 0.12))
        line.color: Qt.rgba(_homeColor.r, _homeColor.g, _homeColor.b, 0.6)
        path:       _homeLineShown ? [ _homeCoord, _vehCoord ] : []
        z:          QGroundControl.zOrderTrajectoryLines + 1
    }

    // Distance, half way along the line
    MapQuickItem {
        visible:        _homeLineShown && _homeDistM > 20 && _homeDistText !== ""
        coordinate:     _homeCoord.isValid && _vehCoord.isValid ? _homeCoord.atDistanceAndAzimuth(_homeDistM / 2, _homeCoord.azimuthTo(_vehCoord)) : QtPositioning.coordinate()
        anchorPoint.x:  sourceItem.width / 2
        anchorPoint.y:  sourceItem.height / 2
        z:              QGroundControl.zOrderTrajectoryLines + 2

        sourceItem: Rectangle {
            width:  homeDistRow.width + ScreenTools.defaultFontPixelWidth * 1.4
            height: homeDistRow.height + ScreenTools.defaultFontPixelHeight * 0.25
            radius: height / 2
            color:  Qt.rgba(0.05, 0.06, 0.07, 0.62)     // fly view panel colour

            Row {
                id:                 homeDistRow
                anchors.centerIn:   parent
                spacing:            ScreenTools.defaultFontPixelWidth * 0.4
                QGCColoredImage {
                    anchors.verticalCenter: parent.verticalCenter
                    width:                  homeDistLabel.height * 0.8
                    height:                 width
                    sourceSize.height:      height
                    source:                 "/res/rtl.svg"
                    color:                  _homeColor
                    fillMode:               Image.PreserveAspectFit
                    mipmap:                 true
                }
                QGCLabel {
                    id:                     homeDistLabel
                    text:                   _homeDistText
                    color:                  _homeColor
                    font.bold:              true
                    font.pointSize:         ScreenTools.smallFontPointSize
                }
            }
        }
    }

    // ---- Wind: blue arrow on the drone's upwind side, pointing at it, with the speed ----
    // Same data and blue as the instrument's wind marker (WIND from the drone). Longer in stronger wind,
    // hidden below 0.5 m/s and on the small map in the corner.
    readonly property real  _windFrom:      _activeVehicle ? _activeVehicle.wind.direction.rawValue : NaN     // where it comes FROM, deg
    readonly property real  _windSpeedMs:   _activeVehicle ? _activeVehicle.wind.speed.rawValue : NaN         // m/s
    readonly property bool  _windShown:     !pipMode && _vehCoord.isValid && !isNaN(_windFrom) && !isNaN(_windSpeedMs) && _windSpeedMs >= 0.5
    readonly property color _windColor:     "#2fb3ff"

    MapQuickItem {
        id:             windMarker
        visible:        _windShown
        coordinate:     _vehCoord
        anchorPoint.x:  sourceItem.width / 2
        anchorPoint.y:  sourceItem.height / 2
        z:              QGroundControl.zOrderMapItems + 2

        readonly property real _fh:     ScreenTools.defaultFontPixelHeight
        readonly property real _gap:    _fh * 1.8                                           // clear of the drone icon
        readonly property real _len:    _fh * (1.6 + Math.min(Math.max(_windSpeedMs, 0), 15) * 0.25)
        readonly property real _maxLen: _fh * (1.6 + 15 * 0.25)
        readonly property real _angle:  (_windFrom - _root.bearing) * Math.PI / 180        // screen angle of the upwind side

        sourceItem: Item {
            width:  (windMarker._gap + windMarker._maxLen + windMarker._fh * 4) * 2
            height: width

            // The arrow, drawn pointing down at the centre from above, then turned to the wind direction
            Canvas {
                id:                 windArrow
                anchors.fill:       parent
                rotation:           _windFrom - _root.bearing
                renderTarget:       Canvas.Image
                property real _len: windMarker._len
                on_LenChanged:      requestPaint()
                onWidthChanged:     requestPaint()
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.reset()
                    var cx = width / 2
                    var tipY = height / 2 - windMarker._gap
                    var tailY = tipY - _len
                    var head = windMarker._fh * 0.7
                    var halfW = windMarker._fh * 0.4
                    var lw = Math.max(2, Math.round(windMarker._fh * 0.16))
                    function arrow(color, extra) {
                        ctx.strokeStyle = color
                        ctx.fillStyle = color
                        ctx.lineWidth = lw + extra
                        ctx.lineCap = "round"
                        ctx.lineJoin = "round"
                        ctx.beginPath()
                        ctx.moveTo(cx, tailY)
                        ctx.lineTo(cx, tipY - head)
                        ctx.stroke()
                        ctx.beginPath()
                        ctx.moveTo(cx, tipY)
                        ctx.lineTo(cx - halfW, tipY - head)
                        ctx.lineTo(cx + halfW, tipY - head)
                        ctx.closePath()
                        ctx.fill()
                        if (extra > 0) {
                            ctx.stroke()
                        }
                    }
                    arrow("rgba(0,0,0,0.55)", 3)     // dark edge so it reads on any map
                    arrow(_windColor, 0)
                }
            }

            // Speed, upright, just past the arrow's tail
            Rectangle {
                readonly property real _r:  windMarker._gap + windMarker._len + windMarker._fh * 0.9
                x:      parent.width / 2 + Math.sin(windMarker._angle) * _r - width / 2
                y:      parent.height / 2 - Math.cos(windMarker._angle) * _r - height / 2
                width:  windRow.width + windMarker._fh * 0.7
                height: windRow.height + windMarker._fh * 0.15
                radius: height / 2
                color:  Qt.rgba(0.05, 0.06, 0.07, 0.62)     // fly view panel colour
                Row {
                    id:                 windRow
                    anchors.centerIn:   parent
                    spacing:            windMarker._fh * 0.25
                    QGCColoredImage {   // wind gusts
                        anchors.verticalCenter: parent.verticalCenter
                        width:                  windLabel.height * 0.95
                        height:                 width
                        sourceSize.height:      height
                        source:                 "/res/wind.svg"
                        color:                  _windColor
                        fillMode:               Image.PreserveAspectFit
                        mipmap:                 true
                    }
                    QGCLabel {
                        id:                 windLabel
                        text:               _activeVehicle ? _activeVehicle.wind.speed.valueString + " " + _activeVehicle.wind.speed.units : ""
                        color:              _windColor
                        font.bold:          true
                        font.pointSize:     ScreenTools.smallFontPointSize
                    }
                }
            }
        }
    }

    // The H marker
    MapQuickItem {
        visible:        _homeCoord.isValid
        coordinate:     _homeCoord
        anchorPoint.x:  sourceItem.width / 2
        anchorPoint.y:  sourceItem.height / 2
        z:              QGroundControl.zOrderMapItems + 1

        sourceItem: Rectangle {
            width:          _homeDisc
            height:         width
            radius:         width / 2
            color:          _homeColor
            border.color:   "#111111"
            border.width:   Math.max(1, Math.round(width * 0.08))
            QGCLabel {
                anchors.centerIn:   parent
                text:               qsTr("H")
                color:              "#111111"
                font.bold:          true
                font.pointSize:     pipMode ? ScreenTools.smallFontPointSize * 0.8 : ScreenTools.defaultFontPointSize
            }
            // Takes the taps that would reach the hidden launch marker underneath
            MouseArea { anchors.fill: parent }
        }
    }

    // Add the vehicles to the map
    MapItemView {
        model: QGroundControl.multiVehicleManager.vehicles
        delegate: VehicleMapItem {
            vehicle:        object
            coordinate:     object.coordinate
            map:            _root
            size:           pipMode ? ScreenTools.defaultFontPixelHeight : ScreenTools.defaultFontPixelHeight * 3
            z:              QGroundControl.zOrderVehicles
        }
    }
    // Add distance sensor view
    MapItemView{
        model: QGroundControl.multiVehicleManager.vehicles
        delegate: ProximityRadarMapView {
            vehicle:        object
            coordinate:     object.coordinate
            map:            _root
            z:              QGroundControl.zOrderVehicles
        }
    }
    // Add ADSB vehicles to the map
    MapItemView {
        model: QGroundControl.adsbVehicleManager.adsbVehicles
        delegate: VehicleMapItem {
            coordinate:     object.coordinate
            altitude:       object.altitude
            callsign:       object.callsign
            heading:        object.heading
            alert:          object.alert
            map:            _root
            size:           pipMode ? ScreenTools.defaultFontPixelHeight : ScreenTools.defaultFontPixelHeight * 2.5
            z:              QGroundControl.zOrderVehicles
        }
    }

    // Add the items associated with each vehicles flight plan to the map
    Repeater {
        model: QGroundControl.multiVehicleManager.vehicles

        PlanMapItems {
            map:                    _root
            largeMapView:           !pipMode
            planMasterController:   masterController
            vehicle:                _vehicle

            property var _vehicle: object

            PlanMasterController {
                id: masterController
                Component.onCompleted: startStaticActiveVehicle(object)
            }
        }
    }

    MapItemView {
        model: pipMode ? undefined : _missionController.directionArrows

        delegate: MapLineArrow {
            fromCoord:      object ? object.coordinate1 : undefined
            toCoord:        object ? object.coordinate2 : undefined
            arrowPosition:  2
            z:              QGroundControl.zOrderWaypointLines
        }
    }

    // Allow custom builds to add map items
    CustomMapItems {
        map:            _root
        largeMapView:   !pipMode
    }

    GeoFenceMapVisuals {
        map:                    _root
        myGeoFenceController:   _geoFenceController
        interactive:            false
        planView:               false
        homePosition:           _activeVehicle && _activeVehicle.homePosition.isValid ? _activeVehicle.homePosition :  QtPositioning.coordinate()
    }

    // Rally points on map
    MapItemView {
        model: _rallyPointController.points

        delegate: MapQuickItem {
            id:             itemIndicator
            anchorPoint.x:  sourceItem.anchorPointX
            anchorPoint.y:  sourceItem.anchorPointY
            coordinate:     object.coordinate
            z:              QGroundControl.zOrderMapItems

            sourceItem: MissionItemIndexLabel {
                id:         itemIndexLabel
                label:      qsTr("R", "rally point map item label")
            }
        }
    }

    // Eel tags (Bravo SDR payload): where each tag's strongest ping was heard.
    // Switched on with "Show on map" in the EEL TAGS panel (Eel Tag SDR rear payload).
    readonly property real  _eelStaleMs:    120000      // not heard for 2 min: grey, with the age
    property double         _eelNow:        Date.now()
    Timer {
        interval:   10000
        repeat:     true
        running:    eelMapItems.model.length > 0
        onTriggered: _eelNow = Date.now()
    }
    function _fmtEelAgo(ms) {
        var s = Math.max(0, Math.round((_eelNow - ms) / 1000))
        if (s < 3600) {
            return qsTr("%1 min").arg(Math.floor(s / 60))
        }
        return qsTr("%1 h").arg(Math.floor(s / 3600))
    }
    MapItemView {
        id: eelMapItems
        model: (_activeVehicle && (_activeVehicle.droneFamily === "bravo" || _activeVehicle.droneFamily === "petrel")
                && QGroundControl.settingsManager.appSettings.payloadEelSdr.value && _activeVehicle.eelTags.showOnMap)
               ? _activeVehicle.eelTags.tags : []

        delegate: MapQuickItem {
            coordinate:     modelData.coordinate
            visible:        modelData.hasCoordinate
            anchorPoint.x:  eelDot.width / 2
            anchorPoint.y:  eelDot.height / 2
            z:              QGroundControl.zOrderMapItems

            sourceItem: Item {
                width:  eelDot.width + eelLabel.width + ScreenTools.defaultFontPixelWidth / 2
                height: eelDot.height

                // Green while the tag is being heard, grey when it hasn't been heard for a while
                // (the label then says how long ago)
                readonly property bool  _stale:     _eelNow - modelData.lastMs > _eelStaleMs
                readonly property color _tagColor:  _stale ? "#8a9096" : "#40c463"

                opacity: _stale ? 0.8 : 1

                // Eel icon on a disc in the tag colour, dark ring so it reads on any map
                Rectangle {
                    id:             eelDot
                    width:          ScreenTools.defaultFontPixelHeight * 1.4
                    height:         width
                    radius:         width / 2
                    color:          parent._tagColor
                    border.color:   "#111111"
                    border.width:   2

                    Image {
                        anchors.centerIn:   parent
                        width:              parent.width * 0.8
                        height:             width
                        source:             "/res/EelTag.png"
                        sourceSize.width:   width
                        sourceSize.height:  height
                        fillMode:           Image.PreserveAspectFit
                        mipmap:             true
                        smooth:             true
                    }
                }
                Rectangle {
                    id:                     eelLabel
                    anchors.left:           eelDot.right
                    anchors.leftMargin:     ScreenTools.defaultFontPixelWidth / 2
                    anchors.verticalCenter: eelDot.verticalCenter
                    width:                  eelText.implicitWidth + ScreenTools.defaultFontPixelWidth * 1.2
                    height:                 eelText.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.15
                    radius:                 ScreenTools.defaultFontPixelHeight * 0.35
                    color:                  Qt.rgba(0.05, 0.06, 0.07, 0.62)     // fly view panel colour

                    // Tag in white, then the peak (at the marker's position) in the tag colour, then how long ago if stale
                    QGCLabel {
                        id:                 eelText
                        anchors.centerIn:   parent
                        color:              "white"
                        font.bold:          true
                        font.pointSize:     ScreenTools.smallFontPointSize
                        textFormat:         Text.StyledText
                        text: {
                            var s = modelData.tag
                            if (!isNaN(modelData.locatedPeak)) {
                                s += "&nbsp;&nbsp;<font color='" + parent.parent._tagColor + "'>" + modelData.locatedPeak.toFixed(0) + " dBm</font>"
                            }
                            if (parent.parent._stale) {
                                s += "<font color='#bfc3c7'> · " + _fmtEelAgo(modelData.lastMs) + "</font>"
                            }
                            return s
                        }
                    }
                }
            }
        }
    }

    // Camera trigger points
    MapItemView {
        model: _activeVehicle ? _activeVehicle.cameraTriggerPoints : 0

        delegate: CameraTriggerIndicator {
            coordinate:     object.coordinate
            z:              QGroundControl.zOrderTopMost
        }
    }

    // GoTo Location visuals
    MapQuickItem {
        id:             gotoLocationItem
        visible:        false
        z:              QGroundControl.zOrderMapItems
        anchorPoint.x:  sourceItem.anchorPointX
        anchorPoint.y:  sourceItem.anchorPointY
        sourceItem: MissionItemIndexLabel {
            checked:    true
            index:      -1
            label:      qsTr("Go here", "Go to location waypoint")
        }

        property bool inGotoFlightMode: _activeVehicle ? _activeVehicle.flightMode === _activeVehicle.gotoFlightMode : false

        onInGotoFlightModeChanged: {
            if (!inGotoFlightMode && gotoLocationItem.visible) {
                // Hide goto indicator when vehicle falls out of guided mode
                gotoLocationItem.visible = false
            }
        }

        Connections {
            target: QGroundControl.multiVehicleManager
            function onActiveVehicleChanged(activeVehicle) {
                if (!activeVehicle) {
                    gotoLocationItem.visible = false
                }
            }
        }

        function show(coord) {
            gotoLocationItem.coordinate = coord
            gotoLocationItem.visible = true
        }

        function hide() {
            gotoLocationItem.visible = false
        }

        function actionConfirmed() {
            // We leave the indicator visible. The handling for onInGuidedModeChanged will hide it.
        }

        function actionCancelled() {
            hide()
        }
    }

    // Orbit editing visuals
    QGCMapCircleVisuals {
        id:             orbitMapCircle
        mapControl:     parent
        mapCircle:      _mapCircle
        visible:        false

        property alias center:              _mapCircle.center
        property alias clockwiseRotation:   _mapCircle.clockwiseRotation
        readonly property real defaultRadius: 30

        Connections {
            target: QGroundControl.multiVehicleManager
            function onActiveVehicleChanged(activeVehicle) {
                if (!activeVehicle) {
                    orbitMapCircle.visible = false
                }
            }
        }

        function show(coord) {
            _mapCircle.radius.rawValue = defaultRadius
            orbitMapCircle.center = coord
            orbitMapCircle.visible = true
        }

        function hide() {
            orbitMapCircle.visible = false
        }

        function actionConfirmed() {
            // Live orbit status is handled by telemetry so we hide here and telemetry will show again.
            hide()
        }

        function actionCancelled() {
            hide()
        }

        function radius() {
            return _mapCircle.radius.rawValue
        }

        Component.onCompleted: globals.guidedControllerFlyView.orbitMapCircle = orbitMapCircle

        QGCMapCircle {
            id:                 _mapCircle
            interactive:        true
            radius.rawValue:    30
            showRotation:       true
            clockwiseRotation:  true
        }
    }

    // ROI Location visuals
    MapQuickItem {
        id:             roiLocationItem
        visible:        _activeVehicle && _activeVehicle.isROIEnabled
        z:              QGroundControl.zOrderMapItems
        anchorPoint.x:  sourceItem.anchorPointX
        anchorPoint.y:  sourceItem.anchorPointY

        Connections {
            target: _activeVehicle
            onRoiCoordChanged: {
                roiLocationItem.show(centerCoord)
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: {
                var roiEditMenu = popupMenuComponent.createObject(_root, { coord: roiLocationItem.coordinate, contentItemComponent: roiEditMenuComponent })
                var clickPoint = mapToItem(_root, mouse.x, mouse.y)
                roiEditMenu.setPosition(clickPoint.x, clickPoint.y)
                roiEditMenu.open()
            }
        }

        sourceItem: MissionItemIndexLabel {
            checked:    true
            index:      -1
            label:      qsTr("ROI here", "Make this a Region Of Interest")
            onClicked:  _activeVehicle.stopGuidedModeROI()
        }

        //-- Visibilty controlled by actual state
        function show(coord) {
            roiLocationItem.coordinate = coord
        }
    }

    // Orbit telemetry visuals
    QGCMapCircleVisuals {
        id:             orbitTelemetryCircle
        mapControl:     parent
        mapCircle:      _activeVehicle ? _activeVehicle.orbitMapCircle : null
        visible:        _activeVehicle ? _activeVehicle.orbitActive : false
    }

    MapQuickItem {
        id:             orbitCenterIndicator
        anchorPoint.x:  sourceItem.anchorPointX
        anchorPoint.y:  sourceItem.anchorPointY
        coordinate:     _activeVehicle ? _activeVehicle.orbitMapCircle.center : QtPositioning.coordinate()
        visible:        orbitTelemetryCircle.visible

        sourceItem: MissionItemIndexLabel {
            checked:    true
            index:      -1
            label:      qsTr("Orbit", "Orbit waypoint")
        }
    }

    MouseArea {
        anchors.fill: parent
        
        onClicked: {
            if (!globals.guidedControllerFlyView.guidedUIVisible && 
                (globals.guidedControllerFlyView.showGotoLocation || globals.guidedControllerFlyView.showOrbit || globals.guidedControllerFlyView.showROI || globals.guidedControllerFlyView.showSetHome || globals.guidedControllerFlyView.showSetEstimatorOrigin)) {
                orbitMapCircle.hide()
                gotoLocationItem.hide()
                var clickCoord = _root.toCoordinate(Qt.point(mouse.x, mouse.y), false /* clipToViewPort */)
                var mapClickMenu = popupMenuComponent.createObject(_root, { coord: clickCoord, contentItemComponent: mapClickMenuComponent })
                mapClickMenu.setPosition(mouse.x, mouse.y)
                mapClickMenu.open()
            }
        }
    }
    
    Component {
        id: popupMenuComponent

        Popup {
            id: mapClickMenu
            modal: true

            property var coord
            property var contentItemComponent

            function setPosition(mouseX, mouseY) {
                var newX = mouseX
                var newY = mouseY

                // Filtering coordinates
                if (newX + mapClickMenu.width > _root.width) {
                    newX = _root.width - mapClickMenu.width
                }
                if (newY + mapClickMenu.height > _root.height) {
                    newY = _root.height - mapClickMenu.height
                }

                // Set coordiantes
                x = newX
                y = newY
            }

            background: Rectangle {
                radius: ScreenTools.defaultFontPixelHeight * 0.5
                color: qgcPal.window
                border.color: qgcPal.text
            }

            contentItem: Loader {
                sourceComponent: contentItemComponent

                property var mapClickCoord: mapClickMenu.coord
                property var popup:         mapClickMenu
            }
        }
    }

    Component {
        id: mapClickMenuComponent

        ColumnLayout {
            id: mainLayout
            spacing: ScreenTools.defaultFontPixelWidth / 2

            QGCButton {
                Layout.fillWidth:   true
                text:               qsTr("Go to location")
                visible:            globals.guidedControllerFlyView.showGotoLocation
                onClicked: {
                    if (popup.opened) {
                        popup.close()
                    }
                    gotoLocationItem.show(mapClickCoord)
                    globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionGoto, mapClickCoord, gotoLocationItem)
                }
            }

            QGCButton {
                Layout.fillWidth:   true
                text:               qsTr("Orbit at location")
                visible:            globals.guidedControllerFlyView.showOrbit
                onClicked: {
                    if (popup.opened) {
                        popup.close()
                    }
                    orbitMapCircle.show(mapClickCoord)
                    globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionOrbit, mapClickCoord, orbitMapCircle)
                }
            }

            QGCButton {
                Layout.fillWidth:   true
                text:               qsTr("ROI at location")
                visible:            globals.guidedControllerFlyView.showROI
                onClicked: {
                    if (popup.opened) {
                        popup.close()
                    }
                    globals.guidedControllerFlyView.executeAction(globals.guidedControllerFlyView.actionROI, mapClickCoord, 0, false)
                }
            }

            QGCButton {
                Layout.fillWidth:   true
                text:               qsTr("Set home here")
                visible:            globals.guidedControllerFlyView.showSetHome
                onClicked: {
                    if (popup.opened) {
                        popup.close()
                    }
                    globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionSetHome, mapClickCoord)
                }
            }
        }
    }

    Component {
        id: roiEditPositionDialogComponent

        EditPositionDialog {
            title:                  qsTr("Edit ROI Position")
            coordinate:             roiLocationItem.coordinate
            onCoordinateChanged: {
                roiLocationItem.coordinate = coordinate
                _activeVehicle.guidedModeROI(coordinate)
            }
        }
    }

    Component {
        id: roiEditMenuComponent

        ColumnLayout {
            id: mainLayout
            spacing: ScreenTools.defaultFontPixelWidth / 2

            QGCButton {
                Layout.fillWidth:   true
                text:               qsTr("Cancel ROI")
                onClicked: {
                    _activeVehicle.stopGuidedModeROI()
                    popup.close()
                }
            }

            QGCButton {
                Layout.fillWidth:   true
                text:               qsTr("Edit Position")
                onClicked: {         
                    roiEditPositionDialogComponent.createObject(mainWindow, { showSetPositionFromVehicle: false }).open()
                    popup.close()
                }
            }
        }
    }

    MapScale {
        id:                 mapScale
        anchors.margins:    _toolsMargin
        anchors.left:       parent.left
        anchors.top:        parent.top
        mapControl:         _root
        buttonsOnLeft:      true
        visible:            !ScreenTools.isTinyScreen && QGroundControl.corePlugin.options.flyView.showMapScale && mapControl.pipState.state === mapControl.pipState.windowState

        property real centerInset: visible ? parent.height - y : 0
    }

}
