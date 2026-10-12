/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/


import QtQuick          2.3
import QtQuick.Controls 1.2
import QtQuick.Dialogs  1.2
import QtQuick.Layouts  1.2

import QGroundControl               1.0
import QGroundControl.FactSystem    1.0
import QGroundControl.FactControls  1.0
import QGroundControl.Palette       1.0
import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Controllers   1.0

SetupPage {
    id:             followPage
    pageComponent:  followPageComponent

    FactPanelController {
        id:         controller
    }

    Component {
        id: followPageComponent

        ColumnLayout {
            id:      flowLayout
            spacing: _margins

            property Fact _followEnabled:               controller.getParameterFact(-1, "FOLL_ENABLE")
            property bool _followParamsAvailable:       controller.parameterExists(-1, "FOLL_SYSID")
            property Fact _followDistanceMax:           controller.getParameterFact(-1, "FOLL_DIST_MAX", false /* reportMissing */)
            property Fact _followSysId:                 controller.getParameterFact(-1, "FOLL_SYSID", false /* reportMissing */)
            property Fact _followOptions:               controller.getParameterFact(-1, "FOLL_OPTIONS", false /* reportMissing */)
            property Fact _followOffsetX:               controller.getParameterFact(-1, "FOLL_OFS_X", false /* reportMissing */)
            property Fact _followOffsetY:               controller.getParameterFact(-1, "FOLL_OFS_Y", false /* reportMissing */)
            property Fact _followOffsetZ:               controller.getParameterFact(-1, "FOLL_OFS_Z", false /* reportMissing */)
            property Fact _followOffsetType:            controller.getParameterFact(-1, "FOLL_OFS_TYPE", false /* reportMissing */)
            property Fact _followAltitudeType:          controller.getParameterFact(-1, "FOLL_ALT_TYPE", false /* reportMissing */)
            property Fact _followYawBehavior:           controller.getParameterFact(-1, "FOLL_YAW_BEHAVE", false /* reportMissing */)
            property int  _followComboMaintainIndex:    0
            property int  _followComboSpecifyIndex:     1
            property bool _followMaintain:              followPositionCombo.currentIndex === _followComboMaintainIndex
            property bool _supportedSetup:              true
            property bool _roverFirmware:               controller.roverFirmware
            property bool _showMainSetup:               _followEnabled.rawValue == 1 && _supportedSetup
            property bool _showOffsetsSetup:            _showMainSetup && !_followMaintain

            // FOLL_DIST_MAX safety margin.
            // ArduPilot marks the follow target invalid when the 3D distance (horizontal + height)
            // between vehicle and target exceeds FOLL_DIST_MAX, so the distance and height sliders
            // are limited so that sqrt(distance^2 + height^2) stays below a fraction of it.
            readonly property real _distMaxSafetyFactor:    0.8     // use at most 80% of FOLL_DIST_MAX
            readonly property real _noDistMaxFallback:      100     // FOLL_DIST_MAX = 0 means "no maximum"
            readonly property real _distanceStep:           10
            readonly property real _heightStep:             10
            readonly property real _heightMin:              20
            property real _distMaxParam:        _followDistanceMax ? _followDistanceMax.rawValue : 0
            property real _safeSlantDistance:   _distMaxParam > 0 ? _distMaxParam * _distMaxSafetyFactor : _noDistMaxFallback
            property real _effectiveHeight:     _roverFirmware ? 0 : controller.height.rawValue
            property real _distanceSliderMax:   Math.floor(_safeHorizontal(_effectiveHeight) / _distanceStep) * _distanceStep
            property real _heightSliderMax:     Math.max(_heightMin, Math.min(controller.maxheight.rawValue,
                                                    _heightMin + Math.floor((_safeHorizontal(controller.distance.rawValue) - _heightMin) / _heightStep) * _heightStep))

            // Largest value for one leg so that the 3D distance stays within _safeSlantDistance
            function _safeHorizontal(otherLeg) {
                return Math.sqrt(Math.max(0, _safeSlantDistance * _safeSlantDistance - otherLeg * otherLeg))
            }

            readonly property int _followYawBehaviorNone:           0
            readonly property int _followYawBehaviorFace:           1
            readonly property int _followYawBehaviorSame:           2
            readonly property int _followYawBehaviorFlight:         3
            readonly property int _none:                            0
            readonly property int _mountFollowsTarget:              1
            readonly property int _followAltitudeTypeAbsolute:      0
            readonly property int _followAltitudeTypeRelative:      1
            readonly property int _followOffsetTypeRelative:        1

            // Sliders must only write vehicle parameters after the page has finished loading.
            // While the page is being created the combo box has no selection yet (index -1), and the
            // sliders clamp their initial values (e.g. height 0 -> 20 in "Maintain" mode). Without this
            // flag those clamps were written to the vehicle (FOLL_OFS_Z = -20), so the page always
            // reopened in "Specify Offsets".
            property bool _uiReady: false

            Component.onCompleted: {
                _setUIFromParams()
                Qt.callLater(function() {
                    _uiReady = true
                    _enforceSafeLimits()
                })
            }
            Component.onDestruction: _uiReady = false

            // If the offsets loaded from the vehicle exceed the FOLL_DIST_MAX safety margin,
            // pull them back inside and write the corrected values.
            function _enforceSafeLimits() {
                if (!_followParamsAvailable || !_supportedSetup || _followMaintain) {
                    return
                }
                var changed = false
                if (!_roverFirmware && controller.height.rawValue > _heightSliderMax) {
                    controller.height.rawValue = _heightSliderMax
                    changed = true
                }
                if (controller.distance.rawValue > _distanceSliderMax) {
                    controller.distance.rawValue = _distanceSliderMax
                    changed = true
                }
                if (changed) {
                    _setXYOffsetByAngleAndDistance(controller.angle.rawValue, controller.distance.rawValue)
                    if (!_roverFirmware) {
                        _followOffsetZ.rawValue = -controller.height.rawValue
                    }
                }
            }

            function validateSupportedParamSetup() {
                //var followSysIdOk = _followSysId.rawValue == QGroundControl.mavlinkSystemID
                var followOffsetOk = _followOffsetType.rawValue == _followOffsetTypeRelative
                var followAltOk = true
                var followYawOk = true
                if (!_roverFirmware) {
                    followAltOk = _followAltitudeType.rawValue == _followAltitudeTypeRelative
                    followYawOk = _followYawBehavior.rawValue == _followYawBehaviorNone || _followYawBehavior.rawValue == _followYawBehaviorFace || _followYawBehavior.rawValue == _followYawBehaviorFlight
                }
                _supportedSetup = followOffsetOk && followAltOk && followYawOk //&& followSysIdOk
                console.log("_supportedSetup", _supportedSetup, followOffsetOk, followAltOk, followYawOk)
                return _supportedSetup
            }

            function _setUIFromParams() {
                if (!_followParamsAvailable || !validateSupportedParamSetup()) {
                    return
                }

                if (_followOffsetX.rawValue == 0 && _followOffsetY.rawValue == 0 && _followOffsetZ.rawValue == 0) {
                    followPositionCombo.currentIndex =_followComboMaintainIndex
                    controller.distance.rawValue = 0
                    controller.angle.rawValue = 0
                    controller.height.rawValue = 0
                } else {
                    followPositionCombo.currentIndex =_followComboSpecifyIndex
                    var angleRadians = Math.atan2(_followOffsetX.rawValue, _followOffsetY.rawValue)
                    var dist
                    if (angleRadians == 0) {
                        dist = _followOffsetY.rawValue
                    } else {
                        dist = _followOffsetX.rawValue / Math.sin(angleRadians)
                    }
                    // Offsets are stored on the vehicle as float32, so the reconstructed values
                    // come back slightly off (e.g. 44.99999). Round them to whole numbers.
                    var heading = Math.round(_radiansToHeading(angleRadians))
                    controller.distance.rawValue = Math.round(dist)
                    controller.angle.rawValue = heading >= 360 ? 0 : heading
                }
                controller.height.rawValue = -_followOffsetZ.rawValue
                if (!_roverFirmware) {
                    var comboIndex = -1
                    for (var i=0; i<pointVehicleCombo.rgValues.length; i++) {
                        if (pointVehicleCombo.rgValues[i] == _followYawBehavior.rawValue) {
                            comboIndex = i
                            break
                        }
                    }

                    pointVehicleCombo.currentIndex = comboIndex
                }

                var comboIndex = -1
                    for (var i=0; i<mountOptionsCombo.rgValues.length; i++) {
                        if (mountOptionsCombo.rgValues[i] == _followOptions.rawValue) {
                            comboIndex = i
                            break
                        }
                    }

                mountOptionsCombo.currentIndex = comboIndex
            }

            function _setFollowMeParamDefaults() {
                //_followSysId.rawValue = QGroundControl.mavlinkSystemID
                _followOffsetType.rawValue = _followOffsetTypeRelative
                if (!_roverFirmware) {
                    _followAltitudeType.rawValue = _followAltitudeTypeRelative
                    _followYawBehavior.rawValue = _followYawBehaviorFace
                }

                controller.distance.value = controller.distance.defaultValue
                controller.angle.value = controller.angle.defaultValue
                controller.height.value = controller.height.defaultValue

                _setXYOffsetByAngleAndDistance(controller.angle.rawValue, controller.distance.rawValue)
                _followOffsetZ.rawValue = -controller.height.rawValue
                _setUIFromParams()
            }

            function _setXYOffsetByAngleAndDistance(headingAngleDegrees, distance) {
                if (distance == 0) {
                    _followOffsetX.rawValue = _followOffsetY.rawValue = 0
                } else {
                    var angleRadians = _headingToRadians(headingAngleDegrees)
                    if (angleRadians == 0) {
                        _followOffsetX.rawValue = 0
                        _followOffsetY.rawValue = distance
                    } else {
                        _followOffsetX.rawValue = Math.sin(angleRadians) * distance
                        _followOffsetY.rawValue = Math.cos(angleRadians) * distance
                        if (Math.abs(_followOffsetX.rawValue) < 0.0001) {
                            _followOffsetX.rawValue = 0
                        }
                        if (Math.abs(_followOffsetY.rawValue) < 0.0001) {
                            _followOffsetY.rawValue = 0
                        }
                    }
                }
            }

            function _radiansToHeading(radians) {
                var geometricAngle = QGroundControl.unitsConversion.radiansToDegrees(radians)
                var headingAngle = 90 - geometricAngle
                if (headingAngle < 0) {
                    headingAngle += 360
                } else if (headingAngle > 360) {
                    headingAngle -= 360
                }
                return headingAngle
            }

            function _headingToRadians(heading) {
                var geometricAngle = -(heading - 90)
                return QGroundControl.unitsConversion.degreesToRadians(geometricAngle)
            }

            APMFollowComponentController {
                id: controller

                onMissingParametersAvailable: {
                    _followDistanceMax =    controller.getParameterFact(-1, "FOLL_DIST_MAX")
                    _followSysId =          controller.getParameterFact(-1, "FOLL_SYSID")
                    _followOptions =        controller.getParameterFact(-1, "FOLL_OPTIONS")
                    _followOffsetX =        controller.getParameterFact(-1, "FOLL_OFS_X")
                    _followOffsetY =        controller.getParameterFact(-1, "FOLL_OFS_Y")
                    _followOffsetZ =        controller.getParameterFact(-1, "FOLL_OFS_Z")
                    _followOffsetType =     controller.getParameterFact(-1, "FOLL_OFS_TYPE")
                    if (!_roverFirmware) {
                        _followAltitudeType =   controller.getParameterFact(-1, "FOLL_ALT_TYPE")
                        _followYawBehavior =    controller.getParameterFact(-1, "FOLL_YAW_BEHAVE")
                    }

                    _followParamsAvailable = true
                    vehicleParamRefreshLabel.visible = false
                    validateSupportedParamSetup()
                }
            }

            QGCPalette { id: ggcPal; colorGroupEnabled: true }

            QGCCheckBox {
                text:       qsTr("Enable Follow Me")
                checked:    _followEnabled.rawValue == 1
                onClicked: {
                    if (checked) {
                        _followEnabled.rawValue = 1
                        var missingParameters = [ "FOLL_DIST_MAX", "FOLL_SYSID", "FOLL_OFS_X", "FOLL_OFS_Y", "FOLL_OFS_Z", "FOLL_OFS_TYPE"  ]
                        if (!_roverFirmware) {
                            missingParameters.push("FOLL_ALT_TYPE", "FOLL_YAW_BEHAVE")
                        }
                        controller.getMissingParameters(missingParameters)
                        vehicleParamRefreshLabel.visible = true
                    } else {
                        _followEnabled.rawValue = 0
                    }
                }
            }

            QGCLabel {
                id:         vehicleParamRefreshLabel
                text:       qsTr("Waiting for Vehicle to update")
                visible:    false
            }

            Column {
                width:      offsetSetupLayout.width
                spacing:    ScreenTools.defaultFontPixelWidth
                visible:    !_supportedSetup

                QGCLabel {
                    anchors.left:   parent.left
                    anchors.right:  parent.right
                    text:           qsTr("The vehicle parameters required for follow me are currently set in a way which is not supported. Using follow with this setup may lead to unpredictable/hazardous results.")
                    wrapMode:       Text.WordWrap
                    onWidthChanged: console.log('width', width)
                }

                QGCButton {
                    text:       qsTr("Reset To Supported Settings")
                    onClicked:  _setFollowMeParamDefaults()
                }
            }

            ColumnLayout {
                Layout.fillWidth:   true
                spacing:            ScreenTools.defaultFontPixelWidth
                visible:            _showMainSetup

                ColumnLayout {
                    Layout.fillWidth:   true
                    spacing:            ScreenTools.defaultFontPixelWidth

                    GridLayout {
                        Layout.fillWidth:   true
                        columns:            2

                        QGCLabel {
                            id:         sysIdLabel
                            text:       qsTr("Follow target's mavlink SYS ID (0 to follow the first target “seen”)")
                        }
                        FactTextField {
                            fact:       _followSysId
                            visible:    sysIdLabel.visible
                        }

                        QGCLabel {
                            id:         maxDistLabel
                            text:       qsTr("Maximum Distance")
                        }
                        FactTextField {
                            fact:       _followDistanceMax
                            visible:    maxDistLabel.visible
                        }

                        QGCLabel {
                            id:         maxHeightLabel
                            text:       qsTr("Maximum Height")
                        }
                        FactTextField {
                            fact:       controller.maxheight
                            visible:    maxHeightLabel.visible
                        }

                        QGCLabel {
                            id:         mountOptionsLabel
                            text:       qsTr("Mount Options")
                        }
                        QGCComboBox {
                            id:                     mountOptionsCombo
                            Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 35
                            model:                  rgText
                            onActivated:            _followOptions.rawValue = rgValues[index]

                            property var rgText:    [ qsTr("None"), qsTr("Mount follows target on mode enter") ]
                            property var rgValues:  [ _none, _mountFollowsTarget ]
                        }


                        QGCLabel {
                            text:       qsTr("Point Vehicle")
                            //visible:    !_roverFirmware
                        }
                        QGCComboBox {
                            id:                     pointVehicleCombo
                            Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 35
                            model:                  rgText
                            visible:                !_roverFirmware
                            onActivated:            _followYawBehavior.rawValue = rgValues[index]

                            property var rgText:    [ qsTr("Maintain current vehicle orientation"), qsTr("Point at target location"), qsTr("Same orientation as target"), qsTr("Point at direction of flight") ]
                            property var rgValues:  [ _followYawBehaviorNone, _followYawBehaviorFace, _followYawBehaviorSame, _followYawBehaviorFlight ]
                        }
                    }

                    GridLayout {
                        Layout.fillWidth:   true
                        columns:            2
                        //visible:            !_followMaintain

                        QGCLabel {
                            Layout.columnSpan:  2
                            Layout.alignment:   Qt.AlignHCenter
                            font.bold: true
                            text:               qsTr("Vehicle Offsets")
                        }

                        QGCLabel { text: qsTr("Vehicle Position") }
                        QGCComboBox {
                            id:                 followPositionCombo
                            Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 35
                            model:              [ qsTr("Maintain Current Offsets"), qsTr("Specify Offsets")]

                            onActivated: {
                                if (index == 0) {
                                    _followOffsetX.rawValue = _followOffsetY.rawValue = _followOffsetZ.rawValue = 0
                                    _setUIFromParams()
                                } else {
                                    _setFollowMeParamDefaults()
                                }
                            }
                        }

                        QGCLabel { 
                            id: anglelabel
                            visible:            !_followMaintain
                            Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 15
                            text: qsTr("Angle = ") + Math.round(controller.angle.rawValue) + qsTr(" º") }
                        //FactTextField {
                        //    fact:       controller.angle
                        //    Layout.fillWidth:       true
                        //    onUpdated:  {_setXYOffsetByAngleAndDistance(controller.angle.rawValue, controller.distance.rawValue)
                        //                 _setUIFromParams()}
                        //}
                        Slider {
                            //anchors.left:       parent.left
                            //anchors.right:      parent.right
                            Layout.fillWidth:       true
                            visible:            anglelabel.visible
                            enabled:            !_followMaintain
                            minimumValue:       0
                            maximumValue:       360
                            stepSize:           15
                            tickmarksEnabled:   true
                            value:              controller.angle.rawValue
                            onValueChanged: {
                                // Ignore changes while the page is loading, and in "Maintain Current Offsets"
                                // (slider hidden/disabled): those are the slider clamping itself, not the user.
                                if (!_uiReady || _followMaintain) {
                                    return
                                }
                                controller.angle.rawValue = value
                                _setXYOffsetByAngleAndDistance(controller.angle.rawValue, controller.distance.rawValue)
                            }
                        }


                        QGCLabel { 
                            id:         distLabel
                            visible:            !_followMaintain
                            Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 15
                            text: qsTr("Distance = ") + Math.round(controller.distance.rawValue) + qsTr(" m")
                        }
                        //FactTextField {
                        //    fact:       controller.distance
                        //    Layout.fillWidth:       true
                        //    onUpdated:  {_setXYOffsetByAngleAndDistance(controller.angle.rawValue, controller.distance.rawValue)
                        //                 _setUIFromParams()}
                        //}
                        Slider {
                            //anchors.left:       parent.left
                            //anchors.right:      parent.right
                            Layout.fillWidth:       true
                            visible:            distLabel.visible
                            enabled:            !_followMaintain
                            minimumValue:       0
                            maximumValue:       _distanceSliderMax  // FOLL_DIST_MAX minus safety margin (see _distMaxSafetyFactor)
                            stepSize:           _distanceStep
                            tickmarksEnabled:   true
                            value:              controller.distance.rawValue
                            onValueChanged: {
                                // Ignore changes while the page is loading, and in "Maintain Current Offsets"
                                // (slider hidden/disabled): those are the slider clamping itself, not the user.
                                if (!_uiReady || _followMaintain) {
                                    return
                                }
                                controller.distance.rawValue = value
                                _setXYOffsetByAngleAndDistance(controller.angle.rawValue, controller.distance.rawValue)
                            }
                        }

                        QGCLabel {
                            id:         heightLabel
                            Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 15
                            text: qsTr("Height = ") + Math.round(controller.height.rawValue) + qsTr(" m")
                            visible:    !_roverFirmware && !_followMaintain
                        }
                        //FactTextField {
                        //    fact:       controller.height
                        //    Layout.fillWidth:       true
                        //    visible:    heightLabel.visible
                        //    onUpdated: {_followOffsetZ.rawValue = -controller.height.rawValue
                        //                _setUIFromParams()}
                        //}

                        Slider {
                            //anchors.left:       parent.left
                            //anchors.right:      parent.right
                            Layout.fillWidth:       true
                            visible:            heightLabel.visible
                            enabled:            !_followMaintain
                            minimumValue:       _heightMin
                            maximumValue:       _heightSliderMax    // also limited by FOLL_DIST_MAX safety margin
                            stepSize:           _heightStep
                            tickmarksEnabled:   true
                            value:              controller.height.rawValue
                            onValueChanged: {
                                // Ignore changes while the page is loading, and in "Maintain Current Offsets":
                                // height is 0 there, below the slider minimum, so the slider clamps itself to 20.
                                // Writing that back would set FOLL_OFS_Z = -20.
                                if (!_uiReady || _followMaintain) {
                                    return
                                }
                                controller.height.rawValue = value
                                _followOffsetZ.rawValue = -controller.height.rawValue
                            }
                        }
                    }
                }
            }

            RowLayout {
                id:         offsetSetupLayout
                spacing:    ScreenTools.defaultFontPixelWidth * 15
                visible:    _showOffsetsSetup

                Item {
                    height: ScreenTools.defaultFontPixelWidth * 50
                    width:  height

                    Rectangle {
                        anchors.top:                parent.top
                        anchors.bottom:             parent.bottom
                        anchors.horizontalCenter:   parent.horizontalCenter
                        width:                      3
                        color:                      qgcPal.windowShade
                    }

                    Rectangle {
                        anchors.left:           parent.left
                        anchors.right:          parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        height:                 3
                        color:                  qgcPal.windowShade
                    }

                    //QGCLabel {
                    //    anchors.horizontalCenter:   parent.horizontalCenter
                    //    anchors.topMargin:          parent.height / 4
                    //    anchors.top:                parent.top
                    //    text:                       qsTr("Click in the graphic to change angle")
                    //    opacity:                    0.5
                    //}

                    Image {
                        id:                 gcsIcon
                        anchors.centerIn:   parent
                        source:             "/res/QGCLogoArrow"
                        mipmap:             true
                        antialiasing:       true
                        fillMode:           Image.PreserveAspectFit
                        height:             ScreenTools.defaultFontPixelHeight * 2.5
                        sourceSize.height:  height
                    }

                    Item {
                        id:             vehicleHolder
                        anchors.fill:   parent

                        transform: Rotation {
                            origin.x:       vehicleHolder.width  / 2
                            origin.y:       vehicleHolder.height / 2
                            angle:          controller.angle.rawValue
                        }

                        Image {
                            id:                 vehicleIcon
                            anchors.top:        parent.top
                            anchors.horizontalCenter: parent.horizontalCenter
                            source:             controller.vehicle.vehicleImageOpaque
                            mipmap:             true
                            height:             ScreenTools.defaultFontPixelHeight * 2.5
                            sourceSize.height:  height
                            fillMode:           Image.PreserveAspectFit

                            transform: Rotation {
                                origin.x:       vehicleIcon.width  / 2
                                origin.y:       vehicleIcon.height / 2
                                angle:          _roverFirmware ? 0 :
                                                                 (_followYawBehavior.rawValue == _followYawBehaviorNone ?
                                                                      0 :
                                                                      (_followYawBehavior.rawValue == _followYawBehaviorFace ?
                                                                           180 :
                                                                           -controller.angle.rawValue))
                            }
                        }

                        Rectangle {
                            id:         distanceLine
                            x:          parent.width / 2
                            y:          vehicleIcon.height
                            height:     (parent.height / 2) - (vehicleIcon.height + (gcsIcon.height / 2))
                            width:      2
                            color:      qgcPal.text
                            opacity:    0.4

                            Rectangle {
                                anchors.top:                parent.top
                                anchors.horizontalCenter:   parent.horizontalCenter
                                width:                      ScreenTools.defaultFontPixelWidth * 2
                                height:                     2
                                color:                      qgcPal.text
                            }

                            Rectangle {
                                anchors.bottom:             parent.bottom
                                anchors.horizontalCenter:   parent.horizontalCenter
                                width:                      ScreenTools.defaultFontPixelWidth * 2
                                height:                     2
                                color:                      qgcPal.text
                            }
                        }

                        QGCLabel {
                            id:                 distanceLabel
                            anchors.centerIn:   distanceLine
                            text:               controller.distance.valueString + " " + QGroundControl.unitsConversion.appSettingsHorizontalDistanceUnitsString

                            transform: Rotation {
                                origin.x:       distanceLabel.width  / 2
                                origin.y:       distanceLabel.height / 2
                                angle:          -controller.angle.rawValue
                            }
                        }
                    }

                    //MouseArea {
                    //    anchors.fill: parent
//
                    //    onClicked: {
                    //        // Translate x,y to centered
                    //        var x = mouse.x - (width / 2)
                    //        var y = (height - mouse.y) - (height / 2)
                    //        controller.angle.rawValue = _radiansToHeading(Math.atan2(y, x))
                    //        _setXYOffsetByAngleAndDistance(controller.angle.rawValue, controller.distance.rawValue)
                    //    }
                    //}
                }

                ColumnLayout {
                    Layout.fillHeight:  true
                    spacing:            0
                    visible:            !_roverFirmware

                    Image {
                        id:                 vehicleIconHeight
                        source:             controller.vehicle.vehicleImageOpaque
                        mipmap:             true
                        height:             ScreenTools.defaultFontPixelHeight * 2.5
                        sourceSize.height:  height
                        fillMode:           Image.PreserveAspectFit

                        transform: Rotation {
                            origin.x:       vehicleIconHeight.width  / 2
                            origin.y:       vehicleIconHeight.height / 2
                            angle:          65
                            axis { x: 1; y: 0; z: 0 }
                        }
                    }

                    Item {
                        Layout.alignment:   Qt.AlignHCenter
                        Layout.fillHeight:  true
                        width:              Math.max(ScreenTools.defaultFontPixelWidth * 2, heightValueLabel.width)

                        Rectangle {
                            id:                         heightLine
                            anchors.top:                parent.top
                            anchors.bottom:             parent.bottom
                            anchors.horizontalCenter:   parent.horizontalCenter
                            width:                      2
                            color:                      qgcPal.text
                            opacity:                    0.4

                            Rectangle {
                                anchors.top:                parent.top
                                anchors.horizontalCenter:   parent.horizontalCenter
                                width:                      ScreenTools.defaultFontPixelWidth * 2
                                height:                     2
                                color:                      qgcPal.text
                            }

                            Rectangle {
                                anchors.bottom:             parent.bottom
                                anchors.horizontalCenter:   parent.horizontalCenter
                                width:                      ScreenTools.defaultFontPixelWidth * 2
                                height:                     2
                                color:                      qgcPal.text
                            }
                        }

                        QGCLabel {
                            id:                 heightValueLabel
                            anchors.centerIn:   parent
                            text:               controller.height.valueString + " " + QGroundControl.unitsConversion.appSettingsHorizontalDistanceUnitsString
                        }
                    }

                    Image {
                        id:                 gcsIconGround
                        source:             "/res/QGCLogoArrow"
                        mipmap:             true
                        antialiasing:       true
                        fillMode:           Image.PreserveAspectFit
                        height:             ScreenTools.defaultFontPixelHeight * 2.5
                        sourceSize.height:  height

                        transform: Rotation {
                            origin.x:       vehicleIconHeight.width  / 2
                            origin.y:       vehicleIconHeight.height / 2
                            angle:          65
                            axis { x: 1; y: 0; z: 0 }
                        }
                    }

                    //MissionItemIndexLabel {
                    //    id:                 launchIconHeight
                    //    Layout.alignment:   Qt.AlignHCenter
                    //    label:              qsTr("L")
//
                    //    transform: [
                    //        Scale {
                    //            origin.x:       launchIconHeight.width  / 2
                    //            origin.y:       launchIconHeight.height / 2
                    //            xScale:         1.5
                    //            yScale:         2.5
//
                    //        },
                    //        Rotation {
                    //            origin.x:       launchIconHeight.width  / 2
                    //            origin.y:       launchIconHeight.height / 2
                    //            angle:          75
                    //            axis { x: 1; y: 0; z: 0 }
                    //        } ]
                    //}
                }
            }
        }
    }
}
