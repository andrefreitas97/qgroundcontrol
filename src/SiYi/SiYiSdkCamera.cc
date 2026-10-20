#include "SiYiSdkCamera.h"

#include <QDateTime>
#include <QDebug>
#include <QLoggingCategory>
#include <QNetworkDatagram>
#include <QUdpSocket>
#include <QUrl>
#include <QtMath>

Q_LOGGING_CATEGORY(SiYiSdkLog, "SiYiSdkLog")

using namespace SiYiSdk;

namespace {
constexpr int kTickMs           = 250;
constexpr int kLinkTimeoutMs    = 3000;
} // namespace

SiYiSdkCamera::SiYiSdkCamera(const QString& role, const QString& ip, QObject* parent)
    : QObject(parent)
    , _role(role)
    , _ip(ip)
{
    _socket = new QUdpSocket(this);
    if (!_socket->bind(QHostAddress(QHostAddress::AnyIPv4), 0)) {
        qCWarning(SiYiSdkLog) << _role << "UDP bind failed:" << _socket->errorString();
    }
    connect(_socket, &QUdpSocket::readyRead, this, &SiYiSdkCamera::_readPending);

    _timer.setInterval(kTickMs);
    connect(&_timer, &QTimer::timeout, this, &SiYiSdkCamera::_tick);
    _timer.start();
    _resetState();
}

SiYiSdkCamera::~SiYiSdkCamera()
{
    _timer.stop();
}

void SiYiSdkCamera::setIp(const QString& ip)
{
    const QHostAddress address(ip.trimmed());
    if (address.isNull() || address == _ip) {
        return;
    }
    qCInfo(SiYiSdkLog) << _role << "camera address" << address.toString();
    _ip = address;
    _setConnected(false);
    _resetState();
    emit ipChanged();
}

void SiYiSdkCamera::setIpFromUrl(const QString& url)
{
    const QString host = QUrl(url.trimmed()).host();
    if (!host.isEmpty()) {
        setIp(host);
    }
}

void SiYiSdkCamera::setActive(bool active)
{
    if (_active == active) {
        return;
    }
    _active = active;
    emit activeChanged();
    if (_active && _connected) {
        refreshAll();
    }
}

// ---------------------------------------------------------------------------
// Capabilities

void SiYiSdkCamera::setExpectedModel(const QString& model)
{
    if (_expectedModel == model) {
        return;
    }
    _expectedModel = model;
    if (_family == FamilyUnknown) {
        _model.clear();
    }
    emit identityChanged();
}

SiYiSdkCamera::Family SiYiSdkCamera::_effectiveFamily() const
{
    if (_family != FamilyUnknown) {
        return _family;
    }
    const QString hint = _expectedModel.isEmpty() ? _role : _expectedModel;
    if (hint == QStringLiteral("ZT6")) return FamilyZT6;
    if (hint == QStringLiteral("A8"))  return FamilyA8;
    if (hint == QStringLiteral("R1M") || hint == QStringLiteral("FPV")) return FamilyR1;
    return FamilyUnknown;
}

QString SiYiSdkCamera::family() const
{
    switch (_effectiveFamily()) {
    case FamilyZT6:  return QStringLiteral("ZT6");
    case FamilyZT30: return QStringLiteral("ZT30");
    case FamilyZR:   return QStringLiteral("ZR");
    case FamilyA8:   return QStringLiteral("A8");
    case FamilyA2:   return QStringLiteral("A2");
    case FamilyR1:   return QStringLiteral("R1");
    default:         return QString();
    }
}

bool SiYiSdkCamera::hasZoom() const
{
    switch (_effectiveFamily()) {
    case FamilyZT6: case FamilyZT30: case FamilyZR: case FamilyA8: return true;
    default: return false;
    }
}

bool SiYiSdkCamera::hasThermal() const
{
    switch (_effectiveFamily()) {
    case FamilyZT6: case FamilyZT30: return true;
    default: return false;
    }
}

bool SiYiSdkCamera::hasGimbal() const
{
    switch (_effectiveFamily()) {
    case FamilyR1: case FamilyUnknown: return false;
    default: return true;
    }
}

bool SiYiSdkCamera::hasPhoto() const
{
    switch (_effectiveFamily()) {
    case FamilyR1: case FamilyA2: case FamilyUnknown: return false;
    default: return true;
    }
}

bool SiYiSdkCamera::hasVideoOutput() const
{
    // HDMI / CVBS selection (0x0C 6..8): ZT6 and A8 mini only
    const Family f = _effectiveFamily();
    return f == FamilyZT6 || f == FamilyA8;
}

bool SiYiSdkCamera::hasSubStream() const
{
    const Family f = _effectiveFamily();
    return f == FamilyZT6 || f == FamilyZT30;
}

double SiYiSdkCamera::yawLimit() const
{
    switch (_effectiveFamily()) {
    case FamilyZT6:  return 270.0;
    case FamilyZT30: return 360.0;
    case FamilyZR:   return 135.0;     // ZR10; ZR30 is 270 but shares the code range
    case FamilyA2:   return 0.0;
    default:         return 135.0;     // A8 mini
    }
}

bool SiYiSdkCamera::zoomAvailable() const
{
    if (!hasZoom()) {
        return false;
    }
    // A8 mini: "Zoom is not supported in 4K mode" (user manual v1.10)
    if (_effectiveFamily() == FamilyA8) {
        const int h = _codec[StreamRecord].value(QStringLiteral("height")).toInt();
        return h < 2160;
    }
    return true;
}

int SiYiSdkCamera::recordingSeconds() const
{
    return (recording() && _recordingSince.isValid()) ? static_cast<int>(_recordingSince.elapsed() / 1000) : 0;
}

// ---------------------------------------------------------------------------
// Link

void SiYiSdkCamera::_send(quint8 cmd, const QByteArray& data)
{
    if (_ip.isNull()) {
        return;
    }
    const QByteArray frame = pack(cmd, data, _seq++);
    _socket->writeDatagram(frame, _ip, kSdkPort);
}

void SiYiSdkCamera::_readPending()
{
    while (_socket->hasPendingDatagrams()) {
        const QNetworkDatagram datagram = _socket->receiveDatagram();
        if (!datagram.isValid()) {
            continue;
        }
        if (!datagram.senderAddress().isEqual(_ip, QHostAddress::ConvertV4MappedToIPv4)) {
            continue;   // another device on the network
        }
        _handleBytes(datagram.data());
    }
}

void SiYiSdkCamera::_handleBytes(const QByteArray& bytes)
{
    _parser.reset();    // UDP: every datagram stands alone
    const QList<Frame> frames = _parser.feed(bytes);
    if (frames.isEmpty()) {
        return;
    }
    _sinceRx.start();
    _setConnected(true);
    for (const Frame& f : frames) {
        _handleFrame(f);
    }
}

void SiYiSdkCamera::_setConnected(bool connected)
{
    if (_connected == connected) {
        return;
    }
    _connected = connected;
    qCInfo(SiYiSdkLog) << _role << (connected ? "connected" : "disconnected") << _ip.toString();
    if (connected) {
        _requestIdentity();
    } else {
        _resetState();
    }
    emit connectedChanged();
}

void SiYiSdkCamera::_resetState()
{
    _model.clear(); _hardwareId.clear(); _cameraFirmware.clear(); _gimbalFirmware.clear(); _zoomFirmware.clear();
    _family = FamilyUnknown;
    _familyFromFirmware = false;
    _recordState = -1; _recordingSince.invalidate(); _pendingRecordStart = _pendingRecordStop = false;
    _motionMode = _mountingDir = _zoomLinkage = _videoOutput = -1;
    _hdmiOsd = _photoNaming = _videoNaming = -1;
    _zoom = 1.0; _maxZoom = 0.0;
    _attitudeValid = false;
    _imageMode = _palette = _irGain = _thermalOutputMode = -1;
    _envCorrection = -1; _envParamsValid = false;
    _globalTempValid = _pointTempValid = _boxTempValid = false;
    _globalTempMode = _pointTempMode = _boxTempMode = 0;
    for (QVariantMap& c : _codec) {
        c.clear();
    }
    _timeSynced = false;
    emit identityChanged(); emit systemInfoChanged(); emit recordingSecondsChanged(); emit zoomChanged();
    emit attitudeChanged(); emit imageModeChanged(); emit thermalChanged(); emit envChanged();
    emit globalTempChanged(); emit pointTempChanged(); emit boxTempChanged(); emit codecChanged();
}

void SiYiSdkCamera::_tick()
{
    ++_tickCount;
    const bool everySecond = (_tickCount % 4) == 0;

    if (_connected && _sinceRx.isValid() && _sinceRx.elapsed() > kLinkTimeoutMs) {
        _setConnected(false);
    }

    if (!_connected) {
        if (everySecond) {
            _send(CmdFirmwareVersion);     // probe
        }
        return;
    }

    if (everySecond) {
        _send(CmdSystemInfo);
        if (recording()) {
            const int s = recordingSeconds();
            if (s != _lastRecordingSeconds) {
                _lastRecordingSeconds = s;
                emit recordingSecondsChanged();
            }
        }
    }
    if (!_active) {
        return;
    }
    if (hasGimbal() && (_tickCount % 2) == 0) {
        _send(CmdGimbalAttitude);           // 2 Hz
    }
    if (hasZoom() && everySecond) {
        _send(CmdCurrentZoom);
    }
    if ((_tickCount % 20) == 0) {           // every 5 s: catch changes made elsewhere (RC, other apps)
        if (hasThermal()) {
            _requestThermalState();
        }
    }
}

void SiYiSdkCamera::_requestIdentity()
{
    _send(CmdFirmwareVersion);
    _send(CmdHardwareId);
    _send(CmdSystemInfo);
    refreshAll();
    if (!_timeSynced) {
        syncTime();
    }
}

void SiYiSdkCamera::_requestThermalState()
{
    _send(CmdGetImageMode);
    _send(CmdGetPalette);
    _send(CmdGetIrGain);
}

void SiYiSdkCamera::refreshAll()
{
    _send(CmdSystemInfo);
    _send(CmdZoomRange);
    _send(CmdCurrentZoom);
    _send(CmdGetCodec, Writer().u8(StreamRecord).bytes());
    _send(CmdGetCodec, Writer().u8(StreamMain).bytes());
    _send(CmdGetCodec, Writer().u8(StreamSub).bytes());
    if (hasVideoOutput()) {
        _send(CmdGetHdmiOsd);
    }
    _send(CmdGetFileNaming, Writer().u8(0).bytes());     // photos
    _send(CmdGetFileNaming, Writer().u8(2).bytes());     // videos
    if (hasThermal()) {
        _requestThermalState();
        _send(CmdGetThermalOutput);
        _send(CmdEnvA_Get);
        _send(CmdEnvB_Get);
    }
}

// ---------------------------------------------------------------------------
// Commands

void SiYiSdkCamera::takePhoto()
{
    _send(CmdPhotoRecord, Writer().u8(FuncPhoto).bytes());
}

void SiYiSdkCamera::startRecording()
{
    if (recording() || _pendingRecordStart) {
        return;
    }
    if (sdCardMissing()) {
        emit notice(tr("%1: no SD card").arg(_name()), NoticeError);
        return;
    }
    _pendingRecordStart = true;
    _send(CmdPhotoRecord, Writer().u8(FuncRecordToggle).bytes());   // 0x0C/2 toggles
    QTimer::singleShot(400, this, [this]() { _send(CmdSystemInfo); });
    QTimer::singleShot(2500, this, [this]() { _pendingRecordStart = false; });
}

void SiYiSdkCamera::stopRecording()
{
    if (!recording() || _pendingRecordStop) {
        return;
    }
    _pendingRecordStop = true;
    _send(CmdPhotoRecord, Writer().u8(FuncRecordToggle).bytes());
    QTimer::singleShot(400, this, [this]() { _send(CmdSystemInfo); });
    QTimer::singleShot(2500, this, [this]() { _pendingRecordStop = false; });
}

void SiYiSdkCamera::toggleRecording()
{
    if (recording()) {
        stopRecording();
    } else {
        startRecording();
    }
}

void SiYiSdkCamera::zoomIn()   { _send(CmdManualZoom, Writer().i8(1).bytes()); }
void SiYiSdkCamera::zoomOut()  { _send(CmdManualZoom, Writer().i8(-1).bytes()); }
void SiYiSdkCamera::zoomStop()
{
    _send(CmdManualZoom, Writer().i8(0).bytes());
    _send(CmdCurrentZoom);
}

void SiYiSdkCamera::setZoom(double multiple)
{
    const double top = _maxZoom > 0 ? _maxZoom : 30.0;
    multiple = qBound(1.0, multiple, top);
    int whole = static_cast<int>(multiple);
    int tenth = qRound((multiple - whole) * 10.0);
    if (tenth >= 10) { ++whole; tenth = 0; }
    _send(CmdAbsoluteZoom, Writer().u8(static_cast<quint8>(whole)).u8(static_cast<quint8>(tenth)).bytes());
}

void SiYiSdkCamera::center(int mode)
{
    if (mode < CenterReturn || mode > DownOnly) {
        mode = CenterReturn;
    }
    _send(CmdCenter, Writer().u8(static_cast<quint8>(mode)).bytes());
}

void SiYiSdkCamera::setGimbalAngle(double yawDeg, double pitchDeg)
{
    const double lim = qMin(yawLimit(), 270.0);
    const qint16 y = static_cast<qint16>(qRound(qBound(-lim, yawDeg, lim) * 10.0));
    const qint16 p = static_cast<qint16>(qRound(qBound(-90.0, pitchDeg, 25.0) * 10.0));
    _send(CmdSetGimbalAngle, Writer().i16(y).i16(p).bytes());
}

void SiYiSdkCamera::rotate(int yawSpeed, int pitchSpeed)
{
    _send(CmdGimbalRotate, Writer().i8(static_cast<qint8>(qBound(-100, yawSpeed, 100)))
                                   .i8(static_cast<qint8>(qBound(-100, pitchSpeed, 100))).bytes());
}

void SiYiSdkCamera::setMotionMode(int mode)
{
    static const quint8 funcs[] = { FuncMotionLock, FuncMotionFollow, FuncMotionFpv };
    if (mode < 0 || mode > 2) {
        return;
    }
    _send(CmdPhotoRecord, Writer().u8(funcs[mode]).bytes());
    QTimer::singleShot(400, this, [this]() { _send(CmdSystemInfo); });
}

void SiYiSdkCamera::setImageMode(int mode)
{
    if (mode < 0 || mode > 8) {
        return;
    }
    _send(CmdSetImageMode, Writer().u8(static_cast<quint8>(mode)).bytes());
}

void SiYiSdkCamera::setPalette(int palette)
{
    if (palette < 0 || palette > 11) {
        return;
    }
    _send(CmdSetPalette, Writer().u8(static_cast<quint8>(palette)).bytes());
}

void SiYiSdkCamera::setIrGain(int gain)
{
    _send(CmdSetIrGain, Writer().u8(gain ? 1 : 0).bytes());
}

void SiYiSdkCamera::setThermalOutputMode(int mode)
{
    _send(CmdSetThermalOutput, Writer().u8(mode ? 1 : 0).bytes());
}

void SiYiSdkCamera::setEnvCorrection(bool on)
{
    // 1 = on (ZT6 SDK guide v0.1.0 and SDK protocol update log v0.1.1; the ZT6
    // user manual v1.3 has it inverted, which is an error in the manual).
    _send(static_cast<quint8>(_envSwitchGetCmd + 1), Writer().u8(on ? 1 : 0).bytes());
    QTimer::singleShot(400, this, [this]() { _send(_envSwitchGetCmd); });
}

void SiYiSdkCamera::setEnvParams(double distanceM, double emissivityPct, double humidityPct,
                                 double airTempC, double reflectedTempC)
{
    auto u = [](double v, double lo, double hi) { return static_cast<quint16>(qRound(qBound(lo, v, hi) * 100.0)); };
    auto s = [](double v, double lo, double hi) { return static_cast<quint16>(static_cast<qint16>(qRound(qBound(lo, v, hi) * 100.0))); };
    Writer w;
    w.u16(u(distanceM, 0, 655))
     .u16(u(emissivityPct, 1, 100))
     .u16(u(humidityPct, 0, 100))
     .u16(s(airTempC, -40, 120))
     .u16(s(reflectedTempC, -40, 120));
    _send(static_cast<quint8>(_envParamsGetCmd + 1), w.bytes());
    QTimer::singleShot(400, this, [this]() { _send(_envParamsGetCmd); });
}

void SiYiSdkCamera::measureGlobal(int mode)
{
    _globalTempMode = qBound(0, mode, 2);
    if (_globalTempMode == TempOff) {
        _globalTempValid = false;
    }
    _send(CmdGlobalTemp, Writer().u8(static_cast<quint8>(_globalTempMode)).bytes());
    emit globalTempChanged();
}

void SiYiSdkCamera::measurePoint(int x, int y, int mode)
{
    _pointTempMode = qBound(0, mode, 2);
    _pointX = qBound(0, x, 0xFFFF);
    _pointY = qBound(0, y, 0xFFFF);
    if (_pointTempMode == TempOff) {
        _pointTempValid = false;
    }
    _send(CmdPointTemp, Writer().u16(static_cast<quint16>(_pointX)).u16(static_cast<quint16>(_pointY))
                                .u8(static_cast<quint8>(_pointTempMode)).bytes());
    emit pointTempChanged();
}

void SiYiSdkCamera::measureBox(int x1, int y1, int x2, int y2, int mode)
{
    _boxTempMode = qBound(0, mode, 2);
    _box = QRect(QPoint(qMin(x1, x2), qMin(y1, y2)), QPoint(qMax(x1, x2), qMax(y1, y2)));
    if (_boxTempMode == TempOff) {
        _boxTempValid = false;
    }
    _send(CmdBoxTemp, Writer().u16(static_cast<quint16>(qMax(0, _box.left())))
                              .u16(static_cast<quint16>(qMax(0, _box.top())))
                              .u16(static_cast<quint16>(qMax(0, _box.right())))
                              .u16(static_cast<quint16>(qMax(0, _box.bottom())))
                              .u8(static_cast<quint8>(_boxTempMode)).bytes());
    emit boxTempChanged();
}

void SiYiSdkCamera::stopAllMeasurements()
{
    if (_globalTempMode != TempOff) measureGlobal(TempOff);
    if (_pointTempMode  != TempOff) measurePoint(_pointX, _pointY, TempOff);
    if (_boxTempMode    != TempOff) measureBox(_box.left(), _box.top(), _box.right(), _box.bottom(), TempOff);
}

void SiYiSdkCamera::refreshShutter()
{
    _send(CmdShutterRefresh);
}

void SiYiSdkCamera::toggleZoomLinkage()
{
    _send(CmdPhotoRecord, Writer().u8(FuncZoomLinkageToggle).bytes());
    QTimer::singleShot(400, this, [this]() { _send(CmdSystemInfo); });
}

void SiYiSdkCamera::setVideoOutput(int output)
{
    static const quint8 funcs[] = { FuncOutputHdmi, FuncOutputCvbs, FuncOutputOff };
    if (output < 0 || output > 2) {
        return;
    }
    _send(CmdPhotoRecord, Writer().u8(funcs[output]).bytes());
    emit notice(tr("%1: video output changed, restart the gimbal to apply").arg(_name()), NoticeInfo);
}

void SiYiSdkCamera::setCodec(int stream, int enc, int width, int height, int bitrateKbps)
{
    if (stream < 0 || stream > 2 || (enc != 1 && enc != 2) || width <= 0 || height <= 0) {
        return;
    }
    _send(CmdSetCodec, Writer().u8(static_cast<quint8>(stream)).u8(static_cast<quint8>(enc))
                               .u16(static_cast<quint16>(width)).u16(static_cast<quint16>(height))
                               .u16(static_cast<quint16>(qBound(0, bitrateKbps, 0xFFFF))).u8(0).bytes());
}

void SiYiSdkCamera::setHdmiOsd(bool on)
{
    _send(CmdSetHdmiOsd, Writer().u8(on ? 1 : 0).bytes());
}

void SiYiSdkCamera::setFileNaming(int fileType, int nameType)
{
    if ((fileType != 0 && fileType != 1 && fileType != 2) || (nameType != NamingIndex && nameType != NamingTimestamp)) {
        return;
    }
    _send(CmdSetFileNaming, Writer().u8(static_cast<quint8>(fileType)).u8(static_cast<quint8>(nameType)).bytes());
}

void SiYiSdkCamera::formatSdCard()
{
    _send(CmdFormatSd);
    emit notice(tr("%1: formatting SD card…").arg(_name()), NoticeInfo);
}

void SiYiSdkCamera::syncTime()
{
    const quint64 us = static_cast<quint64>(QDateTime::currentMSecsSinceEpoch()) * 1000ULL;
    _send(CmdSetUtcTime, Writer().u64(us).bytes());
}

void SiYiSdkCamera::reboot(bool camera, bool gimbal)
{
    if (!camera && !gimbal) {
        return;
    }
    _send(CmdReboot, Writer().u8(camera ? 1 : 0).u8(gimbal ? 1 : 0).bytes());
}

// ---------------------------------------------------------------------------
// Incoming

double SiYiSdkCamera::_temp(quint16 raw)
{
    // Temperatures are uint16 / 100 per the SDK, which cannot hold negative
    // values; the camera sends them two's complement. Real readings never exceed
    // 600 C (60000), so anything above that is a negative number.
    const int value = raw > 60000 ? static_cast<int>(static_cast<qint16>(raw)) : static_cast<int>(raw);
    return value / 100.0;
}

QString SiYiSdkCamera::_version(quint32 raw)
{
    if (raw == 0) {
        return QString();
    }
    return QStringLiteral("v%1.%2.%3").arg((raw >> 16) & 0xFF).arg((raw >> 8) & 0xFF).arg(raw & 0xFF);
}

void SiYiSdkCamera::_updateModel(int typeCode)
{
    // Type codes: hardware ID prefix (user manual 3.5 / SDK guide) and the top
    // byte of the camera firmware version (as used by the old SiYi client).
    Family family = FamilyUnknown;
    switch (typeCode) {
    case 0x82: case 0x83:                       family = FamilyZT6;  break;
    case 0x7A: case 0x7B:                       family = FamilyZT30; break;
    case 0x6B: case 0x6E: case 0x77: case 0x78: family = FamilyZR;   break;
    case 0x72: case 0x73:                       family = FamilyA8;   break;
    case 0x74: case 0x75:                       family = FamilyA2;   break;
    case 0x6C: case 0x6D: case 0x70: case 0x71: family = FamilyR1;   break;
    default: break;
    }
    if (family != FamilyUnknown) {
        _family = family;
    }
    static const QMap<int, QString> names = {
        { FamilyZT6, QStringLiteral("ZT6") }, { FamilyZT30, QStringLiteral("ZT30") },
        { FamilyZR,  QStringLiteral("ZR")  }, { FamilyA8,   QStringLiteral("A8 mini") },
        { FamilyA2,  QStringLiteral("A2 mini") }, { FamilyR1, QStringLiteral("R1M") },
    };
    _model = _family == FamilyUnknown ? QString() : names.value(_family);
}

void SiYiSdkCamera::_setRecordState(int state)
{
    if (state == _recordState) {
        return;
    }
    const bool wasRecording = recording();
    _recordState = state;
    const bool nowRecording = recording();
    if (nowRecording && !wasRecording) {
        _recordingSince.start();
        _lastRecordingSeconds = 0;
        _pendingRecordStart = false;
    } else if (!nowRecording && wasRecording) {
        _recordingSince.invalidate();
        _pendingRecordStop = false;
    }
    if (state == RecordDataLoss) {
        emit notice(tr("%1: recording data loss, check the SD card").arg(_name()), NoticeWarning);
    }
    emit systemInfoChanged();
    emit recordingSecondsChanged();
}

void SiYiSdkCamera::_handleFrame(const Frame& f)
{
    Reader r(f.data);
    switch (f.cmd) {

    case CmdFirmwareVersion: {
        if (!r.has(8)) break;
        const quint32 cam = r.u32();
        const quint32 gim = r.u32();
        const quint32 zm  = r.has(4) ? r.u32() : 0;
        const QString c = _version(cam), g = _version(gim), z = _version(zm);
        if (c != _cameraFirmware || g != _gimbalFirmware || z != _zoomFirmware) {
            _cameraFirmware = c; _gimbalFirmware = g; _zoomFirmware = z;
            // The camera firmware's top byte is the camera type code
            // (proven on hardware by the old client: 0x71 R1M, 0x72 A8, 0x82 ZT6).
            // It takes priority over the hardware ID, whose code table differs
            // between SIYI documents.
            if (cam != 0) {
                const Family before = _family;
                _updateModel(static_cast<int>((cam >> 24) & 0xFF));
                _familyFromFirmware = _family != FamilyUnknown;
                if (_family != before) {
                    refreshAll();
                }
            }
            emit identityChanged();
        }
        break;
    }

    case CmdHardwareId: {
        QByteArray id = f.data;
        const int nul = id.indexOf('\0');
        if (nul >= 0) id.truncate(nul);
        const QString hw = QString::fromLatin1(id).trimmed();
        if (!hw.isEmpty() && hw != _hardwareId) {
            _hardwareId = hw;
            bool ok = false;
            const int code = hw.left(2).toInt(&ok, 16);
            if (ok && !_familyFromFirmware) {
                _updateModel(code);
            }
            emit identityChanged();
            refreshAll();       // capabilities may have changed
        }
        break;
    }

    case CmdSystemInfo: {
        if (!r.has(6)) break;
        r.u8(); r.u8(); r.u8();
        const int record = r.u8();
        const int motion = r.u8();
        const int mount  = r.u8();
        int output = _videoOutput, linkage = _zoomLinkage;
        if (r.has(1)) { const int v = r.u8(); if (v == 0 || v == 1) output = v; }
        if (r.has(1)) { const int v = r.u8(); if (v == 0 || v == 1) linkage = v; }
        const bool changed = motion != _motionMode || mount != _mountingDir || output != _videoOutput || linkage != _zoomLinkage;
        _motionMode = motion; _mountingDir = mount; _videoOutput = output; _zoomLinkage = linkage;
        if (record != _recordState) {
            _setRecordState(record);
        } else if (changed) {
            emit systemInfoChanged();
        }
        break;
    }

    case CmdFunctionFeedback: {
        if (!r.has(1)) break;
        switch (r.u8()) {
        case 0: emit notice(tr("Photo taken"), NoticeSuccess); break;
        case 1: emit notice(tr("Photo failed: check the SD card"), NoticeError); break;
        case 2: emit notice(tr("HDR on"), NoticeInfo); break;
        case 3: emit notice(tr("HDR off"), NoticeInfo); break;
        case 4: emit notice(tr("Recording failed: check the SD card"), NoticeError);
                _pendingRecordStart = false; break;
        case 5: _setRecordState(RecordOn);  emit notice(tr("Recording started"), NoticeSuccess); break;
        case 6: _setRecordState(RecordOff); emit notice(tr("Recording stopped"), NoticeInfo); break;
        default: break;
        }
        break;
    }

    case CmdManualZoom: {
        if (!r.has(2)) break;
        const double z = r.u16() / 10.0;
        if (z > 0 && !qFuzzyCompare(z, _zoom)) { _zoom = z; emit zoomChanged(); }
        break;
    }
    case CmdCurrentZoom: {
        if (!r.has(2)) break;
        const int whole = r.u8(); const int tenth = r.u8();
        const double z = whole + tenth / 10.0;
        if (z > 0 && !qFuzzyCompare(z, _zoom)) { _zoom = z; emit zoomChanged(); }
        break;
    }
    case CmdZoomRange: {
        if (!r.has(2)) break;
        const int whole = r.u8(); const int tenth = r.u8();
        const double m = whole + tenth / 10.0;
        if (m > 0 && !qFuzzyCompare(m, _maxZoom)) { _maxZoom = m; emit zoomChanged(); }
        break;
    }
    case CmdAbsoluteZoom:
        _send(CmdCurrentZoom);
        break;

    case CmdGimbalAttitude:
    case CmdSetGimbalAngle: {
        if (!r.has(6)) break;
        _yaw = r.i16() / 10.0; _pitch = r.i16() / 10.0; _roll = r.i16() / 10.0;
        _attitudeValid = true;
        emit attitudeChanged();
        break;
    }
    case CmdGimbalRotate:
    case CmdCenter:
        if (r.has(1) && r.u8() == 0) emit notice(tr("Gimbal command rejected"), NoticeWarning);
        break;
    case CmdGimbalMode:
        if (r.has(1)) { const int m = r.u8(); if (m != _motionMode) { _motionMode = m; emit systemInfoChanged(); } }
        break;

    case CmdGetImageMode:
    case CmdSetImageMode:
        if (r.has(1)) { const int m = r.u8(); if (m != _imageMode) { _imageMode = m; emit imageModeChanged(); } }
        break;

    case CmdGetPalette:
    case CmdSetPalette:
        if (r.has(1)) { const int p = r.u8(); if (p != _palette) { _palette = p; emit thermalChanged(); } }
        break;
    case CmdGetIrGain:
    case CmdSetIrGain:
        if (r.has(1)) { const int g = r.u8(); if (g != _irGain) { _irGain = g; emit thermalChanged(); } }
        break;
    case CmdGetThermalOutput:
    case CmdSetThermalOutput:
        if (r.has(1)) { const int m = r.u8(); if (m != _thermalOutputMode) { _thermalOutputMode = m; emit thermalChanged(); } }
        break;
    case CmdThermalFrameOnce:
        break;
    case CmdShutterRefresh:
        emit notice(tr("Thermal shutter calibrated"), NoticeSuccess);
        break;

    case CmdEnvA_Get: case CmdEnvB_Get:
    case CmdEnvA_Set: case CmdEnvB_Set: {
        const bool isGet = f.cmd == CmdEnvA_Get || f.cmd == CmdEnvB_Get;
        if (f.data.size() >= 10) {
            // Parameters reply: learn which ID pair carries parameters
            if (isGet) {
                _envParamsGetCmd = f.cmd;
                _envSwitchGetCmd = (f.cmd == CmdEnvA_Get) ? CmdEnvB_Get : CmdEnvA_Get;
            }
            _envDistance      = r.u16() / 100.0;
            _envEmissivity    = r.u16() / 100.0;
            _envHumidity      = r.u16() / 100.0;
            _envAirTemp       = _temp(r.u16());
            _envReflectedTemp = _temp(r.u16());
            _envParamsValid   = true;
            emit envChanged();
        } else if (f.data.size() == 1) {
            if (isGet) {
                _envSwitchGetCmd = f.cmd;
                _envParamsGetCmd = (f.cmd == CmdEnvA_Get) ? CmdEnvB_Get : CmdEnvA_Get;
                const int v = r.u8();
                if (v != _envCorrection) { _envCorrection = v; emit envChanged(); }
            } else if (f.cmd == _envParamsGetCmd + 1) {
                // set-parameters ack: 1 = success
                emit notice(r.u8() == 1 ? tr("Thermal correction parameters saved") : tr("Thermal correction parameters rejected"),
                            NoticeInfo);
            } else {
                const int v = r.u8();
                if (v != _envCorrection) { _envCorrection = v; emit envChanged(); }
            }
        }
        break;
    }

    case CmdPointTemp: {
        if (!r.has(6)) break;
        _pointTemp = _temp(r.u16()); _pointX = r.u16(); _pointY = r.u16();
        _pointTempValid = true;
        emit pointTempChanged();
        break;
    }
    case CmdBoxTemp: {
        if (!r.has(20)) break;
        const int x1 = r.u16(), y1 = r.u16(), x2 = r.u16(), y2 = r.u16();
        _box = QRect(QPoint(x1, y1), QPoint(x2, y2));
        _boxTempMax = _temp(r.u16()); _boxTempMin = _temp(r.u16());
        _boxMaxX = r.u16(); _boxMaxY = r.u16(); _boxMinX = r.u16(); _boxMinY = r.u16();
        _boxTempValid = true;
        emit boxTempChanged();
        break;
    }
    case CmdGlobalTemp: {
        if (!r.has(12)) break;
        _globalTempMax = _temp(r.u16()); _globalTempMin = _temp(r.u16());
        _globalMaxX = r.u16(); _globalMaxY = r.u16(); _globalMinX = r.u16(); _globalMinY = r.u16();
        _globalTempValid = true;
        emit globalTempChanged();
        break;
    }

    case CmdGetCodec: {
        if (!r.has(8)) break;      // stream(1) enc(1) w(2) h(2) bitrate(2) [fps(1)]
        const int stream = r.u8();
        if (stream < 0 || stream > 2) break;
        QVariantMap c;
        c[QStringLiteral("enc")]     = r.u8();
        c[QStringLiteral("width")]   = r.u16();
        c[QStringLiteral("height")]  = r.u16();
        c[QStringLiteral("bitrate")] = r.u16();
        c[QStringLiteral("fps")]     = r.has(1) ? r.u8() : 0;
        if (c != _codec[stream]) {
            _codec[stream] = c;
            emit codecChanged();
            if (stream == StreamRecord) {
                emit zoomChanged();     // zoomAvailable / maxZoom depend on the recording resolution
                _send(CmdZoomRange);
            }
        }
        break;
    }
    case CmdSetCodec: {
        if (!r.has(2)) break;
        const int stream = r.u8();
        const bool ok = r.u8() == 1;
        emit notice(ok ? tr("Stream settings saved, restart the camera to apply")
                       : tr("Camera rejected the stream settings"),
                    ok ? NoticeSuccess : NoticeError);
        if (stream >= 0 && stream <= 2) _send(CmdGetCodec, Writer().u8(static_cast<quint8>(stream)).bytes());
        break;
    }

    case CmdGetHdmiOsd:
    case CmdSetHdmiOsd:
        if (r.has(1)) { const int v = r.u8(); if (v != _hdmiOsd) { _hdmiOsd = v; emit systemInfoChanged(); } }
        break;
    case CmdGetFileNaming:
    case CmdSetFileNaming: {
        if (!r.has(2)) break;
        const int type = r.u8(); const int naming = r.u8();
        if (type == 0 && naming != _photoNaming) { _photoNaming = naming; emit systemInfoChanged(); }
        if (type == 2 && naming != _videoNaming) { _videoNaming = naming; emit systemInfoChanged(); }
        break;
    }
    case CmdSingleAxis: {
        if (!r.has(6)) break;
        _yaw = r.i16() / 10.0; _pitch = r.i16() / 10.0; _roll = r.i16() / 10.0;
        _attitudeValid = true;
        emit attitudeChanged();
        break;
    }

    case CmdSetUtcTime:
        _timeSynced = r.has(1) && r.u8() == 1;
        break;

    case CmdFormatSd:
        if (r.has(1)) {
            const bool ok = r.u8() == 1;
            emit notice(ok ? tr("%1: SD card formatted").arg(_name()) : tr("%1: SD card format failed").arg(_name()),
                        ok ? NoticeSuccess : NoticeError);
        }
        break;

    case CmdReboot:
        emit notice(tr("%1: restarting").arg(_name()), NoticeInfo);
        break;

    case CmdHeartbeat:
        break;

    default:
        qCDebug(SiYiSdkLog) << _role << "unhandled cmd" << QString::number(f.cmd, 16) << f.data.toHex(' ');
        break;
    }
}
