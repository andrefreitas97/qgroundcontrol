/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick              2.3
import QtQuick.Controls     1.2
import QtQuick.Dialogs      1.2
import QtQuick.Layouts      1.2
import Qt.labs.settings     1.0

import QGroundControl               1.0
import QGroundControl.Palette       1.0
import QGroundControl.Controls      1.0
import QGroundControl.Controllers   1.0
import QGroundControl.ScreenTools   1.0

// Log Download, in the app's style: a teal section with the drone's name and the actions
// (Download latest, Download selected, Refresh / Cancel, Erase all), then the logs in dark rows
// with a tick box each and, while downloading, a progress bar with speed and time left. Downloads
// and erasing are locked while armed. Erase all asks to confirm by holding a button.
// Tapping the ID, DATE or SIZE title sorts the list by it (again to flip the order); the choice is remembered.
AnalyzePage {
    id:                 logDownloadPage
    pageComponent:      pageComponent

    property real _margin:          ScreenTools.defaultFontPixelWidth

    readonly property color _lime:      "#c2e76b"
    readonly property color _teal:      "#003b4a"
    readonly property color _green:     "#40c463"
    readonly property color _orange:    "#ff9f43"
    readonly property color _red:       "#ff6b5e"
    readonly property color _dim:       "#9aa0a6"
    readonly property color _box:       qgcPal.windowShade

    property var  _vehicle:     QGroundControl.multiVehicleManager.activeVehicle
    property bool _armed:       !!_vehicle && _vehicle.armed
    property bool _busy:        logController.requestingList || logController.downloadingLogs
    property bool _canAct:      !!_vehicle && !_vehicle.isOfflineEditingVehicle && !_armed && !_busy

    QGCPalette { id: palette; colorGroupEnabled: enabled }

    // List order: "id" (ArduPilot's numbering, same as age), "date" or "size"; newest / largest first by default
    Settings {
        id:         sortSettings
        category:   "LogDownloadSort"
        property string key:    "id"
        property bool   desc:   true
    }

    function _setSort(key) {
        if (sortSettings.key === key) {
            sortSettings.desc = !sortSettings.desc
        } else {
            sortSettings.key  = key
            sortSettings.desc = true
        }
    }

    // Positions in the controller's list, in the chosen order. Logs not listed yet go last;
    // logs with no real date (recorded without GPS time) count as the oldest when sorting by date.
    function _sortedOrder() {
        var n = logController.model.count
        var key = sortSettings.key
        var order = [], value = []
        for (var i = 0; i < n; i++) {
            var e = logController.model.get(i)
            var v = -1
            if (e && e.received) {
                if (key === "size") {
                    v = e.size
                } else if (key === "date") {
                    var t = e.time
                    v = (t && t.getUTCFullYear() >= 2010) ? t.getTime() : 0
                } else {
                    v = i
                }
            }
            order.push(i)
            value.push(v)
        }
        var desc = sortSettings.desc
        order.sort(function(a, b) {
            if ((value[a] < 0) !== (value[b] < 0)) {
                return value[a] < 0 ? 1 : -1
            }
            var d = value[a] - value[b]
            if (d === 0) {
                d = a - b
            }
            return desc ? -d : d
        })
        return order
    }

    function _vehicleName() {
        if (!_vehicle) {
            return qsTr("no vehicle")
        }
        var name = _vehicle.droneModelName !== "" ? _vehicle.droneModelName : qsTr("Vehicle")
        return name + " #" + (_vehicle.droneUnit > 0 ? ("00" + _vehicle.droneUnit).slice(-3) : _vehicle.id)
    }

    function _selectedCount() {
        var n = 0
        for (var i = 0; i < logController.model.count; i++) {
            var o = logController.model.get(i)
            if (o && o.selected) n++
        }
        return n
    }

    // Starts the download of the logs whose `selected` is set (desktop: asks for a folder first)
    function _startDownload() {
        if (ScreenTools.isMobile) {
            // You can't pick folders in mobile, only default location is used
            logController.download()
        } else {
            fileDialog.title =          qsTr("Select save directory")
            fileDialog.selectExisting = true
            fileDialog.folder =         QGroundControl.settingsManager.appSettings.logSavePath
            fileDialog.selectFolder =   true
            fileDialog.openForLoad()
        }
    }

    // The controller's list is in ArduPilot's order, oldest → newest (entry i is log i), so the latest
    // is the last entry that has arrived with data. Goes by position, not by comparing ids.
    function _downloadLatest() {
        var n = logController.model.count
        var latest = null
        for (var i = 0; i < n; i++) {
            var o = logController.model.get(i)
            if (o) {
                o.selected = false
            }
        }
        for (var k = n - 1; k >= 0; k--) {
            var e = logController.model.get(k)
            if (e && e.received && e.size > 0) {
                latest = e
                break
            }
        }
        if (latest) {
            console.log("Download latest: entry", k, "of", n, "id", latest.id, latest.time, latest.size)
            latest.selected = true
            _startDownload()
        }
    }

    function _fmtRate(bytesPerSec) {
        if (bytesPerSec >= 1024 * 1024) return (bytesPerSec / (1024 * 1024)).toFixed(1) + " MB/s"
        return Math.round(bytesPerSec / 1024) + " KB/s"
    }
    function _fmtLeft(seconds) {
        if (!isFinite(seconds) || seconds <= 0) return ""
        if (seconds < 60) return qsTr("%1 s left").arg(Math.round(seconds))
        if (seconds < 3600) return qsTr("%1 min left").arg(Math.round(seconds / 60))
        return qsTr("%1 h %2 min left").arg(Math.floor(seconds / 3600)).arg(Math.round((seconds % 3600) / 60))
    }

    QGCFileDialog {
        id: fileDialog
        onAcceptedForLoad: {
            logController.download(file)
            close()
        }
    }

    // ---- Erase all: confirm by holding the button ----
    Component {
        id: eraseDialogComponent

        QGCPopupDialog {
            id:         eraseDialog
            title:      qsTr("Erase all logs")
            buttons:    StandardButton.Cancel

            property int _count: logController.model.count

            ColumnLayout {
                width:      ScreenTools.defaultFontPixelWidth * 46
                spacing:    ScreenTools.defaultFontPixelHeight * 0.6

                QGCLabel {
                    Layout.fillWidth:   true
                    wrapMode:           Text.WordWrap
                    text:               qsTr("Delete all %1 logs from %2?").arg(eraseDialog._count).arg(_vehicleName())
                    font.bold:          true
                    font.pointSize:     ScreenTools.mediumFontPointSize
                }
                QGCLabel {
                    Layout.fillWidth:   true
                    wrapMode:           Text.WordWrap
                    text:               qsTr("They are erased from the drone and can't be recovered. Logs already downloaded stay on this controller.")
                    color:              "#cfd3d6"
                }

                // Hold to erase: fills while pressed, erases when full
                Rectangle {
                    id:                     holdButton
                    Layout.alignment:       Qt.AlignRight
                    Layout.preferredWidth:  holdLabel.implicitWidth + ScreenTools.defaultFontPixelWidth * 4
                    Layout.preferredHeight: holdLabel.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.8
                    radius:                 ScreenTools.defaultFontPixelHeight * 0.35
                    color:                  "transparent"
                    border.color:           _red
                    border.width:           Math.max(1, Math.round(ScreenTools.defaultFontPixelHeight * 0.08))
                    clip:                   true

                    property real progress: 0

                    Rectangle {
                        anchors.left:   parent.left
                        anchors.top:    parent.top
                        anchors.bottom: parent.bottom
                        width:          parent.width * holdButton.progress
                        color:          _red
                        opacity:        0.85
                    }
                    QGCLabel {
                        id:                 holdLabel
                        anchors.centerIn:   parent
                        text:               holdMouse.pressed ? qsTr("Keep holding…") : qsTr("Hold to erase")
                        color:              "white"
                        font.bold:          true
                    }

                    NumberAnimation {
                        id:         holdAnimation
                        target:     holdButton
                        property:   "progress"
                        from:       0
                        to:         1
                        duration:   1500
                        onStopped: {
                            if (holdButton.progress >= 1) {
                                logController.eraseAll()
                                eraseDialog.close()
                            }
                        }
                    }
                    MouseArea {
                        id:             holdMouse
                        anchors.fill:   parent
                        onPressed:      holdAnimation.start()
                        onReleased: {
                            if (holdButton.progress < 1) {
                                holdAnimation.stop()
                                holdButton.progress = 0
                            }
                        }
                        onCanceled: {
                            holdAnimation.stop()
                            holdButton.progress = 0
                        }
                    }
                }
            }
        }
    }

    Component {
        id: pageComponent

        ColumnLayout {
            width:      availableWidth
            height:     availableHeight
            spacing:    0

            // Refresh the "selected" ticks when the controller changes them (e.g. after a download)
            Connections {
                target:             logController
                onSelectionChanged: logList.selectionVersion++
            }

            // ---- Section: actions ----
            Rectangle {
                Layout.fillWidth:       true
                Layout.preferredHeight: actionsTitle.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.5
                color:                  _teal
                QGCLabel {
                    id:                     actionsTitle
                    x:                      _margin
                    anchors.verticalCenter: parent.verticalCenter
                    text:                   qsTr("LOGS ON %1 · %2").arg(_vehicleName().toUpperCase()).arg(logController.model.count)
                    color:                  "white"
                    font.bold:              true
                    font.letterSpacing:     1
                    font.pointSize:         ScreenTools.smallFontPointSize
                }
            }
            Rectangle {
                Layout.fillWidth:       true
                Layout.preferredHeight: actionsColumn.implicitHeight + _margin * 2
                color:                  _box

                ColumnLayout {
                    id:                 actionsColumn
                    anchors.fill:       parent
                    anchors.margins:    _margin
                    spacing:            ScreenTools.defaultFontPixelHeight * 0.4

                    RowLayout {
                        Layout.fillWidth:   true
                        spacing:            _margin

                        QGCButton {
                            text:       qsTr("Download latest")
                            primary:    true
                            enabled:    _canAct && logController.model.count > 0
                            onClicked:  _downloadLatest()
                        }
                        QGCButton {
                            text:       qsTr("Download selected")
                            enabled:    _canAct && logList.selectedCount > 0
                            onClicked:  _startDownload()
                        }
                        // Refresh, or Cancel while listing / downloading
                        QGCButton {
                            text:       _busy ? qsTr("Cancel") : qsTr("Refresh")
                            enabled:    _busy || (!!_vehicle && !_armed)
                            onClicked: {
                                if (_busy) {
                                    logController.cancel()
                                } else if (!_vehicle || _vehicle.isOfflineEditingVehicle) {
                                    mainWindow.showMessageDialog(qsTr("Log Refresh"), qsTr("You must be connected to a vehicle in order to download logs."))
                                } else {
                                    logController.refresh()
                                }
                            }
                        }
                        Item { Layout.fillWidth: true }
                        // Erase all: red outline
                        Rectangle {
                            Layout.preferredWidth:  eraseLabel.implicitWidth + ScreenTools.defaultFontPixelWidth * 3
                            Layout.preferredHeight: eraseLabel.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.7
                            radius:                 ScreenTools.defaultFontPixelHeight * 0.35
                            color:                  eraseMouse.pressed ? Qt.rgba(1, 0.42, 0.37, 0.25) : "transparent"
                            border.color:           _red
                            border.width:           Math.max(1, Math.round(ScreenTools.defaultFontPixelHeight * 0.08))
                            opacity:                eraseMouse.enabled ? 1 : 0.35
                            QGCLabel {
                                id:                 eraseLabel
                                anchors.centerIn:   parent
                                text:               qsTr("Erase all")
                                color:              _red
                                font.bold:          true
                            }
                            MouseArea {
                                id:             eraseMouse
                                anchors.fill:   parent
                                enabled:        _canAct && logController.model.count > 0
                                onClicked:      eraseDialogComponent.createObject(mainWindow).open()
                            }
                        }
                    }

                    QGCLabel {
                        visible:    _armed
                        text:       qsTr("Disarm to download or erase logs")
                        color:      _orange
                        font.bold:  true
                    }
                }
            }

            Item { Layout.preferredHeight: _margin; Layout.fillWidth: true }

            // ---- Section: the logs ----
            Rectangle {
                Layout.fillWidth:   true
                Layout.fillHeight:  true
                color:              _box

                ColumnLayout {
                    anchors.fill:       parent
                    anchors.margins:    _margin
                    spacing:            ScreenTools.defaultFontPixelHeight * 0.3

                    readonly property real _colTick:    ScreenTools.defaultFontPixelWidth * 4
                    readonly property real _colId:      ScreenTools.defaultFontPixelWidth * 5
                    readonly property real _colDate:    ScreenTools.defaultFontPixelWidth * 18
                    readonly property real _colSize:    ScreenTools.defaultFontPixelWidth * 10

                    // Column titles: ID, DATE and SIZE sort the list (tap again to flip); the arrow shows the order
                    Row {
                        Layout.leftMargin:  _margin
                        QGCLabel { width: ScreenTools.defaultFontPixelWidth * 4;  text: "" }
                        Repeater {
                            model: [ { key: "id",   title: qsTr("ID"),   chars: 5 },
                                     { key: "date", title: qsTr("DATE"), chars: 18 },
                                     { key: "size", title: qsTr("SIZE"), chars: 10 } ]

                            Item {
                                readonly property bool _active: sortSettings.key === modelData.key

                                width:  ScreenTools.defaultFontPixelWidth * modelData.chars
                                height: sortTitle.implicitHeight

                                Row {
                                    spacing: ScreenTools.defaultFontPixelWidth * 0.4
                                    QGCLabel {
                                        id:             sortTitle
                                        text:           modelData.title
                                        color:          parent.parent._active ? "white" : _dim
                                        font.bold:      true
                                        font.pointSize: ScreenTools.smallFontPointSize
                                    }
                                    // Drawn arrow (the font has no triangle glyphs): down = newest / largest first
                                    Canvas {
                                        id:                     sortArrow
                                        visible:                parent.parent._active
                                        anchors.verticalCenter: parent.verticalCenter
                                        width:                  sortTitle.implicitHeight * 0.5
                                        height:                 width * 0.6
                                        property bool down:     sortSettings.desc
                                        onDownChanged:          requestPaint()
                                        onPaint: {
                                            var ctx = getContext("2d")
                                            ctx.reset()
                                            ctx.fillStyle = _lime
                                            ctx.beginPath()
                                            if (down) {
                                                ctx.moveTo(0, 0); ctx.lineTo(width, 0); ctx.lineTo(width / 2, height)
                                            } else {
                                                ctx.moveTo(0, height); ctx.lineTo(width, height); ctx.lineTo(width / 2, 0)
                                            }
                                            ctx.closePath()
                                            ctx.fill()
                                        }
                                    }
                                }
                                MouseArea {
                                    anchors.fill:           parent
                                    anchors.topMargin:      -ScreenTools.defaultFontPixelHeight * 0.5
                                    anchors.bottomMargin:   -ScreenTools.defaultFontPixelHeight * 0.5
                                    onClicked:              _setSort(modelData.key)
                                }
                            }
                        }
                        QGCLabel { text: qsTr("STATUS"); color: _dim; font.bold: true; font.pointSize: ScreenTools.smallFontPointSize }
                    }

                    QGCListView {
                        id:                 logList
                        Layout.fillWidth:   true
                        Layout.fillHeight:  true
                        clip:               true
                        spacing:            2
                        // Positions in the controller's list, in the chosen order; re-sorted when the list or the order changes
                        model: { logController.model.count; logController.requestingList; sortSettings.key; sortSettings.desc; return _sortedOrder() }

                        // Bumped when the controller changes the ticks, so the bindings below re-read them
                        property int selectionVersion: 0
                        property int selectedCount: { selectionVersion; return _selectedCount() }

                        QGCLabel {
                            anchors.centerIn:   parent
                            visible:            logList.count === 0
                            text:               logController.requestingList ? qsTr("Getting the list of logs…") : qsTr("No logs listed. Tap Refresh.")
                            color:              _dim
                        }

                        delegate: Rectangle {
                            id:     row
                            width:  logList.width
                            height: rowContent.height + ScreenTools.defaultFontPixelHeight * 0.6
                            radius: ScreenTools.defaultFontPixelHeight * 0.3
                            color:  _isSelected ? Qt.rgba(0.76, 0.906, 0.42, 0.08) : (index % 2 ? Qt.rgba(1, 1, 1, 0.03) : "transparent")

                            property var    _entry:         logController.model.get(modelData)
                            property bool   _isSelected:    { logList.selectionVersion; return !!_entry && _entry.selected }
                            property bool   _downloading:   !!_entry && logController.downloadingLogs && _entry.downloaded > 0 && _entry.downloaded < _entry.size
                            property real   _fraction:      _entry && _entry.size > 0 ? Math.min(1, _entry.downloaded / _entry.size) : 0

                            Row {
                                id:                     rowContent
                                x:                      _margin
                                anchors.verticalCenter: parent.verticalCenter

                                // Tick box
                                Item {
                                    width:  ScreenTools.defaultFontPixelWidth * 4
                                    height: tick.height
                                    Rectangle {
                                        id:             tick
                                        width:          ScreenTools.defaultFontPixelHeight * 0.9
                                        height:         width
                                        radius:         width * 0.25
                                        color:          row._isSelected ? _lime : "transparent"
                                        border.color:   row._isSelected ? _lime : "#888888"
                                        border.width:   Math.max(1, Math.round(width * 0.1))
                                    }
                                }
                                QGCLabel {
                                    width:          ScreenTools.defaultFontPixelWidth * 5
                                    text:           row._entry ? row._entry.id : ""
                                    font.bold:      true
                                }
                                QGCLabel {
                                    width:          ScreenTools.defaultFontPixelWidth * 18
                                    text: {
                                        if (!row._entry || !row._entry.received) return ""
                                        var d = row._entry.time
                                        return d.getUTCFullYear() < 2010 ? qsTr("Date Unknown") : Qt.formatDateTime(d, "yyyy-MM-dd hh:mm")
                                    }
                                }
                                QGCLabel {
                                    width:          ScreenTools.defaultFontPixelWidth * 10
                                    text:           row._entry ? row._entry.sizeStr : ""
                                }

                                // Status: a progress bar with speed and time left while downloading, else the text
                                Row {
                                    visible:    row._downloading
                                    spacing:    _margin
                                    anchors.verticalCenter: parent.verticalCenter
                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width:      Math.max(ScreenTools.defaultFontPixelWidth * 8, logList.width - x - ScreenTools.defaultFontPixelWidth * 62)
                                        height:     ScreenTools.defaultFontPixelHeight * 0.35
                                        radius:     height / 2
                                        color:      Qt.rgba(1, 1, 1, 0.12)
                                        Rectangle {
                                            width:  parent.width * row._fraction
                                            height: parent.height
                                            radius: parent.radius
                                            color:  _lime
                                        }
                                    }
                                    QGCLabel {
                                        text: row._entry ? Math.round(row._fraction * 100) + "% · " + _fmtRate(row._entry.rate)
                                                           + (row._entry.rate > 0 ? " · " + _fmtLeft((row._entry.size - row._entry.downloaded) / row._entry.rate) : "") : ""
                                        font.bold:      true
                                        font.pointSize: ScreenTools.smallFontPointSize
                                    }
                                }
                                QGCLabel {
                                    visible:        !row._downloading
                                    text:           row._entry ? (row._entry.status === qsTr("Available") ? "—" : row._entry.status) : ""
                                    color:          row._entry && row._entry.status === qsTr("Downloaded") ? _green
                                                  : (row._entry && (row._entry.status === qsTr("Error") || row._entry.status === qsTr("Timed Out")) ? _red : _dim)
                                    font.bold:      !!row._entry && row._entry.status === qsTr("Downloaded")
                                    font.pointSize: ScreenTools.smallFontPointSize
                                }
                            }

                            MouseArea {
                                anchors.fill:   parent
                                enabled:        !_busy
                                onClicked: {
                                    if (row._entry) {
                                        row._entry.selected = !row._entry.selected
                                        logList.selectionVersion++
                                    }
                                }
                            }
                        }
                    }

                    // Where the logs go
                    QGCLabel {
                        Layout.fillWidth:   true
                        wrapMode:           Text.WrapAnywhere
                        font.pointSize:     ScreenTools.smallFontPointSize
                        color:              "#cfd3d6"
                        textFormat:         Text.StyledText
                        text: logController.lastSavedFile !== ""
                              ? qsTr("Saved to <b>%1</b>").arg(logController.lastSavedFile)
                              : qsTr("Logs are saved to <b>%1</b>").arg(QGroundControl.settingsManager.appSettings.logSavePath)
                    }
                }
            }
        }
    }
}
