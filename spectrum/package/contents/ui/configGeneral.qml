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
    property string cfg_color: "#C8CCD4"
    property string cfg_colorHigh: ""
    property string cfg_colorPaper: "#141820"
    property alias cfg_paperOpacity: paperField.value
    property alias cfg_opacityPercent: opacityField.value
    property string cfg_colorMode: "static"
    property bool cfg_adaptiveLocal: true

    property alias cfg_layout: layoutBox.currentIndex
    property alias cfg_bars: barsField.value
    property alias cfg_radius: radiusField.value
    property alias cfg_span: spanField.value
    property alias cfg_startAngle: startField.value
    property alias cfg_spacing: spacingField.value
    property alias cfg_thickness: thicknessField.value
    property alias cfg_minLength: minLenField.value
    property alias cfg_maxLength: maxLenField.value
    property alias cfg_growth: growthBox.currentIndex
    property alias cfg_mirror: mirrorBox.checked
    property alias cfg_reverse: reverseBox.checked
    property alias cfg_monoSpectrum: monoBox.checked
    property alias cfg_element: elementBox.currentIndex
    property alias cfg_blockSize: blockSizeField.value
    property alias cfg_blockGap: blockGapField.value
    property alias cfg_rounded: roundedBox.checked
    property alias cfg_guide: guideBox.checked

    property string cfg_renderProfile: "smooth"
    property alias cfg_dataRate: rateField.value
    property alias cfg_smoothMs: smoothField.value
    property alias cfg_hideWhenQuiet: quietBox.checked
    property alias cfg_quietThreshold: quietLevelField.value
    property alias cfg_quietDelayMs: quietDelayField.value
    property alias cfg_fadeMs: fadeField.value
    property alias cfg_idleRate: idleRateField.value

    readonly property bool ring: layoutBox.currentIndex === 0

    function applyShapePreset(kind) {
        if (kind === "ring") {
            layoutBox.currentIndex = 0; radiusField.value = 360; spanField.value = 360; startField.value = 0
            barsField.value = 160; thicknessField.value = 5; minLenField.value = 10; maxLenField.value = 170
            growthBox.currentIndex = 0; elementBox.currentIndex = 0; roundedBox.checked = false; guideBox.checked = false
        } else if (kind === "arc") {
            layoutBox.currentIndex = 0; radiusField.value = 240; spanField.value = 210; startField.value = 255
            barsField.value = 96; thicknessField.value = 4; minLenField.value = 4; maxLenField.value = 95
            growthBox.currentIndex = 0; elementBox.currentIndex = 0; roundedBox.checked = true; guideBox.checked = true
        } else if (kind === "line") {
            layoutBox.currentIndex = 1; barsField.value = 64; spacingField.value = 3; thicknessField.value = 6
            minLenField.value = 4; maxLenField.value = 120; growthBox.currentIndex = 0
            elementBox.currentIndex = 0; roundedBox.checked = true
        } else if (kind === "led") {
            layoutBox.currentIndex = 1; barsField.value = 48; spacingField.value = 4; thicknessField.value = 8
            minLenField.value = 6; maxLenField.value = 110; growthBox.currentIndex = 0
            elementBox.currentIndex = 1; blockSizeField.value = 6; blockGapField.value = 3; roundedBox.checked = false
        }
    }

    function applyProfile(name) {
        cfg_renderProfile = name
        if (name === "eco") {
            rateField.value = 15; idleRateField.value = 2; smoothField.value = 110
        } else if (name === "balanced") {
            rateField.value = 24; idleRateField.value = 3; smoothField.value = 80
        } else {
            rateField.value = 30; idleRateField.value = 4; smoothField.value = 70
        }
    }

    ColumnLayout {
        anchors {
            left: parent.left
            right: parent.right
        }
        spacing: Kirigami.Units.largeSpacing

        SharedCfg.StyleGallery {
            selectedStyle: page.cfg_designStyle
            colorFg: page.cfg_color
            colorAccent: page.cfg_colorHigh.length > 0 ? page.cfg_colorHigh : page.cfg_color
            colorDim: "#6B7280"
            colorValue: page.cfg_color
            colorPaper: page.cfg_colorPaper
            paperOpacity: page.cfg_paperOpacity
            onStylePicked: id => page.cfg_designStyle = id
        }

        SharedCfg.PaletteGallery {
            pluginId: "org.s1dd1.plainspectrum"
            colorMode: page.cfg_colorMode
            adaptiveLocal: page.cfg_adaptiveLocal
            onColorModePicked: modeId => page.cfg_colorMode = modeId
            onAdaptiveLocalToggled: local => page.cfg_adaptiveLocal = local
            currentColors: ({
                color: page.cfg_color,
                colorHigh: page.cfg_colorHigh,
                colorPaper: page.cfg_colorPaper
            })
            onPalettePicked: (id, colors) => {
                if (colors.color !== undefined) page.cfg_color = colors.color
                if (colors.colorHigh !== undefined) page.cfg_colorHigh = colors.colorHigh
                if (colors.opacityPercent !== undefined) page.cfg_opacityPercent = colors.opacityPercent
                if (colors.colorPaper !== undefined) page.cfg_colorPaper = colors.colorPaper
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18n("Primary bar color:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_color; onColorChanged: page.cfg_color = color.toString() }

                Label { text: i18n("High-frequency color:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                RowLayout {
                    KQuickControls.ColorButton {
                        id: colorHighButton
                        enabled: highEnabled.checked
                        color: page.cfg_colorHigh.length > 0 ? page.cfg_colorHigh : page.cfg_color
                        onColorChanged: if (highEnabled.checked) page.cfg_colorHigh = color.toString()
                    }
                    CheckBox {
                        id: highEnabled
                        text: i18nc("high-frequency colour", "custom gradient")
                        checked: page.cfg_colorHigh.length > 0
                        onToggled: page.cfg_colorHigh = checked ? colorHighButton.color.toString() : ""
                    }
                }

                Label { text: i18n("Bar opacity, %:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: opacityField; from: 10; to: 100; stepSize: 5 }

                Label { text: i18nc("palette: colour of", "Card / disc backdrop:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_colorPaper; onColorChanged: page.cfg_colorPaper = color.toString() }

                Label { text: i18n("Backdrop opacity, %:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: paperField; from: 0; to: 100 }
            }
        }

        SharedCfg.ConfigSection {
            title: i18nc("settings section", "Shape Presets & Geometry")
            subtitle: i18n("Start from a preset shape or fine-tune geometry manually.")

            Flow {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Button { icon.name: "draw-ellipse"; text: i18n("Classic Ring"); onClicked: page.applyShapePreset("ring") }
                Button { icon.name: "draw-arc"; text: i18n("Minimal Arc"); onClicked: page.applyShapePreset("arc") }
                Button { icon.name: "align-vertical-bottom"; text: i18n("Bottom Equalizer"); onClicked: page.applyShapePreset("line") }
                Button { icon.name: "view-grid"; text: i18n("LED Blocks"); onClicked: page.applyShapePreset("led") }
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18n("Layout:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                ComboBox { id: layoutBox; model: [i18nc("layout", "Ring"), i18nc("layout", "Line")] }

                Label { text: i18n("Bars:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: barsField; from: 8; to: 512; stepSize: 8 }

                Label { visible: page.ring; text: i18n("Radius, px:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: radiusField; visible: page.ring; from: 20; to: 2000; stepSize: 10 }

                Label { visible: page.ring; text: i18n("Span, °:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: spanField; visible: page.ring; from: 30; to: 360; stepSize: 5 }

                Label { visible: page.ring; text: i18n("Start angle, °:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: startField; visible: page.ring; from: 0; to: 359; stepSize: 5 }

                Label { visible: !page.ring; text: i18n("Gap between bars, px:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: spacingField; visible: !page.ring; from: 0; to: 60 }

                Label { text: i18n("Bar thickness, px:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: thicknessField; from: 1; to: 60 }

                Label { text: i18n("Length at silence, px:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: minLenField; from: 0; to: 400; stepSize: 2 }

                Label { text: i18n("Extra length at peak, px:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: maxLenField; from: 10; to: 1000; stepSize: 10 }

                Label { text: i18n("Growth:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                ComboBox {
                    id: growthBox
                    model: page.ring
                        ? [i18nc("growth", "outward"), i18nc("growth", "inward"), i18nc("growth", "both ways")]
                        : [i18nc("growth", "up"), i18nc("growth", "down"), i18nc("growth", "both ways")]
                }

                Label { text: i18n("Element:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                ComboBox { id: elementBox; model: [i18nc("element shape", "Solid bar"), i18nc("element shape", "Segmented blocks")] }

                Label { visible: elementBox.currentIndex === 1; text: i18n("Block height, px:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: blockSizeField; visible: elementBox.currentIndex === 1; from: 2; to: 40 }

                Label { visible: elementBox.currentIndex === 1; text: i18n("Block gap, px:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: blockGapField; visible: elementBox.currentIndex === 1; from: 0; to: 40 }
            }

            CheckBox { id: roundedBox; text: i18n("Rounded bar ends") }
            CheckBox { id: guideBox; visible: page.ring; text: i18n("Thin guide circle under bars") }
            CheckBox { id: mirrorBox; text: i18n("Mirror bands symmetrically around center") }
            CheckBox { id: reverseBox; text: i18n("Reverse band direction") }
            CheckBox { id: monoBox; text: i18n("Average left and right channels into one low-to-high sweep") }
        }

        SharedCfg.ConfigSection {
            title: i18nc("settings section", "Performance & Silence")

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Label { text: i18n("Frame profile:") }
                Button {
                    text: i18n("Eco (15 FPS)")
                    highlighted: page.cfg_renderProfile === "eco"
                    onClicked: page.applyProfile("eco")
                }
                Button {
                    text: i18n("Balanced (24 FPS)")
                    highlighted: page.cfg_renderProfile === "balanced"
                    onClicked: page.applyProfile("balanced")
                }
                Button {
                    text: i18n("Smooth (30 FPS)")
                    highlighted: page.cfg_renderProfile === "smooth"
                    onClicked: page.applyProfile("smooth")
                }
            }

            CheckBox { id: quietBox; text: i18n("Fade out cleanly when no audio is playing") }

            SharedCfg.CollapsibleSection {
                title: i18n("Fine-tune Dynamics & Silence Timers")
                summary: i18n("FPS, smoothing, and fade-out thresholds")

                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: Kirigami.Units.largeSpacing
                    rowSpacing: Kirigami.Units.smallSpacing

                    Label { text: i18n("Data frames per second:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                    SpinBox { id: rateField; from: 5; to: 60; stepSize: 5 }

                    Label { text: i18n("Bar smoothing, ms:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                    SpinBox { id: smoothField; from: 0; to: 400; stepSize: 10 }

                    Label { text: i18n("Silence threshold, %:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                    SpinBox { id: quietLevelField; enabled: quietBox.checked; from: 0; to: 50 }

                    Label { text: i18n("Wait before hiding, ms:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                    SpinBox { id: quietDelayField; enabled: quietBox.checked; from: 100; to: 10000; stepSize: 100 }

                    Label { text: i18n("Fade duration, ms:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                    SpinBox { id: fadeField; enabled: quietBox.checked; from: 0; to: 3000; stepSize: 50 }

                    Label { text: i18n("Idle polls per second:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                    SpinBox { id: idleRateField; enabled: quietBox.checked; from: 1; to: 30 }
                }
            }
        }
    }
}
