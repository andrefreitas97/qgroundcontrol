/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick          2.11
import QtQuick.Layouts  1.11

import QGroundControl                       1.0
import QGroundControl.Controls              1.0
import QGroundControl.MultiVehicleManager   1.0
import QGroundControl.ScreenTools           1.0
import QGroundControl.Palette               1.0

//-------------------------------------------------------------------------
//-- Temperature Indicator
// Toolbar: thermometer coloured by the worst temperature, hottest ESC on top ("ESC 72°") and
// underneath the barometer ("Baro 58°", usually the hottest board sensor) or the IMU ("IMU 52°"),
// whichever is closer to its limit. Popup: every ESC, IMU and barometer temperature.
// Only shown while the vehicle reports ESC telemetry or board temperatures.
Item {
    id:             _root
    anchors.top:    parent.top
    anchors.bottom: parent.bottom
    width:          indicatorRow.width

    property bool showIndicator: _escCount > 0 || !isNaN(_maxImu) || !isNaN(_maxBaro)

    // ---- Thresholds (°C): yellow, amber, red -------------------------------------
    readonly property var escLimits:    [ 80, 90, 100 ]
    readonly property var baroLimits:   escLimits
    // IMU chips are usually rated to about 85 °C
    readonly property var imuLimits:    [ 60, 70, 80 ]

    property var    _activeVehicle: QGroundControl.multiVehicleManager.activeVehicle
    property var    _esc:           _activeVehicle ? _activeVehicle.escStatus   : null
    property var    _temp:          _activeVehicle ? _activeVehicle.temperature : null
    // Bit 0 = ESC 1-4, bit 1 = ESC 5-8, bit 2 = ESC 9-12 reporting (blocks silent for 3 s are dropped)
    property int    _escMask:       _esc ? _esc.reportingMask : 0

    readonly property var _escFactNames: [ "temperatureFirst", "temperatureSecond", "temperatureThird", "temperatureFourth",
                                           "temperatureFifth", "temperatureSixth", "temperatureSeventh", "temperatureEight",
                                           "temperatureNinth", "temperatureTenth", "temperatureEleventh", "temperatureTwelfth" ]

    // ESC numbers (0-based) whose telemetry block is reporting
    property var _escIndexes: {
        var list = []
        for (var i = 0; i < 12; i++) {
            if (_escMask & (1 << Math.floor(i / 4))) {
                list.push(i)
            }
        }
        return list
    }
    property int  _escCount: _escIndexes.length

    // Sensors shown in the popup: { label, fact, limits }
    // Board sensors: { label, fact, limits }, all from the Temperature fact group (NaN until reported)
    property var _imuSensors: _temp ? [
        { label: qsTr("IMU 1"),  fact: _temp.imuTemp1,      limits: imuLimits },
        { label: qsTr("IMU 2"),  fact: _temp.imuTemp2,      limits: imuLimits },
        { label: qsTr("IMU 3"),  fact: _temp.imuTemp3,      limits: imuLimits }
    ] : []
    property var _baroSensors: _temp ? [
        { label: qsTr("Baro 1"), fact: _temp.temperature1,  limits: baroLimits },
        { label: qsTr("Baro 2"), fact: _temp.temperature2,  limits: baroLimits },
        { label: qsTr("Baro 3"), fact: _temp.temperature3,  limits: baroLimits }
    ] : []

    function escFact(i) { return _esc ? _esc[_escFactNames[i]] : null }

    function sensorValue(sensor) {
        return sensor && sensor.fact ? sensor.fact.rawValue : NaN
    }

    function _maxOf(values) {
        var m = NaN
        for (var i = 0; i < values.length; i++) {
            var v = values[i]
            if (!isNaN(v) && (isNaN(m) || v > m)) {
                m = v
            }
        }
        return m
    }

    property real _maxEsc:  _maxOf(_escIndexes.map(function(i) { var f = escFact(i); return f ? f.rawValue : NaN }))
    property real _maxImu:  _maxOf(_imuSensors.map(sensorValue))
    property real _maxBaro: _maxOf(_baroSensors.map(sensorValue))

    // -1 no data, 0 normal, 1 yellow, 2 amber, 3 red
    function level(value, limits) {
        if (isNaN(value)) return -1
        if (value >= limits[2]) return 3
        if (value >= limits[1]) return 2
        if (value >= limits[0]) return 1
        return 0
    }
    // Toolbar line colours: bright, the fly view toolbar is dark in both colour schemes
    function barLevelColor(lvl) {
        switch (lvl) {
        case 3:  return "#ff6b5e"
        case 2:  return "#ff9f43"
        case 1:  return "#f5c800"
        default: return "white"
        }
    }
    function levelColor(lvl) {
        switch (lvl) {
        case 3:  return qgcPal.colorRed
        case 2:  return qgcPal.colorOrange
        case 1:  return "#f5c800"
        default: return qgcPal.buttonText
        }
    }
    function tempText(value) { return isNaN(value) ? "--" : Math.round(value) + "°" }
    function tempTextC(value) { return isNaN(value) ? "--" : Math.round(value) + " °C" }

    property int _escLevel:   level(_maxEsc,  escLimits)
    property int _imuLevel:   level(_maxImu,  imuLimits)
    property int _baroLevel:  level(_maxBaro, baroLimits)
    property int _worstLevel: Math.max(_escLevel, _imuLevel, _baroLevel, 0)

    // Second toolbar line: the barometer (usually the hottest) unless the IMU is closer to its limit
    property bool _boardIsBaro: !isNaN(_maxBaro) && (isNaN(_maxImu) || _baroLevel >= _imuLevel)

    QGCPalette { id: qgcPal }

    Row {
        id:             indicatorRow
        anchors.top:    parent.top
        anchors.bottom: parent.bottom
        spacing:        ScreenTools.defaultFontPixelWidth / 4

        QGCColoredImage {
            anchors.top:        parent.top
            anchors.bottom:     parent.bottom
            width:              height
            sourceSize.width:   width
            source:             "/qmlimages/Thermometer.svg"
            fillMode:           Image.PreserveAspectFit
            color:              barLevelColor(_worstLevel)
        }

        // Each value next to its name: "ESC 38°" (value bold) on top, "IMU 41°" / "Baro 58°" dimmed
        // underneath. Without ESC telemetry, the board sensor alone on one line. A value turns to
        // its warning colour when hot.
        Column {
            anchors.verticalCenter: parent.verticalCenter

            readonly property real  _boardValue:    _boardIsBaro ? _maxBaro : _maxImu
            readonly property int   _boardLevel:    _boardIsBaro ? _baroLevel : _imuLevel
            readonly property bool  _hasBoard:      !isNaN(_maxImu) || !isNaN(_maxBaro)
            readonly property string _boardName:    _boardIsBaro ? qsTr("Baro") : qsTr("IMU")
            readonly property color _dim:           Qt.rgba(1, 1, 1, 0.6)
            readonly property bool  _hasEsc:        _escCount > 0

            // Top: ESC (or the board sensor when there is no ESC telemetry)
            Row {
                spacing: ScreenTools.defaultFontPixelWidth * 0.4
                QGCLabel {
                    anchors.baseline:   topValue.baseline
                    text:               parent.parent._hasEsc ? qsTr("ESC") : parent.parent._boardName
                    color:              parent.parent._dim
                    font.pointSize:     ScreenTools.smallFontPointSize
                    font.bold:          true
                }
                QGCLabel {
                    id:             topValue
                    text:           tempText(parent.parent._hasEsc ? _maxEsc : parent.parent._boardValue)
                    color:          barLevelColor(parent.parent._hasEsc ? _escLevel : parent.parent._boardLevel)
                    font.bold:      true
                }
            }
            // Bottom: the board sensor, when the top line is the ESC
            QGCLabel {
                id:             boardLine
                visible:        parent._hasEsc && parent._hasBoard
                text:           parent._boardName + " " + tempText(parent._boardValue)
                color:          parent._boardLevel > 0 ? barLevelColor(parent._boardLevel) : parent._dim
                font.pointSize: ScreenTools.smallFontPointSize
            }
        }
    }

    MouseArea {
        anchors.fill:   parent
        onClicked:      mainWindow.showIndicatorPopup(_root, temperaturePopup)
    }

    // ---- Popup: column chart. ESC, IMU and baro groups side by side, one bar per sensor coloured by
    //      its level, the warm / hot / too-hot limits as dashed lines; values above the chart (clear of
    //      the lines), sensor numbers underneath. Only the sensors that report are shown. ----
    readonly property var _levelTags: [ qsTr("NORMAL"), qsTr("WARM"), qsTr("HOT"), qsTr("TOO HOT") ]
    readonly property var _barColors: [ "#40c463", "#f5c800", "#ff9f43", "#ff6b5e" ]
    // Which sensors report, as a string: "0,1,2,...|110|100" (ESC numbers | IMU flags | baro flags).
    // The chart's layout is built from this string only, so it is rebuilt when a sensor starts or
    // stops reporting, not on every temperature update (rebuilding it each time made the dashed
    // limit lines blink). The bars and values read the temperatures live (_valueOf).
    property string _layoutKey: _escIndexes.join(",") + "|"
                                + _imuSensors.map(function(x)  { return isNaN(sensorValue(x)) ? "0" : "1" }).join("") + "|"
                                + _baroSensors.map(function(x) { return isNaN(sensorValue(x)) ? "0" : "1" }).join("")
    function _valueOf(item) {
        if (item.kind === "esc") {
            var f = escFact(item.idx)
            return f ? f.rawValue : NaN
        }
        return sensorValue(item.kind === "imu" ? _imuSensors[item.idx] : _baroSensors[item.idx])
    }
    // The header uses _worstLevel (above), the same level as the toolbar thermometer

    Component {
        id: temperaturePopup

        Rectangle {
            id:     tempPopup
            width:  Math.max(groupsRow.width, ScreenTools.defaultFontPixelWidth * 30) + _pad * 2
            height: tempCol.height
            radius: ScreenTools.defaultFontPixelHeight * 0.5
            color:  Qt.rgba(0.05, 0.06, 0.07, 0.95)
            clip:   true

            readonly property color _teal:      "#003b4a"
            readonly property color _tealLabel: "#7fb6c1"
            readonly property color _dim:       "#9aa0a6"
            readonly property real  _pad:       ScreenTools.defaultFontPixelWidth * 1.2
            readonly property real  _colW:      ScreenTools.defaultFontPixelWidth * 3.4
            readonly property real  _colGap:    ScreenTools.defaultFontPixelWidth * 0.6
            readonly property real  _chartH:    ScreenTools.defaultFontPixelHeight * 4.5

            Column {
                id:             tempCol
                width:          parent.width
                spacing:        ScreenTools.defaultFontPixelHeight * 0.5
                bottomPadding:  tempPopup._pad

                // ---- Teal header: title and the worst level ----
                Rectangle {
                    width:  parent.width
                    height: tempHeader.height + ScreenTools.defaultFontPixelHeight * 0.7
                    color:  tempPopup._teal
                    // Rounded top corners like the popup (clip does not clip to a radius), square bottom
                    radius: ScreenTools.defaultFontPixelHeight * 0.5
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
                    RowLayout {
                        id:                     tempHeader
                        anchors.left:           parent.left
                        anchors.right:          parent.right
                        anchors.margins:        tempPopup._pad
                        anchors.verticalCenter: parent.verticalCenter
                        spacing:                ScreenTools.defaultFontPixelWidth * 0.6
                        QGCLabel {
                            text:               qsTr("TEMPERATURES")
                            color:              "white"
                            font.bold:          true
                            font.letterSpacing: 0.6
                        }
                        Item { Layout.fillWidth: true }
                        // Dot drawn: "●" is missing from the Android font
                        Rectangle {
                            visible:    _worstLevel >= 0
                            width:      ScreenTools.defaultFontPixelHeight * 0.4
                            height:     width
                            radius:     width / 2
                            color:      _barColors[Math.max(0, _worstLevel)]
                        }
                        QGCLabel {
                            visible:        _worstLevel >= 0
                            text:           _levelTags[Math.max(0, _worstLevel)]
                            color:          _barColors[Math.max(0, _worstLevel)]
                            font.bold:      true
                            font.pointSize: ScreenTools.smallFontPointSize
                        }
                    }
                }

                // ---- Groups ----
                Row {
                    id:         groupsRow
                    x:          tempPopup._pad
                    spacing:    ScreenTools.defaultFontPixelWidth * 2.2
                    topPadding: ScreenTools.defaultFontPixelHeight * 0.2

                    Repeater {
                        // { title, limits, items: [ { label, kind, idx } ] }, from _layoutKey only
                        model: {
                            var parts = _layoutKey.split("|")
                            var groups = []
                            if (parts[0] !== "") {
                                groups.push({ title: qsTr("ESC"), limits: escLimits,
                                              items: parts[0].split(",").map(function(i) { return { label: String(Number(i) + 1), kind: "esc", idx: Number(i) } }) })
                            }
                            var sensorItems = function(flags, kind) {
                                var items = []
                                for (var i = 0; i < flags.length; i++) {
                                    if (flags[i] === "1") {
                                        items.push({ label: String(items.length + 1), kind: kind, idx: i })
                                    }
                                }
                                return items
                            }
                            var imuItems = sensorItems(parts[1] || "", "imu")
                            if (imuItems.length > 0) {
                                groups.push({ title: qsTr("IMU"), limits: imuLimits, items: imuItems })
                            }
                            var baroItems = sensorItems(parts[2] || "", "baro")
                            if (baroItems.length > 0) {
                                groups.push({ title: qsTr("BARO"), limits: baroLimits, items: baroItems })
                            }
                            return groups
                        }

                        Column {
                            id:         groupCol
                            spacing:    ScreenTools.defaultFontPixelHeight * 0.2

                            property var    _group:     modelData
                            property real   _top:       _group.limits[2] + 10       // top of the scale, °C
                            property real   _w:         _group.items.length * tempPopup._colW + (_group.items.length - 1) * tempPopup._colGap
                            function yOf(v) {
                                var c = Math.max(0, Math.min(_top, v))
                                return tempPopup._chartH - c / _top * tempPopup._chartH
                            }

                            QGCLabel {
                                text:               groupCol._group.title
                                color:              tempPopup._tealLabel
                                font.bold:          true
                                font.pointSize:     ScreenTools.smallFontPointSize
                                font.letterSpacing: 1.2
                            }

                            // Values, above the chart
                            Row {
                                spacing: tempPopup._colGap
                                Repeater {
                                    model: groupCol._group.items
                                    QGCLabel {
                                        width:                  tempPopup._colW
                                        horizontalAlignment:    Text.AlignHCenter
                                        property int _lvl:      level(_valueOf(modelData), groupCol._group.limits)
                                        text:                   tempText(_valueOf(modelData))
                                        color:                  _lvl > 0 ? _barColors[_lvl] : "white"
                                        font.bold:              true
                                        font.pointSize:         ScreenTools.smallFontPointSize
                                    }
                                }
                            }

                            // Chart: limit lines and bars
                            Item {
                                width:  groupCol._w
                                height: tempPopup._chartH

                                Canvas {
                                    anchors.fill:   parent
                                    property var    _limits: groupCol._group.limits
                                    on_LimitsChanged: requestPaint()
                                    onWidthChanged:   requestPaint()
                                    onPaint: {
                                        var c = getContext("2d")
                                        c.reset()
                                        var colors = [ _barColors[1], _barColors[2], _barColors[3] ]
                                        var dash = Math.max(3, ScreenTools.defaultFontPixelWidth * 0.5)
                                        c.lineWidth = 1
                                        c.globalAlpha = 0.75
                                        for (var i = 0; i < 3; i++) {
                                            var y = Math.round(groupCol.yOf(_limits[i])) + 0.5
                                            c.strokeStyle = colors[i]
                                            c.beginPath()
                                            for (var x = 0; x < width; x += dash * 2) {
                                                c.moveTo(x, y)
                                                c.lineTo(Math.min(width, x + dash), y)
                                            }
                                            c.stroke()
                                        }
                                    }
                                }

                                Row {
                                    anchors.bottom: parent.bottom
                                    spacing:        tempPopup._colGap
                                    Repeater {
                                        model: groupCol._group.items
                                        Rectangle {
                                            anchors.bottom: parent.bottom
                                            width:          tempPopup._colW
                                            height:         isNaN(_valueOf(modelData)) ? 0 : Math.max(2, tempPopup._chartH - groupCol.yOf(_valueOf(modelData)))
                                            radius:         ScreenTools.defaultFontPixelHeight * 0.15
                                            opacity:        0.9
                                            color:          _barColors[Math.max(0, level(_valueOf(modelData), groupCol._group.limits))]
                                            // Square bottom corners
                                            Rectangle {
                                                anchors.bottom: parent.bottom
                                                width:          parent.width
                                                height:         Math.min(parent.height, parent.radius)
                                                color:          parent.color
                                            }
                                        }
                                    }
                                }
                            }

                            // Sensor numbers
                            Row {
                                spacing: tempPopup._colGap
                                Repeater {
                                    model: groupCol._group.items
                                    QGCLabel {
                                        width:                  tempPopup._colW
                                        horizontalAlignment:    Text.AlignHCenter
                                        text:                   modelData.label
                                        color:                  tempPopup._dim
                                        font.pointSize:         ScreenTools.smallFontPointSize
                                    }
                                }
                            }
                        }
                    }
                }

                // Colour key
                QGCLabel {
                    x:                  tempPopup._pad
                    width:              parent.width - tempPopup._pad * 2
                    wrapMode:           Text.WordWrap
                    textFormat:         Text.StyledText
                    color:              tempPopup._dim
                    font.pointSize:     ScreenTools.smallFontPointSize
                    text:               qsTr("<font color=\"%1\">Warm</font> / <font color=\"%2\">hot</font> / <font color=\"%3\">too hot</font>: ESC and baro %4 / %5 / %6 °C, IMU %7 / %8 / %9 °C")
                                        .arg(_barColors[1]).arg(_barColors[2]).arg(_barColors[3])
                                        .arg(escLimits[0]).arg(escLimits[1]).arg(escLimits[2])
                                        .arg(imuLimits[0]).arg(imuLimits[1]).arg(imuLimits[2])
                }
            }
        }
    }
}
