#include "SiYiSdkProtocol.h"

#include <cstring>

namespace SiYiSdk {

namespace {
constexpr quint8 kStx0 = 0x55;
constexpr quint8 kStx1 = 0x66;
constexpr int    kHeaderLen = 8;                 // STX(2) CTRL(1) LEN(2) SEQ(2) CMD(1)
constexpr int    kCrcLen = 2;
constexpr int    kMaxDataLen = 4096;             // sanity bound; real payloads are < 64 bytes

quint16 crcTable[256];
bool    crcTableReady = false;

void buildCrcTable()
{
    // CRC-16/XMODEM, G(X) = X^16 + X^12 + X^5 + 1 (same table as the SDK guide)
    for (int i = 0; i < 256; ++i) {
        quint16 crc = static_cast<quint16>(i << 8);
        for (int bit = 0; bit < 8; ++bit) {
            crc = (crc & 0x8000) ? static_cast<quint16>((crc << 1) ^ 0x1021) : static_cast<quint16>(crc << 1);
        }
        crcTable[i] = crc;
    }
    crcTableReady = true;
}
} // namespace

quint16 crc16(const char* data, int len, quint16 init)
{
    if (!crcTableReady) {
        buildCrcTable();
    }
    quint16 crc = init;
    const quint8* p = reinterpret_cast<const quint8*>(data);
    while (len-- > 0) {
        const quint8 index = static_cast<quint8>((crc >> 8) ^ *p++);
        crc = static_cast<quint16>((crc << 8) ^ crcTable[index]);
    }
    return crc;
}

QByteArray pack(quint8 cmd, const QByteArray& data, quint16 seq, bool needAck)
{
    QByteArray frame;
    frame.reserve(kHeaderLen + data.size() + kCrcLen);
    frame.append(static_cast<char>(kStx0));
    frame.append(static_cast<char>(kStx1));
    frame.append(static_cast<char>(needAck ? 0x01 : 0x00));
    frame.append(static_cast<char>(data.size() & 0xFF));
    frame.append(static_cast<char>((data.size() >> 8) & 0xFF));
    frame.append(static_cast<char>(seq & 0xFF));
    frame.append(static_cast<char>((seq >> 8) & 0xFF));
    frame.append(static_cast<char>(cmd));
    frame.append(data);
    const quint16 crc = crc16(frame.constData(), frame.size());
    frame.append(static_cast<char>(crc & 0xFF));
    frame.append(static_cast<char>((crc >> 8) & 0xFF));
    return frame;
}

QList<Frame> Parser::feed(const QByteArray& bytes)
{
    QList<Frame> frames;
    _buffer.append(bytes);

    while (_buffer.size() >= kHeaderLen + kCrcLen) {
        // Resynchronise on the start marker
        if (static_cast<quint8>(_buffer.at(0)) != kStx0 || static_cast<quint8>(_buffer.at(1)) != kStx1) {
            int next = _buffer.indexOf(static_cast<char>(kStx0), 1);
            while (next >= 0 && next + 1 < _buffer.size() && static_cast<quint8>(_buffer.at(next + 1)) != kStx1) {
                next = _buffer.indexOf(static_cast<char>(kStx0), next + 1);
            }
            if (next < 0) {
                // Keep a trailing 0x55 in case the 0x66 arrives in the next chunk
                const bool keepLast = static_cast<quint8>(_buffer.at(_buffer.size() - 1)) == kStx0;
                _buffer = keepLast ? _buffer.right(1) : QByteArray();
                break;
            }
            _buffer.remove(0, next);
            continue;
        }

        const quint8* h = reinterpret_cast<const quint8*>(_buffer.constData());
        const int dataLen = h[3] | (h[4] << 8);
        if (dataLen > kMaxDataLen) {
            _buffer.remove(0, 1);           // implausible length: skip this STX
            continue;
        }
        const int frameLen = kHeaderLen + dataLen + kCrcLen;
        if (_buffer.size() < frameLen) {
            break;                          // wait for the rest
        }

        const quint16 expected = crc16(_buffer.constData(), kHeaderLen + dataLen);
        const quint16 received = static_cast<quint16>(h[kHeaderLen + dataLen] | (h[kHeaderLen + dataLen + 1] << 8));
        if (expected != received) {
            ++_crcErrors;
            _buffer.remove(0, 1);
            continue;
        }

        Frame f;
        f.ctrl = h[2];
        f.seq  = static_cast<quint16>(h[5] | (h[6] << 8));
        f.cmd  = h[7];
        f.data = _buffer.mid(kHeaderLen, dataLen);
        frames.append(f);
        _buffer.remove(0, frameLen);
    }
    return frames;
}

Writer& Writer::u8(quint8 v)
{
    _b.append(static_cast<char>(v));
    return *this;
}

Writer& Writer::u16(quint16 v)
{
    _b.append(static_cast<char>(v & 0xFF));
    _b.append(static_cast<char>((v >> 8) & 0xFF));
    return *this;
}

Writer& Writer::u32(quint32 v)
{
    for (int i = 0; i < 4; ++i) {
        _b.append(static_cast<char>((v >> (8 * i)) & 0xFF));
    }
    return *this;
}

Writer& Writer::u64(quint64 v)
{
    for (int i = 0; i < 8; ++i) {
        _b.append(static_cast<char>((v >> (8 * i)) & 0xFF));
    }
    return *this;
}

Writer& Writer::f32(float v)
{
    quint32 raw = 0;
    static_assert(sizeof(raw) == sizeof(v), "float must be 32 bit");
    std::memcpy(&raw, &v, sizeof(raw));
    return u32(raw);
}

quint8 Reader::u8()
{
    if (!has(1)) {
        _pos = _b.size();
        return 0;
    }
    return static_cast<quint8>(_b.at(_pos++));
}

quint16 Reader::u16()
{
    const quint16 lo = u8();
    const quint16 hi = u8();
    return static_cast<quint16>(lo | (hi << 8));
}

quint32 Reader::u32()
{
    quint32 v = 0;
    for (int i = 0; i < 4; ++i) {
        v |= static_cast<quint32>(u8()) << (8 * i);
    }
    return v;
}

} // namespace SiYiSdk
