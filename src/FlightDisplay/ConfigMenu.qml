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
        property real  _labelColWidth:          ScreenTools.defaultFontPixelWidth * 15
        property real  _statusColWidth:         ScreenTools.defaultFontPixelWidth * 11
        property real  _segWidth:               ScreenTools.defaultFontPixelWidth * 28     // segmented buttons (two grid columns)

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

        // Option A: two columns of cards (Payload + Positioning | Flight + Safety + Lights), so the whole
        // menu fits on the Herelink screen without scrolling
        RowLayout {
            id:                         configGrid
            anchors.margins:            _margins
            anchors.top:                parent.top
            // No horizontalCenter anchor: QGCPopupDialog sizes its content box to childrenRect, so
            // centring in it made the box width depend on itself (binding loop on "width" in
            // QGCPopupDialog.qml whenever the menu changed width, e.g. a long NTRIP status)
            spacing:                    ScreenTools.defaultFontPixelWidth

            readonly property color _cardColor: "#2a2c2f"

            ColumnLayout {
                Layout.alignment:   Qt.AlignTop
                spacing:            ScreenTools.defaultFontPixelHeight * 0.5

                // ---- Payload ----
                Rectangle {
                    Layout.fillWidth:       true
                    Layout.preferredWidth:  payloadCol.implicitWidth
                    Layout.preferredHeight: payloadCol.implicitHeight
                    visible:                _payloadShown
                    radius:                 ScreenTools.defaultFontPixelHeight * 0.4
                    color:                  configGrid._cardColor
                    clip:                   true

                    ColumnLayout {
                        id:         payloadCol
                        width:      parent.width
                        spacing:    0

                        // Teal section header (Pantone 309 C), as in Application Settings
                        Rectangle {
                            Layout.fillWidth:       true
                            Layout.preferredHeight: payloadTitle.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.5
                            color:                  "#003b4a"
                            // Rounded top corners like the card (clip does not clip to a radius)
                            radius:                 ScreenTools.defaultFontPixelHeight * 0.4
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
                            QGCLabel {
                                id:                     payloadTitle
                                x:                      ScreenTools.defaultFontPixelWidth
                                anchors.verticalCenter: parent.verticalCenter
                                text:                   qsTr("Payload")
                                color:                  "white"
                                font.bold:              true
                                font.pointSize:         ScreenTools.smallFontPointSize
                                font.letterSpacing:     1.2
                                font.capitalization:    Font.AllUppercase
                            }
                        }

                        GridLayout {
                            Layout.fillWidth:   true
                            Layout.margins:     ScreenTools.defaultFontPixelWidth
                            columns:            4
                            columnSpacing:      ScreenTools.defaultFontPixelWidth
                            rowSpacing:         ScreenTools.defaultFontPixelHeight * 0.4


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
                        SiYiSegmented {
                            Layout.columnSpan:      2
                            Layout.preferredWidth:  _segWidth
                            visible:                _bravo
                            model:                  [ { text: qsTr("None"), value: "none" }, { text: qsTr("ZT6"), value: "zt6" }, { text: qsTr("ZIO"), value: "zio" } ]
                            current:                _frontPayload
                            enabled:                _payloadEditable
                            // The selection follows the setting: it changes only once the change is confirmed
                            onActivated:            _requestFrontPayload(value)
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
                        SiYiSegmented {
                            Layout.columnSpan:      2
                            Layout.preferredWidth:  _segWidth
                            visible:                _bravo
                            model:                  [ { text: qsTr("None"), value: "none" }, { text: qsTr("Gripper"), value: "gripper" }, { text: qsTr("Eel SDR"), value: "eelsdr" } ]
                            current:                _rearPayload
                            enabled:                _payloadEditable
                            // The selection follows the setting: it changes only once the change is confirmed
                            onActivated:            _requestRearPayload(value)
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
                        SiYiSegmented {
                            Layout.columnSpan:      2
                            Layout.preferredWidth:  _segWidth
                            visible:                _petrel
                            model:                  [ { text: qsTr("Off"), value: "none" }, { text: qsTr("On"), value: "eelsdr" } ]
                            current:                _rearPayload
                            enabled:                _payloadEditable
                            // The selection follows the setting: it changes only once the change is confirmed
                            onActivated:            _requestRearPayload(value)
                        }

                        // ---- Note: why it is locked while armed, otherwise that a change needs a reboot ----
                        Item {
                            width:      1
                            height:     1
                            visible:    _payloadShown
                        }
                        QGCLabel {
                            Layout.columnSpan:  3
                            Layout.maximumWidth: _labelColWidth + _segWidth
                            wrapMode:           Text.WordWrap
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
                        }
                    }
                }

                // ---- Positioning ----
                Rectangle {
                    Layout.fillWidth:       true
                    Layout.preferredWidth:  positioningCol.implicitWidth
                    Layout.preferredHeight: positioningCol.implicitHeight
                    visible:                true
                    radius:                 ScreenTools.defaultFontPixelHeight * 0.4
                    color:                  configGrid._cardColor
                    clip:                   true

                    ColumnLayout {
                        id:         positioningCol
                        width:      parent.width
                        spacing:    0

                        // Teal section header (Pantone 309 C), as in Application Settings
                        Rectangle {
                            Layout.fillWidth:       true
                            Layout.preferredHeight: positioningTitle.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.5
                            color:                  "#003b4a"
                            // Rounded top corners like the card (clip does not clip to a radius)
                            radius:                 ScreenTools.defaultFontPixelHeight * 0.4
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
                            QGCLabel {
                                id:                     positioningTitle
                                x:                      ScreenTools.defaultFontPixelWidth
                                anchors.verticalCenter: parent.verticalCenter
                                text:                   qsTr("Positioning")
                                color:                  "white"
                                font.bold:              true
                                font.pointSize:         ScreenTools.smallFontPointSize
                                font.letterSpacing:     1.2
                                font.capitalization:    Font.AllUppercase
                            }
                        }

                        GridLayout {
                            Layout.fillWidth:   true
                            Layout.margins:     ScreenTools.defaultFontPixelWidth
                            columns:            4
                            columnSpacing:      ScreenTools.defaultFontPixelWidth
                            rowSpacing:         ScreenTools.defaultFontPixelHeight * 0.4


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
                        SiYiSegmented {
                            Layout.columnSpan:      2
                            Layout.preferredWidth:  _segWidth
                            model:                  [ { text: qsTr("GPS + Baro"), value: 1 }, { text: qsTr("Opflow"), value: 2 }, { text: qsTr("Full GPS"), value: 3 } ]
                            current:                showGPSBaro ? 1 : (showOpFlowBaro ? 2 : (showFullGPS ? 3 : 0))
                            enabled:                _bravo
                            // Opflow + Baro: not with the gripper fitted (a load on it can block the optical flow sensor)
                            disabledValues:         _rearPayload === "gripper" ? [ 2 ] : []
                            onActivated:            _activeVehicle.sendPositionAction(value)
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
                        RowLayout {
                            Layout.fillWidth:   true
                            Layout.alignment:   Qt.AlignVCenter
                            spacing:            ScreenTools.defaultFontPixelWidth

                            QGCLabel {
                                Layout.alignment:       Qt.AlignVCenter
                                Layout.minimumWidth:    _statusColWidth
                                // Error texts can be long (e.g. mountpoint not found): wrap instead of widening the menu
                                Layout.maximumWidth:    _statusColWidth * 1.6
                                wrapMode:               Text.WordWrap
                                text:                   ntripEnabledFact.rawValue ? ntripStatusText : qsTr("Off")
                                color:                  ntripStatusColor
                            }

                            // Pushes the settings button to the right edge
                            Item {
                                Layout.fillWidth:       true
                                Layout.preferredHeight: 1
                            }

                            // Shortcut to the NTRIP page of Application Settings (mountpoint, caster, credentials)
                            Rectangle {
                                Layout.alignment:       Qt.AlignVCenter | Qt.AlignRight
                                Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 1.7
                                Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 1.45
                                radius:                 ScreenTools.defaultFontPixelHeight * 0.25
                                color:                  ntripSettingsMouse.pressed ? "#003b4a" : "#1d1f21"
                                border.width:           1
                                border.color:           ntripSettingsMouse.pressed ? "#c2e76b" : "#0f6275"

                                QGCColoredImage {
                                    anchors.centerIn:   parent
                                    width:              ScreenTools.defaultFontPixelHeight * 0.9
                                    height:             width
                                    sourceSize.width:   width
                                    fillMode:           Image.PreserveAspectFit
                                    source:             "/res/sliders.svg"
                                    color:              "#c2e76b"
                                }

                                MouseArea {
                                    id:                 ntripSettingsMouse
                                    anchors.fill:       parent
                                    anchors.margins:    -ScreenTools.defaultFontPixelHeight * 0.3     // easier to hit
                                    onClicked: {
                                        configMenuDialog.close()
                                        globals.settingsStartPage = "qrc:/qml/NTRIPSettings.qml"
                                        mainWindow.showSettingsTool()
                                    }
                                }
                            }
                        }

                        // ---- NTRIP mountpoint (read-only, to check it at a glance; edited in Application Settings) ----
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
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.alignment:   Qt.AlignTop
                spacing:            ScreenTools.defaultFontPixelHeight * 0.5

                // ---- Flight ----
                Rectangle {
                    Layout.fillWidth:       true
                    Layout.preferredWidth:  flightCol.implicitWidth
                    Layout.preferredHeight: flightCol.implicitHeight
                    visible:                true
                    radius:                 ScreenTools.defaultFontPixelHeight * 0.4
                    color:                  configGrid._cardColor
                    clip:                   true

                    ColumnLayout {
                        id:         flightCol
                        width:      parent.width
                        spacing:    0

                        // Teal section header (Pantone 309 C), as in Application Settings
                        Rectangle {
                            Layout.fillWidth:       true
                            Layout.preferredHeight: flightTitle.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.5
                            color:                  "#003b4a"
                            // Rounded top corners like the card (clip does not clip to a radius)
                            radius:                 ScreenTools.defaultFontPixelHeight * 0.4
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
                            QGCLabel {
                                id:                     flightTitle
                                x:                      ScreenTools.defaultFontPixelWidth
                                anchors.verticalCenter: parent.verticalCenter
                                text:                   qsTr("Flight")
                                color:                  "white"
                                font.bold:              true
                                font.pointSize:         ScreenTools.smallFontPointSize
                                font.letterSpacing:     1.2
                                font.capitalization:    Font.AllUppercase
                            }
                        }

                        GridLayout {
                            Layout.fillWidth:   true
                            Layout.margins:     ScreenTools.defaultFontPixelWidth
                            columns:            4
                            columnSpacing:      ScreenTools.defaultFontPixelWidth
                            rowSpacing:         ScreenTools.defaultFontPixelHeight * 0.4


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
                        SiYiSegmented {
                            Layout.columnSpan:      2
                            Layout.preferredWidth:  _segWidth
                            model:                  [ { text: qsTr("Cine"), value: 1 }, { text: qsTr("Normal"), value: 2 }, { text: qsTr("Sport"), value: 3 } ]
                            current:                showSlow ? 1 : (showNormal ? 2 : (showFast ? 3 : 0))
                            enabled:                speedModeAvailable
                            onActivated:            _activeVehicle.setSpeedMode(value)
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
                        SiYiSegmented {
                            Layout.columnSpan:      2
                            Layout.preferredWidth:  _segWidth
                            model:                  [ { text: qsTr("Default"), value: false }, { text: qsTr("Follow GCS"), value: true } ]
                            current:                QGroundControl.settingsManager.flyViewSettings.updateHomePosition.value === true
                            enabled:                true
                            onActivated:            QGroundControl.settingsManager.flyViewSettings.updateHomePosition.value = value
                        }
                        }
                    }
                }

                // ---- Safety ----
                Rectangle {
                    Layout.fillWidth:       true
                    Layout.preferredWidth:  safetyCol.implicitWidth
                    Layout.preferredHeight: safetyCol.implicitHeight
                    visible:                true
                    radius:                 ScreenTools.defaultFontPixelHeight * 0.4
                    color:                  configGrid._cardColor
                    clip:                   true

                    ColumnLayout {
                        id:         safetyCol
                        width:      parent.width
                        spacing:    0

                        // Teal section header (Pantone 309 C), as in Application Settings
                        Rectangle {
                            Layout.fillWidth:       true
                            Layout.preferredHeight: safetyTitle.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.5
                            color:                  "#003b4a"
                            // Rounded top corners like the card (clip does not clip to a radius)
                            radius:                 ScreenTools.defaultFontPixelHeight * 0.4
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
                            QGCLabel {
                                id:                     safetyTitle
                                x:                      ScreenTools.defaultFontPixelWidth
                                anchors.verticalCenter: parent.verticalCenter
                                text:                   qsTr("Safety")
                                color:                  "white"
                                font.bold:              true
                                font.pointSize:         ScreenTools.smallFontPointSize
                                font.letterSpacing:     1.2
                                font.capitalization:    Font.AllUppercase
                            }
                        }

                        GridLayout {
                            Layout.fillWidth:   true
                            Layout.margins:     ScreenTools.defaultFontPixelWidth
                            columns:            4
                            columnSpacing:      ScreenTools.defaultFontPixelWidth
                            rowSpacing:         ScreenTools.defaultFontPixelHeight * 0.4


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
                        }
                    }
                }

                // ---- Lights ----
                Rectangle {
                    Layout.fillWidth:       true
                    Layout.preferredWidth:  lightsCol.implicitWidth
                    Layout.preferredHeight: lightsCol.implicitHeight
                    visible:                true
                    radius:                 ScreenTools.defaultFontPixelHeight * 0.4
                    color:                  configGrid._cardColor
                    clip:                   true

                    ColumnLayout {
                        id:         lightsCol
                        width:      parent.width
                        spacing:    0

                        // Teal section header (Pantone 309 C), as in Application Settings
                        Rectangle {
                            Layout.fillWidth:       true
                            Layout.preferredHeight: lightsTitle.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.5
                            color:                  "#003b4a"
                            // Rounded top corners like the card (clip does not clip to a radius)
                            radius:                 ScreenTools.defaultFontPixelHeight * 0.4
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
                            QGCLabel {
                                id:                     lightsTitle
                                x:                      ScreenTools.defaultFontPixelWidth
                                anchors.verticalCenter: parent.verticalCenter
                                text:                   qsTr("Lights")
                                color:                  "white"
                                font.bold:              true
                                font.pointSize:         ScreenTools.smallFontPointSize
                                font.letterSpacing:     1.2
                                font.capitalization:    Font.AllUppercase
                            }
                        }

                        GridLayout {
                            Layout.fillWidth:   true
                            Layout.margins:     ScreenTools.defaultFontPixelWidth
                            columns:            4
                            columnSpacing:      ScreenTools.defaultFontPixelWidth
                            rowSpacing:         ScreenTools.defaultFontPixelHeight * 0.4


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
                        SiYiSegmented {
                            Layout.columnSpan:      2
                            Layout.preferredWidth:  _segWidth
                            model:                  [ { text: qsTr("On"), value: 1 }, { text: qsTr("Off"), value: 0 }, { text: qsTr("Auto"), value: 2 } ]
                            current:                showLandingLightON ? 1 : (showLandingLightOFF ? 0 : (showLandingLightAUTO ? 2 : -1))
                            enabled:                landingLightAvailable
                            onActivated:            _activeVehicle.setLandingLight(value)
                        }
                        Item { Layout.preferredWidth: _iconSize; Layout.preferredHeight: 1; visible: !landingLightAvailable }
                        QGCLabel {
                            Layout.columnSpan:  3
                            visible:            !landingLightAvailable
                            text:               qsTr("Not available")
                            color:              qgcPal.colorGrey
                            font.pointSize:     ScreenTools.smallFontPointSize
                        }
                        }
                    }
                }
            }
        }
    }
}
