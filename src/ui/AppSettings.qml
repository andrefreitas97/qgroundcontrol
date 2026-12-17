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

import QGroundControl               1.0
import QGroundControl.Palette       1.0
import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0

Rectangle {
    id:     settingsView
    color:  qgcPal.window
    z:      QGroundControl.zOrderTopMost

    readonly property real _defaultTextHeight:  ScreenTools.defaultFontPixelHeight
    readonly property real _defaultTextWidth:   ScreenTools.defaultFontPixelWidth
    readonly property real _horizontalMargin:   _defaultTextWidth / 2
    readonly property real _verticalMargin:     _defaultTextHeight / 2
    readonly property real _buttonHeight:       ScreenTools.isTinyScreen ? ScreenTools.defaultFontPixelHeight * 3 : ScreenTools.defaultFontPixelHeight * 2

    property bool _first: true

    property bool _commingFromRIDSettings:  false

    QGCPalette { id: qgcPal }

    Component.onCompleted: {
        //-- Default Settings
        if (globals.commingFromRIDIndicator) {
            __rightPanel.source = "qrc:/qml/RemoteIDSettings.qml"
            globals.commingFromRIDIndicator = false
        } else if (globals.settingsStartPage !== "") {
            // Opened from a shortcut (e.g. the Config menu's NTRIP settings)
            __rightPanel.source = globals.settingsStartPage
            globals.settingsStartPage = ""
        } else {
            __rightPanel.source = QGroundControl.corePlugin.settingsPages[QGroundControl.corePlugin.defaultSettings].url
        }
    }

    QGCFlickable {
        id:                 buttonList
        width:              buttonColumn.width
        anchors.topMargin:  _verticalMargin
        anchors.top:        parent.top
        anchors.bottom:     parent.bottom
        anchors.leftMargin: _horizontalMargin
        anchors.left:       parent.left
        contentHeight:      buttonColumn.height + _verticalMargin
        flickableDirection: Flickable.VerticalFlick
        clip:               true

        ColumnLayout {
            id:         buttonColumn
            spacing:    ScreenTools.defaultFontPixelHeight * 0.3

            property real _maxButtonWidth: 0

            Repeater {
                model:  QGroundControl.corePlugin.settingsPages
                // Dark row, lime for the open page: the selection follows the page loaded on the right
                // (so it is right also when opened from the Remote ID indicator)
                Rectangle {
                    id:                 pageButton
                    readonly property bool checked: __rightPanel.source.toString() === modelData.url.toString()
                    Layout.preferredHeight: pageButtonLabel.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.9   // same as the Analyze Tools list
                    Layout.fillWidth:   true
                    Layout.minimumWidth: pageButtonLabel.implicitWidth + ScreenTools.defaultFontPixelWidth * 2
                    radius:             ScreenTools.defaultFontPixelHeight * 0.35
                    color:              checked ? "#c2e76b" : (pageButtonMouse.pressed ? Qt.rgba(1, 1, 1, 0.14) : "#2a2c2f")

                    QGCLabel {
                        id:                     pageButtonLabel
                        x:                      ScreenTools.defaultFontPixelWidth
                        anchors.verticalCenter: parent.verticalCenter
                        text:                   modelData.title
                        color:                  pageButton.checked ? "#111111" : "white"
                        font.bold:              true
                    }
                    // ADS-B, RTK, Remote ID, Comm Links and MAVLink only in Advanced Mode (Remote ID is switched on in its own page)
                    visible:            (modelData.url == "qrc:/qml/ADSBSettings.qml" || modelData.url == "qrc:/qml/RTKSettings.qml"
                                         || modelData.url == "qrc:/qml/RemoteIDSettings.qml" || modelData.url == "qrc:/qml/LinkSettings.qml"
                                         || modelData.url == "qrc:/qml/MavlinkSettings.qml")
                                        ? QGroundControl.corePlugin.showAdvancedUI : true

                    MouseArea {
                        id:             pageButtonMouse
                        anchors.fill:   parent
                        onClicked: {
                            if (mainWindow.preventViewSwitch()) {
                                return
                            }
                            if (__rightPanel.source !== modelData.url) {
                                __rightPanel.source = modelData.url
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id:                     divider
        anchors.topMargin:      _verticalMargin
        anchors.bottomMargin:   _verticalMargin
        anchors.leftMargin:     _horizontalMargin
        anchors.left:           buttonList.right
        anchors.top:            parent.top
        anchors.bottom:         parent.bottom
        width:                  1
        color:                  qgcPal.windowShade
    }

    //-- Panel Contents
    Loader {
        id:                     __rightPanel
        anchors.leftMargin:     _horizontalMargin
        anchors.rightMargin:    _horizontalMargin
        anchors.topMargin:      _verticalMargin
        anchors.bottomMargin:   _verticalMargin
        anchors.left:           divider.right
        anchors.right:          parent.right
        anchors.top:            parent.top
        anchors.bottom:         parent.bottom
    }
}

