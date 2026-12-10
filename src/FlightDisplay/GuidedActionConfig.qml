/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QGroundControl.FlightDisplay 1.0
import QGroundControl 1.0
import QGroundControl.Controls  1.0

import QGroundControl.FactSystem    1.0
import QGroundControl.FactControls  1.0

ToolStripAction {
    property var   activeVehicle:           QGroundControl.multiVehicleManager.activeVehicle
    property bool   _vehiclebravo: activeVehicle ? activeVehicle.droneFamily === "bravo" : false     // from BRD_SERIAL_NUM

    text:       "Config"
    iconSource: "/res/config.svg"
    property bool   _vehiclepetrel: activeVehicle ? activeVehicle.droneFamily === "petrel" : false
    // Petrel too: its Eel tag SDR payload is chosen in this menu (Bravo-only rows are greyed out there)
    visible:     activeVehicle && (_vehiclebravo || _vehiclepetrel)
    enabled:    _guidedController.showConfig

    onTriggered: {
        _guidedController.closeAll()
        _widgetLayer._configMenu.createObject(mainWindow).open()
    }
}
