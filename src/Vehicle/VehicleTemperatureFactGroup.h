/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#pragma once

#include "FactGroup.h"
#include "QGCMAVLink.h"

class VehicleTemperatureFactGroup : public FactGroup
{
    Q_OBJECT

public:
    VehicleTemperatureFactGroup(QObject* parent = nullptr);

    Q_PROPERTY(Fact* temperature1       READ temperature1       CONSTANT)
    Q_PROPERTY(Fact* temperature2       READ temperature2       CONSTANT)
    Q_PROPERTY(Fact* temperature3       READ temperature3       CONSTANT)
    // IMU temperatures: RAW_IMU (IMU 1), SCALED_IMU2, SCALED_IMU3. NaN until reported.
    // IMU 1 used to be the Vehicle "imuTemp" fact; it moved here with the other temperatures.
    Q_PROPERTY(Fact* imuTemp1           READ imuTemp1           CONSTANT)
    Q_PROPERTY(Fact* imuTemp2           READ imuTemp2           CONSTANT)
    Q_PROPERTY(Fact* imuTemp3           READ imuTemp3           CONSTANT)

    Fact* temperature1 () { return &_temperature1Fact; }
    Fact* temperature2 () { return &_temperature2Fact; }
    Fact* temperature3 () { return &_temperature3Fact; }
    Fact* imuTemp1     () { return &_imuTemp1Fact; }
    Fact* imuTemp2     () { return &_imuTemp2Fact; }
    Fact* imuTemp3     () { return &_imuTemp3Fact; }

    // Overrides from FactGroup
    void handleMessage(Vehicle* vehicle, mavlink_message_t& message) override;

    static const char* _temperature1FactName;
    static const char* _temperature2FactName;
    static const char* _temperature3FactName;
    static const char* _imuTemp1FactName;
    static const char* _imuTemp2FactName;
    static const char* _imuTemp3FactName;

    static const char* _settingsGroup;

    static const double _temperatureUnavailable;

private:
    void _handleScaledPressure  (mavlink_message_t& message);
    void _handleScaledPressure2 (mavlink_message_t& message);
    void _handleScaledPressure3 (mavlink_message_t& message);
    void _handleHighLatency     (mavlink_message_t& message);
    void _handleHighLatency2    (mavlink_message_t& message);
    void _setImuTemp            (Fact* fact, int16_t centiDegrees);

    Fact            _temperature1Fact;
    Fact            _temperature2Fact;
    Fact            _temperature3Fact;
    Fact            _imuTemp1Fact;
    Fact            _imuTemp2Fact;
    Fact            _imuTemp3Fact;
};
