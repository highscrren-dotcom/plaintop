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
    property string cfg_colorToday: "#8FB6E0"
    property string cfg_colorNote: "#8FB6E0"
    property string cfg_colorHoliday: "#C8A35A"
    property string cfg_colorPaper: "#141820"
    property alias cfg_paperOpacity: paperField.value
    property string cfg_colorMode: "static"
    property bool cfg_adaptiveLocal: true

    property string cfg_fontFamily: "JetBrainsMono Nerd Font Mono"
    property int cfg_fontSize: 10
    property alias cfg_cellWidth: cellField.value
    property alias cfg_weekNumbers: weekBox.checked
    property alias cfg_fillDays: fillBox.checked
    property alias cfg_weekendAccent: weekendBox.checked
    property int cfg_months: 3
    property int cfg_firstDay: 0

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
            colorValue: page.cfg_colorToday
            colorPaper: page.cfg_colorPaper
            paperOpacity: page.cfg_paperOpacity
            onStylePicked: id => page.cfg_designStyle = id
        }

        SharedCfg.PaletteGallery {
            pluginId: "org.s1dd1.plaincalendar"
            colorMode: page.cfg_colorMode
            adaptiveLocal: page.cfg_adaptiveLocal
            onColorModePicked: modeId => page.cfg_colorMode = modeId
            onAdaptiveLocalToggled: local => page.cfg_adaptiveLocal = local
            currentColors: ({
                colorFg: page.cfg_colorFg,
                colorAccent: page.cfg_colorAccent,
                colorDim: page.cfg_colorDim,
                colorToday: page.cfg_colorToday,
                colorNote: page.cfg_colorNote,
                colorHoliday: page.cfg_colorHoliday,
                colorPaper: page.cfg_colorPaper
            })
            onPalettePicked: (id, colors) => {
                if (colors.colorFg !== undefined) page.cfg_colorFg = colors.colorFg
                if (colors.colorAccent !== undefined) page.cfg_colorAccent = colors.colorAccent
                if (colors.colorDim !== undefined) page.cfg_colorDim = colors.colorDim
                if (colors.colorToday !== undefined) page.cfg_colorToday = colors.colorToday
                if (colors.colorNote !== undefined) page.cfg_colorNote = colors.colorNote
                if (colors.colorHoliday !== undefined) page.cfg_colorHoliday = colors.colorHoliday
                if (colors.colorPaper !== undefined) page.cfg_colorPaper = colors.colorPaper
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18nc("palette: colour of", "Main text:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_colorFg; onColorChanged: page.cfg_colorFg = color.toString() }

                Label { text: i18nc("palette: colour of", "Weekends & public holidays:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_colorAccent; onColorChanged: page.cfg_colorAccent = color.toString() }

                Label { text: i18nc("palette: colour of", "Secondary:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_colorDim; onColorChanged: page.cfg_colorDim = color.toString() }

                Label { text: i18nc("palette: colour of", "Today:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_colorToday; onColorChanged: page.cfg_colorToday = color.toString() }

                Label { text: i18nc("palette: colour of", "Days with entries:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_colorNote; onColorChanged: page.cfg_colorNote = color.toString() }

                Label { text: i18nc("palette: colour of", "Other holidays:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_colorHoliday; onColorChanged: page.cfg_colorHoliday = color.toString() }

                Label { text: i18nc("palette: colour of", "Card & popup sheet:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_colorPaper; onColorChanged: page.cfg_colorPaper = color.toString() }

                Label { text: i18n("Sheet / card opacity, %:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: paperField; from: 0; to: 100; stepSize: 5 }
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
            title: i18nc("settings section", "Calendar Grid")

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18n("Months:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                ComboBox {
                    model: [i18nc("how many months are shown", "one — the current"),
                            i18nc("how many months are shown", "three — the previous, the current and the next")]
                    currentIndex: page.cfg_months >= 3 ? 1 : 0
                    onActivated: page.cfg_months = currentIndex === 1 ? 3 : 1
                }

                Label { text: i18n("Week starts on:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                ComboBox {
                    model: [i18nc("first day of the week", "as the locale says"),
                            i18nc("first day of the week", "Monday"),
                            i18nc("first day of the week", "Sunday")]
                    currentIndex: page.cfg_firstDay === 1 ? 1 : (page.cfg_firstDay === 7 ? 2 : 0)
                    onActivated: page.cfg_firstDay = [0, 1, 7][currentIndex]
                }

                Label { text: i18n("Day cell, characters:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: cellField; from: 4; to: 8 }
            }

            CheckBox { id: weekBox; text: i18n("Show ISO week numbers in front of rows") }
            CheckBox { id: weekendBox; text: i18n("Highlight weekends in accent color") }
            CheckBox { id: fillBox; text: i18n("Fill empty leading/trailing cells with neighboring months") }
        }
    }
}
