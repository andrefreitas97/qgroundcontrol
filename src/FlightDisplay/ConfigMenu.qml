import QtQuick                  2.3
import QtQuick.Controls         1.2
import QtQuick.Controls.Styles  1.4
import QtQuick.Dialogs          1.2
import QtLocation               5.3
import QtPositioning            5.3
import QtQuick.Layouts          1.2

import QGroundControl                           1.0
import QGroundControl.ScreenTools               1.0
import QGroundControl.Controls                  1.0
import QGroundControl.Palette                   1.0
import QGroundControl.Vehicle                   1.0
import QGroundControl.FlightMap                 1.0

import QGroundControl.FactSystem    1.0
import QGroundControl.FactControls  1.0

import QGroundControl.NTRIP          1.0

Component {
    id: messageDialogComponent
    QGCPopupDialog {
        id:         configMenuDialog
        title:      qsTr("Configure vehicle")
        buttons:    StandardButton.Close

        property var  acceptFunction:     null

        property var    _activeVehicle:             QGroundControl.multiVehicleManager.activeVehicle

        property bool  _initialConnectComplete: _activeVehicle ? _activeVehicle.initialConnectComplete : false
        property bool  _isVehicleArmed:         _initialConnectComplete ? _activeVehicle.armed : false

        // Close when the vehicle goes away (reboot, link lost, another vehicle): the parameters shown
        // here belong to it, and the menu can only be opened again once it is back
        property bool  _linkLost:               _activeVehicle ? _activeVehicle.vehicleLinkManager.communicationLost : true
        on_LinkLostChanged:                     if (_linkLost) close()
        on_ActiveVehicleChanged:                close()

        // Bravo airframe gate (from BRD_SERIAL_NUM). Several rows below are only meaningful on that airframe.
        property bool  _bravo:                  _activeVehicle ? _activeVehicle.droneFamily === "bravo" : false

        // ---- Payload (was the Payload page in Application Settings) ----
        // Bravo: front gimbal camera (ZT6 / ZIO) and rear payload (gripper / Eel tag SDR).
        // Petrel: Eel tag SDR only. Other models: no payload section.
        // The choices are app settings (kept by QGC, not the vehicle), so each model only reads the
        // payloads it can have: a gripper left selected from a Bravo is ignored on a Petrel.
        property bool  _petrel:                 _activeVehicle ? _activeVehicle.droneFamily === "petrel" : false
        property bool  _payloadShown:           _bravo || _petrel
        property bool  _payloadEditable:        !!_activeVehicle && !_isVehicleArmed
        property var   _appSettings:            QGroundControl.settingsManager.appSettings
        readonly property string _frontPayload: _appSettings.gimbalCameraZT6.value ? "zt6" :
                                                _appSettings.gimbalCameraZIO.value ? "zio" :
                                                _appSettings.gimbalCameraA8.value  ? "a8"  : "none"
        readonly property string _rearPayload:  _appSettings.payloadEelSdr.value ? "eelsdr" :
                                                (_bravo && _appSettings.payloadgripper.value === true) ? "gripper" : "none"
        // Fitting the gripper moves the position source off optical flow (SRCSEL_MODE 2 = Opflow + Baro)
        readonly property bool   _gripperMovesOffOpflow: !!param1 && param1.rawValue == 2

        function _payloadName(p) {
            switch (p) {
            case "zt6":     return qsTr("ZT6")
            case "zio":     return qsTr("ZIO")
            case "a8":      return qsTr("A8")
            case "gripper": return qsTr("Gripper")
            case "eelsdr":  return qsTr("Eel Tag SDR")
            }
            return qsTr("None")
        }

        // Every change is confirmed first, then the vehicle reboot is offered
        function _requestFrontPayload(choice) {
            if (!_payloadEditable || choice === _frontPayload) {
                return
            }
            mainWindow.showMessageDialog(qsTr("Change front payload"),
                                         qsTr("Switch the front payload from %1 to %2?\n\nThe vehicle needs a reboot for the change to take effect.")
                                             .arg(_payloadName(_frontPayload)).arg(_payloadName(choice)),
                                         StandardButton.Cancel | StandardButton.Ok,
                                         function() { _applyFrontPayload(choice); _offerReboot() })
        }
        function _requestRearPayload(choice) {
            if (!_payloadEditable || choice === _rearPayload) {
                return
            }
            // Eel tag SDR on / off without the gripper involved: it changes nothing on the drone (it only
            // shows the EEL TAGS tools), so it takes effect at once, without a confirmation or a reboot.
            // The gripper and the SDR share the rear mount, so a change to or from the gripper still goes
            // through the confirmation and the reboot.
            if (_petrel || (choice !== "gripper" && _rearPayload !== "gripper")) {
                _applyRearPayload(choice)
                return
            }
            var text = qsTr("Switch the rear payload from %1 to %2?").arg(_payloadName(_rearPayload)).arg(_payloadName(choice))
            if (choice === "gripper") {
                if (_gripperMovesOffOpflow) {
                    text += qsTr("\n\nThe position source changes from Opflow + Baro to GPS + Baro: a load on the gripper can block the optical flow sensor.")
                }
                text += qsTr("\n\nThe gripper servo moves as soon as it is set up: keep hands clear.")
            } else if (_rearPayload === "gripper") {
                text += qsTr("\n\nThe gripper servo output is switched off.")
            }
            mainWindow.showMessageDialog(qsTr("Change rear payload"),
                                         text + qsTr("\n\nThe vehicle needs a reboot for the change to take effect."),
                                         StandardButton.Cancel | StandardButton.Ok,
                                         function() { _applyRearPayload(choice); _offerReboot() })
        }

        // Front: leaving a gimbal camera puts the video back on the FPV stream; choosing None also
        // disables the old mount. Selecting a camera overwrites the mount 1 parameters.
        function _applyFrontPayload(choice) {
            var v = _activeVehicle
            if (!v) {
                return
            }
            var vs  = QGroundControl.settingsManager.videoSettings
            var was = _frontPayload
            if (was !== "none") {
                vs.rtspUrl.value = vs.rtspUrlFPV.value
                v.sendSetMountFPVAction()
            }
            if (choice === "none") {
                if (was === "zt6")      v.sendDisableMountZT6Action()
                else if (was === "zio") v.sendDisableMountZIOAction()
                else if (was === "a8")  v.sendDisableMountA8Action()
            }
            _appSettings.gimbalCameraA8.value  = false
            _appSettings.gimbalCameraZT6.value = choice === "zt6"
            _appSettings.gimbalCameraZIO.value = choice === "zio"
            if (choice === "zt6")      v.sendEnableMountZT6Action()
            else if (choice === "zio") v.sendEnableMountZIOAction()
        }
        function _applyRearPayload(choice) {
            var v = _activeVehicle
            if (!v) {
                return
            }
            _appSettings.payloadEelSdr.value = choice === "eelsdr"
            if (_petrel) {
                return      // no gripper on the Petrel: leave a Bravo's gripper setting alone
            }
            var wasGripper = _rearPayload === "gripper"
            _appSettings.payloadgripper.value = choice === "gripper"
            if (choice === "gripper") {
                v.setPayloadType(0)
                // A load on the gripper can block the optical flow sensor: leave Opflow + Baro for
                // GPS + Baro. Full GPS (and GPS + Baro) are kept as they are.
                if (_gripperMovesOffOpflow) {
                    v.sendPositionAction(1)
                }
            } else if (wasGripper && controller.parameterExists(-1, "SERVO12_FUNCTION")) {
                // Gripper removed: switch its servo output off again (setPayloadType(0) set it to 28)
                controller.getParameterFact(-1, "SERVO12_FUNCTION").rawValue = 0
            }
        }
        // "Reboot now" or "Later". Either way the Payload section reminds that a reboot is needed until the
        // drone has rebooted (GuidedActionsController.payloadRebootPending), so it cannot be forgotten.
        function _offerReboot() {
            var v = _activeVehicle
            _guidedController.payloadRebootPending = true
            // Deferred: the confirmation dialog is still closing
            Qt.callLater(function() {
                if (!v || v.armed) {
                    return
                }
                payloadRebootDialogComponent.createObject(mainWindow, { acceptFunction: function() { v.rebootVehicle() } }).open()
            })
        }
        function _confirmReboot() {
            var v = _activeVehicle
            if (!v || v.armed) {
                return
            }
            mainWindow.showMessageDialog(qsTr("Reboot Vehicle"),
                                         qsTr("Select Ok to reboot vehicle."),
                                         StandardButton.Cancel | StandardButton.Ok,
                                         function() { v.rebootVehicle(); configMenuDialog.close() })
        }

        Component {
            id: payloadRebootDialogComponent
            QGCSimpleMessageDialog {
                title:              qsTr("Payload Changed")
                text:               qsTr("Reboot the vehicle for the payload change to take effect.")
                buttons:            StandardButton.Ok | StandardButton.Cancel
                acceptButtonText:   qsTr("Reboot now")
                rejectButtonText:   qsTr("Later")
            }
        }

        // Grid metrics. Fixed label/status column widths are what keep every row aligned.
        property real  _iconSize:               ScreenTools.defaultFontPixelHeight * 1.5
        property real  _labelColWidth:          ScreenTools.defaultFontPixelWidth * 20
        property real  _statusColWidth:         ScreenTools.defaultFontPixelWidth * 14

        FactPanelController { id: controller }

        property Fact param1: controller.getParameterFact(-1, "SRCSEL_MODE")
        property bool showGPSBaro: !!param1 && (param1.value == 1)
        property bool showOpFlowBaro: !!param1 && (param1.value == 2)
        property bool showFullGPS: !!param1 && (param1.value == 3)

        property Fact param5: controller.getParameterFact(-1, "EK3_SRC1_POSZ")
        property bool showGPSheight: !!param5 && (param5.value == 3)

        property Fact param6: controller.getParameterFact(-1, "EK3_SRC1_POSZ")
        property bool showBaro: !!param6 && (param6.value == 1)

        property Fact param7: controller.getParameterFact(-1, "SCR_USER1")
        property bool showLandingAssistON: !!param7 && (param7.value == 1)
        property bool showLandingAssistOFF: !!param7 && (param7.value == 0)

        property Fact param8: controller.getParameterFact(-1, "AVOID_ENABLE")
        property bool showProximityAvoidance: !!param8 && (param8.value == 2 || param8.value == 3 || param8.value == 6 || param8.value == 7)

        property Fact param9: controller.getParameterFact(-1, "SCR_USER3")
        property bool showSlow: !!param9 && (param9.value == 1)
        property bool showNormal: !!param9 && (param9.value == 2)
        property bool showFast: !!param9 && (param9.value == 3)

        property Fact param10: controller.getParameterFact(-1, "RNGFND1_TYPE")
        property Fact param11: controller.getParameterFact(-1, "RNGFND1_ORIENT")
        property bool showSurfaceTracking: !!param10 && !!param11 && (param10.value != 0 && param11.value == 25)

        property bool landingLightAvailable: controller.parameterExists(-1, "LIGHT_LANDING")

        property Fact param13: controller.getParameterFact(-1, "LIGHT_LANDING", false /* reportMissing */)
        property bool showLandingLightOFF: !!param13 && (param13.value == 0)
        property bool showLandingLightON: !!param13 && (param13.value == 1)
        property bool showLandingLightAUTO: !!param13 && (param13.value == 2)

        // Speed mode can only be changed from Loiter. Null safe: _activeVehicle is undefined
        // whenever no vehicle is connected, which otherwise throws binding errors.
        property bool speedModeAvailable: _bravo && _activeVehicle

        // Rangefinder availability from the SYS_STATUS laser sensor bits (present + healthy).
        // This stays valid while the drone is stationary and correctly goes false on
        // disconnect. Note: ArduPilot latches these bits at boot, so a hot-reconnect of
        // the sensor requires a reboot before it reads as available again.
        property bool _rangefinderPresent: _activeVehicle ? ((_activeVehicle.sensorsPresentBits & Vehicle.SysStatusSensorLaserPosition) !== 0) : false
        property bool _rangefinderHealthy: _activeVehicle ? ((_activeVehicle.sensorsHealthBits  & Vehicle.SysStatusSensorLaserPosition) !== 0) : false
        property bool _rangefinderOk:      _rangefinderPresent && _rangefinderHealthy

        property Fact ntripEnabledFact: QGroundControl.settingsManager.ntripSettings.ntripServerConnectEnabled
        property bool showNtripON:  ntripEnabledFact.rawValue
        property bool showNtripOFF: !ntripEnabledFact.rawValue

        // Live NTRIP connection status (independent of the enable flag)
        property string ntripStatusText: {
            try {
                return NTRIPManager ? (NTRIPManager.ntripStatus || qsTr("Disconnected")) : qsTr("N/A")
            } catch (e) {
                return qsTr("Disconnected")
            }
        }
        property color ntripStatusColor: {
            try {
                if (!ntripEnabledFact.rawValue) return qgcPal.colorGrey
                if (!NTRIPManager) return qgcPal.text
                var lower = (NTRIPManager.ntripStatus || "").toLowerCase()
                if (lower.indexOf("retrying") !== -1) return qgcPal.colorRed   // any failure, being retried
                if (lower.indexOf("error") !== -1 || lower.indexOf("failed") !== -1) return qgcPal.colorRed
                if (lower.indexOf("disconnected") !== -1) return qgcPal.colorOrange
                if (lower.indexOf("connecting")   !== -1) return qgcPal.colorOrange
                if (lower.indexOf("connected")    !== -1) return qgcPal.colorGreen
                return qgcPal.text
            } catch (e) {
                return qgcPal.text
            }
        }

        onRejected:{
            _guidedController.closeAll()
            close()
        }

        onAccepted: {
            if (acceptFunction) {
                close()
            }
        }

        GridLayout {
            id:                         configGrid
            anchors.margins:            _margins
            anchors.top:                parent.top
            anchors.horizontalCenter:   parent.horizontalCenter
            columns:                    4
            columnSpacing:              ScreenTools.defaultFontPixelWidth * 1.5
            rowSpacing:                 ScreenTools.defaultFontPixelHeight * 0.5

            // ============================ Payload ============================
            QGCLabel {
                text:               qsTr("Payload")
                font.bold:          true
                font.pointSize:     ScreenTools.smallFontPointSize
                color:              qgcPal.colorGrey
                Layout.columnSpan:  4
                Layout.topMargin:   ScreenTools.defaultFontPixelHeight * 0.25
                visible:            _payloadShown
            }

            // ---- Front payload (Bravo) ----
            QGCColoredImage {
                Layout.preferredWidth:  _iconSize
                Layout.preferredHeight: _iconSize
                Layout.alignment:       Qt.AlignVCenter
                sourceSize.width:       _iconSize
                fillMode:               Image.PreserveAspectFit
                source:                 "/res/payload.svg"
                color:                  _payloadEditable ? qgcPal.buttonText : qgcPal.colorGrey
                visible:                _bravo
            }
            QGCLabel {
                text:                   qsTr("Front")
                font.bold:              true
                Layout.minimumWidth:    _labelColWidth
                Layout.alignment:       Qt.AlignVCenter
                visible:                _bravo
            }
            RowLayout {
                Layout.columnSpan:  2
                spacing:            ScreenTools.defaultFontPixelWidth
                visible:            _bravo
                Repeater {
                    model: [["none", qsTr("None")], ["zt6", qsTr("ZT6")], ["zio", qsTr("ZIO")]]
                    QGCRadioButton {
                        text:       modelData[1]
                        // Not auto-exclusive: a click would uncheck the current choice before it is
                        // confirmed (and it would stay unchecked after Cancel). The checked state
                        // only follows the setting.
                        autoExclusive: false
                        enabled:    _payloadEditable
                        checked:    _frontPayload === modelData[0]
                        // A click checks the button: put the binding back, the setting changes only
                        // once the change is confirmed
                        onClicked: {
                            checked = Qt.binding(function() { return _frontPayload === modelData[0] })
                            _requestFrontPayload(modelData[0])
                        }
                    }
                }
            }

            // ---- Rear payload (Bravo) ----
            QGCColoredImage {
                Layout.preferredWidth:  _iconSize
                Layout.preferredHeight: _iconSize
                Layout.alignment:       Qt.AlignVCenter
                sourceSize.width:       _iconSize
                fillMode:               Image.PreserveAspectFit
                source:                 "/res/payload.svg"
                color:                  _payloadEditable ? qgcPal.buttonText : qgcPal.colorGrey
                visible:                _bravo
            }
            QGCLabel {
                text:                   qsTr("Rear")
                font.bold:              true
                Layout.minimumWidth:    _labelColWidth
                Layout.alignment:       Qt.AlignVCenter
                visible:                _bravo
            }
            RowLayout {
                Layout.columnSpan:  2
                spacing:            ScreenTools.defaultFontPixelWidth
                visible:            _bravo
                Repeater {
                    model: [["none", qsTr("None")], ["gripper", qsTr("Gripper")], ["eelsdr", qsTr("Eel SDR")]]
                    QGCRadioButton {
                        text:       modelData[1]
                        // Not auto-exclusive: a click would uncheck the current choice before it is
                        // confirmed (and it would stay unchecked after Cancel). The checked state
                        // only follows the setting.
                        autoExclusive: false
                        enabled:    _payloadEditable
                        checked:    _rearPayload === modelData[0]
                        // A click checks the button: put the binding back, the setting changes only
                        // once the change is confirmed
                        onClicked: {
                            checked = Qt.binding(function() { return _rearPayload === modelData[0] })
                            _requestRearPayload(modelData[0])
                        }
                    }
                }
            }

            // ---- Eel tag SDR (Petrel) ----
            QGCColoredImage {
                Layout.preferredWidth:  _iconSize
                Layout.preferredHeight: _iconSize
                Layout.alignment:       Qt.AlignVCenter
                sourceSize.width:       _iconSize
                fillMode:               Image.PreserveAspectFit
                source:                 "/res/payload.svg"
                color:                  _payloadEditable ? qgcPal.buttonText : qgcPal.colorGrey
                visible:                _petrel
            }
            QGCLabel {
                text:                   qsTr("Eel Tag SDR")
                font.bold:              true
                Layout.minimumWidth:    _labelColWidth
                Layout.alignment:       Qt.AlignVCenter
                visible:                _petrel
            }
            RowLayout {
                Layout.columnSpan:  2
                spacing:            ScreenTools.defaultFontPixelWidth
                visible:            _petrel
                Repeater {
                    model: [["none", qsTr("Off")], ["eelsdr", qsTr("On")]]
                    QGCRadioButton {
                        text:       modelData[1]
                        // Not auto-exclusive: a click would uncheck the current choice before it is
                        // confirmed (and it would stay unchecked after Cancel). The checked state
                        // only follows the setting.
                        autoExclusive: false
                        enabled:    _payloadEditable
                        checked:    _rearPayload === modelData[0]
                        // A click checks the button: put the binding back, the setting changes only
                        // once the change is confirmed
                        onClicked: {
                            checked = Qt.binding(function() { return _rearPayload === modelData[0] })
                            _requestRearPayload(modelData[0])
                        }
                    }
                }
            }

            // ---- Note: why it is locked while armed, otherwise that a change needs a reboot ----
            Item {
                width:      1
                height:     1
                visible:    _payloadShown
            }
            QGCLabel {
                Layout.columnSpan:  3
                text:               _isVehicleArmed ? qsTr("Disarm to change the payload")
                                                    : qsTr("Camera and gripper changes ask to confirm, then offer a reboot. The Eel SDR switches at once.")
                color:              _isVehicleArmed ? qgcPal.colorOrange : qgcPal.colorGrey
                font.bold:          _isVehicleArmed
                font.pointSize:     ScreenTools.smallFontPointSize
                visible:            _payloadShown
            }

            // ---- Reminder after "Later": stays until the drone has rebooted ----
            Item {
                width:      1
                height:     1
                visible:    _payloadShown && _guidedController.payloadRebootPending
            }
            QGCLabel {
                Layout.columnSpan:  2
                text:               qsTr("Reboot needed for the payload change")
                color:              qgcPal.colorOrange
                font.bold:          true
                font.pointSize:     ScreenTools.smallFontPointSize
                visible:            _payloadShown && _guidedController.payloadRebootPending
            }
            QGCButton {
                text:       qsTr("Reboot")
                enabled:    !!_activeVehicle && !_isVehicleArmed
                visible:    _payloadShown && _guidedController.payloadRebootPending
                onClicked:  _confirmReboot()
            }

            // ============================ Positioning ============================
            QGCLabel {
                text:               qsTr("Positioning")
                font.bold:          true
                font.pointSize:     ScreenTools.smallFontPointSize
                color:              qgcPal.colorGrey
                Layout.columnSpan:  4
                Layout.topMargin:   ScreenTools.defaultFontPixelHeight * 0.25
            }

            // ---- Position source (segmented) ----
            QGCColoredImage {
                Layout.preferredWidth:  _iconSize
                Layout.preferredHeight: _iconSize
                Layout.alignment:       Qt.AlignVCenter
                sourceSize.width:       _iconSize
                fillMode:               Image.PreserveAspectFit
                source:                 "/res/position.svg"
                color:                  _bravo ? qgcPal.buttonText : qgcPal.colorGrey
            }
            QGCLabel {
                text:                   qsTr("Position source")
                font.bold:              true
                Layout.minimumWidth:    _labelColWidth
                Layout.alignment:       Qt.AlignVCenter
            }
            RowLayout {
                Layout.columnSpan:  2
                spacing:            ScreenTools.defaultFontPixelWidth
                QGCRadioButton {
                    text:           qsTr("GPS + Baro")
                    enabled:        _bravo
                    checked:        showGPSBaro
                    onClicked:      _activeVehicle.sendPositionAction(1)
                }
                QGCRadioButton {
                    text:           qsTr("Opflow + Baro")
                    // Not with the gripper fitted: a load on it can block the optical flow sensor
                    enabled:        _bravo && _rearPayload !== "gripper"
                    checked:        showOpFlowBaro
                    onClicked:      _activeVehicle.sendPositionAction(2)
                }
                QGCRadioButton {
                    text:           qsTr("Full GPS")
                    enabled:        _bravo
                    checked:        showFullGPS
                    onClicked:      _activeVehicle.sendPositionAction(3)
                }
            }

            // ---- NTRIP (RTK) (toggle + live status) ----
            QGCColoredImage {
                Layout.preferredWidth:  _iconSize
                Layout.preferredHeight: _iconSize
                Layout.alignment:       Qt.AlignVCenter
                sourceSize.width:       _iconSize
                fillMode:               Image.PreserveAspectFit
                source:                 "/res/location.svg"
                color:                  ntripStatusColor
            }
            QGCLabel {
                text:                   qsTr("NTRIP (RTK)")
                font.bold:              true
                Layout.minimumWidth:    _labelColWidth
                Layout.alignment:       Qt.AlignVCenter
            }
            QGCSwitch {
                Layout.alignment:   Qt.AlignVCenter
                checked:            showNtripON
                onClicked:          ntripEnabledFact.rawValue = checked
            }
            QGCLabel {
                Layout.alignment:       Qt.AlignVCenter
                Layout.minimumWidth:    _statusColWidth
                // Error texts can be long (e.g. mountpoint not found): wrap instead of widening the menu
                Layout.maximumWidth:    _statusColWidth * 1.6
                wrapMode:               Text.WordWrap
                text:                   ntripEnabledFact.rawValue ? ntripStatusText : qsTr("Off")
                color:                  ntripStatusColor
            }

            // ---- NTRIP mountpoint (read-only, to check it at a glance; edit in Application Settings) ----
            Item { Layout.preferredWidth: _iconSize; Layout.preferredHeight: 1 }
            QGCLabel {
                property string _mount: QGroundControl.settingsManager.ntripSettings.ntripMountpoint.rawValue
                Layout.columnSpan:      3
                Layout.topMargin:       -ScreenTools.defaultFontPixelHeight * 0.4
                font.pointSize:         ScreenTools.smallFontPointSize
                color:                  qgcPal.colorGrey
                text:                   qsTr("Mountpoint: %1").arg(_mount !== "" ? _mount : qsTr("not set"))
            }

            // ---- Surface tracking (toggle) ----
            QGCColoredImage {
                Layout.preferredWidth:  _iconSize
                Layout.preferredHeight: _iconSize
                Layout.alignment:       Qt.AlignVCenter
                sourceSize.width:       _iconSize
                fillMode:               Image.PreserveAspectFit
                source:                 "/res/surface.svg"
                color:                  (!showSurfaceTracking || !_rangefinderOk) ? qgcPal.colorGrey :
                                        (QGroundControl.settingsManager.appSettings.surfaceTracking.value ? qgcPal.colorGreen : qgcPal.colorRed)
            }
            QGCLabel {
                text:                   qsTr("Surface tracking")
                font.bold:              true
                Layout.minimumWidth:    _labelColWidth
                Layout.alignment:       Qt.AlignVCenter
            }
            QGCSwitch {
                Layout.alignment:   Qt.AlignVCenter
                enabled:            showSurfaceTracking && _rangefinderOk
                checked:            QGroundControl.settingsManager.appSettings.surfaceTracking.value
                onClicked: {
                    QGroundControl.settingsManager.appSettings.surfaceTracking.value = checked
                    _activeVehicle.setSurfaceTracking(checked ? 1 : 0)
                }
            }
            QGCLabel {
                Layout.alignment:       Qt.AlignVCenter
                Layout.minimumWidth:    _statusColWidth
                text:                   !showSurfaceTracking ? qsTr("Not configured") :
                                        !_rangefinderPresent ? qsTr("No rangefinder") :
                                        !_rangefinderHealthy ? qsTr("Rangefinder fault") :
                                        (QGroundControl.settingsManager.appSettings.surfaceTracking.value ? qsTr("On") : qsTr("Off"))
                color:                  !showSurfaceTracking   ? qgcPal.colorGrey :
                                        !_rangefinderOk        ? qgcPal.colorRed  :
                                        (QGroundControl.settingsManager.appSettings.surfaceTracking.value ? qgcPal.colorGreen : qgcPal.colorGrey)
            }

            // ============================== Flight ==============================
            QGCLabel {
                text:               qsTr("Flight")
                font.bold:          true
                font.pointSize:     ScreenTools.smallFontPointSize
                color:              qgcPal.colorGrey
                Layout.columnSpan:  4
                Layout.topMargin:   ScreenTools.defaultFontPixelHeight * 0.4
            }

            // ---- Speed mode (segmented) ----
            QGCColoredImage {
                Layout.preferredWidth:  _iconSize
                Layout.preferredHeight: _iconSize
                Layout.alignment:       Qt.AlignVCenter
                sourceSize.width:       _iconSize
                fillMode:               Image.PreserveAspectFit
                source:                 "/res/action.svg"
                color:                  speedModeAvailable ? qgcPal.buttonText : qgcPal.colorGrey
            }
            QGCLabel {
                text:                   qsTr("Speed mode")
                font.bold:              true
                Layout.minimumWidth:    _labelColWidth
                Layout.alignment:       Qt.AlignVCenter
            }
            RowLayout {
                Layout.columnSpan:  2
                spacing:            ScreenTools.defaultFontPixelWidth
                QGCRadioButton {
                    text:           qsTr("Cine")
                    enabled:        speedModeAvailable
                    checked:        showSlow
                    onClicked:      _activeVehicle.setSpeedMode(1)
                }
                QGCRadioButton {
                    text:           qsTr("Normal")
                    enabled:        speedModeAvailable
                    checked:        showNormal
                    onClicked:      _activeVehicle.setSpeedMode(2)
                }
                QGCRadioButton {
                    text:           qsTr("Sport")
                    enabled:        speedModeAvailable
                    checked:        showFast
                    onClicked:      _activeVehicle.setSpeedMode(3)
                }
            }

            // ---- Home position (segmented) ----
            QGCColoredImage {
                Layout.preferredWidth:  _iconSize
                Layout.preferredHeight: _iconSize
                Layout.alignment:       Qt.AlignVCenter
                sourceSize.width:       _iconSize
                fillMode:               Image.PreserveAspectFit
                source:                 "/res/home.svg"
                color:                  qgcPal.buttonText
            }
            QGCLabel {
                text:                   qsTr("Home position")
                font.bold:              true
                Layout.minimumWidth:    _labelColWidth
                Layout.alignment:       Qt.AlignVCenter
            }
            RowLayout {
                Layout.columnSpan:  2
                spacing:            ScreenTools.defaultFontPixelWidth
                QGCRadioButton {
                    text:           qsTr("Default")
                    checked:        !QGroundControl.settingsManager.flyViewSettings.updateHomePosition.value
                    onClicked:      QGroundControl.settingsManager.flyViewSettings.updateHomePosition.value = false
                }
                QGCRadioButton {
                    text:           qsTr("Follow GCS")
                    checked:        QGroundControl.settingsManager.flyViewSettings.updateHomePosition.value
                    onClicked:      QGroundControl.settingsManager.flyViewSettings.updateHomePosition.value = true
                }
            }

            // ============================== Safety ==============================
            QGCLabel {
                text:               qsTr("Safety")
                font.bold:          true
                font.pointSize:     ScreenTools.smallFontPointSize
                color:              qgcPal.colorGrey
                Layout.columnSpan:  4
                Layout.topMargin:   ScreenTools.defaultFontPixelHeight * 0.4
            }

            // ---- Landing assistance (toggle) ----
            QGCColoredImage {
                Layout.preferredWidth:  _iconSize
                Layout.preferredHeight: _iconSize
                Layout.alignment:       Qt.AlignVCenter
                sourceSize.width:       _iconSize
                fillMode:               Image.PreserveAspectFit
                source:                 "/res/landing_assist.svg"
                color:                  (!_bravo || !_rangefinderOk) ? qgcPal.colorGrey :
                                        (showLandingAssistON ? qgcPal.colorGreen : qgcPal.colorRed)
            }
            QGCLabel {
                text:                   qsTr("Landing assistance")
                font.bold:              true
                Layout.minimumWidth:    _labelColWidth
                Layout.alignment:       Qt.AlignVCenter
            }
            QGCSwitch {
                Layout.alignment:   Qt.AlignVCenter
                enabled:            _bravo && _rangefinderOk
                checked:            showLandingAssistON
                onClicked:          _activeVehicle.sendLandingAssistAction(checked ? 1 : 0)
            }
            QGCLabel {
                Layout.alignment:       Qt.AlignVCenter
                Layout.minimumWidth:    _statusColWidth
                text:                   !_bravo              ? qsTr("Not available") :
                                        !_rangefinderPresent ? qsTr("No rangefinder") :
                                        !_rangefinderHealthy ? qsTr("Rangefinder fault") :
                                        (showLandingAssistON ? qsTr("On") : qsTr("Off"))
                color:                  !_bravo         ? qgcPal.colorGrey :
                                        !_rangefinderOk ? qgcPal.colorRed  :
                                        (showLandingAssistON ? qgcPal.colorGreen : qgcPal.colorGrey)
            }

            // ---- Obstacle avoidance (toggle) ----
            QGCColoredImage {
                Layout.preferredWidth:  _iconSize
                Layout.preferredHeight: _iconSize
                Layout.alignment:       Qt.AlignVCenter
                sourceSize.width:       _iconSize
                fillMode:               Image.PreserveAspectFit
                source:                 "/res/avoidance.svg"
                color:                  !showProximityAvoidance ? qgcPal.colorGrey :
                                        (QGroundControl.settingsManager.appSettings.proximityAvoidance.value ? qgcPal.colorGreen : qgcPal.colorRed)
            }
            QGCLabel {
                text:                   qsTr("Obstacle avoidance")
                font.bold:              true
                Layout.minimumWidth:    _labelColWidth
                Layout.alignment:       Qt.AlignVCenter
            }
            QGCSwitch {
                Layout.alignment:   Qt.AlignVCenter
                enabled:            showProximityAvoidance
                checked:            QGroundControl.settingsManager.appSettings.proximityAvoidance.value
                onClicked: {
                    QGroundControl.settingsManager.appSettings.proximityAvoidance.value = checked
                    _activeVehicle.setProximityAvoidance(checked ? 1 : 0)
                }
            }
            QGCLabel {
                Layout.alignment:       Qt.AlignVCenter
                Layout.minimumWidth:    _statusColWidth
                text:                   !showProximityAvoidance ? qsTr("Not available") :
                                        (QGroundControl.settingsManager.appSettings.proximityAvoidance.value ? qsTr("On") : qsTr("Off"))
                color:                  !showProximityAvoidance ? qgcPal.colorGrey :
                                        (QGroundControl.settingsManager.appSettings.proximityAvoidance.value ? qgcPal.colorGreen : qgcPal.colorGrey)
            }

            // ============================== Lights ==============================
            QGCLabel {
                text:               qsTr("Lights")
                font.bold:          true
                font.pointSize:     ScreenTools.smallFontPointSize
                color:              qgcPal.colorGrey
                Layout.columnSpan:  4
                Layout.topMargin:   ScreenTools.defaultFontPixelHeight * 0.4
            }

            // ---- Landing light (segmented, three states) ----
            QGCColoredImage {
                Layout.preferredWidth:  _iconSize
                Layout.preferredHeight: _iconSize
                Layout.alignment:       Qt.AlignVCenter
                sourceSize.width:       _iconSize
                fillMode:               Image.PreserveAspectFit
                source:                 "/res/illumination.svg"
                color:                  !landingLightAvailable ? qgcPal.colorGrey :
                                        (showLandingLightOFF ? qgcPal.colorRed : qgcPal.colorGreen)
            }
            QGCLabel {
                text:                   qsTr("Landing light")
                font.bold:              true
                Layout.minimumWidth:    _labelColWidth
                Layout.alignment:       Qt.AlignVCenter
            }
            RowLayout {
                Layout.columnSpan:  2
                spacing:            ScreenTools.defaultFontPixelWidth
                QGCRadioButton {
                    text:           qsTr("On")
                    enabled:        landingLightAvailable
                    checked:        showLandingLightON
                    onClicked:      _activeVehicle.setLandingLight(1)
                }
                QGCRadioButton {
                    text:           qsTr("Off")
                    enabled:        landingLightAvailable
                    checked:        showLandingLightOFF
                    onClicked:      _activeVehicle.setLandingLight(0)
                }
                QGCRadioButton {
                    text:           qsTr("Auto")
                    enabled:        landingLightAvailable
                    checked:        showLandingLightAUTO
                    onClicked:      _activeVehicle.setLandingLight(2)
                }
                QGCLabel {
                    Layout.alignment:   Qt.AlignVCenter
                    visible:            !landingLightAvailable
                    text:               qsTr("Not available")
                    color:              qgcPal.colorGrey
                }
            }

        }
    }
}
