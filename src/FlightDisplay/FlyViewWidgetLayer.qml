/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick                  2.12
import QtQuick.Controls         2.4
import QtQuick.Dialogs          1.3
import QtQuick.Layouts          1.12

import QtLocation               5.3
import QtPositioning            5.3
import QtQuick.Window           2.2
import QtQml.Models             2.1

import QGroundControl               1.0
import QGroundControl.Controls      1.0
import QGroundControl.Controllers   1.0
import QGroundControl.FactSystem    1.0
import QGroundControl.FlightDisplay 1.0
import QGroundControl.FlightMap     1.0
import QGroundControl.Palette       1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Vehicle       1.0

import SiYi.Object 1.0
import "qrc:/qml/QGroundControl/Controls"

// This is the ui overlay layer for the widgets/tools for Fly View
Item {
    id: _root

    property var    parentToolInsets
    property var    totalToolInsets:        _totalToolInsets
    property var    mapControl

    property var    _activeVehicle:         QGroundControl.multiVehicleManager.activeVehicle
    property var    _planMasterController:  globals.planMasterControllerFlyView
    property var    _missionController:     _planMasterController.missionController
    property var    _geoFenceController:    _planMasterController.geoFenceController
    property var    _rallyPointController:  _planMasterController.rallyPointController
    property var    _guidedController:      globals.guidedControllerFlyView
    property real   _margins:               ScreenTools.defaultFontPixelWidth / 2
    property real   _toolsMargin:           ScreenTools.defaultFontPixelWidth * 0.75
    property rect   _centerViewport:        Qt.rect(0, 0, width, height)
    property real   _rightPanelWidth:       ScreenTools.defaultFontPixelWidth * 30
    property alias  _gripperMenu:           gripperOptions
    property alias  _payloadMenu:     payloadOptions
    property alias  _configMenu:     configOptions

    property var siyi: SiYi
    property SiYiCamera camera: siyi.camera
    property int iconLeftMargin: toolStrip.width + toolStrip.anchors.leftMargin

    property bool   _mainWindowIsMap:       mapControl.pipState.state === mapControl.pipState.fullState

    // Space taken by the battery / RTH bar at the top; widgets anchored to the top move down by this
    property real   _rthBarInset:           rthBatteryBar.visible ? rthBatteryBar.height + _toolsMargin : 0

    // SiYi cameras (ZT6 / A8 mini gimbal, R1M FPV) over the video, official SIYI SDK.
    // Declared before the other widgets so QGC's own panels stay on top.
    SiYiCameraOverlay {
        id:                 siyiOverlay
        anchors.fill:       parent
        // Only with a drone connected: without one there is no camera to reach, and the rail would
        // just show "not responding" (like the stream selector, which also needs a vehicle)
        visible:            !_mainWindowIsMap && SiYi.activeCamera !== null && !!_activeVehicle
        gimbalController:   _activeVehicle ? _activeVehicle.gimbalController : null
        subStream:          QGroundControl.settingsManager.videoSettings.rtspUrl.value === QGroundControl.settingsManager.videoSettings.rtspUrlZT6Sub.value
        topInset:           _toolsMargin + _rthBarInset
        bottomInset:        _totalToolInsets.bottomEdgeCenterInset + _toolsMargin
        // Stay left of the right-hand column (stream selector, instrument panel, photo/video control)
        rightInset:         Math.max(videoStreamSource.visible ? parent.width - videoStreamSource.x : 0,
                                     instrumentPanel.visible ? parent.width - instrumentPanel.x : 0,
                                     photoVideoControl.visible ? parent.width - photoVideoControl.x : 0) + _toolsMargin
    }

    // Tell the SiYi SDK which camera is on screen whenever the stream settings change
    property var    _siyiVideo:     QGroundControl.settingsManager.videoSettings
    property string _siyiStreamKey: [_siyiVideo.videoSource.rawValue, _siyiVideo.rtspUrl.value, _siyiVideo.rtspUrlFPV.value,
                                     _siyiVideo.rtspUrlZT6Main.value, _siyiVideo.rtspUrlA8.value].join("|")
    on_SiyiStreamKeyChanged:        _updateSiYiStreams()
    Component.onCompleted: {
        _retireRemovedPayloads()
        _updateSiYiStreams()
    }
    // Payload selections left over from an older install are cleared at startup, otherwise they
    // would stay on with no way to turn them off. Only QGC's own settings change here; nothing is
    // sent to the drone.
    // GIMBAL_A8_HIDDEN: the A8 is hidden in the payload menu. Remove the A8 part to bring it back.
    function _retireRemovedPayloads() {
        var app   = QGroundControl.settingsManager.appSettings
        var video = QGroundControl.settingsManager.videoSettings
        if (video.rtspUrl.value === video.rtspUrlA8.value) {
            video.rtspUrl.value = video.rtspUrlFPV.value
        }
        if (app.gimbalCameraA8.value) {
            app.gimbalCameraA8.value = false
        }
        // The Celera camera was removed from the app: a phone that still has its stream selected
        // goes back to the FPV stream (the Celera's default URL; a custom one can't be recognised now)
        if (video.rtspUrl.value === "rtsp://192.168.144.55:8554/celera") {
            video.rtspUrl.value = video.rtspUrlFPV.value
        }
    }
    function _updateSiYiStreams() {
        var rtsp = _siyiVideo.videoSource.rawValue === _siyiVideo.rtspVideoSource
        // The ZT6 and the A8 mini share the gimbal slot; it follows whichever gimbal stream is selected
        SiYi.setStreamUrls(_siyiVideo.rtspUrlFPV.value, _siyiVideo.rtspUrlZT6Main.value, _siyiVideo.rtspUrlA8.value,
                           rtsp ? _siyiVideo.rtspUrl.value : "")
    }

    QGCToolInsets {
        id:                     _totalToolInsets
        leftEdgeTopInset:       toolStrip.leftEdgeTopInset
        leftEdgeCenterInset:    parentToolInsets.leftEdgeCenterInset
        leftEdgeBottomInset:    virtualJoystickMultiTouch.visible ? virtualJoystickMultiTouch.leftEdgeBottomInset : parentToolInsets.leftEdgeBottomInset
        rightEdgeTopInset:      instrumentPanel.rightEdgeTopInset
        rightEdgeCenterInset:   (telemetryPanel.rightEdgeCenterInset > photoVideoControl.rightEdgeCenterInset) ? telemetryPanel.rightEdgeCenterInset : photoVideoControl.rightEdgeCenterInset
        rightEdgeBottomInset:   virtualJoystickMultiTouch.visible ? virtualJoystickMultiTouch.rightEdgeBottomInset : parentToolInsets.rightEdgeBottomInset
        topEdgeLeftInset:       toolStrip.topEdgeLeftInset
        topEdgeCenterInset:     mapScale.topEdgeCenterInset
        topEdgeRightInset:      instrumentPanel.topEdgeRightInset
        bottomEdgeLeftInset:    virtualJoystickMultiTouch.visible ? virtualJoystickMultiTouch.bottomEdgeLeftInset : parentToolInsets.bottomEdgeLeftInset
        bottomEdgeCenterInset:  telemetryPanel.bottomEdgeCenterInset
        bottomEdgeRightInset:   virtualJoystickMultiTouch.visible ? virtualJoystickMultiTouch.bottomEdgeRightInset : parentToolInsets.bottomEdgeRightInset
    }

    FlyViewMissionCompleteDialog {
        missionController:      _missionController
        geoFenceController:     _geoFenceController
        rallyPointController:   _rallyPointController
    }

    Row {
        id:                 multiVehiclePanelSelector
        anchors.margins:    _toolsMargin
        anchors.topMargin:  _toolsMargin + _rthBarInset
        anchors.top:        parent.top
        anchors.right:      parent.right
        width:              _rightPanelWidth
        spacing:            ScreenTools.defaultFontPixelWidth
        visible:            QGroundControl.multiVehicleManager.vehicles.count > 1 && QGroundControl.corePlugin.options.flyView.showMultiVehicleList

        property bool showSingleVehiclePanel:  !visible || singleVehicleRadio.checked

        QGCMapPalette { id: mapPal; lightColors: true }

        QGCRadioButton {
            id:             singleVehicleRadio
            text:           qsTr("Single")
            checked:        true
            textColor:      mapPal.text
        }

        QGCRadioButton {
            text:           qsTr("Multi-Vehicle")
            textColor:      mapPal.text
        }
    }

    MultiVehicleList {
        anchors.margins:    _toolsMargin
        anchors.top:        multiVehiclePanelSelector.bottom
        anchors.right:      parent.right
        width:              _rightPanelWidth
        height:             parent.height - y - _toolsMargin
        visible:            !multiVehiclePanelSelector.showSingleVehiclePanel
    }


    GuidedActionConfirm {
        anchors.margins:            _toolsMargin
        anchors.topMargin:          _toolsMargin + _rthBarInset
        anchors.top:                parent.top
        anchors.horizontalCenter:   parent.horizontalCenter
        z:                          QGroundControl.zOrderTopMost
        guidedController:           _guidedController
        guidedValueSlider:          _guidedValueSlider
    }

    FlyViewInstrumentPanel {
        id:                         instrumentPanel
        anchors.margins:            _toolsMargin
        anchors.topMargin:          multiVehiclePanelSelector.visible ? _toolsMargin : _toolsMargin + _rthBarInset
        anchors.top:                multiVehiclePanelSelector.visible ? multiVehiclePanelSelector.bottom : parent.top
        anchors.right:              parent.right
        width:                      _rightPanelWidth
        spacing:                    _toolsMargin
        visible:                    QGroundControl.corePlugin.options.flyView.showInstrumentPanel && multiVehiclePanelSelector.showSingleVehiclePanel
        availableHeight:            parent.height - y - _toolsMargin

        property real rightEdgeTopInset: visible ? parent.width - x : 0
        property real topEdgeRightInset: visible ? y + height : 0
    }

    PhotoVideoControl {
        id:                     photoVideoControl
        anchors.margins:        _toolsMargin
        anchors.right:          parent.right
        width:                  _rightPanelWidth

        property real rightEdgeCenterInset: visible ? parent.width - x : 0

        state:                  _verticalCenter ? "verticalCenter" : "topAnchor"
        states: [
            State {
                name: "verticalCenter"
                AnchorChanges {
                    target:                 photoVideoControl
                    anchors.top:            undefined
                    anchors.verticalCenter: _root.verticalCenter
                }
            },
            State {
                name: "topAnchor"
                AnchorChanges {
                    target:                 photoVideoControl
                    anchors.verticalCenter: undefined
                    anchors.top:            instrumentPanel.bottom
                }
            }
        ]

        property bool _verticalCenter: !QGroundControl.settingsManager.flyViewSettings.alternateInstrumentPanel.rawValue
    }

    VideoStreamSourceSelector {
        id:                     videoStreamSource
        anchors.margins:        _toolsMargin
        anchors.right:          parent.right
        width:                  _rightPanelWidth - (_margins * 2)

        property real rightEdgeCenterInset: visible ? parent.width - x : 0

        state:                  _verticalCenter ? "verticalCenter" : "topAnchor"
        states: [
            State {
                name: "verticalCenter"
                AnchorChanges {
                    target:                 videoStreamSource
                    anchors.top:            undefined
                    anchors.verticalCenter: _root.verticalCenter
                }
            },
            State {
                name: "topAnchor"
                AnchorChanges {
                    target:                 videoStreamSource
                    anchors.verticalCenter: undefined
                    anchors.top:            photoVideoControl.bottom
                }
            }
        ]

        property bool _verticalCenter: !QGroundControl.settingsManager.videoSettings.enableCameraMenu.value
    }

    // The old SiYi client's zoom popup (big "0.1" etc. over the telemetry bar) was removed: it showed
    // a bogus value when the app opened, and the SiYi camera rail already shows the zoom.

    Rectangle {
        id: resultRectangle
        anchors.bottom: telemetryPanel.top
        width: resultLabel.width + resultLabel.width * 0.4
        height: resultLabel.height + resultLabel.height * 0.4
        anchors.bottomMargin: 10
        anchors.horizontalCenter: telemetryPanel.horizontalCenter
        color: "white"
        visible: false
        radius: 5
        QGCLabel {
            id: resultLabel
            anchors.centerIn: parent
            color: "black"
            font.pixelSize: 48

            Timer {
                id: resultTimer
                interval: 5000
                running: false
                repeat: false
                onTriggered: resultRectangle.visible = false
            }

            Connections {
                target: siYiCamera
                onOperationResultChanged: {
                    if (result === 0) {
                        resultLabel.text = qsTr("Take Photo Success")
                    } else if (result === 1) {
                        resultLabel.text = qsTr("Take Photo Failed")
                    } else if (result === 4) {
                        resultLabel.text = qsTr("Video Record Failed")
                    } else if (result === -1) {
                        resultLabel.text = qsTr("Not supported") //4K视频不支持变倍
                    } else if (result === SiYiCamera.TipOptionLaserNotInRange) {
                        resultLabel.text = qsTr("Not in the range of laser")
                    } else if (result === SiYiCamera.TipOptionSettingOK) {
                        resultLabel.text = qsTr("Setting OK")
                    } else if (result === SiYiCamera.TipOptionSettingFailed) {
                        resultLabel.text = qsTr("Setting Failed")
                    } else if (result === SiYiCamera.TipOptionIsNotAiTrackingMode) {
                        resultLabel.text = qsTr("Not in AI tracking mode") // 不支持AI跟踪模式
                    } else if (result === SiYiCamera.TipOptionStreamNotSupportedAiTracking) {
                        resultLabel.text = qsTr("AI tracking not supported") //AI跟踪不支持
                    }

                    resultTimer.restart()
                    resultRectangle.visible = true
                }
            }
        }
    }

    TelemetryValuesBar {
        id:                 telemetryPanel
        x:                  recalcXPosition()
        anchors.margins:    _toolsMargin
        visible: !SiYi.hideWidgets

        property real bottomEdgeCenterInset: 0
        property real rightEdgeCenterInset: 0

        // States for custom layout support
        states: [
            State {
                name: "bottom"
                when: telemetryPanel.bottomMode

                AnchorChanges {
                    target: telemetryPanel
                    anchors.top: undefined
                    anchors.bottom: parent.bottom
                    anchors.right: undefined
                    anchors.verticalCenter: undefined
                }

                PropertyChanges {
                    target: telemetryPanel
                    x: recalcXPosition()
                    bottomEdgeCenterInset: visible ? parent.height-y : 0
                    rightEdgeCenterInset: 0
                }
            },

            State {
                name: "right-video"
                when: !telemetryPanel.bottomMode && photoVideoControl.visible

                AnchorChanges {
                    target: telemetryPanel
                    anchors.top: photoVideoControl.bottom
                    anchors.bottom: undefined
                    anchors.right: parent.right
                    anchors.verticalCenter: undefined
                }
                PropertyChanges {
                    target: telemetryPanel
                    bottomEdgeCenterInset: 0
                    rightEdgeCenterInset: visible ? parent.width - x : 0
                }
            },

            State {
                name: "right-novideo"
                when: !telemetryPanel.bottomMode && !photoVideoControl.visible

                AnchorChanges {
                    target: telemetryPanel
                    anchors.top: undefined
                    anchors.bottom: undefined
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                }
                PropertyChanges {
                    target: telemetryPanel
                    bottomEdgeCenterInset: 0
                    rightEdgeCenterInset: visible ? parent.width - x : 0
                }
            }
        ]

        function recalcXPosition() {
            // First try centered
            var halfRootWidth   = _root.width / 2
            var halfPanelWidth  = telemetryPanel.width / 2
            var leftX           = (halfRootWidth - halfPanelWidth) - _toolsMargin
            var rightX          = (halfRootWidth + halfPanelWidth) + _toolsMargin
            if (leftX >= parentToolInsets.leftEdgeBottomInset || rightX <= parentToolInsets.rightEdgeBottomInset ) {
                // It will fit in the horizontalCenter
                return halfRootWidth - halfPanelWidth
            } else {
                // Anchor to left edge
                return parentToolInsets.leftEdgeBottomInset + _toolsMargin
            }
        }
    }

    //-- Virtual Joystick
    Loader {
        id:                         virtualJoystickMultiTouch
        z:                          QGroundControl.zOrderTopMost + 1
        width:                      parent.width  - (_pipOverlay.width / 2)
        height:                     Math.min(parent.height * 0.25, ScreenTools.defaultFontPixelWidth * 16)
        visible:                    _virtualJoystickEnabled && !QGroundControl.videoManager.fullScreen && !(_activeVehicle ? _activeVehicle.usingHighLatencyLink : false)
        anchors.bottom:             parent.bottom
        anchors.bottomMargin:       parentToolInsets.leftEdgeBottomInset + ScreenTools.defaultFontPixelHeight * 2
        anchors.horizontalCenter:   parent.horizontalCenter
        source:                     "qrc:/qml/VirtualJoystick.qml"
        active:                     _virtualJoystickEnabled && !(_activeVehicle ? _activeVehicle.usingHighLatencyLink : false)

        property bool autoCenterThrottle: QGroundControl.settingsManager.appSettings.virtualJoystickAutoCenterThrottle.rawValue

        property bool _virtualJoystickEnabled: QGroundControl.settingsManager.appSettings.virtualJoystick.rawValue

        property real bottomEdgeLeftInset: parent.height-y
        property real bottomEdgeRightInset: parent.height-y

        // Width is difficult to access directly hence this hack which may not work in all circumstances
        property real leftEdgeBottomInset: visible ? bottomEdgeLeftInset + width/18 - ScreenTools.defaultFontPixelHeight*2 : 0
        property real rightEdgeBottomInset: visible ? bottomEdgeRightInset + width/18 - ScreenTools.defaultFontPixelHeight*2 : 0
    }

    FlyViewToolStrip {
        id:                     toolStrip
        anchors.leftMargin:     _toolsMargin + parentToolInsets.leftEdgeCenterInset
        anchors.topMargin:      _toolsMargin + parentToolInsets.topEdgeLeftInset + _rthBarInset
        anchors.left:           parent.left
        anchors.top:            parent.top
        z:                      QGroundControl.zOrderWidgets
        maxHeight:              parent.height - y - parentToolInsets.bottomEdgeLeftInset - _toolsMargin
        visible:                !QGroundControl.videoManager.fullScreen

        onDisplayPreFlightChecklist: preFlightChecklistPopup.createObject(mainWindow).open()


        property real topEdgeLeftInset: visible ? y + height : 0
        property real leftEdgeTopInset: visible ? x + width : 0
    }

    GripperMenu {
        id: gripperOptions
    }

    PayloadMenu {
        id: payloadOptions
    }

    ConfigMenu {
        id: configOptions
    }

    // Follow mode shortcuts: SiYi style rail on the left, next to the tool strip (the SiYi
    // camera rail is on the right). A Loader so the rail is rebuilt, and re-reads the follow
    // offsets, every time the vehicle enters Follow mode, and costs nothing otherwise.
    Loader {
        id:             followRailLoader
        anchors.fill:   parent
        // Entering Follow with the SiYi camera settings open: start folded to the tab
        onLoaded:       if (siyiOverlay.settingsOpen) item.collapse()
        active:         _activeVehicle ? (_activeVehicle.apmFirmware && _activeVehicle.flightMode === _activeVehicle.followFlightMode) : false
        visible:        !SiYi.hideWidgets && !QGroundControl.videoManager.fullScreen
        sourceComponent: Component {
            FlyViewFollowRail {
                leftInset:      toolStrip.visible ? toolStrip.x + toolStrip.width + _root._toolsMargin : _root._toolsMargin
                topInset:       mapScale.visible ? mapScale.y + mapScale.height + _root._toolsMargin : _root._toolsMargin + _root._rthBarInset
                bottomInset:    _totalToolInsets.bottomEdgeLeftInset + _root._toolsMargin
            }
        }
    }

    // The follow controls (left) and the SiYi camera settings drawer or thermal tool menu (right)
    // overlap on smaller screens: keep only one side open, the one opened last wins. Opening the
    // SiYi settings folds the follow rail and flyout to their tab; opening the tab closes them.
    Connections {
        target:                 siyiOverlay
        onSettingsOpenChanged: {
            if (siyiOverlay.settingsOpen && followRailLoader.item) {
                followRailLoader.item.collapse()
            }
        }
    }
    Connections {
        target:                 followRailLoader.item
        ignoreUnknownSignals:   true
        onPanelOpenChanged: {
            if (followRailLoader.item.panelOpen) {
                siyiOverlay.closeSettings()
            }
        }
    }

    // Pre-arm / no-GPS warning: behind the other fly view widgets and menus (camera rail and
    // settings drawer, tool strip panels) so it never covers them; still above the map/video.
    VehicleWarnings {
        anchors.centerIn:   parent
        z:                  -1
    }

    MapScale {
        id:                 mapScale
        anchors.margins:    _toolsMargin
        anchors.topMargin:  _toolsMargin + _rthBarInset
        anchors.left:       toolStrip.right
        anchors.top:        parent.top
        mapControl:         _mapControl
        buttonsOnLeft:      true
        visible:            !ScreenTools.isTinyScreen && QGroundControl.corePlugin.options.flyView.showMapScale && mapControl.pipState.state === mapControl.pipState.fullState

        property real topEdgeCenterInset: visible ? y + height : 0
    }

    // Eel tag detections (Bravo SDR payload). Shown when "Eel Tag SDR" is the rear payload.
    EelTagPanel {
        anchors.margins:    _toolsMargin
        anchors.topMargin:  mapScale.visible ? _toolsMargin : _toolsMargin + _rthBarInset
        anchors.left:       toolStrip.right
        anchors.top:        mapScale.visible ? mapScale.bottom : parent.top
    }

    // DJI-style battery / RTH bar across the top. Toggle: Application Settings > General > Fly View
    RthBatteryBar {
        id:                 rthBatteryBar
        anchors.left:       parent.left
        anchors.right:      parent.right
        anchors.top:        parent.top
        anchors.margins:    _toolsMargin
        z:                  QGroundControl.zOrderWidgets
        guidedController:   _guidedController     // shown only while battery_return.lua runs (see RthBatteryBar.visible)
    }

    Component {
        id: preFlightChecklistPopup
        FlyViewPreFlightChecklistPopup {
        }
    }
}
