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
import QtQuick.Dialogs  1.2

import QGroundControl                       1.0
import QGroundControl.Controls              1.0
import QGroundControl.MultiVehicleManager   1.0
import QGroundControl.ScreenTools           1.0
import QGroundControl.Palette               1.0
import QGroundControl.FactSystem            1.0

RowLayout {
    id:         _root
    spacing:    0

    property var    _activeVehicle:     QGroundControl.multiVehicleManager.activeVehicle
    property var    _vehicleInAir:      _activeVehicle ? _activeVehicle.flying || _activeVehicle.landing : false
    property bool   _vtolInFWDFlight:   _activeVehicle ? _activeVehicle.vtolInFwdFlight : false
    property bool   _armed:             _activeVehicle ? _activeVehicle.armed : false
    property real   _margins:           ScreenTools.defaultFontPixelWidth
    property real   _spacing:           ScreenTools.defaultFontPixelWidth / 2
    QGCPalette { id: qgcPal }    // own palette (it used the toolbar's)

    property bool   _healthAndArmingChecksSupported: _activeVehicle ? _activeVehicle.healthAndArmingCheckReport.supported : false

    // ---- Status shown in the toolbar block (text + colour) ----
    // Pre-arm failures, GPS and link state live here (the toolbar is always loaded); the status
    // popup lists them. Replaces the old centre warning box.
    readonly property color _green:     "#40c463"
    readonly property color _orange:    "#ff9f43"
    readonly property color _red:       "#ff6b5e"
    readonly property color _grey:      "#8e8e93"
    readonly property color _dimText:   Qt.rgba(qgcPal.text.r, qgcPal.text.g, qgcPal.text.b, 0.6)     // popup (theme background)
    readonly property color _barDim:    Qt.rgba(1, 1, 1, 0.6)     // toolbar: dark in both colour schemes

    property bool   _noGps:             !!_activeVehicle && _activeVehicle.requiresGpsFix && !_activeVehicle.coordinate.isValid
    property bool   _readyToFlyKnown:   !!_activeVehicle && _activeVehicle.readyToFlyAvailable
    property bool   _readyToFly:        !!_activeVehicle && _activeVehicle.readyToFly
    property var    _failures:          []      // [{ text, ms }], most recent first; PreArm text without the prefix
    property int    _failureCount:      _armed || _healthAndArmingChecksSupported ? 0 : _failures.length
    // A PreArm failure about the GPS ("GPS 1: Bad fix") and "Waiting for GPS" are the same problem
    property bool   _gpsFailureListed:  _failureCount > 0 && _failures.some(function(f) { return /^gps/i.test(f.text) })
    property int    _problemCount:      _failureCount + (_noGps && !_armed && !_gpsFailureListed ? 1 : 0)
    property real   _satCount:          _activeVehicle ? _activeVehicle.gps.count.rawValue : NaN
    property real   _hdop:              _activeVehicle ? _activeVehicle.gps.hdop.rawValue : NaN
    property real   _lostSinceMs:       0
    property real   _flash:             0       // 0..1, pulses when a new failure arrives

    readonly property real kFailureTimeoutMs: 35000     // as Vehicle's own PreArm timeout: ArduPilot repeats them every ~30 s

    property var    _status:            _computeStatus()
    property string _statusText:        _status[0]
    property color  _statusColor:       _status[1]

    function _computeStatus() {
        if (!_activeVehicle)        { return [ qsTr("Disconnected"), _grey ] }
        if (_communicationLost)     { return [ qsTr("Link lost"), _red ] }
        if (_armed) {
            if (_activeVehicle.flying)  { return _noGps ? [ qsTr("No GPS fix"), _orange ] : [ qsTr("Flying"), _green ] }
            if (_activeVehicle.landing) { return [ qsTr("Landing"), _green ] }
            return [ qsTr("Armed"), _green ]
        }
        if (_healthAndArmingChecksSupported) {
            var report = _activeVehicle.healthAndArmingCheckReport
            if (!report.canArm) { return [ qsTr("Can't arm"), _red ] }
            return [ qsTr("Ready to fly"), report.hasWarningsOrErrors ? _orange : _green ]
        }
        if (_failureCount > 0 || (_readyToFlyKnown && !_readyToFly)) {
            return [ _problemCount > 0 ? qsTr("Can't arm · %1").arg(_problemCount) : qsTr("Can't arm"), _red ]
        }
        if (_noGps) { return [ qsTr("No GPS fix"), _orange ] }
        if (_readyToFlyKnown || (_activeVehicle.allSensorsHealthy && _activeVehicle.autopilot.setupComplete)) {
            return [ qsTr("Ready to fly"), _green ]
        }
        return [ qsTr("Not ready"), _orange ]
    }

    function _gpsDetail() {
        var parts = []
        if (!isNaN(_satCount)) { parts.push(qsTr("%1 sats").arg(_satCount)) }
        if (!isNaN(_hdop) && _hdop > 0 && _hdop < 50) { parts.push(qsTr("HDOP %1").arg(_hdop.toFixed(1))) }
        return parts.join("  ·  ")
    }

    // "PreArm: Compass not calibrated" -> "Compass not calibrated"
    function _addFailure(text) {
        text = text.replace(/^\s*pre-?arm\s*:?\s*/i, "").trim()
        if (text === "") { return }
        var list = []
        var isNew = true
        for (var i = 0; i < _failures.length; i++) {
            if (_failures[i].text === text) { isNew = false } else { list.push(_failures[i]) }
        }
        list.unshift({ text: text, ms: Date.now() })
        _failures = list
        if (isNew) { flashAnim.restart() }
    }
    function _pruneFailures() {
        var now = Date.now()
        var list = _failures.filter(function(f) { return now - f.ms < kFailureTimeoutMs })
        if (list.length !== _failures.length) { _failures = list }
    }

    on_ActiveVehicleChanged:        _failures = []
    on_ArmedChanged:                if (_armed) { _failures = [] }
    on_ReadyToFlyChanged:           if (_readyToFly) { _failures = [] }     // ArduPilot says the checks pass now
    on_NoGpsChanged:                if (_noGps && !_armed) { flashAnim.restart() }
    // When the link was lost (for the popup's "LINK LOST · m:ss")
    property bool   _linkLost:          _communicationLost
    on_LinkLostChanged:             _lostSinceMs = _linkLost ? Date.now() : 0

    Connections {
        target:                 _activeVehicle
        ignoreUnknownSignals:   true
        onPrearmErrorChanged:   if (prearmError !== "") { _addFailure(prearmError) }
    }
    Timer {
        interval:   1000
        repeat:     true
        running:    _failures.length > 0
        onTriggered: _pruneFailures()
    }
    SequentialAnimation {
        id:     flashAnim
        loops:  3
        NumberAnimation { target: _root; property: "_flash"; to: 1; duration: 220 }
        NumberAnimation { target: _root; property: "_flash"; to: 0; duration: 380 }
    }

    // Status block: dot + text, fixed width so nothing to its right moves when the text changes.
    // Tap: Arm / Disarm, the pre-arm failures, the sensors, and Disconnect when the link is lost.
    Rectangle {
        id:                     mainStatusLabel     // the popup is placed under it
        Layout.alignment:       Qt.AlignVCenter
        Layout.preferredWidth:  Math.ceil(statusSizer.width) + _dotSize + _blockPad * 2 + _spacing * 2 + chevron.width
        Layout.preferredHeight: Math.round(_root.height * 0.7)
        radius:                 ScreenTools.defaultFontPixelHeight * 0.4
        color:                  Qt.rgba(_statusColor.r, _statusColor.g, _statusColor.b, 0.18 + 0.3 * _flash)
        border.color:           Qt.rgba(_statusColor.r, _statusColor.g, _statusColor.b, 0.6)
        border.width:           1

        readonly property real _dotSize:    ScreenTools.defaultFontPixelHeight * 0.5
        readonly property real _blockPad:   ScreenTools.defaultFontPixelWidth

        // Invisible copies of the longest texts, to size the block (opacity 0: a hidden Column
        // would not lay out)
        Column {
            id:         statusSizer
            opacity:    0
            enabled:    false
            Repeater {
                model: [ qsTr("Ready to fly"), qsTr("Can't arm · 99"), qsTr("No GPS fix"), qsTr("Disconnected"), qsTr("Not ready") ]
                QGCLabel { text: modelData; font.pointSize: ScreenTools.mediumFontPointSize; font.bold: true }
            }
        }

        Row {
            anchors.left:           parent.left
            anchors.leftMargin:     parent._blockPad
            anchors.verticalCenter: parent.verticalCenter
            spacing:                _spacing * 2
            Rectangle {
                width:                  mainStatusLabel._dotSize
                height:                 width
                radius:                 width / 2
                color:                  _statusColor
                anchors.verticalCenter: parent.verticalCenter
            }
            QGCLabel {
                text:                   _statusText
                color:                  "white"
                font.pointSize:         ScreenTools.mediumFontPointSize
                font.bold:              true
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        Canvas {
            id:                     chevron
            // Down chevron, drawn: the "▾" character is missing from the Android font
            width:          Math.round(ScreenTools.defaultFontPixelHeight * 0.55)
            height:         Math.round(width * 0.6)
            property color color: _barDim
            onColorChanged: requestPaint()
            onPaint: {
                var c = getContext("2d")
                var lw = Math.max(1.5, height * 0.3)
                c.reset()
                c.strokeStyle = color
                c.lineWidth = lw
                c.lineCap = "round"
                c.lineJoin = "round"
                c.beginPath()
                c.moveTo(lw / 2, lw / 2)
                c.lineTo(width / 2, height - lw / 2)
                c.lineTo(width - lw / 2, lw / 2)
                c.stroke()
            }
            anchors.right:          parent.right
            anchors.rightMargin:    parent._blockPad
            anchors.verticalCenter: parent.verticalCenter
            visible:                !!_activeVehicle
        }

        QGCMouseArea {
            anchors.fill:   parent
            enabled:        _activeVehicle
            onClicked:      mainWindow.showIndicatorPopup(mainStatusLabel, sensorStatusInfoComponent)
        }
    }

    Item {
        Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 2
        height:                 1
    }

    FlightModeMenuIndicator {
        id:                     flightModeMenu
        Layout.preferredHeight: _root.height
        fontPointSize:          ScreenTools.mediumFontPointSize     // same size on the ground and in flight
        visible:                _activeVehicle
    }

    Item {
        Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * ScreenTools.largeFontPointRatio * 1.5
        height:                 1
        visible:                vtolModeLabel.visible
    }

    QGCLabel {
        id:                     vtolModeLabel
        Layout.preferredHeight: _root.height
        verticalAlignment:      Text.AlignVCenter
        text:                   _vtolInFWDFlight ? qsTr("FW(vtol)") : qsTr("MR(vtol)")
        color:                  "white"     // toolbar: dark in both colour schemes
        font.pointSize:         ScreenTools.largeFontPointSize
        visible:                _activeVehicle ? _activeVehicle.vtol && _vehicleInAir : false

        QGCMouseArea {
            anchors.fill:   parent
            onClicked:      mainWindow.showIndicatorPopup(vtolModeLabel, vtolTransitionComponent)
        }
    }

    Component {
        id: sensorStatusInfoComponent

        // Status popup: state (+ Reboot when disarmed, Arm / Disarm), link lost + Disconnect, why it can't arm, sensors.
        // Sized to its content (scrolls when taller than the window).
        Rectangle {
            id:             statusPopup
            width:          popupFlick.width  + _popPad * 2
            height:         popupFlick.height + _popPad * 2
            radius:         ScreenTools.defaultFontPixelHeight * 0.5
            color:          Qt.rgba(0.05, 0.06, 0.07, 0.95)      // dark panel, as the other toolbar popups
            border.color:   Qt.rgba(1, 1, 1, 0.12)

            property real _popPad:          ScreenTools.defaultFontPixelWidth * 1.5
            property bool _showAllSensors:  false
            property real _now:             Date.now()

            Timer {
                interval:   1000
                repeat:     true
                running:    _communicationLost
                triggeredOnStart: true
                onTriggered: statusPopup._now = Date.now()
            }

            // SYS_STATUS sensors (ArduPilot). "Pre-Arm Check" is left out: the status says it.
            property var _sensors: {
                var info = _activeVehicle ? _activeVehicle.sysStatusSensorInfo : null
                var names = info ? info.sensorNames : []
                var states = info ? info.sensorStatus : []
                var list = []
                for (var i = 0; i < names.length; i++) {
                    if (names[i] === "Pre-Arm Check") { continue }
                    // Sensor health only: waiting for a GPS fix is not a sensor fault (it is under "Why")
                    list.push({ name: names[i], state: states[i] })
                }
                return list
            }
            property var _problemSensors:   _sensors.filter(function(x) { return x.state === "Error" })
            property int _okSensors:        _sensors.filter(function(x) { return x.state === "Normal" }).length
            property int _unusedSensors:    _sensors.filter(function(x) { return x.state === "Disabled" }).length

            // Sensors whose fault does not usually stop arming: shown in orange
            readonly property var _minorSensors: [ "Terrain", "Logging", "Proximity", "Satellite Communication",
                                                   "Avoidance/collision prevention", "Optical flow", "Laser based position",
                                                   "Computer vision position", "GeoFence" ]
            function _sensorColor(x) {
                if (x.state === "Error")    { return _minorSensors.indexOf(x.name) >= 0 ? _orange : _red }
                if (x.state === "Normal")   { return _green }
                return _grey
            }
            function _lostTime() {
                var t = _lostSinceMs > 0 ? Math.max(0, Math.round((_now - _lostSinceMs) / 1000)) : 0
                return Math.floor(t / 60) + ":" + ("0" + (t % 60)).slice(-2)
            }

            // Brand header: Pantone 309 C (#003b4a) behind the state row, square bottom corners
            Rectangle {
                x:          1
                y:          1
                width:      parent.width - 2
                // Scrolls away with the state row when the popup is taller than the window
                height:     Math.max(0, statusPopup._popPad + stateRow.height + statusPopup._popPad * 0.6 - popupFlick.contentY)
                radius:     statusPopup.radius
                color:      "#003b4a"
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
            }

            QGCFlickable {
                id:                 popupFlick
                x:                  statusPopup._popPad
                y:                  statusPopup._popPad
                width:              ScreenTools.defaultFontPixelWidth * 40
                height:             Math.min(mainLayout.height, mainWindow.contentItem.height - (indicatorPopup.padding * 2) - statusPopup._popPad * 2 - ScreenTools.defaultFontPixelHeight * 4)
                flickableDirection: Flickable.VerticalFlick
                contentHeight:      mainLayout.height
                contentWidth:       width
                clip:               true

                ColumnLayout {
                    id:         mainLayout
                    width:      popupFlick.width
                    spacing:    ScreenTools.defaultFontPixelHeight * 0.5

                    // ---- State, with Arm / Disarm ----
                    RowLayout {
                        id:                 stateRow
                        Layout.fillWidth:   true
                        Layout.bottomMargin: statusPopup._popPad * 0.6
                        spacing:            _margins

                        Column {
                            Layout.fillWidth:   true
                            QGCLabel {
                                text:               qsTr("STATUS")
                                color:              _dimText
                                font.pointSize:     ScreenTools.smallFontPointSize
                                font.bold:          true
                                font.letterSpacing: 1.2
                            }
                            QGCLabel {
                                width:          parent.width
                                elide:          Text.ElideRight
                                text: {
                                    if (_communicationLost) { return qsTr("Link lost · %1").arg(statusPopup._lostTime()) }
                                    if (_armed && _activeVehicle) { return _statusText + " · " + _activeVehicle.flightMode }
                                    return _statusText.replace(/ · \d+$/, "")
                                }
                                color:          _statusColor
                                font.pointSize: ScreenTools.largeFontPointSize
                                font.bold:      true
                            }
                        }

                        // Reboot: only while disarmed (and connected), asks for confirmation
                        QGCButton {
                            id:                 rebootButton
                            Layout.alignment:   Qt.AlignVCenter
                            visible:            !!_activeVehicle && !_communicationLost && !_armed
                            text:               qsTr("Reboot")
                            onClicked: {
                                var v = _activeVehicle
                                mainWindow.hideIndicatorPopup()
                                mainWindow.showMessageDialog(qsTr("Reboot Vehicle"),
                                                             qsTr("Select Ok to reboot vehicle."),
                                                             StandardButton.Cancel | StandardButton.Ok,
                                                             function() { if (v && !v.armed) { v.rebootVehicle() } })
                            }
                        }

                        // Disarm stays in flight for emergencies: QGC turns it into Emergency stop
                        // (motors off) behind the confirm slider, so it says so
                        QGCButton {
                            id:                 armButton
                            Layout.alignment:   Qt.AlignVCenter
                            visible:            !_communicationLost
                            // FIXME: forceArm is not possible anymore if _healthAndArmingChecksSupported == true
                            enabled:            _armed || !_healthAndArmingChecksSupported || _activeVehicle.healthAndArmingCheckReport.canArm
                            text:               _armed ? (_inFlight ? qsTr("Emergency stop") : qsTr("Disarm"))
                                                       : (forceArm ? qsTr("Force Arm") : qsTr("Arm"))
                            property bool forceArm: false
                            property bool _inFlight: !!_activeVehicle && _activeVehicle.flying
                            onPressAndHold: forceArm = true
                            onClicked: {
                                if (_armed) {
                                    mainWindow.disarmVehicleRequest()
                                } else {
                                    if (forceArm) {
                                        mainWindow.forceArmVehicleRequest()
                                    } else {
                                        mainWindow.armVehicleRequest()
                                    }
                                }
                                forceArm = false
                                mainWindow.hideIndicatorPopup()
                            }
                        }
                    }

                    // ---- Link lost: Disconnect (tap twice) ----
                    QGCLabel {
                        Layout.fillWidth:   true
                        visible:            _communicationLost
                        wrapMode:           Text.WordWrap
                        text:               qsTr("QGC keeps trying to reconnect. Vehicle values are the last received.")
                        color:              _dimText
                    }
                    QGCButton {
                        id:                 disconnectButton
                        visible:            _communicationLost
                        text:               _confirm ? qsTr("Tap again to disconnect") : qsTr("Disconnect vehicle")
                        property bool _confirm: false
                        Timer { id: disconnectDisarm; interval: 3000; onTriggered: disconnectButton._confirm = false }
                        onClicked: {
                            if (!_confirm) {
                                _confirm = true
                                disconnectDisarm.restart()
                                return
                            }
                            _confirm = false
                            mainWindow.hideIndicatorPopup()
                            if (_activeVehicle) { _activeVehicle.closeVehicle() }
                        }
                    }

                    // ---- Why it can't arm: PreArm failures (as ArduPilot repeats them) and GPS ----
                    Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(1, 1, 1, 0.1); visible: whyCol.visible }
                    ColumnLayout {
                        id:                 whyCol
                        Layout.fillWidth:   true
                        visible:            !_communicationLost && _problemCount > 0
                        spacing:            _spacing

                        QGCLabel {
                            text:               qsTr("WHY")
                            color:              _dimText
                            font.pointSize:     ScreenTools.smallFontPointSize
                            font.bold:          true
                            font.letterSpacing: 1.2
                            bottomPadding:      _spacing
                        }
                        Repeater {
                            model: _failureCount > 0 ? _failures : []
                            RowLayout {
                                Layout.fillWidth:   true
                                spacing:            _spacing * 2
                                Rectangle {
                                    Layout.alignment:       Qt.AlignVCenter
                                    Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 0.45
                                    Layout.preferredHeight: Layout.preferredWidth
                                    radius:                 width / 2
                                    color:                  _red
                                }
                                QGCLabel { text: modelData.text; wrapMode: Text.WordWrap; Layout.maximumWidth: popupFlick.width * 0.7 }
                                QGCLabel {
                                    Layout.fillWidth:   true
                                    visible:            /^gps/i.test(modelData.text) && text !== ""
                                    text:               _gpsDetail()
                                    color:              _dimText
                                }
                            }
                        }
                        RowLayout {
                            visible: _noGps && !_gpsFailureListed
                            spacing: _spacing * 2
                            Rectangle {
                                Layout.alignment:       Qt.AlignVCenter
                                Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 0.45
                                Layout.preferredHeight: Layout.preferredWidth
                                radius:                 width / 2
                                color:                  _orange
                            }
                            QGCLabel { text: qsTr("Waiting for GPS") }
                            QGCLabel { text: _gpsDetail(); color: _dimText; visible: text !== "" }
                        }
                    }

                    // ---- Sensors (SYS_STATUS): problems listed, the rest as a count ----
                    Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(1, 1, 1, 0.1); visible: sensorsCol.visible }
                    ColumnLayout {
                        id:                 sensorsCol
                        Layout.fillWidth:   true
                        visible:            !_communicationLost && !_healthAndArmingChecksSupported && statusPopup._sensors.length > 0
                        spacing:            _spacing

                        RowLayout {
                            spacing: _spacing * 2
                            QGCLabel {
                                text:               qsTr("SENSORS")
                                color:              _dimText
                                font.pointSize:     ScreenTools.smallFontPointSize
                                font.bold:          true
                                font.letterSpacing: 1.2
                            }
                            QGCLabel {
                                property int n: statusPopup._problemSensors.length
                                text:           n === 0 ? qsTr("all OK") : (n === 1 ? qsTr("1 problem") : qsTr("%1 problems").arg(n))
                                color:          n === 0 ? _green : _red
                                font.pointSize: ScreenTools.smallFontPointSize
                                font.bold:      true
                            }
                        }
                        Item { Layout.preferredHeight: _spacing; Layout.preferredWidth: 1 }

                        // The problems (or every sensor with "Show all")
                        Repeater {
                            model: statusPopup._showAllSensors ? statusPopup._sensors : statusPopup._problemSensors
                            RowLayout {
                                Layout.fillWidth:   true
                                spacing:            _spacing * 2
                                Rectangle {
                                    Layout.alignment:       Qt.AlignVCenter
                                    Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 0.45
                                    Layout.preferredHeight: Layout.preferredWidth
                                    radius:                 width / 2
                                    color:                  statusPopup._sensorColor(modelData)
                                }
                                QGCLabel { text: modelData.name; Layout.fillWidth: true; elide: Text.ElideRight }
                                QGCLabel {
                                    text:   modelData.state === "Error" ? qsTr("unhealthy") : (modelData.state === "Normal" ? qsTr("OK") : qsTr("not used"))
                                    color:  _dimText
                                }
                            }
                        }

                        // Summary + Show all / Show less
                        RowLayout {
                            spacing: _spacing * 2
                            Rectangle {
                                Layout.alignment:       Qt.AlignVCenter
                                Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 0.45
                                Layout.preferredHeight: Layout.preferredWidth
                                radius:                 width / 2
                                color:                  _green
                                visible:                !statusPopup._showAllSensors
                            }
                            QGCLabel {
                                visible:    !statusPopup._showAllSensors
                                text:       statusPopup._unusedSensors > 0 ? qsTr("%1 OK  ·  %2 not used").arg(statusPopup._okSensors).arg(statusPopup._unusedSensors)
                                                                           : qsTr("%1 OK").arg(statusPopup._okSensors)
                                color:      _dimText
                            }
                            QGCLabel {
                                text:       statusPopup._showAllSensors ? qsTr("Show less") : qsTr("Show all  ›")
                                color:      "#c2e76b"
                                QGCMouseArea {
                                    anchors.fill:       parent
                                    anchors.margins:    -ScreenTools.defaultFontPixelHeight * 0.5     // easier to tap
                                    onClicked:          statusPopup._showAllSensors = !statusPopup._showAllSensors
                                }
                            }
                        }
                    }

                    QGCLabel {
                        text:               qsTr("Arming Check Report:")
                        visible:            _healthAndArmingChecksSupported && _activeVehicle.healthAndArmingCheckReport.problemsForCurrentMode.count > 0
                    }
                    // List health and arming checks
                    QGCListView {
                        visible:            _healthAndArmingChecksSupported
                        anchors.margins:    ScreenTools.defaultFontPixelHeight
                        spacing:            ScreenTools.defaultFontPixelWidth
                        width:              mainWindow.width * 0.66666
                        height:             contentHeight
                        model:              _activeVehicle ? _activeVehicle.healthAndArmingCheckReport.problemsForCurrentMode : null
                        delegate:           listdelegate
                    }

                    FactPanelController {
                        id: controller
                    }

                    Component {
                        id: listdelegate

                        Column {
                            width:      parent ? parent.width : 0
                            Row {
                                width:  parent.width
                                QGCLabel {
                                    id:           message
                                    text:         object.message
                                    wrapMode:     Text.WordWrap
                                    textFormat:   TextEdit.RichText
                                    width:        parent.width - arrowDownIndicator.width
                                    color:        object.severity == 'error' ? qgcPal.colorRed : object.severity == 'warning' ? qgcPal.colorOrange : qgcPal.text
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: {
                                            if (object.description != "")
                                                object.expanded = !object.expanded
                                        }
                                    }
                                }

                                QGCColoredImage {
                                    id:                     arrowDownIndicator
                                    height:                 1.5 * ScreenTools.defaultFontPixelWidth
                                    width:                  height
                                    source:                 "/qmlimages/arrow-down.png"
                                    color:                  qgcPal.text
                                    visible:                object.description != ""
                                    MouseArea {
                                        anchors.fill:       parent
                                        onClicked:          object.expanded = !object.expanded
                                    }
                                }
                            }
                            Rectangle {
                                property var margin:      ScreenTools.defaultFontPixelWidth
                                id:                       descriptionRect
                                width:                    parent.width
                                height:                   description.height + margin
                                color:                    qgcPal.windowShade
                                visible:                  false
                                Connections {
                                    target:               object
                                    function onExpandedChanged() {
                                        if (object.expanded) {
                                            description.height = description.preferredHeight
                                        } else {
                                            description.height = 0
                                        }
                                    }
                                }

                                Behavior on height {
                                    NumberAnimation {
                                        id: animation
                                        duration: 150
                                        onRunningChanged: {
                                            descriptionRect.visible = animation.running || object.expanded
                                        }
                                    }
                                }
                                QGCLabel {
                                    id:                 description
                                    anchors.centerIn:   parent
                                    width:              parent.width - parent.margin * 2
                                    height:             0
                                    text:               object.description
                                    textFormat:         TextEdit.RichText
                                    wrapMode:           Text.WordWrap
                                    clip:               true
                                    property var fact:  null
                                    onLinkActivated: {
                                        if (link.startsWith('param://')) {
                                            var paramName = link.substr(8);
                                            fact = controller.getParameterFact(-1, paramName, true)
                                            if (fact != null) {
                                                paramEditorDialogComponent.createObject(mainWindow).open()
                                            }
                                        } else {
                                            Qt.openUrlExternally(link);
                                        }
                                    }
                                }

                                Component {
                                    id: paramEditorDialogComponent

                                    ParameterEditorDialog {
                                        title:          qsTr("Edit Parameter")
                                        fact:           description.fact
                                        destroyOnClose: true
                                    }
                                }
                            }
                        }
                    }

                }
            }
        }
    }

    Component {
        id: vtolTransitionComponent

        Rectangle {
            width:          mainLayout.width   + (_margins * 2)
            height:         mainLayout.height  + (_margins * 2)
            radius:         ScreenTools.defaultFontPixelHeight * 0.5
            color:          qgcPal.window
            border.color:   qgcPal.text

            QGCButton {
                id:                 mainLayout
                anchors.margins:    _margins
                anchors.top:        parent.top
                anchors.left:       parent.left
                text:               _vtolInFWDFlight ? qsTr("Transition to Multi-Rotor") : qsTr("Transition to Fixed Wing")

                onClicked: {
                    if (_vtolInFWDFlight) {
                        mainWindow.vtolTransitionToMRFlightRequest()
                    } else {
                        mainWindow.vtolTransitionToFwdFlightRequest()
                    }
                    mainWindow.hideIndicatorPopup()
                }
            }
        }
    }
}

