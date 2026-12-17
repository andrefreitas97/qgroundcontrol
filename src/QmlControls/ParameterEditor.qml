/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick                      2.3
import QtQuick.Controls             1.2
import QtQuick.Dialogs              1.2
import QtQuick.Layouts              1.2
import QtQuick.Controls.Styles      1.4
import QtQuick.Controls             2.12 as C2

import QGroundControl               1.0
import QGroundControl.Controls      1.0
import QGroundControl.Palette       1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Controllers   1.0
import QGroundControl.FactSystem    1.0
import QGroundControl.FactControls  1.0

// Parameters page in the app's style: a teal header with the title and Tools, a dark search box
// (drawn magnifier, clear) with "Modified only" (PX4 only, as before), the groups as dark rows with the
// open one in lime, and the parameters in dark striped rows (value orange with a CHANGED tag when it
// differs from the default). Tools is a dark menu with the resets in red. Same actions as before.
Item {
    id:         _root

    property Fact   _editorDialogFact: Fact { }
    property int    _rowHeight:         ScreenTools.defaultFontPixelHeight * 2
    property int    _rowWidth:          10 // Dynamic adjusted at runtime
    property bool   _searchFilter:      searchText.text.trim() != "" || controller.showModifiedOnly  ///< true: showing results of search
    property var    _searchResults      ///< List of parameter names from search results
    property var    _activeVehicle:     QGroundControl.multiVehicleManager.activeVehicle
    property bool   _showRCToParam:     _activeVehicle.px4Firmware
    property var    _appSettings:       QGroundControl.settingsManager.appSettings
    property var    _controller:        controller

    readonly property color _lime:      "#c2e76b"
    readonly property color _teal:      "#003b4a"
    readonly property color _tealLabel: "#7fb6c1"
    readonly property color _orange:    "#ff9f43"
    readonly property color _red:       "#ff6b5e"
    readonly property color _dim:       "#9aa0a6"
    readonly property real  _unit:      ScreenTools.defaultFontPixelHeight
    readonly property real  _groupWidth: ScreenTools.defaultFontPixelWidth * 22

    function _vehicleName() {
        var v = _activeVehicle
        if (!v || !v.droneModelName) {
            return ""
        }
        return v.droneModelName + " #" + (v.droneUnit > 0 ? ("00" + v.droneUnit).slice(-3) : v.id)
    }

    ParameterEditorController {
        id: controller
    }

    ExclusiveGroup { id: sectionGroup }

    Timer {
        id:         clearTimer
        interval:   100;
        running:    false;
        repeat:     false
        onTriggered: {
            searchText.text = ""
            controller.searchText = ""
        }
    }

    //---------------------------------------------
    //-- Header: teal strip with the title and Tools, the hint below, then search
    Column {
        id:             header
        anchors.left:   parent.left
        anchors.right:  parent.right
        spacing:        _unit * 0.4

        Column {
            width: parent.width

            Rectangle {
                width:  parent.width
                height: Math.max(headerTitle.implicitHeight, toolsButton.height) + _unit * 0.5
                radius: _unit * 0.35
                color:  _teal
                Rectangle {     // square bottom corners
                    anchors.left:   parent.left
                    anchors.right:  parent.right
                    anchors.bottom: parent.bottom
                    height:         parent.radius
                    color:          parent.color
                }
                QGCLabel {
                    id:                     headerTitle
                    x:                      _unit * 0.5
                    anchors.verticalCenter: parent.verticalCenter
                    text:                   qsTr("PARAMETERS") + (_vehicleName() !== "" ? "  ·  " + _vehicleName().toUpperCase() : "")
                    color:                  "white"
                    font.bold:              true
                    font.letterSpacing:     1
                }
                // Tools: opens the tools menu
                Rectangle {
                    id:                     toolsButton
                    anchors.right:          parent.right
                    anchors.rightMargin:    _unit * 0.4
                    anchors.verticalCenter: parent.verticalCenter
                    width:                  toolsRow.width + _unit * 0.8
                    height:                 toolsRow.height + _unit * 0.3
                    radius:                 _unit * 0.3
                    color:                  toolsMenu.opened || toolsMouse.pressed ? Qt.rgba(1, 1, 1, 0.15) : "transparent"
                    border.color:           Qt.rgba(1, 1, 1, 0.3)
                    border.width:           1
                    Row {
                        id:                 toolsRow
                        anchors.centerIn:   parent
                        spacing:            _unit * 0.3
                        QGCColoredImage {
                            anchors.verticalCenter: parent.verticalCenter
                            width:                  _unit * 0.9
                            height:                 width
                            sourceSize.height:      height
                            source:                 "/res/gear-white.svg"
                            color:                  "white"
                        }
                        QGCLabel {
                            text:           qsTr("Tools")
                            color:          "white"
                            font.bold:      true
                            font.pointSize: ScreenTools.smallFontPointSize
                        }
                    }
                    MouseArea {
                        id:             toolsMouse
                        anchors.fill:   parent
                        onClicked:      toolsMenu.opened ? toolsMenu.close() : toolsMenu.open()
                    }
                }
            }
            Rectangle {
                width:  parent.width
                height: headerHint.implicitHeight + _unit * 0.45
                radius: _unit * 0.35
                color:  "#2b2d30"
                Rectangle {     // square top corners
                    anchors.left:   parent.left
                    anchors.right:  parent.right
                    anchors.top:    parent.top
                    height:         parent.radius
                    color:          parent.color
                }
                QGCLabel {
                    id:                     headerHint
                    x:                      _unit * 0.5
                    width:                  parent.width - x * 2
                    anchors.verticalCenter: parent.verticalCenter
                    text:                   qsTr("Tap a parameter to change it. Changed values are orange.")
                    color:                  _dim
                    font.pointSize:         ScreenTools.smallFontPointSize
                    elide:                  Text.ElideRight
                }
            }
        }

        // Search, clear, modified only
        Item {
            width:  parent.width
            height: searchBox.height

            Rectangle {
                id:             searchBox
                anchors.left:   parent.left
                anchors.right:  modifiedRow.visible ? modifiedRow.left : parent.right
                anchors.rightMargin: modifiedRow.visible ? _unit * 0.6 : 0
                height:         searchText.height + _unit * 0.2
                radius:         _unit * 0.35
                color:          "#1d1f21"
                border.color:   searchText.activeFocus ? _lime : Qt.rgba(1, 1, 1, 0.15)
                border.width:   1

                // Magnifier (drawn)
                Item {
                    id:                     magnifier
                    x:                      _unit * 0.4
                    anchors.verticalCenter: parent.verticalCenter
                    width:                  _unit * 0.9
                    height:                 width
                    Rectangle {
                        width:          parent.width * 0.7
                        height:         width
                        radius:         width / 2
                        color:          "transparent"
                        border.color:   _dim
                        border.width:   Math.max(1.5, _unit * 0.1)
                    }
                    Rectangle {
                        x:          parent.width * 0.62
                        y:          parent.height * 0.58
                        width:      parent.width * 0.42
                        height:     Math.max(1.5, _unit * 0.12)
                        radius:     height / 2
                        color:      _dim
                        rotation:   45
                        transformOrigin: Item.Left
                    }
                }

                QGCTextField {
                    id:                     searchText
                    anchors.left:           magnifier.right
                    anchors.leftMargin:     _unit * 0.3
                    anchors.right:          clearButton.visible ? clearButton.left : parent.right
                    anchors.rightMargin:    _unit * 0.3
                    anchors.verticalCenter: parent.verticalCenter
                    placeholderText:        qsTr("Search parameters")
                    text:                   controller.searchText
                    onDisplayTextChanged:   controller.searchText = displayText
                    inputMethodHints:       Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    style: TextFieldStyle {
                        textColor:          "white"
                        placeholderTextColor: _dim
                        background:         Item { }
                    }
                }

                // Clear (x)
                Rectangle {
                    id:                     clearButton
                    anchors.right:          parent.right
                    anchors.rightMargin:    _unit * 0.3
                    anchors.verticalCenter: parent.verticalCenter
                    width:                  _unit * 1.3
                    height:                 width
                    radius:                 width / 2
                    visible:                searchText.text !== ""
                    color:                  clearMouse.pressed ? Qt.rgba(1, 1, 1, 0.2) : Qt.rgba(1, 1, 1, 0.08)
                    QGCLabel {
                        anchors.centerIn:   parent
                        text:               "×"
                        color:              "white"
                        font.bold:          true
                    }
                    MouseArea {
                        id:             clearMouse
                        anchors.fill:   parent
                        onClicked: {
                            if(ScreenTools.isMobile) {
                                Qt.inputMethod.hide();
                            }
                            clearTimer.start()
                        }
                    }
                }
            }

            Row {
                id:                     modifiedRow
                anchors.right:          parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing:                _unit * 0.4
                visible:                QGroundControl.multiVehicleManager.activeVehicle.px4Firmware
                QGCLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    text:                   qsTr("Modified only")
                    color:                  _tealLabel
                }
                QGCSwitch {
                    anchors.verticalCenter: parent.verticalCenter
                    checked:                controller.showModifiedOnly
                    onClicked:              controller.showModifiedOnly = checked
                }
            }
        }
    } // Column - Header

    //---------------------------------------------
    //-- Tools menu: dark panel with a teal header under the Tools button. The two resets in red.
    C2.Popup {
        id:             toolsMenu
        x:              parent.width - width
        y:              header.y + toolsButton.y + toolsButton.height + _unit * 0.6
        width:          Math.max(_unit * 13, toolsColumn.implicitWidth)
        padding:        0
        closePolicy:    C2.Popup.CloseOnPressOutside | C2.Popup.CloseOnEscape
        background: Rectangle {
            radius:         _unit * 0.4
            color:          Qt.rgba(0.05, 0.06, 0.07, 0.96)
            border.color:   Qt.rgba(1, 1, 1, 0.12)
            border.width:   1
        }

        contentItem: Column {
            id:     toolsColumn
            width:  toolsMenu.width

            Rectangle {
                width:  parent.width
                height: toolsTitle.implicitHeight + _unit * 0.5
                radius: _unit * 0.4
                color:  _teal
                Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: parent.radius; color: parent.color }
                QGCLabel {
                    id:                     toolsTitle
                    x:                      _unit * 0.6
                    anchors.verticalCenter: parent.verticalCenter
                    text:                   qsTr("TOOLS")
                    color:                  "white"
                    font.bold:              true
                    font.letterSpacing:     1
                    font.pointSize:         ScreenTools.smallFontPointSize
                }
            }

            Repeater {
                // key, text, red, divider above
                model: [
                    { key: "refresh",   text: qsTr("Refresh"),                                      red: false, divider: false },
                    { key: "load",      text: qsTr("Load from file..."),                            red: false, divider: false },
                    { key: "save",      text: qsTr("Save to file..."),                              red: false, divider: false },
                    { key: "clearrc",   text: qsTr("Clear all RC to Param"),                        red: false, divider: false },
                    { key: "reboot",    text: qsTr("Reboot Vehicle"),                               red: false, divider: true },
                    { key: "resetveh",  text: qsTr("Reset to vehicle's configuration defaults"),    red: true,  divider: true },
                    { key: "resetall",  text: qsTr("Reset all to firmware's defaults"),             red: true,  divider: false }
                ]

                Column {
                    width:      toolsColumn.width
                    visible:    modelData.key === "clearrc" ? _showRCToParam :
                                modelData.key === "resetveh" ? !_activeVehicle.apmFirmware : true

                    Rectangle {
                        width:      parent.width
                        height:     1
                        color:      Qt.rgba(1, 1, 1, 0.1)
                        visible:    modelData.divider
                    }
                    Rectangle {
                        width:  parent.width
                        height: itemLabel.implicitHeight + _unit * 0.8
                        color:  itemMouse.pressed ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                        QGCLabel {
                            id:                     itemLabel
                            x:                      _unit * 0.6
                            width:                  parent.width - x * 2
                            anchors.verticalCenter: parent.verticalCenter
                            text:                   modelData.text
                            color:                  modelData.red ? _red : "white"
                            font.bold:              true
                            wrapMode:               Text.WordWrap
                        }
                        MouseArea {
                            id:             itemMouse
                            anchors.fill:   parent
                            onClicked: {
                                toolsMenu.close()
                                switch (modelData.key) {
                                case "refresh":
                                    controller.refresh()
                                    break
                                case "load":
                                    fileDialog.title =          qsTr("Load Parameters")
                                    fileDialog.selectExisting = true
                                    fileDialog.openForLoad()
                                    break
                                case "save":
                                    fileDialog.title =          qsTr("Save Parameters")
                                    fileDialog.selectExisting = false
                                    fileDialog.openForSave()
                                    break
                                case "clearrc":
                                    _activeVehicle.clearAllParamMapRC()
                                    break
                                case "reboot":
                                    mainWindow.showMessageDialog(qsTr("Reboot Vehicle"),
                                                                 qsTr("Select Ok to reboot vehicle."),
                                                                 StandardButton.Cancel | StandardButton.Ok,
                                                                 function() { _activeVehicle.rebootVehicle() })
                                    break
                                case "resetveh":
                                    mainWindow.showMessageDialog(qsTr("Reset All"),
                                                                 qsTr("Select Reset to reset all parameters to the vehicle's configuration defaults."),
                                                                 StandardButton.Cancel | StandardButton.Reset,
                                                                 function() { controller.resetAllToVehicleConfiguration() })
                                    break
                                case "resetall":
                                    mainWindow.showMessageDialog(qsTr("Reset All"),
                                                                 qsTr("Select Reset to reset all parameters to their defaults.\n\nNote that this will also completely reset everything, including UAVCAN nodes, all vehicle settings, setup and calibrations."),
                                                                 StandardButton.Cancel | StandardButton.Reset,
                                                                 function() { controller.resetAllToDefaults() })
                                    break
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// Group list: category titles (teal small caps) and the groups as dark rows, the open one in lime
    QGCFlickable {
        id :                groupScroll
        width:              _groupWidth
        anchors.top:        header.bottom
        anchors.topMargin:  _unit * 0.5
        anchors.bottom:     parent.bottom
        clip:               true
        pixelAligned:       true
        contentHeight:      groupedViewCategoryColumn.height
        flickableDirection: Flickable.VerticalFlick
        visible:            !_searchFilter

        ColumnLayout {
            id:             groupedViewCategoryColumn
            anchors.left:   parent.left
            anchors.right:  parent.right
            spacing:        Math.ceil(ScreenTools.defaultFontPixelHeight * 0.25)

            Repeater {
                model: controller.categories

                Column {
                    Layout.fillWidth:   true
                    spacing:            Math.ceil(ScreenTools.defaultFontPixelHeight * 0.25)

                    SectionHeader {
                        id:             categoryHeader
                        anchors.left:   parent.left
                        anchors.right:  parent.right
                        text:           object.name
                        checked:        object == controller.currentCategory
                        exclusiveGroup: sectionGroup

                        onCheckedChanged: {
                            if (checked) {
                                controller.currentCategory  = object
                            }
                        }
                    }

                    Repeater {
                        model: categoryHeader.checked ? object.groups : 0

                        Rectangle {
                            readonly property bool _selected: object == controller.currentGroup
                            width:      _groupWidth
                            height:     groupLabel.implicitHeight + _unit * 0.7
                            radius:     _unit * 0.3
                            color:      _selected ? _lime : (groupMouse.pressed ? Qt.rgba(1, 1, 1, 0.14) : "#2a2c2f")

                            QGCLabel {
                                id:                     groupLabel
                                x:                      _unit * 0.5
                                width:                  parent.width - x * 2
                                anchors.verticalCenter: parent.verticalCenter
                                text:                   object.name
                                color:                  parent._selected ? "#111111" : "white"
                                font.bold:              true
                                elide:                  Text.ElideRight
                            }
                            MouseArea {
                                id:             groupMouse
                                anchors.fill:   parent
                                onClicked: {
                                    if (!parent._selected) _rowWidth = 10
                                    controller.currentGroup = object
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// Parameter list: dark striped rows, name / value / description; values changed from the default in orange
    Rectangle {
        id:                 listBox
        anchors.leftMargin: _unit * 0.5
        anchors.left:       _searchFilter ? parent.left : groupScroll.right
        anchors.right:      parent.right
        anchors.top:        header.bottom
        anchors.topMargin:  _unit * 0.5
        anchors.bottom:     parent.bottom
        radius:             _unit * 0.35
        color:              "#2a2c2f"

    QGCListView {
        id:                 editorListView
        anchors.fill:       parent
        anchors.margins:    _unit * 0.2
        orientation:        ListView.Vertical
        model:              controller.parameters
        cacheBuffer:        height > 0 ? height * 2 : 0
        clip:               true

        delegate: Rectangle {
            height: _rowHeight
            width:  editorListView.width
            radius: _unit * 0.25
            color:  rowMouse.pressed ? Qt.rgba(1, 1, 1, 0.12) : (index % 2 ? Qt.rgba(1, 1, 1, 0.03) : "transparent")

            property Fact modelFact: object
            readonly property bool _changed: modelFact.defaultValueAvailable && !modelFact.valueEqualsDefault

            Row {
                id:                     factRow
                x:                      _unit * 0.5
                width:                  parent.width - x - chevron.width - _unit * 0.8
                spacing:                _unit * 0.6
                anchors.verticalCenter: parent.verticalCenter

                QGCLabel {
                    id:         nameLabel
                    width:      ScreenTools.defaultFontPixelWidth * 18
                    text:       modelFact.name
                    font.bold:  true
                    elide:      Text.ElideRight
                }

                Row {
                    width:      ScreenTools.defaultFontPixelWidth * 22
                    spacing:    _unit * 0.3
                    QGCLabel {
                        id:         valueLabel
                        width:      Math.min(implicitWidth, parent.width - (changedTag.visible ? changedTag.width + parent.spacing : 0))
                        color:      _changed ? _orange : "white"
                        font.bold:  true
                        elide:      Text.ElideRight
                        text:   {
                            if(modelFact.enumStrings.length === 0) {
                                return modelFact.valueString + " " + modelFact.units
                            }

                            if(modelFact.bitmaskStrings.length != 0) {
                                return modelFact.selectedBitmaskStrings.join(',')
                            }

                            return modelFact.enumStringValue
                        }
                    }
                    Rectangle {
                        id:                     changedTag
                        anchors.verticalCenter: parent.verticalCenter
                        visible:                _changed
                        width:                  changedLabel.implicitWidth + _unit * 0.4
                        height:                 changedLabel.implicitHeight
                        radius:                 _unit * 0.2
                        color:                  "transparent"
                        border.color:           _orange
                        border.width:           1
                        QGCLabel {
                            id:                 changedLabel
                            anchors.centerIn:   parent
                            text:               qsTr("CHANGED")
                            color:              _orange
                            font.bold:          true
                            font.pointSize:     ScreenTools.smallFontPointSize * 0.8
                        }
                    }
                }

                QGCLabel {
                    width:          factRow.width - nameLabel.width - ScreenTools.defaultFontPixelWidth * 22 - factRow.spacing * 2
                    text:           modelFact.shortDescription
                    color:          _dim
                    font.pointSize: ScreenTools.smallFontPointSize
                    elide:          Text.ElideRight
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            QGCLabel {
                id:                     chevron
                anchors.right:          parent.right
                anchors.rightMargin:    _unit * 0.5
                anchors.verticalCenter: parent.verticalCenter
                text:                   "›"
                color:                  _dim
                font.bold:              true
            }

            MouseArea {
                id:                 rowMouse
                anchors.fill:       parent
                acceptedButtons:    Qt.LeftButton
                onClicked: {
                    _editorDialogFact = modelFact
                    editorDialogComponent.createObject(mainWindow).open()
                }
            }
        }
    }
    }

    QGCFileDialog {
        id:             fileDialog
        folder:         _appSettings.parameterSavePath
        nameFilters:    [ qsTr("Parameter Files (*.%1)").arg(_appSettings.parameterFileExtension) , qsTr("All Files (*)") ]

        onAcceptedForSave: {
            controller.saveToFile(file)
            close()
        }

        onAcceptedForLoad: {
            close()
            if (controller.buildDiffFromFile(file)) {
                parameterDiffDialog.createObject(mainWindow).open()
            }
        }
    }

    Component {
        id: editorDialogComponent

        ParameterEditorDialog {
            fact:           _editorDialogFact
            showRCToParam:  _showRCToParam
        }
    }

    Component {
        id: parameterDiffDialog

        ParameterDiffDialog {
            paramController: _controller
        }
    }
}
