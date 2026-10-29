#include <QCoreApplication>
#include <QUrl>

#include "SiYi.h"

SiYi *SiYi::instance_ = Q_NULLPTR;

// The legacy SiYi client (undocumented protocol on TCP 37256) is replaced by
// SiYiSdkCamera (official SDK, UDP 37260). The legacy object still exists so old
// QML bindings resolve, but it no longer connects. Set to true to bring it back.
static constexpr bool SIYI_LEGACY_CLIENT_ENABLED = false;

SiYi::SiYi(QObject *parent)
    : QObject{parent}
{
    camera_ = new SiYiCamera(this);
    transmitter_ = new SiYiTransmitter(this);
    connect(transmitter_, &SiYiCamera::connected, this, [=](){
        this->isTransmitterConnected_ = true;
        camera_->start();
    });
    connect(transmitter_, &SiYiCamera::disconnected, this, [=](){
        this->isTransmitterConnected_ = false;
        transmitter_->exit();
    });

    connect(camera_, &SiYiCamera::ipChanged, this, [=](){
        if (!SIYI_LEGACY_CLIENT_ENABLED) {
            return;
        }
        if (camera_->isRunning()) {
            camera_->exit();
            camera_->wait();
        }

        camera_->start();
    });
#if 0
    connect(transmitter_, &SiYiCamera::ipChanged, this, [=](){
        if (transmitter_->isRunning()) {
            transmitter_->exit();
            transmitter_->wait();
        }

        transmitter_->start();
    });
#endif
#ifdef Q_OS_ANDROID
    isAndroid_ = true;
#else
    isAndroid_ = false;
#endif

    // The SiYi transmitter client talks to a SiYi datalink ground unit
    // (HM30/MK15...) at 192.168.144.12:5864, only to show link RSSI and
    // throughput in the toolbar. This system uses a Herelink, so nothing ever
    // answers there and the client just retries forever ("Host unreachable").
    // The object is still created so the toolbar bindings stay valid; it simply
    // never connects. Set to 1 if a SiYi datalink is used again.
#if 0
    transmitter_->start();
#endif
    if (SIYI_LEGACY_CLIENT_ENABLED) {   // 为1时，云台控制无需先连接
        camera_->start();
    }

    // Default addresses match the default stream URLs (Video.SettingsGroup.json);
    // setStreamUrls() follows the user's settings. The ZT6 and the A8 mini are
    // swapped on the same mount, so they share one "gimbal" slot.
    fpv_    = new SiYiSdkCamera(QStringLiteral("FPV"),    QStringLiteral("192.168.144.25"), this);
    gimbal_ = new SiYiSdkCamera(QStringLiteral("Gimbal"), QStringLiteral("192.168.144.27"), this);   // ZT6 (A8 mini: .26)
    fpv_->setExpectedModel(QStringLiteral("R1M"));
    // The R1 / R1M does not speak the SDK; it answers SIYI's older protocol on TCP 37256
    fpv_->setLegacyFallback(true);
    gimbal_->setExpectedModel(QStringLiteral("ZT6"));
}

void SiYi::setStreamUrls(const QString& fpvUrl, const QString& zt6Url, const QString& a8Url, const QString& activeUrl)
{
    const QString active = activeUrl.trimmed();
    const QString activeHost = QUrl(active).host();
    const QString zt6Host = QUrl(zt6Url.trimmed()).host();
    const QString a8Host  = QUrl(a8Url.trimmed()).host();

    fpv_->setIpFromUrl(fpvUrl);

    // The gimbal slot follows the gimbal stream on screen. While another stream
    // is shown it keeps the last gimbal it was pointed at.
    SiYiSdkCamera* camera = nullptr;
    if (!active.isEmpty()) {
        if (active == a8Url.trimmed()) {
            gimbal_->setExpectedModel(QStringLiteral("A8"));
            gimbal_->setIpFromUrl(a8Url);
            camera = gimbal_;
        } else if (active == zt6Url.trimmed() || (!activeHost.isEmpty() && activeHost == zt6Host)) {
            // ZT6 main stream, or its sub stream (same address)
            gimbal_->setExpectedModel(QStringLiteral("ZT6"));
            gimbal_->setIpFromUrl(zt6Url);
            camera = gimbal_;
        } else if (active == fpvUrl.trimmed()) {
            camera = fpv_;
        } else if (!activeHost.isEmpty() && activeHost == a8Host) {
            gimbal_->setExpectedModel(QStringLiteral("A8"));
            gimbal_->setIpFromUrl(a8Url);
            camera = gimbal_;
        } else if (!activeHost.isEmpty() && activeHost == fpv_->ip()) {
            camera = fpv_;
        }
    }
    if (camera == nullptr && gimbal_->ip().isEmpty()) {
        gimbal_->setIpFromUrl(zt6Url);
    }

    fpv_->setActive(camera == fpv_);
    gimbal_->setActive(camera == gimbal_);
    if (camera != activeCamera_) {
        activeCamera_ = camera;
        emit activeCameraChanged();
    }
}

SiYi *SiYi::instance()
{
    if (!instance_) {
        instance_ = new SiYi(qApp);
    }

    Q_ASSERT_X(instance_, __FUNCTION__,
               "Can not allocate memory for SiYi instance!");
    return instance_;
}

SiYiCamera *SiYi::cameraInstance()
{
    return camera_;
}

SiYiTransmitter *SiYi::transmitterInstance()
{
    return transmitter_;
}
