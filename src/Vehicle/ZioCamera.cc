/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#include "ZioCamera.h"

#include <QtCore/QDateTime>
#include <QtCore/QDebug>
#include <QtCore/QSettings>
#include <QtCore/QtEndian>
#include <QtCore/QtMath>

#include <cstring>

// The ZIO's own zoom levels (camera definition: C_V_ZM_SR_LV / C_V_ZM_CB_LV options, index = value)
static const double kZioLevels30x[]  = { 1, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30 };
static const double kZioLevels240x[] = { 1, 10, 20, 40, 80, 120, 240 };

ZioCamera::ZioCamera(QObject* parent)
    : QObject(parent)
{
    _pollTimer.setInterval(kPollMs);
    connect(&_pollTimer, &QTimer::timeout, this, &ZioCamera::_poll);
    _pollTimer.start();

    QSettings settings;
    settings.beginGroup(QStringLiteral("ZioCamera"));
    _timelapse          = settings.value(QStringLiteral("timelapse"), false).toBool();
    _timelapseInterval  = qBound(1.0, settings.value(QStringLiteral("timelapseInterval"), 5.0).toDouble(), 3600.0);
    _timelapseCount     = qBound(0, settings.value(QStringLiteral("timelapseCount"), 0).toInt(), 9999);
}

void ZioCamera::setTimelapse(bool on)
{
    if (on != _timelapse) {
        _timelapse = on;
        _savePhotoMode();
    }
}

void ZioCamera::setTimelapseInterval(double seconds)
{
    seconds = qBound(1.0, seconds, 3600.0);
    if (!qFuzzyCompare(seconds, _timelapseInterval)) {
        _timelapseInterval = seconds;
        _savePhotoMode();
    }
}

void ZioCamera::setTimelapseCount(int count)
{
    count = qBound(0, count, 9999);
    if (count != _timelapseCount) {
        _timelapseCount = count;
        _savePhotoMode();
    }
}

void ZioCamera::_savePhotoMode()
{
    QSettings settings;
    settings.beginGroup(QStringLiteral("ZioCamera"));
    settings.setValue(QStringLiteral("timelapse"),          _timelapse);
    settings.setValue(QStringLiteral("timelapseInterval"),  _timelapseInterval);
    settings.setValue(QStringLiteral("timelapseCount"),     _timelapseCount);
    emit photoModeChanged();
}

qint64 ZioCamera::_nowMs() const
{
    return QDateTime::currentMSecsSinceEpoch();
}

double ZioCamera::maxZoom() const
{
    // Combine mode goes to 240x (digital on top of optical), super resolution to 30x
    return setting(kZoomMode) == 0 ? 240.0 : 30.0;
}

int ZioCamera::recordingSeconds() const
{
    if (!_recording) {
        return 0;
    }
    if (_recordingTimeMs > 0) {
        return static_cast<int>((_recordingTimeMs + (_nowMs() - _recordingTimeAtMs)) / 1000);
    }
    return static_cast<int>((_nowMs() - _recordingStartMs) / 1000);
}

int ZioCamera::recordState() const
{
    // Same values as SiYiSdkCamera::RecordState: 0 off, 1 on, 2 no card
    if (_storageStatus == STORAGE_STATUS_EMPTY) {
        return 2;
    }
    return _recording ? 1 : 0;
}

// ---------------------------------------------------------------------------
// Sending

void ZioCamera::_sendCommand(uint16_t command, float p1, float p2, float p3, float p4, float p5, float p6, float p7)
{
    if (_compId < 0 || !_transport.available || !_transport.available()) {
        return;
    }
    mavlink_command_long_t cmd;
    memset(&cmd, 0, sizeof(cmd));
    cmd.target_system       = _transport.targetSystem();
    cmd.target_component    = static_cast<uint8_t>(_compId);
    cmd.command             = command;
    cmd.confirmation        = 0;
    cmd.param1 = p1; cmd.param2 = p2; cmd.param3 = p3; cmd.param4 = p4;
    cmd.param5 = p5; cmd.param6 = p6; cmd.param7 = p7;

    mavlink_message_t msg;
    mavlink_msg_command_long_encode_chan(_transport.gcsSystemId(), _transport.gcsComponentId(), _transport.channel(), &msg, &cmd);
    _transport.send(msg);
}

// GIMBAL_DEVICE_INFORMATION from the ZIO's gimbal (component 154): its firmware version. ArduPilot
// knows the route (the gimbal talks to it on the same serial port).
void ZioCamera::_requestGimbalInformation()
{
    if (_compId < 0 || !_transport.available || !_transport.available()) {
        return;
    }
    _gimbalInfoRequests++;
    mavlink_command_long_t cmd;
    memset(&cmd, 0, sizeof(cmd));
    cmd.target_system       = _transport.targetSystem();
    cmd.target_component    = MAV_COMP_ID_GIMBAL;
    cmd.command             = MAV_CMD_REQUEST_MESSAGE;
    cmd.param1              = MAVLINK_MSG_ID_GIMBAL_DEVICE_INFORMATION;

    mavlink_message_t msg;
    mavlink_msg_command_long_encode_chan(_transport.gcsSystemId(), _transport.gcsComponentId(), _transport.channel(), &msg, &cmd);
    _transport.send(msg);
}

// MAVLink puts the major version in the lowest byte; Gremsy's payload app puts it in the highest
// (0x03000201 is v3.0.2.1 on the ZIO's web page). A version with nothing in the highest byte is read the
// MAVLink way. The fourth number only when it isn't 0 (the web page shows the gimbal as v7.9.0).
QString ZioCamera::_versionString(uint32_t v)
{
    if (v == 0) {
        return QString();
    }
    int part[4];
    if ((v >> 24) != 0) {
        part[0] = (v >> 24) & 0xff; part[1] = (v >> 16) & 0xff; part[2] = (v >> 8) & 0xff; part[3] = v & 0xff;
    } else {
        part[0] = v & 0xff; part[1] = (v >> 8) & 0xff; part[2] = (v >> 16) & 0xff; part[3] = 0;
    }
    QString s = QStringLiteral("%1.%2.%3").arg(part[0]).arg(part[1]).arg(part[2]);
    if (part[3] != 0) {
        s += QStringLiteral(".%1").arg(part[3]);
    }
    return s;
}

void ZioCamera::_setCameraMode(int mode)
{
    _sendCommand(MAV_CMD_SET_CAMERA_MODE, 0, static_cast<float>(mode));
    _cameraMode = mode;
}

void ZioCamera::_requestSettingsList()
{
    if (_compId < 0 || !_transport.available || !_transport.available()) {
        return;
    }
    mavlink_param_ext_request_list_t req;
    memset(&req, 0, sizeof(req));
    req.target_system       = _transport.targetSystem();
    req.target_component    = static_cast<uint8_t>(_compId);

    mavlink_message_t msg;
    mavlink_msg_param_ext_request_list_encode_chan(_transport.gcsSystemId(), _transport.gcsComponentId(), _transport.channel(), &msg, &req);
    _transport.send(msg);
}

void ZioCamera::setSetting(const QString& name, int value)
{
    if (_compId < 0 || !_transport.available || !_transport.available()) {
        emit notice(tr("ZIO not connected"), NoticeWarning);
        return;
    }
    mavlink_param_ext_set_t set;
    memset(&set, 0, sizeof(set));
    set.target_system       = _transport.targetSystem();
    set.target_component    = static_cast<uint8_t>(_compId);
    const QByteArray id = name.toLatin1().left(MAVLINK_MSG_PARAM_EXT_SET_FIELD_PARAM_ID_LEN);
    memcpy(set.param_id, id.constData(), static_cast<size_t>(id.size()));
    // Gremsy sends every setting as a uint32 (PayloadSdk setPayloadCameraParam(..., PARAM_TYPE_UINT32))
    const quint32 le = qToLittleEndian(static_cast<quint32>(value));
    memcpy(set.param_value, &le, sizeof(le));
    set.param_type          = MAV_PARAM_EXT_TYPE_UINT32;

    mavlink_message_t msg;
    mavlink_msg_param_ext_set_encode_chan(_transport.gcsSystemId(), _transport.gcsComponentId(), _transport.channel(), &msg, &set);
    _transport.send(msg);

    // Shown straight away; PARAM_EXT_ACK confirms or puts the old value back
    _settings[name] = value;
    emit settingsChanged();
    if (name == QLatin1String(kZoomMode)) {
        emit zoomChanged();     // other maximum and presets
    }
}

// ---------------------------------------------------------------------------
// Camera rail actions

void ZioCamera::zoomIn()
{
    _sendCommand(MAV_CMD_SET_CAMERA_ZOOM, ZOOM_TYPE_CONTINUOUS, 1);
}

void ZioCamera::zoomOut()
{
    _sendCommand(MAV_CMD_SET_CAMERA_ZOOM, ZOOM_TYPE_CONTINUOUS, -1);
}

void ZioCamera::zoomStop()
{
    _sendCommand(MAV_CMD_SET_CAMERA_ZOOM, ZOOM_TYPE_CONTINUOUS, 0);
    // Read the new zoom level once the lens has stopped
    QTimer::singleShot(300, this, [this]() { _sendCommand(MAV_CMD_REQUEST_CAMERA_SETTINGS, 1); });
}

// Rail presets: all of them exact ZIO zoom levels
QVariantList ZioCamera::zoomPresets() const
{
    if (maxZoom() > 100) {
        return { 1, 10, 40, 80, 120, 240 };
    }
    return { 1, 2, 6, 10, 20, 30 };
}

// Nearest of the ZIO's zoom levels for the current zoom mode, by ratio (5x goes to 6x, 60x to 80x)
int ZioCamera::_zoomLevelIndex(double factor) const
{
    const bool combine = maxZoom() > 100;
    const double* levels = combine ? kZioLevels240x : kZioLevels30x;
    const int count = combine ? static_cast<int>(sizeof(kZioLevels240x) / sizeof(double)) : static_cast<int>(sizeof(kZioLevels30x) / sizeof(double));
    int best = 0;
    for (int i = 1; i < count; i++) {
        if (qAbs(qLn(factor / levels[i])) < qAbs(qLn(factor / levels[best]))) {
            best = i;
        }
    }
    return best;
}

// Zoom to a factor: the ZIO's own zoom level (C_V_ZM_SR_LV / C_V_ZM_CB_LV), exact. The presets are all
// levels; any other factor goes to the nearest one. The shown zoom follows the camera's reports.
void ZioCamera::setZoom(double factor)
{
    factor = qBound(1.0, factor, maxZoom());
    setSetting(QLatin1String(maxZoom() > 100 ? kZoomLevelCB : kZoomLevelSR), _zoomLevelIndex(factor));
}

void ZioCamera::takePhoto()
{
    if (_compId < 0) {
        emit notice(tr("ZIO not connected"), NoticeWarning);
        return;
    }
    // A running time lapse: the photo button stops it
    if (_timelapseRunning) {
        _sendCommand(MAV_CMD_IMAGE_STOP_CAPTURE, 0);
        _timelapseRunning = false;
        emit captureChanged();
        emit notice(tr("Time lapse stopped"), NoticeInfo);
        return;
    }
    // Single: 1 photo. Time lapse: every interval seconds, count photos (0 = until stopped)
    const float interval = _timelapse ? static_cast<float>(_timelapseInterval) : 0.0f;
    const float count    = _timelapse ? static_cast<float>(_timelapseCount) : 1.0f;
    // While recording, try without switching mode (switching to photo would stop the video)
    if (!_recording && _cameraMode != CAMERA_MODE_IMAGE) {
        _setCameraMode(CAMERA_MODE_IMAGE);
        QTimer::singleShot(300, this, [this, interval, count]() { _sendCommand(MAV_CMD_IMAGE_START_CAPTURE, 0, interval, count); });
    } else {
        _sendCommand(MAV_CMD_IMAGE_START_CAPTURE, 0, interval, count);
    }
    if (_timelapse) {
        _timelapseRunning = true;
        _timelapseStartMs = _nowMs();
        emit captureChanged();
        emit notice(_timelapseCount > 0 ? tr("Time lapse: %1 photos, every %2 s").arg(_timelapseCount).arg(_timelapseInterval)
                                        : tr("Time lapse: every %1 s, press again to stop").arg(_timelapseInterval), NoticeInfo);
    } else {
        emit notice(tr("Photo"), NoticeInfo);
    }
}

void ZioCamera::toggleRecording()
{
    if (_compId < 0) {
        emit notice(tr("ZIO not connected"), NoticeWarning);
        return;
    }
    if (_recording) {
        _sendCommand(MAV_CMD_VIDEO_STOP_CAPTURE, 0);
    } else if (_cameraMode != CAMERA_MODE_VIDEO) {
        _setCameraMode(CAMERA_MODE_VIDEO);
        QTimer::singleShot(300, this, [this]() { _sendCommand(MAV_CMD_VIDEO_START_CAPTURE, 0, 0); });
    } else {
        _sendCommand(MAV_CMD_VIDEO_START_CAPTURE, 0, 0);
    }
    // Recording state comes back in CAMERA_CAPTURE_STATUS
    QTimer::singleShot(800, this, [this]() { _sendCommand(MAV_CMD_REQUEST_CAMERA_CAPTURE_STATUS, 1); });
}

void ZioCamera::center(int /* mode */)
{
    // Aimed through ArduPilot / RC; the drawer has a gimbal reset
}

void ZioCamera::restart(int target)
{
    if (_compId < 0 || !_transport.available || !_transport.available()) {
        emit notice(tr("ZIO not connected"), NoticeWarning);
        return;
    }
    // Not to the camera component: the payload app (component 26) handles restarts
    _sendPayloadAppCommand(4, 4, static_cast<float>(target), 0, 0, 0, 0);
    emit notice(target == RestartWholePayload ? tr("Restarting the ZIO…") : tr("Restart sent to the ZIO"), NoticeInfo);
}

// MAV_CMD_USER_4 to the ZIO's payload app (component 26): param1 / param2 select the function
void ZioCamera::_sendPayloadAppCommand(float p1, float p2, float p3, float p4, float p5, float p6, float p7)
{
    mavlink_command_long_t cmd;
    memset(&cmd, 0, sizeof(cmd));
    cmd.target_system       = _transport.targetSystem();
    cmd.target_component    = kPayloadAppComponent;
    cmd.command             = MAV_CMD_USER_4;
    cmd.confirmation        = 1;
    cmd.param1 = p1; cmd.param2 = p2; cmd.param3 = p3; cmd.param4 = p4;
    cmd.param5 = p5; cmd.param6 = p6; cmd.param7 = p7;

    mavlink_message_t msg;
    mavlink_msg_command_long_encode_chan(_transport.gcsSystemId(), _transport.gcsComponentId(), _transport.channel(), &msg, &cmd);
    _transport.send(msg);
}

void ZioCamera::autoFocus()
{
    _sendCommand(MAV_CMD_SET_CAMERA_FOCUS, FOCUS_TYPE_AUTO, 0);
}

// Done by the ZIO; the answer comes back in COMMAND_ACK (_handleCommandAck)
void ZioCamera::resetSettings()
{
    if (_compId < 0 || !_transport.available || !_transport.available()) {
        emit notice(tr("ZIO not connected"), NoticeWarning);
        return;
    }
    _sendCommand(MAV_CMD_RESET_CAMERA_SETTINGS, 1);
    emit notice(tr("Resetting camera settings…"), NoticeInfo);
}

void ZioCamera::formatStorage()
{
    if (_compId < 0 || !_transport.available || !_transport.available()) {
        emit notice(tr("ZIO not connected"), NoticeWarning);
        return;
    }
    if (_recording) {
        emit notice(tr("Stop recording before formatting"), NoticeWarning);
        return;
    }
    _sendCommand(MAV_CMD_STORAGE_FORMAT, 1, 1);     // storage 1 (the SD card), format
    emit notice(tr("Formatting the SD card…"), NoticeInfo);
}

void ZioCamera::refreshAll()
{
    _sendCommand(MAV_CMD_REQUEST_CAMERA_INFORMATION, 1);
    _sendCommand(MAV_CMD_REQUEST_CAMERA_SETTINGS, 1);
    _sendCommand(MAV_CMD_REQUEST_STORAGE_INFORMATION, 0, 1);
    _sendCommand(MAV_CMD_REQUEST_CAMERA_CAPTURE_STATUS, 1);
    _requestSettingsList();
    if (_gimbalFirmware.isEmpty()) {
        _requestGimbalInformation();
    }
}

// ---------------------------------------------------------------------------

void ZioCamera::_poll()
{
    if (_compId < 0) {
        return;
    }
    if (_connected && _nowMs() - _lastHeartbeatMs > kHeartbeatTimeoutMs) {
        _setConnected(false);
        return;
    }
    if (!_connected) {
        return;
    }
    _pollCount++;
    // Zoom level and recording state every second, storage every 5 s, info until it arrives
    _sendCommand(MAV_CMD_REQUEST_CAMERA_CAPTURE_STATUS, 1);
    _sendCommand(MAV_CMD_REQUEST_CAMERA_SETTINGS, 1);
    if (_pollCount % 5 == 0) {
        _sendCommand(MAV_CMD_REQUEST_STORAGE_INFORMATION, 0, 1);
    }
    if (_model.isEmpty() && _pollCount % 3 == 0) {
        _sendCommand(MAV_CMD_REQUEST_CAMERA_INFORMATION, 1);
    }
    if (_gimbalFirmware.isEmpty() && _gimbalInfoRequests < kGimbalInfoRequests && _pollCount % 5 == 0) {
        _requestGimbalInformation();
    }
    if (_settings.isEmpty() && _pollCount % 10 == 0) {
        _requestSettingsList();
    }
    if (_recording) {
        emit captureChanged();      // recording time display
    }
}

void ZioCamera::_setConnected(bool connected)
{
    if (connected == _connected) {
        return;
    }
    _connected = connected;
    emit connectedChanged();
    if (connected) {
        _pollCount          = 0;
        _gimbalInfoRequests = 0;
        refreshAll();
    } else {
        _timelapseRunning = false;
        if (_recording) {
            _recording = false;
            emit captureChanged();
        }
    }
}

// ---------------------------------------------------------------------------
// Receiving

void ZioCamera::handleMessage(const mavlink_message_t& message)
{
    if (message.msgid == MAVLINK_MSG_ID_HEARTBEAT) {
        _handleHeartbeat(message);
        return;
    }
    // The ZIO's gimbal: its firmware version (MAV_COMP_ID_GIMBAL, or GIMBAL2..6)
    if (message.msgid == MAVLINK_MSG_ID_GIMBAL_DEVICE_INFORMATION
            && (message.compid == MAV_COMP_ID_GIMBAL || (message.compid >= MAV_COMP_ID_GIMBAL2 && message.compid <= MAV_COMP_ID_GIMBAL6))) {
        mavlink_gimbal_device_information_t info;
        mavlink_msg_gimbal_device_information_decode(&message, &info);
        const QString version = _versionString(info.firmware_version);
        if (!version.isEmpty() && version != _gimbalFirmware) {
            _gimbalFirmware = version;
            emit infoChanged();
        }
        return;
    }
    if (_compId < 0 || message.compid != _compId) {
        return;
    }
    switch (message.msgid) {
    case MAVLINK_MSG_ID_CAMERA_INFORMATION:     _handleCameraInformation(message);  break;
    case MAVLINK_MSG_ID_CAMERA_SETTINGS:        _handleCameraSettings(message);     break;
    case MAVLINK_MSG_ID_CAMERA_CAPTURE_STATUS:  _handleCaptureStatus(message);      break;
    case MAVLINK_MSG_ID_STORAGE_INFORMATION:    _handleStorage(message);            break;
    case MAVLINK_MSG_ID_PARAM_EXT_VALUE:        _handleParamExtValue(message);      break;
    case MAVLINK_MSG_ID_PARAM_EXT_ACK:          _handleParamExtAck(message);        break;
    case MAVLINK_MSG_ID_COMMAND_ACK:            _handleCommandAck(message);         break;
    default: break;
    }
}

void ZioCamera::_handleHeartbeat(const mavlink_message_t& message)
{
    if (message.compid == kPayloadAppComponent) {
        if (!_payloadAppSeen) {
            _payloadAppSeen = true;
            emit connectedChanged();
        }
        return;
    }
    // The ZIO is camera 101 (MAV_COMP_ID_CAMERA2); accept any camera component
    if (message.compid < MAV_COMP_ID_CAMERA || message.compid > MAV_COMP_ID_CAMERA6) {
        return;
    }
    mavlink_heartbeat_t hb;
    mavlink_msg_heartbeat_decode(&message, &hb);
    if (hb.type != MAV_TYPE_CAMERA) {
        return;
    }
    if (_compId < 0) {
        _compId = message.compid;
    } else if (message.compid != _compId) {
        return;     // another camera
    }
    _lastHeartbeatMs = _nowMs();
    _setConnected(true);
}

void ZioCamera::_handleCameraInformation(const mavlink_message_t& message)
{
    mavlink_camera_information_t info;
    mavlink_msg_camera_information_decode(&message, &info);
    char vendor[sizeof(info.vendor_name) + 1] = {};
    char model[sizeof(info.model_name) + 1]   = {};
    memcpy(vendor, info.vendor_name, sizeof(info.vendor_name));
    memcpy(model,  info.model_name,  sizeof(info.model_name));
    _vendor = QString::fromLatin1(vendor).trimmed();
    _model  = QString::fromLatin1(model).trimmed();
    _firmware = _versionString(info.firmware_version);     // the "Payload App" version on the ZIO's web page
    emit infoChanged();
}

void ZioCamera::_handleCameraSettings(const mavlink_message_t& message)
{
    mavlink_camera_settings_t s;
    mavlink_msg_camera_settings_decode(&message, &s);
    if (static_cast<int>(s.mode_id) != _cameraMode) {
        _cameraMode = s.mode_id;
        emit captureChanged();
    }
    // zoomLevel: MAVLink specifies a percentage of the full range, but the ZIO (like Gremsy's
    // PayloadSdk, whose "zoom level" is always the factor) sends the zoom factor itself:
    // 1 at no zoom, 30 at full zoom in super resolution, up to 240 in combine mode. NaN if unknown.
    if (!qIsNaN(s.zoomLevel) && s.zoomLevel >= 0) {
        const double factor = qMax(1.0, static_cast<double>(s.zoomLevel));
        if (qAbs(factor - _zoom) > 0.05) {
            _zoom = factor;
            emit zoomChanged();
        }
    }
}

void ZioCamera::_handleCaptureStatus(const mavlink_message_t& message)
{
    mavlink_camera_capture_status_t s;
    mavlink_msg_camera_capture_status_decode(&message, &s);
    // Time lapse: image_status 2 / 3 while an interval capture runs. Ignored for a few seconds after
    // starting one (a status sent before the ZIO took the command would end it at once)
    const bool interval = s.image_status == 2 || s.image_status == 3;
    if (interval != _timelapseRunning && (interval || _nowMs() - _timelapseStartMs > kTimelapseGraceMs)) {
        _timelapseRunning = interval;
        if (!interval) {
            emit notice(tr("Time lapse finished"), NoticeInfo);
        }
    }
    const bool recording = s.video_status == 1;
    if (recording && !_recording) {
        _recordingStartMs = _nowMs();
    }
    _recordingTimeMs   = recording ? s.recording_time_ms : 0;
    _recordingTimeAtMs = _nowMs();
    if (recording != _recording) {
        _recording = recording;
        emit notice(recording ? tr("Recording started") : tr("Recording stopped"), recording ? NoticeSuccess : NoticeInfo);
    }
    emit captureChanged();
}

void ZioCamera::_handleStorage(const mavlink_message_t& message)
{
    mavlink_storage_information_t s;
    mavlink_msg_storage_information_decode(&message, &s);
    _storageStatus = s.status;
    _storageTotal  = s.total_capacity;
    _storageFree   = s.available_capacity;
    emit storageChanged();
    emit captureChanged();      // recordState depends on the card
}

QString ZioCamera::_paramId(const char* raw16)
{
    char buf[MAVLINK_MSG_PARAM_EXT_VALUE_FIELD_PARAM_ID_LEN + 1] = {};
    memcpy(buf, raw16, MAVLINK_MSG_PARAM_EXT_VALUE_FIELD_PARAM_ID_LEN);
    return QString::fromLatin1(buf);
}

int ZioCamera::_paramValue(const char* raw, uint8_t type)
{
    switch (type) {
    case MAV_PARAM_EXT_TYPE_UINT8:  { quint8  v; memcpy(&v, raw, 1); return v; }
    case MAV_PARAM_EXT_TYPE_INT8:   { qint8   v; memcpy(&v, raw, 1); return v; }
    case MAV_PARAM_EXT_TYPE_UINT16: { quint16 v; memcpy(&v, raw, 2); return qFromLittleEndian(v); }
    case MAV_PARAM_EXT_TYPE_INT16:  { qint16  v; memcpy(&v, raw, 2); return qFromLittleEndian(v); }
    case MAV_PARAM_EXT_TYPE_UINT32: { quint32 v; memcpy(&v, raw, 4); return static_cast<int>(qFromLittleEndian(v)); }
    case MAV_PARAM_EXT_TYPE_INT32:  { qint32  v; memcpy(&v, raw, 4); return qFromLittleEndian(v); }
    case MAV_PARAM_EXT_TYPE_REAL32: { float   v; memcpy(&v, raw, 4); return qRound(v); }
    default: {
        // Custom / text value
        char buf[MAVLINK_MSG_PARAM_EXT_VALUE_FIELD_PARAM_VALUE_LEN + 1] = {};
        memcpy(buf, raw, MAVLINK_MSG_PARAM_EXT_VALUE_FIELD_PARAM_VALUE_LEN);
        bool ok = false;
        const int v = QString::fromLatin1(buf).trimmed().toInt(&ok);
        return ok ? v : -1;
    }
    }
}

void ZioCamera::_handleParamExtValue(const mavlink_message_t& message)
{
    mavlink_param_ext_value_t p;
    mavlink_msg_param_ext_value_decode(&message, &p);
    const QString name = _paramId(p.param_id);
    if (name.isEmpty()) {
        return;
    }
    const int value = _paramValue(p.param_value, p.param_type);
    if (_settings.value(name, -2).toInt() != value) {
        _settings[name] = value;
        emit settingsChanged();
        if (name == QLatin1String(kZoomMode)) {
            emit zoomChanged();     // other maximum and presets
        }
    }
}

void ZioCamera::_handleParamExtAck(const mavlink_message_t& message)
{
    mavlink_param_ext_ack_t a;
    mavlink_msg_param_ext_ack_decode(&message, &a);
    const QString name = _paramId(a.param_id);
    const bool zoomLevel = name == QLatin1String(kZoomLevelSR) || name == QLatin1String(kZoomLevelCB);
    if (a.param_result == PARAM_ACK_ACCEPTED) {
        const int value = _paramValue(a.param_value, a.param_type);
        if (value >= 0 && _settings.value(name, -2).toInt() != value) {
            _settings[name] = value;
            emit settingsChanged();
        }
        if (!zoomLevel) {       // zoom presets: no message on every tap
            emit notice(tr("Camera setting saved"), NoticeSuccess);
        }
    } else if (a.param_result != PARAM_ACK_IN_PROGRESS) {
        emit notice(tr("The ZIO refused the setting (%1)").arg(name), NoticeWarning);
        _requestSettingsList();     // show the real values again
    }
}

void ZioCamera::_handleCommandAck(const mavlink_message_t& message)
{
    mavlink_command_ack_t ack;
    mavlink_msg_command_ack_decode(&message, &ack);
    if (ack.result == MAV_RESULT_IN_PROGRESS) {
        return;
    }
    if (ack.result == MAV_RESULT_ACCEPTED) {
        switch (ack.command) {
        case MAV_CMD_RESET_CAMERA_SETTINGS:
            emit notice(tr("Camera settings reset"), NoticeSuccess);
            _requestSettingsList();     // show the new values
            _sendCommand(MAV_CMD_REQUEST_CAMERA_SETTINGS, 1);
            break;
        case MAV_CMD_STORAGE_FORMAT:
            emit notice(tr("SD card formatted"), NoticeSuccess);
            _sendCommand(MAV_CMD_REQUEST_STORAGE_INFORMATION, 0, 1);
            break;
        default:
            break;
        }
        return;
    }
    switch (ack.command) {
    case MAV_CMD_RESET_CAMERA_SETTINGS:
        emit notice(tr("The ZIO refused to reset its settings"), NoticeWarning);
        break;
    case MAV_CMD_STORAGE_FORMAT:
        emit notice(tr("The ZIO refused to format the SD card"), NoticeWarning);
        break;
    case MAV_CMD_IMAGE_START_CAPTURE:
        if (_timelapseRunning) {
            _timelapseRunning = false;
            emit captureChanged();
        }
        emit notice(_recording ? tr("Photo not possible while recording") : tr("Photo failed"), NoticeWarning);
        break;
    case MAV_CMD_VIDEO_START_CAPTURE:
        emit notice(sdCardMissing() ? tr("No SD card in the ZIO") : tr("The ZIO refused to start recording"), NoticeWarning);
        break;
    case MAV_CMD_VIDEO_STOP_CAPTURE:
        emit notice(tr("The ZIO refused to stop recording"), NoticeWarning);
        break;
    default:
        break;      // zoom and status requests: nothing to show
    }
}
