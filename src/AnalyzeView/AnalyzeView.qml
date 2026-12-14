/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick          2.3
import QtQuick.Window   2.2
import QtQuick.Controls 1.2

import QGroundControl               1.0
import QGroundControl.Palette       1.0
import QGroundControl.Controls      1.0
import QGroundControl.Controllers   1.0
import QGroundControl.ScreenTools   1.0

Rectangle {
    id:     _root
    color:  qgcPal.window
    z:      QGroundControl.zOrderTopMost

    signal popout()

    ExclusiveGroup { id: setupButtonGroup }

    readonly property real  _defaultTextHeight:     ScreenTools.defaultFontPixelHeight
    readonly property real  _defaultTextWidth:      ScreenTools.defaultFontPixelWidth
    readonly property real  _horizontalMargin:      _defaultTextWidth / 2
    readonly property real  _verticalMargin:        _defaultTextHeight / 2
    readonly property real  _buttonWidth:           _defaultTextWidth * 18
    property int            _currentPage:           0       // index of the open page in the list

    GeoTagController {
        id: geoController
    }

    LogDownloadController {
        id: logController
    }

    QGCFlickable {
        id:                 buttonScroll
        width:              buttonColumn.width
        anchors.topMargin:  _defaultTextHeight / 2
        anchors.top:        parent.top
        anchors.bottom:     parent.bottom
        anchors.leftMargin: _horizontalMargin
        anchors.left:       parent.left
        contentHeight:      buttonColumn.height
        flickableDirection: Flickable.VerticalFlick
        clip:               true

        // Page list in the app's style: dark rows, the open page in lime (as in Application Settings)
        Column {
            id:         buttonColumn
            width:      _buttonWidth
            spacing:    ScreenTools.defaultFontPixelHeight * 0.3

            Repeater {
                id:     buttonRepeater
                model:  QGroundControl.corePlugin ? QGroundControl.corePlugin.analyzePages : []

                Rectangle {
                    readonly property bool _current: _currentPage === index

                    width:      buttonColumn.width
                    height:     pageLabel.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.9
                    radius:     ScreenTools.defaultFontPixelHeight * 0.35
                    color:      _current ? "#c2e76b" : (pageMouse.pressed ? Qt.rgba(1, 1, 1, 0.14) : "#2a2c2f")

                    QGCLabel {
                        id:                     pageLabel
                        x:                      ScreenTools.defaultFontPixelWidth
                        width:                  parent.width - x * 2
                        anchors.verticalCenter: parent.verticalCenter
                        text:                   modelData.title
                        color:                  parent._current ? "#111111" : "white"
                        font.bold:              true
                        elide:                  Text.ElideRight
                    }
                    MouseArea {
                        id:             pageMouse
                        anchors.fill:   parent
                        onClicked: {
                            _currentPage        = index
                            panelLoader.source  = modelData.url
                            panelLoader.title   = modelData.title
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
        anchors.left:           buttonScroll.right
        anchors.top:            parent.top
        anchors.bottom:         parent.bottom
        width:                  1
        color:                  qgcPal.windowShade
    }

    Loader {
        id:                     panelLoader
        anchors.topMargin:      _verticalMargin
        anchors.bottomMargin:   _verticalMargin
        anchors.leftMargin:     _horizontalMargin
        anchors.rightMargin:    _horizontalMargin
        anchors.left:           divider.right
        anchors.right:          parent.right
        anchors.top:            parent.top
        anchors.bottom:         parent.bottom
        source:                 "LogDownloadPage.qml"

        property string title

        Connections {
            target:     panelLoader.item
            onPopout:   mainWindow.createrWindowedAnalyzePage(panelLoader.title, panelLoader.source)
        }
    }
}
