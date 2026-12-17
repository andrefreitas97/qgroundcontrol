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

// Offset maths and FOLL_DIST_MAX limits shared with the fly view follow rail
import "qrc:/qml/QGroundControl/FlightDisplay/FollowMath.js" as FollowMath

// Follow Me page, in the app's style:
//  - Follow card: enable switch and write status in its header, target (first seen / specific id),
//    maximum distance and height
//  - Camera & heading card: where the drone points and the gimbal option, each with a plain-language line
//  - an orange card when the vehicle's follow parameters are set in an unsupported way
//  - Position card: keep current / set here; the same circle and height bar as the fly view Follow panel
//    (tap the circle to set the angle), − / + steppers with the rail's steps, the limit in words, presets
// The parameters and the way they are written are the same as before (same functions as the old page).
SetupPage {
    id:             followPage
    pageComponent:  followPageComponent
    pageDescription: qsTr("Follow Me settings. These can be changed in flight.")

    FactPanelController {
        id:         controller
    }

    Component {
        id: followPageComponent

        Item {
            id:     flowLayout
            width:  availableWidth
            height: _twoColumns ? Math.max(leftColumn.height, rightColumn.height) : rightColumn.y + rightColumn.height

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
            property int  _positionIndex:               -1      // Keep current (0) / Set here (1); -1 until loaded
            property bool _followMaintain:              _positionIndex === _followComboMaintainIndex
            property bool _supportedSetup:              true
            property bool _roverFirmware:               controller.roverFirmware
            property bool _showMainSetup:               _followEnabled.rawValue == 1 && _supportedSetup
            property bool _showOffsetsSetup:            _showMainSetup && !_followMaintain
            property bool _waitingForVehicle:           false   // after enabling: until the follow parameters arrive

            // FOLL_DIST_MAX safety margin (see FollowMath.js, shared with the fly view follow rail).
            // ArduPilot marks the follow target invalid when the 3D distance (horizontal + height)
            // between vehicle and target exceeds FOLL_DIST_MAX, so distance and height are limited
            // so that sqrt(distance^2 + height^2) stays below a fraction of it.
            readonly property real _distanceStep:           FollowMath.distanceStep
            readonly property real _heightStep:             FollowMath.heightStep
            readonly property real _heightMin:              FollowMath.heightMin
            property real _distMaxParam:        _followDistanceMax ? _followDistanceMax.rawValue : 0
            property real _safeSlantDistance:   FollowMath.safeSlantDistance(_distMaxParam)
            property real _effectiveHeight:     _roverFirmware ? 0 : controller.height.rawValue
            property real _distanceSliderMax:   FollowMath.distanceMax(_safeSlantDistance, _effectiveHeight)
            property real _heightSliderMax:     FollowMath.heightMax(_safeSlantDistance, controller.distance.rawValue, controller.maxheight.rawValue)

            readonly property int _followYawBehaviorNone:           0
            readonly property int _followYawBehaviorFace:           1
            readonly property int _followYawBehaviorSame:           2
            readonly property int _followYawBehaviorFlight:         3
            readonly property int _none:                            0
            readonly property int _mountFollowsTarget:              1
            readonly property int _followAltitudeTypeAbsolute:      0
            readonly property int _followAltitudeTypeRelative:      1
            readonly property int _followOffsetTypeRelative:        1

            // ---- Look ----
            readonly property color _lime:      "#c2e76b"
            readonly property color _green:     "#40c463"
            readonly property color _orange:    "#ff9f43"
            readonly property color _tealLabel: "#7fb6c1"
            readonly property color _dim:       "#9aa0a6"
            readonly property real  _unit:      ScreenTools.defaultFontPixelHeight
            readonly property real  _gap:       _unit * 0.5
            readonly property real  _rowHeight: _unit * 2
            readonly property real  _comboWidth: ScreenTools.defaultFontPixelWidth * 30
            readonly property bool  _twoColumns: width > ScreenTools.defaultFontPixelWidth * 90
            readonly property real  _leftWidth:  _twoColumns ? (width - _gap) * 0.38 : width
            readonly property real  _rightWidth: _twoColumns ? width - _leftWidth - _gap : width

            // Writes only after the page has finished loading. While it is being created nothing is
            // selected yet and the values are being filled in from the vehicle: those must not be
            // written back (that once set FOLL_OFS_Z = -20, so the page always reopened in "Set here").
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
                var followOffsetOk = _followOffsetType.rawValue == _followOffsetTypeRelative
                var followAltOk = true
                var followYawOk = true
                if (!_roverFirmware) {
                    followAltOk = _followAltitudeType.rawValue == _followAltitudeTypeRelative
                    followYawOk = _followYawBehavior.rawValue == _followYawBehaviorNone || _followYawBehavior.rawValue == _followYawBehaviorFace || _followYawBehavior.rawValue == _followYawBehaviorFlight
                }
                _supportedSetup = followOffsetOk && followAltOk && followYawOk
                return _supportedSetup
            }

            function _setUIFromParams() {
                if (!_followParamsAvailable || !validateSupportedParamSetup()) {
                    return
                }

                if (_followOffsetX.rawValue == 0 && _followOffsetY.rawValue == 0 && _followOffsetZ.rawValue == 0) {
                    _positionIndex = _followComboMaintainIndex
                    controller.distance.rawValue = 0
                    controller.angle.rawValue = 0
                    controller.height.rawValue = 0
                } else {
                    _positionIndex = _followComboSpecifyIndex
                    // Rounded to whole numbers: the offsets come back from the vehicle as float32
                    var polar = FollowMath.polarFromOffsets(_followOffsetX.rawValue, _followOffsetY.rawValue)
                    controller.distance.rawValue = polar.distance
                    controller.angle.rawValue = polar.angle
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

                var mountIndex = -1
                for (var j=0; j<mountOptionsCombo.rgValues.length; j++) {
                    if (mountOptionsCombo.rgValues[j] == _followOptions.rawValue) {
                        mountIndex = j
                        break
                    }
                }
                mountOptionsCombo.currentIndex = mountIndex
            }

            function _setFollowMeParamDefaults() {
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
                var offsets = FollowMath.offsetsFromPolar(headingAngleDegrees, distance)
                _followOffsetX.rawValue = offsets.x
                _followOffsetY.rawValue = offsets.y
            }

            // ---- Changes from the controls (written as the old sliders did) ----
            function _setAngle(angle) {
                if (!_uiReady || _followMaintain) {
                    return
                }
                controller.angle.rawValue = FollowMath.normalizeHeading(angle)
                _setXYOffsetByAngleAndDistance(controller.angle.rawValue, controller.distance.rawValue)
            }
            function _setDistance(distance) {
                if (!_uiReady || _followMaintain) {
                    return
                }
                controller.distance.rawValue = Math.max(0, Math.min(_distanceSliderMax, distance))
                _setXYOffsetByAngleAndDistance(controller.angle.rawValue, controller.distance.rawValue)
            }
            function _setHeight(height) {
                if (!_uiReady || _followMaintain) {
                    return
                }
                controller.height.rawValue = Math.max(_heightMin, Math.min(_heightSliderMax, height))
                _followOffsetZ.rawValue = -controller.height.rawValue
            }

            // Preset name for a heading around you ("" when it isn't one of the presets)
            function _presetName(heading) {
                var h = Math.round(FollowMath.normalizeHeading(heading))
                return h === 180 ? qsTr("Behind") : h === 0 ? qsTr("Front") : h === 270 ? qsTr("Left") : h === 90 ? qsTr("Right") : ""
            }

            // A round scale that fits the value (for the circle and the height bar)
            function _niceRange(value) {
                var steps = [ 10, 20, 30, 50, 100, 150, 200, 300, 500, 1000 ]
                for (var i = 0; i < steps.length; i++) {
                    if (value <= steps[i]) {
                        return steps[i]
                    }
                }
                return Math.ceil(value / 500) * 500
            }

            function _scaled(fact) {
                return fact ? Number(fact.rawValue.toFixed(2)).toString() : ""
            }

            // Metre field without the trailing ".000" (FactTextField shows 3 decimals for these)
            Component {
                id: meterFieldComponent

                Row {
                    spacing: ScreenTools.defaultFontPixelWidth * 0.5

                    readonly property var _fact: parent ? parent.fact : null

                    QGCTextField {
                        anchors.verticalCenter: parent.verticalCenter
                        width:                  ScreenTools.defaultFontPixelWidth * 9
                        text:                   _scaled(parent._fact)
                        inputMethodHints:       Qt.ImhFormattedNumbersOnly
                        onEditingFinished: {
                            var row = parent
                            var v = parseFloat(text.replace(",", "."))
                            if (row._fact && !isNaN(v)) {
                                var raw = Math.round(v * 100) / 100
                                if (row._fact.min !== undefined && raw < row._fact.min) raw = row._fact.min
                                if (row._fact.max !== undefined && raw > row._fact.max) raw = row._fact.max
                                row._fact.rawValue = raw
                            }
                            text = Qt.binding(function() { return _scaled(row._fact) })
                        }
                    }
                    QGCLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        width:                  ScreenTools.defaultFontPixelWidth * 2
                        text:                   "m"
                        color:                  _dim
                    }
                }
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
                    _waitingForVehicle = false
                    validateSupportedParamSetup()
                }
            }

            QGCPalette { id: ggcPal; colorGroupEnabled: true }

            // ==================== Left ====================
            Column {
                id:         leftColumn
                width:      _leftWidth
                spacing:    _gap

                // ---- Follow ----
                SetupCard {
                    id:                 followCard
                    width:              parent.width
                    title:              qsTr("Follow")
                    titleRight:         _followEnabled.rawValue != 1 ? qsTr("OFF") :
                                        _waitingForVehicle ? qsTr("WAITING FOR VEHICLE") :
                                        (controller.vehicle && controller.vehicle.parameterManager.pendingWrites) ? qsTr("SENDING…") : qsTr("APPLIED")
                    titleRightColor:    _followEnabled.rawValue != 1 ? _dim :
                                        (_waitingForVehicle || (controller.vehicle && controller.vehicle.parameterManager.pendingWrites)) ? _lime : _green

                    titleControls: [
                        QGCSwitch {
                            checked:    _followEnabled.rawValue == 1
                            onClicked: {
                                if (checked) {
                                    _followEnabled.rawValue = 1
                                    var missingParameters = [ "FOLL_DIST_MAX", "FOLL_SYSID", "FOLL_OFS_X", "FOLL_OFS_Y", "FOLL_OFS_Z", "FOLL_OFS_TYPE"  ]
                                    if (!_roverFirmware) {
                                        missingParameters.push("FOLL_ALT_TYPE", "FOLL_YAW_BEHAVE")
                                    }
                                    controller.getMissingParameters(missingParameters)
                                    _waitingForVehicle = true
                                } else {
                                    _followEnabled.rawValue = 0
                                }
                                checked = Qt.binding(function() { return _followEnabled.rawValue == 1 })
                            }
                        }
                    ]

                    // Target: the first one seen (SYS ID 0) or a specific MAVLink system id
                    Item {
                        width:      parent.width
                        height:     _rowHeight
                        visible:    _showMainSetup && !!_followSysId
                        QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Target"); color: _tealLabel }
                        Row {
                            anchors.right:          parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing:                -1
                            Repeater {
                                model: [ qsTr("First seen"), qsTr("Specific ID") ]
                                Rectangle {
                                    readonly property bool _selected: _followSysId ? (index === 0 ? _followSysId.rawValue == 0 : _followSysId.rawValue != 0) : false
                                    width:          targetLabel.implicitWidth + ScreenTools.defaultFontPixelWidth * 2
                                    height:         _unit * 1.6
                                    radius:         _unit * 0.2
                                    color:          _selected ? _lime : "#1d1f21"
                                    border.color:   Qt.rgba(1, 1, 1, 0.15)
                                    border.width:   1
                                    QGCLabel {
                                        id:                 targetLabel
                                        anchors.centerIn:   parent
                                        text:               modelData
                                        color:              parent._selected ? "#111111" : "white"
                                        font.bold:          true
                                    }
                                    MouseArea {
                                        anchors.fill:   parent
                                        onClicked: {
                                            if (index === 0) {
                                                _followSysId.rawValue = 0
                                            } else if (_followSysId.rawValue == 0) {
                                                _followSysId.rawValue = 1
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Item {
                        width:      parent.width
                        height:     _rowHeight
                        visible:    _showMainSetup && !!_followSysId && _followSysId.rawValue != 0
                        QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Target system ID"); color: _tealLabel }
                        FactTextField {
                            anchors.right:          parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width:                  ScreenTools.defaultFontPixelWidth * 9
                            fact:                   _followSysId
                        }
                    }
                    Item {
                        width:      parent.width
                        height:     _rowHeight
                        visible:    _showMainSetup && !!_followDistanceMax
                        QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Maximum distance"); color: _tealLabel }
                        Loader {
                            anchors.right:          parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            sourceComponent:        meterFieldComponent
                            property var fact:      _followDistanceMax
                        }
                    }
                    QGCLabel {
                        width:          parent.width
                        visible:        _showMainSetup && !!_followDistanceMax
                        wrapMode:       Text.WordWrap
                        text:           qsTr("Beyond this the drone stops following")
                        color:          _dim
                        font.pointSize: ScreenTools.smallFontPointSize
                    }
                    Item {
                        width:      parent.width
                        height:     _rowHeight
                        visible:    _showMainSetup && !_roverFirmware
                        QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Maximum height"); color: _tealLabel }
                        Loader {
                            anchors.right:          parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            sourceComponent:        meterFieldComponent
                            property var fact:      controller.maxheight
                        }
                    }
                    QGCLabel {
                        width:          parent.width
                        visible:        _followEnabled.rawValue != 1
                        wrapMode:       Text.WordWrap
                        text:           qsTr("Turn Follow Me on to set it up.")
                        color:          _dim
                    }
                }

                // ---- Camera & heading ----
                SetupCard {
                    width:      parent.width
                    title:      qsTr("Camera & heading")
                    visible:    _showMainSetup

                    Item {
                        width:      parent.width
                        height:     pointVehicleComboLabel.height + pointVehicleCombo.height + _unit * 0.2
                        visible:    !_roverFirmware
                        // Label above, selector across the whole card: the option names are long
                        QGCLabel { id: pointVehicleComboLabel; text: qsTr("Drone points"); color: _tealLabel }
                        QGCComboBox {
                            id:                     pointVehicleCombo
                            anchors.top:            pointVehicleComboLabel.bottom
                            anchors.topMargin:      _unit * 0.2
                            width:                  parent.width
                            model:                  rgText
                            onActivated:            _followYawBehavior.rawValue = rgValues[index]

                            property var rgText:    [ qsTr("Maintain current vehicle orientation"), qsTr("Point at target location"), qsTr("Same orientation as target"), qsTr("Point at direction of flight") ]
                            property var rgValues:  [ _followYawBehaviorNone, _followYawBehaviorFace, _followYawBehaviorSame, _followYawBehaviorFlight ]
                        }
                    }
                    QGCLabel {
                        width:          parent.width
                        visible:        !_roverFirmware && pointVehicleCombo.currentIndex >= 0
                        elide:          Text.ElideRight
                        color:          _dim
                        font.pointSize: ScreenTools.smallFontPointSize
                        text:           "→ " + [ qsTr("keeps the heading it has"), qsTr("the nose turns to face you"),
                                                 qsTr("points the same way you face"), qsTr("points where it is flying") ][Math.max(0, pointVehicleCombo.currentIndex)]
                    }

                    Item {
                        width:  parent.width
                        height: mountOptionsComboLabel.height + mountOptionsCombo.height + _unit * 0.2
                        // Label above, selector across the whole card: the option names are long
                        QGCLabel { id: mountOptionsComboLabel; text: qsTr("Gimbal"); color: _tealLabel }
                        QGCComboBox {
                            id:                     mountOptionsCombo
                            anchors.top:            mountOptionsComboLabel.bottom
                            anchors.topMargin:      _unit * 0.2
                            width:                  parent.width
                            model:                  rgText
                            onActivated:            _followOptions.rawValue = rgValues[index]

                            property var rgText:    [ qsTr("None"), qsTr("Mount follows target on mode enter") ]
                            property var rgValues:  [ _none, _mountFollowsTarget ]
                        }
                    }
                    QGCLabel {
                        width:          parent.width
                        visible:        mountOptionsCombo.currentIndex >= 0
                        elide:          Text.ElideRight
                        color:          _dim
                        font.pointSize: ScreenTools.smallFontPointSize
                        text:           "→ " + (mountOptionsCombo.currentIndex === 1 ? qsTr("the camera points at you when Follow starts")
                                                                                       : qsTr("Follow doesn't move the camera"))
                    }
                }

                // ---- Unsupported setup ----
                Rectangle {
                    width:          parent.width
                    height:         unsupportedColumn.height + _unit
                    visible:        _followEnabled.rawValue == 1 && !_supportedSetup
                    radius:         _unit * 0.35
                    color:          Qt.rgba(1, 0.62, 0.26, 0.1)
                    border.color:   _orange
                    border.width:   2

                    Column {
                        id:         unsupportedColumn
                        x:          _unit * 0.5
                        y:          _unit * 0.5
                        width:      parent.width - _unit
                        spacing:    _unit * 0.4

                        QGCLabel {
                            width:      parent.width
                            wrapMode:   Text.WordWrap
                            color:      _orange
                            font.bold:  true
                            text:       qsTr("These Follow settings are not supported here and may give unpredictable results: offsets must be relative to you and heights relative to home.")
                        }
                        QGCButton {
                            text:       qsTr("Reset to supported settings")
                            primary:    true
                            onClicked:  _setFollowMeParamDefaults()
                        }
                    }
                }
            }

            // ==================== Right: position ====================
            Column {
                id:         rightColumn
                x:          _twoColumns ? _leftWidth + _gap : 0
                y:          _twoColumns ? 0 : leftColumn.height + _gap
                width:      _rightWidth
                spacing:    _gap

                SetupCard {
                    width:      parent.width
                    title:      qsTr("Position")
                    visible:    _showMainSetup

                    // Keep current (all offsets 0: ArduPilot keeps the offset it had when Follow started) / Set here
                    Item {
                        width:  parent.width
                        height: _rowHeight
                        QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Drone position"); color: _tealLabel }
                        Row {
                            anchors.right:          parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing:                -1
                            Repeater {
                                model: [ qsTr("Keep current"), qsTr("Set here") ]
                                Rectangle {
                                    readonly property bool _selected: _positionIndex === index
                                    width:          positionLabel.implicitWidth + ScreenTools.defaultFontPixelWidth * 2
                                    height:         _unit * 1.6
                                    radius:         _unit * 0.2
                                    color:          _selected ? _lime : "#1d1f21"
                                    border.color:   Qt.rgba(1, 1, 1, 0.15)
                                    border.width:   1
                                    QGCLabel {
                                        id:                 positionLabel
                                        anchors.centerIn:   parent
                                        text:               modelData
                                        color:              parent._selected ? "#111111" : "white"
                                        font.bold:          true
                                    }
                                    MouseArea {
                                        anchors.fill:   parent
                                        onClicked: {
                                            if (_positionIndex === index) {
                                                return
                                            }
                                            if (index == 0) {
                                                _followOffsetX.rawValue = _followOffsetY.rawValue = _followOffsetZ.rawValue = 0
                                                _setUIFromParams()
                                            } else {
                                                _setFollowMeParamDefaults()
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    QGCLabel {
                        width:          parent.width
                        visible:        _followMaintain
                        wrapMode:       Text.WordWrap
                        color:          _dim
                        font.pointSize: ScreenTools.smallFontPointSize
                        text:           qsTr("The drone keeps the offset it had from you when Follow started.")
                    }

                    // Diagram, with the steppers, presets and limit in a column beside it (the Herelink
                    // screen is wide and short: steppers under the circle took the height it needed)
                    Row {
                        id:         positionRow
                        width:      parent.width
                        spacing:    _unit * 0.5
                        visible:    _showOffsetsSetup

                        // Width of the column beside the circle: a stepper tile (− value +) fits in it
                        readonly property real _sideWidth: _unit * 4.6 + ScreenTools.defaultFontPixelWidth * 12

                        // Circle (top view, you in the middle, front up) and height bar, in a dark box
                        Rectangle {
                            id:             diagramBox
                            width:          parent.width - positionRow._sideWidth - positionRow.spacing
                            height:         diagramRow.height + _unit * 0.4
                            radius:         _unit * 0.4
                            color:          "#1d1f21"
                            border.color:   Qt.rgba(1, 1, 1, 0.08)
                            border.width:   1

                            Row {
                                id:                 diagramRow
                                anchors.centerIn:   parent
                                spacing:            _unit * 0.2

                                Item {
                                    id:     diagram
                                    // As large as the box beside the side column allows (8.5 to 22 lines across)
                                    // and, with two columns, no taller than lets the card fit the page height (the
                                    // rest of the card takes about 7 lines: title, Drone position, margins)
                                    width:  Math.max(_unit * 8.5, Math.min(_unit * 22,
                                                diagramBox.width - (heightBar.visible ? heightBar.width + diagramRow.spacing : 0) - _unit * 0.8,
                                                _twoColumns ? availableHeight - _unit * 7 : Number.MAX_VALUE))
                                    height: width

                                    readonly property real _R:      width / 2 - _unit * 0.6
                                    // The scale fits the set distance (as in the Fly view), so the drone sits well
                                    // out from you; the limit ring is drawn when it falls inside the scale
                                    readonly property real _targetRange: _niceRange(Math.max(10, controller.distance.rawValue * 1.3))
                                    // Animated as in the Fly view: the scale zooms between ranges (the rings spread
                                    // out or close in) and the drone glides to a new distance
                                    property real _range:           _targetRange
                                    property real _shownDistance:   controller.distance.rawValue
                                    Behavior on _range              { NumberAnimation { duration: 450; easing.type: Easing.InOutQuad } }
                                    Behavior on _shownDistance      { NumberAnimation { duration: 250 } }

                                    Rectangle { anchors.centerIn: parent; width: diagram._R * 2; height: 1; color: Qt.rgba(1, 1, 1, 0.1) }
                                    Rectangle { anchors.centerIn: parent; width: 1; height: diagram._R * 2; color: Qt.rgba(1, 1, 1, 0.1) }

                                    // Rings at round distances
                                    Repeater {
                                        model: [ 5, 10, 20, 30, 50, 100, 200, 300, 500 ]
                                        delegate: Item {
                                            anchors.fill:   parent
                                            property real _r: diagram._R * modelData / diagram._range
                                            visible:        modelData < diagram._range && _r > diagram._R * 0.18
                                            Rectangle {
                                                anchors.centerIn:   parent
                                                width:              parent._r * 2
                                                height:             width
                                                radius:             width / 2
                                                color:              "transparent"
                                                border.width:       1
                                                border.color:       Qt.rgba(1, 1, 1, 0.14)
                                            }
                                            QGCLabel {
                                                x:              parent.width / 2 + parent._r * 0.707 + 1
                                                y:              parent.height / 2 - parent._r * 0.707 - height + 1
                                                text:           modelData
                                                color:          Qt.rgba(1, 1, 1, 0.45)
                                                font.pointSize: ScreenTools.smallFontPointSize * 0.85
                                            }
                                        }
                                    }
                                    // Edge and the distance limit (yellow)
                                    Rectangle {
                                        anchors.centerIn:   parent
                                        width:              diagram._R * 2
                                        height:             width
                                        radius:             width / 2
                                        color:              "transparent"
                                        border.width:       1
                                        border.color:       Qt.rgba(1, 1, 1, 0.3)
                                    }
                                    Rectangle {
                                        property real _r:   diagram._R * _distanceSliderMax / diagram._range
                                        anchors.centerIn:   parent
                                        width:              _r * 2
                                        height:             width
                                        radius:             width / 2
                                        visible:            _distanceSliderMax > 0 && _r <= diagram._R
                                        color:              "transparent"
                                        border.width:       1
                                        border.color:       Qt.rgba(1, 0.81, 0.24, 0.6)
                                    }
                                    QGCLabel {
                                        anchors.horizontalCenter:   parent.horizontalCenter
                                        anchors.top:                parent.top
                                        text:                       qsTr("Front")
                                        color:                      Qt.rgba(1, 1, 1, 0.55)
                                        font.pointSize:             ScreenTools.smallFontPointSize
                                    }
                                    QGCLabel {
                                        anchors.right:  parent.right
                                        anchors.bottom: parent.bottom
                                        text:           diagram._targetRange + " m"
                                        color:          Qt.rgba(1, 1, 1, 0.55)
                                        font.pointSize: ScreenTools.smallFontPointSize
                                    }
                                    // You (the target): a person, in the centre
                                    Item {
                                        anchors.centerIn:   parent
                                        width:              _unit * 0.9
                                        height:             _unit * 1.25
                                        Rectangle {
                                            anchors.horizontalCenter:   parent.horizontalCenter
                                            y:                          0
                                            width:                      parent.width * 0.5
                                            height:                     width
                                            radius:                     width / 2
                                            color:                      "white"
                                        }
                                        Rectangle {
                                            anchors.bottom:             parent.bottom
                                            width:                      parent.width
                                            height:                     parent.height * 0.5
                                            radius:                     width * 0.45
                                            color:                      "white"
                                            // Square bottom of the body
                                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.height * 0.4; color: parent.color }
                                        }
                                    }
                                    // The drone: angle around you, distance to scale
                                    Item {
                                        id:             vehicleHolder
                                        anchors.fill:   parent
                                        property real _r: diagram._R * Math.min(1, diagram._shownDistance / diagram._range)
                                        transform: Rotation {
                                            id:         vehicleRotation
                                            origin.x:   vehicleHolder.width / 2
                                            origin.y:   vehicleHolder.height / 2
                                            angle:      controller.angle.rawValue
                                            Behavior on angle { RotationAnimation { duration: 150; direction: RotationAnimation.Shortest } }
                                        }
                                        Rectangle {
                                            x:      vehicleHolder.width / 2 - width / 2
                                            y:      vehicleHolder.height / 2 - vehicleHolder._r
                                            width:  2
                                            height: vehicleHolder._r
                                            color:  Qt.rgba(1, 1, 1, 0.5)
                                        }
                                        // The drone: the vehicle arrow of the map. It points at you when "Drone points"
                                        // is set to point at the target, otherwise up (the way you face)
                                        QGCColoredImage {
                                            width:              _unit * 1.3
                                            height:             width
                                            x:                  vehicleHolder.width / 2 - width / 2
                                            y:                  vehicleHolder.height / 2 - vehicleHolder._r - height / 2
                                            source:             "/qmlimages/vehicleArrowSentinela.svg"
                                            sourceSize.height:  height
                                            fillMode:           Image.PreserveAspectFit
                                            mipmap:             true
                                            color:              _lime
                                            // Undo the holder's rotation, so the arrow keeps pointing up
                                            transform: Rotation { origin.x: _unit * 0.65; origin.y: _unit * 0.65; angle: (!!_followYawBehavior && _followYawBehavior.rawValue == _followYawBehaviorFace) ? 180 : -vehicleRotation.angle }
                                        }
                                    }
                                    // Tap the circle to set the angle (15° steps)
                                    MouseArea {
                                        anchors.fill:   parent
                                        onClicked: {
                                            var dx = mouse.x - width / 2
                                            var dy = height / 2 - mouse.y
                                            if (Math.sqrt(dx * dx + dy * dy) < _unit * 0.8) {
                                                return
                                            }
                                            var heading = FollowMath.normalizeHeading(Math.atan2(dx, dy) * 180 / Math.PI)
                                            _setAngle(Math.round(heading / FollowMath.angleStep) * FollowMath.angleStep)
                                        }
                                    }
                                }

                                // Height bar: set height (lime) and the limit (yellow), above home
                                Item {
                                    id:         heightBar
                                    visible:    !_roverFirmware
                                    width:      _unit * 2.2
                                    height:     diagram.height

                                    readonly property real _targetRange: _niceRange(Math.max(20, _heightSliderMax * 1.15, controller.height.rawValue))
                                    property real _range:           _targetRange
                                    property real _shownHeight:     controller.height.rawValue
                                    Behavior on _range              { NumberAnimation { duration: 450; easing.type: Easing.InOutQuad } }
                                    Behavior on _shownHeight        { NumberAnimation { duration: 250 } }
                                    readonly property real _top:    _unit * 0.9
                                    readonly property real _bottom: height - _unit * 1.9
                                    readonly property real _trackX: width * 0.68
                                    function _y(h) {
                                        return _bottom - (_bottom - _top) * Math.max(0, Math.min(1, h / _range))
                                    }

                                    QGCLabel {
                                        anchors.horizontalCenter:   parent.horizontalCenter
                                        y:                          0
                                        text:                       heightBar._targetRange + " m"
                                        color:                      Qt.rgba(1, 1, 1, 0.55)
                                        font.pointSize:             ScreenTools.smallFontPointSize * 0.85
                                    }
                                    Rectangle {
                                        x:      heightBar._trackX - width / 2
                                        y:      heightBar._top
                                        width:  3
                                        height: heightBar._bottom - heightBar._top
                                        radius: width / 2
                                        color:  Qt.rgba(1, 1, 1, 0.18)
                                    }
                                    Rectangle {
                                        visible:    _heightSliderMax < heightBar._targetRange
                                        x:          heightBar._trackX - _unit * 0.55
                                        y:          heightBar._y(_heightSliderMax)
                                        width:      _unit * 1.1
                                        height:     2
                                        color:      Qt.rgba(1, 0.81, 0.24, 0.8)
                                    }
                                    Rectangle {
                                        width:  _unit * 0.9
                                        height: width
                                        radius: width / 2
                                        x:      heightBar._trackX - width / 2
                                        y:      heightBar._y(heightBar._shownHeight) - height / 2
                                        color:  _lime
                                    }
                                    QGCLabel {
                                        anchors.horizontalCenter:   parent.horizontalCenter
                                        anchors.bottom:             parent.bottom
                                        horizontalAlignment:        Text.AlignHCenter
                                        text:                       qsTr("above\nhome")
                                        color:                      Qt.rgba(1, 1, 1, 0.8)
                                        font.bold:                  true
                                        font.pointSize:             ScreenTools.smallFontPointSize * 0.85
                                        lineHeight:                 0.9
                                    }
                                }
                            }
                        }

                        // Side column: steppers (same steps as the fly view rail) as tiles, presets, limit
                        Column {
                            id:         sideColumn
                            width:      positionRow._sideWidth
                            spacing:    _unit * 0.35

                        Column {
                            id:         stepperTiles
                            width:      parent.width
                            spacing:    _unit * 0.35

                            Repeater {
                                model: [ "angle", "distance", "height" ]

                                Rectangle {
                                    id:         stepTile
                                    visible:    modelData !== "height" || !_roverFirmware
                                    width:      stepperTiles.width
                                    height:     tileCol.height + _unit * 0.5
                                    radius:     _unit * 0.3
                                    color:      "#1d1f21"

                                    readonly property string _key: modelData

                                    Column {
                                        id:         tileCol
                                        x:          _unit * 0.4
                                        y:          _unit * 0.25
                                        width:      parent.width - _unit * 0.8
                                        spacing:    _unit * 0.2

                                        QGCLabel {
                                            text:               (stepTile._key === "angle" ? qsTr("Angle") : stepTile._key === "distance" ? qsTr("Distance") : qsTr("Height")).toUpperCase()
                                            color:              _tealLabel
                                            font.bold:          true
                                            font.pointSize:     ScreenTools.smallFontPointSize
                                            font.letterSpacing: 1
                                        }
                                        Item {
                                            width:  parent.width
                                            height: _unit * 1.8

                                            Repeater {
                                                model: [ -1, 1 ]
                                                Rectangle {
                                                    x:              modelData < 0 ? 0 : parent.width - width
                                                    width:          _unit * 1.9
                                                    height:         parent.height
                                                    radius:         _unit * 0.35
                                                    color:          stepMouse.pressed ? Qt.rgba(1, 1, 1, 0.15) : "#2a2c2f"
                                                    border.color:   Qt.rgba(1, 1, 1, 0.18)
                                                    border.width:   1
                                                    // − / + drawn (no font glyphs)
                                                    Rectangle { anchors.centerIn: parent; width: _unit * 0.7; height: 2; color: "white" }
                                                    Rectangle { anchors.centerIn: parent; width: 2; height: _unit * 0.7; color: "white"; visible: modelData > 0 }
                                                    MouseArea {
                                                        id:             stepMouse
                                                        anchors.fill:   parent
                                                        onClicked: {
                                                            if (stepTile._key === "angle") {
                                                                _setAngle(controller.angle.rawValue + modelData * FollowMath.angleStep)
                                                            } else if (stepTile._key === "distance") {
                                                                _setDistance(controller.distance.rawValue + modelData * _distanceStep)
                                                            } else {
                                                                _setHeight(controller.height.rawValue + modelData * _heightStep)
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                            QGCLabel {
                                                anchors.centerIn:   parent
                                                width:              parent.width - _unit * 4.0
                                                horizontalAlignment: Text.AlignHCenter
                                                elide:              Text.ElideRight
                                                color:              _lime
                                                font.bold:          true
                                                font.pointSize:     ScreenTools.mediumFontPointSize
                                                text: {
                                                    if (stepTile._key === "angle") {
                                                        var name = _presetName(controller.angle.rawValue)
                                                        return name !== "" ? name : Math.round(controller.angle.rawValue) + "°"
                                                    }
                                                    return Math.round(stepTile._key === "distance" ? controller.distance.rawValue : controller.height.rawValue) + " m"
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }


                        // Presets, two by two
                        Grid {
                            width:      parent.width
                            columns:    2
                            spacing:    _unit * 0.2
                            Repeater {
                                model: [
                                    { heading: 180, label: qsTr("Behind") },
                                    { heading: 0,   label: qsTr("Front") },
                                    { heading: 270, label: qsTr("Left") },
                                    { heading: 90,  label: qsTr("Right") }
                                ]
                                delegate: Rectangle {
                                    property bool _selected: Math.round(controller.angle.rawValue) === modelData.heading
                                    width:          (sideColumn.width - _unit * 0.2) / 2
                                    height:         _unit * 1.7
                                    radius:         _unit * 0.25
                                    color:          _selected ? _lime : (presetMouse.pressed ? Qt.rgba(1, 1, 1, 0.15) : "#1d1f21")
                                    border.width:   1
                                    border.color:   Qt.rgba(1, 1, 1, 0.15)
                                    QGCLabel {
                                        anchors.centerIn:   parent
                                        text:               modelData.label
                                        color:              parent._selected ? "#111111" : "white"
                                        font.bold:          true
                                    }
                                    MouseArea {
                                        id:             presetMouse
                                        anchors.fill:   parent
                                        onClicked:      _setAngle(modelData.heading)
                                    }
                                }
                            }
                        }

                        QGCLabel {
                            width:          parent.width
                            wrapMode:       Text.WordWrap
                            color:          _dim
                            font.pointSize: ScreenTools.smallFontPointSize
                            text: (_roverFirmware ? qsTr("Max %1 m away").arg(Math.round(_distanceSliderMax))
                                                  : qsTr("Max %1 m away at %2 m height").arg(Math.round(_distanceSliderMax)).arg(Math.round(controller.height.rawValue)))
                                  + (_distMaxParam > 0 ? " " + qsTr("(Maximum distance %1 m).").arg(Math.round(_distMaxParam)) : ".")
                                  + (_roverFirmware ? "" : " " + qsTr("Heights are above take-off."))
                        }
                        QGCLabel {
                            width:          parent.width
                            wrapMode:       Text.WordWrap
                            text:           qsTr("Tap the circle to set the angle.")
                            color:          _dim
                            font.pointSize: ScreenTools.smallFontPointSize
                        }
                        }
                    }

                }
            }
        }
    }
}
