/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick          2.11
import QtQuick.Controls 2.4
import QtQuick.Dialogs  1.3
import QtQuick.Layouts  1.11
import QtQuick.Window   2.11

import QGroundControl               1.0
import QGroundControl.Palette       1.0
import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.FlightDisplay 1.0
import QGroundControl.FlightMap     1.0

import SiYi.Object 1.0

/// @brief Native QML top level window
/// All properties defined here are visible to all QML pages.
ApplicationWindow {
    id:             mainWindow
    minimumWidth:   ScreenTools.isMobile ? Screen.width  : Math.min(ScreenTools.defaultFontPixelWidth * 100, Screen.width)
    minimumHeight:  ScreenTools.isMobile ? Screen.height : Math.min(ScreenTools.defaultFontPixelWidth * 50, Screen.height)
    visible:        true
    
    property SiYiCamera siYiCamera: SiYi.camera

    Component.onCompleted: {
        //-- Full screen on mobile or tiny screens
        if (ScreenTools.isMobile || Screen.height / ScreenTools.realPixelDensity < 120) {
            mainWindow.showFullScreen()
        } else {
            width   = ScreenTools.isMobile ? Screen.width  : Math.min(250 * Screen.pixelDensity, Screen.width)
            height  = ScreenTools.isMobile ? Screen.height : Math.min(150 * Screen.pixelDensity, Screen.height)
        }

        // Start the sequence of first run prompt(s)
        firstRunPromptManager.nextPrompt()
    }

    QtObject {
        id: firstRunPromptManager

        property var currentDialog:     null
        property var rgPromptIds:       QGroundControl.corePlugin.firstRunPromptsToShow()
        property int nextPromptIdIndex: 0

        function clearNextPromptSignal() {
            if (currentDialog) {
                currentDialog.closed.disconnect(nextPrompt)
            }
        }

        function nextPrompt() {
            if (nextPromptIdIndex < rgPromptIds.length) {
                var component = Qt.createComponent(QGroundControl.corePlugin.firstRunPromptResource(rgPromptIds[nextPromptIdIndex]));
                currentDialog = component.createObject(mainWindow)
                currentDialog.closed.connect(nextPrompt)
                currentDialog.open()
                nextPromptIdIndex++
            } else {
                currentDialog = null
                showPreFlightChecklistIfNeeded()
            }
        }
    }

    property var                _rgPreventViewSwitch:       [ false ]

    readonly property real      _topBottomMargins:          ScreenTools.defaultFontPixelHeight * 0.5

    //-------------------------------------------------------------------------
    //-- Global Scope Variables

    QtObject {
        id: globals

        readonly property var       activeVehicle:                  QGroundControl.multiVehicleManager.activeVehicle
        readonly property real      defaultTextHeight:              ScreenTools.defaultFontPixelHeight
        readonly property real      defaultTextWidth:               ScreenTools.defaultFontPixelWidth
        readonly property var       planMasterControllerFlyView:    flightView.planController
        readonly property var       guidedControllerFlyView:        flightView.guidedController

        property var                planMasterControllerPlanView:   null
        property var                currentPlanMissionItem:         planMasterControllerPlanView ? planMasterControllerPlanView.missionController.currentPlanViewItem : null

        // Property to manage RemoteID quick acces to settings page
        property bool               commingFromRIDIndicator:        false
        property string             settingsStartPage:              ""      ///< Application Settings opens on this page once (e.g. NTRIP from the Config menu)
    }

    /// Default color palette used throughout the UI
    QGCPalette { id: qgcPal; colorGroupEnabled: true }

    //-------------------------------------------------------------------------
    //-- Actions

    signal armVehicleRequest
    signal forceArmVehicleRequest
    signal disarmVehicleRequest
    signal vtolTransitionToFwdFlightRequest
    signal vtolTransitionToMRFlightRequest
    signal showPreFlightChecklistIfNeeded

    //-------------------------------------------------------------------------
    //-- Global Scope Functions

    /// Prevent view switching
    function pushPreventViewSwitch() {
        _rgPreventViewSwitch.push(true)
    }

    /// Allow view switching
    function popPreventViewSwitch() {
        if (_rgPreventViewSwitch.length == 1) {
            console.warn("mainWindow.popPreventViewSwitch called when nothing pushed")
            return
        }
        _rgPreventViewSwitch.pop()
    }

    /// @return true: View switches are not currently allowed
    function preventViewSwitch() {
        return _rgPreventViewSwitch[_rgPreventViewSwitch.length - 1]
    }

    function viewSwitch(currentToolbar) {
        toolDrawer.visible      = false
        toolDrawer.toolSource   = ""
        flightView.visible      = false
        planView.visible        = false
        toolbar.currentToolbar  = currentToolbar
    }

    function showFlyView() {
        if (!flightView.visible) {
            mainWindow.showPreFlightChecklistIfNeeded()
        }
        viewSwitch(toolbar.flyViewToolbar)
        flightView.visible = true
    }

    function showPlanView() {
        viewSwitch(toolbar.planViewToolbar)
        planView.visible = true
    }

    function showTool(toolTitle, toolSource, toolIcon) {
        toolDrawer.backIcon     = flightView.visible ? "/qmlimages/PaperPlane.svg" : "/qmlimages/Plan.svg"
        toolDrawer.toolTitle    = toolTitle
        toolDrawer.toolSource   = toolSource
        toolDrawer.toolIcon     = toolIcon
        toolDrawer.visible      = true
    }

    function showAnalyzeTool() {
        showTool(qsTr("Analyze Tools"), "AnalyzeView.qml", "/qmlimages/Analyze.svg")
    }

    function showSetupTool() {
        showTool(qsTr("Vehicle Setup"), "SetupView.qml", "/qmlimages/Quad.svg")      // same icon as in the tool menu
    }

    function showSettingsTool() {
        showTool(qsTr("Application Settings"), "AppSettings.qml", "/res/sliders.svg")    // same icon as in the tool menu (was the QGC logo)
    }

    //-------------------------------------------------------------------------
    //-- Global simple message dialog

    function showMessageDialog(dialogTitle, dialogText, buttons = StandardButton.Ok, acceptFunction = null) {
        simpleMessageDialogComponent.createObject(mainWindow, { title: dialogTitle, text: dialogText, buttons: buttons, acceptFunction: acceptFunction }).open()
    }

    // This variant is only meant to be called by QGCApplication
    function _showMessageDialog(dialogTitle, dialogText) {
        showMessageDialog(dialogTitle, dialogText)
    }

    Component {
        id: simpleMessageDialogComponent

        QGCSimpleMessageDialog {
        }
    }

    /// Saves main window position and size
    MainWindowSavedState {
        window: mainWindow
    }

    property bool _forceClose: false

    function finishCloseProcess() {
        _forceClose = true
        // For some reason on the Qml side Qt doesn't automatically disconnect a signal when an object is destroyed.
        // So we have to do it ourselves otherwise the signal flows through on app shutdown to an object which no longer exists.
        firstRunPromptManager.clearNextPromptSignal()
        QGroundControl.linkManager.shutdown()
        QGroundControl.videoManager.stopVideo();
        mainWindow.close()
    }

    // On attempting an application close we check for:
    //  Unsaved missions - then
    //  Pending parameter writes - then
    //  Active connections

    property string closeDialogTitle: qsTr("Close %1").arg(QGroundControl.appName)

    function checkForUnsavedMission() {
        if (globals.planMasterControllerPlanView && globals.planMasterControllerPlanView.dirty) {
            showMessageDialog(closeDialogTitle,
                              qsTr("You have a mission edit in progress which has not been saved/sent. If you close you will lose changes. Are you sure you want to close?"),
                              StandardButton.Yes | StandardButton.No,
                              function() { checkForPendingParameterWrites() })
        } else {
            checkForPendingParameterWrites()
        }
    }

    function checkForPendingParameterWrites() {
        for (var index=0; index<QGroundControl.multiVehicleManager.vehicles.count; index++) {
            if (QGroundControl.multiVehicleManager.vehicles.get(index).parameterManager.pendingWrites) {
                mainWindow.showMessageDialog(closeDialogTitle,
                    qsTr("You have pending parameter updates to a vehicle. If you close you will lose changes. Are you sure you want to close?"),
                    StandardButton.Yes | StandardButton.No,
                    function() { checkForActiveConnections() })
                return
            }
        }
        checkForActiveConnections()
    }

    function checkForActiveConnections() {
        if (QGroundControl.multiVehicleManager.activeVehicle) {
            mainWindow.showMessageDialog(closeDialogTitle,
                qsTr("There are still active connections to vehicles. Are you sure you want to exit?"),
                StandardButton.Yes | StandardButton.No,
                function() { finishCloseProcess() })
        } else {
            finishCloseProcess()
        }
    }

    onClosing: {
        if (!_forceClose) {
            close.accepted = false
            checkForUnsavedMission()
        }
    }

    //-------------------------------------------------------------------------
    /// Main, full window background (Fly View)
    background: Item {
        id:             rootBackground
        anchors.fill:   parent
    }

    //-------------------------------------------------------------------------
    /// Toolbar
    header: MainToolBar {
        id:         toolbar
        height:     ScreenTools.toolbarHeight
        visible:    !(QGroundControl.videoManager.fullScreen && flightView.visible)
    }

    footer: LogReplayStatusBar {
        visible: QGroundControl.settingsManager.flyViewSettings.showLogReplayStatusBar.rawValue
    }

    function showToolSelectDialog() {
        if (!mainWindow.preventViewSwitch()) {
            toolSelectDialogComponent.createObject(mainWindow).open()
        }
    }

    // Menu from the logo in the toolbar: a dark panel with the app's logo, name and version in a teal
    // header, then a tile per tool (Vehicle Setup: the drone, Application Settings: sliders, Analyze
    // Tools in Advanced Mode). Tap outside (or Back) to close. The version text keeps its hidden
    // functions: tap to switch Advanced Mode, press and hold to show touch areas.
    Component {
        id: toolSelectDialogComponent

        Popup {
            id:             toolSelectDialog
            parent:         Overlay.overlay
            anchors.centerIn: parent
            modal:          true
            dim:            true
            padding:        0
            closePolicy:    Popup.CloseOnPressOutside | Popup.CloseOnEscape
            onClosed:       destroy()

            property real _margins:     ScreenTools.defaultFontPixelWidth
            property real _tileWidth:   ScreenTools.defaultFontPixelWidth * 22
            property real _tileHeight:  ScreenTools.defaultFontPixelHeight * 5.5
            property real _iconSize:    ScreenTools.defaultFontPixelHeight * 2.2

            Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.35) }

            background: Rectangle {
                radius: ScreenTools.defaultFontPixelHeight * 0.6
                color:  Qt.rgba(0.05, 0.06, 0.07, 0.96)
            }

            contentItem: Column {
                // ---- Header: logo, name, version ----
                Rectangle {
                    width:  Math.max(tilesGrid.x + tilesGrid.width, headerRow.width + toolSelectDialog._margins * 2.4)
                    height: headerRow.height + ScreenTools.defaultFontPixelHeight * 0.8
                    radius: ScreenTools.defaultFontPixelHeight * 0.6
                    color:  "#003b4a"
                    Rectangle {     // square bottom corners
                        anchors.left:   parent.left
                        anchors.right:  parent.right
                        anchors.bottom: parent.bottom
                        height:         parent.radius
                        color:          parent.color
                    }

                    Row {
                        id:                     headerRow
                        x:                      toolSelectDialog._margins * 1.2
                        anchors.verticalCenter: parent.verticalCenter
                        spacing:                toolSelectDialog._margins

                        // The logo already has its own white outline, so it's shown as it is
                        Image {
                            anchors.verticalCenter: parent.verticalCenter
                            width:                  ScreenTools.defaultFontPixelHeight * 2
                            height:                 width
                            source:                 "/res/QGCLogoFull"
                            sourceSize.width:       width
                            fillMode:               Image.PreserveAspectFit
                            mipmap:                 true
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            QGCLabel {
                                // The app's display name (QGroundControl.appName is still "QGroundControl" internally)
                                text:               "SENTINELA QGC"
                                color:              "white"
                                font.bold:          true
                                font.letterSpacing: 1
                                font.pointSize:     ScreenTools.mediumFontPointSize
                            }
                            QGCLabel {
                                id:                 versionLabel
                                text:               QGroundControl.qgcVersion
                                color:              "#7fb6c1"
                                font.bold:          true
                                font.pointSize:     ScreenTools.smallFontPointSize

                            QGCMouseArea {
                                id:                 easterEggMouseArea
                                anchors.fill:       parent

                                onClicked: {
                                    if (mouse.modifiers & Qt.ControlModifier) {
                                        QGroundControl.corePlugin.showTouchAreas = !QGroundControl.corePlugin.showTouchAreas
                                        showTouchAreasNotification.open()
                                    } else if (ScreenTools.isMobile || mouse.modifiers & Qt.ShiftModifier) {
                                        if(!QGroundControl.corePlugin.showAdvancedUI) {
                                            advancedModeOnConfirmation.open()
                                        } else {
                                            advancedModeOffConfirmation.open()
                                        }
                                    }
                                }

                                // This allows you to change this on mobile
                                onPressAndHold: {
                                    QGroundControl.corePlugin.showTouchAreas = !QGroundControl.corePlugin.showTouchAreas
                                    showTouchAreasNotification.open()
                                }

                                MessageDialog {
                                    id:                 showTouchAreasNotification
                                    title:              qsTr("Debug Touch Areas")
                                    text:               qsTr("Touch Area display toggled")
                                    standardButtons:    StandardButton.Ok
                                }

                                MessageDialog {
                                    id:                 advancedModeOnConfirmation
                                    title:              qsTr("Advanced Mode")
                                    text:               QGroundControl.corePlugin.showAdvancedUIMessage
                                    standardButtons:    StandardButton.Yes | StandardButton.No
                                    onYes: {
                                        QGroundControl.corePlugin.showAdvancedUI = true
                                        advancedModeOnConfirmation.close()
                                    }
                                }

                                MessageDialog {
                                    id:                 advancedModeOffConfirmation
                                    title:              qsTr("Advanced Mode")
                                    text:               qsTr("Turn off Advanced Mode?")
                                    standardButtons:    StandardButton.Yes | StandardButton.No
                                    onYes: {
                                        QGroundControl.corePlugin.showAdvancedUI = false
                                        advancedModeOffConfirmation.close()
                                    }
                                }
                            }
                            }
                        }
                    }
                }

                // ---- Tool tiles ----
                Grid {
                    id:             tilesGrid
                    x:              toolSelectDialog._margins
                    topPadding:     toolSelectDialog._margins
                    bottomPadding:  toolSelectDialog._margins
                    rightPadding:   toolSelectDialog._margins
                    columns:        2
                    spacing:        toolSelectDialog._margins

                    Repeater {
                        // [title, icon, tool, visible]. The tool is a name, not a function: functions don't
                        // survive being put in a Repeater model (they arrive as undefined).
                        model: [
                            [ qsTr("Vehicle Setup"),        "/qmlimages/Quad.svg",      "setup",    true ],
                            [ qsTr("Application Settings"), "/res/sliders.svg",         "settings", !QGroundControl.corePlugin.options.combineSettingsAndSetup ],
                            [ qsTr("Analyze Tools"),        "/qmlimages/Analyze.svg",   "analyze",  QGroundControl.corePlugin.showAdvancedUI ]
                        ]

                        Rectangle {
                            width:          toolSelectDialog._tileWidth
                            height:         toolSelectDialog._tileHeight
                            visible:        modelData[3]
                            radius:         ScreenTools.defaultFontPixelHeight * 0.5
                            color:          tileMouse.pressed ? "#c2e76b" : "#2a2c2f"
                            border.color:   Qt.rgba(1, 1, 1, 0.06)
                            border.width:   1

                            Column {
                                anchors.centerIn:   parent
                                spacing:            ScreenTools.defaultFontPixelHeight * 0.4

                                QGCColoredImage {
                                    anchors.horizontalCenter:   parent.horizontalCenter
                                    width:                      toolSelectDialog._iconSize
                                    height:                     width
                                    sourceSize.height:          height
                                    source:                     modelData[1]
                                    color:                      tileMouse.pressed ? "#111111" : "white"
                                    fillMode:                   Image.PreserveAspectFit
                                    mipmap:                     true
                                }
                                QGCLabel {
                                    anchors.horizontalCenter:   parent.horizontalCenter
                                    text:                       modelData[0]
                                    color:                      tileMouse.pressed ? "#111111" : "white"
                                    font.bold:                  true
                                }
                            }

                            MouseArea {
                                id:             tileMouse
                                anchors.fill:   parent
                                onClicked: {
                                    if (mainWindow.preventViewSwitch()) {
                                        return
                                    }
                                    var tool = modelData[2]
                                    toolSelectDialog.close()
                                    if (tool === "setup") {
                                        mainWindow.showSetupTool()
                                    } else if (tool === "settings") {
                                        mainWindow.showSettingsTool()
                                    } else if (tool === "analyze") {
                                        mainWindow.showAnalyzeTool()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }


    // The fly view (video / map) extends up under the toolbar, which is semi-transparent there:
    // the window below the bar is not 16:9, so the video (Fit Width) lost a strip top and bottom;
    // with the full window it shows whole. The toolbar (window header) draws above it.
    FlyView {
        id:                 flightView
        anchors.fill:       parent
        anchors.topMargin:  -topOverlap
        topOverlap:         toolbar.visible ? toolbar.height : 0
    }

    PlanView {
        id:             planView
        anchors.fill:   parent
        visible:        false
    }

    Drawer {
        id:             toolDrawer
        width:          mainWindow.width
        height:         mainWindow.height
        edge:           Qt.LeftEdge
        dragMargin:     0
        closePolicy:    Drawer.NoAutoClose
        interactive:    false
        visible:        false

        property alias backIcon:    backIcon.source
        property alias toolTitle:   toolbarDrawerText.text
        property alias toolSource:  toolDrawerLoader.source
        property alias toolIcon:    toolIcon.source

        // Unload the loader only after closed, otherwise we will see a "blank" loader in the meantime
        onClosed: {
            toolDrawer.toolSource = ""
        }
        
        Rectangle {
            id:             toolDrawerToolbar
            anchors.left:   parent.left
            anchors.right:  parent.right
            anchors.top:    parent.top
            height:         ScreenTools.toolbarHeight
            color:          "#15171a"      // same as the main toolbar

            // Teal line at the bottom, as on the main toolbar
            Rectangle {
                anchors.left:   parent.left
                anchors.right:  parent.right
                anchors.bottom: parent.bottom
                height:         2
                color:          "#0f6275"
            }

            RowLayout {
                anchors.leftMargin: ScreenTools.defaultFontPixelWidth
                anchors.left:       parent.left
                anchors.top:        parent.top
                anchors.bottom:     parent.bottom
                spacing:            ScreenTools.defaultFontPixelWidth

                QGCColoredImage {
                    id:                     backIcon
                    width:                  ScreenTools.defaultFontPixelHeight * 2
                    height:                 ScreenTools.defaultFontPixelHeight * 2
                    fillMode:               Image.PreserveAspectFit
                    mipmap:                 true
                    color:                  qgcPal.text
                }

                QGCLabel {
                    id:     backTextLabel
                    text:   qsTr("Back")
                }

                QGCLabel {
                    font.pointSize: ScreenTools.largeFontPointSize
                    text:           "<"
                }

                QGCColoredImage {
                    id:                     toolIcon
                    width:                  ScreenTools.defaultFontPixelHeight * 2
                    height:                 ScreenTools.defaultFontPixelHeight * 2
                    fillMode:               Image.PreserveAspectFit
                    mipmap:                 true
                    color:                  qgcPal.text
                }

                QGCLabel {
                    id:             toolbarDrawerText
                    font.pointSize: ScreenTools.largeFontPointSize
                }
            }

            QGCMouseArea {
                anchors.top:        parent.top
                anchors.bottom:     parent.bottom
                x:                  parent.mapFromItem(backIcon, backIcon.x, backIcon.y).x
                width:              (backTextLabel.x + backTextLabel.width) - backIcon.x
                onClicked: {
                    toolDrawer.visible      = false
                }
            }
        }

        Loader {
            id:             toolDrawerLoader
            anchors.left:   parent.left
            anchors.right:  parent.right
            anchors.top:    toolDrawerToolbar.bottom
            anchors.bottom: parent.bottom

            Connections {
                target:                 toolDrawerLoader.item
                ignoreUnknownSignals:   true
                onPopout:               toolDrawer.visible = false
            }
        }
    }

    //-------------------------------------------------------------------------
    //-- Critical Vehicle Message Popup

    // Messages of severity Error and above from the vehicle (UASMessageHandler -> QGCApplication).
    // A banner under the toolbar and the camera pill, in the app's style: red header for Emergency /
    // Alert / Critical, orange for Error, with the level, the part of the drone that sent it and the
    // time. Messages that arrive together are kept ("1 of 3", arrows), repeats are counted ("×3").
    // Error-level messages fade after 10 s (they stay in the message list); Critical and above stay
    // until closed. In full-screen video only Emergency / Alert / Critical are shown.
    function showCriticalVehicleMessage(message, severity, compId, time) {
        if (severity === undefined) severity = 3
        if (compId === undefined)   compId = 1
        if (time === undefined)     time = ""
        if (QGroundControl.videoManager.fullScreen && severity > 2) {
            return      // Error level: toolbar message list only, don't cover the full-screen video
        }
        indicatorPopup.close()
        vehicleMessageBanner.addMessage(message, severity, compId, time)
    }

    Popup {
        id:             vehicleMessageBanner
        x:              Math.round((mainWindow.width - width) / 2)
        // Below the camera pill (top centre of the fly view); at the top in full-screen video. y counts from
        // the bottom of the toolbar (the window header).
        y:              QGroundControl.videoManager.fullScreen ? ScreenTools.defaultFontPixelHeight * 0.5
                                                               : ScreenTools.defaultFontPixelHeight * 3.6
        width:          Math.min(mainWindow.width * 0.46, ScreenTools.defaultFontPixelWidth * 70)
        padding:        0
        modal:          false
        focus:          false
        closePolicy:    Popup.NoAutoClose

        property var    _messages:  []      // { text, severity, compId, time, count }
        property int    _index:     0
        property var    _current:   _messages.length > 0 ? _messages[Math.min(_index, _messages.length - 1)] : null
        property bool   _critical:  !!_current && _current.severity <= 2
        property color  _color:     _critical ? "#ff6b5e" : "#ff9f43"
        readonly property int _errorFadeMs: 10000

        function addMessage(text, severity, compId, time) {
            // New array and entry objects on every change, so the bindings on _messages / _current update
            var list = _messages.slice()
            for (var i = 0; i < list.length; i++) {
                if (list[i].text === text && list[i].compId === compId) {
                    list[i] = { text: text, compId: compId, time: time,
                                severity: Math.min(list[i].severity, severity), count: list[i].count + 1 }
                    _messages = list
                    _index = i
                    _restartFade()
                    open()
                    return
                }
            }
            list.push({ text: text, severity: severity, compId: compId, time: time, count: 1 })
            _messages = list
            _index = list.length - 1        // show the newest
            _restartFade()
            open()
        }

        // Error-level messages fade on their own; anything Critical or above keeps the banner up
        function _restartFade() {
            fadeTimer.stop()
            fadeProgress.stop()
            var anyCritical = false
            for (var i = 0; i < _messages.length; i++) {
                if (_messages[i].severity <= 2) anyCritical = true
            }
            if (!anyCritical) {
                fadeBar.width = width
                fadeProgress.from = width
                fadeProgress.start()
                fadeTimer.start()
            }
        }

        function dismiss() {
            fadeTimer.stop()
            fadeProgress.stop()
            _messages = []
            _index = 0
            close()
        }

        function _levelName(severity) {
            switch (severity) {
            case 0:  return qsTr("EMERGENCY")
            case 1:  return qsTr("ALERT")
            case 2:  return qsTr("CRITICAL")
            default: return qsTr("ERROR")
            }
        }

        // MAVLink component ids of the parts on our drones
        function _sourceName(compId) {
            if (compId === 1)                       return qsTr("Flight controller")
            if (compId === 154 || (compId >= 171 && compId <= 175)) return qsTr("Gimbal")
            if (compId >= 100 && compId <= 105)     return qsTr("Camera")
            if (compId === 68)                      return qsTr("Herelink")
            if (compId === 191)                     return qsTr("Companion computer")
            return qsTr("Component %1").arg(compId)
        }

        Timer {
            id:             fadeTimer
            interval:       vehicleMessageBanner._errorFadeMs
            onTriggered:    vehicleMessageBanner.dismiss()
        }

        background: Rectangle {
            radius:         ScreenTools.defaultFontPixelHeight * 0.5
            color:          Qt.rgba(0.05, 0.06, 0.07, 0.92)
            border.color:   vehicleMessageBanner._color
            border.width:   Math.max(1, Math.round(ScreenTools.defaultFontPixelHeight * 0.08))
            clip:           true

            // Time left before an Error-level banner fades
            Rectangle {
                id:             fadeBar
                anchors.left:   parent.left
                anchors.bottom: parent.bottom
                height:         Math.max(2, Math.round(ScreenTools.defaultFontPixelHeight * 0.15))
                color:          vehicleMessageBanner._color
                opacity:        0.8
                visible:        fadeTimer.running
                NumberAnimation on width {
                    id:         fadeProgress
                    running:    false
                    to:         0
                    duration:   vehicleMessageBanner._errorFadeMs
                }
            }
        }

        contentItem: Column {
            readonly property real _pad: ScreenTools.defaultFontPixelWidth

            // Header: level · source · time, then "1 of 3" with arrows, then close
            Rectangle {
                width:  parent.width
                height: headerRow.height + ScreenTools.defaultFontPixelHeight * 0.35
                radius: ScreenTools.defaultFontPixelHeight * 0.5
                color:  vehicleMessageBanner._color
                Rectangle {     // square bottom corners
                    anchors.left:   parent.left
                    anchors.right:  parent.right
                    anchors.bottom: parent.bottom
                    height:         parent.radius
                    color:          parent.color
                }

                RowLayout {
                    id:                     headerRow
                    anchors.left:           parent.left
                    anchors.right:          parent.right
                    anchors.leftMargin:     ScreenTools.defaultFontPixelWidth
                    anchors.rightMargin:    ScreenTools.defaultFontPixelWidth
                    anchors.verticalCenter: parent.verticalCenter
                    spacing:                ScreenTools.defaultFontPixelWidth * 0.8

                    // Warning sign, drawn (the "⚠" character may be missing from the Android font)
                    Canvas {
                        id:         warnSign
                        width:      Math.round(ScreenTools.defaultFontPixelHeight * 0.8)
                        height:     Math.round(width * 0.9)
                        property color markColor: vehicleMessageBanner._color
                        onMarkColorChanged: requestPaint()
                        onPaint: {
                            var c = getContext("2d")
                            c.reset()
                            c.fillStyle = "#111111"
                            c.beginPath()
                            c.moveTo(width / 2, 0)
                            c.lineTo(width, height)
                            c.lineTo(0, height)
                            c.closePath()
                            c.fill()
                            c.fillStyle = markColor
                            c.fillRect(width * 0.44, height * 0.34, width * 0.12, height * 0.34)
                            c.fillRect(width * 0.44, height * 0.75, width * 0.12, height * 0.12)
                        }
                    }
                    QGCLabel {
                        text:               vehicleMessageBanner._current ? vehicleMessageBanner._levelName(vehicleMessageBanner._current.severity) : ""
                        color:              "#111111"
                        font.bold:          true
                        font.letterSpacing: 1
                        font.pointSize:     ScreenTools.smallFontPointSize
                    }
                    QGCLabel {
                        Layout.fillWidth:   true
                        elide:              Text.ElideRight
                        text:               vehicleMessageBanner._current ?
                                                "· " + vehicleMessageBanner._sourceName(vehicleMessageBanner._current.compId)
                                                + (vehicleMessageBanner._current.time !== "" ? " · " + vehicleMessageBanner._current.time : "") : ""
                        color:              Qt.rgba(0.07, 0.07, 0.07, 0.75)
                        font.pointSize:     ScreenTools.smallFontPointSize
                    }
                    QGCLabel {      // previous
                        visible:            vehicleMessageBanner._messages.length > 1
                        text:               "‹"
                        color:              "#111111"
                        opacity:            vehicleMessageBanner._index > 0 ? 1 : 0.35
                        font.bold:          true
                        font.pointSize:     ScreenTools.mediumFontPointSize
                        MouseArea {
                            anchors.fill:       parent
                            anchors.margins:    -ScreenTools.defaultFontPixelWidth
                            onClicked:          if (vehicleMessageBanner._index > 0) vehicleMessageBanner._index--
                        }
                    }
                    QGCLabel {
                        visible:            vehicleMessageBanner._messages.length > 1
                        text:               qsTr("%1 of %2").arg(vehicleMessageBanner._index + 1).arg(vehicleMessageBanner._messages.length)
                        color:              "#111111"
                        font.bold:          true
                        font.pointSize:     ScreenTools.smallFontPointSize
                    }
                    QGCLabel {      // next
                        visible:            vehicleMessageBanner._messages.length > 1
                        text:               "›"
                        color:              "#111111"
                        opacity:            vehicleMessageBanner._index < vehicleMessageBanner._messages.length - 1 ? 1 : 0.35
                        font.bold:          true
                        font.pointSize:     ScreenTools.mediumFontPointSize
                        MouseArea {
                            anchors.fill:       parent
                            anchors.margins:    -ScreenTools.defaultFontPixelWidth
                            onClicked:          if (vehicleMessageBanner._index < vehicleMessageBanner._messages.length - 1) vehicleMessageBanner._index++
                        }
                    }
                    Canvas {        // close: a drawn cross (the "✕" character may be missing from the Android font)
                        width:      Math.round(ScreenTools.defaultFontPixelHeight * 0.7)
                        height:     width
                        onPaint: {
                            var c = getContext("2d")
                            var lw = Math.max(2, width * 0.18)
                            c.reset()
                            c.strokeStyle = "#111111"
                            c.lineWidth = lw
                            c.lineCap = "round"
                            c.beginPath()
                            c.moveTo(lw, lw)
                            c.lineTo(width - lw, height - lw)
                            c.moveTo(width - lw, lw)
                            c.lineTo(lw, height - lw)
                            c.stroke()
                        }
                        MouseArea {
                            anchors.fill:       parent
                            anchors.margins:    -ScreenTools.defaultFontPixelWidth
                            onClicked:          vehicleMessageBanner.dismiss()
                        }
                    }
                }
            }

            // The message, with "×3" when it came more than once. Tap: open the message list.
            Item {
                width:  parent.width
                height: messageText.height + ScreenTools.defaultFontPixelHeight * 0.8

                QGCLabel {
                    id:                     messageText
                    anchors.left:           parent.left
                    anchors.right:          parent.right
                    anchors.leftMargin:     ScreenTools.defaultFontPixelWidth * 1.2
                    anchors.rightMargin:    ScreenTools.defaultFontPixelWidth * 1.2
                    anchors.verticalCenter: parent.verticalCenter
                    wrapMode:               Text.WordWrap
                    textFormat:             Text.StyledText
                    color:                  "white"
                    font.bold:              true
                    font.pointSize:         ScreenTools.mediumFontPointSize
                    text: {
                        var m = vehicleMessageBanner._current
                        if (!m) return ""
                        return m.text + (m.count > 1 ? "&nbsp;&nbsp;<font color='#bfc3c7'>×" + m.count + "</font>" : "")
                    }
                }

                MouseArea {
                    anchors.fill:   parent
                    enabled:        !QGroundControl.videoManager.fullScreen
                    onClicked: {
                        vehicleMessageBanner.dismiss()
                        toolbar.dropMessageIndicatorTool()
                    }
                }
            }
        }
    }

    //-------------------------------------------------------------------------
    //-- Indicator Popups

    function showIndicatorPopup(item, dropItem, dim = true) {
        indicatorPopup.currentIndicator = dropItem
        indicatorPopup.currentItem = item
        indicatorPopup.dim = dim
        indicatorPopup.open()
    }

    function hideIndicatorPopup() {
        indicatorPopup.close()
        indicatorPopup.currentItem = null
        indicatorPopup.currentIndicator = null
    }

    Popup {
        id:             indicatorPopup
        padding:        ScreenTools.defaultFontPixelWidth * 0.75
        modal:          true
        focus:          true
        dim:            false
        closePolicy:    Popup.CloseOnEscape | Popup.CloseOnPressOutside
        property var    currentItem:        null
        property var    currentIndicator:   null
        background: Rectangle {
            width:  loader.width
            height: loader.height
            color:  Qt.rgba(0,0,0,0)
        }
        Loader {
            id:             loader
            onLoaded: {
                var centerX = mainWindow.contentItem.mapFromItem(indicatorPopup.currentItem, 0, 0).x - (loader.width * 0.5)
                if((centerX + indicatorPopup.width) > (mainWindow.width - ScreenTools.defaultFontPixelWidth)) {
                    centerX = mainWindow.width - indicatorPopup.width - ScreenTools.defaultFontPixelWidth
                }
                indicatorPopup.x = centerX
            }
        }
        onOpened: {
            loader.sourceComponent = indicatorPopup.currentIndicator
        }
        onClosed: {
            loader.sourceComponent = null
            indicatorPopup.currentIndicator = null
        }
    }

    // We have to create the popup windows for the Analyze pages here so that the creation context is rooted
    // to mainWindow. Otherwise if they are rooted to the AnalyzeView itself they will die when the analyze viewSwitch
    // closes.

    function createrWindowedAnalyzePage(title, source) {
        var windowedPage = windowedAnalyzePage.createObject(mainWindow)
        windowedPage.title = title
        windowedPage.source = source
    }

    Component {
        id: windowedAnalyzePage

        Window {
            width:      ScreenTools.defaultFontPixelWidth  * 100
            height:     ScreenTools.defaultFontPixelHeight * 40
            visible:    true

            property alias source: loader.source

            Rectangle {
                color:          QGroundControl.globalPalette.window
                anchors.fill:   parent

                Loader {
                    id:             loader
                    anchors.fill:   parent
                    onLoaded:       item.popped = true
                }
            }

            onClosing: {
                visible = false
                source = ""
            }
        }
    }
}
