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

    Component {
        id: temperaturePopup

        Rectangle {
            width:          mainLayout.width   + mainLayout.anchors.margins * 2
            height:         mainLayout.height  + mainLayout.anchors.margins * 2
            radius:         ScreenTools.defaultFontPixelHeight / 2
            color:          qgcPal.window
            border.color:   qgcPal.text

            ColumnLayout {
                id:                 mainLayout
                anchors.margins:    ScreenTools.defaultFontPixelWidth
                anchors.top:        parent.top
                anchors.right:      parent.right
                spacing:            ScreenTools.defaultFontPixelHeight / 2

                QGCLabel {
                    Layout.alignment:   Qt.AlignCenter
                    text:               qsTr("Temperatures")
                    font.family:        ScreenTools.demiboldFontFamily
                }

                // ---- ESCs, two per row ------------------------------------------------
                QGCLabel {
                    text:           qsTr("ESC")
                    visible:        _escCount > 0
                    color:          qgcPal.colorGrey
                    font.pointSize: ScreenTools.smallFontPointSize
                }
                GridLayout {
                    columns:        2
                    columnSpacing:  ScreenTools.defaultFontPixelWidth * 3
                    rowSpacing:     0
                    visible:        _escCount > 0

                    Repeater {
                        model: _escIndexes

                        RowLayout {
                            spacing: ScreenTools.defaultFontPixelWidth

                            property var fact: escFact(modelData)

                            QGCLabel {
                                Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 7
                                text:                   qsTr("ESC %1").arg(modelData + 1)
                            }
                            QGCLabel {
                                Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 6
                                horizontalAlignment:    Text.AlignRight
                                text:                   fact ? tempTextC(fact.rawValue) : "--"
                                color:                  fact ? levelColor(level(fact.rawValue, escLimits)) : qgcPal.text
                                font.bold:              fact ? level(fact.rawValue, escLimits) > 0 : false
                            }
                        }
                    }
                }

                // ---- IMUs and barometers (only the ones that report) -------------------
                QGCLabel {
                    text:           qsTr("IMU / Baro")
                    visible:        !isNaN(_maxImu) || !isNaN(_maxBaro)
                    color:          qgcPal.colorGrey
                    font.pointSize: ScreenTools.smallFontPointSize
                }
                GridLayout {
                    columns:        2
                    columnSpacing:  ScreenTools.defaultFontPixelWidth * 3
                    rowSpacing:     0
                    visible:        !isNaN(_maxImu) || !isNaN(_maxBaro)

                    Repeater {
                        model: _imuSensors.concat(_baroSensors)

                        RowLayout {
                            spacing: ScreenTools.defaultFontPixelWidth
                            visible: !isNaN(sensorValue(modelData))

                            QGCLabel {
                                Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 7
                                text:                   modelData.label
                            }
                            QGCLabel {
                                Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 6
                                horizontalAlignment:    Text.AlignRight
                                text:                   tempTextC(sensorValue(modelData))
                                color:                  levelColor(level(sensorValue(modelData), modelData.limits))
                                font.bold:              level(sensorValue(modelData), modelData.limits) > 0
                            }
                        }
                    }
                }

                QGCLabel {
                    // Fixed width: binding it to the layout's own width would loop
                    Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 34
                    wrapMode:               Text.WordWrap
                    color:                  qgcPal.colorGrey
                    font.pointSize:         ScreenTools.smallFontPointSize
                    text:                   qsTr("Yellow / amber / red: ESC and baro %1 / %2 / %3 °C, IMU %4 / %5 / %6 °C")
                                            .arg(escLimits[0]).arg(escLimits[1]).arg(escLimits[2])
                                            .arg(imuLimits[0]).arg(imuLimits[1]).arg(imuLimits[2])
                }
            }
        }
    }
}
