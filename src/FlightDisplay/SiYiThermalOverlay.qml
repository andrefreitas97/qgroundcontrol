/****************************************************************************
 *
 * Thermal temperature overlay for a SIYI ZT6 (SDK commands 0x12/0x13/0x14).
 *
 * Coordinate mapping (camera <-> screen) lives in _toScreen()/_toCamera().
 * Assumptions (verify on hardware, see SIYI_SDK_NOTES.md):
 *   - temperature coordinates are thermal sensor pixels (640 x 512);
 *   - thermal-only image (modes 7/8): the 5:4 image is pillar-boxed in the
 *     16:9 stream (as the previous overlay assumed);
 *   - split image (modes 0/1): the thermal image fills the right half of the
 *     frame (as the previous overlay's touch area assumed; the SDK guide says
 *     split-image coordinates are per half).
 *
 ****************************************************************************/

import QtQuick 2.12

import QGroundControl 1.0
import QGroundControl.ScreenTools 1.0
import QGroundControl.Controls 1.0

import SiYi.Object 1.0

Item {
    id: root

    property var    camera:             null
    property string tool:               ""      // "", "global", "point", "box"
    property real   videoAspectRatio:   16 / 9
    property real   topReserve:         0       // keep the readout card below the status pill / toast

    readonly property real  _unit:      ScreenTools.defaultFontPixelHeight
    readonly property bool  _ok:        camera !== null && camera !== undefined && camera.connected
    readonly property int   _mode:      _ok ? camera.imageMode : -1
    readonly property bool  _fullThermal:  _mode === 7 || _mode === 8
    readonly property bool  _splitThermal: _mode === 0 || _mode === 1
    readonly property bool  thermalVisible: _fullThermal || _splitThermal
    readonly property int   _sensorW:   640
    readonly property int   _sensorH:   512
    readonly property color _hot:       "#ff453a"
    readonly property color _cold:      "#40a8ff"
    readonly property color _pointCol:  "#30d158"

    // ---- Where the video is drawn (mirrors QGC's videoFit setting) -------------
    readonly property int  _fit: QGroundControl.settingsManager ? QGroundControl.settingsManager.videoSettings.videoFit.rawValue : 0
    readonly property real _ar:  videoAspectRatio > 0 ? videoAspectRatio : 16 / 9
    readonly property rect videoRect: {
        var w = width, h = height
        if (_fit === 1) { h = height; w = height * _ar }                       // fit height
        else if (_fit === 2) { w = width; h = height }                         // fill (stretch)
        else if (_fit === 3) { if (width / height > _ar) { h = height; w = height * _ar } else { w = width; h = width / _ar } } // no crop
        else { w = width; h = width / _ar }                                    // fit width (default)
        return Qt.rect((width - w) / 2, (height - h) / 2, w, h)
    }
    // ---- Thermal image area on screen --------------------------------------------
    readonly property rect thermalRect: {
        var v = videoRect
        if (_fullThermal) {
            var tw = v.height * _sensorW / _sensorH
            return Qt.rect(v.x + (v.width - tw) / 2, v.y, tw, v.height)
        }
        if (_splitThermal) {
            return Qt.rect(v.x + v.width / 2, v.y, v.width / 2, v.height)
        }
        return Qt.rect(0, 0, 0, 0)
    }

    function _toScreen(cx, cy) {
        return Qt.point(thermalRect.x + cx / _sensorW * thermalRect.width,
                        thermalRect.y + cy / _sensorH * thermalRect.height)
    }
    function _toCamera(sx, sy) {
        var x = Math.round((sx - thermalRect.x) / thermalRect.width * _sensorW)
        var y = Math.round((sy - thermalRect.y) / thermalRect.height * _sensorH)
        return Qt.point(Math.max(0, Math.min(_sensorW - 1, x)), Math.max(0, Math.min(_sensorH - 1, y)))
    }
    function _fmt(t) { return t.toFixed(1) + "°C" }

    // ---- Tool switching drives the camera ------------------------------------------
    onToolChanged:  _applyTool()
    on_OkChanged:   if (_ok) _applyTool()
    function _applyTool() {
        if (!_ok) return
        camera.stopAllMeasurements()
        if (tool === "global") camera.measureGlobal(SiYiSdkCamera.TempContinuous)
    }
    Component.onDestruction: if (_ok) camera.stopAllMeasurements()

    // ---- Interaction ----------------------------------------------------------------
    MouseArea {
        id:         input
        x:          thermalRect.x
        y:          thermalRect.y
        width:      thermalRect.width
        height:     thermalRect.height
        enabled:    root._ok && root.thermalVisible && (root.tool === "point" || root.tool === "box")
        visible:    enabled
        property point start
        property bool  dragging: false

        onPressed: { start = Qt.point(mouse.x, mouse.y); dragging = root.tool === "box" }
        onPositionChanged: if (dragging) rubber.update(start, Qt.point(mouse.x, mouse.y))
        onReleased: {
            var ox = thermalRect.x, oy = thermalRect.y
            if (root.tool === "point") {
                var c = root._toCamera(ox + mouse.x, oy + mouse.y)
                camera.measurePoint(c.x, c.y, SiYiSdkCamera.TempContinuous)
            } else if (dragging) {
                dragging = false
                rubber.visible = false
                if (Math.abs(mouse.x - start.x) < _unit && Math.abs(mouse.y - start.y) < _unit) return
                var a = root._toCamera(ox + start.x, oy + start.y)
                var b = root._toCamera(ox + mouse.x, oy + mouse.y)
                camera.measureBox(a.x, a.y, b.x, b.y, SiYiSdkCamera.TempContinuous)
            }
        }
        Rectangle {
            id: rubber
            visible: false
            color: Qt.rgba(1, 1, 1, 0.08)
            border.color: "white"; border.width: 1
            function update(p1, p2) {
                x = Math.min(p1.x, p2.x); y = Math.min(p1.y, p2.y)
                width = Math.abs(p2.x - p1.x); height = Math.abs(p2.y - p1.y)
                visible = true
            }
        }
    }

    // Outline of the area that accepts taps while a tool is active
    Rectangle {
        x: thermalRect.x; y: thermalRect.y; width: thermalRect.width; height: thermalRect.height
        visible:        input.enabled
        color:          "transparent"
        border.color:   Qt.rgba(1, 1, 1, 0.35)
        border.width:   1
    }

    // ---- Markers ----------------------------------------------------------------------
    SiYiTempMarker {
        visible:    root._ok && root.thermalVisible && root.tool === "global" && camera.globalTempValid
        position:   visible ? root._toScreen(camera.globalMaxX, camera.globalMaxY) : Qt.point(0, 0)
        color:      root._hot
        label:      visible ? "▲ " + root._fmt(camera.globalTempMax) : ""
    }
    SiYiTempMarker {
        visible:    root._ok && root.thermalVisible && root.tool === "global" && camera.globalTempValid
        position:   visible ? root._toScreen(camera.globalMinX, camera.globalMinY) : Qt.point(0, 0)
        color:      root._cold
        label:      visible ? "▼ " + root._fmt(camera.globalTempMin) : ""
    }
    SiYiTempMarker {
        visible:    root._ok && root.thermalVisible && root.tool === "point" && camera.pointTempValid
        position:   visible ? root._toScreen(camera.pointX, camera.pointY) : Qt.point(0, 0)
        color:      root._pointCol
        crosshair:  true
        label:      visible ? root._fmt(camera.pointTemp) : ""
    }
    Rectangle {
        id:         boxOutline
        readonly property bool show: root._ok && root.thermalVisible && root.tool === "box" && camera.boxTempValid
        readonly property point p1: show ? root._toScreen(camera.box.x, camera.box.y) : Qt.point(0, 0)
        readonly property point p2: show ? root._toScreen(camera.box.x + camera.box.width, camera.box.y + camera.box.height) : Qt.point(0, 0)
        visible:    show
        x: p1.x; y: p1.y; width: p2.x - p1.x; height: p2.y - p1.y
        color:      "transparent"
        border.color: "white"; border.width: 2
    }
    SiYiTempMarker {
        visible:    boxOutline.show
        position:   visible ? root._toScreen(camera.boxMaxX, camera.boxMaxY) : Qt.point(0, 0)
        color:      root._hot
        label:      visible ? "▲ " + root._fmt(camera.boxTempMax) : ""
    }
    SiYiTempMarker {
        visible:    boxOutline.show
        position:   visible ? root._toScreen(camera.boxMinX, camera.boxMinY) : Qt.point(0, 0)
        color:      root._cold
        label:      visible ? "▼ " + root._fmt(camera.boxTempMin) : ""
    }

    // ---- Readout card (always legible, independent of marker placement) ----------------
    Rectangle {
        id:         card
        visible:    root._ok && root.tool !== "" && cardText.text !== ""
        x:          Math.max(_unit * 0.5, (root.thermalVisible ? thermalRect.x : videoRect.x) + _unit * 0.5)
        y:          Math.max(root.topReserve, (root.thermalVisible ? thermalRect.y : videoRect.y) + _unit * 0.5)
        width:      cardText.width + _unit
        height:     cardText.height + _unit * 0.6
        radius:     _unit * 0.4
        color:      Qt.rgba(0.05, 0.06, 0.07, 0.7)
        QGCLabel {
            id: cardText
            anchors.centerIn: parent
            color: "white"
            font.family: ScreenTools.fixedFontFamily
            textFormat: Text.StyledText
            text: {
                if (!root._ok) return ""
                if (!root.thermalVisible) return qsTr("Switch to a thermal image mode to measure")
                if (root.tool === "global" && camera.globalTempValid)
                    return "<font color='" + root._hot + "'>▲ " + root._fmt(camera.globalTempMax) + "</font>   <font color='" + root._cold + "'>▼ " + root._fmt(camera.globalTempMin) + "</font>"
                if (root.tool === "point" && camera.pointTempValid)
                    return "<font color='" + root._pointCol + "'>⊕ " + root._fmt(camera.pointTemp) + "</font>"
                if (root.tool === "box" && camera.boxTempValid)
                    return "<font color='" + root._hot + "'>▲ " + root._fmt(camera.boxTempMax) + "</font>   <font color='" + root._cold + "'>▼ " + root._fmt(camera.boxTempMin) + "</font>"
                return ""
            }
        }
    }
}
