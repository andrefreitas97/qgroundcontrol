/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick              2.12
import QtQuick.Layouts      1.12
import QtQuick.Shapes       1.12
import QtGraphicalEffects   1.0

import QGroundControl               1.0
import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.FlightMap     1.0
import QGroundControl.FlightDisplay 1.0
import QGroundControl.Palette       1.0

// Combined attitude and heading instrument (replaces the separate attitude and compass dials):
//  - artificial horizon in the middle: muted sky / earth, pitch ladder every 5°, roll scale with a
//    yellow pointer, fixed yellow aircraft symbol
//  - compass ring around it, heading-up (north-up when "lock nose up" is off): N in red, the
//    heading on top in a yellow box; home (orange "H"), next waypoint (green), course over ground
//    (cyan) and wind (blue arrow, coming FROM its bearing) on the ring, each per its Fly View setting
//  - home distance and wind speed in a strip underneath, so nothing covers the instrument
// Static parts (ticks, scales) are drawn once and only rotated; the horizon is moved, not redrawn.
ColumnLayout {
    id:         root
    spacing:    ScreenTools.defaultFontPixelHeight * 0.4

    property var  vehicle:          globals.activeVehicle

    // Home distance and wind speed in a narrow column to the right of the instrument
    readonly property bool  _readoutsShown:     _showHome || _showWind
    // Just wide enough for the widest reading ("999 m" / "8.8 km", "88.8 m/s"): measured, so it fits the device's font
    readonly property real  _readoutPad:        ScreenTools.defaultFontPixelWidth * 0.45
    readonly property real  _readoutsWidth:     Math.ceil(Math.max(readoutSizerHome.width, readoutSizerWind.width)) + _readoutPad * 2
    readonly property real  _readoutGap:        ScreenTools.defaultFontPixelWidth * 0.5
    readonly property real  _size:          width - (_readoutsShown ? _readoutsWidth + _readoutGap : 0)    // instrument diameter
    // Width the fly view gives the instrument panel: a 16-character dial plus the readouts column
    readonly property real  preferredPanelWidth: ScreenTools.defaultFontPixelWidth * 16 + (_readoutsShown ? _readoutsWidth + _readoutGap : 0)
    readonly property real  _R:             _size / 2
    readonly property real  _r:             _R * 0.72               // horizon radius
    readonly property real  _pitchScale:    _r / 30                 // px per degree: ±30° fills the horizon

    readonly property real  _roll:          vehicle ? vehicle.roll.rawValue    : 0
    readonly property real  _pitch:         vehicle ? vehicle.pitch.rawValue   : 0
    readonly property real  _heading:       vehicle ? vehicle.heading.rawValue : 0
    readonly property real  _headingToHome: vehicle ? vehicle.headingToHome.rawValue : NaN
    readonly property real  _headingToWP:   vehicle ? vehicle.headingToNextWP.rawValue : NaN
    readonly property real  _groundSpeed:   vehicle ? vehicle.groundSpeed.rawValue : 0
    readonly property real  _cog:           vehicle ? vehicle.gps.courseOverGround.rawValue : NaN
    readonly property real  _windDir:       vehicle ? vehicle.wind.direction.rawValue : NaN     // where it comes FROM
    readonly property real  _windSpeed:     vehicle ? vehicle.wind.speed.rawValue : NaN         // m/s
    readonly property bool  _hasHome:       !!vehicle && vehicle.homePosition.isValid

    property var            _flyViewSettings:   QGroundControl.settingsManager.flyViewSettings
    readonly property bool  _showHome:      _flyViewSettings.compassShowHome.value
    readonly property bool  _showNextWP:    _flyViewSettings.compassShowNextWP.value
    readonly property bool  _showCOG:       _flyViewSettings.compassShowCOG.value
    readonly property bool  _showWind:      _flyViewSettings.compassShowWind.value
    // Always nose-up (heading at the top); the "Lock Compass Nose-Up" setting was removed, so a stored
    // "off" from an older version is ignored
    readonly property bool  _northUp:       false

    // Ring rotation: heading-up turns the card so the heading is at the top
    readonly property real  _cardRotation:  _northUp ? 0 : -_heading

    readonly property color _accent:        "#ffcf3d"
    readonly property color _homeColor:     "#f57c00"
    readonly property color _windColor:     "#2fb3ff"
    readonly property color _wpColor:       "#40c463"
    readonly property color _cogColor:      "#3ee6e6"
    readonly property color _north:         "#ff6b5e"
    readonly property color _surface:       Qt.rgba(0.05, 0.06, 0.07, 0.62)
    readonly property color _dim:           Qt.rgba(1, 1, 1, 0.6)
    readonly property color _labelTeal:     "#7fb6c1"     // readout labels (HOME, WIND), as on the telemetry bar

    // A point on a circle of radius rad around the centre, at "angle" degrees clockwise from the top
    function _px(angle, rad) { return _R + rad * Math.sin(angle * Math.PI / 180) }
    function _py(angle, rad) { return _R - rad * Math.cos(angle * Math.PI / 180) }

    // Pixel size -> point size (QGCLabel sets a point size; setting both makes Qt warn)
    function _pt(px) { return px * ScreenTools.defaultFontPointSize / ScreenTools.defaultFontPixelHeight }

    function _cardinal(deg) {
        var names = [ qsTr("N"), qsTr("NE"), qsTr("E"), qsTr("SE"), qsTr("S"), qsTr("SW"), qsTr("W"), qsTr("NW") ]
        return names[Math.round((((deg % 360) + 360) % 360) / 45) % 8]
    }

    QGCPalette { id: qgcPal; colorGroupEnabled: enabled }

    readonly property real _stripSmall: ScreenTools.smallFontPointSize * 0.85     // readout labels and units

    RowLayout {
        spacing: _readoutGap

        Item {
            id:                     instrument
            Layout.preferredWidth:  _size
            Layout.preferredHeight: _size
            Layout.topMargin:       headingBox.height / 2       // the heading box sits on the top edge

            DeadMouseArea { anchors.fill: parent }

            Rectangle {
                anchors.fill:   parent
                radius:         width / 2
                color:          Qt.rgba(0.05, 0.06, 0.07, 0.7)
            }

            // ---- Artificial horizon, clipped to a circle ----
            Item {
                id:                 horizonArea
                width:              _r * 2
                height:             _r * 2
                anchors.centerIn:   parent

                Item {
                    id:             horizonContent
                    anchors.fill:   parent
                    visible:        false

                    Item {
                        id:                 horizonDisk
                        width:              _size * 3
                        height:             _size * 5
                        anchors.centerIn:   parent
                        transform: [
                            Translate { y: Math.max(-45, Math.min(45, _pitch)) * _pitchScale },
                            Rotation  { origin.x: horizonDisk.width / 2; origin.y: horizonDisk.height / 2; angle: -_roll }
                        ]

                        Rectangle {     // sky
                            width:  parent.width
                            height: parent.height / 2
                            gradient: Gradient {
                                GradientStop { position: 0.75; color: "#0d5263" }     // teal sky (Pantone 309 C family)
                                GradientStop { position: 1.0;  color: "#3f8f9f" }
                            }
                        }
                        Rectangle {     // earth
                            y:      parent.height / 2
                            width:  parent.width
                            height: parent.height / 2
                            gradient: Gradient {
                                GradientStop { position: 0.0;  color: "#3b3430" }     // dark ground
                                GradientStop { position: 0.25; color: "#26211e" }
                            }
                        }
                        Rectangle {     // horizon line
                            width:  parent.width
                            height: Math.max(1.5, _size * 0.01)
                            y:      (parent.height - height) / 2
                            color:  "white"
                        }

                        // Pitch ladder: every 5°, longer and numbered every 10°
                        Repeater {
                            model: [ -30, -25, -20, -15, -10, -5, 5, 10, 15, 20, 25, 30 ]
                            Item {
                                x: horizonDisk.width / 2
                                y: horizonDisk.height / 2 - modelData * _pitchScale

                                readonly property bool _major: modelData % 10 === 0
                                Rectangle {
                                    width:  (parent._major ? 0.44 : 0.22) * _r
                                    height: Math.max(1, _size * 0.007)
                                    x:      -width / 2
                                    y:      -height / 2
                                    color:  "white"
                                }
                                QGCLabel {
                                    visible:        parent._major
                                    text:           Math.abs(modelData)
                                    x:              0.22 * _r + _size * 0.015
                                    y:              -height / 2
                                    color:          "white"
                                    font.bold:      true
                                    font.pointSize: _pt(Math.max(8, _size * 0.055))
                                }
                            }
                        }
                    }
                }
                Rectangle {
                    id:             horizonMask
                    anchors.fill:   parent
                    radius:         width / 2
                    visible:        false
                }
                OpacityMask {
                    anchors.fill:   parent
                    source:         horizonContent
                    maskSource:     horizonMask
                }
                Rectangle {
                    anchors.fill:   parent
                    radius:         width / 2
                    color:          "transparent"
                    border.color:   Qt.rgba(1, 1, 1, 0.35)
                    border.width:   1.5
                }
            }

            // ---- Roll scale (fixed) and roll pointer (turns with the roll) ----
            Canvas {
                id:             rollScale
                anchors.fill:   parent
                onWidthChanged: requestPaint()
                onPaint: {
                    var c = getContext("2d")
                    c.reset()
                    c.translate(_R, _R)
                    c.strokeStyle = "white"
                    c.lineWidth = Math.max(1, _size * 0.008)
                    var marks = [ -60, -45, -30, -20, -10, 0, 10, 20, 30, 45, 60 ]
                    for (var i = 0; i < marks.length; i++) {
                        var a = (marks[i] - 90) * Math.PI / 180
                        var l = (marks[i] % 30 === 0) ? _size * 0.05 : _size * 0.03
                        var r0 = _r - 2
                        c.beginPath()
                        c.moveTo(Math.cos(a) * r0, Math.sin(a) * r0)
                        c.lineTo(Math.cos(a) * (r0 - l), Math.sin(a) * (r0 - l))
                        c.stroke()
                    }
                }
            }
            Item {
                anchors.fill:   parent
                rotation:       -_roll
                Shape {
                    width:  _size * 0.07
                    height: _size * 0.06
                    x:      _R - width / 2
                    y:      _R - _r + _size * 0.055
                    ShapePath {
                        fillColor:      _accent
                        strokeColor:    "transparent"
                        startX: _size * 0.035; startY: 0
                        PathLine { x: _size * 0.07; y: _size * 0.06 }
                        PathLine { x: 0;            y: _size * 0.06 }
                        PathLine { x: _size * 0.035; y: 0 }
                    }
                }
            }

            // ---- Aircraft symbol (fixed) ----
            Canvas {
                anchors.fill:   parent
                onWidthChanged: requestPaint()
                onPaint: {
                    var c = getContext("2d")
                    c.reset()
                    c.translate(_R, _R)
                    var s = _r * 2
                    c.lineCap = "round"
                    c.lineJoin = "round"
                    function wings() {
                        c.beginPath()
                        c.moveTo(-s * 0.3, 0);  c.lineTo(-s * 0.1, 0);  c.lineTo(-s * 0.05, s * 0.06)
                        c.moveTo( s * 0.3, 0);  c.lineTo( s * 0.1, 0);  c.lineTo( s * 0.05, s * 0.06)
                        c.stroke()
                    }
                    c.strokeStyle = "black";    c.lineWidth = s * 0.045;  wings()
                    c.strokeStyle = _accent;    c.lineWidth = s * 0.025;  wings()
                    c.fillStyle = _accent
                    c.beginPath()
                    c.arc(0, 0, s * 0.022, 0, Math.PI * 2)
                    c.fill()
                }
            }

            // ---- Compass ring ----
            // Ticks every 10°, longer every 30°: drawn once, rotated with the card
            Canvas {
                anchors.fill:   parent
                rotation:       _cardRotation
                onWidthChanged: requestPaint()
                onPaint: {
                    var c = getContext("2d")
                    c.reset()
                    c.translate(_R, _R)
                    for (var d = 0; d < 360; d += 10) {
                        var a = (d - 90) * Math.PI / 180
                        var major = d % 30 === 0
                        var l = major ? _size * 0.045 : _size * 0.022
                        var r0 = _r + _size * 0.015
                        c.strokeStyle = major ? "white" : Qt.rgba(1, 1, 1, 0.5)
                        c.lineWidth = major ? Math.max(1.5, _size * 0.009) : 1
                        c.beginPath()
                        c.moveTo(Math.cos(a) * r0, Math.sin(a) * r0)
                        c.lineTo(Math.cos(a) * (r0 + l), Math.sin(a) * (r0 + l))
                        c.stroke()
                    }
                }
            }
            // N / E / S / W, kept upright
            Repeater {
                model: [ 0, 90, 180, 270 ]
                QGCLabel {
                    readonly property real _a:  modelData + _cardRotation
                    readonly property real _rr: _R - _size * 0.065
                    // Hidden under the heading box (it names the direction there)
                    readonly property real _fromTop: Math.abs(((_a % 360) + 540) % 360 - 180)
                    opacity:        _fromTop < 22 ? 0 : 1
                    x:              _px(_a, _rr) - width / 2
                    y:              _py(_a, _rr) - height / 2
                    text:           [ qsTr("N"), qsTr("E"), qsTr("S"), qsTr("W") ][modelData / 90]
                    color:          modelData === 0 ? _north : "white"
                    font.bold:      true
                    font.pointSize: _pt(Math.max(9, _size * 0.075))
                }
            }

            // Course over ground: cyan tick on the ring (only while moving)
            Item {
                anchors.fill:   parent
                opacity:        _showCOG && !!vehicle && _groundSpeed >= 0.5 && !isNaN(_cog) ? 1 : 0
                rotation:       _cog + _cardRotation
                Rectangle {
                    width:  Math.max(3, _size * 0.02)
                    height: _size * 0.07
                    radius: width / 2
                    x:      _R - width / 2
                    y:      _R - _r - _size * 0.01 - height
                    color:  _cogColor
                }
            }
            // Next waypoint: green diamond on the ring
            Rectangle {
                readonly property real _a:  _headingToWP + _cardRotation
                readonly property real _rr: _R - _size * 0.065
                opacity:    _showNextWP && !!vehicle && !isNaN(_headingToWP) ? 1 : 0
                width:      _size * 0.06
                height:     width
                x:          _px(_a, _rr) - width / 2
                y:          _py(_a, _rr) - height / 2
                rotation:   45
                color:      _wpColor
                border.color: "#111111"
                border.width: 1
            }
            // Home: orange disk with an "H", on the ring
            Rectangle {
                readonly property real _a:  _headingToHome + _cardRotation
                readonly property real _rr: _R - _size * 0.065
                opacity:    _showHome && _hasHome && !isNaN(_headingToHome) ? 1 : 0
                width:      _size * 0.085
                height:     width
                radius:     width / 2
                x:          _px(_a, _rr) - width / 2
                y:          _py(_a, _rr) - height / 2
                color:      _homeColor
                border.color: "#111111"
                border.width: 1
                QGCLabel {
                    anchors.centerIn:   parent
                    text:               qsTr("H")
                    color:              "black"
                    font.bold:          true
                    font.pointSize:     _pt(Math.max(6, parent.width * 0.68))
                }
            }
            // Wind: blue arrow on the ring at the bearing it comes FROM, pointing inward
            Item {
                anchors.fill:   parent
                opacity:        _showWind && !!vehicle && !isNaN(_windDir) && !isNaN(_windSpeed) && _windSpeed >= 0.5 ? 1 : 0
                rotation:       _windDir + _cardRotation
                Shape {
                    id:     windArrow
                    width:  _size * 0.09
                    height: _size * 0.12
                    x:      _R - width / 2
                    y:      _size * 0.005
                    property real _m: Math.max(1, _size * 0.006)
                    ShapePath {
                        fillColor:      _windColor
                        strokeColor:    "#111111"
                        strokeWidth:    windArrow._m
                        joinStyle:      ShapePath.MiterJoin
                        startX: windArrow.width * 0.35; startY: windArrow._m
                        PathLine { x: windArrow.width * 0.65;           y: windArrow._m }
                        PathLine { x: windArrow.width * 0.65;           y: windArrow.height * 0.5 }
                        PathLine { x: windArrow.width - windArrow._m;   y: windArrow.height * 0.5 }
                        PathLine { x: windArrow.width * 0.5;            y: windArrow.height - windArrow._m }
                        PathLine { x: windArrow._m;                     y: windArrow.height * 0.5 }
                        PathLine { x: windArrow.width * 0.35;           y: windArrow.height * 0.5 }
                        PathLine { x: windArrow.width * 0.35;           y: windArrow._m }
                    }
                }
            }

            // Lubber mark: fixed at the top when heading-up; with north-up it turns to the heading
            Item {
                anchors.fill:   parent
                rotation:       _northUp ? _heading : 0
                Canvas {
                    width:          _size * 0.08
                    height:         _size * 0.065
                    x:              _R - width / 2
                    y:              _R - _r - _size * 0.065
                    onWidthChanged: requestPaint()
                    onPaint: {
                        var c = getContext("2d")
                        c.reset()
                        var m = 1
                        c.beginPath()
                        c.moveTo(m, m)
                        c.lineTo(width - m, m)
                        c.lineTo(width / 2, height - m)
                        c.closePath()
                        c.fillStyle = _accent
                        c.fill()
                        c.strokeStyle = "#111111"
                        c.lineWidth = 1
                        c.stroke()
                    }
                }
            }

            // Heading, on the top edge
            Rectangle {
                id:                         headingBox
                anchors.horizontalCenter:   parent.horizontalCenter
                anchors.verticalCenter:     parent.top
                width:                      headingLabel.implicitWidth + _size * 0.08
                height:                     headingLabel.implicitHeight + _size * 0.03
                radius:                     _size * 0.03
                color:                      Qt.rgba(0.05, 0.06, 0.07, 0.9)
                border.color:               _accent
                border.width:               Math.max(1, _size * 0.008)
                QGCLabel {
                    id:                 headingLabel
                    anchors.centerIn:   parent
                    text: {
                        if (!vehicle) { return qsTr("---°") }
                        var h = Math.round(((_heading % 360) + 360) % 360)
                        return ("00" + h).slice(-3) + "° " + _cardinal(h)
                    }
                    color:              "white"
                    font.bold:          true
                    font.pointSize:     _pt(Math.max(10, _size * 0.08))
                }
            }
        }

        // ---- Home distance and wind speed, in a column to the right of the instrument ----
        Rectangle {
            Layout.preferredWidth:  _readoutsWidth
            Layout.preferredHeight: readouts.height + ScreenTools.defaultFontPixelHeight * 0.7
            Layout.alignment:       Qt.AlignVCenter
            Layout.topMargin:       headingBox.height / 2       // centred on the dial, like the instrument's offset
            radius:                 ScreenTools.defaultFontPixelHeight * 0.4
            color:                  _surface
            visible:                _readoutsShown

            // Invisible widest readings, to size the column (opacity 0: they still lay out)
            Row {
                id:         readoutSizerHome
                opacity:    0
                enabled:    false
                spacing:    ScreenTools.defaultFontPixelWidth * 0.3
                QGCLabel { text: "999"; font.bold: true; font.pointSize: ScreenTools.defaultFontPointSize }
                QGCLabel { text: "m"; font.pointSize: _stripSmall }
            }
            Row {
                id:         readoutSizerWind
                opacity:    0
                enabled:    false
                spacing:    ScreenTools.defaultFontPixelWidth * 0.3
                QGCLabel { text: "88.8"; font.bold: true; font.pointSize: ScreenTools.defaultFontPointSize }
                QGCLabel { text: "m/s"; font.pointSize: _stripSmall }
            }
            Column {
                id:                     readouts
                width:                  parent.width - _readoutPad * 2
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                spacing:                ScreenTools.defaultFontPixelHeight * 0.5

                Column {
                    visible: _showHome
                    width:   parent.width
                    QGCLabel {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text:               qsTr("HOME")
                        color:              _labelTeal
                        font.pointSize:     _stripSmall
                        font.bold:          true
                        font.letterSpacing: 1
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: ScreenTools.defaultFontPixelWidth * 0.3
                        readonly property real   _d:     vehicle ? vehicle.distanceToHome.value : NaN     // app distance units
                        readonly property string _units: vehicle ? vehicle.distanceToHome.units : QGroundControl.unitsConversion.appSettingsHorizontalDistanceUnitsString
                        // From 1 km up in kilometres ("1.2 km"), so the column stays narrow
                        readonly property bool   _km:    _units === "m" && _d >= 1000
                        QGCLabel {
                            id:             homeValue
                            text:           _hasHome && !isNaN(parent._d) ? (parent._km ? (parent._d / 1000).toFixed(1)
                                                                                         : (parent._d < 100 ? parent._d.toFixed(1) : parent._d.toFixed(0))) : "--"
                            color:          _hasHome ? _homeColor : "white"
                            font.bold:      true
                            font.pointSize: ScreenTools.defaultFontPointSize
                        }
                        QGCLabel {
                            anchors.baseline:   homeValue.baseline
                            text:               parent._km ? qsTr("km") : parent._units
                            color:              _dim
                            font.pointSize:     _stripSmall
                        }
                    }
                }
                Column {
                    visible: _showWind
                    width:   parent.width
                    QGCLabel {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text:               qsTr("WIND")
                        color:              _labelTeal
                        font.pointSize:     _stripSmall
                        font.bold:          true
                        font.letterSpacing: 1
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: ScreenTools.defaultFontPixelWidth * 0.3
                        QGCLabel {
                            id:             windValue
                            text:           vehicle && !isNaN(_windSpeed) ? vehicle.wind.speed.valueString : "--"
                            color:          vehicle && !isNaN(_windSpeed) ? _windColor : "white"
                            font.bold:      true
                            font.pointSize: ScreenTools.defaultFontPointSize
                        }
                        QGCLabel {
                            anchors.baseline:   windValue.baseline
                            text:               vehicle ? vehicle.wind.speed.units : QGroundControl.unitsConversion.appSettingsSpeedUnitsString
                            color:              _dim
                            font.pointSize:     _stripSmall
                        }
                    }
                }
            }
        }
    }

    TerrainProgress {
        Layout.fillWidth: true
    }
}
