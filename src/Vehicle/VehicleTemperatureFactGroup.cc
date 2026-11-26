/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#include "VehicleSetpointFactGroup.h"
#include "Vehicle.h"

const char* VehicleTemperatureFactGroup::_temperature1FactName =      "temperature1";
const char* VehicleTemperatureFactGroup::_temperature2FactName =      "temperature2";
const char* VehicleTemperatureFactGroup::_temperature3FactName =      "temperature3";
const char* VehicleTemperatureFactGroup::_imuTemp1FactName =          "imuTemp1";
const char* VehicleTemperatureFactGroup::_imuTemp2FactName =          "imuTemp2";
const char* VehicleTemperatureFactGroup::_imuTemp3FactName =          "imuTemp3";

VehicleTemperatureFactGroup::VehicleTemperatureFactGroup(QObject* parent)
    : FactGroup(1000, ":/json/Vehicle/TemperatureFact.json", parent)
    , _temperature1Fact    (0, _temperature1FactName,     FactMetaData::valueTypeDouble)
    , _temperature2Fact    (0, _temperature2FactName,     FactMetaData::valueTypeDouble)
    , _temperature3Fact    (0, _temperature3FactName,     FactMetaData::valueTypeDouble)
    , _imuTemp1Fact        (0, _imuTemp1FactName,         FactMetaData::valueTypeDouble)
    , _imuTemp2Fact        (0, _imuTemp2FactName,         FactMetaData::valueTypeDouble)
    , _imuTemp3Fact        (0, _imuTemp3FactName,         FactMetaData::valueTypeDouble)
{
    _addFact(&_temperature1Fact,       _temperature1FactName);
    _addFact(&_temperature2Fact,       _temperature2FactName);
    _addFact(&_temperature3Fact,       _temperature3FactName);
    _addFact(&_imuTemp1Fact,           _imuTemp1FactName);
    _addFact(&_imuTemp2Fact,           _imuTemp2FactName);
    _addFact(&_imuTemp3Fact,           _imuTemp3FactName);

    // Start out as not available "--.--"
    _temperature1Fact.setRawValue      (qQNaN());
    _temperature2Fact.setRawValue      (qQNaN());
    _temperature3Fact.setRawValue      (qQNaN());
    _imuTemp1Fact.setRawValue          (qQNaN());
    _imuTemp2Fact.setRawValue          (qQNaN());
    _imuTemp3Fact.setRawValue          (qQNaN());
}

void VehicleTemperatureFactGroup::handleMessage(Vehicle* /* vehicle */, mavlink_message_t& message)
{
    switch (message.msgid) {
    case MAVLINK_MSG_ID_SCALED_PRESSURE:
        _handleScaledPressure(message);
        break;
    case MAVLINK_MSG_ID_SCALED_PRESSURE2:
        _handleScaledPressure2(message);
        break;
    case MAVLINK_MSG_ID_SCALED_PRESSURE3:
        _handleScaledPressure3(message);
        break;
    // IMU temperatures (ArduPilot sends these in the raw sensors stream: RAW_IMU = IMU 1)
    case MAVLINK_MSG_ID_RAW_IMU:
    {
        mavlink_raw_imu_t imu;
        mavlink_msg_raw_imu_decode(&message, &imu);
        _setImuTemp(imuTemp1(), imu.temperature);
        break;
    }
    case MAVLINK_MSG_ID_SCALED_IMU2:
    {
        mavlink_scaled_imu2_t imu;
        mavlink_msg_scaled_imu2_decode(&message, &imu);
        _setImuTemp(imuTemp2(), imu.temperature);
        break;
    }
    case MAVLINK_MSG_ID_SCALED_IMU3:
    {
        mavlink_scaled_imu3_t imu;
        mavlink_msg_scaled_imu3_decode(&message, &imu);
        _setImuTemp(imuTemp3(), imu.temperature);
        break;
    }
    case MAVLINK_MSG_ID_HIGH_LATENCY:
        _handleHighLatency(message);
        break;
    case MAVLINK_MSG_ID_HIGH_LATENCY2:
        _handleHighLatency2(message);
        break;
    default:
        break;
    }
}

// MAVLink: temperature in cdegC, 0 = the IMU does not report a temperature (an IMU at 0 °C sends 1)
void VehicleTemperatureFactGroup::_setImuTemp(Fact* fact, int16_t centiDegrees)
{
    if (centiDegrees == 0) {
        return;
    }
    fact->setRawValue(centiDegrees / 100.0);
    _setTelemetryAvailable(true);
}

void VehicleTemperatureFactGroup::_handleHighLatency(mavlink_message_t& message)
{
    mavlink_high_latency_t highLatency;
    mavlink_msg_high_latency_decode(&message, &highLatency);
    temperature1()->setRawValue(highLatency.temperature_air);
    _setTelemetryAvailable(true);
}

void VehicleTemperatureFactGroup::_handleHighLatency2(mavlink_message_t& message)
{
    mavlink_high_latency2_t highLatency2;
    mavlink_msg_high_latency2_decode(&message, &highLatency2);
    temperature1()->setRawValue(highLatency2.temperature_air);
    _setTelemetryAvailable(true);
}

void VehicleTemperatureFactGroup::_handleScaledPressure(mavlink_message_t& message)
{
    mavlink_scaled_pressure_t pressure;
    mavlink_msg_scaled_pressure_decode(&message, &pressure);
    temperature1()->setRawValue(pressure.temperature / 100.0);
    _setTelemetryAvailable(true);
}

void VehicleTemperatureFactGroup::_handleScaledPressure2(mavlink_message_t& message)
{
    mavlink_scaled_pressure2_t pressure;
    mavlink_msg_scaled_pressure2_decode(&message, &pressure);
    temperature2()->setRawValue(pressure.temperature / 100.0);
    _setTelemetryAvailable(true);
}

void VehicleTemperatureFactGroup::_handleScaledPressure3(mavlink_message_t& message)
{
    mavlink_scaled_pressure3_t pressure;
    mavlink_msg_scaled_pressure3_decode(&message, &pressure);
    temperature3()->setRawValue(pressure.temperature / 100.0);
    _setTelemetryAvailable(true);
}
