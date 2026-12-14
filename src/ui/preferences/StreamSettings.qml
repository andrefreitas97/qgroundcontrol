import QtQuick 2.11
import QtQuick.Controls 2.4
import QtQuick.Layouts 1.11

import QGroundControl 1.0
import QGroundControl.Controls 1.0
import QGroundControl.Palette 1.0
import QGroundControl.ScreenTools 1.0

// Laid out like the other Application Settings pages: centred column, teal section headers joined
// to grey boxes, labels on the left and fields on the right
Rectangle {
    id: root
    anchors.fill: parent
    anchors.margins: ScreenTools.defaultFontPixelWidth
    color: palette.window

    property var stream: QGroundControl.videoManager.shareManager
    property real margin: ScreenTools.defaultFontPixelWidth
    property real labelWidth: ScreenTools.defaultFontPixelWidth * 20
    property real columnWidth: Math.min(root.width - 2 * margin, ScreenTools.defaultFontPixelWidth * 72)
    // Server status, coloured like the NTRIP status (green connected, orange connecting)
    property string serverStatusText: stream.serverConnected ? qsTr("Connected")
                                    : stream.serverStarting ? stream.serverStatus
                                    : stream.serverEnabled ? qsTr("Connecting...")
                                    : stream.serverStatus === qsTr("Off") ? qsTr("Not connected") : stream.serverStatus
    property color serverStatusColor: stream.serverConnected ? palette.colorGreen
                                    : (stream.serverStarting || stream.serverEnabled) ? palette.colorOrange : palette.text
    property bool showPassword: false
    property bool serverSettingsEditable: false
    property bool takSettingsEditable: false
    property string passwordDraft: stream.savedPassword
    property var droneFamilies: {
        var ids = stream.availableDrones
        var families = []
        for (var i = 0; i < ids.length; i++) {
            var separator = ids[i].indexOf("-")
            var family = separator < 0 ? ids[i] : ids[i].substring(0, separator)
            if (families.indexOf(family) < 0) families.push(family)
        }
        return families
    }

    function idsInFamily(family) {
        var ids = stream.availableDrones
        var result = []
        for (var i = 0; i < ids.length; i++) {
            if (ids[i] === family || ids[i].indexOf(family + "-") === 0) result.push(ids[i])
        }
        return result
    }

    function familyFor(id) {
        var separator = id.indexOf("-")
        return separator < 0 ? id : id.substring(0, separator)
    }

    function restoreSelection() {
        var family = root.familyFor(stream.droneId)
        var familyIndex = root.droneFamilies.indexOf(family)
        if (familyIndex >= 0) {
            familyCombo.currentIndex = familyIndex + 1
            idCombo.currentIndex = root.idsInFamily(family).indexOf(stream.droneId) + 1
        } else if (stream.droneId.length === 0) {
            idCombo.currentIndex = 0
        }
    }

    function restoreInstitution() {
        institutionCombo.currentIndex = stream.institutionIds.indexOf(stream.institutionId) + 1
    }

    function refreshDrones() {
        if (stream.serverEnabled || serverAddress.text.trim().length === 0
                || serverEmail.text.trim().length === 0 || root.passwordDraft.length === 0) return
        stream.serverUrl = serverAddress.text.trim()
        stream.email = serverEmail.text.trim()
        stream.savedPassword = root.passwordDraft
        stream.loadAvailableDrones(root.passwordDraft)
    }

    function beginStream(screen) {
        sourceDialog.close()
        stream.serverUrl = serverAddress.text.trim()
        stream.email = serverEmail.text.trim()
        stream.savedPassword = root.passwordDraft
        root.serverSettingsEditable = false
        stream.startServer(root.passwordDraft, screen)
    }

    Component.onCompleted: {
        Qt.callLater(root.restoreInstitution)
        Qt.callLater(root.restoreSelection)
    }

    Connections {
        target: stream
        onAvailableDronesChanged: {
            Qt.callLater(root.restoreInstitution)
            Qt.callLater(root.restoreSelection)
        }
        onSettingsChanged: Qt.callLater(root.restoreSelection)
    }

    Timer {
        id: refreshDebounce
        interval: 600
        onTriggered: root.refreshDrones()
    }

    Timer {
        interval: 10000
        repeat: true
        triggeredOnStart: true
        running: root.visible && !stream.serverEnabled
                 && serverAddress.text.trim().length > 0
                 && serverEmail.text.trim().length > 0
                 && root.passwordDraft.length > 0
        onTriggered: root.refreshDrones()
    }

    QGCPalette { id: palette }

    Dialog {
        id: sourceDialog
        parent: root
        x: (root.width - width) / 2
        y: (root.height - height) / 2
        width: Math.min(root.width - 2 * margin, ScreenTools.defaultFontPixelWidth * 38)
        modal: true
        title: qsTr("Stream source")
        standardButtons: Dialog.Cancel

        ColumnLayout {
            width: parent.width
            spacing: margin
            QGCButton {
                Layout.fillWidth: true
                visible: stream.videoAvailable
                text: qsTr("Camera")
                onClicked: root.beginStream(false)
            }
            QGCButton {
                Layout.fillWidth: true
                text: qsTr("Screen")
                onClicked: root.beginStream(true)
            }
        }
    }

    QGCFlickable {
        anchors.fill: parent
        clip: true
        contentHeight: sections.height + 2 * margin
        contentWidth: Math.max(width, sections.width)

        ColumnLayout {
            id: sections
            x: Math.max(0, (root.width - width) / 2)
            y: margin
            width: root.columnWidth
            spacing: margin

            // ============================ Stream to server ============================
            SettingsSectionHeader {
                text: qsTr("Stream to server")
            }
            Rectangle {
                Layout.fillWidth: true
                color: palette.windowShade
                implicitHeight: serverColumn.implicitHeight + 2 * margin

                ColumnLayout {
                    id: serverColumn
                    anchors.fill: parent
                    anchors.margins: margin
                    spacing: margin / 2

                    QGCLabel {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: qsTr("Share QGC's current video feed with viewers on your server.")
                    }

                    // On / off, with the connection status
                    RowLayout {
                        Layout.fillWidth: true
                        QGCLabel {
                            Layout.preferredWidth: root.labelWidth
                            text: qsTr("Stream")
                        }
                        QGCSwitch {
                            checked: stream.serverEnabled || stream.serverStarting || sourceDialog.visible
                            enabled: true
                            onClicked: {
                                if (stream.serverEnabled || stream.serverStarting) stream.stopServer()
                                else sourceDialog.open()
                            }
                        }
                        QGCLabel {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: root.serverStatusText
                            color: root.serverStatusColor
                        }
                    }

                    // Unlock the server settings (only while not streaming)
                    QGCCheckBox {
                        text: qsTr("Own server")
                        checked: root.serverSettingsEditable
                        enabled: !stream.serverEnabled
                        onClicked: root.serverSettingsEditable = checked
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: margin
                        rowSpacing: margin / 2

                        QGCLabel { Layout.preferredWidth: root.labelWidth; text: qsTr("Server address") }
                        QGCTextField {
                            id: serverAddress
                            Layout.fillWidth: true
                            text: stream.serverUrl
                            enabled: root.serverSettingsEditable && !stream.serverEnabled
                            placeholderText: qsTr("https://dronestream.arditi.pt")
                            onEditingFinished: {
                                stream.serverUrl = text.trim()
                                refreshDebounce.restart()
                            }
                        }

                        QGCLabel { Layout.preferredWidth: root.labelWidth; text: qsTr("Email") }
                        QGCTextField {
                            id: serverEmail
                            Layout.fillWidth: true
                            text: stream.email
                            enabled: root.serverSettingsEditable && !stream.serverEnabled
                            inputMethodHints: Qt.ImhEmailCharactersOnly | Qt.ImhNoAutoUppercase
                            onEditingFinished: {
                                stream.email = text.trim()
                                refreshDebounce.restart()
                            }
                        }

                        QGCLabel { Layout.preferredWidth: root.labelWidth; text: qsTr("Password") }
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: serverPassword.implicitHeight
                            QGCTextField {
                                id: serverPassword
                                anchors.fill: parent
                                text: root.passwordDraft
                                echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                                enabled: root.serverSettingsEditable && !stream.serverEnabled
                                onTextChanged: {
                                    if (activeFocus && enabled) {
                                        root.passwordDraft = text
                                    }
                                }
                                onEditingFinished: {
                                    if (enabled) {
                                        root.passwordDraft = text
                                        stream.savedPassword = root.passwordDraft
                                        refreshDebounce.restart()
                                    }
                                }
                                onEnabledChanged: {
                                    if (enabled && !activeFocus) text = root.passwordDraft
                                }
                            }
                            Rectangle {
                                width: Math.max(44, serverPassword.height - 4)
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.right: parent.right
                                anchors.margins: 2
                                color: palette.textField
                                QGCColoredImage {
                                    width: 36
                                    height: 36
                                    anchors.centerIn: parent
                                    source: root.showPassword
                                            ? "qrc:/InstrumentValueIcons/view-hide.svg"
                                            : "qrc:/InstrumentValueIcons/view-show.svg"
                                    color: palette.textFieldText
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: root.showPassword = !root.showPassword
                                }
                            }
                        }

                        Item { width: 1; height: 1; visible: availableStatusLabel.visible }
                        QGCLabel {
                            id: availableStatusLabel
                            Layout.fillWidth: true
                            visible: text.length > 0
                            wrapMode: Text.WordWrap
                            text: stream.availableStatus
                        }

                        QGCLabel {
                            Layout.preferredWidth: root.labelWidth
                            visible: stream.superAdmin
                            text: qsTr("Institution")
                        }
                        QGCComboBox {
                            id: institutionCombo
                            Layout.fillWidth: true
                            visible: stream.superAdmin
                            enabled: root.serverSettingsEditable && !stream.serverEnabled
                                     && stream.institutionNames.length > 0
                            model: [qsTr("Select institution")].concat(stream.institutionNames)
                            onModelChanged: Qt.callLater(root.restoreInstitution)
                            onActivated: stream.selectInstitution(index > 0
                                    ? stream.institutionIds[index - 1] : "", root.passwordDraft)
                        }

                        QGCLabel { Layout.preferredWidth: root.labelWidth; text: qsTr("Drone family") }
                        QGCComboBox {
                            id: familyCombo
                            Layout.fillWidth: true
                            enabled: root.serverSettingsEditable && !stream.serverEnabled
                                     && root.droneFamilies.length > 0
                            model: [qsTr("Select family")].concat(root.droneFamilies)
                            onModelChanged: Qt.callLater(root.restoreSelection)
                            onActivated: stream.droneId = ""
                        }

                        QGCLabel { Layout.preferredWidth: root.labelWidth; text: qsTr("Drone ID") }
                        QGCComboBox {
                            id: idCombo
                            Layout.fillWidth: true
                            enabled: root.serverSettingsEditable && !stream.serverEnabled
                                     && familyCombo.currentIndex > 0
                            model: familyCombo.currentIndex > 0
                                   ? [qsTr("Select ID")].concat(root.idsInFamily(familyCombo.currentText))
                                   : [qsTr("Select ID")]
                            onModelChanged: Qt.callLater(root.restoreSelection)
                            onActivated: stream.droneId = index > 0 ? textAt(index) : ""
                        }
                    }
                }
            }

            // ================================== TAK ==================================
            Item { width: 1; height: margin }
            SettingsSectionHeader {
                text: qsTr("TAK")
            }
            Rectangle {
                Layout.fillWidth: true
                color: palette.windowShade
                implicitHeight: takColumn.implicitHeight + 2 * margin

                ColumnLayout {
                    id: takColumn
                    anchors.fill: parent
                    anchors.margins: margin
                    spacing: margin / 2

                    QGCLabel {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: qsTr("Send the aircraft position and QGC video to the TAK server.")
                    }

                    // Unlock the TAK settings (only while not sending)
                    QGCCheckBox {
                        text: qsTr("Edit TAK settings")
                        checked: root.takSettingsEditable
                        enabled: !stream.takEnabled
                        onClicked: root.takSettingsEditable = checked
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: margin
                        rowSpacing: margin / 2

                        QGCLabel { Layout.preferredWidth: root.labelWidth; text: qsTr("Video publishing address") }
                        QGCTextField {
                            id: takVideoAddress
                            Layout.fillWidth: true
                            text: stream.takVideoUrl
                            enabled: root.takSettingsEditable && !stream.takEnabled
                            placeholderText: qsTr("rtsp://video-host/path")
                            onEditingFinished: stream.takVideoUrl = text.trim()
                        }

                        QGCLabel { Layout.preferredWidth: root.labelWidth; text: qsTr("Certificates") }
                        RowLayout {
                            Layout.fillWidth: true
                            QGCButton {
                                text: qsTr("Import TAK certificates")
                                enabled: root.takSettingsEditable && !stream.takEnabled
                                onClicked: stream.importTakPackage()
                            }
                            QGCLabel {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: stream.takPackageName
                            }
                        }
                    }

                    QGCCheckBox {
                        text: qsTr("Send position and available video to TAK")
                        checked: stream.takEnabled
                        enabled: stream.takEnabled || (stream.takPackageReady
                                 && stream.droneId.length > 0)
                        onClicked: {
                            stream.takVideoUrl = takVideoAddress.text.trim()
                            stream.takEnabled = checked
                            if (checked) root.takSettingsEditable = false
                        }
                    }
                    QGCLabel {
                        Layout.fillWidth: true
                        visible: stream.takEnabled && text.length > 0
                        wrapMode: Text.WordWrap
                        text: stream.takStatus
                    }
                }
            }
        }
    }
}
