/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick                  2.3
import QtQuick.Controls         1.2
import QtQuick.Controls.Styles  1.4

import QGroundControl.Palette       1.0
import QGroundControl.ScreenTools   1.0

Switch {
    id: _root
    QGCPalette { id:qgcPal; colorGroupEnabled: true }
    // SENTINELA style: rounded track, lime when on, dark knob on it; grey when off; faded when disabled
    style: SwitchStyle {
        groove:     Rectangle {
            implicitWidth:  ScreenTools.defaultFontPixelWidth * 5
            implicitHeight: ScreenTools.defaultFontPixelHeight * 1.05
            color:          control.checked ? "#c2e76b" : "#4a4d52"
            radius:         height / 2
            opacity:        control.enabled ? 1 : 0.4
        }
        handle:     Rectangle {
            implicitWidth:  ScreenTools.defaultFontPixelHeight * 1.05
            implicitHeight: implicitWidth
            radius:         width / 2
            color:          control.checked ? "#111111" : "#c8cbcf"
            border.color:   control.checked ? "#c2e76b" : "#4a4d52"
            border.width:   Math.max(2, Math.round(width * 0.12))
            opacity:        control.enabled ? 1 : 0.4
        }
    }
}
