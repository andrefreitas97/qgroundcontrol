#pragma once

#include <QObject>
#include <QHash>
#include <QMutex>
#include <QStringList>
#include <atomic>
#include <thread>
#include <gst/gst.h>

typedef struct _GstRTSPServer GstRTSPServer;
typedef struct _GstRTSPMediaFactory GstRTSPMediaFactory;
typedef struct _GstRTSPMedia GstRTSPMedia;

class GstShareBridge : public QObject
{
    Q_OBJECT
public:
    explicit GstShareBridge(QObject* parent = nullptr);
    ~GstShareBridge() override;
    void setCaps(GstCaps* caps);
    void setH264ParameterSets(const QString& value);
    void push(GstBuffer* buffer);
    void reset();
    void startPeer(const QString& id, const QString& stun, const QStringList& turns);
    void stopPeer(const QString& id);
    void setAnswer(const QString& id, const QString& sdp);
    void addIce(const QString& id, int line, const QString& candidate);
    void setTakUrl(const QString& url);

    Q_INVOKABLE void requestOffer(const QString& id);

signals:
    void offerReady(const QString& id, const QString& sdp);
    void iceReady(const QString& id, int line, const QString& mid, const QString& candidate);
    void peerFailed(const QString& id);
    void takPublishingChanged(bool active);

private:
    struct Peer {
        QString id;
        QString stun;
        QStringList turns;
        GstElement* pipeline = nullptr;
        GstElement* source = nullptr;
        GstElement* webrtc = nullptr;
        bool waitingForKeyframe = true;
        bool offerStarted = false;
    };
    static void onOfferCreated(GstPromise* promise, gpointer data);
    static void onIce(GstElement* webrtc, guint line, gchar* candidate, gpointer data);
    static void onTakBus(GstBus* bus, GstMessage* message, gpointer data);
    static void onTakMediaConfigure(GstRTSPMediaFactory* factory, GstRTSPMedia* media, gpointer data);
    void startPeerPipeline(Peer* peer);
    void stopPeerPipeline(Peer* peer);
    void startTakPipeline();
    void stopTakPipeline();
    bool h264Input() const;

    QMutex _mutex{QMutex::Recursive};
    QHash<QString, Peer*> _peers;
    GstCaps* _caps = nullptr;
    QString _h264ParameterSets;
    QString _h264ProfileLevelId;
    std::atomic<bool> _droppedInput{false};
    GstElement* _takPipeline = nullptr;
    GstElement* _takSource = nullptr;
    GstRTSPServer* _takServer = nullptr;
    GMainContext* _takContext = nullptr;
    GMainLoop* _takLoop = nullptr;
    std::thread _takThread;
    QList<GstElement*> _takSources;
    guint _takServerSource = 0;
    QString _takUrl;
    bool _takPublishing = false;
};
