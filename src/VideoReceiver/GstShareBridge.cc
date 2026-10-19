#include "GstShareBridge.h"

#include <QMutexLocker>
#include <QNetworkInterface>
#include <QPointer>
#include <QUrl>
#include <memory>
#include <gst/app/gstappsrc.h>
#pragma push_macro("signals")
#undef signals
#include <gst/rtsp-server/rtsp-server.h>
#pragma pop_macro("signals")
#include <gst/sdp/sdp.h>
#define GST_USE_UNSTABLE_API
#include <gst/webrtc/webrtc.h>

namespace {
struct OfferContext {
    QPointer<GstShareBridge> bridge;
    QString id;
    GstElement* webrtc;
};

struct OfferTrigger {
    QPointer<GstShareBridge> bridge;
    QString id;
    std::atomic<bool> started{false};
};

GstPadProbeReturn onFirstPacket(GstPad*, GstPadProbeInfo*, gpointer data)
{
    OfferTrigger* trigger = static_cast<OfferTrigger*>(data);
    if (!trigger->started.exchange(true, std::memory_order_relaxed) && trigger->bridge)
        QMetaObject::invokeMethod(trigger->bridge, "requestOffer", Qt::QueuedConnection,
                                  Q_ARG(QString, trigger->id));
    return GST_PAD_PROBE_OK;
}

}

GstShareBridge::GstShareBridge(QObject* parent) : QObject(parent) {}

GstShareBridge::~GstShareBridge()
{
    reset();
    if (_takLoop) {
        g_main_loop_quit(_takLoop);
        if (_takThread.joinable()) _takThread.join();
        g_main_loop_unref(_takLoop);
        g_main_context_unref(_takContext);
    }
}

bool GstShareBridge::h264Input() const
{
    return _caps && gst_caps_get_size(_caps) > 0
            && g_str_has_prefix(gst_structure_get_name(gst_caps_get_structure(_caps, 0)), "video/x-h264");
}

void GstShareBridge::setCaps(GstCaps* caps)
{
    if (!caps || gst_caps_is_empty(caps)) return;
    QMutexLocker lock(&_mutex);
    if (_caps && gst_caps_is_equal(_caps, caps)) return;
    if (_caps) gst_caps_unref(_caps);
    _caps = gst_caps_ref(caps);
    for (Peer* peer : _peers) {
        stopPeerPipeline(peer);
        startPeerPipeline(peer);
    }
    stopTakPipeline();
    startTakPipeline();
}

void GstShareBridge::setH264ParameterSets(const QString& value)
{
    QMutexLocker lock(&_mutex);
    _h264ParameterSets = value;
    const QByteArray sps = QByteArray::fromBase64(value.section(',', 0, 0).toLatin1());
    _h264ProfileLevelId = sps.size() >= 4
            ? QString::fromLatin1(sps.mid(1, 3).toHex()) : QString();
}

void GstShareBridge::push(GstBuffer* buffer)
{
    if (!buffer) return;
    if (!_mutex.tryLock()) {
        _droppedInput.store(true, std::memory_order_relaxed);
        return;
    }
    if (_droppedInput.exchange(false, std::memory_order_relaxed)) {
        for (Peer* peer : _peers) peer->waitingForKeyframe = true;
    }
    for (Peer* peer : _peers) {
        if (!peer->source) continue;
        if (gst_app_src_get_current_level_bytes(GST_APP_SRC(peer->source)) >= 1024 * 1024) {
            peer->waitingForKeyframe = true;
            continue;
        }
        if (peer->waitingForKeyframe
                && GST_BUFFER_FLAG_IS_SET(buffer, GST_BUFFER_FLAG_DELTA_UNIT)) {
            continue;
        }
        GstBuffer* copy = gst_buffer_copy(buffer);
        if (!copy) {
            peer->waitingForKeyframe = true;
            continue;
        }
        GST_BUFFER_PTS(copy) = GST_CLOCK_TIME_NONE;
        GST_BUFFER_DTS(copy) = GST_CLOCK_TIME_NONE;
        const GstFlowReturn result = gst_app_src_push_buffer(GST_APP_SRC(peer->source), copy);
        peer->waitingForKeyframe = result != GST_FLOW_OK;
    }
    if (_takSource && gst_app_src_get_current_level_bytes(GST_APP_SRC(_takSource)) < 1024 * 1024)
        gst_app_src_push_buffer(GST_APP_SRC(_takSource), gst_buffer_copy(buffer));
    for (auto it = _takSources.begin(); it != _takSources.end();) {
        GstElement* source = *it;
        if (gst_app_src_get_current_level_bytes(GST_APP_SRC(source)) >= 1024 * 1024) {
            ++it;
            continue;
        }
        GstBuffer* copy = gst_buffer_copy(buffer);
        GST_BUFFER_PTS(copy) = GST_CLOCK_TIME_NONE;
        GST_BUFFER_DTS(copy) = GST_CLOCK_TIME_NONE;
        if (gst_app_src_push_buffer(GST_APP_SRC(source), copy) == GST_FLOW_OK) {
            ++it;
        } else {
            gst_object_unref(source);
            it = _takSources.erase(it);
        }
    }
    _mutex.unlock();
}

void GstShareBridge::reset()
{
    QMutexLocker lock(&_mutex);
    for (Peer* peer : _peers) stopPeerPipeline(peer);
    stopTakPipeline();
    if (_caps) gst_caps_unref(_caps);
    _caps = nullptr;
    _h264ParameterSets.clear();
    _h264ProfileLevelId.clear();
    _droppedInput.store(false, std::memory_order_relaxed);
}

void GstShareBridge::startPeer(const QString& id, const QString& stun, const QStringList& turns)
{
    QMutexLocker lock(&_mutex);
    Peer* peer = _peers.value(id, nullptr);
    if (!peer) {
        peer = new Peer;
        peer->id = id;
        _peers.insert(id, peer);
    }
    peer->stun = stun;
    peer->turns = turns;
    stopPeerPipeline(peer);
    startPeerPipeline(peer);
}

void GstShareBridge::stopPeer(const QString& id)
{
    QMutexLocker lock(&_mutex);
    Peer* peer = _peers.take(id);
    if (peer) {
        stopPeerPipeline(peer);
        delete peer;
    }
}

void GstShareBridge::startPeerPipeline(Peer* peer)
{
    if (!_caps || !peer) return;
    peer->waitingForKeyframe = true;
    peer->offerStarted = false;
    const bool screenCodec = h264Input() && !_h264ParameterSets.isEmpty();
    const QString codec = screenCodec
            ? QStringLiteral("h264parse ! avdec_h264 ! video/x-raw,format=I420 ! x264enc tune=zerolatency speed-preset=ultrafast bitrate=1800 key-int-max=15 bframes=0 cabac=false byte-stream=true ! video/x-h264,profile=constrained-baseline ! h264parse ! video/x-h264,stream-format=avc,alignment=au")
            : h264Input() ? QStringLiteral("h264parse name=qgc-parser ! video/x-h264,stream-format=avc,alignment=au")
            : QStringLiteral("h265parse ! avdec_h265 ! videoconvert ! x264enc tune=zerolatency speed-preset=ultrafast bitrate=2000 key-int-max=30 ! h264parse name=qgc-parser");
    QString rtpCaps = QStringLiteral("application/x-rtp,media=video,encoding-name=H264,payload=96,packetization-mode=(string)1");
    if (!screenCodec && !_h264ProfileLevelId.isEmpty())
        rtpCaps += QStringLiteral(",profile-level-id=(string)") + _h264ProfileLevelId;
    const QByteArray description = QStringLiteral("appsrc name=source is-live=true format=time do-timestamp=true block=false max-bytes=1048576 ! queue max-size-buffers=8 max-size-bytes=0 max-size-time=0 leaky=no ! %1 ! rtph264pay name=qgc-pay pt=96 config-interval=-1 aggregate-mode=zero-latency ! %2 ! webrtcbin name=rtc bundle-policy=max-bundle")
            .arg(codec, rtpCaps).toUtf8();
    GError* error = nullptr;
    peer->pipeline = gst_parse_launch(description.constData(), &error);
    if (error) {
        qWarning("GstShareBridge pipeline error: %s", error->message);
        g_error_free(error);
        if (peer->pipeline) gst_object_unref(peer->pipeline);
        peer->pipeline = nullptr;
    }
    if (!peer->pipeline) {
        emit peerFailed(peer->id);
        return;
    }
    peer->source = gst_bin_get_by_name(GST_BIN(peer->pipeline), "source");
    peer->webrtc = gst_bin_get_by_name(GST_BIN(peer->pipeline), "rtc");
    if (!peer->source || !peer->webrtc) {
        stopPeerPipeline(peer);
        emit peerFailed(peer->id);
        return;
    }
    if (screenCodec) {
        GstElement* payloader = gst_bin_get_by_name(GST_BIN(peer->pipeline), "qgc-pay");
        GstPad* pad = payloader ? gst_element_get_static_pad(payloader, "src") : nullptr;
        if (pad) {
            gst_pad_add_probe(pad, GST_PAD_PROBE_TYPE_BUFFER, onFirstPacket,
                    new OfferTrigger{this, peer->id}, [](gpointer data) {
                        delete static_cast<OfferTrigger*>(data);
                    });
            gst_object_unref(pad);
        }
        if (payloader) gst_object_unref(payloader);
    }
    gst_app_src_set_caps(GST_APP_SRC(peer->source), _caps);
    if (!peer->stun.isEmpty()) g_object_set(peer->webrtc, "stun-server", peer->stun.toUtf8().constData(), nullptr);
    for (const QString& turn : peer->turns) {
        gboolean added = FALSE;
        g_signal_emit_by_name(peer->webrtc, "add-turn-server", turn.toUtf8().constData(), &added);
    }
    g_signal_connect(peer->webrtc, "on-ice-candidate", G_CALLBACK(onIce), this);
    if (gst_element_set_state(peer->pipeline, GST_STATE_PLAYING) == GST_STATE_CHANGE_FAILURE) {
        stopPeerPipeline(peer);
        emit peerFailed(peer->id);
        return;
    }
    if (!screenCodec) requestOffer(peer->id);
}

void GstShareBridge::requestOffer(const QString& id)
{
    QMutexLocker lock(&_mutex);
    Peer* peer = _peers.value(id, nullptr);
    if (!peer || !peer->webrtc || peer->offerStarted) return;
    peer->offerStarted = true;
    GstPromise* promise = gst_promise_new_with_change_func(onOfferCreated,
            new OfferContext{this, id, GST_ELEMENT(gst_object_ref(peer->webrtc))}, nullptr);
    g_signal_emit_by_name(peer->webrtc, "create-offer", nullptr, promise);
}

void GstShareBridge::stopPeerPipeline(Peer* peer)
{
    if (!peer) return;
    peer->waitingForKeyframe = true;
    peer->offerStarted = false;
    if (!peer->pipeline) return;
    if (peer->webrtc) g_signal_handlers_disconnect_by_data(peer->webrtc, this);
    gst_element_set_state(peer->pipeline, GST_STATE_NULL);
    if (peer->source) gst_object_unref(peer->source);
    if (peer->webrtc) gst_object_unref(peer->webrtc);
    gst_object_unref(peer->pipeline);
    peer->source = nullptr;
    peer->webrtc = nullptr;
    peer->pipeline = nullptr;
}

void GstShareBridge::onOfferCreated(GstPromise* promise, gpointer data)
{
    std::unique_ptr<OfferContext> context(static_cast<OfferContext*>(data));
    const GstStructure* reply = gst_promise_get_reply(promise);
    GstWebRTCSessionDescription* offer = nullptr;
    if (reply) gst_structure_get(reply, "offer", GST_TYPE_WEBRTC_SESSION_DESCRIPTION, &offer, nullptr);
    if (context->bridge && offer) {
        GstShareBridge* bridge = context->bridge;
        QMutexLocker lock(&bridge->_mutex);
        Peer* peer = bridge->_peers.value(context->id, nullptr);
        if (peer && peer->webrtc == context->webrtc) {
            g_signal_emit_by_name(context->webrtc, "set-local-description", offer, nullptr);
            gchar* sdp = gst_sdp_message_as_text(offer->sdp);
            QMetaObject::invokeMethod(bridge, [bridge = context->bridge, id = context->id,
                                               webrtc = context->webrtc,
                                               text = QString::fromUtf8(sdp)]() {
                if (!bridge) return;
                QMutexLocker lock(&bridge->_mutex);
                Peer* peer = bridge->_peers.value(id, nullptr);
                if (peer && peer->webrtc == webrtc) emit bridge->offerReady(id, text);
            }, Qt::QueuedConnection);
            g_free(sdp);
        }
    }
    if (offer) gst_webrtc_session_description_free(offer);
    gst_object_unref(context->webrtc);
    gst_promise_unref(promise);
}

void GstShareBridge::setAnswer(const QString& id, const QString& text)
{
    QMutexLocker lock(&_mutex);
    Peer* peer = _peers.value(id, nullptr);
    if (!peer || !peer->webrtc) return;
    GstSDPMessage* sdp = nullptr;
    if (gst_sdp_message_new(&sdp) != GST_SDP_OK) return;
    const QByteArray bytes = text.toUtf8();
    if (gst_sdp_message_parse_buffer(reinterpret_cast<const guint8*>(bytes.constData()),
                                     bytes.size(), sdp) == GST_SDP_OK) {
        GstWebRTCSessionDescription* answer =
                gst_webrtc_session_description_new(GST_WEBRTC_SDP_TYPE_ANSWER, sdp);
        g_signal_emit_by_name(peer->webrtc, "set-remote-description", answer, nullptr);
        gst_webrtc_session_description_free(answer);
        peer->waitingForKeyframe = true;
    } else gst_sdp_message_free(sdp);
}

void GstShareBridge::addIce(const QString& id, int line, const QString& candidate)
{
    QMutexLocker lock(&_mutex);
    Peer* peer = _peers.value(id, nullptr);
    if (peer && peer->webrtc)
    {
        g_signal_emit_by_name(peer->webrtc, "add-ice-candidate", static_cast<guint>(line),
                              candidate.toUtf8().constData());
    }
}

void GstShareBridge::onIce(GstElement* webrtc, guint line, gchar* candidate, gpointer data)
{
    GstShareBridge* self = static_cast<GstShareBridge*>(data);
    QMutexLocker lock(&self->_mutex);
    for (Peer* peer : self->_peers) {
        if (peer->webrtc == webrtc) {
            GstWebRTCSessionDescription* local = nullptr;
            g_object_get(webrtc, "local-description", &local, nullptr);
            QString mid;
            if (local) {
                const GstSDPMedia* media = gst_sdp_message_get_media(local->sdp, line);
                if (media) mid = QString::fromUtf8(gst_sdp_media_get_attribute_val(media, "mid"));
                gst_webrtc_session_description_free(local);
            }
            emit self->iceReady(peer->id, static_cast<int>(line), mid, QString::fromUtf8(candidate));
            break;
        }
    }
}

void GstShareBridge::setTakUrl(const QString& url)
{
    QMutexLocker lock(&_mutex);
    if (_takUrl == url) return;
    stopTakPipeline();
    _takUrl = url;
    startTakPipeline();
}

void GstShareBridge::startTakPipeline()
{
    if (_takUrl.isEmpty() || !_caps) return;
    const QUrl url(_takUrl);
    bool local = false;
    for (const QHostAddress& address : QNetworkInterface::allAddresses())
        if (address.protocol() == QAbstractSocket::IPv4Protocol
                && address.toString() == url.host()) local = true;
    if (local && url.port() == 8556 && !url.path().isEmpty()) {
        if (!_takContext) {
            _takContext = g_main_context_new();
            _takLoop = g_main_loop_new(_takContext, FALSE);
            _takThread = std::thread([this]() {
                g_main_context_push_thread_default(_takContext);
                g_main_loop_run(_takLoop);
                g_main_context_pop_thread_default(_takContext);
            });
        }
        _takServer = gst_rtsp_server_new();
        gst_rtsp_server_set_service(_takServer, "8556");
        GstRTSPMountPoints* mounts = gst_rtsp_server_get_mount_points(_takServer);
        GstRTSPMediaFactory* factory = gst_rtsp_media_factory_new();
        const char* parser = h264Input() ? "h264parse ! rtph264pay" : "h265parse ! rtph265pay";
        const QString launch = QString("( appsrc name=qgc-source is-live=true format=time do-timestamp=true "
                                       "block=false max-bytes=1048576 ! queue max-size-buffers=8 "
                                       "leaky=downstream ! %1 name=pay0 pt=96 config-interval=1 )")
                                       .arg(parser);
        gst_rtsp_media_factory_set_launch(factory, launch.toUtf8().constData());
        g_signal_connect(factory, "media-configure", G_CALLBACK(onTakMediaConfigure), this);
        gst_rtsp_mount_points_add_factory(mounts, url.path().toUtf8().constData(), factory);
        gst_object_unref(mounts);
        _takServerSource = gst_rtsp_server_attach(_takServer, _takContext);
        if (!_takServerSource) {
            gst_object_unref(_takServer);
            _takServer = nullptr;
            return;
        }
        _takPublishing = true;
        emit takPublishingChanged(true);
        return;
    }
    _takPipeline = gst_pipeline_new("tak-publish");
    _takSource = gst_element_factory_make("appsrc", nullptr);
    GstElement* queue = gst_element_factory_make("queue", nullptr);
    GstElement* parser = gst_element_factory_make(h264Input() ? "h264parse" : "h265parse", nullptr);
    GstElement* sink = gst_element_factory_make("rtspclientsink", nullptr);
    if (!_takPipeline || !_takSource || !queue || !parser || !sink) {
        if (_takPipeline) gst_object_unref(_takPipeline);
        if (_takSource) gst_object_unref(_takSource);
        if (queue) gst_object_unref(queue);
        if (parser) gst_object_unref(parser);
        if (sink) gst_object_unref(sink);
        _takPipeline = nullptr;
        _takSource = nullptr;
        return;
    }
    g_object_set(_takSource, "is-live", TRUE, "format", GST_FORMAT_TIME,
                 "do-timestamp", TRUE, "block", FALSE, "max-bytes", 1048576u, nullptr);
    gst_app_src_set_caps(GST_APP_SRC(_takSource), _caps);
    g_object_set(queue, "max-size-buffers", 8u, "leaky", 2, nullptr);
    g_object_set(sink, "location", _takUrl.toUtf8().constData(), nullptr);
    gst_bin_add_many(GST_BIN(_takPipeline), _takSource, queue, parser, sink, nullptr);
    GstPad* srcPad = gst_element_get_static_pad(parser, "src");
    GstPad* sinkPad = gst_element_get_request_pad(sink, "sink_%u");
    const bool linked = gst_element_link_many(_takSource, queue, parser, nullptr)
            && srcPad && sinkPad && gst_pad_link(srcPad, sinkPad) == GST_PAD_LINK_OK;
    if (srcPad) gst_object_unref(srcPad);
    if (sinkPad) gst_object_unref(sinkPad);
    if (!linked) {
        stopTakPipeline();
        return;
    }
    GstBus* bus = gst_pipeline_get_bus(GST_PIPELINE(_takPipeline));
    gst_bus_enable_sync_message_emission(bus);
    g_signal_connect(bus, "sync-message", G_CALLBACK(onTakBus), this);
    gst_object_unref(bus);
    if (gst_element_set_state(_takPipeline, GST_STATE_PLAYING) == GST_STATE_CHANGE_FAILURE)
        stopTakPipeline();
}

void GstShareBridge::stopTakPipeline()
{
    if (_takServer) {
        GSource* source = g_main_context_find_source_by_id(_takContext, _takServerSource);
        if (source) g_source_destroy(source);
        _takServerSource = 0;
        gst_object_unref(_takServer);
        _takServer = nullptr;
    }
    for (GstElement* source : _takSources) gst_object_unref(source);
    _takSources.clear();
    if (_takPipeline) {
        GstBus* bus = gst_pipeline_get_bus(GST_PIPELINE(_takPipeline));
        gst_bus_disable_sync_message_emission(bus);
        g_signal_handlers_disconnect_by_data(bus, this);
        gst_object_unref(bus);
        gst_element_set_state(_takPipeline, GST_STATE_NULL);
        gst_object_unref(_takPipeline);
        _takPipeline = nullptr;
        _takSource = nullptr;
    }
    if (_takPublishing) {
        _takPublishing = false;
        emit takPublishingChanged(false);
    }
}

void GstShareBridge::onTakMediaConfigure(GstRTSPMediaFactory*, GstRTSPMedia* media, gpointer data)
{
    GstShareBridge* self = static_cast<GstShareBridge*>(data);
    GstElement* element = gst_rtsp_media_get_element(media);
    if (!element) return;
    GstElement* source = gst_bin_get_by_name_recurse_up(GST_BIN(element), "qgc-source");
    gst_object_unref(element);
    if (!source) return;
    QMutexLocker lock(&self->_mutex);
    if (!self->_takServer || !self->_caps) {
        gst_object_unref(source);
        return;
    }
    gst_app_src_set_caps(GST_APP_SRC(source), self->_caps);
    self->_takSources.append(source);
}

void GstShareBridge::onTakBus(GstBus*, GstMessage* message, gpointer data)
{
    GstShareBridge* self = static_cast<GstShareBridge*>(data);
    bool active = false;
    if (GST_MESSAGE_TYPE(message) == GST_MESSAGE_STATE_CHANGED) {
        GstState oldState, newState, pending;
        gst_message_parse_state_changed(message, &oldState, &newState, &pending);
        if (newState != GST_STATE_PLAYING) return;
        active = true;
    } else if (GST_MESSAGE_TYPE(message) != GST_MESSAGE_ERROR) return;
    GstObject* source = GST_MESSAGE_SRC(message);
    QMetaObject::invokeMethod(self, [self, source, active]() {
        QMutexLocker lock(&self->_mutex);
        if (!self->_takPipeline || (active && source != GST_OBJECT(self->_takPipeline))) return;
        if (self->_takPublishing != active) {
            self->_takPublishing = active;
            emit self->takPublishingChanged(active);
        }
    }, Qt::QueuedConnection);
}
