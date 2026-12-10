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

    Component {
        id: gpsInfo

        Rectangle {
            width:  gpsCol.width   + ScreenTools.defaultFontPixelWidth  * 3
            height: gpsCol.height  + ScreenTools.defaultFontPixelHeight * 2
            radius: ScreenTools.defaultFontPixelHeight * 0.5
            color:  qgcPal.window
            border.color:   qgcPal.text

            Column {
                id:                 gpsCol
                spacing:            ScreenTools.defaultFontPixelHeight * 0.5
                width:              Math.max(gpsGrid.width, gpsLabel.width)
                anchors.margins:    ScreenTools.defaultFontPixelHeight
                anchors.centerIn:   parent

                QGCLabel {
                    id:             gpsLabel
                    text:           (_gps && _gps.count.value >= 0) ? qsTr("GPS Status") : qsTr("GPS Data Unavailable")
                    font.family:    ScreenTools.demiboldFontFamily
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                GridLayout {
                    id:                 gpsGrid
                    visible:            (_gps && _gps.count.value >= 0)
                    anchors.margins:    ScreenTools.defaultFontPixelHeight
                    columnSpacing:      ScreenTools.defaultFontPixelWidth
                    anchors.horizontalCenter: parent.horizontalCenter
                    columns: 2

                    QGCLabel { text: qsTr("Satellites:") }
                    QGCLabel { text: _gps ? _gps.count.valueString : qsTr("N/A", "No data to display") }
                    QGCLabel { text: qsTr("Fix:") }
                    QGCLabel {
                        text:   _gps ? _gps.lock.enumStringValue : qsTr("N/A", "No data to display")
                        color:  _lock === 6 ? qgcPal.colorGreen : (_lock === 5 ? qgcPal.colorOrange : qgcPal.text)
                    }
                    QGCLabel { text: qsTr("Latitude:") }
                    QGCLabel { text: (_gps && !isNaN(_gps.lat.rawValue)) ? _gps.lat.rawValue.toFixed(7) : qsTr("--.--", "No data to display") }
                    QGCLabel { text: qsTr("Longitude:") }
                    QGCLabel { text: (_gps && !isNaN(_gps.lon.rawValue)) ? _gps.lon.rawValue.toFixed(7) : qsTr("--.--", "No data to display") }
                    QGCLabel { text: qsTr("Horizontal accuracy:") }
                    QGCLabel { text: _gps ? _accText(_gps.hacc) : qsTr("N/A", "No data to display") }
                    QGCLabel { text: qsTr("Vertical accuracy:") }
                    QGCLabel { text: _gps ? _accText(_gps.vacc) : qsTr("N/A", "No data to display") }
                    QGCLabel { text: qsTr("HDOP:") }
                    QGCLabel { text: _gps ? _gps.hdop.valueString : qsTr("--.--", "No data to display") }
                    QGCLabel { text: qsTr("VDOP:") }
                    QGCLabel { text: _gps ? _gps.vdop.valueString : qsTr("--.--", "No data to display") }
                    QGCLabel { text: qsTr("Course Over Ground:") }
                    QGCLabel { text: _gps ? _gps.courseOverGround.valueString : qsTr("--.--", "No data to display") }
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
