/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QGroundControl.FlightDisplay 1.0

// Highlighted ("Returning…") while the vehicle is in RTL / Smart RTL
GuidedToolStripAction {
    text:       active ? qsTr("Returning…") : _guidedController.rtlTitle
    iconSource: "/res/rtl.svg"
    visible:    true
    enabled:    _guidedController.showRTL
    actionID:   _guidedController.actionRTL

    property bool active: _guidedController._vehicleArmed && _guidedController._vehicleInRTLMode
}
