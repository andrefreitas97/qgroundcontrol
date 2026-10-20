#ifndef SIYI_H
#define SIYI_H

#include <QMutex>
#include <QObject>
#include <QVariant>

#include "SiYiCamera.h"
#include "SiYiSdkCamera.h"
#include "SiYiTransmitter.h"

class SiYi : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariant camera READ camera CONSTANT)
    Q_PROPERTY(QVariant transmitter READ transmitter CONSTANT)
    Q_PROPERTY(bool isAndroid READ isAndroid CONSTANT)
    Q_PROPERTY(bool hideWidgets READ hideWidgets WRITE setHideWidgets NOTIFY hideWidgetsChanged FINAL)
    Q_PROPERTY(int iconsHeight READ iconsHeight WRITE setIconsHeight NOTIFY iconsHeightChanged FINAL)
    // Official SIYI SDK (port 37260) cameras. "gimbal" is the swappable gimbal
    // slot (ZT6 or A8 mini, follows the selected gimbal stream); activeCamera is
    // the one whose stream is on screen, or null for a non-SIYI stream (Celera, ZIO...).
    Q_PROPERTY(SiYiSdkCamera* gimbal        READ gimbal         CONSTANT)
    Q_PROPERTY(SiYiSdkCamera* zt6           READ gimbal         CONSTANT)   // compatibility alias
    Q_PROPERTY(SiYiSdkCamera* fpv           READ fpv            CONSTANT)
    Q_PROPERTY(SiYiSdkCamera* activeCamera  READ activeCamera   NOTIFY activeCameraChanged)
public:
    explicit SiYi(QObject *parent = nullptr);
    static SiYi *instance();
    SiYiCamera *cameraInstance();
    SiYiTransmitter *transmitterInstance();

    SiYiSdkCamera* gimbal() const { return gimbal_; }
    SiYiSdkCamera* fpv() const { return fpv_; }
    SiYiSdkCamera* activeCamera() const { return activeCamera_; }
    // Called from QML whenever the stream URLs or the selected stream change
    Q_INVOKABLE void setStreamUrls(const QString& fpvUrl, const QString& zt6Url, const QString& a8Url,
                                   const QString& activeUrl);
    Q_SIGNAL void activeCameraChanged();
private:
    SiYiSdkCamera *gimbal_{nullptr};
    SiYiSdkCamera *fpv_{nullptr};
    SiYiSdkCamera *activeCamera_{nullptr};
    static SiYi *instance_;
    SiYiCamera *camera_;
    SiYiTransmitter *transmitter_;
    bool isTransmitterConnected_{false};
private:
    QVariant camera(){return QVariant::fromValue(camera_);}
    QVariant transmitter(){return QVariant::fromValue(transmitter_);}
private:
    bool isAndroid_;
    bool isAndroid(){return isAndroid_;}

    bool hideWidgets_{false};
    bool hideWidgets() { return hideWidgets_; }
    void setHideWidgets(bool hideWidgets)
    {
        hideWidgets_ = hideWidgets;
        emit hideWidgetsChanged();
    }
    Q_SIGNAL void hideWidgetsChanged();

    int iconsHeight_{54};
    int iconsHeight() { return iconsHeight_; }
    void setIconsHeight(int iconsHeight)
    {
        iconsHeight_ = iconsHeight;
        emit iconsHeightChanged();
    }
    Q_SIGNAL void iconsHeightChanged();
};

#endif // SIYI_H
