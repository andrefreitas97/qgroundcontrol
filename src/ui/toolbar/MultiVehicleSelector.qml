/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/


import QtQuick                              2.11
import QtQuick.Controls                     2.4

import QGroundControl                       1.0
import QGroundControl.Controls              1.0
import QGroundControl.MultiVehicleManager   1.0
import QGroundControl.ScreenTools           1.0
import QGroundControl.Palette               1.0

//-------------------------------------------------------------------------
//-- Multiple Vehicle Selector
QGCComboBox {
    anchors.verticalCenter: parent.verticalCenter
    font.pointSize:         ScreenTools.mediumFontPointSize
    currentIndex:           -1
    sizeToContents:         true
    model:                  _vehicleModel

    property bool showIndicator: _multipleVehicles

    property var    _activeVehicle:     QGroundControl.multiVehicleManager.activeVehicle
    property bool   _multipleVehicles:  QGroundControl.multiVehicleManager.vehicles.count > 0 //1
    property var    _vehicleModel:      [ ]

    Connections {
        target:         QGroundControl.multiVehicleManager.vehicles
        onCountChanged:  _updateVehicleModel()
    }

    // The family is known once the vehicle's parameters (BRD_SERIAL_NUM) have loaded
    Connections {
        target:                 _activeVehicle
        ignoreUnknownSignals:   true
        onDroneFamilyChanged:   _updateVehicleModel()
    }

    // Name in the list from the model decided by BRD_SERIAL_NUM (see Vehicle::droneModelName),
    // e.g. "Alfa Ext 5"
    function _nameOf(vehicle) {
        return vehicle.droneModelName !== "" ? vehicle.droneModelName : qsTr("Vehicle")
    }

    Component.onCompleted:      _updateVehicleModel()
    on_ActiveVehicleChanged:    _updateVehicleModel()

    function _updateVehicleModel() {
        var newCurrentIndex = -1
        var newModel = [ ]
        if (_multipleVehicles) {
            for (var i = 0; i < QGroundControl.multiVehicleManager.vehicles.count; i++) {
                var vehicle = QGroundControl.multiVehicleManager.vehicles.get(i)

                newModel.push(_nameOf(vehicle) + " " + vehicle.id)

                if (vehicle.id === _activeVehicle.id) {
                    newCurrentIndex = i
                }
            }
        }
        currentIndex = -1
        _vehicleModel = newModel
        currentIndex = newCurrentIndex

        // The Alfa / Bravo checks across the app read the vehicle's model directly
        // (Vehicle::droneFamily, from BRD_SERIAL_NUM). An Alfa carries no front payload, so its
        // payload choices are cleared once the model is known.
        if (!_activeVehicle || _activeVehicle.droneFamily === "") {
            return
        }
        var family = _activeVehicle.droneFamily
        if (family === "alfaext" || family === "alfaint") {
            QGroundControl.settingsManager.appSettings.gimbalCameraA8.value = false
            QGroundControl.settingsManager.appSettings.gimbalCameraZT6.value = false
            QGroundControl.settingsManager.appSettings.gimbalCameraZIO.value = false
            QGroundControl.settingsManager.appSettings.gimbalCameraCelera.value = false
            QGroundControl.settingsManager.videoSettings.rtspUrl.value = QGroundControl.settingsManager.videoSettings.rtspUrlFPV.value
        }
    }

    onActivated: {
        // The list is built in the same order as the vehicles; names like "Alfa Ext 5" contain
        // spaces, so the id is no longer the second word of the text
        var vehicle = QGroundControl.multiVehicleManager.vehicles.get(index)
        if (vehicle) {
            QGroundControl.multiVehicleManager.activeVehicle = vehicle
        }
    }
}

