import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.kquickcontrols as KQuickControls

import "config" as SharedCfg

KCM.SimpleKCM {
    id: page

    property string cfg_designStyle: "plainext"
    property string cfg_colorFg: "#C8CCD4"
    property string cfg_colorAccent: "#E05561"
    property string cfg_colorDim: "#6B7280"
    property string cfg_colorValue: "#8FB6E0"
    property string cfg_colorPaper: "#141820"
    property alias cfg_paperOpacity: paperField.value
    property string cfg_colorMode: "static"
    property bool cfg_adaptiveLocal: true

    property string cfg_fontFamily: "JetBrainsMono Nerd Font Mono"
    property int cfg_fontSize: 10

    property alias cfg_widgetWidth: widthField.value
    property alias cfg_widgetHeight: heightField.value
    property alias cfg_padLeft: padLeftField.value
    property alias cfg_padTop: padTopField.value
    property alias cfg_secondColumn: columnField.value

    property alias cfg_barWidth: barWidthField.value
    property alias cfg_barFill: barFillField.text
    property alias cfg_barEmpty: barEmptyField.text
    property alias cfg_separatorChar: sepCharField.text
    property alias cfg_separatorWidth: sepWidthField.value
    property alias cfg_sparkGlyphs: sparkField.text
    property alias cfg_updateInterval: intervalField.value
    property alias cfg_processInterval: processField.value

    ColumnLayout {
        anchors {
            left: parent.left
            right: parent.right
        }
        spacing: Kirigami.Units.largeSpacing

        SharedCfg.StyleGallery {
            selectedStyle: page.cfg_designStyle
            colorFg: page.cfg_colorFg
            colorAccent: page.cfg_colorAccent
            colorDim: page.cfg_colorDim
            colorValue: page.cfg_colorValue
            colorPaper: page.cfg_colorPaper
            paperOpacity: page.cfg_paperOpacity
            onStylePicked: id => page.cfg_designStyle = id
        }

        SharedCfg.PaletteGallery {
            pluginId: "org.s1dd1.plaintop"
            colorMode: page.cfg_colorMode
            adaptiveLocal: page.cfg_adaptiveLocal
            onColorModePicked: modeId => page.cfg_colorMode = modeId
            onAdaptiveLocalToggled: local => page.cfg_adaptiveLocal = local
            currentColors: ({
                colorFg: page.cfg_colorFg,
                colorAccent: page.cfg_colorAccent,
                colorDim: page.cfg_colorDim,
                colorValue: page.cfg_colorValue,
                colorPaper: page.cfg_colorPaper
            })
            onPalettePicked: (id, colors) => {
                if (colors.colorFg !== undefined) page.cfg_colorFg = colors.colorFg
                if (colors.colorAccent !== undefined) page.cfg_colorAccent = colors.colorAccent
                if (colors.colorDim !== undefined) page.cfg_colorDim = colors.colorDim
                if (colors.colorValue !== undefined) page.cfg_colorValue = colors.colorValue
                if (colors.colorPaper !== undefined) page.cfg_colorPaper = colors.colorPaper
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18nc("palette: colour of", "Main text:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_colorFg; onColorChanged: page.cfg_colorFg = color.toString() }

                Label { text: i18nc("palette: colour of", "Header and clock:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_colorAccent; onColorChanged: page.cfg_colorAccent = color.toString() }

                Label { text: i18nc("palette: colour of", "Secondary:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_colorDim; onColorChanged: page.cfg_colorDim = color.toString() }

                Label { text: i18nc("palette: colour of", "Values:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_colorValue; onColorChanged: page.cfg_colorValue = color.toString() }

                Label { text: i18nc("palette: colour of", "Card / menu backdrop:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_colorPaper; onColorChanged: page.cfg_colorPaper = color.toString() }

                Label { text: i18n("Backdrop opacity, %:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: paperField; from: 0; to: 100 }
            }
        }

        SharedCfg.FontPicker {
            family: page.cfg_fontFamily
            pointSize: page.cfg_fontSize
            samplePaper: page.cfg_colorPaper
            sampleFg: page.cfg_colorFg
            sampleAccent: page.cfg_colorAccent
            onFamilyEdited: f => page.cfg_fontFamily = f
            onSizeEdited: s => page.cfg_fontSize = s
        }

        SharedCfg.ConfigSection {
            title: i18nc("settings section", "Layout & Dimensions")

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18n("Width, px:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: widthField; from: 100; to: 2000; stepSize: 8 }

                Label { text: i18n("Height, px:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: heightField; from: 100; to: 2000; stepSize: 8 }

                Label { text: i18n("Left padding, px:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: padLeftField; from: 0; to: 500; stepSize: 4 }

                Label { text: i18n("Top padding, px:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: padTopField; from: 0; to: 500; stepSize: 4 }

                Label { text: i18n("Second column at, px:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: columnField; from: 0; to: 2000; stepSize: 8 }
            }

            Label {
                text: i18n("Where the second column starts; 0 is half the width. Assign a block to column 2 on the Blocks page.")
                opacity: 0.7
                font: Kirigami.Theme.smallFont
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
        }

        SharedCfg.CollapsibleSection {
            title: i18nc("settings section", "Bars, Separators & Refresh")
            summary: i18n("Text glyphs, sparklines, and sensor polling rates")

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18n("Bar width, characters:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: barWidthField; from: 4; to: 60 }

                Label { text: i18n("Bar characters:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                RowLayout {
                    TextField { id: barFillField; Layout.preferredWidth: Kirigami.Units.gridUnit * 3; maximumLength: 2; placeholderText: "/" }
                    TextField { id: barEmptyField; Layout.preferredWidth: Kirigami.Units.gridUnit * 4; maximumLength: 2; placeholderText: i18nc("placeholder: the empty part of a bar is a space", "space") }
                }

                Label { text: i18n("Separator:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                RowLayout {
                    TextField { id: sepCharField; Layout.preferredWidth: Kirigami.Units.gridUnit * 3; maximumLength: 2; placeholderText: "-" }
                    SpinBox { id: sepWidthField; from: 1; to: 200 }
                }

                Label { text: i18n("Sparkline glyphs:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                TextField { id: sparkField; Layout.fillWidth: true; placeholderText: "▁▂▃▄▅▆▇█" }

                Label { text: i18n("Interval, ms:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: intervalField; from: 200; to: 10000; stepSize: 100 }

                Label { text: i18n("Top processes, every … s:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: processField; from: 2; to: 60 }
            }

            Label {
                text: i18n("The process list is the most expensive collector: every 2 s uses about 3% of a core, every 10 s about 1.3%.")
                opacity: 0.7
                font: Kirigami.Theme.smallFont
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
        }
    }
}
