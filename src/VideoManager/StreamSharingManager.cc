#include "StreamSharingManager.h"

#include "GstVideoReceiver.h"
#include "GstShareBridge.h"
#include "MultiVehicleManager.h"
#include "QGCApplication.h"
#include "QGCToolbox.h"
#include "Vehicle.h"
#include "VehicleLinkManager.h"
#include "VideoManager.h"

#include <QBuffer>
#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QNetworkInterface>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSettings>
#include <QSslConfiguration>
#include <QStandardPaths>
#include <QUuid>
#include <QXmlStreamReader>
#include <QtGui/private/qzipreader_p.h>

#ifdef Q_OS_ANDROID
#include <openssl/pkcs12.h>
#endif

#ifdef Q_OS_ANDROID
#include <jni.h>
#include <QtAndroidExtras/QAndroidJniObject>
#include <QtAndroidExtras/QAndroidJniEnvironment>
#endif

namespace {
QPair<QByteArray, QByteArray> h264ParameterSets(const QByteArray& data)
{
    QByteArray sps;
    QByteArray pps;
    int offset = 0;
    while (offset + 4 <= data.size()) {
        int prefix = 0;
        for (; offset + 4 <= data.size(); ++offset) {
            if (data[offset] == 0 && data[offset + 1] == 0) {
                if (data[offset + 2] == 1) { prefix = 3; break; }
                if (data[offset + 2] == 0 && data[offset + 3] == 1) { prefix = 4; break; }
            }
        }
        if (!prefix) break;
        const int start = offset + prefix;
        int end = start;
        for (; end + 3 < data.size(); ++end) {
            if (data[end] == 0 && data[end + 1] == 0
                    && (data[end + 2] == 1 || (data[end + 2] == 0 && data[end + 3] == 1))) break;
        }
        if (end + 3 >= data.size()) end = data.size();
        if (start < end) {
            const QByteArray unit = data.mid(start, end - start);
            const int type = static_cast<unsigned char>(unit[0]) & 31;
            if (type == 7 && sps.isEmpty()) sps = unit;
            else if (type == 8 && pps.isEmpty()) pps = unit;
        }
        if (!sps.isEmpty() && !pps.isEmpty()) break;
        offset = end;
    }
    return {sps, pps};
}

bool h264ContainsPicture(const QByteArray& data)
{
    for (int offset = 0; offset + 4 < data.size(); ++offset) {
        if (data[offset] != 0 || data[offset + 1] != 0) continue;
        const int prefix = data[offset + 2] == 1 ? 3
                : data[offset + 2] == 0 && data[offset + 3] == 1 ? 4 : 0;
        if (!prefix) continue;
        const int type = static_cast<unsigned char>(data[offset + prefix]) & 31;
        if (type == 1 || type == 5) return true;
        offset += prefix;
    }
    return false;
}

QString xmlEscape(QString value)
{
    return value.replace('&', "&amp;").replace('<', "&lt;").replace('>', "&gt;")
                .replace('"', "&quot;").replace('\'', "&apos;");
}

QString packagePath()
{
    return QStandardPaths::writableLocation(QStandardPaths::AppDataLocation)
            + "/tak-package.zip";
}

QString uidFor(QString droneId)
{
    QRegularExpression idPattern("^\\s*([A-Za-z0-9_]+)[-_].*?(\\d+)\\s*$");
    QRegularExpressionMatch match = idPattern.match(droneId);
    if (!match.hasMatch()) return QString();
    QString family = match.captured(1).toLower();
    bool ok = false;
    int id = match.captured(2).toInt(&ok);
    if (!ok || id < 1) return QString();
    QRegularExpression alfaPattern("^alfa_[a-z_]*_(\\d+)$");
    QRegularExpressionMatch alfa = alfaPattern.match(family);
    if (alfa.hasMatch()) {
        id = alfa.captured(1).toInt(&ok);
        if (!ok) return QString();
        const bool interior = family.contains("interior") || family.contains("inetrior");
        if (id < 1 || id > (interior ? 10 : 5)) return QString();
        family = interior ? "alfaint" : "alfaext";
    } else if (family == "alfa_exterior") {
        if (id > 5) return QString();
        family = "alfaext";
    } else if (family == "alfa_interior" || family == "alfa_inetrior") {
        if (id > 10) return QString();
        family = "alfaint";
    } else if (family == "alfa" && id > 10) {
        return QString();
    }
    return QString("uas.arditi.%1.%2").arg(family).arg(id);
}

QList<QSslCertificate> caFromPkcs12(const QByteArray& data, const QByteArray& password)
{
    QList<QSslCertificate> result;
#ifdef Q_OS_ANDROID
    const unsigned char* cursor = reinterpret_cast<const unsigned char*>(data.constData());
    PKCS12* package = d2i_PKCS12(nullptr, &cursor, data.size());
    if (!package) return result;
    STACK_OF(PKCS7)* safes = PKCS12_unpack_authsafes(package);
    if (safes) {
        for (int i = 0; i < sk_PKCS7_num(safes); ++i) {
            PKCS7* safe = sk_PKCS7_value(safes, i);
            STACK_OF(PKCS12_SAFEBAG)* bags = PKCS7_type_is_data(safe)
                    ? PKCS12_unpack_p7data(safe)
                    : PKCS7_type_is_encrypted(safe)
                        ? PKCS12_unpack_p7encdata(safe, password.constData(), password.size())
                        : nullptr;
            if (!bags) continue;
            for (int j = 0; j < sk_PKCS12_SAFEBAG_num(bags); ++j) {
                X509* certificate = PKCS12_SAFEBAG_get1_cert(sk_PKCS12_SAFEBAG_value(bags, j));
                if (!certificate) continue;
                unsigned char* der = nullptr;
                const int size = i2d_X509(certificate, &der);
                if (size > 0) result.append(QSslCertificate(QByteArray(
                        reinterpret_cast<const char*>(der), size), QSsl::Der));
                OPENSSL_free(der);
                X509_free(certificate);
            }
            sk_PKCS12_SAFEBAG_pop_free(bags, PKCS12_SAFEBAG_free);
        }
        sk_PKCS7_pop_free(safes, PKCS7_free);
    }
    PKCS12_free(package);
#else
    Q_UNUSED(data)
    Q_UNUSED(password)
#endif
    return result;
}
}

StreamSharingManager::StreamSharingManager(VideoManager* videoManager)
    : QObject(videoManager), _videoManager(videoManager)
{
    _screenBridge = new GstShareBridge(this);
    connect(_screenBridge, &GstShareBridge::offerReady, this,
            [this](const QString& id, const QString& sdp) {
        if (_screenActive) sendPeerMessage(id, "offer", {{"type", "offer"}, {"sdp", sdp}});
    });
    connect(_screenBridge, &GstShareBridge::iceReady, this,
            [this](const QString& id, int line, const QString& mid, const QString& candidate) {
        if (_screenActive) sendPeerMessage(id, "candidate", {{"id", mid}, {"label", line}, {"candidate", candidate}});
    });
    connect(_screenBridge, &GstShareBridge::peerFailed, this, [this](const QString& id) {
        if (!_screenActive) return;
        sendPeerMessage(id, "hangup", {});
        _peers.remove(id);
        setServerStatus(tr("Video publisher unavailable"));
    });
    connect(_screenBridge, &GstShareBridge::takPublishingChanged, this, [this](bool active) {
        if (!_screenActive) return;
        _takVideoPublishing = active;
        if (_takEnabled && _takSocket.isEncrypted()) sendTakPosition();
    });
    QSettings settings;
    _serverUrl = settings.value("StreamSharing/serverUrl", "https://dronestream.arditi.pt").toString();
    _email = settings.value("StreamSharing/email").toString();
    _droneId = settings.value("StreamSharing/droneId").toString();
    _institutionId = settings.value("StreamSharing/institutionId").toString();
#ifdef Q_OS_ANDROID
    const QAndroidJniObject storedPassword = QAndroidJniObject::callStaticObjectMethod<jstring>(
            "org/mavlink/qgroundcontrol/QGCActivity", "loadStreamPassword");
    if (storedPassword.isValid()) _savedPassword = storedPassword.toString();
#endif
    _takVideoUrl = settings.value("StreamSharing/takVideoUrl").toString();
    _senderId = settings.value("StreamSharing/senderId").toString();
    if (_senderId.isEmpty()) {
        _senderId = QUuid::createUuid().toString(QUuid::WithoutBraces);
        settings.setValue("StreamSharing/senderId", _senderId);
    }
    _serverStatus = tr("Off");
    _takStatus = tr("Off");
    _takPackageName = QFile::exists(packagePath()) ? tr("TAK package imported") : tr("No TAK package imported");
#ifdef Q_OS_ANDROID
    if (!takPackageReady()) {
        QAndroidJniObject bundled = QAndroidJniObject::callStaticObjectMethod<jbyteArray>(
                "org/mavlink/qgroundcontrol/QGCActivity", "loadDefaultTakPackage");
        if (bundled.isValid()) {
            QAndroidJniEnvironment env;
            jbyteArray bytes = bundled.object<jbyteArray>();
            const jsize size = env->GetArrayLength(bytes);
            if (size > 0 && size <= 8 * 1024 * 1024) {
                QByteArray data(size, Qt::Uninitialized);
                env->GetByteArrayRegion(bytes, 0, size, reinterpret_cast<jbyte*>(data.data()));
                importTakPackageData(data);
            }
        }
    }
#endif
    if (takPackageReady() && loadTakIdentity()) ensureTakVideoAddress();
    _availableStatus.clear();

    _pickerTimeout.setSingleShot(true);
    _pickerTimeout.setInterval(15000);
    connect(&_pickerTimeout, &QTimer::timeout, this, [this]() {
        _pickerComplete = true;
        _pickerPassword.clear();
        _pickerSocket.close();
        _availableDrones.clear();
        emit availableDronesChanged();
        setAvailableStatus(tr("Could not load available drones"));
    });
    connect(&_pickerSocket, &QWebSocket::textMessageReceived,
            this, &StreamSharingManager::handlePickerMessage);
    connect(&_pickerSocket, &QWebSocket::disconnected, this, [this]() {
        if (_pickerComplete) return;
        _pickerComplete = true;
        _pickerTimeout.stop();
        _pickerPassword.clear();
        _availableDrones.clear();
        emit availableDronesChanged();
        setAvailableStatus(tr("Could not load available drones"));
    });

    _serverPing.setSingleShot(false);
    connect(&_serverPing, &QTimer::timeout, this, [this]() {
        if (_serverSocket.state() == QAbstractSocket::ConnectedState)
            _serverSocket.sendTextMessage("2");
    });
    _serverRetry.setSingleShot(true);
    _serverRetry.setInterval(1500);
    connect(&_serverRetry, &QTimer::timeout, this, &StreamSharingManager::openServer);
    _serverConnectTimer.setSingleShot(true);
    connect(&_serverConnectTimer, &QTimer::timeout, this, [this]() {
        if (_serverEnabled && !_availabilityPending && !_registrationPending && !_serverRegistered)
            retryServerRegistration(tr("Server connection timed out"));
    });
    _videoHealthTimer.setInterval(500);
    connect(&_videoHealthTimer, &QTimer::timeout, this, [this]() {
        GstVideoReceiver* video = receiver();
        const bool available = video && video->hasFreshFrames();
        if (_videoAvailable != available) {
            _videoAvailable = available;
            emit videoAvailableChanged();
        }
        const bool activeFrames = hasActiveFrames();
        if (activeFrames) _videoMissingSince = 0;
        else if (_serverEnabled) {
            if (_videoMissingSince == 0)
                _videoMissingSince = QDateTime::currentMSecsSinceEpoch();
            if (QDateTime::currentMSecsSinceEpoch() - _videoMissingSince < 5000) return;
            qInfo() << "Stream video stale during publish" << (_screenActive
                    ? QDateTime::currentMSecsSinceEpoch() - _lastScreenFrameMs
                    : video ? video->shareFrameAgeMs() : -1);
            stopServer();
            setServerStatus(tr("Video feed unavailable"));
        }
    });
    _videoHealthTimer.start();
    _registrationTimer.setSingleShot(true);
    connect(&_registrationTimer, &QTimer::timeout, this, [this]() {
        if (!_serverEnabled) return;
        if (_availabilityPending) {
            retryServerRegistration(tr("Could not check drone availability"));
            return;
        }
        if (!_registrationPending) return;
        if (_registrationCheckSent) {
            retryServerRegistration(tr("Could not confirm stream registration"));
            return;
        }
        _registrationCheckSent = true;
        sendServerEvent("getDrones", {{"forceId", _serverForceId}});
        _registrationTimer.start(10000);
    });
    connect(&_serverSocket, &QWebSocket::textMessageReceived,
            this, &StreamSharingManager::handleServerMessage);
    connect(&_serverSocket, &QWebSocket::disconnected, this, [this]() {
        const bool wasRegistered = _serverRegistered;
        _serverRegistered = false;
        _availabilityPending = false;
        _registrationTimer.stop();
        _registrationPending = false;
        _socketId.clear();
        clearPeers();
        _serverPing.stop();
        _serverConnectTimer.stop();
        if (!_serverEnabled || _serverRetry.isActive()) return;
        if (wasRegistered) {
            setServerStatus(tr("Disconnected; reconnecting"));
            _serverRetry.start();
        } else retryServerRegistration(tr("Stream registration interrupted"));
    });
    connect(&_serverSocket, QOverload<QAbstractSocket::SocketError>::of(&QWebSocket::error),
            this, [this](QAbstractSocket::SocketError error) {
        if (_serverEnabled) qInfo() << "Stream socket error" << static_cast<int>(error);
        if (_serverEnabled && _serverSocket.state() == QAbstractSocket::UnconnectedState)
            _serverRetry.start();
    });

    _takRetry.setInterval(5000);
    connect(&_takRetry, &QTimer::timeout, this, [this]() {
        openTak();
        openTakObserver();
    });
    _takProbeTimer.setSingleShot(true);
    _takProbeTimer.setInterval(6000);
    connect(&_takProbeTimer, &QTimer::timeout, this, [this]() {
        if (!_takEnabled || !_takSocket.isEncrypted() || !_takObserverSocket.isEncrypted()) return;
        _takUidClear = true;
        refreshTakVideo();
        _takTick.start();
        sendTakPosition();
    });
    _takTick.setInterval(2000);
    connect(&_takTick, &QTimer::timeout, this, &StreamSharingManager::sendTakPosition);
    connect(&_takSocket, &QSslSocket::encrypted, this, [this]() {
        setTakStatus(tr("Checking drone ID on TAK"));
        openTakObserver();
    });
    connect(&_takObserverSocket, &QSslSocket::encrypted, this, [this]() {
        _takRetry.stop();
        _takReadBuffer.clear();
        setTakStatus(tr("Checking drone ID on TAK"));
        _takProbeTimer.start();
    });
    connect(&_takObserverSocket, &QSslSocket::readyRead, this, &StreamSharingManager::readTakEvents);
    connect(&_takObserverSocket, &QSslSocket::disconnected, this, [this]() {
        _takProbeTimer.stop();
        _takTick.stop();
        _takUidClear = false;
        _takReadBuffer.clear();
        refreshTakVideo();
        if (_takEnabled) {
            setTakStatus(tr("TAK disconnected; reconnecting"));
            _takRetry.start();
        }
    });
    connect(&_takSocket, &QSslSocket::readyRead, this, [this]() { _takSocket.readAll(); });
    connect(&_takSocket, &QSslSocket::disconnected, this, [this]() {
        _takProbeTimer.stop();
        _takTick.stop();
        _takUidClear = false;
        _takObserverSocket.abort();
        refreshTakVideo();
        if (_takEnabled) {
            setTakStatus(tr("TAK disconnected; reconnecting"));
            _takRetry.start();
        }
    });
    connect(&_takSocket, QOverload<const QList<QSslError>&>::of(&QSslSocket::sslErrors),
            this, [this](const QList<QSslError>& errors) {
        if (!errors.isEmpty()) setTakStatus(tr("TAK server certificate is not trusted"));
    });
    if (GstVideoReceiver* video = receiver()) {
        connect(video, &GstVideoReceiver::peerOfferReady, this,
                [this](const QString& id, const QString& sdp) {
            sendPeerMessage(id, "offer", {{"type", "offer"}, {"sdp", sdp}});
        });
        connect(video, &GstVideoReceiver::peerIceReady, this,
                [this](const QString& id, int line, const QString& mid, const QString& candidate) {
            sendPeerMessage(id, "candidate", {{"id", mid}, {"label", line}, {"candidate", candidate}});
        });
        connect(video, &GstVideoReceiver::peerFailed, this, [this](const QString& id) {
            sendPeerMessage(id, "hangup", {});
            _peers.remove(id);
            setServerStatus(tr("Video publisher unavailable"));
        });
        connect(video, &GstVideoReceiver::takPublishingChanged, this, [this](bool active) {
            if (_screenActive) return;
            _takVideoPublishing = active;
            if (_takEnabled && _takSocket.isEncrypted()) sendTakPosition();
        });
    }
    connect(qgcApp(), &QCoreApplication::aboutToQuit,
            this, &StreamSharingManager::stopServer);
}

StreamSharingManager::~StreamSharingManager()
{
    _pickerSocket.close();
    stopServer();
    setTakEnabled(false);
}

void StreamSharingManager::setServerUrl(const QString& value)
{
    const QString clean = value.trimmed();
    if (_serverUrl == clean) return;
    _serverUrl = clean;
    QSettings().setValue("StreamSharing/serverUrl", clean);
    _availableDrones.clear();
    _institutionNames.clear();
    _institutionIds.clear();
    _superAdmin = false;
    setInstitutionId(QString());
    emit availableDronesChanged();
    emit settingsChanged();
}

void StreamSharingManager::setEmail(const QString& value)
{
    const QString clean = value.trimmed();
    if (_email == clean) return;
    _email = clean;
    QSettings().setValue("StreamSharing/email", clean);
    _availableDrones.clear();
    _institutionNames.clear();
    _institutionIds.clear();
    _superAdmin = false;
    setInstitutionId(QString());
    emit availableDronesChanged();
    emit settingsChanged();
}

void StreamSharingManager::setSavedPassword(const QString& value)
{
    if (_savedPassword == value) return;
#ifdef Q_OS_ANDROID
    const QAndroidJniObject password = QAndroidJniObject::fromString(value);
    const jboolean saved = QAndroidJniObject::callStaticMethod<jboolean>(
            "org/mavlink/qgroundcontrol/QGCActivity", "saveStreamPassword",
            "(Ljava/lang/String;)Z", password.object<jstring>());
    if (!saved) {
        qWarning() << "Could not persist stream password";
        return;
    }
#endif
    _savedPassword = value;
    emit settingsChanged();
}

void StreamSharingManager::setInstitutionId(const QString& value)
{
    const QString clean = value.trimmed();
    if (_institutionId == clean) return;
    _institutionId = clean;
    QSettings().setValue("StreamSharing/institutionId", clean);
    _availableDrones.clear();
    emit availableDronesChanged();
    emit settingsChanged();
}

void StreamSharingManager::selectInstitution(const QString& id, const QString& password)
{
    setInstitutionId(id);
    loadAvailableDrones(password);
}

bool StreamSharingManager::takPackageReady() const
{
    return QFile::exists(packagePath());
}

void StreamSharingManager::setAvailableStatus(const QString& value)
{
    if (_availableStatus == value) return;
    _availableStatus = value;
    emit availableDronesChanged();
}

void StreamSharingManager::loadAvailableDrones(const QString& password)
{
    const QString secret = password.isEmpty() ? _savedPassword : password;
    QUrl url(_serverUrl);
    if (!url.isValid() || url.host().isEmpty()
            || (url.scheme() != "https" && url.scheme() != "http")
            || _email.isEmpty() || secret.isEmpty()) {
        setAvailableStatus(tr("Enter a valid server address, email and password"));
        return;
    }
    _pickerComplete = true;
    _pickerSocket.abort();
    setSavedPassword(secret);
    _pickerPassword = secret;
    _pickerComplete = false;
    url.setScheme(url.scheme() == "https" ? "wss" : "ws");
    url.setPath("/socket.io/");
    url.setQuery("EIO=3&transport=websocket");
    setAvailableStatus(QString());
    _pickerTimeout.start();
    _pickerSocket.open(url);
}

void StreamSharingManager::handlePickerMessage(const QString& message)
{
    if (_pickerComplete) return;
    if (message.startsWith("0{")) {
        _pickerSocket.sendTextMessage("40");
        return;
    }
    if (message == "2") {
        _pickerSocket.sendTextMessage("3");
        return;
    }
    if (message == "40") {
        QJsonArray packet;
        packet.append("auth");
        packet.append(QJsonObject{{"email", _email}, {"password", _pickerPassword}});
        _pickerSocket.sendTextMessage("42" + QString::fromUtf8(
            QJsonDocument(packet).toJson(QJsonDocument::Compact)));
        return;
    }
    if (!message.startsWith("42")) return;
    const QJsonArray packet = QJsonDocument::fromJson(message.mid(2).toUtf8()).array();
    if (packet.size() < 2) return;
    const QString event = packet.at(0).toString();
    const QJsonObject response = packet.at(1).toObject();
    if (event == "authResponse") {
        if (!response.value("success").toBool()) {
            _pickerComplete = true;
            _pickerTimeout.stop();
            _pickerPassword.clear();
            setAvailableStatus(response.value("message").toString(tr("Authentication failed")));
            _pickerSocket.close();
            return;
        }
        _pickerPassword.clear();
        _superAdmin = response.value("user").toObject().value("isSuperAdmin").toBool();
        _accountForceId = response.value("forceId").toVariant().toString();
        emit availableDronesChanged();
        if (_superAdmin) {
            QJsonArray request;
            request.append("getForces");
            request.append(QJsonObject());
            _pickerSocket.sendTextMessage("42" + QString::fromUtf8(
                QJsonDocument(request).toJson(QJsonDocument::Compact)));
            return;
        }
        const QJsonValue forceId = response.value("forceId");
        if (forceId.isNull() || forceId.isUndefined() || forceId.toVariant().toString().isEmpty()) {
            _pickerComplete = true;
            _pickerTimeout.stop();
            setAvailableStatus(tr("This account has no drone institution"));
            _pickerSocket.close();
            return;
        }
        QJsonArray request;
        request.append("getDrones");
        request.append(QJsonObject{{"forceId", forceId}});
        _pickerSocket.sendTextMessage("42" + QString::fromUtf8(
            QJsonDocument(request).toJson(QJsonDocument::Compact)));
    } else if (event == "getForcesResponse") {
        _institutionNames.clear();
        _institutionIds.clear();
        for (const QJsonValue& value : response.value("forces").toArray()) {
            const QJsonObject institution = value.toObject();
            const QString id = institution.value("id").toString();
            const QString name = institution.value("name").toString();
            if (!id.isEmpty() && !name.isEmpty()) {
                _institutionIds.append(id);
                _institutionNames.append(name);
            }
        }
        if (!_institutionIds.contains(_institutionId))
            setInstitutionId(_institutionIds.contains(_accountForceId) ? _accountForceId : QString());
        emit availableDronesChanged();
        if (!response.value("success").toBool() || _institutionId.isEmpty()) {
            _pickerComplete = true;
            _pickerTimeout.stop();
            setAvailableStatus(_institutionIds.isEmpty()
                    ? tr("No institutions available") : tr("Select an institution"));
            _pickerSocket.close();
            return;
        }
        QJsonArray request;
        request.append("getDrones");
        request.append(QJsonObject{{"forceId", _institutionId}});
        _pickerSocket.sendTextMessage("42" + QString::fromUtf8(
            QJsonDocument(request).toJson(QJsonDocument::Compact)));
    } else if (event == "getDronesResponse") {
        _pickerComplete = true;
        _pickerTimeout.stop();
        if (response.value("success").toBool()) {
            _availableDrones.clear();
            for (const QJsonValue& id : response.value("available").toArray()) {
                const QString value = id.toString().trimmed();
                if (!value.isEmpty() && !_availableDrones.contains(value)) _availableDrones.append(value);
            }
            _availableDrones.sort(Qt::CaseInsensitive);
            setAvailableStatus(_availableDrones.isEmpty()
                    ? tr("No drones currently available") : QString());
        } else {
            _availableDrones.clear();
            setAvailableStatus(response.value("message").toString(tr("No drones currently available")));
        }
        _pickerSocket.close();
        emit availableDronesChanged();
    }
}

void StreamSharingManager::setDroneId(const QString& value)
{
    const QString clean = value.trimmed();
    if (_droneId == clean) return;
    _droneId = clean;
    QSettings().setValue("StreamSharing/droneId", clean);
    if (_takEnabled) {
        setTakEnabled(false);
        setTakStatus(tr("Drone ID changed; restart TAK"));
    }
    emit settingsChanged();
}

void StreamSharingManager::setTakVideoUrl(const QString& value)
{
    const QString clean = value.trimmed();
    if (_takVideoUrl == clean) return;
    _takVideoUrl = clean;
    QSettings().setValue("StreamSharing/takVideoUrl", clean);
    refreshTakVideo();
    emit settingsChanged();
}

void StreamSharingManager::ensureTakVideoAddress()
{
    if (_takHost.isEmpty()) return;
    QSettings settings;
    const QString previous = settings.value("StreamSharing/takAutoVideoUrl").toString();
    if (!_takVideoUrl.isEmpty() && _takVideoUrl != previous) return;
    QString wifiHost;
    for (const QNetworkInterface& network : QNetworkInterface::allInterfaces()) {
        if (!network.name().startsWith("wlan")
                || !(network.flags() & QNetworkInterface::IsUp)
                || !(network.flags() & QNetworkInterface::IsRunning)) continue;
        for (const QNetworkAddressEntry& entry : network.addressEntries()) {
            if (entry.ip().protocol() == QAbstractSocket::IPv4Protocol
                    && !entry.ip().isLoopback()) {
                wifiHost = entry.ip().toString();
                break;
            }
        }
        if (!wifiHost.isEmpty()) break;
    }
    if (wifiHost.isEmpty()) {
        if (_takVideoUrl == previous) setTakVideoUrl(QString());
        return;
    }
    QString token = settings.value("StreamSharing/takVideoToken").toString();
    if (token.isEmpty()) {
        token = QUuid::createUuid().toString(QUuid::WithoutBraces).remove('-');
        settings.setValue("StreamSharing/takVideoToken", token);
    }
    QUrl url;
    url.setScheme("rtsp");
    url.setHost(wifiHost);
    url.setPort(8556);
    url.setPath("/qgc-" + token);
    const QString address = url.toString(QUrl::FullyEncoded);
    settings.setValue("StreamSharing/takAutoVideoUrl", address);
    setTakVideoUrl(address);
}

void StreamSharingManager::setServerStatus(const QString& value)
{
    if (_serverStatus == value) return;
    _serverStatus = value;
    qInfo() << "Stream status:" << value;
    emit serverChanged();
}

void StreamSharingManager::setTakStatus(const QString& value)
{
    if (_takStatus == value) return;
    _takStatus = value;
    emit takChanged();
}

GstVideoReceiver* StreamSharingManager::receiver() const
{
#ifdef QGC_GST_STREAMING
    return qobject_cast<GstVideoReceiver*>(_videoManager->videoReceiver());
#else
    return nullptr;
#endif
}

void StreamSharingManager::onScreenFrame(const QByteArray& data, bool keyFrame)
{
    if (data.isEmpty() || !_screenRequested || (!_serverStarting && !_serverEnabled)) return;
    if (!_screenActive && !keyFrame) return;
    if (!_screenCapsReady) {
        const auto parameters = h264ParameterSets(data);
        if (parameters.first.size() < 4 || parameters.second.isEmpty()) return;
        _screenBridge->setH264ParameterSets(QString::fromLatin1(parameters.first.toBase64())
                + ',' + QString::fromLatin1(parameters.second.toBase64()));
        GstCaps* caps = gst_caps_from_string("video/x-h264,stream-format=byte-stream,alignment=au");
        if (!caps) return;
        _screenBridge->setCaps(caps);
        gst_caps_unref(caps);
        _screenCapsReady = true;
    }
    GstBuffer* buffer = gst_buffer_new_allocate(nullptr, static_cast<gsize>(data.size()), nullptr);
    if (!buffer) return;
    gst_buffer_fill(buffer, 0, data.constData(), static_cast<gsize>(data.size()));
    if (!keyFrame) GST_BUFFER_FLAG_SET(buffer, GST_BUFFER_FLAG_DELTA_UNIT);
    _screenBridge->push(buffer);
    gst_buffer_unref(buffer);
    if (!h264ContainsPicture(data)) return;
    _lastScreenFrameMs = QDateTime::currentMSecsSinceEpoch();
    _screenActive = true;
    if (_serverStarting) beginServer();
}

void StreamSharingManager::onScreenCaptureStopped(const QString& reason)
{
    if (!_screenRequested) return;
    stopServer();
    setServerStatus(reason.isEmpty() ? tr("Screen capture stopped") : reason);
}

void StreamSharingManager::startActivePeer(const QString& id)
{
    if (_screenActive) _screenBridge->startPeer(id, _stunServer, _turnServers);
    else if (GstVideoReceiver* video = receiver())
        video->startPeer(id, _stunServer, _turnServers);
}

void StreamSharingManager::stopActivePeer(const QString& id)
{
    _screenBridge->stopPeer(id);
    if (GstVideoReceiver* video = receiver()) video->stopPeer(id);
}

void StreamSharingManager::setActivePeerAnswer(const QString& id, const QString& sdp)
{
    if (_screenActive) _screenBridge->setAnswer(id, sdp);
    else if (GstVideoReceiver* video = receiver()) video->setPeerAnswer(id, sdp);
}

void StreamSharingManager::addActivePeerIce(const QString& id, int line,
                                             const QString& candidate)
{
    if (_screenActive) _screenBridge->addIce(id, line, candidate);
    else if (GstVideoReceiver* video = receiver()) video->addPeerIce(id, line, candidate);
}

bool StreamSharingManager::hasActiveFrames() const
{
    if (_screenActive)
        return _lastScreenFrameMs > 0
                && QDateTime::currentMSecsSinceEpoch() - _lastScreenFrameMs < 2500;
    GstVideoReceiver* video = receiver();
    return video && video->hasFreshFrames();
}

void StreamSharingManager::beginServer()
{
    _serverStarting = false;
    _serverEnabled = true;
    _pickerComplete = true;
    _pickerTimeout.stop();
    _pickerPassword.clear();
    _pickerSocket.abort();
    _iceAttempts = 0;
    _iceReady = false;
    _pendingPeers.clear();
    _registrationAttempts = 0;
    _videoMissingSince = 0;
    emit serverChanged();
    refreshTakVideo();
    fetchIceConfiguration();
    openServer();
}

void StreamSharingManager::startServer(const QString& password, bool screen)
{
    if (_serverEnabled || _serverStarting) return;
    QUrl base(_serverUrl);
    if (!base.isValid() || base.host().isEmpty()
            || (base.scheme() != "https" && base.scheme() != "http")) {
        setServerStatus(tr("Enter a valid server address"));
        emit serverChanged();
        return;
    }
#ifdef Q_OS_ANDROID
    if (!QAndroidJniObject::callStaticMethod<jboolean>(
            "org/mavlink/qgroundcontrol/QGCActivity", "hasInternetConnection")) {
        setServerStatus(tr("No internet connection"));
        emit serverChanged();
        return;
    }
#else
    if (screen) {
        setServerStatus(tr("Screen capture is available on Android only"));
        emit serverChanged();
        return;
    }
#endif
    if (_email.isEmpty() || password.isEmpty() || _droneId.isEmpty()
            || !_availableDrones.contains(_droneId)) {
        setServerStatus(tr("Enter account details and select an available drone"));
        emit serverChanged();
        return;
    }
    if (!screen && !hasActiveFrames()) {
        setServerStatus(tr("Video feed unavailable"));
        emit serverChanged();
        return;
    }
    setSavedPassword(password);
    _password = password;
    _screenRequested = screen;
    _serverStarting = true;
    setServerStatus(tr("Checking internet connection"));
    emit serverChanged();
    base.setPath("/runtime-config.js");
    QNetworkRequest request(base);
    request.setAttribute(QNetworkRequest::CacheLoadControlAttribute, QNetworkRequest::AlwaysNetwork);
    QNetworkReply* reply = _network.get(request);
    _connectivityReply = reply;
    QTimer::singleShot(7000, reply, [reply]() {
        if (!reply->isFinished()) reply->abort();
    });
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        const bool reachable = reply->error() == QNetworkReply::NoError
                && reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() < 400;
        reply->deleteLater();
        if (_connectivityReply != reply) return;
        _connectivityReply = nullptr;
        if (!_serverStarting) return;
        if (!reachable) {
            _serverStarting = false;
            _screenRequested = false;
            _password.clear();
            setServerStatus(tr("No internet connection or server unavailable"));
            emit serverChanged();
            return;
        }
        if (!_screenRequested) {
            if (!hasActiveFrames()) {
                _serverStarting = false;
                _password.clear();
                setServerStatus(tr("Video feed unavailable"));
                emit serverChanged();
                return;
            }
            beginServer();
            return;
        }
        setServerStatus(tr("Allow screen capture"));
#ifdef Q_OS_ANDROID
        QAndroidJniObject::callStaticMethod<void>(
                "org/mavlink/qgroundcontrol/QGCActivity", "requestScreenCapture");
#endif
    });
}

void StreamSharingManager::stopServer()
{
    if (_serverRegistered || _registrationPending)
        sendServerEvent("leave", {});
    _serverEnabled = false;
    _serverStarting = false;
    const bool wasScreen = _screenRequested || _screenActive;
    _screenRequested = false;
    _screenActive = false;
    _screenCapsReady = false;
    _lastScreenFrameMs = 0;
    if (_connectivityReply) {
        QNetworkReply* reply = _connectivityReply;
        _connectivityReply = nullptr;
        reply->abort();
    }
    _iceReady = false;
    _pendingPeers.clear();
    _videoMissingSince = 0;
    _serverRegistered = false;
    _availabilityPending = false;
    _registrationTimer.stop();
    _registrationPending = false;
    _password.clear();
    _serverPing.stop();
    _serverRetry.stop();
    _serverConnectTimer.stop();
    if (_iceReply) {
        QNetworkReply* reply = _iceReply;
        _iceReply = nullptr;
        reply->abort();
    }
    clearPeers();
    _serverSocket.close();
    if (wasScreen) {
        _screenBridge->reset();
        _takVideoPublishing = false;
#ifdef Q_OS_ANDROID
        QAndroidJniObject::callStaticMethod<void>(
                "org/mavlink/qgroundcontrol/QGCActivity", "stopScreenCapture");
#endif
        refreshTakVideo();
        if (_takEnabled && _takSocket.isEncrypted()) sendTakPosition();
    }
    setServerStatus(tr("Off"));
    emit serverChanged();
}

void StreamSharingManager::fetchIceConfiguration()
{
    if (_iceReply || !_serverEnabled) return;
    QUrl url(_serverUrl);
    url.setPath("/runtime-config.js");
    QNetworkReply* reply = _network.get(QNetworkRequest(url));
    _iceReply = reply;
    QTimer::singleShot(8000, reply, [reply]() {
        if (!reply->isFinished()) reply->abort();
    });
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        const QNetworkReply::NetworkError error = reply->error();
        const QByteArray data = error == QNetworkReply::NoError ? reply->readAll() : QByteArray();
        reply->deleteLater();
        if (_iceReply != reply) return;
        _iceReply = nullptr;
        if (!_serverEnabled) return;
        auto retryOrStop = [this]() {
            qInfo() << "Viewer network settings retry" << _iceAttempts + 1;
            if (++_iceAttempts < 4) {
                QTimer::singleShot(1000, this, [this]() {
                    if (_serverEnabled) fetchIceConfiguration();
                });
            } else {
                stopServer();
                setServerStatus(tr("Could not load viewer network settings"));
            }
        };
        if (error != QNetworkReply::NoError) {
            retryOrStop();
            return;
        }
        _stunServer.clear();
        _turnServers.clear();
        const int prefix = data.indexOf("|| {}");
        const int start = prefix >= 0 ? data.indexOf('{', prefix + 5) : -1;
        const int end = data.lastIndexOf('}');
        const QJsonDocument doc = start >= 0 && end > start
                ? QJsonDocument::fromJson(data.mid(start, end - start + 1)) : QJsonDocument();
        if (!doc.isObject() || doc.object().value("iceServers").toArray().isEmpty()) {
            retryOrStop();
            return;
        }
        const QJsonArray servers = doc.object().value("iceServers").toArray();
        for (const QJsonValue& value : servers) {
            const QJsonObject server = value.toObject();
            QStringList urls;
            const QJsonValue rawUrls = server.value("urls");
            if (rawUrls.isArray()) {
                for (const QJsonValue& raw : rawUrls.toArray()) urls.append(raw.toString());
            } else urls.append(rawUrls.toString());
            for (const QString& raw : urls) {
                if (raw.startsWith("stun:")) {
                    if (_stunServer.isEmpty()) _stunServer = "stun://" + raw.mid(5);
                } else if (raw.startsWith("turn:" ) || raw.startsWith("turns:")) {
                    const int colon = raw.indexOf(':');
                    QUrl turn(raw.left(colon) + "://" + raw.mid(colon + 1));
                    turn.setUserName(server.value("username").toString());
                    turn.setPassword(server.value("credential").toString());
                    _turnServers.append(turn.toString(QUrl::FullyEncoded));
                }
            }
        }
        _iceReady = true;
        const QSet<QString> pending = _pendingPeers;
        _pendingPeers.clear();
        for (const QString& peerId : pending) {
            if (!hasActiveFrames()) {
                sendPeerMessage(peerId, "hangup", {});
                continue;
            }
            _peers.insert(peerId, true);
            startActivePeer(peerId);
        }
    });
}

void StreamSharingManager::openServer()
{
    if (!_serverEnabled) return;
    if (_serverSocket.state() != QAbstractSocket::UnconnectedState) {
        _serverRetry.start();
        return;
    }
    _serverRetry.stop();
    QUrl url(_serverUrl);
    url.setScheme(url.scheme() == "https" ? "wss" : "ws");
    url.setPath("/socket.io/");
    url.setQuery("EIO=3&transport=websocket");
    setServerStatus(tr("Connecting to server"));
    _serverConnectTimer.start(8000);
    _serverSocket.open(url);
}

void StreamSharingManager::retryServerRegistration(const QString& reason)
{
    if (!_serverEnabled) return;
    if (++_registrationAttempts >= 6) {
        stopServer();
        setServerStatus(reason);
        return;
    }
    qInfo() << "Stream registration retry" << _registrationAttempts << reason;
    const bool graceful = _serverRegistered || _registrationPending;
    if (graceful)
        sendServerEvent("leave", {});
    _availabilityPending = false;
    _registrationPending = false;
    _registrationCheckSent = false;
    _serverRegistered = false;
    _registrationTimer.stop();
    _serverConnectTimer.stop();
    _serverPing.stop();
    clearPeers();
    setServerStatus(tr("Retrying stream registration"));
    _serverRetry.start();
    if (graceful) _serverSocket.close();
    else _serverSocket.abort();
}

void StreamSharingManager::handleServerMessage(const QString& message)
{
    if (message.startsWith("0{")) {
        const QJsonObject hello = QJsonDocument::fromJson(message.mid(1).toUtf8()).object();
        const int interval = hello.value("pingInterval").toInt(25000);
        _serverPing.start(qBound(5000, interval, 60000));
        _serverSocket.sendTextMessage("40");
        return;
    }
    if (message == "2") {
        _serverSocket.sendTextMessage("3");
        return;
    }
    if (message == "40") {
        sendServerEvent("auth", {{"email", _email}, {"password", _password}});
        setServerStatus(tr("Authenticating"));
        return;
    }
    if (message == "41") {
        _serverSocket.close();
        return;
    }
    if (!message.startsWith("42")) return;
    const QJsonArray packet = QJsonDocument::fromJson(message.mid(2).toUtf8()).array();
    if (packet.isEmpty()) return;
    handleServerEvent(packet.at(0).toString(), packet);
}

void StreamSharingManager::handleServerEvent(const QString& event, const QJsonArray& values)
{
    if (event == "id") {
        _socketId = values.at(1).toString();
    } else if (event == "authResponse") {
        if (_availabilityPending || _registrationPending || _serverRegistered) return;
        _serverConnectTimer.stop();
        const QJsonObject response = values.at(1).toObject();
        if (!response.value("success").toBool()) {
            const QString message = response.value("message").toString(tr("Authentication failed"));
            stopServer();
            setServerStatus(message);
            return;
        }
        const QJsonArray drones = response.value("drones").toArray();
        bool permitted = false;
        for (const QJsonValue& drone : drones)
            if (drone.toString().compare(_droneId, Qt::CaseInsensitive) == 0) permitted = true;
        if (!permitted && !response.value("user").toObject().value("isSuperAdmin").toBool()) {
            stopServer();
            setServerStatus(tr("Drone ID is not assigned to this account"));
            return;
        }
        if (!hasActiveFrames()) {
            stopServer();
            setServerStatus(tr("Video feed unavailable"));
            return;
        }
        _pilot = response.value("user").toObject().value("name").toString();
        _serverForceId = response.value("user").toObject().value("isSuperAdmin").toBool()
                ? QJsonValue(_institutionId) : response.value("forceId");
        _availabilityPending = true;
        sendServerEvent("getDrones", {{"forceId", _serverForceId}});
        _registrationTimer.start(10000);
        setServerStatus(tr("Checking drone availability"));
    } else if (event == "getDronesResponse" && _availabilityPending) {
        _availabilityPending = false;
        _registrationTimer.stop();
        const QJsonObject response = values.at(1).toObject();
        bool available = false;
        for (const QJsonValue& value : response.value("available").toArray())
            if (value.toString().compare(_droneId, Qt::CaseInsensitive) == 0) available = true;
        if (!response.value("success").toBool() || !available) {
            retryServerRegistration(tr("Selected drone is no longer available"));
            return;
        }
        if (!hasActiveFrames()) {
            stopServer();
            setServerStatus(tr("Video feed unavailable"));
            return;
        }
        sendServerEvent("readyToStream", {{"name", _droneId}, {"pilot", _pilot}});
        _registrationPending = true;
        _registrationCheckSent = false;
        _registrationTimer.start(1500);
        setServerStatus(tr("Registering stream"));
    } else if (event == "getDronesResponse" && _registrationPending) {
        _registrationPending = false;
        _registrationTimer.stop();
        const QJsonObject response = values.at(1).toObject();
        bool stillAvailable = false;
        for (const QJsonValue& value : response.value("available").toArray())
            if (value.toString().compare(_droneId, Qt::CaseInsensitive) == 0) stillAvailable = true;
        if (stillAvailable) {
            retryServerRegistration(tr("Server did not register this stream"));
        } else if (response.value("success").toBool()
                   || response.value("message").toString() == "No drones available.") {
            _serverRegistered = true;
            _registrationAttempts = 0;
            _serverRetry.stop();
            setServerStatus(tr("Waiting for viewers"));
        } else {
            retryServerRegistration(tr("Could not confirm stream registration"));
        }
    } else if (event == "streamUpdate" && _registrationPending && !_registrationCheckSent) {
        _registrationCheckSent = true;
        sendServerEvent("getDrones", {{"forceId", _serverForceId}});
        _registrationTimer.start(10000);
    } else if (event == "message") {
        const QJsonObject message = values.at(1).toObject();
        const QString peerId = message.value("from").toString();
        const QString type = message.value("type").toString();
        const QJsonObject payload = message.value("payload").toObject();
        if (peerId.isEmpty()) return;
        if (type == "init") {
            if (!hasActiveFrames()) {
                sendPeerMessage(peerId, "hangup", {});
                return;
            }
            if (_iceReady) {
                _peers.insert(peerId, true);
                startActivePeer(peerId);
            } else {
                _pendingPeers.insert(peerId);
            }
        } else if (type == "answer") {
            setActivePeerAnswer(peerId, payload.value("sdp").toString());
        } else if (type == "candidate") {
            addActivePeerIce(peerId, payload.value("label").toInt(),
                             payload.value("candidate").toString());
        } else if (type == "hangup") {
            _pendingPeers.remove(peerId);
            stopActivePeer(peerId);
            _peers.remove(peerId);
        }
    }
}

void StreamSharingManager::sendServerEvent(const QString& event, const QJsonObject& value)
{
    if (_serverSocket.state() != QAbstractSocket::ConnectedState) return;
    QJsonArray packet;
    packet.append(event);
    packet.append(value);
    _serverSocket.sendTextMessage("42" + QString::fromUtf8(
        QJsonDocument(packet).toJson(QJsonDocument::Compact)));
}

void StreamSharingManager::sendPeerMessage(const QString& peerId, const QString& type,
                                            const QJsonObject& payload)
{
    sendServerEvent("message", {{"to", peerId}, {"type", type}, {"payload", payload}});
}

void StreamSharingManager::clearPeers()
{
    _pendingPeers.clear();
    for (auto it = _peers.cbegin(); it != _peers.cend(); ++it) stopActivePeer(it.key());
    _peers.clear();
}

void StreamSharingManager::setTakEnabled(bool enabled)
{
    if (_takEnabled == enabled) return;
    if (enabled) ensureTakVideoAddress();
    _takUidClear = false;
    _takEnabled = enabled;
    if (enabled) {
        if (_droneId.isEmpty() || uidFor(_droneId).isEmpty()) {
            setTakStatus(tr("Select a valid drone ID"));
            _takEnabled = false;
        } else if (!loadTakIdentity()) {
            _takEnabled = false;
        } else {
            _takRetry.start();
            openTak();
            refreshTakVideo();
        }
    } else {
        _takRetry.stop();
        _takProbeTimer.stop();
        _takTick.stop();
        _takObserverSocket.abort();
        _takSocket.abort();
        _takReadBuffer.clear();
        _takVideoPublishing = false;
        if (receiver()) receiver()->setTakPublishUrl(QString());
        _screenBridge->setTakUrl(QString());
        setTakStatus(tr("Off"));
    }
    emit takChanged();
}

void StreamSharingManager::openTak()
{
    if (!_takEnabled || _takSocket.state() != QAbstractSocket::UnconnectedState) return;
    QSslConfiguration tls = _takSocket.sslConfiguration();
    tls.setProtocol(QSsl::TlsV1_2);
    tls.setLocalCertificate(_takCertificate);
    tls.setPrivateKey(_takKey);
    tls.setCaCertificates(_takCas);
    tls.setPeerVerifyMode(QSslSocket::VerifyNone);
    _takSocket.setSslConfiguration(tls);
    setTakStatus(tr("Connecting to TAK"));
    _takSocket.connectToHostEncrypted(_takHost, _takPort);
}

void StreamSharingManager::openTakObserver()
{
    if (!_takEnabled || !_takSocket.isEncrypted()
            || _takObserverSocket.state() != QAbstractSocket::UnconnectedState) return;
    QSslConfiguration tls = _takObserverSocket.sslConfiguration();
    tls.setProtocol(QSsl::TlsV1_2);
    tls.setLocalCertificate(_takCertificate);
    tls.setPrivateKey(_takKey);
    tls.setCaCertificates(_takCas);
    tls.setPeerVerifyMode(QSslSocket::VerifyNone);
    _takObserverSocket.setSslConfiguration(tls);
    _takObserverSocket.connectToHostEncrypted(_takHost, _takPort);
}

void StreamSharingManager::readTakEvents()
{
    _takReadBuffer.append(_takObserverSocket.readAll());
    if (_takReadBuffer.size() > 65536) _takReadBuffer.clear();
    while (true) {
        const int start = _takReadBuffer.indexOf("<event");
        if (start < 0) {
            if (_takReadBuffer.size() > 16) _takReadBuffer = _takReadBuffer.right(16);
            return;
        }
        if (start > 0) _takReadBuffer.remove(0, start);
        const int end = _takReadBuffer.indexOf("</event>");
        if (end < 0) return;
        const QByteArray event = _takReadBuffer.left(end + 8);
        _takReadBuffer.remove(0, end + 8);
        QXmlStreamReader xml(event);
        QString uid, sender;
        QDateTime stale;
        while (!xml.atEnd()) {
            xml.readNext();
            if (!xml.isStartElement()) continue;
            if (xml.name() == "event") {
                uid = xml.attributes().value("uid").toString();
                stale = QDateTime::fromString(xml.attributes().value("stale").toString(), Qt::ISODateWithMs);
                if (!stale.isValid())
                    stale = QDateTime::fromString(xml.attributes().value("stale").toString(), Qt::ISODate);
            } else if (xml.name() == "sentinela")
                sender = xml.attributes().value("sender").toString();
        }
        if (xml.hasError() || uid != uidFor(_droneId) || sender == _senderId
                || !stale.isValid() || stale <= QDateTime::currentDateTimeUtc()) continue;
        setTakEnabled(false);
        setTakStatus(tr("Drone ID already active on TAK"));
        return;
    }
}

void StreamSharingManager::refreshTakVideo()
{
    GstVideoReceiver* video = receiver();
    const QUrl url(_takVideoUrl);
    const bool publish = _takEnabled && _takUidClear && url.isValid()
            && url.scheme() == "rtsp" && !url.host().isEmpty();
    if (video) video->setTakPublishUrl(publish && !_screenActive
            ? _takVideoUrl : QString());
    _screenBridge->setTakUrl(publish && _screenActive
            ? _takVideoUrl : QString());
}

QString StreamSharingManager::buildTakPosition(double lat, double lon, double alt,
                                                double heading, double speed,
                                                const QString& videoUrl) const
{
    const QString uid = uidFor(_droneId);
    if (uid.isEmpty()) return QString();
    const QDateTime now = QDateTime::currentDateTimeUtc();
    const QString time = now.toString(Qt::ISODateWithMs);
    const QString stale = now.addSecs(30).toString(Qt::ISODateWithMs);
    const QString name = xmlEscape(_droneId);
    const QString videoUid = xmlEscape(uid + ".video");
    QString video;
    if (!videoUrl.isEmpty()) {
        const QUrl url(videoUrl);
        const QString path = url.path().isEmpty() ? "/" : url.path();
        video = QString("<__video uid=\"%1\" url=\"%2\" buffer=\"-1\" timeout=\"5000\">"
                        "<ConnectionEntry address=\"%3\" uid=\"%1\" alias=\"%4 Video\" "
                        "port=\"%5\" roverPort=\"-1\" path=\"%6\" protocol=\"rtsp\" "
                        "networkTimeout=\"5000\" bufferTime=\"-1\" rtspReliable=\"1\" "
                        "ignoreEmbeddedKLV=\"true\"/></__video>")
                    .arg(videoUid, xmlEscape(videoUrl), xmlEscape(url.host()), name)
                    .arg(url.port(554)).arg(xmlEscape(path));
    }
    return QString("<event version=\"2.0\" uid=\"%1\" type=\"a-f-A-M-F-q\" how=\"m-g\" "
                   "time=\"%2\" start=\"%2\" stale=\"%3\">"
                   "<point lat=\"%4\" lon=\"%5\" hae=\"%6\" ce=\"5.0\" le=\"10.0\"/>"
                   "<detail><contact callsign=\"%7\"/><track course=\"%8\" speed=\"%9\"/>"
                   "%10<sentinela sender=\"%11\"/></detail></event>\n")
            .arg(xmlEscape(uid), time, stale)
            .arg(lat, 0, 'f', 7).arg(lon, 0, 'f', 7).arg(alt + 53.0, 0, 'f', 1)
            .arg(name).arg(heading, 0, 'f', 1).arg(speed, 0, 'f', 1)
            .arg(video, xmlEscape(_senderId));
}

void StreamSharingManager::sendTakPosition()
{
    if (!_takEnabled || !_takUidClear || !_takSocket.isEncrypted()
            || !_takObserverSocket.isEncrypted()) return;
    Vehicle* vehicle = qgcApp()->toolbox()->multiVehicleManager()->activeVehicle();
    if (!vehicle || vehicle->vehicleLinkManager()->communicationLost()
            || !vehicle->coordinate().isValid()) {
        setTakStatus(tr("Waiting for live drone position"));
        return;
    }
    const QGeoCoordinate position = vehicle->coordinate();
    const QString xml = buildTakPosition(position.latitude(), position.longitude(),
                                         position.altitude(), vehicle->heading()->rawValue().toDouble(),
                                         vehicle->groundSpeed()->rawValue().toDouble(),
                                         _takVideoPublishing ? _takVideoUrl : QString());
    if (xml.isEmpty()) {
        setTakStatus(tr("Enter a valid drone ID"));
        return;
    }
    _takSocket.write(xml.toUtf8());
    if (_takSocket.flush()) setTakStatus(_takVideoPublishing
            ? tr("Position and video available via TAK") : tr("Position sent; video unavailable"));
}

void StreamSharingManager::importTakPackage()
{
#ifdef Q_OS_ANDROID
    QAndroidJniObject::callStaticMethod<void>(
        "org/mavlink/qgroundcontrol/QGCActivity", "pickTakPackage", "()V");
#else
    setTakStatus(tr("TAK package import is available on Android"));
#endif
}

void StreamSharingManager::importTakPackageData(const QByteArray& data)
{
    if (data.isEmpty() || data.size() > 8 * 1024 * 1024) {
        setTakStatus(tr("Invalid TAK package"));
        return;
    }
    if (!parseTakIdentity(data)) {
        return;
    }
    const QString dir = QFileInfo(packagePath()).absolutePath();
    if (!QDir().mkpath(dir)) {
        setTakStatus(tr("Cannot save TAK package"));
        return;
    }
    QSaveFile file(packagePath());
    if (!file.open(QIODevice::WriteOnly) || file.write(data) != data.size()
            || !file.commit()) {
        setTakStatus(tr("Cannot save TAK package"));
        return;
    }
    ensureTakVideoAddress();
    _takPackageName = tr("TAK package imported: %1").arg(_takHost);
    setTakStatus(tr("TAK package ready"));
    emit takChanged();
    if (_takEnabled) {
        _takSocket.abort();
        openTak();
    }
}

bool StreamSharingManager::loadTakIdentity()
{
    QFile file(packagePath());
    if (!file.open(QIODevice::ReadOnly) || file.size() > 8 * 1024 * 1024) {
        setTakStatus(tr("Import a TAK certificate package"));
        return false;
    }
    return parseTakIdentity(file.readAll());
}

bool StreamSharingManager::parseTakIdentity(const QByteArray& data)
{
    QBuffer package;
    package.setData(data);
    package.open(QIODevice::ReadOnly);
    QZipReader zip(&package);
    if (!zip.isReadable() || zip.count() > 100) {
        setTakStatus(tr("Cannot read TAK ZIP"));
        return false;
    }
    QHash<QString, QByteArray> files;
    qint64 total = 0;
    for (const QZipReader::FileInfo& info : zip.fileInfoList()) {
        if (!info.isFile || info.size > 8 * 1024 * 1024 || info.size < 0) continue;
        total += info.size;
        if (total > 16 * 1024 * 1024) {
            setTakStatus(tr("TAK ZIP is too large"));
            return false;
        }
        files.insert(QFileInfo(info.filePath).fileName().toLower(), zip.fileData(info.filePath));
    }
    QByteArray pref;
    for (auto it = files.cbegin(); it != files.cend(); ++it)
        if (it.key().endsWith(".pref")) { pref = it.value(); break; }
    if (pref.isEmpty()) {
        setTakStatus(tr("TAK settings file missing"));
        return false;
    }
    const int declarationEnd = pref.indexOf("?>");
    if (pref.startsWith("<?xml") && declarationEnd >= 0
            && pref.left(declarationEnd).toLower().contains("ascii"))
        pref.remove(0, declarationEnd + 2);
    QXmlStreamReader xml(pref);
    QHash<QString, QString> values;
    bool inStreams = false;
    while (!xml.atEnd()) {
        xml.readNext();
        if (xml.isStartElement() && xml.name() == "preference")
            inStreams = xml.attributes().value("name") == "cot_streams";
        else if (xml.isStartElement() && inStreams && xml.name() == "entry") {
            const QString key = xml.attributes().value("key").toString();
            values.insert(key, xml.readElementText().trimmed());
        } else if (xml.isEndElement() && xml.name() == "preference") inStreams = false;
    }
    if (xml.hasError()) {
        setTakStatus(tr("Cannot read TAK settings"));
        return false;
    }
    const QStringList endpoint = values.value("connectString0").split(':');
    if (endpoint.size() < 2 || (endpoint.size() > 2 && endpoint.at(2) != "ssl")) {
        setTakStatus(tr("TAK server address invalid"));
        return false;
    }
    bool ok = false;
    const int port = endpoint.at(1).toInt(&ok);
    if (!ok || port < 1 || port > 65535 || endpoint.at(0).isEmpty()) {
        setTakStatus(tr("TAK server address invalid"));
        return false;
    }
    QString clientName = values.value("certificateLocation0");
    if (clientName.isEmpty()) clientName = values.value("certificateLocation");
    QString password = values.value("clientPassword0");
    if (password.isEmpty()) password = values.value("clientPassword");
    const QByteArray p12 = files.value(QFileInfo(clientName).fileName().toLower());
    if (p12.isEmpty()) {
        setTakStatus(tr("TAK client certificate missing"));
        return false;
    }
    QBuffer p12Input;
    p12Input.setData(p12);
    p12Input.open(QIODevice::ReadOnly);
    QSslCertificate certificate;
    QSslKey key;
    QList<QSslCertificate> chain;
    if (!QSslCertificate::importPkcs12(&p12Input, &key, &certificate, &chain,
                                       password.toUtf8())) {
        setTakStatus(tr("Cannot open TAK client certificate"));
        return false;
    }
    const QString caName = QFileInfo(values.value("caLocation0")).fileName().toLower();
    if (!caName.isEmpty()) {
        const QByteArray ca = files.value(caName);
        QList<QSslCertificate> imported = QSslCertificate::fromData(ca, QSsl::Pem);
        if (imported.isEmpty()) imported = QSslCertificate::fromData(ca, QSsl::Der);
        if (imported.isEmpty() && caName.endsWith(".p12"))
            imported = caFromPkcs12(ca, values.value("caPassword0", "atakatak").toUtf8());
        chain.append(imported);
    }
    if (chain.isEmpty()) {
        setTakStatus(tr("Cannot read TAK truststore"));
        return false;
    }
    _takHost = endpoint.at(0).trimmed();
    _takPort = static_cast<quint16>(port);
    _takCertificate = certificate;
    _takKey = key;
    _takCas = chain;
    return true;
}

#ifdef Q_OS_ANDROID
extern "C" JNIEXPORT void JNICALL
Java_org_mavlink_qgroundcontrol_QGCActivity_nativeStopStreamSharing(
    JNIEnv*, jclass)
{
    StreamSharingManager* manager = qgcApp() && qgcApp()->toolbox()
            ? qgcApp()->toolbox()->videoManager()->shareManager() : nullptr;
    if (manager) QMetaObject::invokeMethod(manager, "stopServer", Qt::QueuedConnection);
}

extern "C" JNIEXPORT void JNICALL
Java_org_mavlink_qgroundcontrol_QGCActivity_nativeTakPackageSelected(
    JNIEnv* env, jobject, jbyteArray bytes)
{
    if (!bytes) return;
    const jsize length = env->GetArrayLength(bytes);
    if (length < 1 || length > 8 * 1024 * 1024) return;
    QByteArray data(length, Qt::Uninitialized);
    env->GetByteArrayRegion(bytes, 0, length, reinterpret_cast<jbyte*>(data.data()));
    StreamSharingManager* manager = qgcApp() && qgcApp()->toolbox()
            ? qgcApp()->toolbox()->videoManager()->shareManager() : nullptr;
    if (manager) QMetaObject::invokeMethod(manager, [manager, data]() {
        manager->importTakPackageData(data);
    }, Qt::QueuedConnection);
}

extern "C" JNIEXPORT void JNICALL
Java_org_mavlink_qgroundcontrol_QGCScreenCaptureService_nativeScreenFrame(
    JNIEnv* env, jclass, jbyteArray bytes, jboolean keyFrame)
{
    if (!bytes) return;
    const jsize length = env->GetArrayLength(bytes);
    if (length < 1 || length > 1024 * 1024) return;
    QByteArray data(length, Qt::Uninitialized);
    env->GetByteArrayRegion(bytes, 0, length, reinterpret_cast<jbyte*>(data.data()));
    StreamSharingManager* manager = qgcApp() && qgcApp()->toolbox()
            ? qgcApp()->toolbox()->videoManager()->shareManager() : nullptr;
    if (manager) QMetaObject::invokeMethod(manager, [manager, data, keyFrame]() {
        manager->onScreenFrame(data, keyFrame == JNI_TRUE);
    }, Qt::QueuedConnection);
}

extern "C" JNIEXPORT void JNICALL
Java_org_mavlink_qgroundcontrol_QGCScreenCaptureService_nativeScreenCaptureStopped(
    JNIEnv* env, jclass, jstring reason)
{
    const QString text = reason ? QAndroidJniObject(reason).toString() : QString();
    StreamSharingManager* manager = qgcApp() && qgcApp()->toolbox()
            ? qgcApp()->toolbox()->videoManager()->shareManager() : nullptr;
    if (manager) QMetaObject::invokeMethod(manager, [manager, text]() {
        manager->onScreenCaptureStopped(text);
    }, Qt::QueuedConnection);
}
#endif
