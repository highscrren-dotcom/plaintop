import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.kquickcontrols as KQuickControls
import org.kde.plasma.private.mpris as Mpris

import "config" as SharedCfg

KCM.SimpleKCM {
    id: page

    property alias cfg_playerShow: showBox.checked
    property string cfg_playerFontFamily: "JetBrainsMono Nerd Font Mono"
    property int cfg_playerFontSize: 10
    property alias cfg_playerColumns: columnsField.value
    property alias cfg_playerFilter: playerField.text
    property alias cfg_playerNameMode: nameModeBox.currentIndex
    property alias cfg_playerAlbum: albumBox.checked
    property alias cfg_playerControls: controlsBox.checked

    property string cfg_playerColorFg: "#C8CCD4"
    property string cfg_playerColorAccent: "#E05561"
    property string cfg_playerColorDim: "#6B7280"

    property var runningPlayers: []

    Mpris.Mpris2Model { id: mprisModel }

    Instantiator {
        id: mprisRows
        model: mprisModel
        delegate: QtObject {
            required property string identity
            required property string desktopEntry
            required property bool isMultiplexer
            onIdentityChanged: Qt.callLater(page.collectPlayers)
            onDesktopEntryChanged: Qt.callLater(page.collectPlayers)
        }
        onObjectAdded: Qt.callLater(page.collectPlayers)
        onObjectRemoved: Qt.callLater(page.collectPlayers)
    }

    function collectPlayers() {
        const list = [{ label: i18nc("player picker: follow active", "Automatic — whoever is playing"), filter: "" }]
        const seen = ({})
        for (let i = 0; i < mprisRows.count; i++) {
            const r = mprisRows.objectAt(i)
            if (!r || r.isMultiplexer) continue
            const name = String(r.identity || "").trim()
            const desk = String(r.desktopEntry || "").trim()
            const key = (desk || name).toLowerCase()
            if (!key || seen[key]) continue
            seen[key] = true
            list.push({
                label: (name && desk && name.toLowerCase() !== desk.toLowerCase()) ? (name + " (" + desk + ")") : (name || desk),
                filter: desk || name
            })
        }
        runningPlayers = list
    }

    Component.onCompleted: collectPlayers()

    ColumnLayout {
        anchors {
            left: parent.left
            right: parent.right
        }
        spacing: Kirigami.Units.largeSpacing

        SharedCfg.ConfigSection {
            title: i18nc("settings section", "Embedded Player")

            CheckBox {
                id: showBox
                text: i18n("Show now-playing info inside the visualizer")
            }

            Label {
                text: i18n("Appears inside the ring (or above/below the linear spectrum) whenever a player is active. Controls stay clickable even when click-through is enabled.")
                opacity: 0.72
                font: Kirigami.Theme.smallFont
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }

            GridLayout {
                Layout.fillWidth: true
                enabled: showBox.checked
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18n("Running players:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                ComboBox {
                    Layout.fillWidth: true
                    model: page.runningPlayers
                    textRole: "label"
                    currentIndex: {
                        const want = page.cfg_playerFilter.trim().toLowerCase()
                        for (let i = 0; i < page.runningPlayers.length; i++) {
                            if (page.runningPlayers[i].filter.toLowerCase() === want)
                                return i
                        }
                        return 0
                    }
                    onActivated: index => {
                        const pick = page.runningPlayers[index]
                        if (pick) playerField.text = pick.filter
                    }
                }

                Label { text: i18n("Custom filter:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                TextField {
                    id: playerField
                    Layout.fillWidth: true
                    placeholderText: i18nc("player field placeholder", "whoever is playing")
                }

                Label { text: i18n("Header name display:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                ComboBox {
                    id: nameModeBox
                    Layout.fillWidth: true
                    model: [
                        i18nc("player name display mode", "Full player name (e.g. Mozilla LibreWolf)"),
                        i18nc("player name display mode", "Clean browser prefix (e.g. LibreWolf)"),
                        i18nc("player name display mode", "Hide player name (keep NOW PLAYING)"),
                        i18nc("player name display mode", "Hide header line completely")
                    ]
                }

                Label { text: i18n("Width, characters:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: columnsField; from: 22; to: 200 }
            }

            CheckBox { id: albumBox; enabled: showBox.checked; text: i18n("Show the album title") }
            CheckBox { id: controlsBox; enabled: showBox.checked; text: i18n("Show previous, play/pause, and next controls") }
        }

        SharedCfg.FontPicker {
            enabled: showBox.checked
            family: page.cfg_playerFontFamily
            pointSize: page.cfg_playerFontSize
            sampleFg: page.cfg_playerColorFg
            sampleAccent: page.cfg_playerColorAccent
            onFamilyEdited: f => page.cfg_playerFontFamily = f
            onSizeEdited: s => page.cfg_playerFontSize = s
        }

        SharedCfg.CollapsibleSection {
            enabled: showBox.checked
            title: i18nc("settings section", "Embedded Player Colors")
            summary: i18n("Override text, title, and muted colors separately")

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18nc("palette: colour of", "Main text:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_playerColorFg; onColorChanged: page.cfg_playerColorFg = color.toString() }

                Label { text: i18nc("palette: colour of", "Title:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_playerColorAccent; onColorChanged: page.cfg_playerColorAccent = color.toString() }

                Label { text: i18nc("palette: colour of", "Secondary:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                KQuickControls.ColorButton { color: page.cfg_playerColorDim; onColorChanged: page.cfg_playerColorDim = color.toString() }
            }
        }
    }
}
