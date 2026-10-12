/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/


/**
 * @file
 *   @brief QGC Compass Widget
 *   @author Gus Grubba <gus@auterion.com>
 */

import QtQuick              2.3
import QtQuick.Shapes       1.12
import QtGraphicalEffects   1.0

import QGroundControl              1.0
import QGroundControl.Controls     1.0
import QGroundControl.ScreenTools  1.0
import QGroundControl.Vehicle      1.0
import QGroundControl.Palette      1.0

Item {
    id:     root
    width:  size
    height: size

    property real size:     _defaultSize
    property var  vehicle:  null

    property var  _activeVehicle:       QGroundControl.multiVehicleManager.activeVehicle
    property real _defaultSize:         ScreenTools.defaultFontPixelHeight * (10)
    property real _sizeRatio:           ScreenTools.isTinyScreen ? (size / _defaultSize) * 0.5 : size / _defaultSize
    property int  _fontSize:            ScreenTools.defaultFontPointSize * _sizeRatio
    property real _heading:             vehicle ? vehicle.heading.rawValue : 0
    property real _headingToHome:       vehicle ? vehicle.headingToHome.rawValue : 0
    property real _groundSpeed:         vehicle ? vehicle.groundSpeed.rawValue : 0
    property real _headingToNextWP:     vehicle ? vehicle.headingToNextWP.rawValue : 0
    property real _courseOverGround:    _activeVehicle ? _activeVehicle.gps.courseOverGround.rawValue : 0

    // Wind (MAVLink WIND / WIND_COV / HIGH_LATENCY2). Direction is where the wind is coming FROM.
    property real   _windDirection:         vehicle ? vehicle.wind.direction.rawValue : NaN
    property real   _windSpeed:             vehicle ? vehicle.wind.speed.rawValue : NaN
    property string _windSpeedString:       (vehicle && !isNaN(_windSpeed)) ?
                                                vehicle.wind.speed.valueString + " " + vehicle.wind.speed.units :
                                                "-- " + QGroundControl.unitsConversion.appSettingsSpeedUnitsString
    property real   _windArrowMinSpeed:     0.5     // m/s - below this the direction is meaningless, hide the arrow
    property color  _windColor:             "#2fb3ff"
    property color  _homeColor:             "#f57c00"   // orange: distinct from wind (blue), COG (cyan), next WP (green), vehicle (red)

    property bool usedByMultipleVehicleList:  false

    function isCOGAngleOK(){
        if(_groundSpeed < 0.5){
            return false
        }
        else{
            return vehicle && _showCompassCOG
        }
    }

    function isHeadingHomeOK(){
        return vehicle && _showCompassHome && vehicle.homePosition.isValid && !isNaN(_headingToHome)
    }

    function isHeadingToNextWPOK(){
        return vehicle && _showCompassNextWP && !isNaN(_headingToNextWP)
    }

    function isWindValueOK(){
        return vehicle && _showCompassWind && !isNaN(_windSpeed) && !isNaN(_windDirection)
    }

    // The speed box is always shown while the wind indicator is enabled, even with no vehicle
    // connected: it reads 0.0 in calm air and "--" until the first wind message arrives.
    function isWindBoxOK(){
        return _showCompassWind
    }

    function isWindArrowOK(){
        return isWindValueOK() && _windSpeed >= _windArrowMinSpeed
    }

    function isNoseUpLocked(){
        return _lockNoseUpCompass
    }

    // Each extra compass indicator has its own Fly View setting. None are shown in the multi-vehicle list.
    property var           _flyViewSettings:  QGroundControl.settingsManager.flyViewSettings
    readonly property bool _showCompassHome:   _flyViewSettings.compassShowHome.value   && !usedByMultipleVehicleList
    readonly property bool _showCompassNextWP: _flyViewSettings.compassShowNextWP.value && !usedByMultipleVehicleList
    readonly property bool _showCompassCOG:    _flyViewSettings.compassShowCOG.value    && !usedByMultipleVehicleList
    readonly property bool _showCompassWind:   _flyViewSettings.compassShowWind.value   && !usedByMultipleVehicleList
    readonly property bool _lockNoseUpCompass:        QGroundControl.settingsManager.flyViewSettings.lockNoseUpCompass.value

    QGCPalette { id: qgcPal; colorGroupEnabled: enabled }

    Rectangle {
        id:             borderRect
        anchors.fill:   parent
        radius:         width / 2
        color:          qgcPal.window
        border.color:   qgcPal.text
        border.width:   1
    }

    // NOTE: "instrument" is hidden and only drawn through the OpacityMask below. Under a hidden parent,
    // Qt does not repaint a child whose own "visible" goes from false back to true, so a child that
    // starts hidden (or is hidden once) never reappears. Show/hide children here with opacity, or by
    // switching the image source like the stock COG / next-waypoint pointers do - never with "visible".
    Item {
        id:             instrument
        anchors.fill:   parent
        visible:        false


        Image {
            id:                 cOGPointer
            source:             isCOGAngleOK() ? "/qmlimages/cOGPointer.svg" : ""
            mipmap:             true
            fillMode:           Image.PreserveAspectFit
            anchors.fill:       parent
            sourceSize.height:  parent.height

            transform: Rotation {
                property var _angle:isNoseUpLocked()?_courseOverGround-_heading:_courseOverGround
                origin.x:       cOGPointer.width  / 2
                origin.y:       cOGPointer.height / 2
                angle:         _angle
            }
        }

        Image {
            id:                 nextWPPointer
            source:             isHeadingToNextWPOK() ? "/qmlimages/compassDottedLine.svg":"" 
            mipmap:             true
            fillMode:           Image.PreserveAspectFit
            anchors.fill:       parent
            sourceSize.height:  parent.height

            transform: Rotation {
                property var _angle: isNoseUpLocked()?_headingToNextWP-_heading:_headingToNextWP
                origin.x:       cOGPointer.width  / 2
                origin.y:       cOGPointer.height / 2
                angle:         _angle
            }
        }

        // Home.svg is pure white, so tint it with the palette text colour; otherwise it is
        // invisible on the white compass background of the light (outdoor) theme.
        QGCColoredImage {
            id:                     homePointer
            width:                  size * 0.1
            height:                 width
            opacity:                isHeadingHomeOK() ? 1 : 0     // not "visible" - see note on the instrument item
            source:                 "/qmlimages/Home.svg"
            color:                  _homeColor
            mipmap:                 true
            fillMode:               Image.PreserveAspectFit
            anchors.centerIn:       parent
            sourceSize.width:       width

            transform: Translate {
                property double _angle: isNoseUpLocked()?-_heading+_headingToHome:_headingToHome
                x: size/2.3 * Math.sin((_angle)*(3.14/180))
                y: - size/2.3 * Math.cos((_angle)*(3.14/180))
            }
        }

        Image {
            id:                 pointer
            width:              size * 0.45     // stock is 0.65; smaller so the readout boxes cover less of it
            source:             vehicle ? vehicle.vehicleImageCompass : ""
            mipmap:             true
            sourceSize.width:   width
            fillMode:           Image.PreserveAspectFit
            anchors.centerIn:   parent
            transform: Rotation {
                origin.x:       pointer.width  / 2
                origin.y:       pointer.height / 2
                angle:          isNoseUpLocked()?0:_heading
            }
        }


        QGCColoredImage {
            id:                 compassDial
            source:             "/qmlimages/compassInstrumentDial.svg"
            mipmap:             true
            fillMode:           Image.PreserveAspectFit
            anchors.fill:       parent
            sourceSize.height:  parent.height
            color:              qgcPal.text
            transform: Rotation {
                origin.x:       compassDial.width  / 2
                origin.y:       compassDial.height / 2
                angle:          isNoseUpLocked()?-_heading:0
            }
        }


        // Wind arrow: sits on the ring at the bearing the wind comes FROM and points
        // toward the centre, i.e. the direction the wind is blowing.
        Item {
            id:             windArrow
            anchors.fill:   parent
            opacity:        isWindArrowOK() ? 1 : 0     // not "visible" - see note on the instrument item

            transform: Rotation {
                origin.x:   windArrow.width  / 2
                origin.y:   windArrow.height / 2
                angle:      isNoseUpLocked() ? _windDirection - _heading : _windDirection
            }

            Shape {
                id:                         windArrowShape
                width:                      size * 0.15
                height:                     size * 0.20
                anchors.horizontalCenter:   parent.horizontalCenter
                anchors.top:                parent.top
                anchors.topMargin:          size * 0.02
                // No "layer.enabled" here: a layer inside the hidden instrument item is never drawn.

                property real _m:   Math.max(1, size * 0.01)               // inset so the outline isn't clipped
                property real _l:   _m
                property real _r:   width - _m
                property real _t:   _m
                property real _b:   height - _m
                property real _cx:  width / 2
                property real _sw:  (width - 2 * _m) * 0.26                 // shaft width
                property real _hy:  _b - (height - 2 * _m) * 0.5            // where the head starts

                ShapePath {
                    fillColor:      _windColor
                    strokeColor:    qgcPal.window
                    strokeWidth:    windArrowShape._m
                    joinStyle:      ShapePath.MiterJoin
                    startX:         windArrowShape._cx - windArrowShape._sw / 2
                    startY:         windArrowShape._t
                    PathLine { x: windArrowShape._cx + windArrowShape._sw / 2;  y: windArrowShape._t }
                    PathLine { x: windArrowShape._cx + windArrowShape._sw / 2;  y: windArrowShape._hy }
                    PathLine { x: windArrowShape._r;                            y: windArrowShape._hy }
                    PathLine { x: windArrowShape._cx;                           y: windArrowShape._b }
                    PathLine { x: windArrowShape._l;                            y: windArrowShape._hy }
                    PathLine { x: windArrowShape._cx - windArrowShape._sw / 2;  y: windArrowShape._hy }
                    PathLine { x: windArrowShape._cx - windArrowShape._sw / 2;  y: windArrowShape._t }
                }
            }
        }

        Rectangle {
            id:                 headingBox
            anchors.centerIn:   parent
            width:              size * 0.26
            height:             size * 0.14
            border.color:       qgcPal.text
            color:              qgcPal.window
            opacity:            0.65

            QGCLabel {
                text:               _headingString3
                font.family:        vehicle ? ScreenTools.demiboldFontFamily : ScreenTools.normalFontFamily
                font.pointSize:     Math.max(7, _fontSize * 0.75)
                color:              qgcPal.text
                anchors.centerIn:   parent

                property string _headingString: vehicle ? _heading.toFixed(0) : "OFF"
                property string _headingString2: _headingString.length === 1 ? "0" + _headingString : _headingString
                property string _headingString3: _headingString2.length === 2 ? "0" + _headingString2 : _headingString2
            }
        }

        // Home status box above the heading: home icon + distance to home. Shown whenever the Home
        // indicator is enabled. The icon gets a red slash and the distance reads "--" while the vehicle
        // has no home position (or no vehicle is connected).
        Rectangle {
            id:                         homeBox
            anchors.horizontalCenter:   parent.horizontalCenter
            anchors.bottom:             headingBox.top
            anchors.bottomMargin:       size * 0.03
            width:                      Math.max(size * 0.30, homeRow.implicitWidth + size * 0.06)
            height:                     size * 0.13
            border.color:               _homeColor
            border.width:               Math.max(1, size * 0.008)
            color:                      qgcPal.window
            opacity:                    _showCompassHome ? 0.75 : 0     // not "visible" - see note on the instrument item

            property bool   _hasHome:       vehicle ? vehicle.homePosition.isValid : false
            property real   _distance:      vehicle ? vehicle.distanceToHome.value : NaN     // app distance units
            property string _distanceString: (_hasHome && !isNaN(_distance)) ?
                                                 (_distance < 100 ? _distance.toFixed(1) : _distance.toFixed(0)) + " " + vehicle.distanceToHome.units :
                                                 "-- " + QGroundControl.unitsConversion.appSettingsHorizontalDistanceUnitsString

            Row {
                id:                 homeRow
                anchors.centerIn:   parent
                spacing:            size * 0.02

                Item {
                    width:                  homeBox.height * 0.6
                    height:                 width
                    anchors.verticalCenter: parent.verticalCenter

                    QGCColoredImage {
                        anchors.fill:       parent
                        source:             "/qmlimages/Home.svg"
                        color:              homeBox._hasHome ? _homeColor : qgcPal.text
                        mipmap:             true
                        fillMode:           Image.PreserveAspectFit
                        sourceSize.width:   width
                    }

                    Rectangle {
                        anchors.centerIn:   parent
                        width:              parent.width * 1.4
                        height:             Math.max(2, size * 0.012)
                        radius:             height / 2
                        rotation:           -45
                        color:              "#e53935"
                        opacity:            homeBox._hasHome ? 0 : 1
                    }
                }

                QGCLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    text:                   homeBox._distanceString
                    font.pointSize:         Math.max(7, _fontSize * 0.7)
                    color:                  qgcPal.text
                }
            }
        }

        Rectangle {
            id:                         windSpeedBox
            anchors.horizontalCenter:   parent.horizontalCenter
            anchors.top:                headingBox.bottom
            anchors.topMargin:          size * 0.03
            width:                      Math.max(size * 0.30, windSpeedLabel.contentWidth + size * 0.06)
            height:                     size * 0.13
            border.color:               _windColor
            border.width:               Math.max(1, size * 0.008)
            color:                      qgcPal.window
            opacity:                    isWindBoxOK() ? 0.75 : 0    // not "visible" - see note on the instrument item

            QGCLabel {
                id:                 windSpeedLabel
                anchors.centerIn:   parent
                text:               _windSpeedString
                font.pointSize:     Math.max(7, _fontSize * 0.7)
                color:              qgcPal.text
            }
        }
    }

    Rectangle {
        id:             mask
        anchors.fill:   instrument
        radius:         width / 2
        color:          "black"
        visible:        false
    }

    OpacityMask {
        anchors.fill:   instrument
        source:         instrument
        maskSource:     mask
    }

}
