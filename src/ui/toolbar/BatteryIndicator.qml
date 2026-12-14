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

    Component {
        id: batteryPopup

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
                spacing:            ScreenTools.defaultFontPixelHeight

                QGCLabel {
                    Layout.alignment:   Qt.AlignCenter
                    text:               qsTr("Battery Status")
                    font.family:        ScreenTools.demiboldFontFamily
                }

                RowLayout {
                    spacing: ScreenTools.defaultFontPixelWidth

                    ColumnLayout {
                        Repeater {
                            model: _activeVehicle ? _activeVehicle.batteries : 0

                            ColumnLayout {
                                spacing: 0

                                property var batteryValuesAvailable: nameAvailableLoader.item

                                Loader {
                                    id:                 nameAvailableLoader
                                    sourceComponent:    batteryValuesAvailableComponent

                                    property var battery: object
                                }

                                QGCLabel { text: qsTr("Battery %1").arg(object.id.rawValue) }
                                QGCLabel { text: qsTr("Charge State");                          visible: batteryValuesAvailable.chargeStateAvailable }
                                QGCLabel { text: qsTr("Time Remaining");                        visible: batteryValuesAvailable.timeRemainingAvailable }
                                QGCLabel { text: qsTr("Charge %") }
                                QGCLabel { text: qsTr("Total Voltage") }
                                QGCLabel { text: qsTr("Current");                               visible: batteryValuesAvailable.currentAvailable }
                                QGCLabel { text: qsTr("Lowest Cell");                           visible: batteryValuesAvailable.cellVoltagesAvailable }
                                QGCLabel { text: qsTr("Consumed");                              visible: batteryValuesAvailable.mahConsumedAvailable }
                                QGCLabel { text: qsTr("Temperature");                           visible: batteryValuesAvailable.temperatureAvailable }
                                QGCLabel { text: qsTr("Function");                              visible: batteryValuesAvailable.functionAvailable }
                            }
                        }
                    }

                    ColumnLayout {
                        Repeater {
                            model: _activeVehicle ? _activeVehicle.batteries : 0

                            ColumnLayout {
                                spacing: 0

                                property var batteryValuesAvailable: valueAvailableLoader.item

                                Loader {
                                    id:                 valueAvailableLoader
                                    sourceComponent:    batteryValuesAvailableComponent

                                    property var battery: object
                                }

                                QGCLabel { text: "" }
                                QGCLabel { text: object.chargeState.enumStringValue;                                        visible: batteryValuesAvailable.chargeStateAvailable }
                                QGCLabel { text: object.timeRemainingStr.value;                                             visible: batteryValuesAvailable.timeRemainingAvailable }
                                QGCLabel { text: object.percentRemaining.valueString + " " + object.percentRemaining.units }
                                QGCLabel { text: object.voltage.valueString + " " + object.voltage.units }
                                QGCLabel { text: object.current.valueString + " " + object.current.units;                   visible: batteryValuesAvailable.currentAvailable }
                                QGCLabel { text: object.cellVoltageMin.valueString + " " + object.cellVoltageMin.units + " (" + object.cellCount.rawValue + "S)"; visible: batteryValuesAvailable.cellVoltagesAvailable }
                                QGCLabel { text: object.mahConsumed.valueString + " " + object.mahConsumed.units;           visible: batteryValuesAvailable.mahConsumedAvailable }
                                QGCLabel { text: object.temperature.valueString + " " + object.temperature.units;           visible: batteryValuesAvailable.temperatureAvailable }
                                QGCLabel { text: object.function.enumStringValue;                                           visible: batteryValuesAvailable.functionAvailable }
                            }
                        }
                    }
                }
            }
        }
    }
}
