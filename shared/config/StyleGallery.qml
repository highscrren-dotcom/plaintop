import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

import ".." as Shared
import "../Styles.js" as Styles

// Gallery of all 11 unified visual styles with live miniature previews
// and one-click synchronization across every Plain widget on the desktop.
ConfigSection {
    id: gallery

    property string selectedStyle: "plainext"
    property color colorFg: "#C8CCD4"
    property color colorAccent: "#E05561"
    property color colorDim: "#6B7280"
    property color colorValue: "#8FB6E0"
    property color colorPaper: "#141820"
    property int paperOpacity: 94

    signal stylePicked(string styleId)

    title: i18nc("settings section", "Visual Design Style")
    subtitle: i18n("11 unified looks shared across Monitor, Spectrum, Player, Weather, and Calendar.")

    property string broadcastMessage: ""
    property bool broadcastError: false

    P5Support.DataSource {
        id: plasmaExec
        engine: "executable"
        interval: 0
        onNewData: function(source, data) {
            disconnectSource(source)
            const code = Number(data["exit code"])
            if (code === 0) {
                gallery.broadcastError = false
                gallery.broadcastMessage = i18n("Applied \"%1\" to all active Plain widgets.",
                                                i18nc("design style name", Styles.get(gallery.selectedStyle).name))
            } else {
                const err = String(data.stderr || data.stdout || "").trim()
                gallery.broadcastError = true
                gallery.broadcastMessage = err.length > 0 ? err : i18n("Could not reach Plasma shell via DBus.")
            }
        }
    }

    function applyToAll(styleId) {
        const js = [
            "var style = " + JSON.stringify(styleId) + ";",
            "function patchList(widgets) {",
            "  for (var i = 0; i < widgets.length; i++) {",
            "    var w = widgets[i];",
            "    if (w.type && w.type.indexOf('org.s1dd1.plain') === 0) {",
            "      w.currentConfigGroup = ['General'];",
            "      w.writeConfig('designStyle', style);",
            "      w.reloadConfig();",
            "    }",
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

    GridLayout {
        Layout.fillWidth: true
        columns: gallery.width >= 540 ? 2 : 1
        columnSpacing: Kirigami.Units.smallSpacing
        rowSpacing: Kirigami.Units.smallSpacing

        Repeater {
            model: Styles.LIST

            Rectangle {
                id: tile
                required property var modelData
                readonly property bool chosen: gallery.selectedStyle === modelData.id
                readonly property bool graphicalBar: modelData.barMode === "graphical"
                    || modelData.barMode === "pill"
                    || modelData.barMode === "segmented"
                    || modelData.barMode === "hairline"

                Layout.fillWidth: true
                implicitHeight: tileCol.implicitHeight + 16
                radius: Math.max(6, Kirigami.Units.cornerRadius)
                color: chosen
                    ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.14)
                    : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.04)
                border.width: chosen ? 2 : 1
                border.color: chosen
                    ? Kirigami.Theme.highlightColor
                    : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.14)

                ColumnLayout {
                    id: tileCol
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: 8
                    }
                    spacing: 6

                    // Miniature wallpaper + live styled preview box
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 54
                        radius: 6
                        clip: true
                        color: "#1B2230"

                        // Subtle diagonal wallpaper sheen inside preview thumbnail
                        Rectangle {
                            x: parent.width * 0.45
                            y: -20
                            width: parent.width
                            height: parent.height * 2
                            rotation: 18
                            color: "#253147"
                            opacity: 0.45
                        }

                        Item {
                            anchors.fill: parent
                            anchors.margins: 6

                            Shared.StyleChrome {
                                anchors.fill: parent
                                styleId: tile.modelData.id
                                colorFg: gallery.colorFg
                                colorAccent: gallery.colorAccent
                                colorDim: gallery.colorDim
                                colorValue: gallery.colorValue
                                colorPaper: gallery.colorPaper
                                paperOpacity: gallery.paperOpacity
                            }

                            ColumnLayout {
                                anchors {
                                    fill: parent
                                    leftMargin: tile.modelData.surface ? 10 : 6
                                    rightMargin: 8
                                    topMargin: 5
                                    bottomMargin: 5
                                }
                                spacing: 2

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Label {
                                        text: "CPU"
                                        color: gallery.colorAccent
                                        font.family: "monospace"
                                        font.pixelSize: 10
                                        font.bold: true
                                    }
                                    Label {
                                        text: "64%"
                                        color: gallery.colorValue
                                        font.family: "monospace"
                                        font.pixelSize: 10
                                        Layout.fillWidth: true
                                    }
                                    Label {
                                        visible: tile.chosen
                                        text: "✓"
                                        color: gallery.colorAccent
                                        font.pixelSize: 11
                                        font.bold: true
                                    }
                                }

                                Shared.StyleBar {
                                    visible: tile.graphicalBar
                                    Layout.fillWidth: true
                                    implicitHeight: 10
                                    value: 64
                                    barMode: tile.graphicalBar ? tile.modelData.barMode : "graphical"
                                    fillColor: gallery.colorValue
                                    trackColor: gallery.colorDim
                                    glow: tile.modelData.glow
                                }

                                Label {
                                    visible: !tile.graphicalBar
                                    Layout.fillWidth: true
                                    text: {
                                        const f = tile.modelData.barFillChar || "/"
                                        const e = tile.modelData.barEmptyChar || " "
                                        return "MEM " + f.repeat(6) + (e.trim().length > 0 ? e.repeat(3) : "   ") + " 64%"
                                    }
                                    color: gallery.colorFg
                                    font.family: "monospace"
                                    font.pixelSize: 9
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Label {
                            text: i18nc("design style name", tile.modelData.name)
                            font.bold: true
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                        Label {
                            visible: tile.chosen
                            text: i18n("Active")
                            font: Kirigami.Theme.smallFont
                            color: Kirigami.Theme.highlightColor
                        }
                    }

                    Label {
                        text: i18nc("design style hint", tile.modelData.hint)
                        font: Kirigami.Theme.smallFont
                        opacity: 0.72
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: gallery.stylePicked(tile.modelData.id)
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        Button {
            icon.name: "preferences-desktop-theme"
            text: i18n("Apply style to all Plain widgets")
            onClicked: gallery.applyToAll(gallery.selectedStyle)
        }
        Item { Layout.fillWidth: true }
    }

    Kirigami.InlineMessage {
        Layout.fillWidth: true
        visible: gallery.broadcastMessage.length > 0
        type: gallery.broadcastError ? Kirigami.MessageType.Warning : Kirigami.MessageType.Positive
        text: gallery.broadcastMessage
    }
}
