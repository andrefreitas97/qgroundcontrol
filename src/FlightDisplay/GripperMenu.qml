
import QtQuick                  2.3
import QtQuick.Controls         1.2
import QtQuick.Dialogs          1.2
import QtQuick.Layouts          1.2

import QGroundControl                           1.0
import QGroundControl.ScreenTools               1.0
import QGroundControl.Controls                  1.0
import QGroundControl.Palette                   1.0
import QGroundControl.Vehicle                   1.0

// Gripper actions, opened from the Payloads button only when the gripper position is unknown (when the
// drone's servo output shows it closed or open, the button goes straight to Release or Grab). The choice
// is then confirmed on the slide-to-confirm bar, which says what it will do (GuidedActionsController).
Component {
    id: messageDialogComponent
    QGCPopupDialog {
        title:      qsTr("Gripper")
        buttons:    StandardButton.Close

        property var  acceptFunction:     null

        readonly property real _buttonWidth:    ScreenTools.defaultFontPixelWidth * 15
        readonly property real _buttonHeight:   ScreenTools.defaultFontPixelHeight * 5.5
        readonly property real _iconSize:       ScreenTools.defaultFontPixelHeight * 2.2

        onRejected:{
            _guidedController._gripperFunction = Vehicle.Invalid_option
            _guidedController.closeAll()
            close()
        }

        onAccepted: {
            if (acceptFunction) {
                _guidedController._gripperFunction = Vehicle.Invalid_option
                close()
            }
        }

        RowLayout {
            spacing: ScreenTools.defaultFontPixelWidth

            Repeater {
                // [action, label, icon]: both are confirmed on the slide-to-confirm bar
                model: [
                    [Vehicle.Gripper_grab,    qsTr("Grab"),    "/res/GripperGrab.svg"],
                    [Vehicle.Gripper_release, qsTr("Release"), "/res/GripperRelease.svg"]
                ]

                Rectangle {
                    Layout.preferredWidth:  _buttonWidth
                    Layout.preferredHeight: _buttonHeight
                    radius:                 ScreenTools.defaultFontPixelHeight * 0.4
                    color:                  mouseArea.pressed ? Qt.rgba(1, 1, 1, 0.14) : "#2c2e31"
                    border.width:           1
                    border.color:           "#3c3f43"

                    Column {
                        anchors.centerIn:   parent
                        spacing:            ScreenTools.defaultFontPixelHeight * 0.2

                        QGCColoredImage {
                            anchors.horizontalCenter:   parent.horizontalCenter
                            width:                      _iconSize
                            height:                     _iconSize
                            sourceSize.height:          _iconSize
                            fillMode:                   Image.PreserveAspectFit
                            source:                     modelData[2]
                            color:                      "white"
                        }
                        QGCLabel {
                            anchors.horizontalCenter:   parent.horizontalCenter
                            text:                       modelData[1]
                            color:                      "white"
                            font.bold:                  true
                            font.pointSize:             ScreenTools.mediumFontPointSize
                        }
                        QGCLabel {
                            anchors.horizontalCenter:   parent.horizontalCenter
                            text:                       qsTr("Slide to confirm")
                            color:                      Qt.rgba(1, 1, 1, 0.75)
                            font.pointSize:             ScreenTools.smallFontPointSize
                        }
                    }

                    MouseArea {
                        id:             mouseArea
                        anchors.fill:   parent
                        onClicked: {
                            _guidedController.setGripperFunction(modelData[0])
                            close()
                        }
                    }
                }
            }
        }
    }
}
