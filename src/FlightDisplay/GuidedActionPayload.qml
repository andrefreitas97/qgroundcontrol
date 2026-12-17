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

// Opens what the selected rear payload uses: the gripper action, or the Eel Tags list (Eel tag
// SDR). Hidden on a Bravo with neither selected, where it had nothing to do.
ToolStripAction {
    property var   activeVehicle:           QGroundControl.multiVehicleManager.activeVehicle
    property bool   _vehiclebravo: activeVehicle ? activeVehicle.droneFamily === "bravo" : false     // from BRD_SERIAL_NUM
    property bool   _vehiclepetrel: activeVehicle ? activeVehicle.droneFamily === "petrel" : false
    // The payload choices are kept by QGC, not the vehicle: each model only reads what it can have
    // (gripper: Bravo; Eel tag SDR: Bravo and Petrel), so a leftover Bravo gripper is ignored on a Petrel
    property bool   _gripper:   _vehiclebravo && QGroundControl.settingsManager.appSettings.payloadgripper.value === true
    property bool   _eelSdr:    (_vehiclebravo || _vehiclepetrel) && QGroundControl.settingsManager.appSettings.payloadEelSdr.value === true
    property var    _eelPanel:  _widgetLayer ? _widgetLayer._eelTagPanel : null
    // For the tool strip's teal "open" state
    property bool   open:       _gripper ? (!!_guidedController.confirmDialog && _guidedController.confirmDialog.visible
                                            && _guidedController.confirmDialog.action === _guidedController.actionGripper)
                                         : (!!_eelPanel && _eelPanel._expanded)

    // The name of the payload it works, as in the Config menu and the vehicle card
    text:       _gripper ? qsTr("Gripper") : (_eelSdr ? qsTr("Eel SDR") : qsTr("Payloads"))
    iconSource: "/res/payload.svg"
    visible:    !!activeVehicle && (_gripper || _eelSdr)
    enabled:    _gripper ? _guidedController.showPayload : (!!_eelPanel && _eelPanel.visible)

    onTriggered: {
        _guidedController.closeAll()

        if (_gripper) {
            _guidedController.confirmAction(_guidedController.actionGripper)
        } else if (_eelSdr && _eelPanel) {
            _eelPanel._expanded = !_eelPanel._expanded
        }
    }
}
