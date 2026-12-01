import QtQuick
import org.kde.plasma.core as PlasmaCore

// Reminder popup built atop shared Sheet.qml.
// Notification-type dialog so it never steals focus from active typing.
Sheet {
    id: reminder

    type: PlasmaCore.Dialog.Notification
    location: PlasmaCore.Types.Floating
    hideOnWindowDeactivate: false

    property var alarm: ({})
    property var accounts: []
    property bool missed: false
    property int snoozeMinutes: 10
    property string hour: "09:00"

    property int current: 3
    signal choose(string what, var alarm)

    animation: 2
    rowCount: rows.length

    function open(a, anchor, isMissed) {
        alarm = a || ({})
        missed = isMissed === true
        current = 3
        visualParent = anchor
        beginReveal()
        visible = true
    }

    function accountName(id) {
        for (let i = 0; i < accounts.length; i++)
            if (accounts[i].id === id)
                return accounts[i].name || id
        return id
    }

    readonly property var options: {
        const out = [
            { what: "snooze", text: i18nc("reminder: snooze for N minutes", "in %1 min", snoozeMinutes) },
            { what: "hour", text: i18nc("reminder: snooze for an hour", "in an hour") },
            { what: "tomorrow", text: i18nc("reminder: tomorrow at an hour", "tomorrow at %1", hour) },
            { what: "done", text: i18nc("reminder: acknowledged, never again", "done") }
        ]
        if (alarm && alarm.kind === "todo" && alarm.account !== "local")
            out.push({ what: "complete", text: i18nc("reminder: complete the task on its server", "task done") })
        return out
    }

    readonly property var rows: {
        const out = []
        const a = alarm || {}
        const at = String(a.at || "")
        const p = String(a.date || at.slice(0, 10)).split("-").map(Number)
        const day = p.length === 3 ? new Date(p[0], p[1] - 1, p[2]) : new Date()
        let title = day.toLocaleDateString(Qt.locale(), "dddd, d MMMM").toUpperCase()
        if (a.time && String(a.time).length > 0)
            title += " · " + a.time + (a.end ? "–" + a.end : "")
        if (missed)
            title = i18nc("reminder: it was due earlier", "MISSED") + " · " + title

        if (reminder.asciiFrame)
            out.push({ text: reminder.topRule("", reminder.width_), role: "dim", pick: -1 })
        out.push({ text: reminder.framed(title), role: missed ? "accent" : "note", pick: -1 })
        const head = a.kind === "todo" ? "[ ] " : ""
        out.push({ text: reminder.framed(head + String(a.summary || "")), role: "fg", pick: -1 })
        if (a.description && String(a.description).length > 0)
            out.push({ text: reminder.framed("  " + String(a.description).split("\n")[0]), role: "dim", pick: -1 })
        if (a.account && a.account !== "local")
            out.push({ text: reminder.framed("· " + accountName(a.account)), role: "dim", pick: -1 })

        if (reminder.asciiFrame)
            out.push({ text: reminder.midRule(reminder.width_), role: "dim", pick: -1 })
        else
            out.push({ sep: true, text: "", role: "dim", pick: -1 })

        for (let i = 0; i < options.length; i++)
            out.push({ text: reminder.framed((i === current ? "> " : "  ") + options[i].text),
                       role: i === current ? "note" : "fg", pick: i })

        if (reminder.asciiFrame)
            out.push({ text: reminder.bottomRule(reminder.width_), role: "dim", pick: -1 })
        return out
    }

    function pick(index) {
        if (index < 0 || index >= options.length) return
        const what = options[index].what
        const a = alarm
        visible = false
        choose(what, a)
    }

    component Line: Text {
        color: reminder.colorFg
        font.family: reminder.fontFamily
        font.pointSize: reminder.fontSize
        renderType: Text.NativeRendering
        textFormat: Text.PlainText
    }

    Column {
        id: column
        spacing: 0

        Repeater {
            model: reminder.rows.length

            Item {
                id: row
                required property int index
                readonly property var spec: reminder.rows[index] || ({ text: "", role: "dim", pick: -1 })
                readonly property bool isSep: spec.sep === true
                width: isSep ? column.width : lineText.width
                height: isSep ? 7 : lineText.height
                opacity: index < reminder.revealed ? 1 : 0

                Rectangle {
                    visible: row.isSep
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 1
                    color: reminder.colorDim
                    opacity: 0.35
                }

                readonly property var chars: row.isSep ? [] : Array.from(String(spec.text))
                readonly property bool sided: reminder.asciiFrame && chars.length >= 4
                    && chars[0] === reminder.f[3] && chars[chars.length - 1] === reminder.f[3]
                Row {
                    id: lineText
                    visible: !row.isSep
                    Line {
                        text: row.sided ? row.chars.slice(0, 2).join("") : ""
                        color: reminder.colorDim
                    }
                    Line {
                        text: row.sided ? row.chars.slice(2, -2).join("") : row.chars.join("")
                        color: reminder.paint(row.spec.role)
                    }
                    Line {
                        text: row.sided ? row.chars.slice(-2).join("") : ""
                        color: reminder.colorDim
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: row.spec.pick >= 0
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: reminder.current = row.spec.pick
                    onClicked: reminder.pick(row.spec.pick)
                }
            }
        }
    }
}
