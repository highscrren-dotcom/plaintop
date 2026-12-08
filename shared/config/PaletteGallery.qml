import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

import "../Palettes.js" as Palettes
import "../AdaptiveColors.js" as AdaptiveColors

// Searchable 25-palette picker, color adaptation mode switcher, whole-desktop sync,
// and an optional expandable section for custom colors and backdrop opacity.
ConfigSection {
    id: gallery

    property string pluginId: "org.s1dd1.plaintop"
    property var currentColors: ({})
    property string colorMode: "static"
    property bool adaptiveLocal: true
    default property alias customContent: customCol.data

    signal palettePicked(string paletteId, var colors)
    signal colorModePicked(string modeId)
    signal adaptiveLocalToggled(bool local)

    title: i18nc("settings section", "Color Palette")
    subtitle: i18n("Choose a cohesive color scheme or customize individual colors below.")

    property string query: ""
    property string lastPickedId: ""
    property string broadcastMessage: ""
    property bool broadcastError: false

    function normColor(c) { return String(c || "").trim().toLowerCase() }

    function matchesPalette(p) {
        const target = Palettes.colorsFor(p.id, pluginId)
        for (const k in target) {
            if (!target.hasOwnProperty(k)) continue
            if (currentColors[k] === undefined) continue
            if (typeof target[k] === "number") continue
            if (normColor(currentColors[k]) !== normColor(target[k]))
                return false
        }
        return Object.keys(target).length > 0
    }

    readonly property var filtered: {
        const q = query.trim().toLowerCase()
        if (!q) return Palettes.LIST
        return Palettes.LIST.filter(p => p.title.toLowerCase().indexOf(q) >= 0
            || p.id.toLowerCase().indexOf(q) >= 0
            || String(p.note || "").toLowerCase().indexOf(q) >= 0)
    }

    readonly property string detectedId: {
        for (let i = 0; i < Palettes.LIST.length; i++) {
            if (matchesPalette(Palettes.LIST[i]))
                return Palettes.LIST[i].id
        }
        return ""
    }

    P5Support.DataSource {
        id: plasmaExec
        engine: "executable"
        interval: 0
        onNewData: function(source, data) {
            disconnectSource(source)
            const code = Number(data["exit code"])
            if (code === 0) {
                gallery.broadcastError = false
                gallery.broadcastMessage = i18n("Applied color settings to all active Plain widgets.")
            } else {
                const err = String(data.stderr || data.stdout || "").trim()
                gallery.broadcastError = true
                gallery.broadcastMessage = err.length > 0 ? err : i18n("Could not reach Plasma shell via DBus.")
            }
        }
    }

    function applyPaletteToAll(id) {
        const pal = id ? Palettes.byId(id) : null
        const widgetsMap = (pal && pal.widgets) ? pal.widgets : ({})
        const js = [
            "var widgetsMap = " + JSON.stringify(widgetsMap) + ";",
            "var modeVal = " + JSON.stringify(gallery.colorMode) + ";",
            "var localVal = " + (gallery.adaptiveLocal ? "true" : "false") + ";",
            "function patchList(widgets) {",
            "  for (var i = 0; i < widgets.length; i++) {",
            "    var w = widgets[i];",
            "    if (!w.type || w.type.indexOf('org.s1dd1.plain') !== 0) continue;",
            "    w.currentConfigGroup = ['General'];",
            "    w.writeConfig('colorMode', modeVal);",
            "    w.writeConfig('adaptiveLocal', localVal);",
            "    var cfg = widgetsMap[w.type];",
            "    if (cfg) {",
            "      for (var k in cfg) {",
            "        if (cfg.hasOwnProperty(k)) w.writeConfig(k, cfg[k]);",
            "      }",
            "    }",
            "    w.reloadConfig();",
            "  }",
            "}",
            "var ds = desktops(); for (var i = 0; i < ds.length; i++) patchList(ds[i].widgets());",
            "var ps = panels(); for (var j = 0; j < ps.length; j++) patchList(ps[j].widgets());"
        ].join("\n")
        const b64 = Qt.btoa(js)
        const py = "import base64,shutil,subprocess,sys;"
            + "s=base64.b64decode('" + b64 + "').decode();"
            + "cmd=shutil.which('qdbus6') or shutil.which('qdbus');"
            + "sys.exit('qdbus not found') if not cmd else None;"
            + "subprocess.run([cmd,'org.kde.plasmashell','/PlasmaShell','org.kde.PlasmaShell.evaluateScript',s],check=True)"
        plasmaExec.connectSource("python3 -c \"" + py + "\" # " + Date.now())
    }

    Label {
        text: i18n("Color Mode")
        font.weight: Font.DemiBold
    }

    GridLayout {
        Layout.fillWidth: true
        columns: gallery.width >= 540 ? 2 : 1
        columnSpacing: Kirigami.Units.smallSpacing
        rowSpacing: Kirigami.Units.smallSpacing

        Repeater {
            model: AdaptiveColors.MODES

            Rectangle {
                id: modeCard
                required property var modelData
                readonly property bool chosen: gallery.colorMode === modelData.id

                Layout.fillWidth: true
                implicitHeight: modeCol.implicitHeight + 16
                radius: Math.max(6, Kirigami.Units.cornerRadius)
                color: chosen
                    ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.14)
                    : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.04)
                border.width: chosen ? 2 : 1
                border.color: chosen
                    ? Kirigami.Theme.highlightColor
                    : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.14)

                ColumnLayout {
                    id: modeCol
                    anchors {
                        left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
                        leftMargin: 10; rightMargin: 10
                    }
                    spacing: 2

                    Label {
                        Layout.fillWidth: true
                        text: i18nc("color mode name", modeCard.modelData.name)
                        font.weight: modeCard.chosen ? Font.DemiBold : Font.Medium
                        elide: Text.ElideRight
                    }
                    Label {
                        Layout.fillWidth: true
                        text: i18nc("color mode hint", modeCard.modelData.hint)
                        font: Kirigami.Theme.smallFont
                        opacity: 0.72
                        wrapMode: Text.WordWrap
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: gallery.colorModePicked(modeCard.modelData.id)
                }
            }
        }
    }

    CheckBox {
        visible: gallery.colorMode !== "static"
        checked: gallery.adaptiveLocal
        text: i18n("Sample wallpaper patch directly behind each widget")
        onToggled: gallery.adaptiveLocalToggled(checked)
    }

    Label {
        Layout.fillWidth: true
        visible: gallery.colorMode === "wallpaper" || gallery.colorMode === "accent"
        text: i18n("Preset palettes below are stored for Manual Palette and Adaptive Contrast modes.")
        font: Kirigami.Theme.smallFont
        opacity: 0.72
        wrapMode: Text.WordWrap
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        TextField {
            id: searchField
            Layout.fillWidth: true
            placeholderText: i18n("Filter 25 palettes…")
            text: gallery.query
            onTextChanged: gallery.query = text
        }
        ToolButton {
            visible: gallery.query.length > 0
            icon.name: "edit-clear"
            onClicked: { searchField.text = ""; gallery.query = "" }
        }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: gallery.width >= 540 ? 2 : 1
        columnSpacing: Kirigami.Units.smallSpacing
        rowSpacing: Kirigami.Units.smallSpacing

        Repeater {
            model: gallery.filtered

            Rectangle {
                id: card
                required property var modelData
                readonly property bool chosen: gallery.detectedId === modelData.id

                Layout.fillWidth: true
                implicitHeight: row.implicitHeight + 14
                radius: Math.max(5, Kirigami.Units.cornerRadius)
                color: chosen
                    ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.14)
                    : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.04)
                border.width: chosen ? 2 : 1
                border.color: chosen
                    ? Kirigami.Theme.highlightColor
                    : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.14)

                RowLayout {
                    id: row
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        margins: 8
                    }
                    spacing: 8

                    // Compact 4-color swatch pill
                    Row {
                        spacing: 3
                        Repeater {
                            model: [
                                card.modelData.swatch.paper,
                                card.modelData.swatch.fg,
                                card.modelData.swatch.accent,
                                card.modelData.swatch.value
                            ]
                            Rectangle {
                                required property string modelData
                                width: 12; height: 18; radius: 3
                                color: modelData
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.25)
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        RowLayout {
                            Layout.fillWidth: true
                            Label {
                                text: card.modelData.title
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Label {
                                visible: card.chosen
                                text: "✓"
                                color: Kirigami.Theme.highlightColor
                                font.bold: true
                            }
                        }
                        Label {
                            visible: String(card.modelData.note || "").length > 0
                            text: String(card.modelData.note || "")
                            font: Kirigami.Theme.smallFont
                            opacity: 0.70
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        gallery.lastPickedId = card.modelData.id
                        gallery.palettePicked(card.modelData.id, Palettes.colorsFor(card.modelData.id, gallery.pluginId))
                    }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        Button {
            icon.name: "color-management"
            enabled: (gallery.colorMode !== "static" || gallery.lastPickedId.length > 0 || gallery.detectedId.length > 0)
            text: gallery.colorMode === "static" ? i18n("Apply palette to all Plain widgets") : i18n("Apply color mode & palette to all Plain widgets")
            onClicked: gallery.applyPaletteToAll(gallery.lastPickedId || gallery.detectedId)
        }
        Label {
            visible: gallery.detectedId.length === 0
            text: i18n("Custom palette")
            font: Kirigami.Theme.smallFont
            opacity: 0.68
        }
        Item { Layout.fillWidth: true }
    }

    Kirigami.InlineMessage {
        Layout.fillWidth: true
        visible: gallery.broadcastMessage.length > 0
        type: gallery.broadcastError ? Kirigami.MessageType.Warning : Kirigami.MessageType.Positive
        text: gallery.broadcastMessage
    }

    CollapsibleSection {
        Layout.fillWidth: true
        title: i18n("Custom Colors & Backdrop")
        summary: i18n("Fine-tune individual text, accent, and card colors")
        ColumnLayout {
            id: customCol
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
        }
    }
}
