/****************************************************************************
 *
 * BatteryReturnStatus.qml - is battery_return.lua running on the active vehicle?
 *
 * The script sends BR_SEQ (a counter) and BR_ST (its state) as
 * NAMED_VALUE_FLOATs once a second. These land in the vehicle's "customValue"
 * fact group, stored under the name with its first letter lower-cased
 * (see VehicleNamedValueFactGroup::_updateValue).
 *
 *   detected - BR_SEQ changed in the last few seconds
 *   running  - detected, enabled (BRET_ENABLE > 0) and the vehicle has a smart battery
 *              (the script stays inactive without one, see battery_return.lua)
 *
 * Used by RthBatteryBar (shown only while running) and by General Settings
 * (the bar's on/off option is only available while running).
 *
 ****************************************************************************/

import QtQuick 2.12

import QGroundControl 1.0

Item {
    id: _root

    property var    vehicle:    QGroundControl.multiVehicleManager.activeVehicle
    property bool   detected:   false
    property bool   running:    detected && state !== stateDisabled && state !== stateNoSmartBattery
    property bool   noSmartBattery: detected && state === stateNoSmartBattery
    property int    state:      0

    readonly property int stateDisabled:       0    // STATE.DISABLED in battery_return.lua
    readonly property int stateNoSmartBattery: 10   // STATE.NO_SMART_BATTERY
    readonly property int timeoutMs:     4000

    property real   _lastSeq:   NaN
    property real   _lastSeqMs: 0

    function namedValue(name, defaultValue) {
        var group = vehicle ? vehicle.getFactGroup("customValue") : null
        var key = name.charAt(0).toLowerCase() + name.slice(1)
        if (group && group.factExists(key)) {
            var v = group.getFact(key).rawValue
            return (v === undefined || v === null || isNaN(v)) ? defaultValue : Number(v)
        }
        return defaultValue
    }

    function refresh() {
        var nowMs = Date.now()
        var seq = namedValue("BR_SEQ", NaN)
        if (!isNaN(seq) && seq !== _lastSeq) {
            // The fact keeps its last value after the script stops, so the first value seen
            // only primes the counter: the script counts as running once BR_SEQ changes.
            _lastSeqMs = isNaN(_lastSeq) ? 0 : nowMs
            _lastSeq = seq
        }
        detected = !isNaN(_lastSeq) && (nowMs - _lastSeqMs) < timeoutMs
        state = detected ? namedValue("BR_ST", stateDisabled) : stateDisabled
    }

    onVehicleChanged: {
        _lastSeq = NaN
        _lastSeqMs = 0
        refresh()
    }

    Timer {
        interval:           1000
        running:            !!_root.vehicle
        repeat:             true
        triggeredOnStart:   true
        onTriggered:        _root.refresh()
        onRunningChanged:   if (!running) { _root.detected = false; _root.state = _root.stateDisabled }
    }
}
