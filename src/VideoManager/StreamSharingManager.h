#ifndef StreamSharingManager_H
#define StreamSharingManager_H

#include <QObject>
#include <QHash>
#include <QJsonArray>
#include <QJsonObject>
#include <QJsonValue>
#include <QNetworkAccessManager>
#include <QSet>
#include <QSslCertificate>
#include <QSslKey>
#include <QSslSocket>
#include <QTimer>
#include <QWebSocket>

class GstVideoReceiver;
class GstShareBridge;
class QNetworkReply;
class VideoManager;

class StreamSharingManager : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString serverUrl READ serverUrl WRITE setServerUrl NOTIFY settingsChanged)
    Q_PROPERTY(QString email READ email WRITE setEmail NOTIFY settingsChanged)
    Q_PROPERTY(QString savedPassword READ savedPassword WRITE setSavedPassword NOTIFY settingsChanged)
    Q_PROPERTY(QString droneId READ droneId WRITE setDroneId NOTIFY settingsChanged)
    Q_PROPERTY(QString institutionId READ institutionId WRITE setInstitutionId NOTIFY settingsChanged)
    Q_PROPERTY(bool superAdmin READ superAdmin NOTIFY availableDronesChanged)
    Q_PROPERTY(QStringList institutionNames READ institutionNames NOTIFY availableDronesChanged)
    Q_PROPERTY(QStringList institutionIds READ institutionIds NOTIFY availableDronesChanged)
    Q_PROPERTY(QString takVideoUrl READ takVideoUrl WRITE setTakVideoUrl NOTIFY settingsChanged)
    Q_PROPERTY(bool serverEnabled READ serverEnabled NOTIFY serverChanged)
    Q_PROPERTY(bool serverStarting READ serverStarting NOTIFY serverChanged)
    Q_PROPERTY(bool serverConnected READ serverConnected NOTIFY serverChanged)
    Q_PROPERTY(QString serverStatus READ serverStatus NOTIFY serverChanged)
    Q_PROPERTY(bool videoAvailable READ videoAvailable NOTIFY videoAvailableChanged)
    Q_PROPERTY(bool takEnabled READ takEnabled WRITE setTakEnabled NOTIFY takChanged)
    Q_PROPERTY(QString takStatus READ takStatus NOTIFY takChanged)
    Q_PROPERTY(QString takPackageName READ takPackageName NOTIFY takChanged)
    Q_PROPERTY(bool takPackageReady READ takPackageReady NOTIFY takChanged)
    Q_PROPERTY(QStringList availableDrones READ availableDrones NOTIFY availableDronesChanged)
    Q_PROPERTY(QString availableStatus READ availableStatus NOTIFY availableDronesChanged)

public:
    explicit StreamSharingManager(VideoManager* videoManager);
    ~StreamSharingManager() override;

    QString serverUrl() const { return _serverUrl; }
    QString email() const { return _email; }
    QString savedPassword() const { return _savedPassword; }
    QString droneId() const { return _droneId; }
    QString institutionId() const { return _institutionId; }
    bool superAdmin() const { return _superAdmin; }
    QStringList institutionNames() const { return _institutionNames; }
    QStringList institutionIds() const { return _institutionIds; }
    QString takVideoUrl() const { return _takVideoUrl; }
    bool serverEnabled() const { return _serverEnabled; }
    bool serverStarting() const { return _serverStarting; }
    bool serverConnected() const { return _serverRegistered; }
    QString serverStatus() const { return _serverStatus; }
    bool videoAvailable() const { return _videoAvailable; }
    bool takEnabled() const { return _takEnabled; }
    QString takStatus() const { return _takStatus; }
    QString takPackageName() const { return _takPackageName; }
    bool takPackageReady() const;
    QStringList availableDrones() const { return _availableDrones; }
    QString availableStatus() const { return _availableStatus; }

    void setServerUrl(const QString& value);
    void setEmail(const QString& value);
    void setSavedPassword(const QString& value);
    void setDroneId(const QString& value);
    void setInstitutionId(const QString& value);
    void setTakVideoUrl(const QString& value);
    void setTakEnabled(bool enabled);

    Q_INVOKABLE void startServer(const QString& password, bool screen);
    Q_INVOKABLE void stopServer();
    Q_INVOKABLE void importTakPackage();
    Q_INVOKABLE void loadAvailableDrones(const QString& password);
    Q_INVOKABLE void selectInstitution(const QString& id, const QString& password);
    void importTakPackageData(const QByteArray& data);
    void onScreenFrame(const QByteArray& data, bool keyFrame);
    void onScreenCaptureStopped(const QString& reason);

signals:
    void settingsChanged();
    void serverChanged();
    void videoAvailableChanged();
    void takChanged();
    void availableDronesChanged();

private:
    void setServerStatus(const QString& value);
    void setTakStatus(const QString& value);
    void openServer();
    void retryServerRegistration(const QString& reason);
    void fetchIceConfiguration();
    void handleServerMessage(const QString& message);
    void handleServerEvent(const QString& event, const QJsonArray& values);
    void sendServerEvent(const QString& event, const QJsonObject& value);
    void sendPeerMessage(const QString& peerId, const QString& type, const QJsonObject& payload);
    void clearPeers();
    GstVideoReceiver* receiver() const;
    bool hasActiveFrames() const;
    void beginServer();
    void startActivePeer(const QString& id);
    void stopActivePeer(const QString& id);
    void setActivePeerAnswer(const QString& id, const QString& sdp);
    void addActivePeerIce(const QString& id, int line, const QString& candidate);
    void openTak();
    void openTakObserver();
    void readTakEvents();
    void sendTakPosition();
    bool loadTakIdentity();
    bool parseTakIdentity(const QByteArray& data);
    void refreshTakVideo();
    void ensureTakVideoAddress();
    void handlePickerMessage(const QString& message);
    void setAvailableStatus(const QString& value);
    QString buildTakPosition(double lat, double lon, double alt, double heading, double speed,
                             const QString& videoUrl) const;

    VideoManager* _videoManager = nullptr;
    GstShareBridge* _screenBridge = nullptr;
    QWebSocket _serverSocket;
    QWebSocket _pickerSocket;
    QNetworkAccessManager _network;
    QTimer _serverPing;
    QTimer _serverRetry;
    QTimer _serverConnectTimer;
    QTimer _registrationTimer;
    QTimer _videoHealthTimer;
    QTimer _pickerTimeout;
    QTimer _takRetry;
    QTimer _takTick;
    QTimer _takProbeTimer;
    QSslSocket _takSocket;
    QSslSocket _takObserverSocket;
    QByteArray _takReadBuffer;
    QSslCertificate _takCertificate;
    QSslKey _takKey;
    QList<QSslCertificate> _takCas;
    QString _serverUrl;
    QString _email;
    QString _savedPassword;
    QString _pickerPassword;
    QString _droneId;
    QString _institutionId;
    QString _accountForceId;
    QStringList _institutionNames;
    QStringList _institutionIds;
    QString _takVideoUrl;
    QString _takPackageName;
    QString _serverStatus;
    QString _takStatus;
    QString _password;
    QString _pilot;
    QString _takHost;
    QString _takPassword;
    QString _senderId;
    QString _socketId;
    QJsonValue _serverForceId;
    QStringList _availableDrones;
    QString _availableStatus;
    QString _stunServer;
    QStringList _turnServers;
    QNetworkReply* _iceReply = nullptr;
    QNetworkReply* _connectivityReply = nullptr;
    QHash<QString, bool> _peers;
    QSet<QString> _pendingPeers;
    quint16 _takPort = 0;
    bool _serverEnabled = false;
    bool _serverStarting = false;
    bool _screenRequested = false;
    bool _screenActive = false;
    bool _screenCapsReady = false;
    qint64 _lastScreenFrameMs = 0;
    bool _serverRegistered = false;
    bool _iceReady = false;
    bool _availabilityPending = false;
    bool _registrationPending = false;
    bool _registrationCheckSent = false;
    bool _videoAvailable = false;
    int _iceAttempts = 0;
    int _registrationAttempts = 0;
    qint64 _videoMissingSince = 0;
    bool _pickerComplete = true;
    bool _superAdmin = false;
    bool _takEnabled = false;
    bool _takUidClear = false;
    bool _takVideoPublishing = false;
};

#endif
