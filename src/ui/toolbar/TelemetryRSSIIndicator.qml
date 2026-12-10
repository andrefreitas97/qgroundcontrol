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
//-- Telemetry link (RADIO_STATUS)
// On the Herelink, RADIO_STATUS comes from the radio itself (component 68) with the signal the controller
// receives as a positive number meaning -dBm (rssi 59 = -59 dBm, the "Controller signal strength" of the
// Herelink settings app). Vehicle reads it as signed, so a positive value is turned into the negative dBm
// it stands for. The other fields are not used: the remote / error / buffer ones are not filled by the
// Herelink, and what its "noise" field measures is not known (it does not fit a noise floor), so no SNR.
// Bars on the Herelink's own scale: it works down to about -125 dBm (its radio service drops the link at
// -125 to -130 dBm), so -100 dBm is still a healthy link here, unlike Wi-Fi.
Item {
    id:             _root
    anchors.top:    parent.top
    anchors.bottom: parent.bottom
    width:          linkRow.width * 1.1

    property bool showIndicator: _hasTelemetry

    property var    _activeVehicle:     QGroundControl.multiVehicleManager.activeVehicle
    property bool   _hasTelemetry:      _activeVehicle ? _activeVehicle.telemetryLRSSI !== 0 : false
    property bool   _linkLost:          _activeVehicle ? _activeVehicle.vehicleLinkManager.communicationLost : true

    property int    _signalDbm:         _hasTelemetry ? _toDbm(_activeVehicle.telemetryLRSSI) : 0

    // Smoothed for the bars, so they move only when the link really changes and not with every few dB of
    // jitter (antenna angle, the drone turning): sampled every second. A drop is followed faster (about 2 s
    // to show) than a recovery (about 4 s), so a weakening link is never hidden by the smoothing.
    // The popup shows the current value.
    property real   _signalSmooth:      NaN
    function _smooth(previous, sample) {
        if (isNaN(previous)) {
            return sample
        }
        return previous + (sample < previous ? 0.6 : 0.3) * (sample - previous)
    }
    on_LinkLostChanged:                 _signalSmooth = NaN     // start again from the first value once the link is back
    Timer {
        interval:           1000
        repeat:             true
        running:            _hasTelemetry && !_linkLost
        triggeredOnStart:   true
        onTriggered:        _signalSmooth = _smooth(_signalSmooth, _signalDbm)
    }
    property real   _barSignal:         isNaN(_signalSmooth) ? _signalDbm : _signalSmooth

    // Signal levels (dBm) of the bars: 5 bars from -85, one less per 10 dB; orange from -115 (1 bar),
    // red from -122 (no bars), just above the Herelink's -125 dBm link loss
    readonly property var   _levels:    [ -85, -95, -105, -115, -122 ]
    property int    _bars: {
        if (!_hasTelemetry || _linkLost) {
            return 0
        }
        for (var i = 0; i < _levels.length; i++) {
            if (_barSignal >= _levels[i]) {
                return 5 - i
            }
        }
        return 0
    }
    // SignalStrength's icons: 0 bars < 20 %, 1 < 40, 2 < 60, 3 < 80, 4 < 95, 5 from 95
    property real   _percent:           [ 10, 30, 50, 70, 85, 100 ][_bars]
    readonly property color _good:      "white"
    readonly property color _weak:      "#ff9f43"
    readonly property color _bad:       "#ff6b5e"
    property color  _barColor:          _linkLost || _bars === 0 ? _bad : (_bars === 1 ? _weak : _good)

    function _toDbm(v) {
        return v > 0 ? -v : v
    }
    function _quality() {
        if (_linkLost)  { return qsTr("Lost") }
        if (_bars >= 5) { return qsTr("Excellent") }
        if (_bars >= 3) { return qsTr("Good") }
        if (_bars === 2) { return qsTr("Fair") }
        if (_bars === 1) { return qsTr("Weak") }
        return qsTr("Very weak")
    }

    Component {
        id: telemRSSIInfo

        Rectangle {
            width:  telemCol.width   + ScreenTools.defaultFontPixelWidth  * 3
            height: telemCol.height  + ScreenTools.defaultFontPixelHeight * 2
            radius: ScreenTools.defaultFontPixelHeight * 0.5
            color:  qgcPal.window
            border.color:   qgcPal.text

            Column {
                id:                 telemCol
                spacing:            ScreenTools.defaultFontPixelHeight * 0.5
                width:              Math.max(telemGrid.width, telemLabel.width)
                anchors.margins:    ScreenTools.defaultFontPixelHeight
                anchors.centerIn:   parent

                QGCLabel {
                    id:             telemLabel
                    text:           qsTr("Controller link: %1").arg(_quality())
                    color:          _barColor
                    font.family:    ScreenTools.demiboldFontFamily
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                GridLayout {
                    id:                 telemGrid
                    anchors.margins:    ScreenTools.defaultFontPixelHeight
                    columnSpacing:      ScreenTools.defaultFontPixelWidth
                    columns:            2
                    anchors.horizontalCenter: parent.horizontalCenter

                    QGCLabel { text: qsTr("Controller signal:") }
                    QGCLabel { text: _signalDbm + " dBm" }
                }

                // The Herelink reports only what the controller receives (downlink). The drone's side
                // (uplink, the stick commands) is in the Herelink settings app but is not sent to QGC.
                QGCLabel {
                    width:          telemGrid.width
                    wrapMode:       Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                    text:           qsTr("Received by the controller. The drone's side is not reported to QGC.")
                    color:          qgcPal.text
                    opacity:        0.6
                    font.pointSize: ScreenTools.smallFontPointSize
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                QGCLabel {
                    visible:        _linkLost
                    text:           qsTr("No telemetry: last values shown")
                    color:          _bad
                    font.pointSize: ScreenTools.smallFontPointSize
                    anchors.horizontalCenter: parent.horizontalCenter
                }
            }
        }
    }

    Row {
        id:             linkRow
        anchors.top:    parent.top
        anchors.bottom: parent.bottom
        spacing:        ScreenTools.defaultFontPixelWidth * 0.5

        QGCColoredImage {
            id:                 telemIcon
            anchors.top:        parent.top
            anchors.bottom:     parent.bottom
            width:              height
            sourceSize.height:  height
            source:             "/qmlimages/TelemRSSI.svg"
            fillMode:           Image.PreserveAspectFit
            // White on the dark fly view toolbar; red when the link is lost
            color:              _linkLost ? _bad : "white"
        }

        SignalStrength {
            anchors.verticalCenter: parent.verticalCenter
            size:                   parent.height * 0.5
            percent:                _percent
            color:                  _barColor
            visible:                !_linkLost
        }

        // Link lost: a word instead of empty bars, so it cannot be read as "very weak signal"
        QGCLabel {
            anchors.verticalCenter: parent.verticalCenter
            visible:                _linkLost
            text:                   qsTr("LOST")
            color:                  _bad
            font.bold:              true
            font.pointSize:         ScreenTools.smallFontPointSize
            font.letterSpacing:     1
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: {
            mainWindow.showIndicatorPopup(_root, telemRSSIInfo)
        }
    }
}
