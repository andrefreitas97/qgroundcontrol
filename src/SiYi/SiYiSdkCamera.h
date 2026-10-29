/****************************************************************************
 *
 * SiYiSdkCamera - one SIYI camera (ZT6 gimbal, R1/R1M FPV, ...) controlled
 * with the official SIYI Gimbal Camera SDK over UDP port 37260.
 *
 * One instance per camera slot (the FPV camera, the swappable gimbal: ZT6 or
 * A8 mini). State is polled while the camera answers;
 * fast polling (attitude, zoom) only runs while the camera is "active", i.e.
 * its stream is the one on screen.
 *
 ****************************************************************************/

#pragma once

#include <QElapsedTimer>
#include <QHostAddress>
#include <QObject>
#include <QRect>
#include <QTimer>
#include <QVariantMap>

#include "SiYiSdkProtocol.h"

class QUdpSocket;
class SiYiLegacyLink;

class SiYiSdkCamera : public QObject
{
    Q_OBJECT

    // Identity / link
    Q_PROPERTY(QString  role            READ role                               CONSTANT)
    // Model expected in this slot ("ZT6", "A8", "R1M"), used until the camera identifies itself
    Q_PROPERTY(QString  expectedModel   READ expectedModel WRITE setExpectedModel NOTIFY identityChanged)
    Q_PROPERTY(QString  family          READ family                             NOTIFY identityChanged)
    Q_PROPERTY(QString  ip              READ ip         WRITE setIp             NOTIFY ipChanged)
    Q_PROPERTY(bool     active          READ active     WRITE setActive         NOTIFY activeChanged)
    Q_PROPERTY(bool     connected       READ connected                          NOTIFY connectedChanged)
    // Connected through the older TCP 37256 protocol (R1 / R1M): only recording works
    Q_PROPERTY(bool     legacyProtocol  READ legacyProtocol                     NOTIFY connectedChanged)
    Q_PROPERTY(QString  model           READ model                              NOTIFY identityChanged)
    Q_PROPERTY(QString  hardwareId      READ hardwareId                         NOTIFY identityChanged)
    Q_PROPERTY(QString  cameraFirmware  READ cameraFirmware                     NOTIFY identityChanged)
    Q_PROPERTY(QString  gimbalFirmware  READ gimbalFirmware                     NOTIFY identityChanged)
    Q_PROPERTY(QString  zoomFirmware    READ zoomFirmware                       NOTIFY identityChanged)

    // Capabilities (from the hardware ID, else from the role)
    Q_PROPERTY(bool     hasZoom         READ hasZoom                            NOTIFY identityChanged)
    Q_PROPERTY(bool     hasThermal      READ hasThermal                         NOTIFY identityChanged)
    Q_PROPERTY(bool     hasGimbal       READ hasGimbal                          NOTIFY identityChanged)
    Q_PROPERTY(bool     hasPhoto        READ hasPhoto                           NOTIFY identityChanged)
    Q_PROPERTY(bool     hasImageModes   READ hasImageModes                      NOTIFY identityChanged)
    Q_PROPERTY(bool     hasVideoOutput  READ hasVideoOutput                     NOTIFY identityChanged)
    Q_PROPERTY(bool     hasSubStream    READ hasSubStream                       NOTIFY identityChanged)
    Q_PROPERTY(double   yawLimit        READ yawLimit                           NOTIFY identityChanged)

    // Recording / storage / system info (0x0A)
    Q_PROPERTY(int      recordState     READ recordState                        NOTIFY systemInfoChanged)
    Q_PROPERTY(bool     recording       READ recording                          NOTIFY systemInfoChanged)
    Q_PROPERTY(bool     sdCardMissing   READ sdCardMissing                      NOTIFY systemInfoChanged)
    Q_PROPERTY(int      recordingSeconds READ recordingSeconds                  NOTIFY recordingSecondsChanged)
    Q_PROPERTY(int      motionMode      READ motionMode                         NOTIFY systemInfoChanged)
    Q_PROPERTY(int      mountingDir     READ mountingDir                        NOTIFY systemInfoChanged)
    Q_PROPERTY(int      zoomLinkage     READ zoomLinkage                        NOTIFY systemInfoChanged)
    Q_PROPERTY(int      videoOutput     READ videoOutput                        NOTIFY systemInfoChanged)

    // Zoom
    Q_PROPERTY(double   zoom            READ zoom                               NOTIFY zoomChanged)
    Q_PROPERTY(double   maxZoom         READ maxZoom                            NOTIFY zoomChanged)
    // A8 mini: no digital zoom while the recording stream is 4K
    Q_PROPERTY(bool     zoomAvailable   READ zoomAvailable                      NOTIFY zoomChanged)

    // Gimbal attitude (degrees)
    Q_PROPERTY(bool     attitudeValid   READ attitudeValid                      NOTIFY attitudeChanged)
    Q_PROPERTY(double   yaw             READ yaw                                NOTIFY attitudeChanged)
    Q_PROPERTY(double   pitch           READ pitch                              NOTIFY attitudeChanged)
    Q_PROPERTY(double   roll            READ roll                               NOTIFY attitudeChanged)

    // Imaging / thermal
    Q_PROPERTY(int      imageMode       READ imageMode                          NOTIFY imageModeChanged)
    Q_PROPERTY(int      palette         READ palette                            NOTIFY thermalChanged)
    Q_PROPERTY(int      irGain          READ irGain                             NOTIFY thermalChanged)
    Q_PROPERTY(int      thermalOutputMode READ thermalOutputMode                NOTIFY thermalChanged)
    Q_PROPERTY(int      envCorrection   READ envCorrection                      NOTIFY envChanged)
    Q_PROPERTY(bool     envParamsValid  READ envParamsValid                     NOTIFY envChanged)
    Q_PROPERTY(double   envDistance     READ envDistance                        NOTIFY envChanged)
    Q_PROPERTY(double   envEmissivity   READ envEmissivity                      NOTIFY envChanged)
    Q_PROPERTY(double   envHumidity     READ envHumidity                        NOTIFY envChanged)
    Q_PROPERTY(double   envAirTemp      READ envAirTemp                         NOTIFY envChanged)
    Q_PROPERTY(double   envReflectedTemp READ envReflectedTemp                  NOTIFY envChanged)

    // Temperature measurement. Modes: 0 off, 1 once, 2 continuous (5 Hz)
    Q_PROPERTY(int      globalTempMode  READ globalTempMode                     NOTIFY globalTempChanged)
    Q_PROPERTY(bool     globalTempValid READ globalTempValid                    NOTIFY globalTempChanged)
    Q_PROPERTY(double   globalTempMax   READ globalTempMax                      NOTIFY globalTempChanged)
    Q_PROPERTY(double   globalTempMin   READ globalTempMin                      NOTIFY globalTempChanged)
    Q_PROPERTY(int      globalMaxX      READ globalMaxX                         NOTIFY globalTempChanged)
    Q_PROPERTY(int      globalMaxY      READ globalMaxY                         NOTIFY globalTempChanged)
    Q_PROPERTY(int      globalMinX      READ globalMinX                         NOTIFY globalTempChanged)
    Q_PROPERTY(int      globalMinY      READ globalMinY                         NOTIFY globalTempChanged)

    Q_PROPERTY(int      pointTempMode   READ pointTempMode                      NOTIFY pointTempChanged)
    Q_PROPERTY(bool     pointTempValid  READ pointTempValid                     NOTIFY pointTempChanged)
    Q_PROPERTY(double   pointTemp       READ pointTemp                          NOTIFY pointTempChanged)
    Q_PROPERTY(int      pointX          READ pointX                             NOTIFY pointTempChanged)
    Q_PROPERTY(int      pointY          READ pointY                             NOTIFY pointTempChanged)

    Q_PROPERTY(int      boxTempMode     READ boxTempMode                        NOTIFY boxTempChanged)
    Q_PROPERTY(bool     boxTempValid    READ boxTempValid                       NOTIFY boxTempChanged)
    Q_PROPERTY(QRect    box             READ box                                NOTIFY boxTempChanged)
    Q_PROPERTY(double   boxTempMax      READ boxTempMax                         NOTIFY boxTempChanged)
    Q_PROPERTY(double   boxTempMin      READ boxTempMin                         NOTIFY boxTempChanged)
    Q_PROPERTY(int      boxMaxX         READ boxMaxX                            NOTIFY boxTempChanged)
    Q_PROPERTY(int      boxMaxY         READ boxMaxY                            NOTIFY boxTempChanged)
    Q_PROPERTY(int      boxMinX         READ boxMinX                            NOTIFY boxTempChanged)
    Q_PROPERTY(int      boxMinY         READ boxMinY                            NOTIFY boxTempChanged)

    // HDMI MAVLink OSD (0x4B) and file naming (0x49): -1 = camera did not answer
    Q_PROPERTY(int      hdmiOsd         READ hdmiOsd                            NOTIFY systemInfoChanged)
    Q_PROPERTY(int      photoNaming     READ photoNaming                        NOTIFY systemInfoChanged)
    Q_PROPERTY(int      videoNaming     READ videoNaming                        NOTIFY systemInfoChanged)

    // Encoding: keys enc (1 H.264, 2 H.265), width, height, bitrate (kbps), fps
    Q_PROPERTY(QVariantMap recordCodec  READ recordCodec                        NOTIFY codecChanged)
    Q_PROPERTY(QVariantMap mainCodec    READ mainCodec                          NOTIFY codecChanged)
    Q_PROPERTY(QVariantMap subCodec     READ subCodec                           NOTIFY codecChanged)
    // Settings sent to the camera that it does not report yet (the ZT6 applies them after a restart)
    Q_PROPERTY(QVariantMap pendingRecordCodec READ pendingRecordCodec           NOTIFY codecChanged)
    Q_PROPERTY(QVariantMap pendingMainCodec   READ pendingMainCodec             NOTIFY codecChanged)
    Q_PROPERTY(QVariantMap pendingSubCodec    READ pendingSubCodec              NOTIFY codecChanged)
    Q_PROPERTY(bool        restartPending     READ restartPending               NOTIFY codecChanged)
    // Soft restart (0x80): -1 not tried yet, 0 the camera did not answer (unsupported firmware), 1 works
    Q_PROPERTY(int         rebootSupport      READ rebootSupport                NOTIFY rebootSupportChanged)

public:
    enum RecordState { RecordOff = 0, RecordOn = 1, RecordNoCard = 2, RecordDataLoss = 3 };
    Q_ENUM(RecordState)
    enum MotionMode { MotionLock = 0, MotionFollow = 1, MotionFpv = 2 };
    Q_ENUM(MotionMode)
    enum CenterMode { CenterReturn = 1, CenterAndDown = 2, CenterOnly = 3, DownOnly = 4 };
    Q_ENUM(CenterMode)
    enum TempMode { TempOff = 0, TempOnce = 1, TempContinuous = 2 };
    Q_ENUM(TempMode)
    enum Stream { StreamRecord = 0, StreamMain = 1, StreamSub = 2 };
    Q_ENUM(Stream)
    enum FileNaming { NamingIndex = 1, NamingTimestamp = 2 };
    Q_ENUM(FileNaming)
    enum NoticeLevel { NoticeInfo = 0, NoticeSuccess = 1, NoticeWarning = 2, NoticeError = 3 };
    Q_ENUM(NoticeLevel)

    // Coordinate space of the thermal temperature measurement (sensor pixels)
    static constexpr int kThermalWidth  = 640;
    static constexpr int kThermalHeight = 512;
    static constexpr quint16 kSdkPort   = 37260;

    SiYiSdkCamera(const QString& role, const QString& ip, QObject* parent = nullptr);
    ~SiYiSdkCamera() override;

    QString role()          const { return _role; }
    QString expectedModel() const { return _expectedModel; }
    void    setExpectedModel(const QString& model);
    QString family()        const;
    QString ip()            const { return _ip.toString(); }
    void    setIp           (const QString& ip);
    Q_INVOKABLE void setIpFromUrl(const QString& url);
    bool    active()        const { return _active; }
    void    setActive       (bool active);
    bool    connected()     const { return _connected; }
    bool    legacyProtocol()const { return _connected && _viaLegacy; }
    /// Fall back to the older TCP 37256 protocol when the camera does not answer the SDK (R1 / R1M)
    void    setLegacyFallback(bool enable);
    QString model()         const { return _name(); }
    QString hardwareId()    const { return _hardwareId; }
    QString cameraFirmware()const { return _cameraFirmware; }
    QString gimbalFirmware()const { return _gimbalFirmware; }
    QString zoomFirmware()  const { return _zoomFirmware; }
    bool    hasZoom()       const;
    bool    hasThermal()    const;
    bool    hasGimbal()     const;
    bool    hasPhoto()      const;
    bool    hasImageModes() const { return hasThermal(); }
    bool    hasVideoOutput()const;
    bool    hasSubStream()  const;
    double  yawLimit()      const;

    int     recordState()   const { return _recordState; }
    bool    recording()     const { return _recordState == RecordOn || _recordState == RecordDataLoss; }
    bool    sdCardMissing() const { return _recordState == RecordNoCard; }
    int     recordingSeconds() const;
    int     motionMode()    const { return _motionMode; }
    int     mountingDir()   const { return _mountingDir; }
    int     zoomLinkage()   const { return _zoomLinkage; }
    int     videoOutput()   const { return _videoOutput; }

    double  zoom()          const { return _zoom; }
    double  maxZoom()       const { return _maxZoom; }
    bool    zoomAvailable() const;
    int     hdmiOsd()       const { return _hdmiOsd; }
    int     photoNaming()   const { return _photoNaming; }
    int     videoNaming()   const { return _videoNaming; }

    bool    attitudeValid() const { return _attitudeValid; }
    double  yaw()           const { return _yaw; }
    double  pitch()         const { return _pitch; }
    double  roll()          const { return _roll; }

    int     imageMode()     const { return _imageMode; }
    int     palette()       const { return _palette; }
    int     irGain()        const { return _irGain; }
    int     thermalOutputMode() const { return _thermalOutputMode; }
    int     envCorrection() const { return _envCorrection; }
    bool    envParamsValid()const { return _envParamsValid; }
    double  envDistance()   const { return _envDistance; }
    double  envEmissivity() const { return _envEmissivity; }
    double  envHumidity()   const { return _envHumidity; }
    double  envAirTemp()    const { return _envAirTemp; }
    double  envReflectedTemp() const { return _envReflectedTemp; }

    int     globalTempMode()  const { return _globalTempMode; }
    bool    globalTempValid() const { return _globalTempValid; }
    double  globalTempMax()   const { return _globalTempMax; }
    double  globalTempMin()   const { return _globalTempMin; }
    int     globalMaxX()      const { return _globalMaxX; }
    int     globalMaxY()      const { return _globalMaxY; }
    int     globalMinX()      const { return _globalMinX; }
    int     globalMinY()      const { return _globalMinY; }

    int     pointTempMode()   const { return _pointTempMode; }
    bool    pointTempValid()  const { return _pointTempValid; }
    double  pointTemp()       const { return _pointTemp; }
    int     pointX()          const { return _pointX; }
    int     pointY()          const { return _pointY; }

    int     boxTempMode()     const { return _boxTempMode; }
    bool    boxTempValid()    const { return _boxTempValid; }
    QRect   box()             const { return _box; }
    double  boxTempMax()      const { return _boxTempMax; }
    double  boxTempMin()      const { return _boxTempMin; }
    int     boxMaxX()         const { return _boxMaxX; }
    int     boxMaxY()         const { return _boxMaxY; }
    int     boxMinX()         const { return _boxMinX; }
    int     boxMinY()         const { return _boxMinY; }

    QVariantMap recordCodec() const { return _codec[StreamRecord]; }
    QVariantMap mainCodec()   const { return _codec[StreamMain]; }
    QVariantMap subCodec()    const { return _codec[StreamSub]; }
    QVariantMap pendingRecordCodec() const { return _pendingCodec[StreamRecord]; }
    QVariantMap pendingMainCodec()   const { return _pendingCodec[StreamMain]; }
    QVariantMap pendingSubCodec()    const { return _pendingCodec[StreamSub]; }
    bool        restartPending()     const { return !_pendingCodec[StreamRecord].isEmpty() || !_pendingCodec[StreamMain].isEmpty() || !_pendingCodec[StreamSub].isEmpty(); }
    int         rebootSupport()      const { return _rebootSupport; }

    // ---- Commands ----
    Q_INVOKABLE void refreshAll         ();
    Q_INVOKABLE void takePhoto          ();
    Q_INVOKABLE void startRecording     ();
    Q_INVOKABLE void stopRecording      ();
    Q_INVOKABLE void toggleRecording    ();
    Q_INVOKABLE void zoomIn             ();
    Q_INVOKABLE void zoomOut            ();
    Q_INVOKABLE void zoomStop           ();
    Q_INVOKABLE void setZoom            (double multiple);
    Q_INVOKABLE void center             (int mode = CenterReturn);
    Q_INVOKABLE void setGimbalAngle     (double yawDeg, double pitchDeg);
    Q_INVOKABLE void rotate             (int yawSpeed, int pitchSpeed);
    Q_INVOKABLE void setMotionMode      (int mode);
    Q_INVOKABLE void setImageMode       (int mode);
    Q_INVOKABLE void setPalette         (int palette);
    Q_INVOKABLE void setIrGain          (int gain);
    Q_INVOKABLE void setThermalOutputMode(int mode);
    Q_INVOKABLE void setEnvCorrection   (bool on);
    Q_INVOKABLE void setEnvParams       (double distanceM, double emissivityPct, double humidityPct,
                                         double airTempC, double reflectedTempC);
    Q_INVOKABLE void measureGlobal      (int mode);
    Q_INVOKABLE void measurePoint       (int x, int y, int mode);
    Q_INVOKABLE void measureBox         (int x1, int y1, int x2, int y2, int mode);
    Q_INVOKABLE void stopAllMeasurements();
    Q_INVOKABLE void refreshShutter     ();
    Q_INVOKABLE void toggleZoomLinkage  ();
    Q_INVOKABLE void setVideoOutput     (int output);   // 0 HDMI, 1 CVBS, 2 off (gimbal restart needed)
    Q_INVOKABLE void setCodec           (int stream, int enc, int width, int height, int bitrateKbps);
    Q_INVOKABLE void setHdmiOsd         (bool on);
    Q_INVOKABLE void setFileNaming      (int fileType, int nameType);  // fileType 0 photo, 2 video
    Q_INVOKABLE void formatSdCard       ();
    /// Sets the camera clock to this device's UTC time. announce: show the result (Sync clock button)
    Q_INVOKABLE void syncTime           (bool announce = false);
    Q_INVOKABLE void reboot             (bool camera, bool gimbal);

    // For tests: feed bytes as if they came from the camera
    void injectDatagram(const QByteArray& datagram) { _handleBytes(datagram); }

signals:
    void ipChanged          ();
    void rebootSupportChanged();
    void activeChanged      ();
    void connectedChanged   ();
    void identityChanged    ();
    void systemInfoChanged  ();
    void recordingSecondsChanged();
    void zoomChanged        ();
    void attitudeChanged    ();
    void imageModeChanged   ();
    void thermalChanged     ();
    void envChanged         ();
    void globalTempChanged  ();
    void pointTempChanged   ();
    void boxTempChanged     ();
    void codecChanged       ();
    // Human readable feedback for a toast. level: NoticeLevel
    void notice             (const QString& text, int level);

private slots:
    void _readPending       ();
    void _tick              ();

private:
    void    _send               (quint8 cmd, const QByteArray& data = QByteArray());
    void    _handleBytes        (const QByteArray& bytes);
    void    _handleFrame        (const SiYiSdk::Frame& frame);
    void    _setConnected       (bool connected);
    void    _resetState         ();
    void    _requestIdentity    ();
    void    _requestThermalState();
    void    _setRecordState     (int state);
    void    _updateModel        (int typeCode);
    double  _zoomCap            () const;
    void    _acceptZoom         (double zoom, const SiYiSdk::Frame& frame);
    QString _rebootKey          () const;
    QString _linkageKey         () const { return QStringLiteral("SiYiSdk/zoomLinkage/%1").arg(_name()); }
    void    _handleLegacyFrame  (quint8 cmd, const QByteArray& data);
    void    _requestLegacyState ();
    QString _name               () const { return _model.isEmpty() ? (_expectedModel.isEmpty() ? _role : _expectedModel) : _model; }
    static double _temp         (quint16 raw);
    static QString _version     (quint32 raw);

    QString         _role;
    QHostAddress    _ip;
    QUdpSocket*     _socket = nullptr;
    SiYiSdk::Parser _parser;
    QTimer          _timer;
    QTimer          _rebootAckTimer;    // no reply to 0x80 -> tell the user
    int             _rebootSupport = -1;
    QTimer          _timeAckTimer;      // Sync clock button: no reply -> tell the user
    QElapsedTimer   _sinceRx;
    SiYiLegacyLink* _legacy = nullptr;
    bool            _legacyFallback = false;
    bool            _viaLegacy = false;     // the current connection uses the legacy link
    QElapsedTimer   _sdkSilent;             // how long the SDK has been unanswered
    quint16         _seq = 0;
    quint32         _tickCount = 0;
    bool            _active = false;
    bool            _connected = false;

    QString         _model;
    QString         _hardwareId;
    QString         _cameraFirmware;
    QString         _gimbalFirmware;
    QString         _zoomFirmware;
    enum Family { FamilyUnknown, FamilyZT6, FamilyZT30, FamilyZR, FamilyA8, FamilyA2, FamilyR1 };
    Family          _family = FamilyUnknown;
    Family          _effectiveFamily() const;   // identified family, else the expected one
    QString         _expectedModel;
    bool            _familyFromFirmware = false;

    int             _recordState = -1;
    QElapsedTimer   _recordingSince;
    int             _lastRecordingSeconds = 0;
    bool            _pendingRecordStart = false;
    bool            _pendingRecordStop = false;
    int             _motionMode = -1;
    int             _mountingDir = -1;
    int             _zoomLinkage = -1;
    bool            _linkageRestoreDone = false;    // once per connection
    int             _videoOutput = -1;
    int             _hdmiOsd = -1;
    int             _photoNaming = -1;
    int             _videoNaming = -1;

    double          _zoom = 1.0;
    double          _maxZoom = 0.0;

    bool            _attitudeValid = false;
    double          _yaw = 0;
    double          _pitch = 0;
    double          _roll = 0;

    int             _imageMode = -1;
    int             _palette = -1;
    int             _irGain = -1;
    int             _thermalOutputMode = -1;

    // Env correction: which command IDs carry parameters vs the on/off switch
    quint8          _envParamsGetCmd = SiYiSdk::CmdEnvA_Get;   // SDK guide v0.1.0 assignment
    quint8          _envSwitchGetCmd = SiYiSdk::CmdEnvB_Get;
    int             _envCorrection = -1;
    bool            _envParamsValid = false;
    double          _envDistance = 0;
    double          _envEmissivity = 0;
    double          _envHumidity = 0;
    double          _envAirTemp = 0;
    double          _envReflectedTemp = 0;

    int             _globalTempMode = 0;
    bool            _globalTempValid = false;
    double          _globalTempMax = 0;
    double          _globalTempMin = 0;
    int             _globalMaxX = 0, _globalMaxY = 0, _globalMinX = 0, _globalMinY = 0;

    int             _pointTempMode = 0;
    bool            _pointTempValid = false;
    double          _pointTemp = 0;
    int             _pointX = 0, _pointY = 0;

    int             _boxTempMode = 0;
    bool            _boxTempValid = false;
    QRect           _box;
    double          _boxTempMax = 0;
    double          _boxTempMin = 0;
    int             _boxMaxX = 0, _boxMaxY = 0, _boxMinX = 0, _boxMinY = 0;

    QVariantMap     _codec[3];
    QVariantMap     _pendingCodec[3];
    bool            _pendingAfterReconnect[3] = { false, false, false };
    bool            _timeSynced = false;
};
