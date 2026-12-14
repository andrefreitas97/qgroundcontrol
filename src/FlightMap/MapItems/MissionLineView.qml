/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick          2.3
import QtLocation       5.3
import QtPositioning    5.3

import QGroundControl           1.0
import QGroundControl.Palette   1.0

/// The MissionLineView control is used to add lines between mission items
MapItemView {
    property bool showSpecialVisual: false
    property bool casing:            false      ///< true: the dark edge drawn under the white mission line
    delegate: MapPolyline {
        // SENTINELA style: white line on a dark edge (a second MissionLineView with casing: true)
        line.width: casing ? 7 : 3
        // Note: Special visuals for ROI are hacked out for now since they are not working correctly
        line.color: casing ? Qt.rgba(0, 0, 0, 0.45) :
                        (_terrainCollision ? "red" : "white")
        z:          QGroundControl.zOrderWaypointLines - (casing ? 0.1 : 0)
        path:       object && object.coordinate1.isValid && object.coordinate2.isValid ? [ object.coordinate1, object.coordinate2 ] : []

        property bool _terrainCollision:    object && object.terrainCollision
        property bool _showSpecialVisual:   object && showSpecialVisual && object.specialVisual
    }
}
