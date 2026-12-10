/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick 2.12

import QGroundControl               1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Palette       1.0

//-------------------------------------------------------------------------
//-- Toolbar Indicators
Row {
    id:                 indicatorRow
    anchors.top:        parent.top
    anchors.bottom:     parent.bottom
    anchors.margins:    _toolIndicatorMargins
    spacing:            ScreenTools.defaultFontPixelWidth * 1.5

    property var  _activeVehicle:           QGroundControl.multiVehicleManager.activeVehicle
    property real _toolIndicatorMargins:    ScreenTools.defaultFontPixelHeight * 0.66

    QGCPalette { id: qgcPal }

    function dropMessageIndicatorTool() {
        toolIndicatorsRepeater.dropMessageIndicatorTool();
    }

    // App and vehicle indicators in one list, in groups with a thin divider between them:
    // messages (first, right after the flight mode) | links (telemetry, RC) | position (GPS, RTK) |
    // power (battery, temperature) | other
    readonly property var _groupOf: ({
        "TelemetryRSSIIndicator": 0, "RCRSSIIndicator": 0,
        "GPSIndicator": 1, "GPSRTKIndicator": 1,
        "BatteryIndicator": 2, "TemperatureIndicator": 2,
        "MessageIndicator": -1
    })
    function _group(url) {
        var name = url.toString().split("/").pop().replace(".qml", "")
        return _groupOf.hasOwnProperty(name) ? _groupOf[name] : 3
    }
    property var _indicators: {
        var list = []
        var app = QGroundControl.corePlugin.toolBarIndicators
        var veh = _activeVehicle ? _activeVehicle.toolIndicators : []
        for (var i = 0; i < app.length; i++) { list.push({ url: app[i], group: _group(app[i]), order: i }) }
        for (var j = 0; j < veh.length; j++) { list.push({ url: veh[j], group: _group(veh[j]), order: 100 + j }) }
        list.sort(function(x, y) { return x.group !== y.group ? x.group - y.group : x.order - y.order })
        return list
    }
    // Which indicators are shown (they hide themselves through showIndicator)
    property var _shown: []
    function _setShown(index, shown) {
        var list = _shown.slice()
        list[index] = shown
        _shown = list
    }
    // A divider goes before an indicator when the shown indicator before it is in another group
    function _dividerBefore(index) {
        for (var i = index - 1; i >= 0; i--) {
            if (_shown[i]) { return _indicators[i].group !== _indicators[index].group }
        }
        return false
    }

    Repeater {
        id:     toolIndicatorsRepeater
        model:  _indicators

        function dropMessageIndicatorTool() {
            for (var i=0; i<count; i++) {
                var thisTool = itemAt(i).loader;
                if (thisTool.item && thisTool.item.dropMessageIndicator) {
                    thisTool.item.dropMessageIndicator();
                }
            }
        }

        Row {
            anchors.top:        parent.top
            anchors.bottom:     parent.bottom
            spacing:            indicatorRow.spacing
            visible:            _isShown

            property alias loader:   indicatorLoader
            property bool  _isShown: !!indicatorLoader.item && indicatorLoader.item.showIndicator
            on_IsShownChanged:       indicatorRow._setShown(index, _isShown)
            Component.onCompleted:   indicatorRow._setShown(index, _isShown)

            Rectangle {
                visible:                indicatorRow._dividerBefore(index)
                anchors.verticalCenter: parent.verticalCenter
                width:                  1
                height:                 parent.height * 0.6
                color:                  Qt.rgba(1, 1, 1, 0.2)
            }
            Loader {
                id:                 indicatorLoader
                anchors.top:        parent.top
                anchors.bottom:     parent.bottom
                source:             modelData.url
            }
        }
    }

    Repeater {
        model: _activeVehicle ? _activeVehicle.modeIndicators : []
        Loader {
            anchors.top:        parent.top
            anchors.bottom:     parent.bottom
            source:             modelData
            visible:            item.showIndicator
        }
    }
}
