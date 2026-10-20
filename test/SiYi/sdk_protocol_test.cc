// Checks SiYiSdk::pack() and Parser against every example frame in the
// "SIYI ZT6 Optical Pod External SDK Guide v0.1.0", chapter 4.
#include "SiYiSdkProtocol.h"
#include <QCoreApplication>
#include <QDebug>
using namespace SiYiSdk;

static int failures = 0;
static void check(const char* name, quint8 cmd, const QByteArray& payload, const char* expectedHex)
{
    const QByteArray expected = QByteArray::fromHex(QByteArray(expectedHex).replace(' ', ""));
    const QByteArray got = pack(cmd, payload);
    if (got != expected) {
        ++failures;
        qWarning().noquote() << "FAIL" << name << "\n  got " << got.toHex(' ') << "\n  want" << expected.toHex(' ');
        return;
    }
    Parser p;
    const auto frames = p.feed(QByteArray("\x01\x02garbage", 9) + expected.left(5));
    const auto frames2 = p.feed(expected.mid(5) + QByteArray::fromHex("5566"));
    if (!frames.isEmpty() || frames2.size() != 1 || frames2[0].cmd != cmd || frames2[0].data != payload) {
        ++failures;
        qWarning() << "FAIL parse" << name;
        return;
    }
    qInfo().noquote() << "ok  " << name;
}

int main(int argc, char** argv)
{
    QCoreApplication app(argc, argv);
    auto b = [](std::initializer_list<int> v){ QByteArray a; for (int x : v) a.append(char(x)); return a; };
    check("TCP heartbeat",          0x00, {},                          "55 66 01 00 00 00 00 00 45 D4");
    check("Firmware version",       0x01, {},                          "55 66 01 00 00 00 00 01 64 C4");
    check("Hardware ID",            0x02, {},                          "55 66 01 00 00 00 00 02 07 F4");
    check("Zoom in",                0x05, b({0x01}),                   "55 66 01 01 00 00 00 05 01 8D 64");
    check("Zoom stop",              0x05, b({0x00}),                   "55 66 01 01 00 00 00 05 00 AC 74");
    check("Zoom out",               0x05, Writer().i8(-1).bytes(),     "55 66 01 01 00 00 00 05 FF 5C 6A");
    check("Rotate yaw 20",          0x07, b({0x14,0x00}),              "55 66 01 02 00 00 00 07 14 00 46 EB");
    check("Rotate stop",            0x07, b({0x00,0x00}),              "55 66 01 02 00 00 00 07 00 00 F1 24");
    check("Center",                 0x08, b({1}),                      "55 66 01 01 00 00 00 08 01 D1 12");
    check("Center+down",            0x08, b({2}),                      "55 66 01 01 00 00 00 08 02 B2 22");
    check("Center only",            0x08, b({3}),                      "55 66 01 01 00 00 00 08 03 93 32");
    check("Down only",              0x08, b({4}),                      "55 66 01 01 00 00 00 08 04 74 42");
    check("System info",            0x0A, {},                          "55 66 01 00 00 00 00 0A 0F 75");
    check("Photo",                  0x0C, b({0}),                      "55 66 01 01 00 00 00 0C 00 34 CE");
    check("Record",                 0x0C, b({2}),                      "55 66 01 01 00 00 00 0C 02 76 EE");
    check("Lock mode",              0x0C, b({3}),                      "55 66 01 01 00 00 00 0C 03 57 FE");
    check("Follow mode",            0x0C, b({4}),                      "55 66 01 01 00 00 00 0C 04 B0 8E");
    check("FPV mode",               0x0C, b({5}),                      "55 66 01 01 00 00 00 0C 05 91 9E");
    check("Zoom linkage",           0x0C, b({10}),                     "55 66 01 01 00 00 00 0C 0A 7E 6F");
    check("Attitude",               0x0D, {},                          "55 66 01 00 00 00 00 0D E8 05");
    check("Angle 0,-90",            0x0E, Writer().i16(0).i16(-900).bytes(), "55 66 01 04 00 00 00 0E 00 00 7C FC 4F A4");
    check("Angle 30,20",            0x0E, Writer().i16(300).i16(200).bytes(), "55 66 01 04 00 00 00 0E 2C 01 C8 00 59 17");
    check("Abs zoom 1.0",           0x0F, b({1,0}),                    "55 66 01 02 00 00 00 0F 01 00 61 BE");
    check("Abs zoom 7.5",           0x0F, b({7,5}),                    "55 66 01 02 00 00 00 0F 07 05 62 44");
    check("Image mode",             0x10, {},                          "55 66 01 00 00 00 00 10 74 C6");
    check("Point temp 960,540",     0x12, Writer().u16(960).u16(540).u8(1).bytes(), "55 66 01 05 00 00 00 12 C0 03 1C 02 01 AC D7");
    check("Box temp",               0x13, Writer().u16(200).u16(200).u16(400).u16(400).u8(1).bytes(), "55 66 01 09 00 00 00 13 C8 00 C8 00 90 01 90 01 01 7C 03");
    check("Zoom range",             0x16, {},                          "55 66 01 00 00 00 00 16 B2 A6");
    check("Current zoom",           0x18, {},                          "55 66 01 00 00 00 00 18 7C 47");
    check("Gimbal mode",            0x19, {},                          "55 66 01 00 00 00 00 19 5D 57");
    check("Palette get",            0x1A, {},                          "55 66 01 00 00 00 00 1A 3E 67");
    check("Palette white hot",      0x1B, b({0}),                      "55 66 01 01 00 00 00 1B 00 D0 54");
    check("Palette 2",              0x1B, b({2}),                      "55 66 01 01 00 00 00 1B 02 92 74");
    check("Codec get main",         0x20, b({1}),                      "55 66 01 01 00 00 00 20 01 9E 9D");
    check("Codec set 1080 H265",    0x21, Writer().u8(1).u8(2).u16(1920).u16(1080).u16(0).u8(0).bytes(), "55 66 01 09 00 00 00 21 01 02 80 07 38 04 00 00 00 59 94");
    // The guide prints CRC "2D 62" for this frame, but no stream_type value gives that CRC
    // while the same algorithm matches all 41 other examples: the guide's example is wrong.
    check("Codec set 720 H265 (guide CRC typo)", 0x21, Writer().u8(2).u8(2).u16(1280).u16(720).u16(0).u8(0).bytes(), "55 66 01 09 00 00 00 21 02 02 00 05 D0 02 00 00 00 1C 87");
    // ZT6 user manual v1.3, chapter 3.5 examples
    check("HDMI output",            0x0C, b({6}),                      "55 66 01 01 00 00 00 0c 06 f2 ae");
    check("CVBS output",            0x0C, b({7}),                      "55 66 01 01 00 00 00 0c 07 d3 be");
    check("Output off",             0x0C, b({8}),                      "55 66 01 01 00 00 00 0c 08 3c 4f");
    check("Codec get record",       0x20, b({0}),                      "55 66 01 01 00 00 00 20 00 BF 8D");
    check("Main 720p 1500k",        0x21, Writer().u8(1).u8(2).u16(1280).u16(720).u16(1500).u8(0).bytes(),  "55 66 01 09 00 00 00 21 01 02 00 05 d0 02 dc 05 00 58 45");
    check("Main 1080p 2000k",       0x21, Writer().u8(1).u8(2).u16(1920).u16(1080).u16(2000).u8(0).bytes(), "55 66 01 09 00 00 00 21 01 02 80 07 38 04 d0 07 00 5a 68");
    check("Record 2K 15M",          0x21, Writer().u8(0).u8(2).u16(2560).u16(1440).u16(15000).u8(0).bytes(), "55 66 01 09 00 00 00 21 00 02 00 0a a0 05 98 3a 00 15 f3");
    check("Record 4K 15M",          0x21, Writer().u8(0).u8(2).u16(3840).u16(2160).u16(15000).u8(0).bytes(), "55 66 01 09 00 00 00 21 00 02 00 0f 70 08 98 3a 00 70 be");
    check("Image mode set 1",       0x11, b({1}),                      "55 66 01 01 00 00 00 11 01 3a ab");
    check("UTC time",               0x30, Writer().u64(1774517009203000ULL).bytes(), "55 66 01 08 00 00 00 30 38 3F FB EF E9 4D 06 00 D5 67");
    check("IR gain get",            0x37, {},                          "55 66 01 00 00 00 00 37 F1 92");
    check("IR gain low",            0x38, b({0}),                      "55 66 01 01 00 00 00 38 00 65 07");
    check("IR gain high",           0x38, b({1}),                      "55 66 01 01 00 00 00 38 01 44 17");
    check("Format SD",              0x48, {},                          "55 66 01 00 00 00 00 48 89 1D");
    check("AI mode",                0x4D, {},                          "55 66 01 00 00 00 00 4D 2C 4D");

    // Corrupt CRC must be rejected, then a good frame still parsed
    Parser p;
    QByteArray bad = pack(0x0A, {}); bad[bad.size()-1] = char(bad.at(bad.size()-1) ^ 0xFF);
    auto fr = p.feed(bad + pack(0x0D, {}));
    if (fr.size() != 1 || fr[0].cmd != 0x0D || p.crcErrors() != 1) { ++failures; qWarning() << "FAIL corrupt-frame recovery"; }
    else qInfo() << "ok   corrupt-frame recovery";

    qInfo() << (failures ? "FAILURES:" : "ALL PASSED") << failures;
    return failures ? 1 : 0;
}
