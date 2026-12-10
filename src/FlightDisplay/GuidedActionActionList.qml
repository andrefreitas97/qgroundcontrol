/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QGroundControl.FlightDisplay 1.0

// Always in its slot (dimmed when there is nothing to do), so the buttons below don't move
GuidedToolStripAction {
    text:               _guidedController.actionListTitle
    iconSource:         "/res/action.svg"
    visible:            true
    enabled:            _guidedController.showActionList
    actionID:           _guidedController.actionActionList
}
