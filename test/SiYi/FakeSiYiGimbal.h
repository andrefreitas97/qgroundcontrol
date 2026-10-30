// A software ZT6 that answers the SIYI SDK over UDP like the real gimbal does
// (per the SDK guide). Used by the tests and the UI preview; not built into QGC.
#pragma once

#include "SiYiSdkProtocol.h"

#include <QElapsedTimer>
#include <QHostAddress>
#include <QObject>
#include <QTimer>
#include <QUdpSocket>

class FakeSiYiGimbal : public QObject
{
    Q_OBJECT
public:
    explicit FakeSiYiGimbal(const QHostAddress& bindAddress, quint16 port = 37260,
                            const QByteArray& hardwareId = "830220222229", quint8 firmwareType = 0x82,
                            QObject* parent = nullptr)
        : QObject(parent), _hwId(hardwareId), _fwType(firmwareType)
    {
        _sock.bind(bindAddress, port);
        connect(&_sock, &QUdpSocket::readyRead, this, &FakeSiYiGimbal::_read);
        _stream.setInterval(200);
        connect(&_stream, &QTimer::timeout, this, &FakeSiYiGimbal::_streamTemps);
        _stream.start();
    }
    bool bound() const { return _sock.state() == QAbstractSocket::BoundState; }

    // Observable state for tests
    bool    recording = false;
    int     sdState = -1;       // >= 0 overrides the record state byte (2 = no SD card)
    int     palette = 3, gain = 1, imageMode = 3, motion = 1, linkage = 0;
    double  zoom = 1.0, yaw = 12.3, pitch = -15.0;
    int     envOn = 1;
    quint16 envDist = 1000, envEms = 9500, envHum = 6000; qint16 envTa = 2300, envTu = -500;
    int     globalMode = 0, pointMode = 0, boxMode = 0;
    quint16 px = 0, py = 0, bx1 = 0, by1 = 0, bx2 = 0, by2 = 0;
    int     formats = 0, reboots = 0, shutters = 0, timeSyncs = 0;
    int     hdmiOsd = 1, photoNaming = 1, videoNaming = 2;
    bool    ignoreReboot = false;           // firmware without 0x80 support
    int     timeReply = 1;                  // 0x30 ack: 1 ok, 0 rejected, -1 no reply
    bool    rebootSilently = false;         // restarts at once without answering 0x80 (goes offline 4 s)
    bool    offline = false;                // powered off / restarting: ignore everything
    bool    slowZoom = false;               // absolute zoom moves 0.5x per second, like the real lens
    double  zoomTarget = -1;
    bool    codecNeedsRestart = false;      // like the real ZT6: 0x21 is stored, applied on reboot (0x80)
    quint16 nextW[3] = { 0, 0, 0 }, nextH[3] = { 0, 0, 0 }, nextKbps[3] = { 0, 0, 0 };
    quint16 codecW[3] = { 3840, 1920, 1280 }, codecH[3] = { 2160, 1080, 720 }, codecKbps[3] = { 15000, 4000, 4000 };
    bool    isA8() const { return _fwType == 0x72; }
    double  maxZoom() const { if (!isA8()) return 6.0; switch (codecH[0]) { case 2160: return 1.0; case 1440: return 3.5; case 1080: return 5.5; default: return 6.0; } }
    QList<quint8> received;

private slots:
    void _read()
    {
        while (_sock.hasPendingDatagrams()) {
            QByteArray d; d.resize(int(_sock.pendingDatagramSize()));
            QHostAddress from; quint16 port = 0;
            _sock.readDatagram(d.data(), d.size(), &from, &port);
            if (offline) continue;
            _peer = from; _peerPort = port;
            SiYiSdk::Parser p;
            for (const auto& f : p.feed(d)) { received.append(f.cmd); _handle(f); }
        }
    }

    void _streamTemps()
    {
        if (zoomTarget >= 0) {      // 200 ms tick
            zoom = qAbs(zoomTarget - zoom) <= 0.1 ? zoomTarget : zoom + (zoomTarget > zoom ? 0.1 : -0.1);
            if (zoom == zoomTarget) zoomTarget = -1;
        }
        if (_peerPort == 0) return;
        const double t = _clock.isValid() ? _clock.elapsed() / 1000.0 : (_clock.start(), 0.0);
        using SiYiSdk::Writer;
        if (globalMode == 2)
            _reply(0x14, Writer().u16(quint16(4210 + int(t * 37) % 300)).u16(quint16(qint16(-350)))
                                 .u16(fx(512)).u16(fy(140)).u16(fx(80)).u16(fy(420)).bytes());
        if (pointMode == 2)
            _reply(0x12, Writer().u16(quint16(3150 + int(t * 13) % 90)).u16(px).u16(py).bytes());
        if (boxMode == 2)
            _reply(0x13, Writer().u16(bx1).u16(by1).u16(bx2).u16(by2).u16(5120).u16(1830).u16(quint16((bx1 + bx2) / 2 + 20)).u16(quint16((by1 + by2) / 2 - 10)).u16(bx1 + 5).u16(by2 - 5).bytes());
    }

private:
    bool    _split() const { return imageMode == 0 || imageMode == 1; }
    quint16 fx(int sensorX) const { return quint16(_split() ? 960 + sensorX * 960 / 640 : sensorX); }
    quint16 fy(int sensorY) const { return quint16(_split() ? sensorY * 1080 / 512 : sensorY); }
    void _reply(quint8 cmd, const QByteArray& data)
    {
        _sock.writeDatagram(SiYiSdk::pack(cmd, data, _seq++, false), _peer, _peerPort);
    }

    void _handle(const SiYiSdk::Frame& f)
    {
        using SiYiSdk::Writer;
        SiYiSdk::Reader r(f.data);
        if (isA8() && (f.cmd == 0x10 || f.cmd == 0x11 || (f.cmd >= 0x12 && f.cmd <= 0x14) || f.cmd == 0x1A || f.cmd == 0x1B
                       || (f.cmd >= 0x33 && f.cmd <= 0x3C) || f.cmd == 0x4F)) {
            return;
        }
        switch (f.cmd) {
        case 0x01: _reply(0x01, Writer().u32((quint32(_fwType) << 24) | 0x010003).u32(0x83000106).u32(0).bytes()); break;
        case 0x02: { QByteArray id = _hwId; id.resize(12); _reply(0x02, id); break; }
        case 0x05: { const int dir = r.i8(); zoom = qBound(1.0, zoom + dir * 0.5, 6.0); _reply(0x05, Writer().u16(quint16(zoom * 10)).bytes()); break; }
        case 0x08: _reply(0x08, Writer().u8(1).bytes()); yaw = 0; pitch = (r.u8() == 4 || f.data.at(0) == 2) ? -90 : 0; break;
        case 0x0A: _reply(0x0A, Writer().u8(0).u8(0).u8(0).u8(quint8(sdState >= 0 ? sdState : (recording ? 1 : 0))).u8(quint8(motion)).u8(1).u8(0).u8(quint8(linkage)).bytes()); break;
        case 0x0C: {
            const int func = r.u8();
            if (func == 0) _reply(0x0B, Writer().u8(0).bytes());
            else if (func == 2) { recording = !recording; _reply(0x0B, Writer().u8(recording ? 5 : 6).bytes()); }
            else if (func >= 3 && func <= 5) motion = func - 3;
            else if (func == 10) linkage = !linkage;
            break;
        }
        case 0x0D: _reply(0x0D, Writer().i16(qint16(yaw * 10)).i16(qint16(pitch * 10)).i16(3).i16(0).i16(0).i16(0).bytes()); break;
        case 0x0E: yaw = r.i16() / 10.0; pitch = r.i16() / 10.0; _reply(0x0E, Writer().i16(qint16(yaw * 10)).i16(qint16(pitch * 10)).i16(0).bytes()); break;
        case 0x0F: { const int w = r.u8(), t = r.u8(); if (slowZoom) zoomTarget = w + t / 10.0; else zoom = w + t / 10.0; _reply(0x0F, Writer().u8(1).bytes()); break; }
        case 0x10: _reply(0x10, Writer().u8(quint8(imageMode)).bytes()); break;
        case 0x11: imageMode = r.u8(); _reply(0x11, Writer().u8(quint8(imageMode)).bytes()); break;
        case 0x12: px = r.u16(); py = r.u16(); pointMode = r.u8(); if (pointMode == 1) _reply(0x12, Writer().u16(3172).u16(px).u16(py).bytes()); break;
        case 0x13: bx1 = r.u16(); by1 = r.u16(); bx2 = r.u16(); by2 = r.u16(); boxMode = r.u8(); break;
        case 0x14: globalMode = r.u8(); if (globalMode == 1) _streamOnceGlobal(); break;
        case 0x16: { const double m = maxZoom(); _reply(0x16, Writer().u8(quint8(int(m))).u8(quint8(qRound((m - int(m)) * 10))).bytes()); break; }
        case 0x18: _reply(0x18, Writer().u8(quint8(int(zoom))).u8(quint8(qRound((zoom - int(zoom)) * 10))).bytes()); break;
        case 0x1A: _reply(0x1A, Writer().u8(quint8(palette)).bytes()); break;
        case 0x1B: palette = r.u8(); _reply(0x1B, Writer().u8(quint8(palette)).bytes()); break;
        case 0x20: { const int s = qBound(0, int(r.u8()), 2);
                     _reply(0x20, Writer().u8(quint8(s)).u8(2).u16(codecW[s]).u16(codecH[s]).u16(codecKbps[s]).u8(isA8() ? 25 : 30).bytes()); break; }
        case 0x21: { const int s = qBound(0, int(r.u8()), 2); r.u8();
                     quint16* w = codecNeedsRestart ? nextW : codecW; quint16* h = codecNeedsRestart ? nextH : codecH; quint16* k = codecNeedsRestart ? nextKbps : codecKbps;
                     w[s] = r.u16(); h[s] = r.u16(); k[s] = r.u16();
                     _reply(0x21, Writer().u8(quint8(s)).u8(1).bytes()); break; }
        case 0x41: { const qint16 a = r.i16(); if (r.u8() == 0) yaw = a / 10.0; else pitch = a / 10.0;
                     _reply(0x41, Writer().i16(qint16(yaw * 10)).i16(qint16(pitch * 10)).i16(0).bytes()); break; }
        case 0x49: { const int t = r.u8(); _reply(0x49, Writer().u8(quint8(t)).u8(quint8(t == 0 ? photoNaming : videoNaming)).bytes()); break; }
        case 0x4A: { const int t = r.u8(); const int n = r.u8(); if (t == 0) photoNaming = n; else videoNaming = n;
                     _reply(0x4A, Writer().u8(quint8(t)).u8(quint8(n)).bytes()); break; }
        case 0x4B: if (isA8() || _fwType == 0x82) _reply(0x4B, Writer().u8(quint8(hdmiOsd)).bytes()); break;
        case 0x4C: hdmiOsd = r.u8(); _reply(0x4C, Writer().u8(quint8(hdmiOsd)).bytes()); break;
        case 0x30: ++timeSyncs; if (timeReply >= 0) _reply(0x30, Writer().u8(quint8(timeReply)).bytes()); break;
        case 0x33: _reply(0x33, Writer().u8(0).bytes()); break;
        case 0x37: _reply(0x37, Writer().u8(quint8(gain)).bytes()); break;
        case 0x38: gain = r.u8(); _reply(0x38, Writer().u8(quint8(gain)).bytes()); break;
        // SDK guide v0.1.0 assignment: 0x39/0x3A parameters, 0x3B/0x3C switch
        case 0x39: _reply(0x39, Writer().u16(envDist).u16(envEms).u16(envHum).i16(envTa).i16(envTu).bytes()); break;
        case 0x3A: envDist = r.u16(); envEms = r.u16(); envHum = r.u16(); envTa = r.i16(); envTu = r.i16(); _reply(0x3A, Writer().u8(1).bytes()); break;
        case 0x3B: _reply(0x3B, Writer().u8(quint8(envOn)).bytes()); break;
        case 0x3C: envOn = r.u8(); _reply(0x3C, Writer().u8(quint8(envOn)).bytes()); break;
        case 0x48: ++formats; _reply(0x48, Writer().u8(1).bytes()); break;
        case 0x4F: ++shutters; _reply(0x4F, Writer().u8(1).bytes()); break;
        case 0x80: if (ignoreReboot) break;
                   if (rebootSilently) { ++reboots; offline = true; QTimer::singleShot(4000, this, [this]() { offline = false; }); break; }
                   ++reboots;
                   for (int s = 0; s < 3; ++s) if (nextH[s]) { codecW[s] = nextW[s]; codecH[s] = nextH[s]; codecKbps[s] = nextKbps[s]; nextH[s] = 0; }
                   _reply(0x80, f.data); break;
        default: break;
        }
    }
    void _streamOnceGlobal()
    {
        using SiYiSdk::Writer;
        _reply(0x14, Writer().u16(4210).u16(quint16(qint16(-350))).u16(fx(512)).u16(fy(140)).u16(fx(80)).u16(fy(420)).bytes());
    }

    QUdpSocket      _sock;
    QTimer          _stream;
    QElapsedTimer   _clock;
    QHostAddress    _peer;
    quint16         _peerPort = 0;
    quint16         _seq = 0;
    QByteArray      _hwId;
    quint8          _fwType = 0x82;
};
