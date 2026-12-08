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
    property string cfg_colorPaper: "#141820"
    property alias cfg_paperOpacity: paperField.value
    property string cfg_colorMode: "static"
    property bool cfg_adaptiveLocal: true

    property string cfg_fontFamily: "JetBrainsMono Nerd Font Mono"
    property int cfg_fontSize: 10
    property alias cfg_columns: columnsField.value
    property alias cfg_icon: iconBox.currentIndex
    property alias cfg_iconSize: iconSizeField.value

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
            colorValue: page.cfg_colorAccent
            colorPaper: page.cfg_colorPaper
            paperOpacity: page.cfg_paperOpacity
            onStylePicked: id => page.cfg_designStyle = id
        }

        SharedCfg.PaletteGallery {
            pluginId: "org.s1dd1.plainweather"
            colorMode: page.cfg_colorMode
            adaptiveLocal: page.cfg_adaptiveLocal
            onColorModePicked: modeId => page.cfg_colorMode = modeId
            onAdaptiveLocalToggled: local => page.cfg_adaptiveLocal = local
            currentColors: ({
                colorFg: page.cfg_colorFg,
                colorAccent: page.cfg_colorAccent,
                colorDim: page.cfg_colorDim,
                colorPaper: page.cfg_colorPaper
            })
            onPalettePicked: (id, colors) => {
                if (colors.colorFg !== undefined) page.cfg_colorFg = colors.colorFg
                if (colors.colorAccent !== undefined) page.cfg_colorAccent = colors.colorAccent
                if (colors.colorDim !== undefined) page.cfg_colorDim = colors.colorDim
                if (colors.colorPaper !== undefined) page.cfg_colorPaper = colors.colorPaper
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18nc("palette: colour of", "Main text:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_colorFg; onColorChanged: page.cfg_colorFg = color.toString() }

                Label { text: i18nc("palette: colour of", "Temperature:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_colorAccent; onColorChanged: page.cfg_colorAccent = color.toString() }

                Label { text: i18nc("palette: colour of", "Secondary:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_colorDim; onColorChanged: page.cfg_colorDim = color.toString() }

                Label { text: i18nc("palette: colour of", "Card backdrop:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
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
            title: i18nc("settings section", "Layout & Weather Icon")

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18n("Width, characters:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: columnsField; from: 10; to: 200 }

                Label { text: i18n("ASCII weather icon:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                ComboBox {
                    id: iconBox
                    model: [i18nc("icon placement", "none"), i18nc("icon placement", "on the left")]
                }

                Label { text: i18n("Icon pixel scale:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: iconSizeField; enabled: iconBox.currentIndex === 1; from: 3; to: 5 }
            }
        }
    }
}
