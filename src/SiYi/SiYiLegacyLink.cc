#include "SiYiLegacyLink.h"

#include <QTcpSocket>
#include <QtEndian>

namespace SiYiLegacy {

namespace {
constexpr int kHeaderLen  = 16;
constexpr int kMaxDataLen = 1024;   // replies are a few bytes; anything bigger is garbage

const quint32* crcTable()
{
    static quint32 table[256];
    static bool ready = false;
    if (!ready) {
        for (quint32 i = 0; i < 256; ++i) {
            quint32 c = i << 24;
            for (int k = 0; k < 8; ++k) {
                c = (c & 0x80000000u) ? (c << 1) ^ 0x04C11DB7u : (c << 1);
            }
            table[i] = c;
        }
        ready = true;
    }
    return table;
}

void appendLe32(QByteArray& b, quint32 v) { const quint32 le = qToLittleEndian(v); b.append(reinterpret_cast<const char*>(&le), 4); }
void appendLe16(QByteArray& b, quint16 v) { const quint16 le = qToLittleEndian(v); b.append(reinterpret_cast<const char*>(&le), 2); }
} // namespace

quint32 crc32(const QByteArray& bytes)
{
    const quint32* t = crcTable();
    quint32 crc = 0;
    for (const char ch : bytes) {
        crc = (crc << 8) ^ t[(static_cast<quint8>(ch) ^ (crc >> 24)) & 0xFF];
    }
    return crc;
}

QByteArray pack(quint8 cmd, const QByteArray& data, quint16 seq, quint8 control)
{
    QByteArray f;
    f.append(char(0x55)).append(char(0x66)).append(char(0xAA)).append(char(0xBB));
    f.append(char(control));
    appendLe32(f, static_cast<quint32>(data.size()));
    appendLe16(f, seq);
    f.append(char(cmd));
    appendLe32(f, crc32(f));            // header CRC over the first 12 bytes
    f.append(data);
    appendLe32(f, crc32(f));            // packet CRC over header + data
    return f;
}

QList<Frame> Parser::feed(const QByteArray& bytes)
{
    QList<Frame> out;
    _buf.append(bytes);
    while (_buf.size() >= 4) {
        if (!(quint8(_buf[0]) == 0x55 && quint8(_buf[1]) == 0x66 && quint8(_buf[2]) == 0xAA && quint8(_buf[3]) == 0xBB)) {
            _buf.remove(0, 1);
            continue;
        }
        if (_buf.size() < kHeaderLen) {
            break;
        }
        const quint32 len = qFromLittleEndian<quint32>(reinterpret_cast<const uchar*>(_buf.constData() + 5));
        if (len > quint32(kMaxDataLen)) {
            _buf.remove(0, 1);
            continue;
        }
        const int total = kHeaderLen + int(len) + 4;
        if (_buf.size() < total) {
            break;
        }
        // CRCs are not checked, like the previous client (TCP already protects the bytes)
        Frame f;
        f.cmd  = quint8(_buf[11]);
        f.data = _buf.mid(kHeaderLen, int(len));
        out.append(f);
        _buf.remove(0, total);
    }
    if (_buf.size() > 64 * 1024) {
        _buf.clear();
    }
    return out;
}

} // namespace SiYiLegacy

// ---------------------------------------------------------------------------

SiYiLegacyLink::SiYiLegacyLink(QObject* parent)
    : QObject(parent)
{
    _socket = new QTcpSocket(this);
    connect(_socket, &QTcpSocket::connected, this, [this]() {
        _parser.reset();
        _heartbeat.start();
        emit linkUp();
    });
    connect(_socket, &QTcpSocket::disconnected, this, [this]() {
        _heartbeat.stop();
        emit linkDown();
        if (_running) _retry.start();
    });
    connect(_socket, &QTcpSocket::errorOccurred, this, [this](QAbstractSocket::SocketError) {
        if (_socket->state() != QAbstractSocket::ConnectedState && _running) {
            _retry.start();
        }
    });
    connect(_socket, &QTcpSocket::readyRead, this, [this]() {
        for (const SiYiLegacy::Frame& f : _parser.feed(_socket->readAll())) {
            emit frameReceived(f.cmd, f.data);
        }
    });

    _retry.setSingleShot(true);
    _retry.setInterval(3000);
    connect(&_retry, &QTimer::timeout, this, &SiYiLegacyLink::_connect);

    // The camera expects regular traffic; the record-state request doubles as heartbeat
    _heartbeat.setInterval(1500);
    connect(&_heartbeat, &QTimer::timeout, this, [this]() { send(SiYiLegacy::CmdRecordState); });
}

void SiYiLegacyLink::start(const QHostAddress& ip, quint16 port)
{
    if (_running && ip == _ip && port == _port) {
        return;
    }
    stop();
    _ip = ip;
    _port = port;
    _running = true;
    _connect();
}

void SiYiLegacyLink::stop()
{
    _running = false;
    _retry.stop();
    _heartbeat.stop();
    if (_socket->state() != QAbstractSocket::UnconnectedState) {
        _socket->abort();
    }
}

bool SiYiLegacyLink::connected() const
{
    return _socket->state() == QAbstractSocket::ConnectedState;
}

void SiYiLegacyLink::send(quint8 cmd, const QByteArray& data)
{
    if (connected()) {
        _socket->write(SiYiLegacy::pack(cmd, data, _seq++));
    }
}

void SiYiLegacyLink::_connect()
{
    if (!_running || _ip.isNull()) {
        return;
    }
    if (_socket->state() != QAbstractSocket::UnconnectedState) {
        _socket->abort();
    }
    _socket->connectToHost(_ip, _port);
}
