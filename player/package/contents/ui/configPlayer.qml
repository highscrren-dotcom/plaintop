import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.plasma.private.mpris as Mpris

import "config" as SharedCfg

KCM.SimpleKCM {
    id: page

    property alias cfg_player: playerField.text
    property alias cfg_playerNameMode: nameModeBox.currentIndex
    property alias cfg_album: albumBox.checked
    property alias cfg_controls: controlsBox.checked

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
            title: i18nc("settings section", "Media Source")
            subtitle: i18n("Follow any playing app or pin a specific player by desktop name or custom filter.")

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18n("Running players:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                ComboBox {
                    id: livePicker
                    Layout.fillWidth: true
                    model: page.runningPlayers
                    textRole: "label"
                    currentIndex: {
                        const want = page.cfg_player.trim().toLowerCase()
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
            }
        }

        SharedCfg.ConfigSection {
            title: i18nc("settings section", "Playback Elements")

            CheckBox {
                id: albumBox
                text: i18n("Show the album title")
            }

            CheckBox {
                id: controlsBox
                text: i18n("Show previous, play/pause, and next controls")
            }
        }
    }
}
