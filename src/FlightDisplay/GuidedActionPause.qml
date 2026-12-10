/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QGroundControl.FlightDisplay 1.0

// Always in its slot (dimmed when it can't be used), highlighted ("Paused") while paused
GuidedToolStripAction {
    text:       active ? qsTr("Paused") : _guidedController.pauseTitle
    iconSource: "/res/pause-mission.svg"
    visible:    true
    enabled:    _guidedController.showPause
    actionID:   _guidedController.actionPause

    property bool active: _guidedController._vehicleArmed && _guidedController._vehiclePaused
}
