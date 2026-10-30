// A software R1M that only speaks SIYI's older protocol (TCP 37256), like the real
// R1 / R1M recording camera, which does not answer the UDP SDK. Tests only.
#pragma once

#include "SiYiLegacyLink.h"

#include <QHostAddress>
#include <QObject>
#include <QTcpServer>
#include <QTcpSocket>
#include <QtEndian>

class FakeSiYiLegacyCamera : public QObject
{
    Q_OBJECT
public:
    explicit FakeSiYiLegacyCamera(const QHostAddress& bindAddress, quint16 port = SiYiLegacy::kPort, QObject* parent = nullptr)
        : QObject(parent)
    {
        _server.listen(bindAddress, port);
        connect(&_server, &QTcpServer::newConnection, this, [this]() {
            while (QTcpSocket* s = _server.nextPendingConnection()) {
                _client = s;
                _parser.reset();
                connect(s, &QTcpSocket::readyRead, this, [this, s]() {
                    for (const SiYiLegacy::Frame& f : _parser.feed(s->readAll())) _handle(s, f);
                });
            }
        });
    }
    bool listening() const { return _server.isListening(); }

    bool    recording = false;
    quint32 version   = 0x71000203;     // type 0x71 = R1M, v0.2.3
    int     records   = 0;
    QByteArray lastCodecSet;            // payload of the last 0x84 (set codec)

private:
    void _reply(QTcpSocket* s, quint8 cmd, const QByteArray& data) { s->write(SiYiLegacy::pack(cmd, data, _seq++, 0x00)); }
    static QByteArray le16(quint16 v) { const quint16 x = qToLittleEndian(v); return QByteArray(reinterpret_cast<const char*>(&x), 2); }
    static QByteArray le32(quint32 v) { const quint32 x = qToLittleEndian(v); return QByteArray(reinterpret_cast<const char*>(&x), 4); }

    void _handle(QTcpSocket* s, const SiYiLegacy::Frame& f)
    {
        switch (f.cmd) {
        case 0x94: _reply(s, 0x94, le32(version)); break;
        case 0x80: _reply(s, 0x80, QByteArray(1, char(recording ? 1 : 0))); break;
        case 0x81: ++records; recording = !f.data.isEmpty() && f.data[0] == 1;
                   _reply(s, 0x81, QByteArray(1, char(recording ? 1 : 0)) + QByteArray(1, char(1))); break;
        case 0x83: {
            const int stream = f.data.isEmpty() ? 0 : f.data[0];
            _reply(s, 0x83, QByteArray(1, char(stream)) + QByteArray(1, char(1))
                            + le16(stream == 0 ? 1920 : 1280) + le16(stream == 0 ? 1080 : 720) + le16(stream == 0 ? 12000 : 2000) + QByteArray(1, char(0)));
            break;
        }
        case 0x84: if (f.data.size() >= 9) { lastCodecSet = f.data; } _reply(s, 0x84, QByteArray(1, char(1))); break;
        default: break;
        }
    }

    QTcpServer          _server;
    QTcpSocket*         _client = nullptr;
    SiYiLegacy::Parser  _parser;
    quint16             _seq = 0;
};
