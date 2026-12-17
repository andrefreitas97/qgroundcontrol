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
// Payload settings. The header is a small badge (radio icon + number of tags) that lights up
// (green count, tag chip, green left edge) on each detection; tap it to open the list, which
// also shows the SDR noise level.
// "Show on map" marks each tag on the map where its strongest ping was heard (FlyViewMap).
// Same look as the telemetry bar and the camera rail.
Rectangle {
    id:         _root
    width:      _expanded ? _tableWidth + _pad * 2 : header.implicitWidth + _pad * 2
    height:     content.height + _pad * 2
    radius:     ScreenTools.defaultFontPixelHeight / 2
    color:      _surface
    clip:       true
    // Eel tag SDR payload: Bravo (rear payload) and Petrel
    visible:    _payloadSelected && !!_tracker && (_activeVehicle.droneFamily === "bravo" || _activeVehicle.droneFamily === "petrel")

    property var    _activeVehicle: QGroundControl.multiVehicleManager.activeVehicle
    property var    _tracker:       _activeVehicle ? _activeVehicle.eelTags : null
    property bool   _sdrReceiving:  !!_tracker && _tracker.receiving     // RF_ values received in the last 5 s
    property bool   _payloadSelected: QGroundControl.settingsManager.appSettings.payloadEelSdr.value
    property var    _tagModel:      _tracker ? _tracker.tagModel : null    // updated row by row: scrolling keeps its place
    property int    _tagCount:      _tracker ? _tracker.tagCount : 0
    property bool   _expanded:      false
    property real   _now:           Date.now()
    property bool   _recent:        !!_tracker && _tracker.lastDetectionMs > 0 && _now - _tracker.lastDetectionMs < kRecentMs

    // Collapsed it is only the header strip, so it uses less padding (smaller pill over the map)
    property real   _pad:           ScreenTools.defaultFontPixelWidth * (_expanded ? 1.2 : 0.7)
    property real   _cw:            ScreenTools.defaultFontPixelWidth      // column unit
    // Compact on the Herelink: rows and controls in a slightly smaller font than the rest of the Fly view
    property real   _rowFont:       ScreenTools.defaultFontPointSize * 0.85
    property real   _rowH:          ScreenTools.defaultFontPixelHeight * 1.45
    property real   _chipH:         ScreenTools.defaultFontPixelHeight * 1.5
    property real   _tableWidth:    _cw * _colW.reduce(function(a, b) { return a + b }, 0)
    property int    _maxRows:       6

    readonly property real  kRecentMs:  5000      // highlight a tag heard within this time

    readonly property color _surface:   Qt.rgba(0.05, 0.06, 0.07, 0.62)    // the camera rail / telemetry bar colour
    readonly property color _green:     "#40c463"                           // readable on the dark panel
    readonly property color _warn:      "#ff9f43"
    readonly property color _dim:       Qt.rgba(1, 1, 1, 0.6)
    readonly property color _divider:   Qt.rgba(1, 1, 1, 0.15)

    // Column widths, in _cw: Tag, Hits, Peak, Best, Freq, Heard, Map
    readonly property var   _colW:      [ 7, 5, 9, 9, 8, 7, 8 ]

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
    // In MHz (the unit is in the column title). The payload's RF_FREQ may come in Hz, kHz or MHz.
    function _fmtFreq(v) {
        if (isNaN(v))  return "—"
        if (v >= 1e6)  return (v / 1e6).toFixed(3)     // Hz
        if (v >= 1e3)  return (v / 1e3).toFixed(3)     // kHz
        return v.toFixed(3)                             // MHz
    }
    function _fmtAgo(ms) {
        var s = Math.max(0, Math.round((_now - ms) / 1000))
        if (s < 60)   return qsTr("%1 s").arg(s)
        if (s < 3600) return qsTr("%1 min").arg(Math.floor(s / 60))
        return qsTr("%1 h").arg(Math.floor(s / 3600))
    }

    // Green left edge while a tag was just heard
    Rectangle {
        visible:    _recent
        width:      Math.max(3, ScreenTools.defaultFontPixelWidth * 0.45)
        height:     parent.height
        color:      _green
    }

    Column {
        id:                 content
        anchors.left:       parent.left
        anchors.top:        parent.top
        anchors.margins:    _pad
        spacing:            _pad * 0.75

        // ---- Header (badge): always shown; tap to open / close the list ----
        // Radio icon + tag count. The icon is orange while nothing comes from the SDR, green while a
        // tag was just heard (with the "Tag N" chip), grey otherwise. The noise level is in the list.
        RowLayout {
            id:         header
            spacing:    _cw * 0.7

            Canvas {
                id:                     radioIcon
                Layout.alignment:       Qt.AlignVCenter
                Layout.preferredWidth:  Math.round(ScreenTools.defaultFontPixelHeight * 1.05)
                Layout.preferredHeight: Layout.preferredWidth
                property color color:   !_sdrReceiving ? _warn : (_recent ? _green : Qt.rgba(1, 1, 1, 0.4))
                onColorChanged:         requestPaint()
                onWidthChanged:         requestPaint()
                onPaint: {
                    var c = getContext("2d")
                    var w = width, cx = w / 2, cy = height / 2
                    var lw = Math.max(1.5, w * 0.09)
                    c.reset()
                    c.strokeStyle = color
                    c.fillStyle = color
                    c.lineWidth = lw
                    c.lineCap = "round"
                    c.beginPath()
                    c.arc(cx, cy, w * 0.09, 0, 2 * Math.PI)
                    c.fill()
                    // Two waves on each side
                    var radii = [ w * 0.25, w * 0.42 ]
                    for (var i = 0; i < radii.length; i++) {
                        c.beginPath()
                        c.arc(cx, cy, radii[i], -Math.PI / 4, Math.PI / 4)
                        c.stroke()
                        c.beginPath()
                        c.arc(cx, cy, radii[i], Math.PI * 3 / 4, Math.PI * 5 / 4)
                        c.stroke()
                    }
                }
            }

            QGCLabel {
                Layout.alignment:   Qt.AlignVCenter
                text:               _tagCount
                color:              _recent ? _green : "white"
                font.pointSize:     ScreenTools.mediumFontPointSize
                font.bold:          true
            }
            QGCLabel {
                Layout.alignment:   Qt.AlignVCenter
                text:               qsTr("TAGS")
                color:              _dim
                font.pointSize:     ScreenTools.smallFontPointSize
                font.bold:          true
                font.letterSpacing: 1
            }

            // The tag just heard. The dot is drawn: "●" is missing from the Android font.
            Rectangle {
                Layout.alignment:       Qt.AlignVCenter
                visible:                _recent
                implicitWidth:          chipRow.implicitWidth + _cw * 1.6
                implicitHeight:         chipLabel.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.25
                radius:                 height / 2
                color:                  Qt.rgba(_green.r, _green.g, _green.b, 0.2)
                border.color:           _green
                Row {
                    id:                 chipRow
                    anchors.centerIn:   parent
                    spacing:            _cw * 0.5
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width:                  Math.round(ScreenTools.defaultFontPixelHeight * 0.35)
                        height:                 width
                        radius:                 width / 2
                        color:                  _green
                    }
                    QGCLabel {
                        id:                 chipLabel
                        text:               _tracker ? qsTr("Tag %1").arg(_tracker.lastTag) : ""
                        color:              _green
                        font.pointSize:     ScreenTools.smallFontPointSize
                        font.bold:          true
                    }
                }
            }

            // Chevron, drawn ("▼" / "▲" may be missing from the Android font)
            Canvas {
                Layout.alignment:       Qt.AlignVCenter
                Layout.preferredWidth:  Math.round(ScreenTools.defaultFontPixelHeight * 0.55)
                Layout.preferredHeight: Math.round(Layout.preferredWidth * 0.6)
                rotation:               _expanded ? 180 : 0
                onPaint: {
                    var c = getContext("2d")
                    var lw = Math.max(1.5, height * 0.3)
                    c.reset()
                    c.strokeStyle = _dim
                    c.lineWidth = lw
                    c.lineCap = "round"
                    c.lineJoin = "round"
                    c.beginPath()
                    c.moveTo(lw / 2, lw / 2)
                    c.lineTo(width / 2, height - lw / 2)
                    c.lineTo(width - lw / 2, lw / 2)
                    c.stroke()
                }
            }
        }

        // ---- List of tags, most recently heard first ----
        Column {
            visible:    _expanded
            width:      _tableWidth
            spacing:    0

            // SDR state: the noise level while it sends (it sends it continuously), otherwise
            // "No data" (Pi off, cable, SDR stopped), so an empty list is not read as "no tags"
            Row {
                height:         _rowH
                leftPadding:    _cw * 0.5
                spacing:        _cw * 0.6
                QGCLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    text:               _sdrReceiving ? qsTr("NOISE") : qsTr("SDR")
                    color:              _dim
                    font.pointSize:     ScreenTools.smallFontPointSize
                    font.bold:          true
                    font.letterSpacing: 1
                }
                QGCLabel {
                    id:                     noiseValue
                    anchors.verticalCenter: parent.verticalCenter
                    text:                   !_sdrReceiving ? qsTr("No data") : (_tracker ? _fmtLevel(_tracker.noise) : "—")
                    color:                  _sdrReceiving ? "white" : _warn
                    font.pointSize:         _rowFont
                    font.bold:              true
                }
                QGCLabel {
                    anchors.baseline:   noiseValue.baseline
                    visible:            _sdrReceiving && !!_tracker && !isNaN(_tracker.noise)
                    text:               qsTr("dBm")
                    color:              _dim
                    font.pointSize:     ScreenTools.smallFontPointSize
                }
            }
            Rectangle { width: _tableWidth; height: 1; color: _divider }

            // Column titles
            Row {
                height: ScreenTools.defaultFontPixelHeight * 1.4
                Repeater {
                    // Title and unit (the unit is not upper-cased: "dBm")
                    model: [ [ qsTr("Tag"), "" ], [ qsTr("Hits"), "" ], [ qsTr("Peak"), qsTr("dBm") ], [ qsTr("Best"), qsTr("dBm") ],
                             [ qsTr("Freq"), qsTr("MHz") ], [ qsTr("Heard"), "" ], [ qsTr("Map"), "" ] ]
                    Row {
                        width:                  _colW[index] * _cw
                        leftPadding:            index === 0 ? _cw * 0.5 : 0
                        spacing:                _cw * 0.4
                        anchors.verticalCenter: parent.verticalCenter
                        QGCLabel {
                            id:                 colTitle
                            text:               modelData[0].toUpperCase()
                            color:              _dim
                            font.pointSize:     ScreenTools.smallFontPointSize
                            font.bold:          true
                            font.letterSpacing: 0.8
                        }
                        QGCLabel {
                            visible:            text !== ""
                            anchors.baseline:   colTitle.baseline
                            text:               modelData[1]
                            color:              Qt.rgba(1, 1, 1, 0.4)
                            font.pointSize:     ScreenTools.smallFontPointSize
                        }
                    }
                }
            }

            QGCLabel {
                visible:    _tagCount === 0
                height:     _rowH
                leftPadding: _cw * 0.5
                verticalAlignment: Text.AlignVCenter
                text:       qsTr("Listening… no tags heard yet")
                color:      _dim
                font.pointSize: _rowFont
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

                delegate: Rectangle {
                    width:  _tableWidth
                    height: _rowH
                    radius: ScreenTools.defaultFontPixelHeight * 0.35
                    color:  _fresh ? Qt.rgba(_green.r, _green.g, _green.b, 0.16)
                                   : (index % 2 ? Qt.rgba(1, 1, 1, 0.04) : "transparent")

                    property bool  _fresh: _now - model.lastMs < kRecentMs
                    property color _c:     _fresh ? _green : "white"

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        QGCLabel { width: _colW[0] * _cw; leftPadding: _cw * 0.5; text: model.tag; color: _c; font.bold: true; font.pointSize: _rowFont; anchors.verticalCenter: parent.verticalCenter }
                        QGCLabel { width: _colW[1] * _cw; text: model.hits;                   color: _c; font.pointSize: _rowFont; anchors.verticalCenter: parent.verticalCenter }
                        QGCLabel { width: _colW[2] * _cw; text: _fmtLevel(model.lastPeak);    color: _c; font.pointSize: _rowFont; anchors.verticalCenter: parent.verticalCenter }
                        QGCLabel { width: _colW[3] * _cw; text: _fmtLevel(model.bestPeak);    color: _c; font.pointSize: _rowFont; anchors.verticalCenter: parent.verticalCenter }
                        QGCLabel { width: _colW[4] * _cw; text: _fmtFreq(model.freq);         color: _c; font.pointSize: _rowFont; anchors.verticalCenter: parent.verticalCenter }
                        QGCLabel { width: _colW[5] * _cw; text: _fmtAgo(model.lastMs);        color: _fresh ? _green : _dim; font.pointSize: _rowFont; anchors.verticalCenter: parent.verticalCenter }
                        // Marker placed (a ping was heard with good GPS) or not yet
                        Item {
                            width:                  _colW[6] * _cw
                            height:                 _rowH
                            QGCLabel {
                                visible:                model.hasCoordinate
                                anchors.verticalCenter: parent.verticalCenter
                                text:                   "✓"
                                color:                  _c
                                font.pointSize:         _rowFont
                            }
                            Rectangle {
                                visible:                !model.hasCoordinate
                                anchors.verticalCenter: parent.verticalCenter
                                width:                  noGps.implicitWidth + _cw
                                height:                 noGps.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.15
                                radius:                 height / 2
                                color:                  Qt.rgba(_warn.r, _warn.g, _warn.b, 0.2)
                                QGCLabel {
                                    id:                 noGps
                                    anchors.centerIn:   parent
                                    text:               qsTr("no GPS")
                                    color:              _warn
                                    font.pointSize:     ScreenTools.smallFontPointSize
                                    font.bold:          true
                                }
                            }
                        }
                    }
                }
            }

            QGCLabel {
                visible:        _tagCount > _maxRows
                leftPadding:    _cw * 0.5
                text:           qsTr("Scroll for more")
                font.pointSize: ScreenTools.smallFontPointSize
                color:          _dim
            }

            Item { width: 1; height: _pad * 0.5 }

            RowLayout {
                width:      _tableWidth
                spacing:    _cw

                // Markers on the map where each tag's strongest ping was heard (toggle chip)
                Rectangle {
                    id:                     mapChip
                    Layout.preferredHeight: _chipH
                    Layout.preferredWidth:  mapChipLabel.implicitWidth + _cw * 2.4
                    radius:                 height / 2
                    color:                  _on ? Qt.rgba(0.76, 0.91, 0.42, 0.25) : Qt.rgba(1, 1, 1, 0.08)
                    border.width:           1
                    border.color:           _on ? "#c2e76b" : Qt.rgba(1, 1, 1, 0.25)
                    property bool _on:      !!_tracker && _tracker.showOnMap
                    QGCLabel {
                        id:                 mapChipLabel
                        anchors.centerIn:   parent
                        text:               qsTr("Show on map")
                        color:              mapChip._on ? "#c2e76b" : "white"
                        font.pointSize:     _rowFont
                        font.bold:          mapChip._on
                    }
                    MouseArea {
                        anchors.fill:   parent
                        onClicked:      if (_tracker) { _tracker.showOnMap = !_tracker.showOnMap }
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredHeight: _chipH
                    Layout.preferredWidth:  clearLabel.implicitWidth + _cw * 2.4
                    radius:                 height / 2
                    color:                  clearMouse.pressed ? Qt.rgba(1, 1, 1, 0.25) : Qt.rgba(1, 1, 1, 0.08)
                    border.width:           1
                    border.color:           Qt.rgba(1, 1, 1, 0.25)
                    opacity:                _tagCount > 0 ? 1 : 0.4
                    QGCLabel {
                        id:                 clearLabel
                        anchors.centerIn:   parent
                        text:               qsTr("Clear list")
                        color:              "white"
                        font.pointSize:     _rowFont
                    }
                    MouseArea {
                        id:             clearMouse
                        anchors.fill:   parent
                        enabled:        _tagCount > 0
                        onClicked:      _tracker.clear()
                    }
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
