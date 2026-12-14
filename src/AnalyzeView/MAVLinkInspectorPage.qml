/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick                      2.11
import QtQuick.Controls             2.4
import QtQuick.Layouts              1.11
import QtQuick.Dialogs              1.3
import QtQuick.Window               2.2
import QtCharts                     2.3

import QGroundControl               1.0
import QGroundControl.Palette       1.0
import QGroundControl.Controls      1.0
import QGroundControl.Controllers   1.0
import QGroundControl.ScreenTools   1.0

// MAVLink Inspector, in the app's style:
// - top: search, system / component filters, Pause (freezes the values) and Copy (fields as text)
// - left: the messages with their rate; ones that have stopped are greyed
// - right: the selected message (teal header with id, rate, source and count), its fields in dark
//   rows with Plot 1 / Plot 2 switches, then the two charts
AnalyzePage {
    pageComponent:      pageComponent
    allowPopout:        true

    property var    curSystem:          controller ? controller.activeSystem : null
    property var    curMessage:         curSystem && curSystem.messages.count ? curSystem.messages.get(curSystem.selected) : null
    property int    curCompID:          0
    property string searchText:         ""
    property bool   paused:             false
    property var    snapshot:           []      // field values frozen by Pause: [ { name, value, type } ]
    property bool   copiedShown:        false   // "Copied" note in the header after Copy

    readonly property color _lime:      "#c2e76b"
    readonly property color _teal:      "#003b4a"
    readonly property color _tealLabel: "#7fb6c1"
    readonly property color _orange:    "#ff9f43"
    readonly property color _dim:       "#9aa0a6"
    readonly property color _card:      "#2a2c2f"

    MAVLinkInspectorController {
        id: controller
    }

    // MAVLink component ids of the parts on our drones
    function _sourceName(compId) {
        if (compId === 1)                       return qsTr("Flight controller (1)")
        if (compId === 154 || (compId >= 171 && compId <= 175)) return qsTr("Gimbal (%1)").arg(compId)
        if (compId >= 100 && compId <= 105)     return qsTr("Camera (%1)").arg(compId)
        if (compId === 68)                      return qsTr("Herelink (68)")
        if (compId === 191)                     return qsTr("Companion computer (191)")
        return qsTr("Component %1").arg(compId)
    }

    function _takeSnapshot() {
        var list = []
        if (curMessage) {
            for (var i = 0; i < curMessage.fields.count; i++) {
                var f = curMessage.fields.get(i)
                list.push({ name: f.name, value: f.value, type: f.type })
            }
        }
        snapshot = list
    }

    onPausedChanged:        if (paused) _takeSnapshot()
    onCurMessageChanged:    if (paused) _takeSnapshot()

    function _copyMessage() {
        if (!curMessage) {
            return
        }
        var text = curMessage.name + " (" + curMessage.id + ") " + curMessage.messageHz.toFixed(1) + " Hz, " + _sourceName(curMessage.cid) + "\n"
        for (var i = 0; i < curMessage.fields.count; i++) {
            var f = curMessage.fields.get(i)
            text += f.name + " = " + (paused && i < snapshot.length ? snapshot[i].value : f.value) + " (" + f.type + ")\n"
        }
        clipboardHelper.text = text
        clipboardHelper.selectAll()
        clipboardHelper.copy()
        copiedShown = true
        copiedTimer.restart()
    }

    // QML has no clipboard API: an invisible text field does the copy
    TextEdit {
        id:         clipboardHelper
        width:      1
        height:     1
        opacity:    0
        readOnly:   true
    }
    Timer {
        id:             copiedTimer
        interval:       1500
        onTriggered:    copiedShown = false
    }

    Component {
        id: pageComponent

        ColumnLayout {
            width:      availableWidth
            height:     availableHeight
            spacing:    ScreenTools.defaultFontPixelHeight * 0.4

            // ---- Top: search, filters, Pause, Copy ----
            RowLayout {
                Layout.fillWidth:   true
                spacing:            ScreenTools.defaultFontPixelWidth

                QGCTextField {
                    Layout.fillWidth:   true
                    placeholderText:    qsTr("Search messages…")
                    text:               searchText
                    onTextChanged:      searchText = text
                    inputMethodHints:   Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                }
                QGCComboBox {
                    id:             systemCombo
                    model:          controller.systemNames
                    sizeToContents: true
                    visible:        controller.systemNames.length > 1
                    onActivated:    controller.setActiveSystem(controller.systems.get(index).id);

                    Connections {
                        target: controller
                        onActiveSystemChanged: {
                            for (var systemIndex=0; systemIndex<controller.systems.count; systemIndex++) {
                                if (controller.systems.get(systemIndex) == curSystem) {
                                    systemCombo.currentIndex = systemIndex
                                    curCompID = 0
                                    cidCombo.currentIndex = 0
                                    break
                                }
                            }
                        }
                    }
                }
                QGCComboBox {
                    id:             cidCombo
                    model:          curSystem ? curSystem.compIDsStr : []
                    sizeToContents: true
                    visible:        curSystem ? curSystem.compIDsStr.length > 2 : false
                    onActivated: {
                        if(curSystem && curSystem.compIDsStr.length > 1) {
                            if(index < 1)
                                curCompID = 0
                            else
                                curCompID = curSystem.compIDs[index - 1]
                        }
                    }
                }
                QGCButton {
                    text:       paused ? qsTr("Resume") : qsTr("Pause")
                    primary:    paused
                    enabled:    curMessage !== null
                    onClicked:  paused = !paused
                }
                QGCButton {
                    text:       qsTr("Copy")
                    enabled:    curMessage !== null
                    onClicked:  _copyMessage()
                }
            }

            RowLayout {
                Layout.fillWidth:   true
                Layout.fillHeight:  true
                spacing:            ScreenTools.defaultFontPixelWidth

                // ---- Messages ----
                Rectangle {
                    Layout.fillHeight:      true
                    Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 30
                    radius:                 ScreenTools.defaultFontPixelHeight * 0.35
                    color:                  _card

                    QGCFlickable {
                        anchors.fill:       parent
                        anchors.margins:    ScreenTools.defaultFontPixelWidth * 0.4
                        flickableDirection: Flickable.VerticalFlick
                        contentHeight:      messageColumn.height
                        clip:               true

                        Column {
                            id:     messageColumn
                            width:  parent.width

                            Repeater {
                                model: curSystem ? curSystem.messages : []

                                Rectangle {
                                    readonly property bool _selected:   curSystem ? curSystem.selected === index : false
                                    readonly property bool _stopped:    object.messageHz < 0.05
                                    readonly property bool _shown:      (curCompID === 0 || curCompID === object.cid)
                                                                        && (searchText === "" || object.name.toLowerCase().indexOf(searchText.toLowerCase()) >= 0)

                                    width:      messageColumn.width
                                    height:     _shown ? msgRow.height + ScreenTools.defaultFontPixelHeight * 0.45 : 0
                                    visible:    _shown
                                    radius:     ScreenTools.defaultFontPixelHeight * 0.3
                                    color:      _selected ? _lime : "transparent"

                                    RowLayout {
                                        id:                     msgRow
                                        anchors.left:           parent.left
                                        anchors.right:          parent.right
                                        anchors.leftMargin:     ScreenTools.defaultFontPixelWidth * 0.8
                                        anchors.rightMargin:    ScreenTools.defaultFontPixelWidth * 0.8
                                        anchors.verticalCenter: parent.verticalCenter
                                        QGCLabel {
                                            Layout.fillWidth:   true
                                            elide:              Text.ElideRight
                                            text:               object.name + (object.fieldSelected ? " *" : "")
                                            color:              parent.parent._selected ? "#111111" : (parent.parent._stopped ? "#6d7277" : "white")
                                            font.bold:          parent.parent._selected
                                            font.pointSize:     ScreenTools.smallFontPointSize
                                        }
                                        QGCLabel {
                                            text:               parent.parent._stopped ? qsTr("stopped") : (object.messageHz >= 10 ? object.messageHz.toFixed(0) : object.messageHz.toFixed(1)) + " Hz"
                                            color:              parent.parent._selected ? "#111111" : (parent.parent._stopped ? "#6d7277" : _dim)
                                            font.pointSize:     ScreenTools.smallFontPointSize
                                        }
                                    }
                                    MouseArea {
                                        anchors.fill:   parent
                                        onClicked:      curSystem.selected = index
                                    }
                                }
                            }
                        }
                    }
                }

                // ---- Selected message ----
                QGCFlickable {
                    id:                 messageGrid
                    Layout.fillWidth:   true
                    Layout.fillHeight:  true
                    visible:            curMessage !== null && (curCompID === 0 || curCompID === curMessage.cid)
                    flickableDirection: Flickable.VerticalFlick
                    contentWidth:       width
                    contentHeight:      messageCol.height
                    clip:               true

                    Column {
                        id:                 messageCol
                        width:              parent.width
                        spacing:            0

                        // Header: name · id, then rate, source and count; PAUSED while paused
                        Rectangle {
                            width:      parent.width
                            height:     headerRow.height + ScreenTools.defaultFontPixelHeight * 0.5
                            color:      _teal
                            radius:     ScreenTools.defaultFontPixelHeight * 0.35
                            Rectangle {     // square bottom corners
                                anchors.left:   parent.left
                                anchors.right:  parent.right
                                anchors.bottom: parent.bottom
                                height:         parent.radius
                                color:          parent.color
                            }
                            Flow {
                                id:                     headerRow
                                x:                      ScreenTools.defaultFontPixelWidth
                                width:                  parent.width - x * 2
                                anchors.verticalCenter: parent.verticalCenter
                                spacing:                ScreenTools.defaultFontPixelWidth
                                QGCLabel {
                                    text:               curMessage ? curMessage.name + " · " + curMessage.id : ""
                                    color:              "white"
                                    font.bold:          true
                                    font.letterSpacing: 0.8
                                }
                                QGCLabel {
                                    text:               curMessage ? curMessage.messageHz.toFixed(1) + " Hz · " + _sourceName(curMessage.cid)
                                                                     + " · " + qsTr("%1 received").arg(curMessage.count) : ""
                                    color:              _tealLabel
                                    font.bold:          true
                                    font.pointSize:     ScreenTools.smallFontPointSize
                                }
                                Rectangle {
                                    visible:    paused
                                    width:      pausedLabel.implicitWidth + ScreenTools.defaultFontPixelWidth
                                    height:     pausedLabel.implicitHeight
                                    radius:     ScreenTools.defaultFontPixelHeight * 0.2
                                    color:      _orange
                                    QGCLabel {
                                        id:                 pausedLabel
                                        anchors.centerIn:   parent
                                        text:               qsTr("PAUSED")
                                        color:              "#111111"
                                        font.bold:          true
                                        font.pointSize:     ScreenTools.smallFontPointSize * 0.9
                                    }
                                }
                                QGCLabel {
                                    visible:        copiedShown
                                    text:           qsTr("Copied")
                                    color:          _lime
                                    font.bold:      true
                                    font.pointSize: ScreenTools.smallFontPointSize
                                }
                            }
                        }

                        Rectangle {
                            width:      parent.width
                            height:     fieldsCol.height + ScreenTools.defaultFontPixelHeight * 0.6
                            color:      qgcPal.windowShade

                            Column {
                                id:     fieldsCol
                                x:      ScreenTools.defaultFontPixelWidth * 0.6
                                y:      ScreenTools.defaultFontPixelHeight * 0.3
                                width:  parent.width - x * 2

                                readonly property real _colName:    ScreenTools.defaultFontPixelWidth * 18
                                readonly property real _colValue:   Math.max(ScreenTools.defaultFontPixelWidth * 10, width * 0.25)
                                readonly property real _colType:    ScreenTools.defaultFontPixelWidth * 10
                                readonly property real _colPlot:    ScreenTools.defaultFontPixelWidth * 8

                                Row {
                                    x: ScreenTools.defaultFontPixelWidth * 0.6
                                    QGCLabel { width: fieldsCol._colName;  text: qsTr("FIELD");  color: _dim; font.bold: true; font.pointSize: ScreenTools.smallFontPointSize }
                                    QGCLabel { width: fieldsCol._colValue; text: qsTr("VALUE");  color: _dim; font.bold: true; font.pointSize: ScreenTools.smallFontPointSize }
                                    QGCLabel { width: fieldsCol._colType;  text: qsTr("TYPE");   color: _dim; font.bold: true; font.pointSize: ScreenTools.smallFontPointSize }
                                    QGCLabel { width: fieldsCol._colPlot;  text: qsTr("PLOT 1"); color: _dim; font.bold: true; font.pointSize: ScreenTools.smallFontPointSize }
                                    QGCLabel { width: fieldsCol._colPlot;  text: qsTr("PLOT 2"); color: _dim; font.bold: true; font.pointSize: ScreenTools.smallFontPointSize }
                                }

                                Repeater {
                                    model: curMessage ? curMessage.fields : []

                                    Rectangle {
                                        width:  fieldsCol.width
                                        height: fieldRow.height + ScreenTools.defaultFontPixelHeight * 0.3
                                        radius: ScreenTools.defaultFontPixelHeight * 0.25
                                        color:  index % 2 ? Qt.rgba(1, 1, 1, 0.03) : "transparent"

                                        Row {
                                            id:                     fieldRow
                                            x:                      ScreenTools.defaultFontPixelWidth * 0.6
                                            anchors.verticalCenter: parent.verticalCenter

                                            QGCLabel {
                                                width:                  fieldsCol._colName
                                                anchors.verticalCenter: parent.verticalCenter
                                                text:                   object.name
                                                color:                  "#cfd3d6"
                                                elide:                  Text.ElideRight
                                            }
                                            QGCLabel {
                                                width:                  fieldsCol._colValue
                                                anchors.verticalCenter: parent.verticalCenter
                                                text:                   paused && index < snapshot.length ? snapshot[index].value : object.value
                                                font.bold:              true
                                                font.pointSize:         ScreenTools.mediumFontPointSize
                                                elide:                  Text.ElideRight
                                            }
                                            QGCLabel {
                                                width:                  fieldsCol._colType
                                                anchors.verticalCenter: parent.verticalCenter
                                                text:                   object.type
                                                color:                  _dim
                                                font.pointSize:         ScreenTools.smallFontPointSize
                                                elide:                  Text.ElideRight
                                            }
                                            Item {
                                                width:  fieldsCol._colPlot
                                                height: plot1.height
                                                anchors.verticalCenter: parent.verticalCenter
                                                QGCSwitch {
                                                    id: plot1
                                                    enabled: {
                                                        if(checked)
                                                            return true
                                                        if(!object.selectable)
                                                            return false
                                                        if(object.series !== null)
                                                            return false
                                                        if(chart1.chartController !== null) {
                                                            if(chart1.chartController.chartFields.length >= chart1.seriesColors.length)
                                                                return false
                                                        }
                                                        return true;
                                                    }
                                                    // On if this chart holds the field. (chartIndex can't tell: it is the order the charts
                                                    // were created in, so the first plot used, even Plot 2, reports 0 and lit Plot 1 too.)
                                                    checked:    { object.series; return !!chart1.chartController && chart1.chartController.chartFields.indexOf(object) >= 0 }
                                                    onClicked: {
                                                        if(checked) {
                                                            chart1.addDimension(object)
                                                        } else {
                                                            chart1.delDimension(object)
                                                        }
                                                    }
                                                }
                                            }
                                            Item {
                                                width:  fieldsCol._colPlot
                                                height: plot2.height
                                                anchors.verticalCenter: parent.verticalCenter
                                                QGCSwitch {
                                                    id: plot2
                                                    enabled: {
                                                        if(checked)
                                                            return true
                                                        if(!object.selectable)
                                                            return false
                                                        if(object.series !== null)
                                                            return false
                                                        if(chart2.chartController !== null) {
                                                            if(chart2.chartController.chartFields.length >= chart2.seriesColors.length)
                                                                return false
                                                        }
                                                        return true;
                                                    }
                                                    // On if this chart holds the field. (chartIndex can't tell: it is the order the charts
                                                    // were created in, so the first plot used, even Plot 2, reports 0 and lit Plot 1 too.)
                                                    checked:    { object.series; return !!chart2.chartController && chart2.chartController.chartFields.indexOf(object) >= 0 }
                                                    onClicked: {
                                                        if(checked) {
                                                            chart2.addDimension(object)
                                                        } else {
                                                            chart2.delDimension(object)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Item { height: ScreenTools.defaultFontPixelHeight * 0.4; width: 1 }
                        MAVLinkChart {
                            id:         chart1
                            height:     ScreenTools.defaultFontPixelHeight * 20
                            width:      parent.width
                        }
                        MAVLinkChart {
                            id:         chart2
                            height:     ScreenTools.defaultFontPixelHeight * 20
                            width:      parent.width
                        }
                    }
                }
            }
        }
    }
}
