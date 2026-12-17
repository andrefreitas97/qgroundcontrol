/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick          2.3
import QtQuick.Controls 1.2

import QGroundControl.FactSystem    1.0
import QGroundControl.FactControls  1.0
import QGroundControl.Controls      1.0
import QGroundControl.Palette       1.0

// Follow Me summary: on / off and where the drone sits relative to the target
// (FOLL_OFS_X forward, FOLL_OFS_Y right, FOLL_OFS_Z NED so height = -FOLL_OFS_Z; see FollowMath.js).
// (The stock summary showed the battery monitor and capacity, copied from the Power summary.)
Item {
    anchors.fill:   parent

    FactPanelController { id: controller; }

    property Fact _followEnabled:   controller.getParameterFact(-1, "FOLL_ENABLE")
    property bool _offsetsAvailable: controller.parameterExists(-1, "FOLL_OFS_X")
    property Fact _offsetX:         controller.getParameterFact(-1, "FOLL_OFS_X", false /* reportMissing */)
    property Fact _offsetY:         controller.getParameterFact(-1, "FOLL_OFS_Y", false /* reportMissing */)
    property Fact _offsetZ:         controller.getParameterFact(-1, "FOLL_OFS_Z", false /* reportMissing */)
    property Fact _offsetType:      controller.getParameterFact(-1, "FOLL_OFS_TYPE", false /* reportMissing */)

    property bool _on:              _followEnabled.rawValue !== 0
    property real _x:               _offsetsAvailable && _offsetX ? _offsetX.rawValue : 0
    property real _y:               _offsetsAvailable && _offsetY ? _offsetY.rawValue : 0
    property real _distance:        Math.sqrt(_x * _x + _y * _y)

    // Side of the target: relative to its heading (FOLL_OFS_TYPE 1), else from north
    function _directionText() {
        if (_distance < 0.5) {
            return qsTr("Above")
        }
        var heading = Math.atan2(_y, _x) * 180 / Math.PI
        heading = (heading + 360) % 360
        if (!_offsetType || _offsetType.rawValue !== 1) {
            return qsTr("%1° from north").arg(Math.round(heading))
        }
        var names = [ qsTr("In front"), qsTr("Front right"), qsTr("Right"), qsTr("Behind right"),
                      qsTr("Behind"), qsTr("Behind left"), qsTr("Left"), qsTr("Front left") ]
        return names[Math.round(heading / 45) % 8]
    }

    Column {
        anchors.fill:       parent

        VehicleSummaryRow {
            labelText: qsTr("Follow")
            valueText: _on ? qsTr("Enabled") : qsTr("Disabled")
        }

        VehicleSummaryRow {
            labelText: qsTr("Distance")
            valueText: Math.round(_distance) + " m"
            visible:   _offsetsAvailable
        }

        VehicleSummaryRow {
            labelText: qsTr("Position")
            valueText: _directionText()
            visible:   _offsetsAvailable
        }

        VehicleSummaryRow {
            labelText: qsTr("Height")
            valueText: _offsetZ ? Math.round(-_offsetZ.rawValue) + " m" : ""
            visible:   _offsetsAvailable
        }
    }
}
