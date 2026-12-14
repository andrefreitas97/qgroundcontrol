/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick                  2.4
import QtPositioning            5.2
import QtQuick.Layouts          1.2
import QtQuick.Controls         1.4
import QtQuick.Dialogs          1.2
import QtGraphicalEffects       1.0

import QGroundControl                   1.0
import QGroundControl.ScreenTools       1.0
import QGroundControl.Controls          1.0
import QGroundControl.Palette           1.0
import QGroundControl.Vehicle           1.0
import QGroundControl.Controllers       1.0
import QGroundControl.FactSystem        1.0
import QGroundControl.FactControls      1.0
import QGroundControl.MultiVehicleManager 1.0

import QGroundControl.SettingsManager   1.0

import SiYi.Object 1.0

Rectangle {
    id:         videoStreamSourceSelector
    height:     Math.max(mainLayout.height, ScreenTools.defaultFontPixelHeight) + (_margins * 2)
    // Streams stacked vertically: only as wide as the longest stream name (or the header)
    implicitWidth: Math.ceil(Math.max(_headerMinWidth, _chipWidth, ScreenTools.defaultFontPixelWidth * 10)) + (_margins * 2)
    // Same dark surface as the camera rail next to it (SiYiCameraOverlay._surface), light text on it
    color:      Qt.rgba(0.05, 0.06, 0.07, 0.62)
    radius:     _margins
    // Also shown with no front payload fitted: the FPV camera (R1M) is always there, and the
    // FPV stream button and the settings (grid lines, flip) must stay reachable.
    visible:    multiVehiclePanelSelector.showSingleVehiclePanel && _activeVehicle

    property real   _margins:                                   ScreenTools.defaultFontPixelHeight / 2
    readonly property real _chipDot:        ScreenTools.defaultFontPixelHeight * 0.55
    readonly property real _chipWidth:      chipSizer.width + _chipDot + ScreenTools.defaultFontPixelWidth * (0.6 + 2.4) + 4
    readonly property real _headerMinWidth: headerLabel.implicitWidth + ScreenTools.defaultFontPixelWidth * 2
    property var    _activeVehicle:                             QGroundControl.multiVehicleManager.activeVehicle
    property var  gimbalController:             _activeVehicle ? _activeVehicle.gimbalController : undefined
    property var  activeGimbal:                 gimbalController ? gimbalController.activeGimbal : undefined
    property bool _anyFrontPayload:             _gimbalPayloadSelected
    // Only wait for a MAVLink gimbal when a gimbal payload is actually fitted
    // Gimbal cameras are Bravo front payloads (the choices are kept by QGC, so ignore them on other models)
    property bool _bravo:                       _activeVehicle ? _activeVehicle.droneFamily === "bravo" : false
    property bool _gimbalPayloadSelected:       _bravo && (QGroundControl.settingsManager.appSettings.gimbalCameraA8.value || QGroundControl.settingsManager.appSettings.gimbalCameraZT6.value || QGroundControl.settingsManager.appSettings.gimbalCameraZIO.value)
    property bool _selectorReady:               !_communicationLost && _initialConnectComplete && (!!activeGimbal || !_gimbalPayloadSelected)

    property var    _videoSettings:             QGroundControl.settingsManager.videoSettings

    property bool   _communicationLost: _activeVehicle ? _activeVehicle.vehicleLinkManager.communicationLost : false
    property bool   _initialConnectComplete:    _activeVehicle ? _activeVehicle.initialConnectComplete : false
    // FPV is selected once, when this vehicle first becomes ready; after a lost link comes back the
    // selection stays (it used to jump back to FPV and re-send the FPV mount command mid-flight)
    property bool   _initialStreamSelected:     false
    on_ActiveVehicleChanged:                    _initialStreamSelected = false
    // Why the selector is greyed out (shown under the buttons)
    property string _notReadyReason:            _communicationLost ? qsTr("Link lost")
                                              : !_initialConnectComplete ? qsTr("Connecting…")
                                              : (_gimbalPayloadSelected && !activeGimbal) ? qsTr("Waiting for gimbal…") : ""

    // The streams, in button order. mount: the mount command sent on selection; siyi: a SiYi camera
    // (the SiYi client follows the stream address); gimbal: make the first MAVLink gimbal the active one
    property var    _streams: [
        { name: qsTr("FPV"),     url: _videoSettings.rtspUrlFPV,     mount: "FPV", siyi: true,  gimbal: false, shown: true },
        // GIMBAL_A8_HIDDEN: only shown if the (hidden) A8 payload option is still selected
        { name: qsTr("A8"),      url: _videoSettings.rtspUrlA8,      mount: "A8",  siyi: true,  gimbal: true,  shown: _bravo && QGroundControl.settingsManager.appSettings.gimbalCameraA8.value },
        { name: qsTr("ZT6"),     url: _videoSettings.rtspUrlZT6Main, mount: "ZT6", siyi: true,  gimbal: true,  shown: _bravo && QGroundControl.settingsManager.appSettings.gimbalCameraZT6.value },
        { name: qsTr("ZT6 Sub"), url: _videoSettings.rtspUrlZT6Sub,  mount: "ZT6", siyi: true,  gimbal: true,  shown: false },
        // The Gremsy ZIO is not a SiYi camera: with its stream on screen the camera rail drives it over
        // MAVLink (FlyViewWidgetLayer: _zioOnScreen, Vehicle.zioCamera). Front mount (mount 1), like the A8 / ZT6.
        { name: qsTr("ZIO"),     url: _videoSettings.rtspUrlZIO,     mount: "ZIO", siyi: false, gimbal: false, shown: _bravo && QGroundControl.settingsManager.appSettings.gimbalCameraZIO.value }
    ]
    // 4: "Starting ZIO…" from the tap until the first frame of the new stream is on screen
    // (VideoManager.decoding: false when the old stream stops, true at the new stream's first frame)
    property string _startingStream:            ""
    property bool   _startingSawStop:           false
    property bool   _startingSlow:              false      // still no picture after 15 s (startingTimer)
    readonly property color _accent:            "#c2e76b"  // selection colour, as in the Application Settings (QGCPalette buttonHighlight)
    readonly property color _warning:           "#ff7b72"  // readable on the dark panel
    readonly property var   _shownStreams:      _streams.filter(function(stream) { return stream.shown })
    // Dot on the selected chip: green video showing, orange starting, red no picture yet
    readonly property color _statusDot:         _startingStream !== "" ? (_startingSlow ? "#c92a2a" : "#e8590c")
                                              : (QGroundControl.videoManager.decoding ? "#12a150" : "#c92a2a")
    function _selectStream(stream) {
        // The vehicle can go away in between (e.g. a flight controller reboot removes it): nothing to send then
        if (!_activeVehicle) {
            return
        }
        if (stream.url.value !== _videoSettings.rtspUrl.value) {
            _startingStream  = stream.name
            _startingSlow    = false
            _startingSawStop = !QGroundControl.videoManager.decoding   // no picture now: the next first frame counts
            startingTimer.restart()
        }
        _videoSettings.rtspUrl.value = stream.url.value
        switch (stream.mount) {
        case "FPV": _activeVehicle.sendSetMountFPVAction(); break
        case "A8":  _activeVehicle.sendSetMountA8Action();  break
        case "ZT6": _activeVehicle.sendSetMountZT6Action(); break
        case "ZIO": _activeVehicle.sendSetMountZIOAction(); break
        }
        if (stream.siyi) {
            SiYi.camera.analyzeIp(_videoSettings.rtspUrl.value)
        }
        if (stream.gimbal && gimbalController) {
            gimbalController.activeGimbal = gimbalController.gimbals.get(0)
        }
    }

    // The following properties relate to a simple camera
    property var    _flyViewSettings:                           QGroundControl.settingsManager.flyViewSettings
    property bool   _simpleCameraAvailable:                     !_mavlinkCamera && _activeVehicle && _flyViewSettings.showSimpleCameraControl.rawValue
    property bool   _onlySimpleCameraAvailable:                 !_anyVideoStreamAvailable && _simpleCameraAvailable
    property bool   _simpleCameraIsShootingInCurrentMode:       _onlySimpleCameraAvailable && !_simplePhotoCaptureIsIdle

    // The following properties relate to a simple video stream
    property bool   _videoStreamAvailable:                      _videoStreamManager.hasVideo
    property var    _videoStreamSettings:                       QGroundControl.settingsManager.videoSettings
    property var    _videoStreamManager:                        QGroundControl.videoManager
    property bool   _videoStreamAllowsPhotoWhileRecording:      true
    property bool   _videoStreamIsStreaming:                    _videoStreamManager.streaming
    property bool   _simplePhotoCaptureIsIdle:             true
    property bool   _videoStreamRecording:                      _videoStreamManager.recording
    property bool   _videoStreamCanShoot:                       _videoStreamIsStreaming
    property bool   _videoStreamIsShootingInCurrentMode:        _videoStreamInPhotoMode ? !_simplePhotoCaptureIsIdle : _videoStreamRecording
    property bool   _videoStreamInPhotoMode:                    false

    // The following properties relate to a mavlink protocol camera
    property var    _mavlinkCameraManager:                      _activeVehicle ? _activeVehicle.cameraManager : null
    property int    _mavlinkCameraManagerCurCameraIndex:        _mavlinkCameraManager ? _mavlinkCameraManager.currentCamera : -1
    property bool   _noMavlinkCameras:                          _mavlinkCameraManager ? _mavlinkCameraManager.cameras.count === 0 : true
    property var    _mavlinkCamera:                             !_noMavlinkCameras ? (_mavlinkCameraManager.cameras.get(_mavlinkCameraManagerCurCameraIndex) && _mavlinkCameraManager.cameras.get(_mavlinkCameraManagerCurCameraIndex).paramComplete ? _mavlinkCameraManager.cameras.get(_mavlinkCameraManagerCurCameraIndex) : null) : null
    property bool   _multipleMavlinkCameras:                    _mavlinkCameraManager ? _mavlinkCameraManager.cameras.count > 1 : false
    property string _mavlinkCameraName:                         _mavlinkCamera && _multipleMavlinkCameras ? _mavlinkCamera.modelName : ""
    property bool   _noMavlinkCameraStreams:                    _mavlinkCamera ? _mavlinkCamera.streamLabels.length : true
    property bool   _multipleMavlinkCameraStreams:              _mavlinkCamera ? _mavlinkCamera.streamLabels.length > 1 : false
    property int    _mavlinCameraCurStreamIndex:                _mavlinkCamera ? _mavlinkCamera.currentStream : -1
    property bool   _mavlinkCameraHasThermalVideoStream:        _mavlinkCamera ? _mavlinkCamera.thermalStreamInstance : false
    property bool   _mavlinkCameraModeUndefined:                _mavlinkCamera ? _mavlinkCamera.cameraMode === QGCCameraControl.CAM_MODE_UNDEFINED : true
    property bool   _mavlinkCameraInVideoMode:                  _mavlinkCamera ? _mavlinkCamera.cameraMode === QGCCameraControl.CAM_MODE_VIDEO : false
    property bool   _mavlinkCameraInPhotoMode:                  _mavlinkCamera ? _mavlinkCamera.cameraMode === QGCCameraControl.CAM_MODE_PHOTO : false
    property bool   _mavlinkCameraElapsedMode:                  _mavlinkCamera && _mavlinkCamera.cameraMode === QGCCameraControl.CAM_MODE_PHOTO && _mavlinkCamera.photoMode === QGCCameraControl.PHOTO_CAPTURE_TIMELAPSE
    property bool   _mavlinkCameraHasModes:                     _mavlinkCamera && _mavlinkCamera.hasModes
    // Gremsy ZIO: its settings, photo mode (time lapse) and storage (format) are in the camera rail's ZIO menu,
    // so the gear dialog leaves out what QGC builds for it from the ZIO's camera definition file
    property bool   _isZioCamera:                               !!_mavlinkCamera && _mavlinkCamera.vendor.indexOf("Gremsy") >= 0 && _mavlinkCamera.modelName.toUpperCase().indexOf("ZIO") >= 0
    property var    _dialogCameraSettings:                      _mavlinkCamera && !_isZioCamera ? _mavlinkCamera.activeSettings : []
    property bool   _dialogCameraModes:                         _mavlinkCameraHasModes && !_isZioCamera
    property bool   _dialogPhotoInterval:                       _dialogCameraModes && _mavlinkCameraInPhotoMode && _mavlinkCamera.photoMode === QGCCameraControl.PHOTO_CAPTURE_TIMELAPSE
    property bool   _dialogCameraStorage:                       _mavlinkCameraStorageSupported && !_isZioCamera
    property bool   _mavlinkCameraVideoIsRecording:             _mavlinkCamera && _mavlinkCamera.videoStatus === QGCCameraControl.VIDEO_CAPTURE_STATUS_RUNNING
    property bool   _mavlinkCameraPhotoCaptureIsIdle:           _mavlinkCamera && (_mavlinkCamera.photoStatus === QGCCameraControl.PHOTO_CAPTURE_IDLE || _mavlinkCamera.photoStatus >= QGCCameraControl.PHOTO_CAPTURE_LAST)
    property bool   _mavlinkCameraStorageReady:                 _mavlinkCamera && _mavlinkCamera.storageStatus === QGCCameraControl.STORAGE_READY
    property bool   _mavlinkCameraBatteryReady:                 _mavlinkCamera && _mavlinkCamera.batteryRemaining >= 0
    property bool   _mavlinkCameraStorageSupported:             _mavlinkCamera && _mavlinkCamera.storageStatus !== QGCCameraControl.STORAGE_NOT_SUPPORTED
    property bool   _mavlinkCameraAllowsPhotoWhileRecording:    false
    property bool   _mavlinkCameraCanShoot:                     (!_mavlinkCameraModeUndefined && ((_mavlinkCameraStorageReady && _mavlinkCamera.storageFree > 0) || !_mavlinkCameraStorageSupported)) || _videoStreamManager.streaming
    property bool   _mavlinkCameraIsShooting:                   ((_mavlinkCameraInVideoMode && _mavlinkCameraVideoIsRecording) || (_mavlinkCameraInPhotoMode && !_mavlinkCameraPhotoCaptureIsIdle)) || _videoStreamManager.recording

    // The following settings and functions unify between a mavlink camera and a simple video stream for simple access

    property bool   _anyVideoStreamAvailable:                   _videoStreamManager.hasVideo
    property string _cameraName:                                _mavlinkCamera ? _mavlinkCameraName : ""
    property bool   _showModeIndicator:                         _mavlinkCamera ? _mavlinkCameraHasModes : _videoStreamManager.hasVideo
    property bool   _modeIndicatorPhotoMode:                    _mavlinkCamera ? _mavlinkCameraInPhotoMode : _videoStreamInPhotoMode || _onlySimpleCameraAvailable
    property bool   _allowsPhotoWhileRecording:                  _mavlinkCamera ? _mavlinkCameraAllowsPhotoWhileRecording : _videoStreamAllowsPhotoWhileRecording
    property bool   _switchToPhotoModeAllowed:                  !_modeIndicatorPhotoMode && (_mavlinkCamera ? !_mavlinkCameraIsShooting : true)
    property bool   _switchToVideoModeAllowed:                  _modeIndicatorPhotoMode && (_mavlinkCamera ? !_mavlinkCameraIsShooting : true)
    property bool   _videoIsRecording:                          _mavlinkCamera ? _mavlinkCameraIsShooting : _videoStreamRecording
    property bool   _canShootInCurrentMode:                     _mavlinkCamera ? _mavlinkCameraCanShoot : _videoStreamCanShoot || _simpleCameraAvailable
    property bool   _isShootingInCurrentMode:                   _mavlinkCamera ? _mavlinkCameraIsShooting : _videoStreamIsShootingInCurrentMode || _simpleCameraIsShootingInCurrentMode

    property var  vehicleLinkManager:             _activeVehicle ? _activeVehicle.vehicleLinkManager : undefined

    // Row conditions for the settings dialog. Named once here so the label, the
    // control next to it and the row count below can never drift apart.
    property bool   _zt6MainSelected:       _anyVideoStreamAvailable && _videoSettings.rtspUrl.value == _videoSettings.rtspUrlZT6Main.value
    // (ZT6 image mode / palette / gain / temperature: in the SiYi camera menu on the camera rail)


    // Teal header strip behind the VIDEO title (same as the dialogs' title bar), square bottom corners
    Rectangle {
        id:             headerStrip
        anchors.left:   parent.left
        anchors.right:  parent.right
        anchors.top:    parent.top
        height:         _margins * 1.5 + headerLabel.height
        radius:         videoStreamSourceSelector.radius
        color:          "#003b4a"
        Rectangle {
            anchors.left:   parent.left
            anchors.right:  parent.right
            anchors.bottom: parent.bottom
            height:         parent.radius
            color:          parent.color
        }
    }

    ColumnLayout {
        id:                         mainLayout
        anchors.margins:            _margins
        anchors.top:                parent.top
        anchors.left:               parent.left
        anchors.right:              parent.right
        spacing:                    ScreenTools.defaultFontPixelHeight / 2

        // Header: the title (grid lines and video flip moved out: flip is in the camera
        // settings drawers, and FPV flip in Application Settings > Video)
        QGCLabel {
            id:                     headerLabel
            text:                   qsTr("VIDEO")
            color:                  "white"
            font.pointSize:         ScreenTools.smallFontPointSize
            font.bold:              true
            font.letterSpacing:     1.5
        }

        // No front payload: nothing to choose, so say so instead of showing a single FPV button.
        QGCLabel {
            visible:                !_anyFrontPayload
            Layout.fillWidth:       true
            horizontalAlignment:    Text.AlignHCenter
            wrapMode:               Text.WordWrap
            font.pointSize:         ScreenTools.smallFontPointSize
            color:                  "white"
            text:                   qsTr("FPV camera only\nNo front payload selected")
        }

        // The streams stacked vertically, the selected one in the selection colour
        Rectangle {
            id:                     streamChips
            Layout.fillWidth:       true
            implicitHeight:         chipColumn.height + 4
            radius:                 ScreenTools.defaultFontPixelHeight * 0.4
            color:                  Qt.rgba(1, 1, 1, 0.08)
            // Only the FPV stream without a front payload: no choice to offer. Still enabled, so the
            // switch to the FPV stream on connect (onEnabledChanged below) keeps working.
            visible:                _anyFrontPayload
            enabled:                _selectorReady
            opacity:                enabled ? 1 : 0.5

            onEnabledChanged: {
                if (enabled && !_initialStreamSelected && _activeVehicle) {
                    _initialStreamSelected = true
                    _selectStream(_streams[0])      // FPV
                }
            }

            Column {
                id:                 chipColumn
                x:                  2
                y:                  2
                width:              parent.width - 4
                spacing:            2
                Repeater {
                    model: _shownStreams
                    Rectangle {
                        readonly property bool selected: _videoSettings.rtspUrl.value == modelData.url.value
                        width:      chipColumn.width
                        height:     ScreenTools.defaultFontPixelHeight * 1.9
                        radius:     streamChips.radius - 1
                        color:      selected ? Qt.rgba(_accent.r, _accent.g, _accent.b, 0.92)
                                             : (chipMouse.pressed ? Qt.rgba(1, 1, 1, 0.15) : "transparent")
                        Row {
                            anchors.left:           parent.left
                            anchors.leftMargin:     ScreenTools.defaultFontPixelWidth * 1.2
                            anchors.verticalCenter: parent.verticalCenter
                            spacing:                ScreenTools.defaultFontPixelWidth * 0.6
                            Rectangle {         // status of the stream on screen (keeps its space so names line up)
                                opacity:                parent.parent.selected && _selectorReady ? 1 : 0
                                width:                  _chipDot
                                height:                 width
                                radius:                 width / 2
                                color:                  _statusDot
                                border.color:           "white"
                                border.width:           1.5
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            QGCLabel {
                                text:                   modelData.name
                                color:                  parent.parent.selected ? "black" : "white"
                                font.bold:              parent.parent.selected
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                        MouseArea {
                            id:             chipMouse
                            anchors.fill:   parent
                            onClicked:      _selectStream(modelData)
                        }
                    }
                }
            }
            // Invisible copies of the names (bold, the widest case), to size the panel; opacity 0,
            // a hidden Column would not lay out
            Column {
                id:         chipSizer
                opacity:    0
                enabled:    false
                Repeater {
                    model: _shownStreams
                    QGCLabel { text: modelData.name; font.bold: true }
                }
            }
        }

        // The stream just selected is starting (or still has no picture)
        QGCLabel {
            visible:                _startingStream !== "" && _selectorReady
            Layout.fillWidth:       true
            horizontalAlignment:    Text.AlignHCenter
            wrapMode:               Text.WordWrap
            font.pointSize:         ScreenTools.smallFontPointSize
            color:                  _startingSlow ? _warning : "white"
            text:                   _startingSlow ? qsTr("No video from %1 yet").arg(_startingStream)
                                                  : qsTr("Starting %1…").arg(_startingStream)
        }

        // Why it is greyed out
        QGCLabel {
            visible:                _anyFrontPayload && !_selectorReady && _notReadyReason !== ""
            Layout.fillWidth:       true
            horizontalAlignment:    Text.AlignHCenter
            wrapMode:               Text.WordWrap
            font.pointSize:         ScreenTools.smallFontPointSize
            color:                  _warning
            text:                   _notReadyReason
        }
    }

    QGCPalette { id: qgcPal; colorGroupEnabled: enabled }

    Connections {
        target: QGroundControl.videoManager
        onDecodingChanged: {
            if (_startingStream === "") {
                return
            }
            if (!QGroundControl.videoManager.decoding) {
                _startingSawStop = true                 // the old stream has stopped
            } else if (_startingSawStop) {
                _startingStream = ""                    // first frame of the new stream
                _startingSlow   = false
                startingTimer.stop()
            }
        }
    }
    Timer {
        id:             startingTimer
        interval:       15000                           // then "No video from … yet" until a frame comes
        onTriggered:    _startingSlow = true
    }
}
