/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/


import QtQuick          2.3
import QtQuick.Controls 1.2
import QtQuick.Layouts  1.2

import QGroundControl                       1.0
import QGroundControl.Controls              1.0
import QGroundControl.FactSystem            1.0
import QGroundControl.MultiVehicleManager   1.0
import QGroundControl.ScreenTools           1.0
import QGroundControl.Palette               1.0

//-------------------------------------------------------------------------
//-- Message Indicator
Item {
    id:             _root
    width:          height
    anchors.top:    parent.top
    anchors.bottom: parent.bottom

    property bool showIndicator: true

    property var    _activeVehicle:         QGroundControl.multiVehicleManager.activeVehicle
    property bool   _isMessageImportant:    _activeVehicle ? !_activeVehicle.messageTypeNormal && !_activeVehicle.messageTypeNone : false

    function dropMessageIndicator() {
        mainWindow.showIndicatorPopup(_root, vehicleMessagesPopup);
    }

    function getMessageColor() {
        if (_activeVehicle) {
            if (_activeVehicle.messageTypeNone)
                return qgcPal.colorGrey
            if (_activeVehicle.messageTypeNormal)
                return qgcPal.colorBlue;
            if (_activeVehicle.messageTypeWarning)
                return qgcPal.colorOrange;
            if (_activeVehicle.messageTypeError)
                return qgcPal.colorRed;
            // Cannot be so make make it obnoxious to show error
            console.warn("MessageIndicator.qml:getMessageColor Invalid vehicle message type", _activeVehicle.messageTypeNone)
            return "purple";
        }
        //-- It can only get here when closing (vehicle gone while window active)
        return qgcPal.colorGrey
    }

    Image {
        id:                 criticalMessageIcon
        anchors.fill:       parent
        source:             "/qmlimages/Yield.svg"
        sourceSize.height:  height
        fillMode:           Image.PreserveAspectFit
        cache:              false
        visible:            _activeVehicle && _activeVehicle.messageCount > 0 && _isMessageImportant
    }

    QGCColoredImage {
        anchors.fill:       parent
        source:             "/qmlimages/Megaphone.svg"
        sourceSize.height:  height
        fillMode:           Image.PreserveAspectFit
        color:              getMessageColor()
        visible:            !criticalMessageIcon.visible
    }

    MouseArea {
        anchors.fill:   parent
        onClicked:      dropMessageIndicator()
    }

    // Message list, in the fly view panel style: teal header with an Errors / All filter and Clear;
    // one row per message (newest first) with a coloured level tag, the time, the message, the part
    // of the drone that sent it and "×3" when the same message came several times in a row.
    Component {
        id: vehicleMessagesPopup

        Rectangle {
            id:             messagesPanel
            width:          Math.min(mainWindow.width * 0.6, ScreenTools.defaultFontPixelWidth * 80)
            height:         mainWindow.height * 0.666
            radius:         ScreenTools.defaultFontPixelHeight / 2
            color:          Qt.rgba(0.05, 0.06, 0.07, 0.95)
            clip:           true

            property bool   _errorsOnly:    false
            property var    _rows:          []
            property var    _paramFact:     null

            function _levelName(severity) {
                switch (severity) {
                case 0:  return qsTr("EMERGENCY")
                case 1:  return qsTr("ALERT")
                case 2:  return qsTr("CRITICAL")
                case 3:  return qsTr("ERROR")
                case 4:  return qsTr("WARNING")
                case 5:  return qsTr("NOTICE")
                case 6:  return qsTr("INFO")
                default: return qsTr("DEBUG")
                }
            }
            function _levelColor(severity) {
                if (severity <= 2) return "#ff6b5e"
                if (severity === 3) return "#ff9f43"
                if (severity === 4) return "#f5c518"
                return "#8a9096"
            }
            // MAVLink component ids of the parts on our drones (same names as the message banner)
            function _sourceName(compId) {
                if (compId === 1)                       return qsTr("Flight controller")
                if (compId === 154 || (compId >= 171 && compId <= 175)) return qsTr("Gimbal")
                if (compId >= 100 && compId <= 105)     return qsTr("Camera")
                if (compId === 68)                      return qsTr("Herelink")
                if (compId === 191)                     return qsTr("Companion computer")
                return qsTr("Component %1").arg(compId)
            }

            // Newest first; the same message repeated in a row is one row with a count
            function _rebuild() {
                var all = _activeVehicle ? _activeVehicle.messageList() : []
                var rows = []
                for (var i = 0; i < all.length; i++) {
                    var m = all[i]
                    if (_errorsOnly && m.severity > 3) {
                        continue
                    }
                    var last = rows.length > 0 ? rows[rows.length - 1] : null
                    if (last && last.text === m.text && last.compId === m.compId) {
                        last.count++
                        last.time = m.time
                        last.severity = Math.min(last.severity, m.severity)
                    } else {
                        rows.push({ text: m.text, severity: m.severity, compId: m.compId, time: m.time, count: 1 })
                    }
                }
                rows.reverse()
                _rows = rows
            }

            on_ErrorsOnlyChanged: _rebuild()

            Component.onCompleted: {
                _rebuild()
                if (_activeVehicle) {
                    _activeVehicle.resetAllMessages()
                }
            }

            Connections {
                target:         _activeVehicle
                onNewMessage:   messagesPanel._rebuild()
            }

            FactPanelController {
                id: controller
            }

            // ---- Header ----
            Rectangle {
                id:             header
                anchors.left:   parent.left
                anchors.right:  parent.right
                anchors.top:    parent.top
                height:         headerRow.height + ScreenTools.defaultFontPixelHeight * 0.6
                color:          "#003b4a"
                // Rounded top corners like the popup (clip does not clip to a radius), square bottom
                radius: ScreenTools.defaultFontPixelHeight * 0.5
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }

                RowLayout {
                    id:                     headerRow
                    anchors.left:           parent.left
                    anchors.right:          parent.right
                    anchors.leftMargin:     ScreenTools.defaultFontPixelWidth
                    anchors.rightMargin:    ScreenTools.defaultFontPixelWidth
                    anchors.verticalCenter: parent.verticalCenter
                    spacing:                ScreenTools.defaultFontPixelWidth

                    QGCLabel {
                        text:               qsTr("MESSAGES")
                        color:              "white"
                        font.bold:          true
                        font.letterSpacing: 1
                        font.pointSize:     ScreenTools.smallFontPointSize
                    }
                    Item { Layout.fillWidth: true }

                    // Errors / All
                    Rectangle {
                        Layout.preferredWidth:  filterRow.width + 4
                        Layout.preferredHeight: filterRow.height + 4
                        radius:                 ScreenTools.defaultFontPixelHeight * 0.35
                        color:                  Qt.rgba(0, 0, 0, 0.25)
                        Row {
                            id:                 filterRow
                            anchors.centerIn:   parent
                            spacing:            2
                            Repeater {
                                model: [ [true, qsTr("Errors")], [false, qsTr("All")] ]
                                Rectangle {
                                    width:  filterLabel.width + ScreenTools.defaultFontPixelWidth * 2
                                    height: filterLabel.height + ScreenTools.defaultFontPixelHeight * 0.3
                                    radius: ScreenTools.defaultFontPixelHeight * 0.3
                                    color:  messagesPanel._errorsOnly === modelData[0] ? "#c2e76b" : "transparent"
                                    QGCLabel {
                                        id:                 filterLabel
                                        anchors.centerIn:   parent
                                        text:               modelData[1]
                                        color:              messagesPanel._errorsOnly === modelData[0] ? "#111111" : "white"
                                        font.bold:          true
                                        font.pointSize:     ScreenTools.smallFontPointSize
                                    }
                                    MouseArea {
                                        anchors.fill:   parent
                                        onClicked:      messagesPanel._errorsOnly = modelData[0]
                                    }
                                }
                            }
                        }
                    }

                    QGCLabel {
                        text:               qsTr("Clear")
                        color:              "#7fb6c1"
                        font.bold:          true
                        font.pointSize:     ScreenTools.smallFontPointSize
                        visible:            messagesPanel._rows.length > 0 || (_activeVehicle && _activeVehicle.messageCount > 0)
                        MouseArea {
                            anchors.fill:       parent
                            anchors.margins:    -ScreenTools.defaultFontPixelWidth * 0.5
                            onClicked: {
                                if (_activeVehicle) {
                                    _activeVehicle.clearMessages()
                                    mainWindow.hideIndicatorPopup()
                                }
                            }
                        }
                    }
                }
            }

            QGCLabel {
                anchors.centerIn:   parent
                text:               messagesPanel._errorsOnly ? qsTr("No errors") : qsTr("No Messages")
                color:              Qt.rgba(1, 1, 1, 0.6)
                visible:            messagesPanel._rows.length === 0
            }

            // ---- Rows ----
            QGCListView {
                anchors.top:        header.bottom
                anchors.left:       parent.left
                anchors.right:      parent.right
                anchors.bottom:     parent.bottom
                anchors.margins:    ScreenTools.defaultFontPixelWidth * 0.6
                clip:               true
                spacing:            2
                model:              messagesPanel._rows

                delegate: Rectangle {
                    width:  ListView.view.width
                    height: rowLayout.height + ScreenTools.defaultFontPixelHeight * 0.5
                    radius: ScreenTools.defaultFontPixelHeight * 0.3
                    // The most recent message, if it is Critical or worse, lightly tinted
                    color:  index === 0 && modelData.severity <= 2 ? Qt.rgba(1, 0.42, 0.37, 0.12) : "transparent"

                    RowLayout {
                        id:                     rowLayout
                        anchors.left:           parent.left
                        anchors.right:          parent.right
                        anchors.leftMargin:     ScreenTools.defaultFontPixelWidth * 0.6
                        anchors.rightMargin:    ScreenTools.defaultFontPixelWidth * 0.6
                        anchors.verticalCenter: parent.verticalCenter
                        spacing:                ScreenTools.defaultFontPixelWidth

                        // Level tag
                        Rectangle {
                            Layout.alignment:       Qt.AlignTop
                            Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 10
                            Layout.preferredHeight: levelLabel.height + ScreenTools.defaultFontPixelHeight * 0.15
                            radius:                 ScreenTools.defaultFontPixelHeight * 0.25
                            color:                  messagesPanel._levelColor(modelData.severity)
                            QGCLabel {
                                id:                 levelLabel
                                anchors.centerIn:   parent
                                text:               messagesPanel._levelName(modelData.severity)
                                color:              "#111111"
                                font.bold:          true
                                font.letterSpacing: 0.5
                                font.pointSize:     ScreenTools.smallFontPointSize * 0.85
                            }
                        }

                        QGCLabel {
                            Layout.alignment:       Qt.AlignTop
                            Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 7
                            text:                   modelData.time
                            color:                  "#9aa0a6"
                            font.pointSize:         ScreenTools.smallFontPointSize
                        }

                        Column {
                            Layout.fillWidth:   true
                            QGCLabel {
                                width:          parent.width
                                wrapMode:       Text.WordWrap
                                textFormat:     Text.StyledText
                                color:          "white"
                                font.bold:      true
                                text:           modelData.text + (modelData.count > 1 ? "&nbsp;&nbsp;<font color='#bfc3c7'>×" + modelData.count + "</font>" : "")
                                onLinkActivated: {
                                    if (link.startsWith('param://')) {
                                        messagesPanel._paramFact = controller.getParameterFact(-1, link.substr(8), true)
                                        if (messagesPanel._paramFact != null) {
                                            paramEditorDialogComponent.createObject(mainWindow).open()
                                        }
                                    } else {
                                        Qt.openUrlExternally(link)
                                    }
                                }
                            }
                            QGCLabel {
                                text:           messagesPanel._sourceName(modelData.compId)
                                color:          "#9aa0a6"
                                font.pointSize: ScreenTools.smallFontPointSize
                            }
                        }
                    }
                }
            }

            Component {
                id: paramEditorDialogComponent

                ParameterEditorDialog {
                    title:          qsTr("Edit Parameter")
                    fact:           messagesPanel._paramFact
                    destroyOnClose: true
                }
            }
        }
    }
}
