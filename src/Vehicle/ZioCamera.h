/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#pragma once

#include "QGCMAVLink.h"

#include <QtCore/QElapsedTimer>
#include <QtCore/QMap>
#include <QtCore/QObject>
#include <QtCore/QTimer>
#include <QtCore/QVariantMap>

#include <functional>

/// Gremsy ZIO gimbal camera, controlled over MAVLink through the vehicle link.
///
/// The ZIO speaks the MAVLink camera protocol as camera component 101 (MAV_COMP_ID_CAMERA2):
///  - zoom / focus:   MAV_CMD_SET_CAMERA_ZOOM / MAV_CMD_SET_CAMERA_FOCUS
///  - photo / video:  MAV_CMD_SET_CAMERA_MODE, MAV_CMD_IMAGE_START_CAPTURE, MAV_CMD_VIDEO_START/STOP_CAPTURE
///  - status:         CAMERA_INFORMATION, CAMERA_SETTINGS (zoom level), CAMERA_CAPTURE_STATUS, STORAGE_INFORMATION
///  - settings:       Gremsy named values (C_V_DEFOG, C_V_WB, GB_MODE, ...) through PARAM_EXT_SET / PARAM_EXT_VALUE,
///                    uint32 values (Gremsy PayloadSdk zio_sdk.h)
/// The ZIO must be on a MAVLink port the autopilot routes to the GCS (it is found by its camera heartbeat).
///
/// The properties and methods the SiYi camera rail uses (connected, zoom, recording, takePhoto, ...)
/// have the same names as SiYiSdkCamera, so the same rail drives the ZIO.
class ZioCamera : public QObject
{
    Q_OBJECT

    // ---- Same names as SiYiSdkCamera (camera rail) ----
    Q_PROPERTY(bool     connected           READ connected          NOTIFY connectedChanged)
    Q_PROPERTY(QString  model               READ model              NOTIFY infoChanged)
    Q_PROPERTY(QString  role                READ role               CONSTANT)
    Q_PROPERTY(QString  family              READ family             CONSTANT)
    Q_PROPERTY(bool     hasZoom             READ hasZoom            CONSTANT)
    Q_PROPERTY(bool     zoomAvailable       READ zoomAvailable      CONSTANT)
    Q_PROPERTY(double   zoom                READ zoom               NOTIFY zoomChanged)
    Q_PROPERTY(double   maxZoom             READ maxZoom            NOTIFY zoomChanged)
    Q_PROPERTY(QVariantList zoomPresets     READ zoomPresets        NOTIFY zoomChanged)   ///< rail presets: the ZIO's own zoom levels
    Q_PROPERTY(bool     hasPhoto            READ hasPhoto           CONSTANT)
    Q_PROPERTY(bool     hasThermal          READ hasThermal         CONSTANT)
    Q_PROPERTY(bool     hasGimbal           READ hasGimbal          CONSTANT)
    Q_PROPERTY(bool     attitudeValid       READ attitudeValid      CONSTANT)
    Q_PROPERTY(double   pitch               READ pitch              CONSTANT)
    Q_PROPERTY(double   yaw                 READ yaw                CONSTANT)
    Q_PROPERTY(bool     recording           READ recording          NOTIFY captureChanged)
    Q_PROPERTY(int      recordingSeconds    READ recordingSeconds   NOTIFY captureChanged)
    Q_PROPERTY(int      recordState         READ recordState        NOTIFY captureChanged)   ///< SiYiSdkCamera::RecordState values
    Q_PROPERTY(bool     sdCardMissing       READ sdCardMissing      NOTIFY storageChanged)

    // ---- ZIO specific ----
    Q_PROPERTY(bool         isZio           READ isZio              CONSTANT)
    Q_PROPERTY(int          componentId     READ componentId        NOTIFY connectedChanged)
    Q_PROPERTY(QString      vendor          READ vendor             NOTIFY infoChanged)
    Q_PROPERTY(QString      firmware        READ firmware           NOTIFY infoChanged)   ///< payload app version (camera component)
    Q_PROPERTY(QString      gimbalFirmware  READ gimbalFirmware     NOTIFY infoChanged)   ///< gimbal component (GIMBAL_DEVICE_INFORMATION)
    Q_PROPERTY(int          cameraMode      READ cameraMode         NOTIFY captureChanged)   ///< 0 photo, 1 video, -1 unknown
    // Photo mode: single photo, or time lapse (the ZIO's interval capture, PayloadSdk time_lapse_photography
    // example): MAV_CMD_IMAGE_START_CAPTURE with an interval and a count (0 = until stopped)
    Q_PROPERTY(bool         timelapse           READ timelapse          WRITE setTimelapse          NOTIFY photoModeChanged)
    Q_PROPERTY(double       timelapseInterval   READ timelapseInterval  WRITE setTimelapseInterval  NOTIFY photoModeChanged)  ///< seconds
    Q_PROPERTY(int          timelapseCount      READ timelapseCount     WRITE setTimelapseCount     NOTIFY photoModeChanged)  ///< 0 = until stopped
    Q_PROPERTY(bool         timelapseRunning    READ timelapseRunning   NOTIFY captureChanged)
    Q_PROPERTY(int          storageStatus   READ storageStatus      NOTIFY storageChanged)   ///< STORAGE_STATUS, -1 unknown
    Q_PROPERTY(double       storageTotalMiB READ storageTotalMiB    NOTIFY storageChanged)
    Q_PROPERTY(double       storageFreeMiB  READ storageFreeMiB     NOTIFY storageChanged)
    Q_PROPERTY(QVariantMap  settings        READ settings           NOTIFY settingsChanged)  ///< Gremsy name -> value (only those read back)
    Q_PROPERTY(bool         payloadAppSeen  READ payloadAppSeen     NOTIFY connectedChanged) ///< the ZIO's payload app (component 26) answers

public:
    /// How messages reach the vehicle link (set by Vehicle; tests use a fake)
    struct Transport {
        std::function<bool()>                           available;      ///< a link is up
        std::function<uint8_t()>                        gcsSystemId;
        std::function<uint8_t()>                        gcsComponentId;
        std::function<uint8_t()>                        channel;        ///< mavlink channel of the link
        std::function<uint8_t()>                        targetSystem;   ///< vehicle system id
        std::function<void(const mavlink_message_t&)>   send;
    };

    // Gremsy setting names. Values from the ZIO's camera definition file (Gremsy_ZIO Payload_012.xml,
    // ZIO 3.0.1, downloaded by QGC); PayloadSdk zio_sdk.h is out of date for several of them
    static constexpr const char* kDefog         = "C_V_DEFOG";      ///< 3 off, 2 on
    static constexpr const char* kDefogLevel    = "C_V_DEFOG_LV";   ///< 0 lowest .. 3 high
    static constexpr const char* kHighSens      = "C_V_HS";         ///< 3 off, 2 on (more gain in low light)
    static constexpr const char* kIcr           = "C_V_ICR";        ///< 2 auto, 3 manual (night mode: IR-cut filter out)
    static constexpr const char* kIcrManual     = "C_V_ICR_MAN";    ///< 2 on, 3 off (when C_V_ICR is manual)
    static constexpr const char* kIcrThreshold  = "C_V_ICR_THR";    ///< 0..255, switch level in auto
    static constexpr const char* kWhiteBalance  = "C_V_WB";         ///< 0 auto, 1 indoor, 2 outdoor, 3 one push, 4 ATW, 5 manual
    static constexpr const char* kRedGain       = "C_V_RGAIN";      ///< 0..255 (manual white balance)
    static constexpr const char* kBlueGain      = "C_V_BGAIN";      ///< 0..255 (manual white balance)
    static constexpr const char* kExposure      = "C_V_AE";         ///< 0 auto, 3 manual, 10 shutter, 11 iris, 13 bright, 14 gain
    static constexpr const char* kMinShutter    = "C_V_MinSP";      ///< full auto: slowest shutter, 13 = 1/10 .. 29 = 1/2000
    static constexpr const char* kShutter       = "C_V_SP";         ///< 6 = 1/1 .. 13 = 1/10 .. 29 = 1/2000 .. 33 = 1/10000
    static constexpr const char* kIris          = "C_V_IrP";        ///< 25 = F2.0 .. 5 = F11
    static constexpr const char* kGainHS        = "C_V_GAIN_HS";    ///< 1 = 0 dB .. 17 = 48 dB, 3 dB steps (high sensitivity on)
    static constexpr const char* kGainLS        = "C_V_GAIN_LS";    ///< 1 = 0 dB .. 13 = 36 dB (high sensitivity off)
    static constexpr const char* kBrightHS      = "C_V_BrP_HS";     ///< 0..41 (high sensitivity on)
    static constexpr const char* kBrightLS      = "C_V_BrP_LS";     ///< 0..37 (high sensitivity off)
    static constexpr const char* kFlip          = "C_V_FLIP";       ///< 2 on, 3 off
    static constexpr const char* kFreeze        = "C_V_FREEZE";     ///< 2 on, 3 off (holds the video picture)
    static constexpr const char* kZoomMode      = "C_V_ZM_MODE";    ///< 0 combine (to 240x), 2 super resolution (to 30x)
    static constexpr const char* kZoomLevelSR   = "C_V_ZM_SR_LV";   ///< super resolution zoom level: 0 = 1x, 1 = 2x, 2 = 4x .. 15 = 30x (2x steps)
    static constexpr const char* kZoomLevelCB   = "C_V_ZM_CB_LV";   ///< combine zoom level: 0 = 1x, 1 = 10x, 2 = 20x, 3 = 40x, 4 = 80x, 5 = 120x, 6 = 240x
    static constexpr const char* kFocusMode     = "C_V_FM";         ///< 0 manual, 1 auto, 2 one push
    static constexpr const char* kAutoFocusMode = "C_V_FA";         ///< 0 normal (continuous), 2 zoom trigger
    static constexpr const char* kFocusValue    = "C_V_FV";         ///< 0..61440, lens position in manual focus
    static constexpr const char* kGimbalMode    = "GB_MODE";        ///< 0 off, 1 lock, 2 follow, 3 mapping, 4 return home
    static constexpr const char* kOsdMode       = "OSD_MODE";       ///< 0 off, 1 debug, 2 status (drawn into the video, Ethernet too)
    static constexpr const char* kObjectDetect  = "TRACK_MODE";     ///< object detection: 1 on, 0 off

    // Restart through the ZIO's payload app (PayloadSdk setPayloadRestartApps): MAV_CMD_USER_4 to
    // component 26 (MAV_COMP_ID_USER2) with param1 = 4, param2 = 4, param3 = what to restart
    enum RestartTarget { RestartPayloadApp = 0, RestartStreaming = 1, RestartTracking = 2, RestartWebUi = 3,
                         RestartGimbalApp = 4, RestartWholePayload = 5 };
    Q_ENUM(RestartTarget)
    static constexpr int    kPayloadAppComponent = MAV_COMP_ID_USER2;

    static constexpr int    kHeartbeatTimeoutMs = 3000;
    static constexpr int    kPollMs             = 1000;
    static constexpr int    kGimbalInfoRequests = 5;        ///< asks the gimbal (component 154) for its version, every 5 s
    static constexpr int    kTimelapseGraceMs   = 3000;

    explicit ZioCamera(QObject* parent = nullptr);

    void setTransport(const Transport& transport) { _transport = transport; }

    /// Every MAVLink message of the vehicle's system (Vehicle::mavlinkMessageReceived)
    void handleMessage(const mavlink_message_t& message);

    // Camera rail
    Q_INVOKABLE void zoomIn         ();
    Q_INVOKABLE void zoomOut        ();
    Q_INVOKABLE void zoomStop       ();
    Q_INVOKABLE void setZoom        (double factor);
    Q_INVOKABLE void takePhoto      ();
    Q_INVOKABLE void toggleRecording();
    Q_INVOKABLE void center         (int mode = 0);
    Q_INVOKABLE void refreshAll     ();
    Q_INVOKABLE void resetSettings  ();     ///< camera settings back to the ZIO's defaults (MAV_CMD_RESET_CAMERA_SETTINGS)
    Q_INVOKABLE void formatStorage  ();     ///< erases the ZIO's SD card (MAV_CMD_STORAGE_FORMAT)

    // ZIO settings
    Q_INVOKABLE void setSetting     (const QString& name, int value);
    Q_INVOKABLE int  setting        (const QString& name) const { return _settings.value(name, -1).toInt(); }
    Q_INVOKABLE void autoFocus      ();
    Q_INVOKABLE void resetGimbal    () { setSetting(kGimbalMode, 4); }
    Q_INVOKABLE void restart        (int target = RestartWholePayload);

    bool        connected       () const { return _connected; }
    QString     model           () const { return _model.isEmpty() ? QStringLiteral("ZIO") : _model; }
    QString     role            () const { return QStringLiteral("ZIO"); }
    QString     family          () const { return QStringLiteral("ZIO"); }
    bool        hasZoom         () const { return true; }
    bool        zoomAvailable   () const { return true; }
    double      zoom            () const { return _zoom; }
    double      maxZoom         () const;
    QVariantList zoomPresets    () const;
    bool        hasPhoto        () const { return true; }
    bool        hasThermal      () const { return false; }
    bool        hasGimbal       () const { return false; }      ///< aimed through ArduPilot / RC, no attitude here
    bool        attitudeValid   () const { return false; }
    double      pitch           () const { return 0; }
    double      yaw             () const { return 0; }
    bool        recording       () const { return _recording; }
    int         recordingSeconds() const;
    int         recordState     () const;
    bool        sdCardMissing   () const { return _storageStatus == STORAGE_STATUS_EMPTY; }

    bool        isZio           () const { return true; }
    int         componentId     () const { return _compId; }
    QString     vendor          () const { return _vendor; }
    QString     firmware        () const { return _firmware; }
    QString     gimbalFirmware  () const { return _gimbalFirmware; }
    int         cameraMode      () const { return _cameraMode; }
    bool        timelapse           () const { return _timelapse; }
    double      timelapseInterval   () const { return _timelapseInterval; }
    int         timelapseCount      () const { return _timelapseCount; }
    bool        timelapseRunning    () const { return _timelapseRunning; }
    void        setTimelapse        (bool on);
    void        setTimelapseInterval(double seconds);
    void        setTimelapseCount   (int count);
    int         storageStatus   () const { return _storageStatus; }
    double      storageTotalMiB () const { return _storageTotal; }
    double      storageFreeMiB  () const { return _storageFree; }
    QVariantMap settings        () const { return _settings; }
    bool        payloadAppSeen  () const { return _payloadAppSeen; }

signals:
    void connectedChanged   ();
    void infoChanged        ();
    void zoomChanged        ();
    void captureChanged     ();
    void photoModeChanged   ();
    void storageChanged     ();
    void settingsChanged    ();
    void notice             (const QString& text, int level);   ///< SiYiSdkCamera::NoticeLevel values

protected:
    virtual qint64 _nowMs() const;      ///< overridable by tests

private:
    enum NoticeLevel { NoticeInfo = 0, NoticeSuccess = 1, NoticeWarning = 2, NoticeError = 3 };

    void _poll                  ();
    void _setConnected          (bool connected);
    void _sendCommand           (uint16_t command, float p1 = 0, float p2 = 0, float p3 = 0, float p4 = 0, float p5 = 0, float p6 = 0, float p7 = 0);
    void _requestGimbalInformation();
    static QString _versionString(uint32_t v);
    void _setCameraMode         (int mode);
    void _requestSettingsList   ();
    void _handleHeartbeat       (const mavlink_message_t& message);
    void _handleCameraInformation(const mavlink_message_t& message);
    void _handleCameraSettings  (const mavlink_message_t& message);
    void _handleCaptureStatus   (const mavlink_message_t& message);
    void _handleStorage         (const mavlink_message_t& message);
    void _handleParamExtValue   (const mavlink_message_t& message);
    void _handleParamExtAck     (const mavlink_message_t& message);
    void _handleCommandAck      (const mavlink_message_t& message);
    static QString _paramId     (const char* raw16);
    static int     _paramValue  (const char* raw128, uint8_t type);

    Transport       _transport;
    QTimer          _pollTimer;
    int             _compId             = -1;       ///< ZIO component, -1 until its heartbeat is seen
    bool            _connected          = false;
    qint64          _lastHeartbeatMs    = 0;
    int             _pollCount          = 0;

    QString         _model;
    QString         _vendor;
    QString         _firmware;
    QString         _gimbalFirmware;
    int             _gimbalInfoRequests = 0;
    double          _zoom               = 1.0;
    int             _cameraMode         = -1;
    bool            _timelapse          = false;
    double          _timelapseInterval  = 5;
    int             _timelapseCount     = 0;
    bool            _timelapseRunning   = false;
    qint64          _timelapseStartMs   = 0;
    void            _savePhotoMode      ();
    void            _sendPayloadAppCommand  (float p1, float p2, float p3, float p4, float p5, float p6, float p7);
    bool            _recording          = false;
    qint64          _recordingStartMs   = 0;        ///< local estimate when the camera gives no time
    uint32_t        _recordingTimeMs    = 0;
    qint64          _recordingTimeAtMs  = 0;
    int             _storageStatus      = -1;
    double          _storageTotal       = 0;
    double          _storageFree        = 0;
    QVariantMap     _settings;
    bool            _payloadAppSeen     = false;    ///< heartbeat from component 26 seen

    // Zoom to a factor: the nearest of the ZIO's zoom levels (C_V_ZM_SR_LV / C_V_ZM_CB_LV)
    int             _zoomLevelIndex     (double factor) const;
};
