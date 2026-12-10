/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QGroundControl.FlightDisplay 1.0

// Shares its slot with Takeoff. While the vehicle is landing it stays, highlighted ("Landing…").
GuidedToolStripAction {
    text:       active ? qsTr("Landing…") : _guidedController.landTitle
    message:    _guidedController.landMessage
    iconSource: "/res/land.svg"
    visible:    (_guidedController.showLand || active) && !_guidedController.showTakeoff
    enabled:    _guidedController.showLand
    actionID:   _guidedController.actionLand

    property bool active: _guidedController._vehicleArmed && _guidedController._vehicleInLandMode
}
