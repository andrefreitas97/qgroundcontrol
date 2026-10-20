/****************************************************************************
 *
 * SIYI Gimbal Camera SDK - wire protocol (UDP/TCP port 37260)
 *
 * Frame layout (all multi-byte fields little-endian):
 *   STX(2)=0x55 0x66 | CTRL(1) | DATA_LEN(2) | SEQ(2) | CMD_ID(1) | DATA(n) | CRC16(2)
 * CRC16 is CRC-16/XMODEM (poly 0x1021, init 0) over every byte before the CRC.
 *
 * Source: "SIYI ZT6 Optical Pod External SDK Guide v0.1.0" and the
 * "ZT6 User Manual v1.3" chapter 3.5.
 *
 ****************************************************************************/

#pragma once

#include <QByteArray>
#include <QList>
#include <QtGlobal>

namespace SiYiSdk {

// Command IDs (see the SDK guide for payloads)
enum Cmd : quint8 {
    CmdHeartbeat            = 0x00,
    CmdFirmwareVersion      = 0x01,
    CmdHardwareId           = 0x02,
    CmdAutoFocus            = 0x04,
    CmdManualZoom           = 0x05,
    CmdManualFocus          = 0x06,
    CmdGimbalRotate         = 0x07,
    CmdCenter               = 0x08,
    CmdSystemInfo           = 0x0A,
    CmdFunctionFeedback     = 0x0B,
    CmdPhotoRecord          = 0x0C,
    CmdGimbalAttitude       = 0x0D,
    CmdSetGimbalAngle       = 0x0E,
    CmdAbsoluteZoom         = 0x0F,
    CmdGetImageMode         = 0x10,
    CmdSetImageMode         = 0x11,
    CmdPointTemp            = 0x12,
    CmdBoxTemp              = 0x13,
    CmdGlobalTemp           = 0x14,
    CmdLaserDistance        = 0x15,
    CmdZoomRange            = 0x16,
    CmdCurrentZoom          = 0x18,
    CmdGimbalMode           = 0x19,
    CmdGetPalette           = 0x1A,
    CmdSetPalette           = 0x1B,
    CmdGetCodec             = 0x20,
    CmdSetCodec             = 0x21,
    CmdSetUtcTime           = 0x30,
    CmdGetThermalOutput     = 0x33,
    CmdSetThermalOutput     = 0x34,
    CmdThermalFrameOnce     = 0x35,
    CmdGetIrGain            = 0x37,
    CmdSetIrGain            = 0x38,
    // 0x39/0x3A parameters, 0x3B/0x3C switch (SDK guide + SDK update log; the
    // ZT6 user manual v1.3 swaps them). SiYiSdkCamera also checks the payload
    // length (10 bytes = parameters, 1 byte = switch) to be safe.
    CmdEnvA_Get             = 0x39,
    CmdEnvA_Set             = 0x3A,
    CmdEnvB_Get             = 0x3B,
    CmdEnvB_Set             = 0x3C,
    CmdSingleAxis           = 0x41,
    CmdFormatSd             = 0x48,
    CmdGetFileNaming        = 0x49,
    CmdSetFileNaming        = 0x4A,
    CmdGetHdmiOsd           = 0x4B,
    CmdSetHdmiOsd           = 0x4C,
    CmdGetAiMode            = 0x4D,
    CmdShutterRefresh       = 0x4F,
    CmdReboot               = 0x80,
};

// 0x0C func_type values
enum PhotoFunc : quint8 {
    FuncPhoto               = 0,
    FuncHdrToggle           = 1,
    FuncRecordToggle        = 2,
    FuncMotionLock          = 3,
    FuncMotionFollow        = 4,
    FuncMotionFpv           = 5,
    FuncOutputHdmi          = 6,
    FuncOutputCvbs          = 7,
    FuncOutputOff           = 8,
    FuncPointDown           = 9,
    FuncZoomLinkageToggle   = 10,
};

struct Frame {
    quint8      ctrl = 0;
    quint16     seq  = 0;
    quint8      cmd  = 0;
    QByteArray  data;
};

quint16     crc16(const char* data, int len, quint16 init = 0);
QByteArray  pack(quint8 cmd, const QByteArray& data, quint16 seq = 0, bool needAck = true);

// Streaming parser: append bytes (a datagram or TCP chunk) and take out
// every complete frame with a valid CRC. Garbage and corrupt frames are skipped.
class Parser {
public:
    QList<Frame> feed(const QByteArray& bytes);
    int  crcErrors() const { return _crcErrors; }
    void reset() { _buffer.clear(); }
private:
    QByteArray  _buffer;
    int         _crcErrors = 0;
};

// Little-endian payload helpers
class Writer {
public:
    Writer& u8 (quint8 v);
    Writer& i8 (qint8 v)   { return u8(static_cast<quint8>(v)); }
    Writer& u16(quint16 v);
    Writer& i16(qint16 v)  { return u16(static_cast<quint16>(v)); }
    Writer& u32(quint32 v);
    Writer& i32(qint32 v)  { return u32(static_cast<quint32>(v)); }
    Writer& u64(quint64 v);
    Writer& f32(float v);
    const QByteArray& bytes() const { return _b; }
private:
    QByteArray _b;
};

class Reader {
public:
    explicit Reader(const QByteArray& b) : _b(b) {}
    bool    has(int n) const { return _pos + n <= _b.size(); }
    int     remaining() const { return _b.size() - _pos; }
    quint8  u8();
    qint8   i8()  { return static_cast<qint8>(u8()); }
    quint16 u16();
    qint16  i16() { return static_cast<qint16>(u16()); }
    quint32 u32();
    qint32  i32() { return static_cast<qint32>(u32()); }
private:
    QByteArray _b;      // implicitly shared copy, safe with temporaries
    int _pos = 0;
};

} // namespace SiYiSdk
