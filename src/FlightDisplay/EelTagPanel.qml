/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick          2.12
import QtQuick.Layouts  1.12

import QGroundControl               1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Controls      1.0
import QGroundControl.Palette       1.0

// Eel tag detections from the Bravo SDR payload (Vehicle.eelTags, fed by the RF_* values the
// payload's Raspberry Pi sends). Shown on a Bravo when "Eel Tag SDR" is the rear payload in
// Payload settings. The header shows the
// number of tags and the noise level, and flashes on each detection; tap it to open the list.
// "Show on map" marks each tag on the map where its strongest ping was heard (FlyViewMap).
Rectangle {
    id:         _root
    width:      _expanded ? _tableWidth + _pad * 2 : header.implicitWidth + _pad * 2
    height:     content.height + _pad * 2
    radius:     ScreenTools.defaultFontPixelHeight / 3
    color:      Qt.rgba(qgcPal.window.r, qgcPal.window.g, qgcPal.window.b, 0.75)
    border.color: _recent ? qgcPal.colorGreen : "transparent"
    border.width: 2
    visible:    _payloadSelected && !!_tracker && _activeVehicle.droneFamily === "bravo"

    property var    _activeVehicle: QGroundControl.multiVehicleManager.activeVehicle
    property var    _tracker:       _activeVehicle ? _activeVehicle.eelTags : null
    property bool   _payloadSelected: QGroundControl.settingsManager.appSettings.payloadEelSdr.value
    property var    _tagModel:      _tracker ? _tracker.tagModel : null    // updated row by row: scrolling keeps its place
    property int    _tagCount:      _tracker ? _tracker.tagCount : 0
    property bool   _expanded:      false
    property real   _now:           Date.now()
    property bool   _recent:        !!_tracker && _tracker.lastDetectionMs > 0 && _now - _tracker.lastDetectionMs < kRecentMs

    property real   _pad:           ScreenTools.defaultFontPixelWidth * 0.75
    property real   _cw:            ScreenTools.defaultFontPixelWidth      // column unit
    property real   _rowH:          ScreenTools.defaultFontPixelHeight * 1.5
    property real   _tableWidth:    _cw * 54
    property int    _maxRows:       6

    readonly property real kRecentMs: 5000      // highlight a tag heard within this time

    QGCPalette { id: qgcPal; colorGroupEnabled: true }

    // Refreshes "last heard" and the highlights; runs only while the panel is shown
    Timer {
        interval:   1000
        repeat:     true
        running:    _root.visible
        onTriggered: _now = Date.now()
    }
    Connections {
        target:         _tracker
        ignoreUnknownSignals: true
        onTagDetected:  _now = Date.now()
    }

    function _fmtLevel(v) {
        return isNaN(v) ? "—" : v.toFixed(1)
    }
    function _fmtFreq(v) {
        if (isNaN(v))  return "—"
        if (v >= 1e6)  return (v / 1e6).toFixed(3) + " MHz"
        return (Math.round(v * 1000) / 1000).toString()
    }
    function _fmtAgo(ms) {
        var s = Math.max(0, Math.round((_now - ms) / 1000))
        if (s < 60)   return qsTr("%1 s").arg(s)
        if (s < 3600) return qsTr("%1 min").arg(Math.floor(s / 60))
        return qsTr("%1 h").arg(Math.floor(s / 3600))
    }

    Column {
        id:                 content
        anchors.left:       parent.left
        anchors.top:        parent.top
        anchors.margins:    _pad
        spacing:            _pad

        // ---- Header: always shown; tap to open / close the list ----
        RowLayout {
            id:         header
            spacing:    _cw

            QGCLabel {
                text:           qsTr("EEL TAGS")
                font.bold:      true
            }
            QGCLabel {
                text:           _tracker ? _tracker.tagCount : 0
                font.bold:      true
                color:          _recent ? qgcPal.colorGreen : qgcPal.text
            }
            QGCLabel {
                visible:        _recent
                text:           _tracker ? qsTr("Tag %1").arg(_tracker.lastTag) : ""
                color:          qgcPal.colorGreen
                font.bold:      true
            }
            QGCLabel {
                text:           qsTr("Noise %1").arg(_tracker ? _fmtLevel(_tracker.noise) : "—")
                font.pointSize: ScreenTools.smallFontPointSize
            }
            QGCLabel {
                text:           _expanded ? "▲" : "▼"
                font.pointSize: ScreenTools.smallFontPointSize
            }
        }

        // ---- List of tags, most recently heard first ----
        Column {
            visible:    _expanded
            width:      _tableWidth
            spacing:    0

            // Column titles
            Row {
                height: _rowH
                QGCLabel { width: _cw * 9;  text: qsTr("Tag");        font.bold: true; anchors.verticalCenter: parent.verticalCenter }
                QGCLabel { width: _cw * 6;  text: qsTr("Hits");       font.bold: true; anchors.verticalCenter: parent.verticalCenter }
                QGCLabel { width: _cw * 7;  text: qsTr("Peak");       font.bold: true; anchors.verticalCenter: parent.verticalCenter }
                QGCLabel { width: _cw * 7;  text: qsTr("Best");       font.bold: true; anchors.verticalCenter: parent.verticalCenter }
                QGCLabel { width: _cw * 10; text: qsTr("Freq");       font.bold: true; anchors.verticalCenter: parent.verticalCenter }
                QGCLabel { width: _cw * 7;  text: qsTr("Heard");      font.bold: true; anchors.verticalCenter: parent.verticalCenter }
                QGCLabel { width: _cw * 8;  text: qsTr("Map");        font.bold: true; anchors.verticalCenter: parent.verticalCenter }
            }
            Rectangle { width: _tableWidth; height: 1; color: qgcPal.text; opacity: 0.4 }

            QGCLabel {
                visible:    _tagCount === 0
                height:     _rowH
                verticalAlignment: Text.AlignVCenter
                text:       qsTr("Listening… no tags heard yet")
                color:      qgcPal.colorGrey
            }

            ListView {
                id:             tagList
                width:          _tableWidth
                height:         Math.min(_tagCount, _maxRows) * _rowH
                clip:           true
                model:          _tagModel
                boundsBehavior: Flickable.StopAtBounds

                // Rows are inserted / moved to the top as tags are heard. When the list is scrolled
                // down, keep the row being read in place (at the top the newest stays in view).
                property Item _anchor:       null
                property real _anchorOffset: 0
                function _saveAnchor(movedRow) {
                    if (atYBeginning || _anchor) { return }
                    var top = indexAt(1, contentY + 1)
                    // If the top row itself is moving away, the row below it takes its place
                    var below = (movedRow === top) ? _rowH : 0
                    _anchor = itemAt(1, contentY + 1 + below)
                    _anchorOffset = _anchor ? contentY - _anchor.y + below : 0
                }
                function _restoreAnchor() {
                    if (_anchor) {
                        forceLayout()
                        contentY = Math.max(originY, _anchor.y + _anchorOffset)
                    }
                    _anchor = null
                }
                Connections {
                    target:                     tagList.model
                    ignoreUnknownSignals:       true
                    onRowsAboutToBeInserted:    tagList._saveAnchor(-1)
                    onRowsAboutToBeMoved:       tagList._saveAnchor(sourceStart)
                    onRowsInserted:             Qt.callLater(tagList._restoreAnchor)
                    onRowsMoved:                Qt.callLater(tagList._restoreAnchor)
                }

                delegate: Row {
                    height: _rowH
                    property bool _fresh: _now - model.lastMs < kRecentMs
                    property color _c:    _fresh ? qgcPal.colorGreen : qgcPal.text

                    QGCLabel { width: _cw * 9;  text: model.tag;                    color: _c; font.bold: _fresh; anchors.verticalCenter: parent.verticalCenter }
                    QGCLabel { width: _cw * 6;  text: model.hits;                   color: _c; anchors.verticalCenter: parent.verticalCenter }
                    QGCLabel { width: _cw * 7;  text: _fmtLevel(model.lastPeak);    color: _c; anchors.verticalCenter: parent.verticalCenter }
                    QGCLabel { width: _cw * 7;  text: _fmtLevel(model.bestPeak);    color: _c; anchors.verticalCenter: parent.verticalCenter }
                    QGCLabel { width: _cw * 10; text: _fmtFreq(model.freq);         color: _c; anchors.verticalCenter: parent.verticalCenter }
                    QGCLabel { width: _cw * 7;  text: _fmtAgo(model.lastMs);        color: _c; anchors.verticalCenter: parent.verticalCenter }
                    // Marker placed (a ping was heard with good GPS) or not yet
                    QGCLabel {
                        width:  _cw * 8
                        text:   model.hasCoordinate ? "✓" : qsTr("no GPS")
                        color:  model.hasCoordinate ? _c : qgcPal.colorOrange
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            Item { width: 1; height: _pad }

            RowLayout {
                width: _tableWidth
                QGCLabel {
                    Layout.fillWidth:   true
                    visible:            _tagCount > _maxRows
                    text:               qsTr("Scroll for more")
                    font.pointSize:     ScreenTools.smallFontPointSize
                    color:              qgcPal.colorGrey
                }
                Item { Layout.fillWidth: true; visible: _tagCount <= _maxRows }
                // Markers on the map where each tag's strongest ping was heard
                QGCCheckBox {
                    text:       qsTr("Show on map")
                    checked:    !!_tracker && _tracker.showOnMap
                    onClicked:  _tracker.showOnMap = checked
                }
                QGCButton {
                    text:       qsTr("Clear list")
                    enabled:    _tagCount > 0
                    onClicked:  _tracker.clear()
                }
            }
        }
    }

    // Header tap target (the list below has its own touch handling)
    MouseArea {
        x:          content.x + header.x
        y:          content.y + header.y
        width:      Math.max(header.width, _expanded ? _tableWidth : 0)
        height:     header.height
        onClicked:  _expanded = !_expanded
    }
}
