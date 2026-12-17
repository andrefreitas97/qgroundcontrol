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

    // Popup: dark panel, teal header with the quality, the current signal (bars + dBm), the Herelink
    // scale with a marker on it, and how far the signal is above the -125 dBm link loss.
    readonly property real  _linkLossDbm:   -125
    readonly property real  _scaleMinDbm:   -130
    readonly property real  _scaleMaxDbm:   -55
    function _barsFor(dbm) {
        for (var i = 0; i < _levels.length; i++) {
            if (dbm >= _levels[i]) {
                return 5 - i
            }
        }
        return 0
    }

    Component {
        id: telemRSSIInfo

        Rectangle {
            id:     linkPopup
            width:  ScreenTools.defaultFontPixelWidth * 36
            height: linkCol.height
            radius: ScreenTools.defaultFontPixelHeight * 0.5
            color:  Qt.rgba(0.05, 0.06, 0.07, 0.95)
            clip:   true

            readonly property color _teal:      "#003b4a"
            readonly property color _green:     "#40c463"
            readonly property color _dim:       "#9aa0a6"
            readonly property real  _pad:       ScreenTools.defaultFontPixelWidth * 1.2

            // Bars and quality from the value shown (the toolbar bars are smoothed)
            property int    _popBars:   _linkLost ? 0 : _barsFor(_signalDbm)
            property color  _popColor:  (_linkLost || _popBars === 0) ? _bad : (_popBars <= 2 ? _weak : _green)
            property string _popQuality: {
                if (_linkLost)      { return qsTr("LOST") }
                if (_popBars >= 5)  { return qsTr("EXCELLENT") }
                if (_popBars >= 3)  { return qsTr("GOOD") }
                if (_popBars === 2) { return qsTr("FAIR") }
                if (_popBars === 1) { return qsTr("WEAK") }
                return qsTr("VERY WEAK")
            }
            property int    _margin:    _signalDbm - _linkLossDbm

            Column {
                id:     linkCol
                width:  parent.width
                spacing: ScreenTools.defaultFontPixelHeight * 0.45
                bottomPadding: linkPopup._pad

                // ---- Teal header: title and quality ----
                Rectangle {
                    width:  parent.width
                    height: linkHeader.height + ScreenTools.defaultFontPixelHeight * 0.7
                    color:  linkPopup._teal
                    // Rounded top corners like the popup (clip does not clip to a radius), square bottom
                    radius: ScreenTools.defaultFontPixelHeight * 0.5
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
                    RowLayout {
                        id:                     linkHeader
                        anchors.left:           parent.left
                        anchors.right:          parent.right
                        anchors.margins:        linkPopup._pad
                        anchors.verticalCenter: parent.verticalCenter
                        spacing:                ScreenTools.defaultFontPixelWidth * 0.6
                        QGCLabel {
                            text:               qsTr("CONTROLLER LINK")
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
                            color:  linkPopup._popColor
                        }
                        QGCLabel {
                            text:           linkPopup._popQuality
                            color:          linkPopup._popColor
                            font.bold:      true
                            font.pointSize: ScreenTools.smallFontPointSize
                        }
                    }
                }

                // ---- Bars and value ----
                Row {
                    x:          linkPopup._pad
                    spacing:    ScreenTools.defaultFontPixelWidth
                    topPadding: ScreenTools.defaultFontPixelHeight * 0.2

                    Row {
                        id:                     popBarsRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing:                Math.max(2, Math.round(ScreenTools.defaultFontPixelWidth * 0.35))
                        property real _h:       ScreenTools.defaultFontPixelHeight * 1.4
                        Repeater {
                            model: 5
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width:          Math.max(3, Math.round(ScreenTools.defaultFontPixelWidth * 0.6))
                                height:         popBarsRow._h * (0.3 + 0.7 * index / 4)
                                radius:         1
                                color:          index < linkPopup._popBars ? linkPopup._popColor : Qt.rgba(1, 1, 1, 0.16)
                            }
                        }
                    }
                    QGCLabel {
                        id:                     dbmValue
                        anchors.verticalCenter: parent.verticalCenter
                        text:                   _signalDbm
                        color:                  _linkLost ? linkPopup._dim : "white"
                        font.bold:              true
                        font.pointSize:         ScreenTools.largeFontPointSize
                    }
                    QGCLabel {
                        anchors.baseline:   dbmValue.baseline
                        text:               _linkLost ? qsTr("dBm · last value") : qsTr("dBm")
                        color:              linkPopup._dim
                    }
                }

                // ---- Herelink scale: red below -122 (link about to drop), orange to -115, green above;
                //      a red tick at the -125 dBm link loss and a marker at the current value ----
                Item {
                    id:     scaleItem
                    x:      linkPopup._pad
                    width:  parent.width - linkPopup._pad * 2
                    height: ScreenTools.defaultFontPixelHeight * 1.9

                    property real _trackY:  ScreenTools.defaultFontPixelHeight * 0.45
                    property real _trackH:  Math.max(4, Math.round(ScreenTools.defaultFontPixelHeight * 0.3))
                    function xOf(dbm) {
                        var v = Math.max(_scaleMinDbm, Math.min(_scaleMaxDbm, dbm))
                        return (v - _scaleMinDbm) / (_scaleMaxDbm - _scaleMinDbm) * width
                    }

                    Repeater {
                        model: [ { from: -130, to: -122, color: _bad }, { from: -122, to: -115, color: _weak }, { from: -115, to: -55, color: linkPopup._green } ]
                        Rectangle {
                            x:          scaleItem.xOf(modelData.from)
                            y:          scaleItem._trackY
                            width:      scaleItem.xOf(modelData.to) - x
                            height:     scaleItem._trackH
                            color:      modelData.color
                            opacity:    0.55
                        }
                    }
                    // Link loss tick
                    Rectangle {
                        x:      scaleItem.xOf(_linkLossDbm)
                        y:      0
                        width:  1
                        height: scaleItem._trackY + scaleItem._trackH + 2
                        color:  _bad
                    }
                    Repeater {
                        model: [ -125, -100, -75 ]
                        QGCLabel {
                            x:              scaleItem.xOf(modelData) - width / 2
                            y:              scaleItem._trackY + scaleItem._trackH + 2
                            text:           modelData
                            color:          linkPopup._dim
                            font.pointSize: ScreenTools.smallFontPointSize * 0.9
                        }
                    }
                    // Current value: a white marker with a dark outline, so it stands out on the track
                    Rectangle {
                        id:         valueOutline
                        width:      valueMarker.width + 4
                        height:     valueMarker.height + 4
                        x:          scaleItem.xOf(_signalDbm) - width / 2
                        y:          scaleItem._trackY + scaleItem._trackH / 2 - height / 2
                        radius:     width / 2
                        color:      Qt.rgba(0.05, 0.06, 0.07, 1)
                        Rectangle {
                            id:                 valueMarker
                            anchors.centerIn:   parent
                            width:              Math.max(4, Math.round(ScreenTools.defaultFontPixelWidth * 0.55))
                            height:             scaleItem._trackH + ScreenTools.defaultFontPixelHeight * 0.6
                            radius:             width / 2
                            color:              _linkLost ? linkPopup._dim : "white"
                        }
                    }
                }

                // ---- How far above the link loss ----
                Row {
                    x:          linkPopup._pad
                    spacing:    ScreenTools.defaultFontPixelWidth * 0.5
                    QGCLabel {
                        text:       Math.abs(linkPopup._margin) + " dB"
                        font.bold:  true
                        color:      _linkLost ? linkPopup._dim : (linkPopup._margin < 5 ? _bad : (linkPopup._margin < 12 ? _weak : "white"))
                    }
                    QGCLabel {
                        text:       (linkPopup._margin >= 0 ? qsTr("above link loss (%1 dBm)") : qsTr("below link loss (%1 dBm)")).arg(_linkLossDbm)
                        color:      linkPopup._dim
                    }
                }

                // ---- Link lost ----
                Rectangle {
                    visible:    _linkLost
                    x:          linkPopup._pad
                    width:      parent.width - linkPopup._pad * 2
                    height:     lostLabel.height + ScreenTools.defaultFontPixelHeight * 0.5
                    radius:     ScreenTools.defaultFontPixelHeight * 0.25
                    color:      Qt.rgba(1, 0.42, 0.37, 0.12)
                    border.color: _bad
                    QGCLabel {
                        id:                     lostLabel
                        anchors.left:           parent.left
                        anchors.leftMargin:     ScreenTools.defaultFontPixelWidth
                        anchors.verticalCenter: parent.verticalCenter
                        text:                   qsTr("No telemetry: last values shown")
                        color:                  _bad
                        font.bold:              true
                        font.pointSize:         ScreenTools.smallFontPointSize
                    }
                }

                // The Herelink reports only what the controller receives (downlink). The drone's side
                // (uplink, the stick commands) is in the Herelink settings app but is not sent to QGC.
                QGCLabel {
                    x:              linkPopup._pad
                    width:          parent.width - linkPopup._pad * 2
                    wrapMode:       Text.WordWrap
                    text:           qsTr("Received by the controller. The drone's side is not reported to QGC.")
                    color:          linkPopup._dim
                    font.pointSize: ScreenTools.smallFontPointSize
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
