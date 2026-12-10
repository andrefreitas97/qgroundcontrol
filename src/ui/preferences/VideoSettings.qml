/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/


import QtQuick                  2.3
import QtQuick.Controls         2.4
import QtQuick.Controls.Styles  1.4
import QtQuick.Dialogs          1.2
import QtQuick.Layouts          1.2

import QGroundControl                       1.0
import QGroundControl.FactSystem            1.0
import QGroundControl.FactControls          1.0
import QGroundControl.Controls              1.0
import QGroundControl.ScreenTools           1.0
import QGroundControl.MultiVehicleManager   1.0
import QGroundControl.Palette               1.0
import QGroundControl.Controllers           1.0
import QGroundControl.SettingsManager       1.0

Rectangle {
    id:                 _root
    color:              qgcPal.window
    anchors.fill:       parent
    anchors.margins:    ScreenTools.defaultFontPixelWidth

    property real   _labelWidth:                ScreenTools.defaultFontPixelWidth * 20
    // Payload stream URLs: shown for a Bravo (from BRD_SERIAL_NUM), and with no vehicle connected so
    // they can still be set up on the ground
    property var    _activeVehicle:             QGroundControl.multiVehicleManager.activeVehicle
    property bool   _showPayloadUrls:           !_activeVehicle || _activeVehicle.droneFamily === "bravo"
    // The Pi video source is only offered for an Alfa (Ext or Int, from BRD_SERIAL_NUM). It stays
    // in the list while it is the selected source, so the box never shows an empty selection.
    property bool   _isAlfa:                    _activeVehicle ? (_activeVehicle.droneFamily === "alfaext" || _activeVehicle.droneFamily === "alfaint") : false
    property var    _sourceIndexes: {
        var out = []
        var values = _videoSettings.videoSource.enumValues
        for (var i = 0; i < values.length; i++) {
            if (values[i] !== _videoSettings.piVideoSource || _isAlfa || values[i] === _videoSource) {
                out.push(i)
            }
        }
        return out
    }
    property real   _comboFieldWidth:           ScreenTools.defaultFontPixelWidth * 30
    property real   _valueFieldWidth:           ScreenTools.defaultFontPixelWidth * 10
    property real   _panelWidth:                _root.width * _internalWidthRatio
    property real   _margins:                   ScreenTools.defaultFontPixelWidth

    property var    _videoSettings:             QGroundControl.settingsManager.videoSettings
    property string _videoSource:               _videoSettings.videoSource.rawValue
    property bool   _isGst:                     QGroundControl.videoManager.isGStreamer
    property bool   _isUDP264:                  _isGst && _videoSource === _videoSettings.udp264VideoSource
    property bool   _isUDP265:                  _isGst && _videoSource === _videoSettings.udp265VideoSource
    property bool   _isRTSP:                    _isGst && _videoSource === _videoSettings.rtspVideoSource
    property bool   _isPi:                      _isGst && _videoSource === _videoSettings.piVideoSource
    property bool   _isTCP:                     _isGst && _videoSource === _videoSettings.tcpVideoSource
    property bool   _isMPEGTS:                  _isGst && _videoSource === _videoSettings.mpegtsVideoSource
    property bool   _videoAutoStreamConfig:     QGroundControl.videoManager.autoStreamConfigured
    property bool   _showSaveVideoSettings:     _isGst || _videoAutoStreamConfig

    // Pi video: known drones. Pick one by name instead of typing its address.
    readonly property var _piDrones: [
        { name: "Alfa Ext", host: "192.168.8.229", url: "https://192.168.8.229:8091" },
        { name: "Alfa Int", host: "192.168.8.217", url: "https://192.168.8.217:8091" }
    ]
    property bool   _piCustom:                  false

    readonly property real _internalWidthRatio: 0.8

    QGCPalette { id: qgcPal }

    QGCFlickable {
        clip:               true
        anchors.fill:       parent
        contentHeight:      outerItem.height
        contentWidth:       outerItem.width

        Item {
            id:     outerItem
            width:  Math.max(_root.width, settingsColumn.width)
            height: settingsColumn.height

            ColumnLayout {
                id:                         settingsColumn
                anchors.horizontalCenter:   parent.horizontalCenter

                Item { width: 1; height: _margins; visible: videoSectionLabel.visible }
                SettingsSectionHeader {
                    id:         videoSectionLabel
                    text:       qsTr("Video Settings")
                    visible:    _videoSettings.visible
                }
                Rectangle {
                    Layout.preferredHeight: videoGrid.height + (_margins * 2)
                    Layout.preferredWidth:  videoGrid.width + (_margins * 2)
                    color:                  qgcPal.windowShade
                    visible:                videoSectionLabel.visible
                    Layout.fillWidth:       true

                    GridLayout {
                        id:                         videoGrid
                        anchors.margins:            _margins
                        anchors.top:                parent.top
                        anchors.horizontalCenter:   parent.horizontalCenter
                        columns:                    2
                        visible:                    _videoSettings.visible

                        QGCLabel {
                            id:         videoSourceLabel
                            text:       qsTr("Source")
                            visible:    _videoSettings.videoSource.visible
                        }
                        QGCComboBox {
                            id:                     videoSource
                            Layout.preferredWidth:  _comboFieldWidth
                            visible:                videoSourceLabel.visible
                            // Same as a FactComboBox on videoSource, minus the sources filtered out above
                            model:                  _sourceIndexes.map(function(i) { return _videoSettings.videoSource.enumStrings[i] })
                            currentIndex:           _sourceIndexes.indexOf(_videoSettings.videoSource.enumIndex)

                            onModelChanged: {
                                // The index resets when the model changes; restore it once the model is settled
                                Qt.callLater(function() {
                                    videoSource.currentIndex = _sourceIndexes.indexOf(_videoSettings.videoSource.enumIndex)
                                })
                            }
                            onActivated: {
                                _videoSettings.videoSource.value = _videoSettings.videoSource.enumValues[_sourceIndexes[index]]
                            }
                        }

                         QGCLabel {
                            id:         piWsUrlLabel
                            text:       qsTr("Drone")
                            visible:    _isPi && _videoSettings.piWsUrl.visible
                        }
                        QGCComboBox {
                            id:                     piDroneCombo
                            Layout.preferredWidth:  _comboFieldWidth
                            model:                  _piDrones.map(function(d) { return d.name }).concat([qsTr("Other...")])
                            visible:                piWsUrlLabel.visible

                            onActivated: {
                                if (index < _piDrones.length) {
                                    _piCustom = false
                                    _videoSettings.piWsUrl.rawValue = _piDrones[index].url
                                } else {
                                    _piCustom = true
                                }
                            }

                            // Select the entry that matches the saved address
                            function sync() {
                                var address = _videoSettings.piWsUrl.rawValue.toString().trim()
                                var host = address.replace(/^[a-zA-Z]+:\/\//, "").split(/[:\/]/)[0]
                                for (var i = 0; i < _piDrones.length; i++) {
                                    if (host === _piDrones[i].host) {
                                        _piCustom = false
                                        currentIndex = i
                                        return
                                    }
                                }
                                _piCustom = address !== ""
                                currentIndex = _piCustom ? _piDrones.length : -1
                            }

                            Component.onCompleted: sync()

                            Connections {
                                target: _videoSettings.piWsUrl
                                function onRawValueChanged() { piDroneCombo.sync() }
                            }
                        }

                         QGCLabel {
                            id:         piCustomUrlLabel
                            text:       qsTr("Pi address")
                            visible:    piWsUrlLabel.visible && _piCustom
                        }
                        FactTextField {
                            Layout.preferredWidth:  _comboFieldWidth
                            fact:                   _videoSettings.piWsUrl
                            visible:                piCustomUrlLabel.visible
                        }

                         QGCLabel {
                            id:         udpPortLabel
                            text:       qsTr("UDP Port")
                            visible:    !_videoAutoStreamConfig && (_isUDP264 || _isUDP265 || _isMPEGTS) && _videoSettings.udpPort.visible
                        }
                        FactTextField {
                            Layout.preferredWidth:  _comboFieldWidth
                            fact:                   _videoSettings.udpPort
                            visible:                udpPortLabel.visible
                        }

                         QGCLabel {
                            id:         fpvrtspUrlLabel
                            text:       qsTr("FPV RTSP URL")
                            visible:    !_videoAutoStreamConfig && _isRTSP && _videoSettings.rtspUrl.visible
                        }
                        FactTextField {
                            Layout.preferredWidth:  _comboFieldWidth
                            fact:                   _videoSettings.rtspUrlFPV
                            visible:                fpvrtspUrlLabel.visible
                            //text: "rtsp://192.168.144.25:8554/main.264"
                            //onTextChanged: {
                            //    SiYi.camera.analyzeIp(text)
                            //}
                        }

                         // GIMBAL_A8_HIDDEN: put "!_videoAutoStreamConfig && _isRTSP && _videoSettings.rtspUrl.visible && _showPayloadUrls" back to show it
                         QGCLabel {
                            id:         gimbalA8rtspUrlLabel
                            text:       qsTr("Gimbal A8 RTSP URL")
                            visible:    false
                        }
                        FactTextField {
                            Layout.preferredWidth:  _comboFieldWidth
                            fact:                   _videoSettings.rtspUrlA8
                            visible:                gimbalA8rtspUrlLabel.visible
                        }

                         QGCLabel {
                            id:         gimbalZT6MainrtspUrlLabel
                            text:       qsTr("Gimbal ZT6 Main RTSP URL")
                            visible:    !_videoAutoStreamConfig && _isRTSP && _videoSettings.rtspUrl.visible && _showPayloadUrls
                        }
                        FactTextField {
                            Layout.preferredWidth:  _comboFieldWidth
                            fact:                   _videoSettings.rtspUrlZT6Main
                            visible:                gimbalZT6MainrtspUrlLabel.visible
                        }

                         QGCLabel {
                            id:         gimbalZT6SubrtspUrlLabel
                            text:       qsTr("Gimbal ZT6 Sub RTSP URL")
                            visible:    false //!_videoAutoStreamConfig && _isRTSP && _videoSettings.rtspUrl.visible && _showPayloadUrls
                        }
                        FactTextField {
                            Layout.preferredWidth:  _comboFieldWidth
                            fact:                   _videoSettings.rtspUrlZT6Sub
                            visible:               false //gimbalZT6SubrtspUrlLabel.visible
                        }

                         QGCLabel {
                            id:         gimbalZIOrtspUrlLabel
                            text:       qsTr("Gimbal ZIO RTSP URL")
                            visible:    !_videoAutoStreamConfig && _isRTSP && _videoSettings.rtspUrl.visible && _showPayloadUrls
                        }
                        FactTextField {
                            Layout.preferredWidth:  _comboFieldWidth
                            fact:                   _videoSettings.rtspUrlZIO
                            visible:                gimbalZIOrtspUrlLabel.visible
                        }

                         QGCLabel {
                            id:         tcpUrlLabel
                            text:       qsTr("TCP URL")
                            visible:    !_videoAutoStreamConfig && _isTCP && _videoSettings.tcpUrl.visible
                        }
                        FactTextField {
                            Layout.preferredWidth:  _comboFieldWidth
                            fact:                   _videoSettings.tcpUrl
                            visible:                tcpUrlLabel.visible
                        }

                         QGCLabel {
                            text:                   qsTr("Aspect Ratio")
                            visible:                !_videoAutoStreamConfig && _isGst && _videoSettings.aspectRatio.visible
                        }
                        FactTextField {
                            Layout.preferredWidth:  _comboFieldWidth
                            fact:                   _videoSettings.aspectRatio
                            visible:                !_videoAutoStreamConfig && _isGst && _videoSettings.aspectRatio.visible
                        }

                         QGCLabel {
                            id:         videoFileFormatLabel
                            text:       qsTr("Record File Format")
                            visible:    _showSaveVideoSettings && _videoSettings.recordingFormat.visible
                        }
                        FactComboBox {
                            Layout.preferredWidth:  _comboFieldWidth
                            fact:                   _videoSettings.recordingFormat
                            visible:                videoFileFormatLabel.visible
                        }

                         QGCLabel {
                            id:         maxSavedVideoStorageLabel
                            text:       qsTr("Max Storage Usage")
                            visible:    _showSaveVideoSettings && _videoSettings.maxVideoSize.visible && _videoSettings.enableStorageLimit.value
                        }
                        FactTextField {
                            Layout.preferredWidth:  _comboFieldWidth
                            fact:                   _videoSettings.maxVideoSize
                            visible:                _showSaveVideoSettings && _videoSettings.enableStorageLimit.value && maxSavedVideoStorageLabel.visible
                        }

                         QGCLabel {
                            id:         videoDecodeLabel
                            text:       qsTr("Video decode priority")
                            visible:    forceVideoDecoderComboBox.visible
                        }
                        FactComboBox {
                            id:                     forceVideoDecoderComboBox
                            Layout.preferredWidth:  _comboFieldWidth
                            fact:                   _videoSettings.forceVideoDecoder
                            visible:                fact.visible
                            indexModel:             false
                        }

                         Item { width: 1; height: 1}
                        FactCheckBox {
                            text:       qsTr("Disable When Disarmed")
                            fact:       _videoSettings.disableWhenDisarmed
                            visible:    !_videoAutoStreamConfig && _isGst && fact.visible
                        }

                         Item { width: 1; height: 1}
                        FactCheckBox {
                            text:       qsTr("Low Latency Mode")
                            fact:       _videoSettings.lowLatencyMode
                            visible:    !_videoAutoStreamConfig && _isGst && fact.visible
                        }

                         Item { width: 1; height: 1}
                        FactCheckBox {
                            text:       qsTr("Auto-Delete Saved Recordings")
                            fact:       _videoSettings.enableStorageLimit
                            visible:    _showSaveVideoSettings && fact.visible
                        }

                         Item { width: 1; height: 1}
                        FactCheckBox {
                            text:       qsTr("Enable Camera Menu")
                            fact:       _videoSettings.enableCameraMenu
                            visible:    _showSaveVideoSettings && fact.visible
                        }

                         // Same setting as "Flip video on screen" in the camera settings drawer (FPV stream), usable without the camera connected
                         Item { width: 1; height: 1}
                        FactCheckBox {
                            text:       qsTr("Flip FPV video")
                            fact:       _videoSettings.videoFlip_FPV
                            visible:    fact.visible
                        }

                         // Was in the video selector's settings (removed from the fly view)
                         Item { width: 1; height: 1}
                        FactCheckBox {
                            text:       qsTr("Video Grid Lines")
                            fact:       _videoSettings.gridLines
                            visible:    fact.visible
                        }
                    }
                }
            }
        }
    }
}                    