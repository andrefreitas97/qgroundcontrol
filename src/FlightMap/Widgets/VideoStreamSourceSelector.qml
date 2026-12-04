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
    color:      Qt.rgba(qgcPal.window.r, qgcPal.window.g, qgcPal.window.b, 0.5)
    radius:     _margins
    // Also shown with no front payload fitted: the FPV camera (R1M) is always there, and the
    // FPV stream button and the settings (grid lines, flip) must stay reachable.
    visible:    multiVehiclePanelSelector.showSingleVehiclePanel && _activeVehicle

    property real   _margins:                                   ScreenTools.defaultFontPixelHeight / 2
    property var    _activeVehicle:                             QGroundControl.multiVehicleManager.activeVehicle
    property var  gimbalController:             _activeVehicle ? _activeVehicle.gimbalController : undefined
    property var  activeGimbal:                 gimbalController ? gimbalController.activeGimbal : undefined
    property bool _anyFrontPayload:             _gimbalPayloadSelected
    // Only wait for a MAVLink gimbal when a gimbal payload is actually fitted
    property bool _gimbalPayloadSelected:       QGroundControl.settingsManager.appSettings.gimbalCameraA8.value || QGroundControl.settingsManager.appSettings.gimbalCameraZT6.value || QGroundControl.settingsManager.appSettings.gimbalCameraZIO.value
    property bool _selectorReady:               !_communicationLost && _initialConnectComplete && (!!activeGimbal || !_gimbalPayloadSelected)

    property var    _videoSettings:             QGroundControl.settingsManager.videoSettings

    property bool   _communicationLost: _activeVehicle ? _activeVehicle.vehicleLinkManager.communicationLost : false
    property bool   _initialConnectComplete:    _activeVehicle ? _activeVehicle.initialConnectComplete : false

    property var siyi: SiYi
    property SiYiCamera camera: siyi.camera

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
    property bool   _zt6ThermalActive:      _zt6MainSelected && _videoStreamSettings.zt6ImageMode.rawValue != 1
    // ZT6 image mode / palette / gain / temperature rows moved to the SiYi camera drawer
    // (cog on the camera rail, SiYiCameraDrawer.qml). They drove the old SiYi client.
    property bool   _siyiLegacyRows:        false


    ColumnLayout {
        id:                         mainLayout
        anchors.margins:            _margins
        anchors.top:                parent.top
        anchors.left:   parent.left
        spacing:                    ScreenTools.defaultFontPixelHeight / 2

        // No front payload: nothing to choose, so say so instead of showing a single FPV button.
        // Kept narrower than the panel so it does not run under the settings cog.
        QGCLabel {
            visible:                !_anyFrontPayload
            Layout.preferredWidth:  videoStreamSourceSelector.width - (_margins * 3) - ScreenTools.defaultFontPixelHeight
            horizontalAlignment:    Text.AlignHCenter
            wrapMode:               Text.WordWrap
            font.pointSize:         ScreenTools.smallFontPointSize
            text:                   qsTr("FPV camera only\nNo front payload selected")
        }

        GridLayout {
            columns: 2
            Layout.alignment: Qt.AlignHCenter
            // Only the FPV stream without a front payload: no choice to offer. Still enabled, so the
            // switch to the FPV stream on connect (onEnabledChanged below) keeps working.
            visible: _anyFrontPayload
            enabled: _selectorReady

            onEnabledChanged:{
                if (enabled) {
                _videoSettings.rtspUrl.value = _videoSettings.rtspUrlFPV.value;
                _activeVehicle.sendSetMountFPVAction();
                SiYi.camera.analyzeIp(_videoSettings.rtspUrl.value);
                //gimbalController.activeGimbal = gimbalController.gimbals.get(0)            
                }
            }

            QGCRadioButton {
                font.pointSize: ScreenTools.smallFontPointSize
                text:           qsTr("FPV\nStream")
                font.bold:      _videoSettings.rtspUrl.value == _videoSettings.rtspUrlFPV.value ? true : false
                checked:        _videoSettings.rtspUrl.value == _videoSettings.rtspUrlFPV.value ? true : false
                onClicked:      {_videoSettings.rtspUrl.value = _videoSettings.rtspUrlFPV.value
                                _activeVehicle.sendSetMountFPVAction()
                                SiYi.camera.analyzeIp(_videoSettings.rtspUrl.value)
                                }
            }

            QGCRadioButton {
                font.pointSize: ScreenTools.smallFontPointSize
                text:           qsTr("A8\nStream")
                font.bold:      _videoSettings.rtspUrl.value == _videoSettings.rtspUrlA8.value ? true : false
                checked:        _videoSettings.rtspUrl.value == _videoSettings.rtspUrlA8.value ? true : false
                onClicked:      {_videoSettings.rtspUrl.value = _videoSettings.rtspUrlA8.value
                                _activeVehicle.sendSetMountA8Action()
                                SiYi.camera.analyzeIp(_videoSettings.rtspUrl.value)
                                gimbalController.activeGimbal = gimbalController.gimbals.get(0)
                                }
                // GIMBAL_A8_HIDDEN: only shown if the (hidden) A8 payload option is still selected
                visible:        QGroundControl.settingsManager.appSettings.gimbalCameraA8.value
            }

            QGCRadioButton {
                font.pointSize: ScreenTools.smallFontPointSize
                text:           qsTr("ZT6\nStream")
                font.bold:      _videoSettings.rtspUrl.value == _videoSettings.rtspUrlZT6Main.value ? true : false
                checked:        _videoSettings.rtspUrl.value == _videoSettings.rtspUrlZT6Main.value ? true : false
                onClicked:      {_videoSettings.rtspUrl.value = _videoSettings.rtspUrlZT6Main.value
                                _activeVehicle.sendSetMountZT6Action()
                                SiYi.camera.analyzeIp(_videoSettings.rtspUrl.value)
                                gimbalController.activeGimbal = gimbalController.gimbals.get(0)
                                }
                visible:        QGroundControl.settingsManager.appSettings.gimbalCameraZT6.value
            }

            QGCRadioButton {
                font.pointSize: ScreenTools.smallFontPointSize
                text:           qsTr("ZT6 Sub\nStream")
                font.bold:      _videoSettings.rtspUrl.value == _videoSettings.rtspUrlZT6Sub.value ? true : false
                checked:        _videoSettings.rtspUrl.value == _videoSettings.rtspUrlZT6Sub.value ? true : false
                onClicked:      {_videoSettings.rtspUrl.value = _videoSettings.rtspUrlZT6Sub.value
                                _activeVehicle.sendSetMountZT6Action()
                                SiYi.camera.analyzeIp(_videoSettings.rtspUrl.value)
                                gimbalController.activeGimbal = gimbalController.gimbals.get(0)
                                }
                visible:        false //QGroundControl.settingsManager.appSettings.gimbalCameraZT6.value
            }

            QGCRadioButton {
                font.pointSize: ScreenTools.smallFontPointSize
                text:           qsTr("ZIO\nStream")
                font.bold:      _videoSettings.rtspUrl.value == _videoSettings.rtspUrlZIO.value ? true : false
                checked:        _videoSettings.rtspUrl.value == _videoSettings.rtspUrlZIO.value ? true : false
                // No SiYi.camera.analyzeIp() here: the Gremsy ZIO is not a SiYi camera. With the
                // ZIO stream on screen the camera rail drives the ZIO over MAVLink instead
                // (FlyViewWidgetLayer: _zioOnScreen, Vehicle.zioCamera).
                // The ZIO is on the front mount (mount 1), like the A8 / ZT6.
                onClicked:      {_videoSettings.rtspUrl.value = _videoSettings.rtspUrlZIO.value
                                _activeVehicle.sendSetMountZIOAction()
                                }
                visible:        QGroundControl.settingsManager.appSettings.gimbalCameraZIO.value
            }
        }
    }

    QGCPalette { id: qgcPal; colorGroupEnabled: enabled }

        QGCColoredImage {
            anchors.margins:    _margins
            anchors.bottom:        parent.bottom
            anchors.right:      parent.right
            source:             "/res/gear-black.svg"
            mipmap:             true
            height:             ScreenTools.defaultFontPixelHeight
            width:              height
            sourceSize.height:  height
            color:              qgcPal.text
            fillMode:           Image.PreserveAspectFit
            enabled: _selectorReady
            opacity:  enabled ? 1 : 0.5


            QGCMouseArea {
                fillItem:   parent
                onClicked:  {
                            if(_videoSettings.rtspUrl.value == _videoSettings.rtspUrlZT6Main.value){
                                console.log("Requesting pseudoColor...")
                                camera.requestPalette()
                                console.log("Requesting irGain...")
                                camera.requestThermalGain()
                                console.log("Requesting mainStreamSplitMode...")
                                camera.getSplitMode()  
                            } 

                            settingsDialogComponent.createObject(mainWindow).open()
                }
            }

            Connections {
                target: camera
                onPseudoColorChanged: {
                    console.log("pseudoColor updated:", camera.pseudoColor)
                    console.log("_videoStreamSettings.colorPalette.value (before):", _videoStreamSettings.colorPalette.value)
                    _videoStreamSettings.colorPalette.rawValue = camera.pseudoColor
                    console.log("_videoStreamSettings.colorPalette.value (after):", _videoStreamSettings.colorPalette.value)  
                }
            }

            Connections {
                target: camera
                onIrGainChanged: {
                    console.log("irGain updated:", camera.irGain)
                    console.log("_videoStreamSettings.thermalGain.value (before):", _videoStreamSettings.thermalGain.value)
                    _videoStreamSettings.thermalGain.rawValue = camera.irGain
                    console.log("_videoStreamSettings.thermalGain.value (after):", _videoStreamSettings.thermalGain.value)  
                }
            }

            Connections {
                target: camera
                onMainStreamSplitModeChanged: {
                    console.log("MainStreamSplit updated:", camera.mainStreamSplitMode)
                    console.log("_videoStreamSettings.zt6ImageMode.rawValue (before):", _videoStreamSettings.zt6ImageMode.rawValue)
                    if(camera.mainStreamSplitMode == 3){_videoStreamSettings.zt6ImageMode.rawValue = 0}
                    if(camera.mainStreamSplitMode == 0){_videoStreamSettings.zt6ImageMode.rawValue = 1}
                    if(camera.mainStreamSplitMode == 2){_videoStreamSettings.zt6ImageMode.rawValue = 2}
                    console.log("_videoStreamSettings.zt6ImageMode.rawValue (after):", _videoStreamSettings.zt6ImageMode.rawValue)  
                }
            }       
        }      

    Component {
        id: settingsDialogComponent

        QGCPopupDialog {
            id:         settingsDialog
            title:      qsTr("Settings")
            buttons:    StandardButton.Close

            ColumnLayout {
                spacing: _margins

                GridLayout {
                    id:     gridLayout
                    flow:   GridLayout.TopToBottom
                    // GridLayout fills column by column here (flow: TopToBottom),
                    // so `rows` MUST equal the number of *visible* items in the
                    // first column. One too many and the whole second column
                    // slides up a row against its labels.
                    //
                    // This was an accumulator that every label adjusted from
                    // onVisibleChanged. That only works if each label emits
                    // exactly one change signal at exactly the right moment,
                    // which is not true: Item.visible also reflects ancestor
                    // visibility, and QGCPopupDialog reparents its content after
                    // construction, so labels can report a change that is really
                    // the dialog appearing. A label whose visibility is a
                    // constant (Reset Camera Defaults) never fires at all.
                    // Counting the conditions directly is order-independent.
                    rows:   dynamicRows + _dialogCameraSettings.length

                    property int dynamicRows:
                          (_multipleMavlinkCameras ? 1 : 0)                                                                             // Camera
                        + (_multipleMavlinkCameraStreams ? 1 : 0)                                                                       // Video Stream
                        + (_mavlinkCameraHasThermalVideoStream ? 1 : 0)                                                                 // Thermal View Mode
                        + (_mavlinkCameraHasThermalVideoStream && _mavlinkCamera.thermalMode === QGCCameraControl.THERMAL_BLEND ? 1 : 0) // Blend Opacity
                        + (_dialogCameraModes ? 1 : 0)                                                                                  // Photo Mode
                        + (_dialogPhotoInterval ? 1 : 0)   // Photo Interval
                        + (_anyVideoStreamAvailable ? 1 : 0)                                                                            // Video Grid Lines
                        + (_anyVideoStreamAvailable ? 1 : 0)                                                                            // Video Flip
                        + (_siyiLegacyRows ? 1 : 0)                                                                                    // Image Mode
                        + (_siyiLegacyRows ? 4 : 0)                                                                                   // Thermal Palette, Thermal Gain, Max/Min Temperature Points, Point Temperature
                        + (_dialogCameraStorage ? 1 : 0)                                                                      // Storage
                        // "Reset Camera Defaults" is hard-coded invisible, so it is not counted.

                    // First column
                    QGCLabel {
                        text:               qsTr("Camera")
                        visible:            _multipleMavlinkCameras
                    }

                    QGCLabel {
                        text:               qsTr("Video Stream")
                        visible:            _multipleMavlinkCameraStreams
                    }

                    QGCLabel {
                        text:               qsTr("Thermal View Mode")
                        visible:            _mavlinkCameraHasThermalVideoStream
                    }

                    QGCLabel {
                        text:               qsTr("Blend Opacity")
                        visible:            _mavlinkCameraHasThermalVideoStream && _mavlinkCamera.thermalMode === QGCCameraControl.THERMAL_BLEND
                    }

                    // Mavlink Camera Protocol active settings
                    Repeater {
                        model: _dialogCameraSettings

                        QGCLabel {
                            text: _mavlinkCamera.getFact(modelData).shortDescription
                        }
                    }

                    QGCLabel {
                        text:               qsTr("Photo Mode")
                        visible:            _dialogCameraModes
                    }

                    QGCLabel {
                        text:               qsTr("Photo Interval (seconds)")
                        visible:            _dialogPhotoInterval
                    }

                    QGCLabel {
                        text:               qsTr("Video Grid Lines")
                        visible:            _anyVideoStreamAvailable
                    }

                    QGCLabel {
                        text:               qsTr("Video Flip")
                        visible:            _anyVideoStreamAvailable
                    }

                    //QGCLabel {
                    //    text:               qsTr("Video Screen Fit")
                    //    visible:            _anyVideoStreamAvailable
                    //    onVisibleChanged:   gridLayout.dynamicRows += visible ? 1 : -1
                    //}

                    QGCLabel {
                        text:               qsTr("Image Mode")
                        visible:            _siyiLegacyRows
                    }

                    QGCLabel {
                        text:               qsTr("Thermal Palette")
                        visible:            _siyiLegacyRows
                    }

                    QGCLabel {
                        text:               qsTr("Thermal Gain")
                        visible:            _siyiLegacyRows
                    }

                    //QGCLabel {
                    //    text:               qsTr("Gimbal Mode")
                    //    visible:            _zt6ThermalActive
                    //    onVisibleChanged:   gridLayout.dynamicRows += visible ? 1 : -1
                    //}

                    QGCLabel {
                        text:               qsTr("Max/Min Temperature Points")
                        visible:            _siyiLegacyRows
                    }

                    QGCLabel {
                        text:               qsTr("Point Temperature")
                        visible:            _siyiLegacyRows
                    }


                    QGCLabel {
                        text:               qsTr("Reset Camera Defaults")
                        visible:            false //_mavlinkCamera
                    }

                    QGCLabel {
                        text:               qsTr("Storage")
                        visible:            _dialogCameraStorage
                    }

                    // Second column
                    QGCComboBox {
                        Layout.fillWidth:   true
                        sizeToContents:     true
                        model:              _mavlinkCameraManager ? _mavlinkCameraManager.cameraLabels : []
                        currentIndex:       _mavlinkCameraManagerCurCameraIndex
                        visible:            _multipleMavlinkCameras
                        onActivated:        _mavlinkCameraManager.currentCamera = index
                    }

                    QGCComboBox {
                        Layout.fillWidth:   true
                        sizeToContents:     true
                        model:              _mavlinkCamera ? _mavlinkCamera.streamLabels : []
                        currentIndex:       _mavlinCameraCurStreamIndex
                        visible:            _multipleMavlinkCameraStreams
                        onActivated:        _mavlinkCamera.currentStream = index
                    }

                    QGCComboBox {
                        Layout.fillWidth:   true
                        sizeToContents:     true
                        model:              [ qsTr("Off"), qsTr("Blend"), qsTr("Full"), qsTr("Picture In Picture") ]
                        currentIndex:       _mavlinkCamera ? _mavlinkCamera.thermalMode : -1
                        visible:            _mavlinkCameraHasThermalVideoStream
                        onActivated:        _mavlinkCamera.thermalMode = index
                    }

                    QGCSlider {
                        Layout.fillWidth:           true
                        maximumValue:               100
                        minimumValue:               0
                        value:                      _mavlinkCamera ? _mavlinkCamera.thermalOpacity : 0
                        updateValueWhileDragging:   true
                        visible:                    _mavlinkCameraHasThermalVideoStream && _mavlinkCamera.thermalMode === QGCCameraControl.THERMAL_BLEND
                        onValueChanged:             _mavlinkCamera.thermalOpacity = value
                    }

                    // Mavlink Camera Protocol active settings
                    Repeater {
                        model: _dialogCameraSettings

                        RowLayout {
                            Layout.fillWidth:   true
                            spacing:            ScreenTools.defaultFontPixelWidth

                            property var    _fact:      _mavlinkCamera.getFact(modelData)
                            property bool   _isBool:    _fact.typeIsBool
                            property bool   _isCombo:   !_isBool && _fact.enumStrings.length > 0
                            property bool   _isSlider:  _fact && !isNaN(_fact.increment)
                            property bool   _isEdit:    !_isBool && !_isSlider && _fact.enumStrings.length < 1

                            FactComboBox {
                                Layout.fillWidth:   true
                                sizeToContents:     true
                                fact:               parent._fact
                                indexModel:         false
                                visible:            parent._isCombo
                            }
                            FactTextField {
                                Layout.fillWidth:   true
                                fact:               parent._fact
                                visible:            parent._isEdit
                            }
                            QGCSlider {
                                Layout.fillWidth:           true
                                maximumValue:               parent._fact.max
                                minimumValue:               parent._fact.min
                                stepSize:                   parent._fact.increment
                                visible:                    parent._isSlider
                                updateValueWhileDragging:   false
                                property bool initialized:  false

                                onValueChanged: {
                                    if (!initialized) {
                                        return
                                    }
                                    parent._fact.value = value
                                }

                                Component.onCompleted: {
                                    value = parent._fact.value
                                    initialized = true
                                }
                            }
                            QGCSwitch {
                                checked:        parent._fact ? parent._fact.value : false
                                visible:        parent._isBool
                                onClicked:      parent._fact.value = checked ? 1 : 0
                            }
                        }
                    }

                    QGCComboBox {
                        Layout.fillWidth:   true
                        sizeToContents:     true
                        model:              [ qsTr("Single"), qsTr("Time Lapse") ]
                        currentIndex:       _mavlinkCamera ? _mavlinkCamera.photoMode : 0
                        visible:            _dialogCameraModes
                        onActivated:        _mavlinkCamera.photoMode = index
                    }

                    QGCSlider {
                        Layout.fillWidth:           true
                        maximumValue:               60
                        minimumValue:               1
                        stepSize:                   1
                        value:                      _mavlinkCamera ? _mavlinkCamera.photoLapse : 5
                        displayValue:               true
                        updateValueWhileDragging:   true
                        visible:                    _dialogPhotoInterval
                        onValueChanged: {
                            if (_mavlinkCamera) {
                                _mavlinkCamera.photoLapse = value
                            }
                        }
                    }

                    QGCSwitch {
                        checked:            _videoStreamSettings.gridLines.rawValue
                        visible:            _anyVideoStreamAvailable
                        onClicked:          _videoStreamSettings.gridLines.rawValue = checked ? 1 : 0
                    }

                    QGCSwitch {
                        checked:            _videoStreamSettings.videoFlip_FPV.rawValue
                        visible:            _anyVideoStreamAvailable && _videoSettings.rtspUrl.value == _videoSettings.rtspUrlFPV.value
                        onClicked:          _videoStreamSettings.videoFlip_FPV.rawValue = checked ? true : false
                    }

                    QGCSwitch {
                        checked:            _videoStreamSettings.videoFlip_GimbalA8.rawValue
                        visible:            _anyVideoStreamAvailable && _videoSettings.rtspUrl.value == _videoSettings.rtspUrlA8.value
                        onClicked:          _videoStreamSettings.videoFlip_GimbalA8.rawValue = checked ? true : false
                    }

                    QGCSwitch {
                        checked:            _videoStreamSettings.videoFlip_GimbalZT6Main.rawValue
                        visible:            _zt6MainSelected
                        onClicked:          _videoStreamSettings.videoFlip_GimbalZT6Main.rawValue = checked ? true : false
                    }

                    QGCSwitch {
                        checked:            _videoStreamSettings.videoFlip_GimbalZT6Sub.rawValue
                        visible:            _anyVideoStreamAvailable && _videoSettings.rtspUrl.value == _videoSettings.rtspUrlZT6Sub.value
                        onClicked:          _videoStreamSettings.videoFlip_GimbalZT6Sub.rawValue = checked ? true : false
                    }

                    QGCSwitch {
                        checked:            _videoStreamSettings.videoFlip_GimbalZIO.rawValue
                        visible:            _anyVideoStreamAvailable && _videoSettings.rtspUrl.value == _videoSettings.rtspUrlZIO.value
                        onClicked:          _videoStreamSettings.videoFlip_GimbalZIO.rawValue = checked ? true : false
                    }

                    //FactComboBox {
                    //    Layout.fillWidth:   true
                    //    sizeToContents:     true
                    //    fact:               _videoStreamSettings.videoFit
                    //    indexModel:         false
                    //    visible:            _anyVideoStreamAvailable
                    //}

                    FactComboBox {
                        Layout.fillWidth:   true
                        sizeToContents:     true
                        fact:               _videoStreamSettings.zt6ImageMode
                        indexModel:         false
                        visible:            _siyiLegacyRows
                        onActivated: {
                                      camera.setZT6ImageMode(_videoStreamSettings.zt6ImageMode.rawValue)
                                                    }
                    }

                    FactComboBox {
                        Layout.fillWidth:   true
                        sizeToContents:     true
                        fact:               _videoStreamSettings.colorPalette
                        indexModel:         false
                        visible:            _siyiLegacyRows
                        onActivated: {
                                      camera.setPalette(_videoStreamSettings.colorPalette.rawValue)
                                                    }
                    }

                    FactComboBox {
                        Layout.fillWidth:   true
                        sizeToContents:     true
                        fact:               _videoStreamSettings.thermalGain
                        indexModel:         false
                        visible:            _siyiLegacyRows
                        onActivated: {
                                      camera.setThermalGain(_videoStreamSettings.thermalGain.rawValue)
                                                    }
                    }

                    //FactComboBox {
                    //    Layout.fillWidth:   true
                    //    sizeToContents:     true
                    //    fact:               _videoStreamSettings.gimbalMode
                    //    indexModel:         false
                    //    visible:            _zt6ThermalActive
                    //    onActivated: {
                    //                  camera.setGimbalMode(_videoStreamSettings.gimbalMode.rawValue)
                    //                                }
                    //}

                    FactComboBox {
                        Layout.fillWidth:   true
                        sizeToContents:     true
                        fact:               _videoStreamSettings.tempFullImage
                        indexModel:         false
                        visible:            _siyiLegacyRows
                        onActivated: {
                                      camera.requestTempFullImage(_videoStreamSettings.tempFullImage.rawValue)
                                                    }
                    }

                    FactComboBox {
                        Layout.fillWidth:   true
                        sizeToContents:     true
                        fact:               _videoStreamSettings.pointTemp
                        indexModel:         false
                        visible:            _siyiLegacyRows
                        onActivated: {
                                      //camera.requestPointTemp( 1920*(3/4), 1080/2, _videoStreamSettings.pointTemp.rawValue)
                                                    }
                    }


                    QGCButton {
                        Layout.fillWidth:   true
                        text:               qsTr("Reset")
                        visible:            false //_mavlinkCamera
                        onClicked:          resetPrompt.open()
                        MessageDialog {
                            id:                 resetPrompt
                            title:              qsTr("Reset Camera to Factory Settings")
                            text:               qsTr("Confirm resetting all settings?")
                            standardButtons:    StandardButton.Yes | StandardButton.No
                            onNo: resetPrompt.close()
                            onYes: {
                                _mavlinkCamera.resetSettings()
                                resetPrompt.close()
                            }
                        }
                    }

                    QGCButton {
                        Layout.fillWidth:   true
                        text:               qsTr("Format")
                        visible:            _dialogCameraStorage
                        onClicked:          formatPrompt.open()
                        MessageDialog {
                            id:                 formatPrompt
                            title:              qsTr("Format Camera Storage")
                            text:               qsTr("Confirm erasing all files?")
                            standardButtons:    StandardButton.Yes | StandardButton.No
                            onNo: formatPrompt.close()
                            onYes: {
                                _mavlinkCamera.formatCard()
                                formatPrompt.close()
                            }
                        }
                    }
                }
            }
        }
    }
}
