/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick              2.3
import QtQuick.Controls     1.2
import QtGraphicalEffects   1.0
import QtQuick.Layouts      1.2

import QGroundControl               1.0
import QGroundControl.FactSystem    1.0
import QGroundControl.FactControls  1.0
import QGroundControl.Palette       1.0
import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0

// Safety page, in the app's style. For copters: Battery failsafe, Failsafe and GeoFence cards on the left;
// Return to launch (with a drawing of the return that follows the values) and Arming checks on the right.
// Same parameters as before; the threshold fields (battery voltage / mAh, throttle PWM) are not on this page.
// RTL altitudes, descent speed and loiter time are shown in m, m/s and s and saved in ArduPilot's cm, cm/s
// and ms. As before, the loiter / final stage rows and the arming checks show in Advanced Mode only.
// Planes and rovers keep their previous sections. Changeable while armed and flying.
SetupPage {
    id:             safetyPage
    pageComponent:  safetyPageComponent
    pageDescription: qsTr("Failsafes, geofence and return home. These can be changed in flight.")

    Component {
        id: safetyPageComponent

        Item {
            id:     flowLayout
            width:  availableWidth
            height: _twoColumns ? Math.max(leftColumn.height, rightColumn.height) : rightColumn.y + rightColumn.height

            FactPanelController { id: controller; }

            QGCPalette { id: ggcPal; colorGroupEnabled: true }

            property Fact _batt1Monitor:                    controller.getParameterFact(-1, "BATT_MONITOR")
            property bool _batt1MonitorEnabled:             _batt1Monitor.rawValue !== 0
            property bool _batt1ParamsAvailable:            controller.parameterExists(-1, "BATT_CAPACITY")
            property Fact _failsafeBatt1LowAct:             controller.getParameterFact(-1, "BATT_FS_LOW_ACT", false /* reportMissing */)
            property Fact _failsafeBatt1CritAct:            controller.getParameterFact(-1, "BATT_FS_CRT_ACT", false /* reportMissing */)

            property Fact _failsafeGCSEnable:               controller.getParameterFact(-1, "FS_GCS_ENABLE", false /* reportMissing */)
            property Fact _failsafeThrEnable:               controller.getParameterFact(-1, "FS_THR_ENABLE", false /* reportMissing */)
            property Fact _failsafeCrashCheck:              controller.getParameterFact(-1, "FS_CRASH_CHECK", false /* reportMissing */)

            property Fact _fenceAction: controller.getParameterFact(-1, "FENCE_ACTION", false /* reportMissing */)
            property Fact _fenceAltMax: controller.getParameterFact(-1, "FENCE_ALT_MAX", false /* reportMissing */)
            property Fact _fenceEnable: controller.getParameterFact(-1, "FENCE_ENABLE", false /* reportMissing */)
            property Fact _fenceMargin: controller.getParameterFact(-1, "FENCE_MARGIN", false /* reportMissing */)
            property Fact _fenceRadius: controller.getParameterFact(-1, "FENCE_RADIUS", false /* reportMissing */)
            property Fact _fenceType:   controller.getParameterFact(-1, "FENCE_TYPE", false /* reportMissing */)

            readonly property int _maxAltitudeFenceBitMask: 1
            readonly property int _circleFenceBitMask:      2
            readonly property int _polygonFenceBitMask:     4

            property Fact _landSpeedFact:   controller.getParameterFact(-1, "LAND_SPEED", false /* reportMissing */)
            property Fact _rtlAltFact:      controller.getParameterFact(-1, "RTL_ALT", false /* reportMissing */)
            property Fact _rtlLoitTimeFact: controller.getParameterFact(-1, "RTL_LOIT_TIME", false /* reportMissing */)
            property Fact _rtlAltFinalFact: controller.getParameterFact(-1, "RTL_ALT_FINAL", false /* reportMissing */)

            property Fact _armingCheck: controller.getParameterFact(-1, "ARMING_CHECK")

            property real _margins:         ScreenTools.defaultFontPixelHeight
            property real _innerMargin:     _margins / 2
            property bool _showIcon:        !ScreenTools.isTinyScreen
            property bool _roverFirmware:   controller.parameterExists(-1, "MODE1") // This catches all usage of ArduRover firmware vehicle types: Rover, Boat...
            property bool _copter:          controller.vehicle.multiRotor
            property bool _advanced:        QGroundControl.corePlugin.showAdvancedUI

            property string _restartRequired: qsTr("Requires vehicle reboot")

            readonly property color _lime:      "#c2e76b"
            readonly property color _orange:    "#ff9f43"
            readonly property color _tealLabel: "#7fb6c1"
            readonly property color _dim:       "#9aa0a6"
            readonly property real  _gap:       ScreenTools.defaultFontPixelHeight * 0.5
            readonly property real  _rowHeight: ScreenTools.defaultFontPixelHeight * 2
            readonly property real  _fieldWidth: ScreenTools.defaultFontPixelWidth * 12
            readonly property real  _comboWidth: ScreenTools.defaultFontPixelWidth * 24
            readonly property bool  _twoColumns: width > ScreenTools.defaultFontPixelWidth * 90
            readonly property real  _columnWidth: _twoColumns ? (width - _gap) / 2 : width

            // Arming checks off (when "All" is off), for the warning
            property int  _armingChecksOff: {
                if (!_armingCheck || (_armingCheck.value & 1)) {
                    return 0
                }
                var n = 0
                for (var i = 1; i < _armingCheck.bitmaskValues.length; i++) {
                    if (!(_armingCheck.value & _armingCheck.bitmaskValues[i])) {
                        n++
                    }
                }
                return n
            }

            // What the drone does, in plain words, for a battery failsafe action
            function _actionText(fact) {
                if (!fact) {
                    return ""
                }
                var a = fact.enumStringValue
                if (a.indexOf("None") === 0)            return qsTr("only a warning")
                if (a.indexOf("Terminate") >= 0)        return qsTr("motors stop: the drone falls")
                if (a.indexOf("DO_LAND_START") >= 0)    return qsTr("flies the mission's landing, or returns home")
                if (a.indexOf("SmartRTL") >= 0)         return a.indexOf("Land") >= 0 ? qsTr("flies back along its path, or lands") : qsTr("flies back along its path, or returns home")
                if (a.indexOf("Brake") >= 0)            return qsTr("brakes, or lands")
                if (a.indexOf("RTL") >= 0)              return qsTr("returns home")
                if (a.indexOf("Land") >= 0)             return qsTr("lands where it is")
                return a
            }

            // ArduPilot keeps these in cm, cm/s and ms: shown here in m, m/s and s, converted on save
            function _scaled(fact, scale) {
                return fact ? Number((fact.rawValue / scale).toFixed(2)).toString() : ""
            }

            // Text field for a parameter shown in another unit (value = parameter / scale)
            Component {
                id: scaledFieldComponent

                Row {
                    spacing: ScreenTools.defaultFontPixelWidth * 0.5

                    readonly property var    _fact:  parent ? parent.fact  : null
                    readonly property real   _scale: parent ? parent.factScale : 1
                    readonly property string _unit:  parent ? parent.unit  : ""

                    QGCTextField {
                        id:                     scaledField
                        anchors.verticalCenter: parent.verticalCenter
                        width:                  _fieldWidth * 0.75
                        text:                   _scaled(parent._fact, parent._scale)
                        inputMethodHints:       Qt.ImhFormattedNumbersOnly
                        onEditingFinished: {
                            var row = parent
                            var v = parseFloat(text.replace(",", "."))
                            if (row._fact && !isNaN(v)) {
                                // cm / ms parameters are whole numbers; metre ones keep up to 2 decimals
                                var raw = row._scale > 1 ? Math.round(v * row._scale) : Math.round(v * 100) / 100
                                if (row._fact.min !== undefined && raw < row._fact.min) raw = row._fact.min
                                if (row._fact.max !== undefined && raw > row._fact.max) raw = row._fact.max
                                row._fact.value = raw
                            }
                            text = Qt.binding(function() { return _scaled(row._fact, row._scale) })
                        }
                    }
                    QGCLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        width:                  ScreenTools.defaultFontPixelWidth * 3
                        text:                   parent._unit
                        color:                  _dim
                    }
                }
            }

            // FENCE_TYPE bit on / off (as the checkboxes before)
            function _setFenceBit(mask, on) {
                if (on) {
                    _fenceType.rawValue |= mask
                } else {
                    _fenceType.value &= ~mask
                }
            }

            // Row: label on the left, control on the right
            Component {
                id: restartRequiredComponent

                Item {
                    width:  parent ? parent.width : 0
                    height: _rowHeight
                    QGCLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        text:                   _restartRequired
                        color:                  _orange
                        font.bold:              true
                    }
                    QGCButton {
                        anchors.right:          parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text:                   qsTr("Reboot vehicle")
                        primary:                true
                        onClicked:              controller.vehicle.rebootVehicle()
                    }
                }
            }

            Component {
                id: planeGeneralFS

                Column {
                    spacing: _margins / 2

                    property Fact _failsafeThrEnable:   controller.getParameterFact(-1, "THR_FAILSAFE")
                    property Fact _failsafeThrValue:    controller.getParameterFact(-1, "THR_FS_VALUE")
                    property Fact _failsafeGCSEnable:   controller.getParameterFact(-1, "FS_GCS_ENABLE")

                    QGCLabel {
                        text:       qsTr("Failsafe Triggers")
                        font.family: ScreenTools.demiboldFontFamily
                    }

                    Rectangle {
                        width:  fsColumn.x + fsColumn.width + _margins
                        height: fsColumn.y + fsColumn.height + _margins
                        color:  qgcPal.windowShade

                        ColumnLayout {
                            id:                 fsColumn
                            anchors.margins:    _margins
                            anchors.left:       parent.left
                            anchors.top:        parent.top

                            RowLayout {
                                QGCCheckBox {
                                    id:                 throttleEnableCheckBox
                                    text:               qsTr("Throttle PWM threshold:")
                                    checked:            _failsafeThrEnable.value === 1

                                    onClicked: _failsafeThrEnable.value = (checked ? 1 : 0)
                                }

                                FactTextField {
                                    fact:               _failsafeThrValue
                                    showUnits:          true
                                    enabled:            throttleEnableCheckBox.checked
                                }
                            }

                            QGCCheckBox {
                                text:       qsTr("GCS failsafe")
                                checked:    _failsafeGCSEnable.value != 0
                                onClicked:  _failsafeGCSEnable.value = checked ? 1 : 0
                            }
                        }
                    } // Rectangle - Failsafe trigger settings
                } // Column - Failsafe trigger settings
            }
            Component {
                id: roverGeneralFS

                Column {
                    spacing: _margins / 2

                    property Fact _failsafeGCSEnable:   controller.getParameterFact(-1, "FS_GCS_ENABLE")
                    property Fact _failsafeThrEnable:   controller.getParameterFact(-1, "FS_THR_ENABLE")
                    property Fact _failsafeThrValue:    controller.getParameterFact(-1, "FS_THR_VALUE")
                    property Fact _failsafeAction:      controller.getParameterFact(-1, "FS_ACTION")
                    property Fact _failsafeCrashCheck:  controller.getParameterFact(-1, "FS_CRASH_CHECK")

                    QGCLabel {
                        id:         failsafeLabel
                        text:       qsTr("Failsafe Triggers")
                        font.family: ScreenTools.demiboldFontFamily
                    }

                    Rectangle {
                        id:     failsafeSettings
                        width:  fsGrid.x + fsGrid.width + _margins
                        height: fsGrid.y + fsGrid.height + _margins
                        color:  ggcPal.windowShade

                        GridLayout {
                            id:                 fsGrid
                            anchors.margins:    _margins
                            anchors.left:       parent.left
                            anchors.top:        parent.top
                            columns:            2

                            QGCLabel { text: qsTr("Ground Station failsafe:") }
                            FactComboBox {
                                Layout.fillWidth:   true
                                fact:               _failsafeGCSEnable
                                indexModel:         false
                            }

                            QGCLabel { text: qsTr("Throttle failsafe:") }
                            FactComboBox {
                                Layout.fillWidth:   true
                                fact:               _failsafeThrEnable
                                indexModel:         false
                            }

                            QGCLabel { text: qsTr("PWM threshold:") }
                            FactTextField {
                                Layout.fillWidth:   true
                                fact:               _failsafeThrValue
                            }

                            QGCLabel { text: qsTr("Failsafe Crash Check:") }
                            FactComboBox {
                                Layout.fillWidth:   true
                                fact:               _failsafeCrashCheck
                                indexModel:         false
                            }
                        }
                    } // Rectangle - Failsafe Settings
                } // Column - Failsafe Settings
            }
            Component {
                id: planeRTL

                Column {
                    spacing: _margins / 2

                    property Fact _rtlAltFact: controller.getParameterFact(-1, "ALT_HOLD_RTL")

                    QGCLabel {
                        text:           qsTr("Return to Launch")
                        font.family:    ScreenTools.demiboldFontFamily
                    }

                    Rectangle {
                        width:  rltAltField.x + rltAltField.width + _margins
                        height: rltAltField.y + rltAltField.height + _margins
                        color:  qgcPal.windowShade

                        QGCRadioButton {
                            id:                 returnAtCurrentRadio
                            anchors.margins:    _margins
                            anchors.left:       parent.left
                            anchors.top:        parent.top
                            text:               qsTr("Return at current altitude")
                            checked:            _rtlAltFact.value < 0

                            onClicked: _rtlAltFact.value = -1
                        }

                        QGCRadioButton {
                            id:                 returnAltRadio
                            anchors.topMargin:  _margins / 2
                            anchors.left:       returnAtCurrentRadio.left
                            anchors.top:        returnAtCurrentRadio.bottom
                            text:               qsTr("Return at specified altitude:")
                            checked:            _rtlAltFact.value >= 0

                            onClicked: _rtlAltFact.value = 10000
                        }

                        FactTextField {
                            id:                 rltAltField
                            anchors.leftMargin: _margins
                            anchors.left:       returnAltRadio.right
                            anchors.baseline:   returnAltRadio.baseline
                            fact:               _rtlAltFact
                            showUnits:          true
                            enabled:            returnAltRadio.checked
                        }
                    } // Rectangle - RTL Settings
                } // Column - RTL Settings
            }

            // ==================== Left ====================
            Column {
                id:         leftColumn
                width:      _columnWidth
                spacing:    _gap

                // ---- Battery failsafe ----
                SetupCard {
                    width:      parent.width
                    title:      qsTr("Battery failsafe")
                    visible:    _batt1MonitorEnabled

                    Loader {
                        width:              parent.width
                        sourceComponent:    _batt1ParamsAvailable ? undefined : restartRequiredComponent
                        visible:            !_batt1ParamsAvailable
                    }

                    Repeater {
                        model: _batt1ParamsAvailable ? [
                            { label: qsTr("Low battery"),       which: "low",  when: qsTr("Battery low") },
                            { label: qsTr("Critical battery"),  which: "crit", when: qsTr("Battery critical") }
                        ] : []

                        Column {
                            width:      parent.width
                            visible:    !!_fact

                            readonly property var _fact: modelData.which === "low" ? _failsafeBatt1LowAct : _failsafeBatt1CritAct

                            Item {
                                width:  parent.width
                                height: _rowHeight
                                QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: modelData.label; color: _tealLabel }
                                FactComboBox {
                                    anchors.right:          parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width:                  Math.min(_comboWidth, parent.width * 0.6)
                                    fact:                   parent.parent._fact
                                    indexModel:             false
                                }
                            }
                            QGCLabel {
                                width:          parent.width
                                text:           "→ " + modelData.when + ": " + _actionText(parent._fact)
                                color:          _dim
                                font.pointSize: ScreenTools.smallFontPointSize
                                elide:          Text.ElideRight
                            }
                        }
                    }
                }

                // ---- Failsafe (copter) ----
                SetupCard {
                    width:      parent.width
                    title:      qsTr("Failsafe")
                    visible:    _copter

                    Item {
                        width:      parent.width
                        height:     _rowHeight
                        visible:    !!_failsafeGCSEnable
                        QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Ground station lost"); color: _tealLabel }
                        FactComboBox {
                            anchors.right:          parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width:                  Math.min(_comboWidth, parent.width * 0.6)
                            fact:                   _failsafeGCSEnable
                            indexModel:             false
                        }
                    }
                    Item {
                        width:      parent.width
                        height:     _rowHeight
                        visible:    !!_failsafeThrEnable
                        QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("RC signal lost"); color: _tealLabel }
                        QGCComboBox {
                            anchors.right:          parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width:                  Math.min(_comboWidth, parent.width * 0.6)
                            model:                  [qsTr("Disabled"),
                                                    qsTr("Always RTL"),
                                                    qsTr("Continue with Mission in Auto Mode"),
                                                    qsTr("Always Land"),
                                                    qsTr("Always SmartRTL or RTL"),
                                                    qsTr("Always SmartRTL or Land"),
                                                    qsTr("Auto DO_LAND_START or RTL"),
                                                    qsTr("Always Brake or Land")]
                            currentIndex:           _failsafeThrEnable ? _failsafeThrEnable.value : 0
                            onActivated:            _failsafeThrEnable.value = index
                        }
                    }
                    Item {
                        width:      parent.width
                        height:     _rowHeight
                        visible:    !!_failsafeCrashCheck
                        QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Crash check"); color: _tealLabel }
                        FactComboBox {
                            anchors.right:          parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width:                  Math.min(_comboWidth, parent.width * 0.6)
                            fact:                   _failsafeCrashCheck
                            indexModel:             false
                        }
                    }
                }

                // ---- GeoFence (copter) ----
                SetupCard {
                    width:      parent.width
                    title:      qsTr("GeoFence")
                    visible:    _copter && !!_fenceEnable
                    titleRight: _fenceEnable && _fenceEnable.rawValue ? qsTr("ON") : qsTr("OFF")
                    titleRightColor: _fenceEnable && _fenceEnable.rawValue ? "#40c463" : _dim

                    Item {
                        width:  parent.width
                        height: _rowHeight
                        QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Fence"); color: _tealLabel }
                        QGCSwitch {
                            anchors.right:          parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            checked:                _fenceEnable ? _fenceEnable.rawValue != 0 : false
                            onClicked: {
                                _fenceEnable.rawValue = checked ? 1 : 0
                                checked = Qt.binding(function() { return _fenceEnable ? _fenceEnable.rawValue != 0 : false })
                            }
                        }
                    }

                    // The fence types (FENCE_TYPE bits) with their limits
                    Column {
                        width:      parent.width
                        enabled:    _fenceEnable && _fenceEnable.rawValue != 0
                        opacity:    enabled ? 1 : 0.4

                        Repeater {
                            model: [
                                { label: qsTr("Maximum altitude"),         mask: 1, field: "alt" },
                                { label: qsTr("Circle around home"),       mask: 2, field: "radius" },
                                { label: qsTr("Circles and polygons"),     mask: 4, field: "" }
                            ]

                            Item {
                                width:  parent.width
                                height: _rowHeight

                                readonly property bool _on: _fenceType ? (_fenceType.rawValue & modelData.mask) != 0 : false

                                QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: modelData.label; color: _tealLabel }
                                Row {
                                    anchors.right:          parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing:                ScreenTools.defaultFontPixelWidth
                                    Loader {
                                        anchors.verticalCenter: parent.verticalCenter
                                        sourceComponent:        scaledFieldComponent
                                        visible:                modelData.field !== "" && parent.parent._on
                                        property var    fact:   modelData.field === "alt" ? _fenceAltMax : _fenceRadius
                                        property real   factScale: 1
                                        property string unit:   "m"
                                    }
                                    QGCSwitch {
                                        anchors.verticalCenter: parent.verticalCenter
                                        checked:                parent.parent._on
                                        onClicked: {
                                            _setFenceBit(modelData.mask, checked)
                                            checked = Qt.binding(function() { return _fenceType ? (_fenceType.rawValue & modelData.mask) != 0 : false })
                                        }
                                    }
                                }
                            }
                        }

                        Item {
                            width:  parent.width
                            height: _rowHeight
                            QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("On breach"); color: _tealLabel }
                            FactComboBox {
                                anchors.right:          parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width:                  Math.min(_comboWidth, parent.width * 0.6)
                                fact:                   _fenceAction
                            }
                        }
                        Item {
                            width:  parent.width
                            height: _rowHeight
                            QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Fence margin"); color: _tealLabel }
                            // (FactTextField would show 3 decimals: ArduPilot gives no increment for this parameter)
                            Loader {
                                anchors.right:          parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                sourceComponent:        scaledFieldComponent
                                property var    fact:   _fenceMargin
                                property real   factScale: 1
                                property string unit:   "m"
                            }
                        }
                    }
                }

                // Planes and rovers: their previous sections
                Loader { sourceComponent: controller.vehicle.fixedWing ? planeGeneralFS : undefined }
                Loader { sourceComponent: _roverFirmware ? roverGeneralFS : undefined }
            }

            // ==================== Right ====================
            Column {
                id:         rightColumn
                x:          _twoColumns ? _columnWidth + _gap : 0
                y:          _twoColumns ? 0 : leftColumn.height + _gap
                width:      _columnWidth
                spacing:    _gap

                // ---- Return to launch ----
                SetupCard {
                    width:      parent.width
                    title:      qsTr("Return to launch")
                    visible:    controller.vehicle.multiRotor

                    Item {
                        width:  parent.width
                        height: _rowHeight
                        QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Return altitude"); color: _tealLabel }
                        Row {
                            anchors.right:          parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing:                -1
                            Repeater {
                                model: [ qsTr("Current"), qsTr("Set") ]
                                Rectangle {
                                    readonly property bool _selected: index === 0 ? _rtlAltFact.value == 0 : _rtlAltFact.value != 0
                                    width:          rtlAltLabel.implicitWidth + ScreenTools.defaultFontPixelWidth * 2
                                    height:         ScreenTools.defaultFontPixelHeight * 1.6
                                    radius:         ScreenTools.defaultFontPixelHeight * 0.2
                                    color:          _selected ? _lime : "#1d1f21"
                                    border.color:   Qt.rgba(1, 1, 1, 0.15)
                                    border.width:   1
                                    QGCLabel {
                                        id:                 rtlAltLabel
                                        anchors.centerIn:   parent
                                        text:               modelData
                                        color:              parent._selected ? "#111111" : "white"
                                        font.bold:          true
                                    }
                                    MouseArea {
                                        anchors.fill:   parent
                                        onClicked: {
                                            if (index === 0) {
                                                _rtlAltFact.value = 0
                                            } else if (_rtlAltFact.value == 0) {
                                                _rtlAltFact.value = 3000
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
                        visible:    _rtlAltFact.value != 0
                        QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Altitude"); color: _tealLabel }
Loader {
                            anchors.right:          parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            sourceComponent:        scaledFieldComponent
                            property var    fact:   _rtlAltFact
                            property real   factScale: 100
                            property string unit:   "m"
                        }
                    }
                    Item {
                        width:      parent.width
                        height:     _rowHeight
                        visible:    _advanced
                        QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Loiter above home"); color: _tealLabel }
                        Row {
                            anchors.right:          parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing:                ScreenTools.defaultFontPixelWidth
                            QGCSwitch {
                                anchors.verticalCenter: parent.verticalCenter
                                checked:                _rtlLoitTimeFact.value > 0
                                onClicked: {
                                    // RTL_LOIT_TIME is in ms: 5 s when switched on (stock wrote 60, i.e. 0.06 s)
                                    _rtlLoitTimeFact.value = (checked ? 5000 : 0)
                                    checked = Qt.binding(function() { return _rtlLoitTimeFact.value > 0 })
                                }
                            }
                            Loader {
                                anchors.verticalCenter: parent.verticalCenter
                                sourceComponent:        scaledFieldComponent
                                visible:                _rtlLoitTimeFact.value > 0
                                property var    fact:   _rtlLoitTimeFact
                                property real   factScale: 1000
                                property string unit:   "s"
                            }
                        }
                    }
                    Item {
                        width:      parent.width
                        height:     _rowHeight
                        visible:    _advanced
                        QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Then"); color: _tealLabel }
                        Row {
                            anchors.right:          parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing:                -1
                            Repeater {
                                model: [ qsTr("Land"), qsTr("Hover") ]
                                Rectangle {
                                    readonly property bool _selected: index === 0 ? _rtlAltFinalFact.value == 0 : _rtlAltFinalFact.value != 0
                                    width:          thenLabel.implicitWidth + ScreenTools.defaultFontPixelWidth * 2
                                    height:         ScreenTools.defaultFontPixelHeight * 1.6
                                    radius:         ScreenTools.defaultFontPixelHeight * 0.2
                                    color:          _selected ? _lime : "#1d1f21"
                                    border.color:   Qt.rgba(1, 1, 1, 0.15)
                                    border.width:   1
                                    QGCLabel {
                                        id:                 thenLabel
                                        anchors.centerIn:   parent
                                        text:               modelData
                                        color:              parent._selected ? "#111111" : "white"
                                        font.bold:          true
                                    }
                                    MouseArea {
                                        anchors.fill:   parent
                                        onClicked: {
                                            if (index === 0) {
                                                _rtlAltFinalFact.value = 0
                                            } else if (_rtlAltFinalFact.value == 0) {
                                                _rtlAltFinalFact.value = (_rtlAltFact.value != 0 ? _rtlAltFact.value : 1000)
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
                        visible:    _advanced && _rtlAltFinalFact.value == 0
                        QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Descent speed"); color: _tealLabel }
Loader {
                            anchors.right:          parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            sourceComponent:        scaledFieldComponent
                            property var    fact:   _landSpeedFact
                            property real   factScale: 100
                            property string unit:   "m/s"
                        }
                    }
                    Item {
                        width:      parent.width
                        height:     _rowHeight
                        visible:    _advanced && _rtlAltFinalFact.value != 0
                        QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Hover altitude"); color: _tealLabel }
Loader {
                            anchors.right:          parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            sourceComponent:        scaledFieldComponent
                            property var    fact:   _rtlAltFinalFact
                            property real   factScale: 100
                            property string unit:   "m"
                        }
                    }

                    // Drawing of the return: climb (or stay) at the return altitude, fly home, loiter, then land or hover
                    Item {
                        id:     rtlDrawing
                        width:  parent.width
                        height: ScreenTools.defaultFontPixelHeight * 5.5

                        readonly property real _left:   ScreenTools.defaultFontPixelWidth * 2
                        readonly property real _right:  width - ScreenTools.defaultFontPixelWidth * 12
                        readonly property real _top:    ScreenTools.defaultFontPixelHeight * 1.3
                        readonly property real _ground: height - ScreenTools.defaultFontPixelHeight * 0.8
                        readonly property bool _loiter: _rtlLoitTimeFact.value > 0
                        readonly property bool _hover:  _rtlAltFinalFact.value != 0
                        readonly property real _hoverY: _top + (_ground - _top) * 0.6

                        // climb
                        Rectangle { x: rtlDrawing._left - 1; y: rtlDrawing._top; width: 2; height: rtlDrawing._ground - rtlDrawing._top; color: _rtlAltFact.value != 0 ? _lime : Qt.rgba(0.76, 0.906, 0.42, 0.35) }
                        // fly home
                        Rectangle { x: rtlDrawing._left; y: rtlDrawing._top - 1; width: rtlDrawing._right - rtlDrawing._left; height: 2; color: _lime }
                        // loiter (dashed)
                        Repeater {
                            model: rtlDrawing._loiter ? 4 : 0
                            Rectangle { x: rtlDrawing._right - 1; y: rtlDrawing._top + index * ScreenTools.defaultFontPixelHeight * 0.45; width: 2; height: ScreenTools.defaultFontPixelHeight * 0.25; color: _lime }
                        }
                        // descend: to the ground (land) or to the hover altitude
                        Rectangle {
                            x:      rtlDrawing._right - 1
                            y:      rtlDrawing._top + (rtlDrawing._loiter ? ScreenTools.defaultFontPixelHeight * 1.8 : 0)
                            width:  2
                            height: (rtlDrawing._hover ? rtlDrawing._hoverY : rtlDrawing._ground) - y
                            color:  _orange
                        }
                        // drone start and home
                        Rectangle { x: rtlDrawing._left - width / 2; y: rtlDrawing._ground - height / 2; width: ScreenTools.defaultFontPixelHeight * 0.5; height: width; radius: width / 2; color: "white" }
                        Rectangle {
                            x:      rtlDrawing._right - width / 2
                            y:      rtlDrawing._ground - height / 2
                            width:  homeLabel.implicitWidth + ScreenTools.defaultFontPixelWidth
                            height: homeLabel.implicitHeight
                            radius: ScreenTools.defaultFontPixelHeight * 0.15
                            color:  _orange
                            QGCLabel { id: homeLabel; anchors.centerIn: parent; text: "H"; color: "#111111"; font.bold: true; font.pointSize: ScreenTools.smallFontPointSize }
                        }
                        Rectangle {     // hover point
                            visible:    rtlDrawing._hover
                            x:          rtlDrawing._right - width / 2
                            y:          rtlDrawing._hoverY - height / 2
                            width:      ScreenTools.defaultFontPixelHeight * 0.45
                            height:     width
                            radius:     width / 2
                            color:      _orange
                        }

                        QGCLabel {
                            x:              (rtlDrawing._left + rtlDrawing._right) / 2 - width / 2
                            y:              rtlDrawing._top - height - 2
                            text:           _rtlAltFact.value == 0 ? qsTr("current altitude") : _scaled(_rtlAltFact, 100) + " m"
                            color:          _lime
                            font.bold:      true
                            font.pointSize: ScreenTools.smallFontPointSize
                        }
                        QGCLabel {
                            visible:        rtlDrawing._loiter
                            x:              rtlDrawing._right + ScreenTools.defaultFontPixelWidth
                            y:              rtlDrawing._top
                            text:           qsTr("loiter %1 s").arg(_scaled(_rtlLoitTimeFact, 1000))
                            color:          _dim
                            font.pointSize: ScreenTools.smallFontPointSize
                        }
                        QGCLabel {
                            x:              rtlDrawing._right + ScreenTools.defaultFontPixelWidth * 2
                            y:              (rtlDrawing._hover ? rtlDrawing._hoverY : rtlDrawing._ground) - height / 2
                            text:           rtlDrawing._hover ? qsTr("hover %1 m").arg(_scaled(_rtlAltFinalFact, 100))
                                                              : qsTr("land %1 m/s").arg(_scaled(_landSpeedFact, 100))
                            color:          _orange
                            font.pointSize: ScreenTools.smallFontPointSize
                        }
                    }
                }

                Loader { sourceComponent: controller.vehicle.fixedWing ? planeRTL : undefined }

                // ---- Arming checks ----
                SetupCard {
                    width:              parent.width
                    title:              qsTr("Arming checks")
                    visible:            _advanced
                    warn:               _armingCheck.value != 1
                    titleRight:         _armingCheck.value == 1 ? qsTr("ALL ON") : (_armingChecksOff > 0 ? qsTr("SOME OFF") : "")
                    titleRightColor:    _armingCheck.value == 1 ? "#40c463" : _orange

                    Item {
                        width:  parent.width
                        height: _rowHeight
                        QGCLabel { anchors.verticalCenter: parent.verticalCenter; text: qsTr("All checks"); color: _tealLabel }
                        QGCSwitch {
                            anchors.right:          parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            checked:                _armingCheck.value & 1
                            onClicked: {
                                // As the "All" checkbox before: on clears the single checks, off leaves them to pick
                                if (checked) {
                                    _armingCheck.value = 1
                                } else {
                                    _armingCheck.value &= ~1
                                }
                                checked = Qt.binding(function() { return _armingCheck.value & 1 })
                            }
                        }
                    }

                    // The single checks as chips (lime on, grey off); locked while "All" is on
                    Flow {
                        width:      parent.width
                        spacing:    ScreenTools.defaultFontPixelWidth * 0.5

                        Repeater {
                            model: _armingCheck ? _armingCheck.bitmaskStrings : []

                            Rectangle {
                                readonly property bool _all:    _armingCheck.value & 1
                                readonly property bool _on:     _all || (_armingCheck.value & _armingCheck.bitmaskValues[index])

                                visible:        index > 0
                                width:          chipLabel.implicitWidth + ScreenTools.defaultFontPixelWidth * 1.6
                                height:         chipLabel.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.4
                                radius:         ScreenTools.defaultFontPixelHeight * 0.25
                                color:          _on ? Qt.rgba(0.76, 0.906, 0.42, 0.15) : "#1d1f21"
                                border.color:   _on ? Qt.rgba(0.76, 0.906, 0.42, 0.5) : Qt.rgba(1, 1, 1, 0.12)
                                border.width:   1
                                opacity:        _all ? 0.6 : 1

                                QGCLabel {
                                    id:                 chipLabel
                                    anchors.centerIn:   parent
                                    text:               modelData
                                    color:              parent._on ? _lime : _dim
                                    font.bold:          true
                                    font.pointSize:     ScreenTools.smallFontPointSize
                                }
                                MouseArea {
                                    anchors.fill:   parent
                                    enabled:        !parent._all
                                    onClicked: {
                                        if (_armingCheck.value & _armingCheck.bitmaskValues[index]) {
                                            _armingCheck.value &= ~_armingCheck.bitmaskValues[index]
                                        } else {
                                            _armingCheck.value |= _armingCheck.bitmaskValues[index]
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        width:      parent.width
                        height:     armingWarning.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.5
                        radius:     ScreenTools.defaultFontPixelHeight * 0.25
                        color:      Qt.rgba(1, 0.62, 0.26, 0.12)
                        border.color: _orange
                        border.width: 1
                        visible:    _armingCheck.value != 1
                        QGCLabel {
                            id:                     armingWarning
                            x:                      ScreenTools.defaultFontPixelWidth
                            width:                  parent.width - x * 2
                            anchors.verticalCenter: parent.verticalCenter
                            wrapMode:               Text.WordWrap
                            color:                  _orange
                            font.bold:              true
                            text:                   (_armingChecksOff > 0 ? qsTr("%1 checks off: ").arg(_armingChecksOff) : "") +
                                                    qsTr("turning off arming checks can lead to loss of vehicle control.")
                        }
                    }
                }
            }
        }
    } // Component - safetyPageComponent
} // SetupView
