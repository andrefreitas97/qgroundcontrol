// Older SIYI camera protocol (TCP port 37256, STX 0x5566AABB, CRC32), used by the
// SIYI FPV app and by the previous SiYi client in this build. The official SDK
// (UDP 37260) does not cover the R1 / R1M recording camera, so SiYiSdkCamera falls
// back to this link when a camera does not answer the SDK.
//
// Frame (little-endian unless noted):
//   STX     4  0x55 0x66 0xAA 0xBB (big-endian 0x5566AABB)
//   CTRL    1
//   LEN     4  data length
//   SEQ     2
//   CMD     1
//   HCRC    4  CRC32 of the 12 bytes above
//   DATA    LEN
//   PCRC    4  CRC32 of the 16 header bytes + DATA
// CRC32: polynomial 0x04C11DB7, init 0, not reflected, no final xor.
#pragma once

#include <QByteArray>
#include <QHostAddress>
#include <QList>
#include <QObject>
#include <QTimer>

class QTcpSocket;

namespace SiYiLegacy {

constexpr quint16 kPort = 37256;

enum Cmd : quint8 {
    CmdRecordState  = 0x80,     // ack: u8 state (1 = recording). Also the heartbeat.
    CmdRecord       = 0x81,     // send: u8 (1 start, 0 stop). ack: u8 started, u8 result (0 = failed)
    CmdResolution   = 0x83,     // send: u8 stream (0 record, 1 main). ack: u8 stream, u8 enc, u16 w, u16 h, u16 kbps, u8
    CmdVersion      = 0x94,     // ack: u32 version (top byte = camera type), [u32 AI version]
};

struct Frame {
    quint8      cmd = 0;
    QByteArray  data;
};

quint32     crc32(const QByteArray& bytes);
QByteArray  pack(quint8 cmd, const QByteArray& data, quint16 seq, quint8 control = 0x01);

// Stream parser (TCP): keeps partial frames between feed() calls
class Parser
{
public:
    QList<Frame> feed(const QByteArray& bytes);
    void reset() { _buf.clear(); }
private:
    QByteArray _buf;
};

} // namespace SiYiLegacy

class SiYiLegacyLink : public QObject
{
    Q_OBJECT
public:
    explicit SiYiLegacyLink(QObject* parent = nullptr);

    void start      (const QHostAddress& ip, quint16 port = SiYiLegacy::kPort);
    void stop       ();
    bool running    () const { return _running; }
    bool connected  () const;
    void send       (quint8 cmd, const QByteArray& data = QByteArray());

signals:
    void frameReceived  (quint8 cmd, const QByteArray& data);
    void linkUp         ();
    void linkDown       ();

private:
    void _connect();

    QTcpSocket*         _socket = nullptr;
    QTimer              _retry;
    QTimer              _heartbeat;
    QHostAddress        _ip;
    quint16             _port = SiYiLegacy::kPort;
    quint16             _seq = 0;
    bool                _running = false;
    SiYiLegacy::Parser  _parser;
};
