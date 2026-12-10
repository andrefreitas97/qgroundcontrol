/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QGroundControl.FlightDisplay 1.0

// Shares its slot with Land: Takeoff on the ground, Land once armed / flying
GuidedToolStripAction {
    text:       _guidedController.takeoffTitle
    iconSource: "/res/takeoff.svg"
    visible:    !_landInSlot
    enabled:    _guidedController.showTakeoff
    actionID:   _guidedController.actionTakeoff

    // Same as GuidedActionLand.visible
    property bool _landInSlot: (_guidedController.showLand || (_guidedController._vehicleArmed && _guidedController._vehicleInLandMode)) && !_guidedController.showTakeoff
}
