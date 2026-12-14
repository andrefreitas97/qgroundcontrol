/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick          2.12
import QtQuick.Layouts  1.2
import QtQuick.Controls 2.5
import QtQml            2.12

import QGroundControl.Templates     1.0 as T
import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Controllers   1.0
import QGroundControl.Palette       1.0
import QGroundControl.FlightMap     1.0
import QGroundControl               1.0

T.HorizontalFactValueGrid {
    id:                     _root
    Layout.preferredWidth:  topLayout.width
    Layout.preferredHeight: topLayout.height

    property bool   settingsUnlocked:       false

    property real   _margins:               ScreenTools.defaultFontPixelWidth / 2
    property int    _rowMax:                2
    property real   _rowButtonWidth:        ScreenTools.minTouchPixels
    property real   _rowButtonHeight:       ScreenTools.minTouchPixels / 2
    property real   _editButtonSpacing:     2
    // Cells: small dimmed label above a big value and a smaller unit, on the dark telemetry panel.
    // Each column keeps its width (it only grows, and shrinks back at most every 30 s), so the bar does
    // not shift sideways when a value gets a digit longer.
    property real   _cellPadding:           ScreenTools.defaultFontPixelWidth * 1.4
    property real   _minColumnWidth:        ScreenTools.defaultFontPixelWidth * 10
    property var    _rgFontSizes:           [ ScreenTools.defaultFontPointSize, ScreenTools.smallFontPointSize, ScreenTools.mediumFontPointSize, ScreenTools.largeFontPointSize ]
    property real   _valueFontSize:         _rgFontSizes[_root.fontSize]

    QGCPalette { id: qgcPal; colorGroupEnabled: enabled }

    ColumnLayout {
        id:         topLayout
        spacing:    0

        RowLayout {
            RowLayout {
                id:         labelValueColumnLayout
                spacing:    0

                Repeater {
                    model: _root.columns

                    Row {
                        id:         columnRow
                        property real colWidth:     _minColumnWidth
                        property var  lastShrink:   new Date().getTime()

                        function noteWidth(w) {
                            colWidth = Math.max(colWidth, w)
                            var now = new Date().getTime()
                            if (now - lastShrink > 30 * 1000) {
                                lastShrink = now
                                var widest = _minColumnWidth
                                for (var i = 0; i < cellRepeater.count; i++) {
                                    var cellItem = cellRepeater.itemAt(i)
                                    if (cellItem) widest = Math.max(widest, cellItem.naturalWidth)
                                }
                                colWidth = widest
                            }
                        }

                        Rectangle {     // divider between columns
                            visible:                index > 0
                            width:                  1
                            height:                 cellColumn.height * 0.85
                            anchors.verticalCenter: parent.verticalCenter
                            color:                  Qt.rgba(0.247, 0.561, 0.624, 0.55)     // teal divider, as in the tool strip
                        }

                        Column {
                            id:         cellColumn
                            spacing:    ScreenTools.defaultFontPixelHeight * 0.4

                            Repeater {
                                id:     cellRepeater
                                model:  object

                                Item {
                                    id:     cell
                                    property var instrumentValueData: object      // found by the edit click below

                                    readonly property var    _fact:         instrumentValueData.fact
                                    readonly property bool   _noValue:      !_fact || (typeof _fact.rawValue === "number" && isNaN(_fact.rawValue))
                                    readonly property bool   _hasRangeColor: instrumentValueData.isValidColor(instrumentValueData.currentColor)
                                    readonly property bool   _iconVisible:  instrumentValueData.rangeType === InstrumentValueData.IconSelectRange || instrumentValueData.icon
                                    readonly property real   naturalWidth:  Math.max(labelRow.implicitWidth, valueRow.implicitWidth) + _cellPadding * 2

                                    width:      columnRow.colWidth
                                    height:     labelRow.height + valueRow.height
                                    opacity:    instrumentValueData.currentOpacity

                                    onNaturalWidthChanged:  columnRow.noteWidth(naturalWidth)
                                    Component.onCompleted:  columnRow.noteWidth(naturalWidth)

                                    Row {       // label (or the cell's icon)
                                        id:         labelRow
                                        x:          _cellPadding
                                        spacing:    ScreenTools.defaultFontPixelWidth * 0.4

                                        QGCColoredImage {
                                            id:                 valueIcon
                                            height:             labelText.visible ? labelText.height : ScreenTools.defaultFontPixelHeight * 0.8
                                            width:              height
                                            sourceSize.height:  height
                                            fillMode:           Image.PreserveAspectFit
                                            mipmap:             true
                                            color:              cell._hasRangeColor ? instrumentValueData.currentColor : "#7fb6c1"
                                            visible:            cell._iconVisible
                                            source: {
                                                if (instrumentValueData.rangeType === InstrumentValueData.IconSelectRange) {
                                                    return instrumentValueData.currentIcon !== "" ? "/InstrumentValueIcons/" + instrumentValueData.currentIcon : ""
                                                }
                                                return instrumentValueData.icon ? "/InstrumentValueIcons/" + instrumentValueData.icon : ""
                                            }
                                        }
                                        QGCLabel {
                                            id:                 labelText
                                            visible:            !cell._iconVisible
                                            text:               instrumentValueData.text.toUpperCase()
                                            color:              cell._hasRangeColor ? instrumentValueData.currentColor : "#7fb6c1"
                                            font.pointSize:     ScreenTools.smallFontPointSize
                                            font.bold:          true
                                            font.letterSpacing: 0.8
                                        }
                                    }

                                    Row {       // value and unit
                                        id:             valueRow
                                        x:              _cellPadding
                                        anchors.top:    labelRow.bottom
                                        spacing:        ScreenTools.defaultFontPixelWidth * 0.4

                                        QGCLabel {
                                            id:             valueText
                                            // "—" when there is no value (e.g. a rangefinder without a reading)
                                            text:           cell._noValue ? "\u2014" : cell._fact.enumOrValueString
                                            color:          cell._hasRangeColor ? instrumentValueData.currentColor : "white"
                                            font.pointSize: _valueFontSize
                                            font.bold:      true
                                        }
                                        QGCLabel {
                                            visible:        !cell._noValue && instrumentValueData.showUnits && text !== ""
                                            text:           cell._fact ? cell._fact.units : ""
                                            color:          Qt.rgba(1, 1, 1, 0.7)
                                            font.pointSize: ScreenTools.smallFontPointSize
                                            anchors.baseline: valueText.baseline
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.bottomMargin:    1
                Layout.fillHeight:      true
                Layout.preferredWidth:  ScreenTools.minTouchPixels / 2
                spacing:                1
                visible:                settingsUnlocked
                enabled:                settingsUnlocked

                QGCButton {
                    Layout.fillHeight:      true
                    Layout.preferredHeight: ScreenTools.minTouchPixels
                    Layout.preferredWidth:  parent.width
                    text:                   qsTr("+")
                    enabled:                (_root.width + (2 * (_rowButtonWidth + _margins))) < screen.width
                    onClicked:              appendColumn()
                }

                QGCButton {
                    Layout.fillHeight:      true
                    Layout.preferredHeight: ScreenTools.minTouchPixels
                    Layout.preferredWidth:  parent.width
                    text:                   qsTr("-")
                    enabled:                _root.columns.count > 1
                    onClicked:              deleteLastColumn()
                }
            }
        }

        RowLayout {
            Layout.preferredHeight: ScreenTools.minTouchPixels / 2
            Layout.fillWidth:       true
            spacing:                1
            visible:                settingsUnlocked
            enabled:                settingsUnlocked

            QGCButton {
                Layout.fillWidth:       true
                Layout.preferredHeight: parent.height
                text:                   qsTr("+")
                enabled:                (_root.height + (2 * (_rowButtonHeight + _margins))) < (screen.height - ScreenTools.toolbarHeight)
                onClicked:              appendRow()
            }

            QGCButton {
                Layout.fillWidth:       true
                Layout.preferredHeight: parent.height
                text:                   qsTr("-")
                enabled:                _root.rowCount > 1
                onClicked:              deleteLastRow()
            }
        }
    }

    QGCMouseArea {
        x:          labelValueColumnLayout.x
        y:          labelValueColumnLayout.y
        width:      labelValueColumnLayout.width
        height:     labelValueColumnLayout.height
        visible:    settingsUnlocked
        cursorShape:Qt.PointingHandCursor

        property var mappedLabelValueColumnLayoutPosition: _root.mapFromItem(labelValueColumnLayout, labelValueColumnLayout.x, labelValueColumnLayout.y)

        onClicked: {
            // Down through column, cell list and cell to the item carrying instrumentValueData
            var item = labelValueColumnLayout.childAt(mouse.x, mouse.y)
            while (item && item.instrumentValueData === undefined) {
                var mapped = labelValueColumnLayout.mapToItem(item, mouse.x, mouse.y)
                item = item.childAt(mapped.x, mapped.y)
            }
            if (item) {
                valueEditDialog.createObject(mainWindow, { instrumentValueData: item.instrumentValueData }).open()
            }
        }
    }

    Component {
        id: valueEditDialog

        InstrumentValueEditDialog { }
    }
}
