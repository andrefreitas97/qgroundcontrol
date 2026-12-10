/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQml.Models 2.12

import QGroundControl           1.0
import QGroundControl.Controls  1.0

// Fly view tool strip buttons, in groups: flight (takeoff / land, return, pause, action),
// Bravo (payloads, config), then checklist and Plan at the bottom, away from the flight buttons.
// `groupStart: true` puts a divider above the button (see FlyViewToolStrip).
ToolStripActionList {
    id: _root

    signal displayPreFlightChecklist

    model: [
        GuidedActionTakeoff { },
        GuidedActionLand { },
        GuidedActionRTL { },
        GuidedActionPause { },
        GuidedActionActionList { },
        GuidedActionPayload { property bool groupStart: true },
        GuidedActionConfig { },
        PreFlightCheckListShowAction {
            property bool groupStart: true
            onTriggered: displayPreFlightChecklist()
        },
        ToolStripAction {
            property bool groupStart: true
            text:           qsTr("Plan")
            iconSource:     "/qmlimages/Plan.svg"
            onTriggered:    mainWindow.showPlanView()
        }
    ]
}
