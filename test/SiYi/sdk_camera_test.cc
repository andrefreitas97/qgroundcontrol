// End-to-end: SiYiSdkCamera <-> FakeSiYiGimbal over real UDP on localhost.
#include "SiYiSdkCamera.h"
#include "FakeSiYiGimbal.h"
#include <QCoreApplication>
#include <QtTest/QTest>

static int failures = 0;
#define EXPECT(cond, what) do { if (!(cond)) { ++failures; qWarning().noquote() << "FAIL" << what; } else qInfo().noquote() << "ok  " << what; } while (0)
#define WAIT(cond) QTest::qWaitFor([&]() { return (cond); }, 4000)

int main(int argc, char** argv)
{
    QCoreApplication app(argc, argv);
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
    cam.reboot(true, false);      EXPECT(WAIT(gimbal.reboots == 1), "reboot");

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

    qInfo() << (failures ? "FAILURES:" : "ALL PASSED") << failures;
    return failures ? 1 : 0;
}
