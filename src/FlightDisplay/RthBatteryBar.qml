/****************************************************************************
 *
 * RthBatteryBar.qml - DJI-style battery / Return-To-Home bar for ArduCopter
 *
 * Displays the estimate made on the copter by battery_return.lua; this bar does no
 * estimating of its own. It is only shown while the script is running
 * (BatteryReturnStatus), and when enabled in Application Settings > General > Fly View.
 *
 * The coloured part is the battery that is left, split into:
 *   green  - battery you can still use before you need to head home
 *   yellow - battery needed to fly home (RTL) and land, with the reserve
 *   red    - below the level where ArduPilot's battery failsafe lands the copter
 *            (BATT_LOW_PCT / BATT_CRT_PCT or the mAh levels, worked out by the script)
 * A white tick marks a low failsafe level that doesn't land (e.g. low = RTL).
 * The "H" marker is the return point; the label shows the time until it is
 * reached and the flight time until the red zone. Tap the bar for details.
 *
 * The script switches to RTL itself; landing is left to ArduPilot's failsafes.
 * During its countdown, tapping the label cancels the return (writes
 * BRET_CANCEL = 1); the details panel has a Cancel button while the script's
 * countdown or RTL is active.
 *
 * Telemetry used (NAMED_VALUE_FLOAT, once a second, see battery_return.lua):
 *   BR_ST state, BR_T / BR_FT times, BR_CAP / BR_REM / BR_H / BR_R / BR_FS mAh,
 *   BR_CD countdown, BR_S return duration, BR_HW headwind, BR_I current.
 *
 * Without GPS the script has no return estimate (no green / yellow, no H): the
 * bar shows "NO GPS", the red failsafe zone and the flight time until it.
 *
 ****************************************************************************/

import QtQuick          2.12
import QtQuick.Layouts  1.12

import QGroundControl               1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Controls      1.0
import QGroundControl.Palette       1.0
import QGroundControl.FactSystem    1.0

Item {
    id:         _root
    height:     ScreenTools.defaultFontPixelHeight * 1.2
    visible:    _enabled && batteryReturn.running && !QGroundControl.videoManager.fullScreen

    /// Optional: the fly view guided actions controller, enables "Return to Home" in the details
    property var guidedController

    // Colours (DJI-like)
    readonly property color colorGreen:     "#4CD964"
    readonly property color colorYellow:    "#FFC107"
    readonly property color colorRed:       "#F44336"

    property var    _vehicle:       QGroundControl.multiVehicleManager.activeVehicle
    property var    _battery:       _vehicle && _vehicle.batteries.count ? _vehicle.batteries.get(0) : null
    property bool   _enabled:       QGroundControl.settingsManager.flyViewSettings.showRthBatteryBar.rawValue

    // ---- Values from battery_return.lua, refreshed once a second ----
    property int    _state:         batteryReturn.state
    property real   _capacity:      0       // mAh
    property real   _remaining:     0       // mAh left
    property real   _percent:       NaN     // % left as reported by the vehicle
    property bool   _estimateValid: false   // the script has a return estimate (flying, GPS position, current learnt)
    property bool   _landValid:     false   // the script reports a failsafe level (also without GPS)
    property real   _avgCurrent:    NaN     // A
    property real   _redMah:        0       // mAh left where ArduPilot's failsafe lands (or the critical level)
    property real   _homeMah:       0       // mAh needed to RTL and land (incl. reserve) = "H"
    property real   _fsLowMah:      0       // low failsafe level that doesn't land (white tick)
    property real   _timeToRth:     NaN     // s until remaining reaches H
    property real   _flightTime:    NaN     // s until remaining reaches the red zone (failsafe landing)
    property real   _rthSeconds:    NaN     // s an RTL would take from here
    property real   _headwind:      0       // m/s along the way home (+ = headwind)
    property real   _countdown:     0       // s until the script switches to RTL

    // Script states (STATE in battery_return.lua)
    readonly property int _stCountdown: 5
    readonly property int _stReturning: 6
    readonly property int _stCancelled: 7
    readonly property int _stLanding:   8
    readonly property int _stNoGps:     11

    property bool   _canCancel:     _state === _stCountdown || _state === _stReturning
    property bool   _rthNow:        _estimateValid && _timeToRth <= 0
    property bool   _rthSoon:       _estimateValid && !_rthNow && _timeToRth < 60

    // Fractions of the full bar (0..1)
    property real   _fRemaining:    _capacity > 0 ? _clamp(_remaining / _capacity, 0, 1) : (isNaN(_percent) ? 0 : _clamp(_percent / 100, 0, 1))
    property real   _fRed:          _landValid ? _clamp(_redMah / _capacity, 0, 1) : 0
    property real   _fHome:         _estimateValid ? _clamp(_homeMah / _capacity, _fRed, 1) : _fRed   // no return estimate: green starts after red
    property real   _fFsLow:        _capacity > 0 ? _clamp(_fsLowMah / _capacity, 0, 1) : 0

    QGCPalette { id: qgcPal; colorGroupEnabled: true }

    BatteryReturnStatus {
        id:                 batteryReturn
        vehicle:            _root._vehicle
        onStateChanged:     _root.update()
        onRunningChanged:   _root.update()
    }

    // ---- Vehicle parameter BRET_CANCEL (written by the Cancel button) ----
    // FactPanelController binds to the active vehicle when it is created, so it lives in a
    // Loader that is recreated whenever the active vehicle changes.
    Loader {
        id:                 paramLoader
        active:             !!_vehicle && _vehicle.parameterManager.parametersReady
        sourceComponent:    Item {
            FactPanelController { id: controller }
            function value(name, defaultValue) {
                if (controller.parameterExists(-1, name)) {
                    var v = controller.getParameterFact(-1, name, false).rawValue
                    return isNaN(v) ? defaultValue : Number(v)
                }
                return defaultValue
            }
            function setValue(name, newValue) {
                if (controller.parameterExists(-1, name)) {
                    controller.getParameterFact(-1, name, false).rawValue = newValue
                    return true
                }
                return false
            }
        }
    }

    on_VehicleChanged: {
        paramLoader.active = false
        paramLoader.active = Qt.binding(function() { return !!_vehicle && _vehicle.parameterManager.parametersReady })
        update()
    }

    Timer {
        interval:           1000
        running:            _root.visible
        repeat:             true
        triggeredOnStart:   true
        onTriggered:        _root.update()
    }

    function _clamp(v, lo, hi) { return Math.min(hi, Math.max(lo, v)) }

    /// Asks battery_return.lua to cancel its countdown / RTL (BRET_CANCEL resets itself to 0)
    function cancelReturn() {
        return paramLoader.item ? paramLoader.item.setValue("BRET_CANCEL", 1) : false
    }

    function _fmtTime(seconds) {
        if (isNaN(seconds) || seconds < 0) {
            return "--:--"
        }
        var s = Math.round(seconds)
        var m = Math.floor(s / 60)
        s = s % 60
        return m + ":" + (s < 10 ? "0" : "") + s
    }

    // " (21%)" for an mAh value, as a share of the capacity
    function _pctOf(mah) {
        return _capacity > 0 ? " (" + Math.round(mah / _capacity * 100) + "%)" : ""
    }

    // Script values where -1 means "no value"
    function _positive(name) {
        var v = batteryReturn.namedValue(name, -1)
        return v >= 0 ? v : NaN
    }

    function update() {
        if (!batteryReturn.running) {
            _estimateValid = false
            _landValid = false
            return
        }
        _percent    = (_battery && !isNaN(_battery.percentRemaining.rawValue)) ? _battery.percentRemaining.rawValue : NaN
        _fsLowMah   = Math.max(batteryReturn.namedValue("BR_FS", 0), 0)
        _capacity   = Math.max(batteryReturn.namedValue("BR_CAP", 0), 0)
        _remaining  = Math.max(batteryReturn.namedValue("BR_REM", 0), 0)
        _countdown  = Math.max(batteryReturn.namedValue("BR_CD", 0), 0)
        _timeToRth  = _positive("BR_T")
        _flightTime = _positive("BR_FT")
        _rthSeconds = _positive("BR_S")
        _avgCurrent = _positive("BR_I")
        _homeMah    = Math.max(batteryReturn.namedValue("BR_H", 0), 0)
        _redMah     = Math.max(batteryReturn.namedValue("BR_R", 0), 0)
        _headwind   = batteryReturn.namedValue("BR_HW", 0)
        _estimateValid = !isNaN(_timeToRth) && _capacity > 0
        _landValid     = !isNaN(_flightTime) && _capacity > 0
    }

    // ---------------------------------------------------------------------
    // Bar
    Rectangle {
        id:                     track
        anchors.left:           parent.left
        anchors.right:          parent.right
        anchors.verticalCenter: parent.verticalCenter
        height:                 Math.max(Math.round(ScreenTools.defaultFontPixelHeight * 0.35), 4)
        color:                  Qt.rgba(0, 0, 0, 0.45)
        border.color:           Qt.rgba(1, 1, 1, 0.25)
        border.width:           1

        // Coloured part = battery left, clipped so the zones above it stay hidden
        Item {
            id:     fill
            width:  track.width * _fRemaining
            height: track.height
            clip:   true

            Rectangle {
                x:      0
                width:  track.width * _fRed
                height: parent.height
                color:  colorRed
            }
            Rectangle {
                x:      track.width * _fRed
                width:  track.width * (_fHome - _fRed)
                height: parent.height
                color:  colorYellow
            }
            Rectangle {
                x:      track.width * _fHome
                width:  track.width * (1 - _fHome)
                height: parent.height
                color:  _rthNow ? colorRed : colorGreen
            }
        }

        // low failsafe level that doesn't land (e.g. low = RTL)
        Rectangle {
            visible:                _fFsLow > 0
            x:                      track.width * _fFsLow - width / 2
            anchors.verticalCenter: parent.verticalCenter
            width:                  2
            height:                 _root.height * 0.7
            color:                  "white"
        }
    }

    // "H" return marker
    Rectangle {
        id:                     homeMarker
        visible:                _estimateValid
        width:                  _root.height * 0.9
        height:                 width
        radius:                 width / 2
        x:                      _clamp(track.width * _fHome - width / 2, 0, _root.width - width)
        anchors.verticalCenter: parent.verticalCenter
        color:                  colorYellow
        border.color:           Qt.rgba(0, 0, 0, 0.6)
        border.width:           1

        QGCLabel {
            anchors.centerIn:   parent
            text:               "H"
            color:              "black"
            font.bold:          true
            font.pointSize:     ScreenTools.smallFontPointSize
        }
    }

    // Label at the end of the coloured part
    Rectangle {
        id:                     timePill
        height:                 _root.height
        width:                  timeLabel.contentWidth + ScreenTools.defaultFontPixelWidth * 1.5
        radius:                 height / 2
        anchors.verticalCenter: parent.verticalCenter
        x: {
            var px = track.width * _fRemaining + ScreenTools.defaultFontPixelWidth * 0.5
            // Keep clear of the H marker and inside the bar
            if (homeMarker.visible && px < homeMarker.x + homeMarker.width && px + width > homeMarker.x) {
                px = homeMarker.x + homeMarker.width + ScreenTools.defaultFontPixelWidth * 0.25
            }
            return _clamp(px, 0, _root.width - width)
        }
        color:          _alarm ? colorRed : (_returningOrLanding ? Qt.rgba(0.6, 0.45, 0, 0.9) : Qt.rgba(0, 0, 0, 0.75))
        border.color:   (_rthSoon || _state === _stCancelled || _state === _stNoGps) ? colorYellow : Qt.rgba(1, 1, 1, 0.3)
        border.width:   1

        property bool _returningOrLanding: _state === _stReturning || _state === _stLanding
        property bool _alarm: _state === _stCountdown || (_rthNow && !_returningOrLanding)

        QGCLabel {
            id:                 timeLabel
            anchors.centerIn:   parent
            color:              "white"
            font.bold:          true
            font.pointSize:     ScreenTools.smallFontPointSize
            text: {
                var pct = isNaN(_percent) ? "" : Math.round(_percent) + "%"
                switch (_state) {
                case _stCountdown:  return qsTr("RETURNING HOME IN %1 s - TAP TO CANCEL").arg(Math.ceil(_countdown)) + "  " + pct
                case _stReturning:  return qsTr("RETURNING HOME") + "  " + pct + "   " + qsTr("Fly %1").arg(_fmtTime(_flightTime))
                case _stLanding:    return qsTr("LANDING") + "  " + pct
                case _stNoGps:      return qsTr("NO GPS") + "  " + pct + (_landValid ? "   " + qsTr("Fly %1").arg(_fmtTime(_flightTime)) : "")
                }
                if (!_estimateValid)    return pct
                if (_rthNow)            return qsTr("RETURN HOME NOW") + "  " + pct
                return pct + "   " + qsTr("RTH in %1").arg(_fmtTime(_timeToRth)) + "   " + qsTr("Fly %1").arg(_fmtTime(_flightTime))
            }
        }

        SequentialAnimation on opacity {
            running:        timePill._alarm
            loops:          Animation.Infinite
            alwaysRunToEnd: true
            NumberAnimation { to: 0.35; duration: 500 }
            NumberAnimation { to: 1.0;  duration: 500 }
        }
    }

    MouseArea {
        anchors.fill:   parent
        onClicked:      details.visible = !details.visible
    }

    // Tapping the label during the countdown cancels straight away (like DJI's prompt)
    MouseArea {
        anchors.fill:   timePill
        enabled:        _state === _stCountdown
        onClicked:      cancelReturn()
    }

    // ---------------------------------------------------------------------
    // Details, shown on tap
    Rectangle {
        id:                 details
        visible:            false
        anchors.top:        parent.bottom
        anchors.topMargin:  ScreenTools.defaultFontPixelHeight * 0.25
        x:                  _clamp(timePill.x + timePill.width / 2 - width / 2, 0, _root.width - width)
        width:              detailsCol.width  + ScreenTools.defaultFontPixelWidth * 2
        height:             detailsCol.height + ScreenTools.defaultFontPixelHeight
        radius:             ScreenTools.defaultFontPixelWidth / 2
        color:              Qt.rgba(qgcPal.window.r, qgcPal.window.g, qgcPal.window.b, 0.9)
        border.color:       qgcPal.text
        border.width:       1

        MouseArea { anchors.fill: parent; onClicked: details.visible = false }

        ColumnLayout {
            id:                 detailsCol
            anchors.centerIn:   parent
            spacing:            ScreenTools.defaultFontPixelHeight * 0.25

            GridLayout {
                columns:        2
                columnSpacing:  ScreenTools.defaultFontPixelWidth
                rowSpacing:     0

                QGCLabel { text: qsTr("State") }
                QGCLabel {
                    text: [qsTr("Disabled"), qsTr("On ground"), qsTr("Waiting for estimate"), qsTr("OK"), qsTr("Return soon"),
                           qsTr("Countdown"), qsTr("Returning"), qsTr("Cancelled - warnings only"), qsTr("Landing"),
                           "?", qsTr("No smart battery"),
                           qsTr("No GPS - no return estimate")][_state] || "?"
                }

                QGCLabel { text: qsTr("Battery left") }
                QGCLabel { text: _capacity > 0 ? Math.round(_remaining) + " / " + Math.round(_capacity) + " mAh" : "--" }

                QGCLabel { text: qsTr("Avg current") }
                QGCLabel { text: isNaN(_avgCurrent) ? "--" : _avgCurrent.toFixed(1) + " A" }

                QGCLabel { text: qsTr("Return needs"); color: colorYellow }
                QGCLabel { text: _estimateValid ? Math.round(_homeMah) + " mAh  (" + _fmtTime(_rthSeconds) + ")" : "--" }

                QGCLabel { text: qsTr("Failsafe lands at"); color: colorRed }
                QGCLabel { text: _landValid ? Math.round(_redMah) + " mAh" + _pctOf(_redMah) : "--" }

                QGCLabel { text: qsTr("Time to RTH"); color: colorGreen }
                QGCLabel { text: _estimateValid ? _fmtTime(_timeToRth) : "--" }

                QGCLabel { text: qsTr("Distance home") }
                QGCLabel {
                    property real _dist: _vehicle ? _vehicle.distanceToHome.rawValue : NaN
                    text: isNaN(_dist) ? "--" : QGroundControl.unitsConversion.metersToAppSettingsHorizontalDistanceUnits(_dist).toFixed(0) + " " + QGroundControl.unitsConversion.appSettingsHorizontalDistanceUnitsString
                }

                QGCLabel { text: _headwind >= 0 ? qsTr("Headwind") : qsTr("Tailwind") }
                QGCLabel { text: QGroundControl.unitsConversion.metersSecondToAppSettingsSpeedUnits(Math.abs(_headwind)).toFixed(1) + " " + QGroundControl.unitsConversion.appSettingsSpeedUnitsString }

                QGCLabel { text: qsTr("Low failsafe at"); visible: _fsLowMah > 0 }
                QGCLabel { text: Math.round(_fsLowMah) + " mAh" + _pctOf(_fsLowMah); visible: _fsLowMah > 0 }
            }

            QGCLabel {
                Layout.maximumWidth:    ScreenTools.defaultFontPixelWidth * 34
                wrapMode:               Text.WordWrap
                font.pointSize:         ScreenTools.smallFontPointSize
                text:                   qsTr("Estimated on the copter by battery_return.lua, which switches to RTL itself when BRET_ENABLE = 2. Landing on low battery is done by ArduPilot's battery failsafes.")
            }

            QGCButton {
                Layout.fillWidth:   true
                text:               qsTr("Cancel Return")
                visible:            _canCancel
                onClicked: {
                    details.visible = false
                    cancelReturn()
                }
            }

            QGCButton {
                Layout.fillWidth:   true
                text:               qsTr("Return to Home")
                visible:            !!guidedController && guidedController.showRTL && !_canCancel
                onClicked: {
                    details.visible = false
                    guidedController.confirmAction(guidedController.actionRTL)
                }
            }
        }
    }
}
