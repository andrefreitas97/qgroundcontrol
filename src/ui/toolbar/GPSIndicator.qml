/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick          2.11
import QtQuick.Layouts  1.11

import QGroundControl                       1.0
import QGroundControl.Controls              1.0
import QGroundControl.MultiVehicleManager   1.0
import QGroundControl.ScreenTools           1.0
import QGroundControl.Palette               1.0

//-------------------------------------------------------------------------
//-- GPS Indicator
// Toolbar: satellite count and fix type (RTK shown in green, RTK float in orange) on the
// first line, horizontal / vertical accuracy on the second. Falls back to HDOP when the
// GPS does not report accuracy (h_acc = 0 in GPS_RAW_INT).
Item {
    id:             _root
    width:          (gpsValuesColumn.x + gpsValuesColumn.width) * 1.1
    anchors.top:    parent.top
    anchors.bottom: parent.bottom

    property bool showIndicator: true

    property var  _activeVehicle:   QGroundControl.multiVehicleManager.activeVehicle
    property var  _gps:             _activeVehicle ? _activeVehicle.gps : null
    property int  _lock:            _gps ? _gps.lock.rawValue : 0
    property real _hAcc:            _gps ? _gps.hacc.rawValue : 0     // metres, 0 = not reported
    property real _vAcc:            _gps ? _gps.vacc.rawValue : 0
    property bool _hasAccuracy:     _hAcc > 0 && !isNaN(_hAcc)

    // GPS_FIX_TYPE: 0 no GPS, 1 no fix, 2 2D, 3 3D, 4 DGPS, 5 RTK float, 6 RTK fixed, 7 static, 8 PPP
    readonly property var _shortFix: ["", "No fix", "2D", "3D", "DGPS", "Float", "RTK", "Static", "PPP"]

    function _fixColor(lock) {
        // Bright colours: the fly view toolbar is dark in both colour schemes
        if (lock === 6) return "#40c463"
        if (lock === 5 || lock === 2) return "#ff9f43"
        if (lock <= 1) return "#ff6b5e"
        return "white"
    }

    // Centimetres matter with RTK, so more decimals for small values
    function _fmtMetres(v) {
        return v < 1 ? v.toFixed(2) : (v < 10 ? v.toFixed(1) : v.toFixed(0))
    }

    // Accuracy fact as shown in the popup, in the user's distance units
    function _accText(fact) {
        return (fact.rawValue > 0 && !isNaN(fact.rawValue)) ? fact.valueString + " " + fact.units : qsTr("Not reported")
    }

    // ---- Popup: dark panel, teal header with the fix type, a ladder No fix -> RTK with the current
    //      step lit, satellites and accuracy as tiles, then position, course and DOP as rows ----
    readonly property var _fixTags: [ qsTr("NO GPS"), qsTr("NO FIX"), qsTr("2D FIX"), qsTr("3D FIX"), qsTr("DGPS"),
                                      qsTr("RTK FLOAT"), qsTr("RTK FIXED"), qsTr("STATIC"), qsTr("PPP") ]
    // Ladder steps are GPS_FIX_TYPE 1..6. Static / PPP (7, 8) sit at the DGPS step.
    readonly property var _ladder:  [ qsTr("No fix"), qsTr("2D"), qsTr("3D"), qsTr("DGPS"), qsTr("Float"), qsTr("RTK") ]
    function _ladderStep(lock) {
        if (lock <= 1) return 1
        if (lock >= 7) return 4
        return lock
    }

    Component {
        id: gpsInfo

        Rectangle {
            id:     gpsPopup
            width:  ScreenTools.defaultFontPixelWidth * 38
            height: gpsCol.height
            radius: ScreenTools.defaultFontPixelHeight * 0.5
            color:  Qt.rgba(0.05, 0.06, 0.07, 0.95)
            clip:   true

            readonly property color _teal:      "#003b4a"
            readonly property color _tealLabel: "#7fb6c1"
            readonly property color _dim:       "#9aa0a6"
            readonly property color _box:       "#1d1f21"
            readonly property real  _pad:       ScreenTools.defaultFontPixelWidth * 1.2

            property bool   _hasData:   !!_gps && _gps.count.value >= 0
            property bool   _hasFix:    _hasData && _lock >= 2
            property color  _tagColor:  _hasData ? _fixColor(_lock) : _dim
            property color  _valColor:  _hasFix ? "white" : _dim
            property int    _step:      _ladderStep(_lock)

            Column {
                id:             gpsCol
                width:          parent.width
                spacing:        ScreenTools.defaultFontPixelHeight * 0.5
                bottomPadding:  gpsPopup._pad

                // ---- Teal header: title and fix type ----
                Rectangle {
                    width:  parent.width
                    height: gpsHeader.height + ScreenTools.defaultFontPixelHeight * 0.7
                    color:  gpsPopup._teal
                    // Rounded top corners like the popup (clip does not clip to a radius), square bottom
                    radius: ScreenTools.defaultFontPixelHeight * 0.5
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
                    RowLayout {
                        id:                     gpsHeader
                        anchors.left:           parent.left
                        anchors.right:          parent.right
                        anchors.margins:        gpsPopup._pad
                        anchors.verticalCenter: parent.verticalCenter
                        spacing:                ScreenTools.defaultFontPixelWidth * 0.6
                        QGCLabel {
                            text:               qsTr("GPS")
                            color:              "white"
                            font.bold:          true
                            font.letterSpacing: 0.6
                        }
                        Item { Layout.fillWidth: true }
                        // Dot drawn: "●" is missing from the Android font
                        Rectangle {
                            width:  ScreenTools.defaultFontPixelHeight * 0.4
                            height: width
                            radius: width / 2
                            color:  gpsPopup._tagColor
                        }
                        QGCLabel {
                            text:           gpsPopup._hasData ? (_lock >= 0 && _lock < _fixTags.length ? _fixTags[_lock] : "") : qsTr("NO DATA")
                            color:          gpsPopup._tagColor
                            font.bold:      true
                            font.pointSize: ScreenTools.smallFontPointSize
                        }
                    }
                }

                QGCLabel {
                    visible:        !gpsPopup._hasData
                    x:              gpsPopup._pad
                    text:           qsTr("GPS data unavailable")
                    color:          gpsPopup._dim
                }

                // ---- Fix ladder ----
                Row {
                    id:         ladderRow
                    visible:    gpsPopup._hasData
                    x:          gpsPopup._pad
                    width:      parent.width - gpsPopup._pad * 2
                    spacing:    Math.max(2, Math.round(ScreenTools.defaultFontPixelWidth * 0.35))
                    topPadding: ScreenTools.defaultFontPixelHeight * 0.2

                    Repeater {
                        model: _ladder
                        Column {
                            width:      (ladderRow.width - ladderRow.spacing * (_ladder.length - 1)) / _ladder.length
                            spacing:    ScreenTools.defaultFontPixelHeight * 0.2
                            property bool _current: index + 1 === gpsPopup._step
                            property bool _passed:  index + 1 < gpsPopup._step
                            Rectangle {
                                width:  parent.width
                                height: Math.max(4, Math.round(ScreenTools.defaultFontPixelHeight * 0.3))
                                radius: height / 2
                                color:  parent._current ? gpsPopup._tagColor : (parent._passed ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(1, 1, 1, 0.12))
                            }
                            QGCLabel {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text:           modelData
                                color:          parent._current ? gpsPopup._tagColor : gpsPopup._dim
                                font.bold:      parent._current
                                font.pointSize: ScreenTools.smallFontPointSize * 0.95
                            }
                        }
                    }
                }

                // ---- Tiles: satellites, horizontal and vertical accuracy ----
                Row {
                    id:         tilesRow
                    visible:    gpsPopup._hasData
                    x:          gpsPopup._pad
                    width:      parent.width - gpsPopup._pad * 2
                    spacing:    ScreenTools.defaultFontPixelWidth * 0.6

                    Repeater {
                        model: [ { caption: qsTr("SATELLITES\nVISIBLE"), fact: _gps ? _gps.count : null, plain: true },
                                 { caption: qsTr("HORIZONTAL\nACCURACY"), fact: _gps ? _gps.hacc  : null, plain: false },
                                 { caption: qsTr("VERTICAL\nACCURACY"),   fact: _gps ? _gps.vacc  : null, plain: false } ]
                        Rectangle {
                            width:  (tilesRow.width - tilesRow.spacing * 2) / 3
                            height: tileCol.height + ScreenTools.defaultFontPixelHeight * 0.5
                            radius: ScreenTools.defaultFontPixelHeight * 0.3
                            color:  gpsPopup._box

                            // Accuracy: "Not reported" (0 or NaN) shows a dash
                            property bool _reported: !!modelData.fact && (modelData.plain || (modelData.fact.rawValue > 0 && !isNaN(modelData.fact.rawValue)))

                            Column {
                                id:                     tileCol
                                x:                      ScreenTools.defaultFontPixelWidth * 0.8
                                width:                  parent.width - x * 2
                                anchors.verticalCenter: parent.verticalCenter
                                // Two-line captions (the tiles are narrow), so every tile has the same height
                                QGCLabel {
                                    width:              parent.width
                                    elide:              Text.ElideRight
                                    lineHeight:         0.95
                                    text:               modelData.caption
                                    color:              gpsPopup._tealLabel
                                    font.bold:          true
                                    font.pointSize:     ScreenTools.smallFontPointSize * 0.9
                                    font.letterSpacing: 0.4
                                }
                                Row {
                                    spacing: ScreenTools.defaultFontPixelWidth * 0.3
                                    QGCLabel {
                                        id:             tileValue
                                        text:           parent.parent.parent._reported ? modelData.fact.valueString : "—"
                                        color:          modelData.plain ? "white" : gpsPopup._valColor
                                        font.bold:      true
                                        font.pointSize: ScreenTools.mediumFontPointSize
                                    }
                                    QGCLabel {
                                        anchors.baseline:   tileValue.baseline
                                        visible:            !modelData.plain && parent.parent.parent._reported
                                        text:               modelData.fact ? modelData.fact.units : ""
                                        color:              gpsPopup._dim
                                        font.pointSize:     ScreenTools.smallFontPointSize
                                    }
                                }
                            }
                        }
                    }
                }

                // ---- Position, course, DOP ----
                GridLayout {
                    visible:        gpsPopup._hasData
                    x:              gpsPopup._pad
                    width:          parent.width - gpsPopup._pad * 2
                    columns:        2
                    columnSpacing:  ScreenTools.defaultFontPixelWidth * 2
                    rowSpacing:     ScreenTools.defaultFontPixelHeight * 0.25

                    QGCLabel { text: qsTr("Latitude");              color: gpsPopup._dim }
                    QGCLabel { text: (_gps && !isNaN(_gps.lat.rawValue)) ? _gps.lat.rawValue.toFixed(7) : "--.--"; color: gpsPopup._valColor; font.bold: true }
                    QGCLabel { text: qsTr("Longitude");             color: gpsPopup._dim }
                    QGCLabel { text: (_gps && !isNaN(_gps.lon.rawValue)) ? _gps.lon.rawValue.toFixed(7) : "--.--"; color: gpsPopup._valColor; font.bold: true }
                    QGCLabel { text: qsTr("Course over ground");    color: gpsPopup._dim }
                    QGCLabel { text: _gps ? _gps.courseOverGround.valueString : "--"; color: gpsPopup._valColor; font.bold: true }
                    QGCLabel { text: qsTr("HDOP · VDOP");           color: gpsPopup._dim }
                    QGCLabel { text: _gps ? _gps.hdop.valueString + " · " + _gps.vdop.valueString : "--"; color: gpsPopup._valColor; font.bold: true }
                }
            }
        }
    }

    QGCColoredImage {
        id:                 gpsIcon
        width:              height
        anchors.top:        parent.top
        anchors.bottom:     parent.bottom
        source:             "/qmlimages/Gps.svg"
        fillMode:           Image.PreserveAspectFit
        sourceSize.height:  height
        opacity:            (_gps && _gps.count.value >= 0) ? 1 : 0.5
        color:              "white"  // the fly view toolbar is dark in both colour schemes
    }

    Column {
        id:                     gpsValuesColumn
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin:     ScreenTools.defaultFontPixelWidth / 2
        anchors.left:           gpsIcon.right
        visible:                !!_gps

        // Satellites and fix type, e.g. "20 RTK"
        Row {
            spacing: ScreenTools.defaultFontPixelWidth / 2

            QGCLabel {
                color:      "white"
                font.bold:  true
                text:       _gps ? _gps.count.valueString : ""
            }
            QGCLabel {
                visible:    text !== ""
                color:      _fixColor(_lock)
                font.bold:  true
                text:       (_lock >= 0 && _lock < _shortFix.length) ? "· " + _shortFix[_lock] : ""
            }
        }

        // Accuracy in metres, e.g. "H0.02 V0.03"; HDOP when the GPS does not report accuracy
        QGCLabel {
            color:          Qt.rgba(1, 1, 1, 0.6)
            font.pointSize: ScreenTools.smallFontPointSize
            visible:        _hasAccuracy || (_gps && !isNaN(_gps.hdop.value))
            text: {
                if (_hasAccuracy) {
                    return "H" + _fmtMetres(_hAcc) + (_vAcc > 0 ? " V" + _fmtMetres(_vAcc) : "") + " m"
                }
                return _gps ? "HDOP " + _gps.hdop.value.toFixed(1) : ""
            }
        }
    }

    MouseArea {
        anchors.fill:   parent
        onClicked: {
            mainWindow.showIndicatorPopup(_root, gpsInfo)
        }
    }
}
