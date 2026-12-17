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
import Qt.labs.settings 1.0

import QGroundControl                       1.0
import QGroundControl.Controls              1.0
import QGroundControl.FactSystem            1.0
import QGroundControl.MultiVehicleManager   1.0
import QGroundControl.ScreenTools           1.0
import QGroundControl.Palette               1.0
import MAVLink                              1.0

//-------------------------------------------------------------------------
//-- Battery Indicator
Item {
    id:             _root
    anchors.top:    parent.top
    anchors.bottom: parent.bottom
    width:          batteryIndicatorRow.width

    property bool showIndicator: true

    property var _activeVehicle: QGroundControl.multiVehicleManager.activeVehicle

    // Fallback cell count, used when the battery does not report individual cells.
    // Derived from ArduCopter's MOT_BAT_VOLT_MAX (set to 4.2V x cells for Li-ion/LiPo).
    // 0 means unknown (parameter missing, not yet loaded, or set to 0), in which case total voltage is shown.
    property bool _paramsReady:     _activeVehicle ? _activeVehicle.parameterManager.parametersReady : false
    property Fact _motBatVoltMax:   _paramsReady && controller.parameterExists(-1, "MOT_BAT_VOLT_MAX") ? controller.getParameterFact(-1, "MOT_BAT_VOLT_MAX", false) : null
    property int  batteryCells:     _motBatVoltMax && _motBatVoltMax.rawValue > 0 ? Math.round(_motBatVoltMax.rawValue / 4.2) : 0

    // While connecting (parameters not loaded yet) the cell count above is unknown: use the last one
    // known instead, so the toolbar shows the voltage per cell from the start rather than the pack
    // voltage. Only when it gives a believable cell voltage (2.8 - 4.45 V), so a drone with another
    // pack shows its total voltage until its own parameters arrive.
    Settings {
        id:         batterySettings
        category:   "BatteryIndicator"
        property int lastCells: 0
    }
    onBatteryCellsChanged: {
        if (batteryCells > 0) {
            batterySettings.lastCells = batteryCells
        }
    }
    function _rememberedCells(packVoltage) {
        var cells = batterySettings.lastCells
        if (cells > 0 && !isNaN(packVoltage)) {
            var cellVoltage = packVoltage / cells
            if (cellVoltage >= 2.8 && cellVoltage <= 4.45) {
                return cells
            }
        }
        return 0
    }

    FactPanelController { id: controller }

    Row {
        id:             batteryIndicatorRow
        anchors.top:    parent.top
        anchors.bottom: parent.bottom

        Loader {
            anchors.top:        parent.top
            anchors.bottom:     parent.bottom
            sourceComponent:    batteryVisual
            active:             battery !== undefined

            property var battery: _activeVehicle && _activeVehicle.batteries.count ? _activeVehicle.batteries.get(0) : undefined
        }

    }

    MouseArea {
        anchors.fill:   parent
        onClicked: {
            mainWindow.showIndicatorPopup(_root, batteryPopup)
        }
    }

    Component {
        id: batteryVisual

        Row {
            anchors.top:    parent.top
            anchors.bottom: parent.bottom

            function getBatteryColor() {
                switch (battery.chargeState.rawValue) {
                // Bright colours: the fly view toolbar is dark in both colour schemes
                case MAVLink.MAV_BATTERY_CHARGE_STATE_OK:
                    return "#40c463"
                case MAVLink.MAV_BATTERY_CHARGE_STATE_LOW:
                    return "#ff9f43"
                case MAVLink.MAV_BATTERY_CHARGE_STATE_CRITICAL:
                case MAVLink.MAV_BATTERY_CHARGE_STATE_EMERGENCY:
                case MAVLink.MAV_BATTERY_CHARGE_STATE_FAILED:
                case MAVLink.MAV_BATTERY_CHARGE_STATE_UNHEALTHY:
                    return "#ff6b5e"
                default:
                    return "white"
                }
            }

            function getCellVoltageText() {
                // Prefer the real cell count from cell monitoring, then the parameter-derived count, then
                // (while connecting) the last count known
                var cells = battery.cellCount.rawValue > 0 ? battery.cellCount.rawValue
                          : (batteryCells > 0 ? batteryCells : _rememberedCells(battery.voltage.rawValue))
                if (cells > 0) {
                    return (battery.voltage.value/cells).toFixed(2).toString() + battery.voltage.units
                }
                // Cell count unknown: show total pack voltage instead
                return battery.voltage.valueString + battery.voltage.units
            }

            // Current draw, one decimal to keep the toolbar short ("" when the battery does not report it)
            function getCurrentText() {
                return isNaN(battery.current.rawValue) ? "" : battery.current.rawValue.toFixed(1) + battery.current.units
            }

            // Two lines to keep the toolbar narrow: charge on top, voltage and current underneath
            function getBatteryText() {
                var percentAvailable = !isNaN(battery.percentRemaining.rawValue)
                var voltageAvailable = !isNaN(battery.voltage.rawValue)
                if (percentAvailable) {
                    return battery.percentRemaining.rawValue > 98.9 ? qsTr("100%") : battery.percentRemaining.valueString + battery.percentRemaining.units
                } else if (voltageAvailable) {
                    return getCellVoltageText()
                } else if (battery.chargeState.rawValue !== MAVLink.MAV_BATTERY_CHARGE_STATE_UNDEFINED) {
                    return battery.chargeState.enumStringValue
                }
                return qsTr("n/a")
            }

            // Voltage goes underneath only when the charge % is on top
            function getDetailVoltageText() {
                return (!isNaN(battery.percentRemaining.rawValue) && !isNaN(battery.voltage.rawValue)) ? getCellVoltageText() : ""
            }

            QGCColoredImage {
                anchors.top:        parent.top
                anchors.bottom:     parent.bottom
                width:              height
                sourceSize.width:   width
                source:             "/qmlimages/Battery.svg"
                fillMode:           Image.PreserveAspectFit
                color:              getBatteryColor()
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter

                QGCLabel {
                    anchors.horizontalCenter:   parent.horizontalCenter
                    text:                       getBatteryText()
                    color:                      getBatteryColor()
                    font.bold:                  true
                    // One line only (nothing underneath): keep the larger size it had before
                    font.pointSize:             detailRow.visible ? ScreenTools.defaultFontPointSize : ScreenTools.mediumFontPointSize
                }
                Row {
                    id:                         detailRow
                    anchors.horizontalCenter:   parent.horizontalCenter
                    spacing:                    ScreenTools.defaultFontPixelWidth / 2
                    // Based on the texts, not the labels' visible: a hidden Row reports its children
                    // as not visible either, so once hidden (no data yet at startup) it never came back
                    visible:                    voltageDetail.text !== "" || currentDetail.text !== ""

                    // Voltage follows the battery state colour, like the charge above
                    QGCLabel {
                        id:             voltageDetail
                        text:           getDetailVoltageText()
                        visible:        text !== ""
                        color:          getBatteryColor()
                        font.pointSize: ScreenTools.smallFontPointSize
                    }
                    // Current is a load reading, not a battery state: normal toolbar colour
                    QGCLabel {
                        id:             currentDetail
                        text:           getCurrentText()
                        visible:        text !== ""
                        color:          "white"
                        font.pointSize: ScreenTools.smallFontPointSize
                    }
                }
            }
        }
    }

    Component {
        id: batteryValuesAvailableComponent

        QtObject {
            property bool functionAvailable:        battery.function.rawValue !== MAVLink.MAV_BATTERY_FUNCTION_UNKNOWN
            property bool temperatureAvailable:     !isNaN(battery.temperature.rawValue)
            property bool currentAvailable:         !isNaN(battery.current.rawValue)
            property bool mahConsumedAvailable:     !isNaN(battery.mahConsumed.rawValue)
            property bool timeRemainingAvailable:   !isNaN(battery.timeRemaining.rawValue)
            property bool chargeStateAvailable:     battery.chargeState.rawValue !== MAVLink.MAV_BATTERY_CHARGE_STATE_UNDEFINED
            property bool cellVoltagesAvailable:    battery.cellCount.rawValue > 0
        }
    }

    // ---- Popup ----
    // Bravo reports no charge %, and three batteries: Bat 0 is the pack (average voltage, sum of the
    // currents) and Bat 1 / Bat 2 are its two current sensors. So the popup leads with the per-cell
    // voltage of Bat 0 on a bar that marks the Low / Critical failsafe voltages (BATT_LOW_VOLT /
    // BATT_CRT_VOLT, which apply to that first battery), then its current, power, consumed, and the
    // other batteries as "current sensors". Values a battery does not report are left out.
    // When Bat 0 reports a charge % (a future Bravo, other models), the % becomes the main figure with
    // a charge bar, and the per-cell voltage moves to a row.
    property Fact _battLowVolt:     _paramsReady && controller.parameterExists(-1, "BATT_LOW_VOLT") ? controller.getParameterFact(-1, "BATT_LOW_VOLT", false) : null
    property Fact _battCrtVolt:     _paramsReady && controller.parameterExists(-1, "BATT_CRT_VOLT") ? controller.getParameterFact(-1, "BATT_CRT_VOLT", false) : null

    function _chargeColor(b) {
        if (!b) return "white"
        switch (b.chargeState.rawValue) {
        case MAVLink.MAV_BATTERY_CHARGE_STATE_OK:           return "#40c463"
        case MAVLink.MAV_BATTERY_CHARGE_STATE_LOW:          return "#ff9f43"
        case MAVLink.MAV_BATTERY_CHARGE_STATE_CRITICAL:
        case MAVLink.MAV_BATTERY_CHARGE_STATE_EMERGENCY:
        case MAVLink.MAV_BATTERY_CHARGE_STATE_FAILED:
        case MAVLink.MAV_BATTERY_CHARGE_STATE_UNHEALTHY:    return "#ff6b5e"
        default:                                            return "white"
        }
    }
    function _chargeTag(b) {
        if (!b) return ""
        switch (b.chargeState.rawValue) {
        case MAVLink.MAV_BATTERY_CHARGE_STATE_OK:           return qsTr("OK")
        case MAVLink.MAV_BATTERY_CHARGE_STATE_LOW:          return qsTr("LOW")
        case MAVLink.MAV_BATTERY_CHARGE_STATE_CRITICAL:     return qsTr("CRITICAL")
        case MAVLink.MAV_BATTERY_CHARGE_STATE_EMERGENCY:    return qsTr("EMERGENCY")
        case MAVLink.MAV_BATTERY_CHARGE_STATE_FAILED:       return qsTr("FAILED")
        case MAVLink.MAV_BATTERY_CHARGE_STATE_UNHEALTHY:    return qsTr("UNHEALTHY")
        default:                                            return ""
        }
    }

    Component {
        id: batteryPopup

        Rectangle {
            id:     battPopup
            width:  ScreenTools.defaultFontPixelWidth * 38
            height: battCol.height
            radius: ScreenTools.defaultFontPixelHeight * 0.5
            color:  Qt.rgba(0.05, 0.06, 0.07, 0.95)
            clip:   true

            readonly property color _teal:      "#003b4a"
            readonly property color _tealLabel: "#7fb6c1"
            readonly property color _dim:       "#9aa0a6"
            readonly property color _orange:    "#ff9f43"
            readonly property color _red:       "#ff6b5e"
            readonly property real  _pad:       ScreenTools.defaultFontPixelWidth * 1.2
            readonly property real  _labelW:    ScreenTools.defaultFontPixelWidth * 14
            // Per-cell scale of the bar, V: 2.5 - 4.2, the usable range of a Li-ion cell (Bravo). Lower
            // when a failsafe voltage is set below 2.5 V/cell, so every mark sits on the bar.
            property real           _barMin: {
                var lowest = 2.5
                if (!isNaN(_crtCell)) lowest = Math.min(lowest, _crtCell)
                if (!isNaN(_lowCell)) lowest = Math.min(lowest, _lowCell)
                return lowest < 2.5 ? Math.floor((lowest - 0.15) * 10) / 10 : 2.5
            }
            readonly property real  _barMax:    4.2

            property var _batteries: _activeVehicle ? _activeVehicle.batteries : null
            // Bat 0 (the pack); the first one reported if there is no id 0
            property var _main: {
                if (!_batteries || _batteries.count === 0) {
                    return null
                }
                for (var i = 0; i < _batteries.count; i++) {
                    if (_batteries.get(i).id.rawValue === 0) {
                        return _batteries.get(i)
                    }
                }
                return _batteries.get(0)
            }
            property int  _cells: {
                if (!_main) return 0
                if (_main.cellCount.rawValue > 0) return _main.cellCount.rawValue
                if (batteryCells > 0) return batteryCells
                return _rememberedCells(_main.voltage.rawValue)
            }
            property real   _packV:     _main ? _main.voltage.rawValue : NaN
            property real   _cellV:     _cells > 0 && !isNaN(_packV) ? _packV / _cells : NaN
            property color  _stateColor: _chargeColor(_main)
            property real   _lowCell:   _battLowVolt && _battLowVolt.rawValue > 0 && _cells > 0 ? _battLowVolt.rawValue / _cells : NaN
            property real   _crtCell:   _battCrtVolt && _battCrtVolt.rawValue > 0 && _cells > 0 ? _battCrtVolt.rawValue / _cells : NaN
            property real   _percent:   _main ? _main.percentRemaining.rawValue : NaN
            property bool   _hasPercent: !isNaN(_percent)
            property bool   _hasTime:   !!_main && !isNaN(_main.timeRemaining.rawValue)

            // Rows for Bat 0: [ label, value ]
            property var _rows: {
                var r = []
                if (!_main) return r
                // With a charge %, the voltage is a row (state colour) instead of the main figure
                if (_hasPercent) {
                    if (!isNaN(_cellV)) {
                        r.push([ qsTr("Per cell"), qsTr("%1 V (%2S)").arg(_cellV.toFixed(2)).arg(_cells), _stateColor ])
                    }
                    if (!isNaN(_packV)) {
                        r.push([ qsTr("Pack voltage"), _packV.toFixed(1) + " V" ])
                    }
                }
                var cur = _main.current.rawValue
                if (!isNaN(cur)) {
                    r.push([ qsTr("Current"), cur.toFixed(1) + " " + _main.current.units ])
                    if (!isNaN(_packV)) {
                        r.push([ qsTr("Power"), Math.round(_packV * cur) + " W" ])
                    }
                }
                if (!isNaN(_main.mahConsumed.rawValue)) {
                    r.push([ qsTr("Consumed"), _main.mahConsumed.valueString + " " + _main.mahConsumed.units ])
                }
                // Time remaining goes beside the % when there is one
                if (_hasTime && !_hasPercent) {
                    r.push([ qsTr("Time remaining"), _main.timeRemainingStr.value ])
                }
                if (!isNaN(_main.temperature.rawValue)) {
                    r.push([ qsTr("Temperature"), _main.temperature.valueString + " " + _main.temperature.units ])
                }
                return r
            }
            // The other batteries (Bravo: the two current sensors): [ label, value ]
            property var _sensorRows: {
                var r = []
                if (!_batteries) return r
                for (var i = 0; i < _batteries.count; i++) {
                    var b = _batteries.get(i)
                    if (b === _main) continue
                    var parts = []
                    if (!isNaN(b.current.rawValue)) parts.push(b.current.rawValue.toFixed(1) + " " + b.current.units)
                    if (!isNaN(b.voltage.rawValue)) parts.push(b.voltage.rawValue.toFixed(1) + " " + b.voltage.units)
                    r.push([ qsTr("Bat %1").arg(b.id.rawValue), parts.length ? parts.join(" · ") : "—" ])
                }
                return r
            }

            Column {
                id:             battCol
                width:          parent.width
                spacing:        ScreenTools.defaultFontPixelHeight * 0.4
                bottomPadding:  battPopup._pad

                // ---- Teal header: title and charge state ----
                Rectangle {
                    width:  parent.width
                    height: battHeader.height + ScreenTools.defaultFontPixelHeight * 0.7
                    color:  battPopup._teal
                    // Rounded top corners like the popup (clip does not clip to a radius), square bottom
                    radius: ScreenTools.defaultFontPixelHeight * 0.5
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
                    RowLayout {
                        id:                     battHeader
                        anchors.left:           parent.left
                        anchors.right:          parent.right
                        anchors.margins:        battPopup._pad
                        anchors.verticalCenter: parent.verticalCenter
                        spacing:                ScreenTools.defaultFontPixelWidth * 0.6
                        QGCLabel {
                            text:               qsTr("BATTERY")
                            color:              "white"
                            font.bold:          true
                            font.letterSpacing: 0.6
                        }
                        Item { Layout.fillWidth: true }
                        // Dot drawn: "●" is missing from the Android font
                        Rectangle {
                            visible:    stateTag.text !== ""
                            width:      ScreenTools.defaultFontPixelHeight * 0.4
                            height:     width
                            radius:     width / 2
                            color:      battPopup._stateColor
                        }
                        QGCLabel {
                            id:             stateTag
                            text:           _chargeTag(battPopup._main)
                            color:          battPopup._stateColor
                            font.bold:      true
                            font.pointSize: ScreenTools.smallFontPointSize
                        }
                    }
                }

                QGCLabel {
                    visible:    !battPopup._main
                    x:          battPopup._pad
                    text:       qsTr("No battery data")
                    color:      battPopup._dim
                }

                // ---- Charge % and time left, with a charge bar (when Bat 0 reports a %) ----
                Row {
                    visible:    battPopup._hasPercent
                    x:          battPopup._pad
                    spacing:    ScreenTools.defaultFontPixelWidth
                    topPadding: ScreenTools.defaultFontPixelHeight * 0.2
                    QGCLabel {
                        id:             percentValue
                        text:           battPopup._hasPercent ? (battPopup._percent > 98.9 ? "100%" : Math.round(battPopup._percent) + "%") : ""
                        color:          battPopup._stateColor
                        font.bold:      true
                        font.pointSize: ScreenTools.largeFontPointSize
                    }
                    QGCLabel {
                        anchors.baseline:   percentValue.baseline
                        visible:            battPopup._hasTime
                        text:               battPopup._hasTime ? qsTr("%1 left").arg(battPopup._main.timeRemainingStr.value) : ""
                        color:              battPopup._dim
                    }
                }
                Item {
                    visible:    battPopup._hasPercent
                    x:          battPopup._pad
                    width:      parent.width - battPopup._pad * 2
                    height:     Math.max(5, Math.round(ScreenTools.defaultFontPixelHeight * 0.4)) + ScreenTools.defaultFontPixelHeight * 0.3
                    Rectangle {
                        width:  parent.width
                        height: Math.max(5, Math.round(ScreenTools.defaultFontPixelHeight * 0.4))
                        radius: height / 2
                        color:  Qt.rgba(1, 1, 1, 0.1)
                    }
                    Rectangle {
                        width:  Math.max(height, parent.width * Math.max(0, Math.min(100, battPopup._percent)) / 100)
                        height: Math.max(5, Math.round(ScreenTools.defaultFontPixelHeight * 0.4))
                        radius: height / 2
                        color:  battPopup._stateColor
                    }
                }

                // ---- Per-cell voltage (pack voltage when the cell count is unknown) ----
                Row {
                    visible:    !!battPopup._main && !battPopup._hasPercent
                    x:          battPopup._pad
                    spacing:    ScreenTools.defaultFontPixelWidth
                    topPadding: ScreenTools.defaultFontPixelHeight * 0.2
                    QGCLabel {
                        id:             heroValue
                        text:           !isNaN(battPopup._cellV) ? battPopup._cellV.toFixed(2) + " V"
                                        : (!isNaN(battPopup._packV) ? battPopup._packV.toFixed(1) + " V" : "—")
                        color:          battPopup._stateColor
                        font.bold:      true
                        font.pointSize: ScreenTools.largeFontPointSize
                    }
                    QGCLabel {
                        anchors.baseline:   heroValue.baseline
                        text:               !isNaN(battPopup._cellV) ? qsTr("per cell (%1S) · %2 V pack").arg(battPopup._cells).arg(battPopup._packV.toFixed(1))
                                                                     : qsTr("pack")
                        color:              battPopup._dim
                    }
                }

                // ---- Bar 3.0 - 4.2 V per cell with the Low / Critical failsafe voltages ----
                Item {
                    id:         voltBar
                    visible:    !isNaN(battPopup._cellV) && !battPopup._hasPercent
                    x:          battPopup._pad
                    width:      parent.width - battPopup._pad * 2
                    height:     ScreenTools.defaultFontPixelHeight * 1.6

                    property real _trackY:  ScreenTools.defaultFontPixelHeight * 0.3
                    property real _trackH:  Math.max(5, Math.round(ScreenTools.defaultFontPixelHeight * 0.4))
                    function xOf(v) {
                        var c = Math.max(battPopup._barMin, Math.min(battPopup._barMax, v))
                        return (c - battPopup._barMin) / (battPopup._barMax - battPopup._barMin) * width
                    }

                    Rectangle {
                        y:      voltBar._trackY
                        width:  parent.width
                        height: voltBar._trackH
                        radius: height / 2
                        color:  Qt.rgba(1, 1, 1, 0.1)
                    }
                    Rectangle {
                        y:      voltBar._trackY
                        width:  Math.max(height, voltBar.xOf(battPopup._cellV))
                        height: voltBar._trackH
                        radius: height / 2
                        color:  battPopup._stateColor
                    }
                    // Critical: label to the left of its mark; Low: to the right (they are close)
                    Repeater {
                        model: [ { v: battPopup._crtCell, label: qsTr("Critical"), color: battPopup._red,    left: true },
                                 { v: battPopup._lowCell, label: qsTr("Low"),      color: battPopup._orange, left: false } ]
                        Item {
                            visible:    !isNaN(modelData.v)
                            x:          voltBar.xOf(modelData.v)
                            width:      1
                            height:     voltBar.height
                            Rectangle {
                                x:      -1
                                y:      voltBar._trackY - ScreenTools.defaultFontPixelHeight * 0.2
                                width:  2
                                height: voltBar._trackH + ScreenTools.defaultFontPixelHeight * 0.4
                                color:  modelData.color
                            }
                            QGCLabel {
                                // Left of the mark, but never past the start of the bar
                                x:              modelData.left ? Math.max(-parent.x, -width - ScreenTools.defaultFontPixelWidth * 0.4) : ScreenTools.defaultFontPixelWidth * 0.5
                                y:              voltBar._trackY + voltBar._trackH + ScreenTools.defaultFontPixelHeight * 0.15
                                text:           modelData.label + " " + (isNaN(modelData.v) ? "" : modelData.v.toFixed(2))
                                color:          modelData.color
                                font.pointSize: ScreenTools.smallFontPointSize * 0.9
                            }
                        }
                    }
                    QGCLabel {
                        anchors.right:  parent.right
                        y:              voltBar._trackY + voltBar._trackH + ScreenTools.defaultFontPixelHeight * 0.15
                        text:           battPopup._barMax.toFixed(2)
                        color:          battPopup._dim
                        font.pointSize: ScreenTools.smallFontPointSize * 0.9
                    }
                }

                // ---- Bat 0 values ----
                Column {
                    x:          battPopup._pad
                    spacing:    ScreenTools.defaultFontPixelHeight * 0.2
                    Repeater {
                        model: battPopup._rows
                        Row {
                            QGCLabel { width: battPopup._labelW; text: modelData[0]; color: battPopup._dim }
                            QGCLabel { text: modelData[1]; color: modelData.length > 2 ? modelData[2] : "white"; font.bold: true }
                        }
                    }
                }

                // ---- The other batteries (Bravo: its two current sensors) ----
                QGCLabel {
                    visible:            battPopup._sensorRows.length > 0
                    x:                  battPopup._pad
                    topPadding:         ScreenTools.defaultFontPixelHeight * 0.3
                    text:               qsTr("CURRENT SENSORS")
                    color:              battPopup._tealLabel
                    font.bold:          true
                    font.pointSize:     ScreenTools.smallFontPointSize
                    font.letterSpacing: 1.2
                }
                Column {
                    x:          battPopup._pad
                    spacing:    ScreenTools.defaultFontPixelHeight * 0.2
                    Repeater {
                        model: battPopup._sensorRows
                        Row {
                            QGCLabel { width: battPopup._labelW; text: modelData[0]; color: battPopup._dim }
                            QGCLabel { text: modelData[1]; color: "white"; font.bold: true }
                        }
                    }
                }
            }
        }
    }
}
