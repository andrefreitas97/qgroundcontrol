// End-to-end: SiYiSdkCamera <-> FakeSiYiGimbal over real UDP on localhost.
#include "SiYiSdkCamera.h"
#include "FakeSiYiGimbal.h"
#include "FakeSiYiLegacyCamera.h"
#include "SiYiLegacyLink.h"
#include <QCoreApplication>
#include <QSettings>
#include <QtTest/QTest>

static int failures = 0;
#define EXPECT(cond, what) do { if (!(cond)) { ++failures; qWarning().noquote() << "FAIL" << what; } else qInfo().noquote() << "ok  " << what; } while (0)
#define WAIT(cond) QTest::qWaitFor([&]() { return (cond); }, 4000)

int main(int argc, char** argv)
{
    QCoreApplication app(argc, argv);
    QCoreApplication::setOrganizationName(QStringLiteral("SiYiSdkTest"));     // settings separate from QGC's
    QSettings().remove(QStringLiteral("SiYiSdk"));                            // start from a clean slate
    FakeSiYiGimbal gimbal(QHostAddress::LocalHost);
    if (!gimbal.bound()) { qWarning() << "cannot bind 37260"; return 2; }
    SiYiSdkCamera cam("ZT6", "127.0.0.1");
    cam.setActive(true);
    QStringList notices;
    QObject::connect(&cam, &SiYiSdkCamera::notice, [&](const QString& t, int) { notices << t; });

    EXPECT(WAIT(cam.connected()), "connects (probe answered)");
    EXPECT(WAIT(cam.model() == "ZT6"), "model from hardware ID 83... -> ZT6");
    EXPECT(cam.cameraFirmware() == "v1.0.3" && cam.gimbalFirmware() == "v0.1.6", "firmware versions decoded");
    EXPECT(cam.hasZoom() && cam.hasThermal() && cam.hasGimbal() && cam.hasPhoto(), "ZT6 capabilities");
    EXPECT(WAIT(cam.maxZoom() == 6.0), "zoom range 6.0x");
    EXPECT(WAIT(cam.palette() == 3 && cam.irGain() == 1 && cam.imageMode() == 3), "palette/gain/image mode read");
    EXPECT(WAIT(cam.envParamsValid() && cam.envCorrection() == 1), "env correction learned");
    EXPECT(qFuzzyCompare(cam.envEmissivity(), 95.0) && qFuzzyCompare(cam.envReflectedTemp(), -5.0), "env params decoded incl. negative temp");
    EXPECT(WAIT(cam.recordCodec().value("width").toInt() == 3840 && cam.mainCodec().value("height").toInt() == 1080), "codecs read");
    EXPECT(WAIT(cam.attitudeValid() && qAbs(cam.yaw() - 12.3) < 0.01 && qAbs(cam.pitch() + 15) < 0.01), "attitude polled");
    EXPECT(WAIT(gimbal.timeSyncs == 1), "UTC time synced once on connect");

    cam.setPalette(7);            EXPECT(WAIT(cam.palette() == 7 && gimbal.palette == 7), "set palette");
    cam.setIrGain(0);             EXPECT(WAIT(cam.irGain() == 0), "set IR gain");
    cam.setImageMode(7);          EXPECT(WAIT(cam.imageMode() == 7), "set image mode");
    cam.setZoom(4.5);             EXPECT(WAIT(qFuzzyCompare(cam.zoom(), 4.5)), "absolute zoom 4.5x");
    cam.zoomIn();                 EXPECT(WAIT(qFuzzyCompare(cam.zoom(), 5.0)), "manual zoom ack updates zoom");
    cam.startRecording();         EXPECT(WAIT(cam.recording() && gimbal.recording), "start recording");
    cam.startRecording();         QTest::qWait(600); EXPECT(gimbal.recording, "second start does not toggle off");
    QTest::qWait(1200);           EXPECT(cam.recordingSeconds() >= 1, "recording timer runs");
    cam.stopRecording();          EXPECT(WAIT(!cam.recording() && !gimbal.recording), "stop recording");
    cam.takePhoto();              EXPECT(WAIT(notices.contains("Photo taken")), "photo feedback via 0x0B");
    cam.setMotionMode(SiYiSdkCamera::MotionLock); EXPECT(WAIT(cam.motionMode() == 0), "motion mode lock");
    cam.toggleZoomLinkage();      EXPECT(WAIT(cam.zoomLinkage() == 1), "zoom linkage toggled");
    // The camera forgets zoom sync when it restarts: QGC puts the user's choice back
    gimbal.offline = true;        EXPECT(QTest::qWaitFor([&]() { return !cam.connected(); }, 6000), "camera offline (restarting)");
    gimbal.linkage = 0;           // came back with zoom sync off
    gimbal.offline = false;       EXPECT(WAIT(cam.connected()), "camera back");
    EXPECT(WAIT(cam.zoomLinkage() == 1 && gimbal.linkage == 1), "zoom sync restored after restart");
    QTest::qWait(1500);           EXPECT(gimbal.linkage == 1, "zoom sync restored only once (no toggling back and forth)");
    cam.setEnvParams(25, 90, 50, -10, 20); EXPECT(WAIT(qFuzzyCompare(cam.envAirTemp(), -10.0) && qFuzzyCompare(cam.envEmissivity(), 90.0)), "set env params (negative air temp)");
    cam.setEnvCorrection(false);  EXPECT(WAIT(cam.envCorrection() == 0), "env correction off via learned ID");
    cam.measureGlobal(SiYiSdkCamera::TempContinuous);
    EXPECT(WAIT(cam.globalTempValid() && cam.globalTempMin() < -3.4 && cam.globalTempMax() > 42), "continuous global temp, negative min");
    cam.measurePoint(320, 256, SiYiSdkCamera::TempOnce);
    EXPECT(WAIT(cam.pointTempValid() && qFuzzyCompare(cam.pointTemp(), 31.72) && cam.pointX() == 320), "point temp once");
    cam.measureBox(100, 300, 50, 200, SiYiSdkCamera::TempContinuous);
    EXPECT(WAIT(cam.boxTempValid() && cam.box() == QRect(QPoint(50, 200), QPoint(100, 300)) && qFuzzyCompare(cam.boxTempMax(), 51.2)), "box temp normalised + continuous");
    cam.stopAllMeasurements();    EXPECT(WAIT(gimbal.globalMode == 0 && gimbal.boxMode == 0), "stop all measurements");
    cam.refreshShutter();         EXPECT(WAIT(gimbal.shutters == 1), "shutter refresh");
    cam.setGimbalAngle(30, -45);  EXPECT(WAIT(qAbs(cam.pitch() + 45) < 0.01), "set gimbal angle");
    cam.setCodec(SiYiSdkCamera::StreamMain, 2, 1280, 720, 3000); EXPECT(WAIT(notices.join("|").contains("Stream settings saved")), "set codec ack");
    cam.formatSdCard();           EXPECT(WAIT(gimbal.formats == 1 && notices.join("|").contains("formatted")), "format SD");
    EXPECT(WAIT(!cam.restartPending() && cam.mainCodec().value("height").toInt() == 720), "codec applied at once: nothing pending");
    // Like the real ZT6: recording resolution is stored and only applied after a restart
    gimbal.codecNeedsRestart = true;
    cam.setCodec(SiYiSdkCamera::StreamRecord, 2, 2560, 1440, 15000);
    QTest::qWait(400);
    EXPECT(cam.restartPending() && cam.pendingRecordCodec().value("height").toInt() == 1440
           && cam.recordCodec().value("height").toInt() == 2160, "2K pending until restart");
    cam.reboot(true, false);      EXPECT(WAIT(gimbal.reboots == 1 && notices.join("|").contains("restarting camera")), "reboot acknowledged");
    EXPECT(cam.rebootSupport() == 1, "restart marked supported");
    cam.refreshAll();             EXPECT(WAIT(!cam.restartPending() && cam.recordCodec().value("height").toInt() == 1440), "2K applied after restart, pending cleared");
    gimbal.codecNeedsRestart = false;
    gimbal.ignoreReboot = true;
    cam.reboot(false, true);      EXPECT(WAIT(notices.join("|").contains("did not answer the restart command")), "no reply to restart is reported");
    EXPECT(cam.rebootSupport() == 0, "restart marked unsupported");
    gimbal.ignoreReboot = false;
    // A camera that restarts at once without answering is restarting, not "unsupported"
    gimbal.rebootSilently = true;
    notices.clear();
    cam.reboot(true, false);      EXPECT(WAIT(notices.contains("ZT6: restarting")), "silent restart recognised");
    EXPECT(cam.rebootSupport() == 1 && !notices.join("|").contains("did not answer"), "silent restart does not hide the restart buttons");
    EXPECT(QTest::qWaitFor([&]() { return cam.connected() && !gimbal.offline; }, 10000), "camera back after silent restart");
    gimbal.rebootSilently = false;
    // Sync clock button: the result is shown
    cam.syncTime(true);           EXPECT(WAIT(notices.join("|").contains("clock synced")), "manual clock sync confirmed");
    gimbal.timeReply = 0;
    cam.syncTime(true);           EXPECT(WAIT(notices.join("|").contains("camera rejected the time")), "rejected clock sync reported");
    gimbal.timeReply = -1;
    cam.syncTime(true);           EXPECT(WAIT(notices.join("|").contains("did not answer the clock sync")), "unanswered clock sync reported");
    gimbal.timeReply = 1;
    { const int before = notices.size(); cam.syncTime(); QTest::qWait(3000);
      EXPECT(notices.size() == before, "automatic clock sync stays silent"); }

    // Implausible zoom replies are ignored (a ZT6 cannot exceed 6x)
    {
        const double before = cam.zoom();
        cam.injectDatagram(SiYiSdk::pack(0x18, QByteArray::fromHex("1502"), 0, false));   // "21.2x" as int/tenth
        cam.injectDatagram(SiYiSdk::pack(0x05, QByteArray::fromHex("d400"), 0, false));   // "21.2x" as uint16 x10
        cam.injectDatagram(SiYiSdk::pack(0x18, QByteArray::fromHex("0000"), 0, false));   // 0x
        cam.injectDatagram(SiYiSdk::pack(0x18, QByteArray::fromHex("01b2"), 0, false));   // ZT6 while zooming (seen on hardware)
        cam.injectDatagram(SiYiSdk::pack(0x18, QByteArray::fromHex("0119"), 0, false));   // would read 3.5x
        EXPECT(qFuzzyCompare(cam.zoom(), before), "implausible zoom replies ignored");
        cam.injectDatagram(SiYiSdk::pack(0x18, QByteArray::fromHex("0303"), 0, false));   // 3.3x
        EXPECT(qFuzzyCompare(cam.zoom(), 3.3), "valid zoom reply accepted");
        cam.injectDatagram(SiYiSdk::pack(0x16, QByteArray::fromHex("1e00"), 0, false));   // max "30x" on a ZT6
        EXPECT(qFuzzyCompare(cam.maxZoom(), 6.0), "implausible max zoom ignored");
    }

    // Link loss: point the camera elsewhere -> disconnects and resets state
    cam.setIp("127.0.0.2");
    EXPECT(!cam.connected() && cam.palette() == -1, "IP change resets state");
    cam.setIp("127.0.0.1");
    EXPECT(WAIT(cam.connected()), "reconnects");

    // ---- A8 mini in the same gimbal slot ----
    FakeSiYiGimbal a8(QHostAddress("127.0.0.3"), 37260, "730000000001", 0x72);
    SiYiSdkCamera gim("Gimbal", "127.0.0.3");
    gim.setExpectedModel("ZT6");                // wrong guess: identification must win
    gim.setActive(true);
    EXPECT(WAIT(gim.connected() && gim.model() == "A8 mini" && gim.family() == "A8"), "A8 identified from firmware type 0x72");
    EXPECT(!gim.hasThermal() && gim.hasZoom() && gim.hasGimbal() && gim.hasPhoto() && gim.hasVideoOutput() && !gim.hasSubStream(), "A8 capabilities");
    EXPECT(gim.yawLimit() == 135.0, "A8 yaw limit 135");
    EXPECT(WAIT(gim.recordCodec().value("height").toInt() == 2160 && !gim.zoomAvailable()), "A8: no zoom while recording in 4K");
    gim.setCodec(SiYiSdkCamera::StreamRecord, 2, 1920, 1080, 15000);
    EXPECT(WAIT(gim.zoomAvailable() && qFuzzyCompare(gim.maxZoom(), 5.5)), "A8 1080p: zoom back, max 5.5x");
    EXPECT(WAIT(gim.hdmiOsd() == 1 && gim.photoNaming() == 1 && gim.videoNaming() == 2), "HDMI OSD + file naming read");
    gim.setHdmiOsd(false);        EXPECT(WAIT(gim.hdmiOsd() == 0 && a8.hdmiOsd == 0), "HDMI OSD off");
    gim.setFileNaming(0, SiYiSdkCamera::NamingTimestamp); EXPECT(WAIT(gim.photoNaming() == 2), "photo naming -> timestamp");
    gim.setGimbalAngle(200, -30); EXPECT(WAIT(qAbs(a8.yaw - 135) < 0.01 && qAbs(gim.pitch() + 30) < 0.01), "A8 yaw clamped to 135");
    EXPECT(gim.palette() == -1 && gim.imageMode() == -1, "no thermal state on A8");

    // Expected model is only a fallback while nothing has answered
    SiYiSdkCamera ghost("Gimbal", "127.0.0.9");
    ghost.setExpectedModel("A8");
    EXPECT(ghost.model() == "A8" && !ghost.hasThermal() && ghost.hasZoom(), "unanswered A8 slot uses the expected model");
    ghost.setExpectedModel("ZT6");
    EXPECT(ghost.hasThermal(), "unanswered ZT6 slot uses the expected model");

    // ---- Legacy protocol (R1M: TCP 37256, no UDP SDK) ----
    EXPECT(SiYiLegacy::crc32(QByteArray("123456789")) == 0x89A1897Fu, "legacy CRC32 (poly 04C11DB7, init 0, no xor)");
    {
        SiYiLegacy::Parser lp;
        const QByteArray two = SiYiLegacy::pack(0x81, QByteArray::fromHex("0101"), 7) + SiYiLegacy::pack(0x94, QByteArray::fromHex("03020071"), 8);
        const auto first = lp.feed(two.left(10));
        const auto rest  = lp.feed(two.mid(10));
        const auto junk  = lp.feed(QByteArray::fromHex("00ff55") + SiYiLegacy::pack(0x80, QByteArray(1, char(1)), 9));   // junk before a frame is skipped
        EXPECT(first.isEmpty() && rest.size() == 2 && rest[0].cmd == 0x81 && rest[1].data == QByteArray::fromHex("03020071")
               && junk.size() == 1 && junk[0].cmd == 0x80, "legacy parser: split frame, two frames, junk");
        // Byte layout of the previous client's packMessage(): STX BE, len LE32, seq LE16, cmd, CRCs LE32
        const QByteArray hb = SiYiLegacy::pack(0x80, QByteArray(), 0x1234);
        EXPECT(hb.size() == 20 && hb.left(4) == QByteArray::fromHex("5566aabb") && hb.mid(5, 4) == QByteArray::fromHex("00000000")
               && hb.mid(9, 2) == QByteArray::fromHex("3412") && quint8(hb[11]) == 0x80, "legacy frame layout");
    }
    FakeSiYiLegacyCamera r1m(QHostAddress("127.0.0.5"));
    EXPECT(r1m.listening(), "fake R1M listening on TCP 37256");
    SiYiSdkCamera fpv("FPV", "127.0.0.5");
    fpv.setExpectedModel("R1M");
    fpv.setLegacyFallback(true);
    QStringList fpvNotices;
    QObject::connect(&fpv, &SiYiSdkCamera::notice, [&](const QString& t, int) { fpvNotices << t; });
    EXPECT(QTest::qWaitFor([&]() { return fpv.connected(); }, 12000), "R1M found on the legacy protocol");
    EXPECT(fpv.legacyProtocol() && WAIT(fpv.model() == "R1M" && fpv.cameraFirmware() == "v0.2.3"), "R1M identified (type 0x71)");
    EXPECT(!fpv.hasPhoto() && !fpv.hasZoom() && !fpv.hasGimbal(), "R1M capabilities: recording only");
    EXPECT(WAIT(fpv.recordCodec().value("height").toInt() == 1080 && fpv.mainCodec().value("height").toInt() == 720), "R1M resolutions read");
    fpv.toggleRecording();        EXPECT(WAIT(r1m.recording && fpv.recording()), "R1M recording started");
    QTest::qWait(3000);           EXPECT(fpv.connected() && fpv.recording(), "legacy link stays up (heartbeat)");
    fpv.toggleRecording();        EXPECT(WAIT(!r1m.recording && !fpv.recording()), "R1M recording stopped");
    fpv.takePhoto(); fpv.setCodec(0, 2, 1280, 720, 8000);   // SDK-only commands are dropped, nothing breaks
    fpv.reboot(true, false);
    QTest::qWait(3000);
    EXPECT(fpv.connected() && r1m.records == 2 && !fpv.restartPending() && fpv.rebootSupport() == -1, "SDK commands not sent over the legacy link");

    qInfo() << (failures ? "FAILURES:" : "ALL PASSED") << failures;
    return failures ? 1 : 0;
}
