import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.plasma.plasma5support as P5Support

import "config" as SharedCfg

KCM.SimpleKCM {
    id: page

    property alias cfg_notes: notesBox.checked
    property alias cfg_upcoming: upcomingField.value
    property alias cfg_syncMinutes: syncField.value
    property alias cfg_frame: frameField.text
    property alias cfg_stickerColumns: columnsField.value
    property alias cfg_stickerAnimation: animationBox.currentIndex
    property string cfg_noteAccount: "local"
    property alias cfg_reminders: remindBox.checked
    property alias cfg_remindLead: leadField.value
    property alias cfg_remindHour: hourField.text
    property alias cfg_remindEvents: eventsBox.checked
    property alias cfg_remindMissed: missedField.value
    property alias cfg_snoozeMinutes: snoozeField.value
    property alias cfg_remindSystem: systemBox.checked
    property string cfg_remindSound: ""

    readonly property string script: Qt.resolvedUrl("../code/notes.py").toString().replace("file://", "")
    readonly property var builtinSounds: ["bell", "blip", "chime", "pager", "tick"]
    property bool ownSound: false
    function soundFile(v) {
        const name = String(v || "").trim()
        if (builtinSounds.indexOf(name) >= 0)
            return Qt.resolvedUrl("../sounds/" + name + ".wav").toString().replace("file://", "")
        return name.replace(/^file:\/\//, "")
    }
    function shQuote(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'" }
    P5Support.DataSource {
        id: player
        engine: "executable"
        interval: 0
        onNewData: function(source, data) { disconnectSource(source) }
    }

    property var accountIds: ["local"]
    property var accountNames: [i18nc("the account of the widget's own notes: a folder of files", "local — this machine")]

    P5Support.DataSource {
        engine: "executable"
        interval: 0
        connectedSources: ["python3 '" + page.script + "' accounts"]
        onNewData: function(source, data) {
            disconnectSource(source)
            try {
                const list = JSON.parse(String(data.stdout))
                const ids = ["local"], names = [page.accountNames[0]]
                for (let i = 0; i < list.length; i++) {
                    if (list[i].kind === "ics")
                        continue
                    ids.push(String(list[i].id))
                    names.push(String(list[i].name || list[i].id))
                }
                page.accountIds = ids
                page.accountNames = names
            } catch (e) {}
        }
    }

    function accountIndex() {
        for (let i = 0; i < accountIds.length; i++)
            if (accountIds[i] === cfg_noteAccount)
                return i
        return 0
    }

    ColumnLayout {
        anchors {
            left: parent.left
            right: parent.right
        }
        spacing: Kirigami.Units.largeSpacing

        SharedCfg.ConfigSection {
            title: i18nc("settings section", "Notes & Upcoming Events")

            CheckBox {
                id: notesBox
                text: i18n("Enable clickable day notes, calendar entries, and upcoming summary lines")
            }

            GridLayout {
                Layout.fillWidth: true
                enabled: notesBox.checked
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18n("Save notes to:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                ComboBox {
                    id: accountBox
                    Layout.fillWidth: true
                    model: page.accountNames
                    currentIndex: page.accountIndex()
                    onActivated: page.cfg_noteAccount = page.accountIds[currentIndex]
                }

                Label { text: i18n("Upcoming lines:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: upcomingField; from: 0; to: 10 }

                Label { text: i18n("Account sync interval, min:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: syncField; from: 1; to: 180 }
            }
        }

        SharedCfg.ConfigSection {
            enabled: notesBox.checked
            title: i18nc("settings section", "Reminders & Alerts")

            CheckBox {
                id: remindBox
                text: i18n("Show popup reminder sheets when notes or calendar events are due")
            }

            GridLayout {
                Layout.fillWidth: true
                enabled: notesBox.checked && remindBox.checked
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18n("Lead time before timed entry, min:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox {
                    id: leadField
                    from: -1
                    to: 1440
                    textFromValue: function(value) { return value < 0 ? i18nc("no reminder before timed notes", "none") : String(value) }
                    valueFromText: function(text) { const n = parseInt(text); return isNaN(n) ? -1 : n }
                }

                Label { text: i18n("“!” all-day notes ring at:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                TextField {
                    id: hourField
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 5
                    placeholderText: "09:00"
                    maximumLength: 5
                }

                Label { text: i18n("Snooze duration, min:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: snoozeField; from: 1; to: 180 }

                Label { text: i18n("Keep missed alerts for, h:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: missedField; from: 0; to: 168 }

                Label { text: i18n("Alert sound:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                RowLayout {
                    ComboBox {
                        id: soundBox
                        model: [i18nc("reminder sound", "none"), i18nc("reminder sound: a terminal's bell", "bell"),
                                i18nc("reminder sound: two short beeps", "blip"), i18nc("reminder sound: two tones ringing out", "chime"),
                                i18nc("reminder sound: three quick beeps", "pager"), i18nc("reminder sound: two dry ticks", "tick"),
                                i18nc("reminder sound", "your own file…")]
                        readonly property int own: model.length - 1
                        currentIndex: {
                            const v = String(page.cfg_remindSound).trim()
                            if (page.ownSound) return own
                            if (v.length === 0) return 0
                            const i = page.builtinSounds.indexOf(v)
                            return i >= 0 ? i + 1 : own
                        }
                        onActivated: index => {
                            page.ownSound = index === own
                            if (index === 0) page.cfg_remindSound = ""
                            else if (index < own) page.cfg_remindSound = page.builtinSounds[index - 1]
                            else page.cfg_remindSound = fileField.text.trim()
                        }
                    }
                    Button {
                        text: i18nc("play the chosen reminder sound", "Listen")
                        icon.name: "media-playback-start"
                        enabled: page.soundFile(page.cfg_remindSound).trim().length > 0
                        onClicked: {
                            const f = page.shQuote(page.soundFile(page.cfg_remindSound).trim())
                            player.connectSource("(pw-play " + f + " || paplay " + f + ") >/dev/null 2>&1 # " + Date.now())
                        }
                    }
                }

                Label {
                    visible: soundBox.currentIndex === soundBox.own
                    text: i18n("Custom sound path:")
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                }
                TextField {
                    id: fileField
                    visible: soundBox.currentIndex === soundBox.own
                    Layout.fillWidth: true
                    text: page.builtinSounds.indexOf(String(page.cfg_remindSound).trim()) < 0 ? String(page.cfg_remindSound).trim() : ""
                    placeholderText: "/usr/share/sounds/freedesktop/stereo/message.oga"
                    onTextEdited: page.cfg_remindSound = text.trim()
                }
            }

            CheckBox {
                id: eventsBox
                enabled: notesBox.checked && remindBox.checked
                text: i18n("Also ring before timed events that carry no VALARM")
            }

            CheckBox {
                id: systemBox
                enabled: notesBox.checked && remindBox.checked
                text: i18n("Send desktop notification via notify-send")
            }
        }

        SharedCfg.CollapsibleSection {
            enabled: notesBox.checked
            title: i18nc("settings section", "Sticker Window & ASCII Frame")
            summary: i18n("Width, animation, and box-drawing characters")

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18n("Sticker width, characters:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: columnsField; from: 20; to: 100 }

                Label { text: i18n("Opening animation:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                ComboBox {
                    id: animationBox
                    model: [i18nc("sticker animation", "at once"), i18nc("sticker animation", "fade in"), i18nc("sticker animation", "unfold line by line")]
                }

                Label { text: i18n("ASCII frame characters:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                TextField { id: frameField; placeholderText: "┌─┐│└┘├┤"; maximumLength: 8 }
            }
        }
    }
}
