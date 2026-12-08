import QtQuick
import QtQuick.Layouts

import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support

import "Styles.js" as Styles
import "FontHelper.js" as FontHelper

// Plasmoid host for the calendar. The grid and the drawing live in CalendarView.qml,
// the sticker in Sticker.qml, the reminder sheet in Reminder.qml; this file handles
// shell sizing, settings, chrome, click-through, the notes script, and alarms.
PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground | PlasmaCore.Types.ConfigurableBackground

    preferredRepresentation: fullRepresentation

    readonly property var cfg: Plasmoid.configuration
    readonly property string face: FontHelper.resolveFace(cfg.fontFamily)
    readonly property var styleSpec: Styles.get(cfg.designStyle)
    readonly property int innerPadLeft: styleSpec.padX + styleSpec.padLeftExtra
    readonly property int innerPadRight: styleSpec.padX
    readonly property int innerPadY: styleSpec.padY

    TextMetrics {
        id: cell
        font.family: root.face
        font.pointSize: root.cfg.fontSize
        text: "0"
    }
    // ⚠️ A real Text, not FontMetrics: with NativeRendering a line comes out at the
    // hinted height (docs/GOTCHAS.md).
    Text {
        id: lineProbe
        visible: false
        text: "0"
        textFormat: Text.PlainText
        font.family: root.face
        font.pointSize: root.cfg.fontSize
        renderType: Text.NativeRendering
    }

    readonly property int shown: cfg.months >= 3 ? 3 : 1
    readonly property int columns: (cfg.weekNumbers ? 4 : 0) + 7 * Math.max(4, cfg.cellWidth)
    readonly property int lineCount: shown * 8 + (shown - 1) + ((cfg.notes && cfg.upcoming > 0) ? cfg.upcoming + 1 : 0)
    readonly property real boardWidth: Math.ceil(cell.advanceWidth * columns) + innerPadLeft + innerPadRight
    readonly property real boardHeight: Math.ceil(lineProbe.implicitHeight * lineCount) + innerPadY * 2

    Layout.minimumWidth: boardWidth
    Layout.minimumHeight: boardHeight
    Layout.preferredWidth: boardWidth
    Layout.preferredHeight: boardHeight

    // ── Notes ─────────────────────────────────────────────────────────────────
    readonly property string notesScript: Qt.resolvedUrl("../code/notes.py").toString().replace("file://", "")
    property var notesDoc: ({ days: {}, upcoming: [], accounts: [], alarms: [] })

    // Strict HH:MM validation so half-typed or out-of-range hours never reach notes.py.
    readonly property string remindHour: {
        const m = String(cfg.remindHour).trim().match(/^(\d{1,2})[:.](\d{2})$/)
        if (m && Number(m[1]) >= 0 && Number(m[1]) < 24 && Number(m[2]) >= 0 && Number(m[2]) < 60)
            return String(Number(m[1])).padStart(2, "0") + ":" + m[2]
        return "09:00"
    }
    readonly property string alarmOptions: " --upcoming " + Math.max(1, cfg.upcoming)
        + " --lead " + (cfg.reminders ? Math.max(-1, cfg.remindLead) : -1)
        + " --hour " + remindHour
        + " --missed " + Math.max(0, cfg.remindMissed)
        + (cfg.remindEvents ? "" : " --no-events")
        + (cfg.reminders ? "" : " --no-alarms")

    function takeDocument(stdout) {
        try {
            const doc = JSON.parse(String(stdout))
            if (doc && doc.days) {
                if (!doc.alarms) doc.alarms = []
                const activeRings = ({})
                for (let i = 0; i < doc.alarms.length; i++)
                    activeRings[doc.alarms[i].key + "|" + doc.alarms[i].at] = true
                const pruned = ({})
                for (const ring in root.taken) {
                    if (activeRings[ring] === true)
                        pruned[ring] = true
                }
                root.taken = pruned
                root.notesDoc = doc
            }
        } catch (e) {
            console.warn("plaincalendar: notes.py did not answer with a document:", e)
        }
    }

    P5Support.DataSource {
        id: notesSource
        engine: "executable"
        // Every minute, so an event leaves the upcoming lines when it is over and a missed
        // reminder shows up at once; the script reaches the accounts only every
        // syncMinutes (--every) and reads its caches the rest of the time.
        interval: 60000
        connectedSources: root.cfg.notes
            ? ["python3 '" + root.notesScript + "' sync --every " + Math.max(1, root.cfg.syncMinutes) + root.alarmOptions]
            : []
        onNewData: function(source, data) { root.takeDocument(data.stdout) }
    }

    // One-shot commands — a save, a delete, an acknowledgement, a snooze — each its own
    // source, dropped once answered; every one prints the document back. UTF-8 goes
    // through base64, so no quoting of the text ever reaches a shell.
    P5Support.DataSource {
        id: notesWriter
        engine: "executable"
        interval: 0
        onNewData: function(source, data) {
            disconnectSource(source)
            root.takeDocument(data.stdout)
            root.nextWrite()
        }
    }

    // Writes go one at a time: a sticker closing with several notes changed hands over
    // several, and each answers with the whole document — run side by side, an earlier
    // one could land last and show a document without the others.
    property var writes: []
    property bool writing: false
    function write(args) {
        writes.push(args)
        if (!writing)
            nextWrite()
    }
    function nextWrite() {
        if (writes.length === 0) {
            writing = false
            return
        }
        writing = true
        notesWriter.connectSource(command(writes.shift()))
    }

    function command(args) {
        // A nonce: the engine keys sources by their text, and the same command twice in
        // a row would otherwise not run again.
        return "python3 '" + root.notesScript + "' " + args + " # " + Date.now()
    }

    // `lead`: the sticker's choice for a timed note, minutes before (-1 none); it follows
    // the settings' options, and the script takes the last --lead it is given.
    function saveNote(dateKey, text, lead, uid) {
        const account = root.cfg.noteAccount.length > 0 ? root.cfg.noteAccount : "local"
        const own = (lead !== undefined && lead !== null) ? " --lead " + Math.max(-1, Number(lead)) : ""
        const which = uid ? " --uid '" + String(uid).replace(/'/g, "'\\''") + "'" : ""
        const cmd = text.trim().length > 0
            ? "set '" + account + "' '" + dateKey + "' '" + Qt.btoa(text) + "'" + which + root.alarmOptions + own
            : "delete '" + account + "' '" + dateKey + "'" + which + root.alarmOptions
        root.write(cmd)
    }

    // ── Reminders ─────────────────────────────────────────────────────────────
    // The document lists every alarm of the next 36 hours (and the missed ones of the
    // last few, as the settings say). The clock looks every half minute for the first
    // one that is due, asks the script to claim it — with two instances of the widget,
    // on two screens, the one that asks first shows it — and opens the sheet. The sheet
    // reports the choice; the script records it and prints the document anew, which
    // brings the next due alarm, if any, through the same door.
    // Rings claimed or lost, this run of the shell. A ring is an alarm at a time — the key
    // and `at` — so a snoozed alarm, back at a new time, is a new ring and is claimed anew.
    property var taken: ({})

    function dueAlarms() {
        const now = Date.now()
        const list = (root.notesDoc && root.notesDoc.alarms) ? root.notesDoc.alarms : []
        const out = []
        for (let i = 0; i < list.length; i++) {
            const a = list[i]
            const ring = a.key + "|" + a.at
            if (root.taken[ring] === true) continue
            // "YYYY-MM-DDTHH:MM" is local time; Date.parse would take it as UTC.
            const p = String(a.at).match(/^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})/)
            if (!p) continue
            const when = new Date(Number(p[1]), Number(p[2]) - 1, Number(p[3]), Number(p[4]), Number(p[5])).getTime()
            if (when <= now)
                out.push({ alarm: a, when: when, ring: ring })
        }
        out.sort((x, y) => x.when - y.when)
        return out
    }

    function checkAlarms() {
        if (!root.cfg.notes || !root.cfg.reminders) return
        const rep = root.fullRepresentationItem
        if (!rep || rep.reminderOpen()) return
        const due = root.dueAlarms()
        if (due.length === 0) return
        const first = due[0]
        root.taken[first.ring] = true
        claimer.pending = first
        claimer.connectSource(command("claim '" + String(first.ring).replace(/'/g, "'\\''") + "'"))
    }

    Timer {
        interval: 30000
        running: root.cfg.notes && root.cfg.reminders
        repeat: true
        triggeredOnStart: true
        onTriggered: root.checkAlarms()
    }
    onNotesDocChanged: Qt.callLater(root.checkAlarms)

    P5Support.DataSource {
        id: claimer
        engine: "executable"
        interval: 0
        property var pending: null
        onNewData: function(source, data) {
            disconnectSource(source)
            let claimed = false
            try {
                const got = JSON.parse(String(data.stdout))
                claimed = got && got.claimed === true
            } catch (e) {
                claimed = false
            }
            const it = claimer.pending
            claimer.pending = null
            if (claimed && it && root.fullRepresentationItem)
                root.fullRepresentationItem.showReminder(it.alarm, Date.now() - it.when > 10 * 60000)
            else
                Qt.callLater(root.checkAlarms)     // another instance has it: the next one
        }
    }

    // What the sheet chose: the script records it and answers with the document.
    function settle(what, a) {
        const key = "'" + String(a.key).replace(/'/g, "'\\''") + "'"
        let cmd = ""
        switch (what) {
        case "snooze": cmd = "snooze " + key + " " + Math.max(1, root.cfg.snoozeMinutes); break
        case "hour": cmd = "snooze " + key + " 60"; break
        case "tomorrow": {
            const d = new Date()
            d.setDate(d.getDate() + 1)
            const stamp = d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-"
                        + String(d.getDate()).padStart(2, "0") + "T" + root.remindHour.padStart(5, "0")
            cmd = "snooze " + key + " " + stamp
            break
        }
        case "complete":
            cmd = "done '" + String(a.account).replace(/'/g, "'\\''") + "' '" + String(a.uid).replace(/'/g, "'\\''") + "' " + key
            break
        default: cmd = "ack " + key
        }
        delete root.taken[a.key + "|" + a.at]
        root.write(cmd + root.alarmOptions)
    }

    // The optional system notification and sound, beside the sheet.
    P5Support.DataSource {
        id: side
        engine: "executable"
        interval: 0
        onNewData: function(source, data) { disconnectSource(source) }
    }
    function shQuote(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'" }
    // The reminder sound: a built-in name is a file in the package (contents/sounds, made
    // by calendar/sounds.py), anything else a path of your own; "" none.
    readonly property var builtinSounds: ["bell", "blip", "chime", "pager", "tick"]
    function soundFile(v) {
        const name = String(v || "").trim()
        if (builtinSounds.indexOf(name) >= 0)
            return Qt.resolvedUrl("../sounds/" + name + ".wav").toString().replace("file://", "")
        return name.replace(/^file:\/\//, "")
    }
    function announce(a) {
        if (root.cfg.remindSystem) {
            const title = (a.time ? a.time + "  " : "") + String(a.summary || "")
            side.connectSource("notify-send -a plaincalendar -i office-calendar " + shQuote(title)
                               + " " + shQuote(String(a.description || "").split("\n")[0]) + " # " + Date.now())
        }
        const sound = root.soundFile(root.cfg.remindSound)
        if (sound.length > 0)
            side.connectSource("(pw-play " + shQuote(sound) + " || paplay " + shQuote(sound) + ") >/dev/null 2>&1 & # " + Date.now())
    }

    // ── The mouse ─────────────────────────────────────────────────────────────
    readonly property bool shellEditMode: (Plasmoid.containment && Plasmoid.containment.corona)
        ? Plasmoid.containment.corona.editMode : false
    readonly property bool passing: cfg.clickThrough && !shellEditMode

    Passthrough {
        host: root
        clickThrough: root.cfg.clickThrough
        shellEditMode: root.shellEditMode
        mode: "rect"
        active: root.cfg.notes
        wrapperMask: root.fullRepresentationItem ? root.fullRepresentationItem.wrapperMask : null
        rootMask: root.fullRepresentationItem ? root.fullRepresentationItem.rootMask : null
    }

    fullRepresentation: Item {
        id: rep

        enabled: !root.passing || root.cfg.notes

        implicitWidth: root.boardWidth
        implicitHeight: root.boardHeight

        readonly property Item wrapperMask: wrapperMaskItem
        readonly property Item rootMask: rootMaskItem

        function maskRect(into) {
            const chain = [root.x, root.y, rep.x, rep.y, view.x, view.y]
            const g = view.clickRect
            return (into && chain) ? view.mapToItem(into, g.x, g.y, g.width, g.height) : Qt.rect(0, 0, 0, 0)
        }
        Item {
            id: wrapperMaskItem
            visible: false
            readonly property rect r: rep.maskRect(root.parent)
            x: r.x; y: r.y; width: r.width; height: r.height
        }
        Item {
            id: rootMaskItem
            visible: false
            readonly property rect r: rep.maskRect(root)
            x: r.x; y: r.y; width: r.width; height: r.height
        }

        StyleChrome {
            anchors.fill: parent
            styleId: root.cfg.designStyle
            colorFg: colors.fg
            colorAccent: colors.accent
            colorDim: colors.dim
            colorValue: colors.today
            colorPaper: colors.paper
            paperOpacity: root.cfg.paperOpacity
        }

        ColorAdapter {
            id: colors
            host: rep
            containment: Plasmoid.containment
            mode: root.cfg.colorMode
            localSample: root.cfg.adaptiveLocal
            styleSpec: root.styleSpec
            paperOpacity: root.cfg.paperOpacity
            baseFg: root.cfg.colorFg
            baseAccent: root.cfg.colorAccent
            baseDim: root.cfg.colorDim
            baseValue: root.cfg.colorToday
            baseToday: root.cfg.colorToday
            baseNote: root.cfg.colorNote
            baseHoliday: root.cfg.colorHoliday
            basePaper: root.cfg.colorPaper
        }

        // The reminder sheet hangs from the alarm's day when the grid shows it, else from
        // the widget's first line.
        function reminderOpen() { return reminder.visible }
        function showReminder(a, missed) {
            const r = view.cellRect(String(a.date || ""), -1)
            if (r.width > 0) {
                remindAnchor.x = r.x; remindAnchor.y = r.y; remindAnchor.width = r.width; remindAnchor.height = r.height
            } else {
                remindAnchor.x = 0; remindAnchor.y = 0; remindAnchor.width = view.width; remindAnchor.height = view.lineHeight
            }
            reminder.open(a, remindAnchor, missed)
            root.announce(a)
        }

        CalendarView {
            id: view
            anchors.fill: parent

            designStyle: root.cfg.designStyle
            styleSpec: root.styleSpec
            padLeft: root.innerPadLeft
            padTop: root.innerPadY

            months: root.cfg.months
            cellWidth: root.cfg.cellWidth
            weekNumbers: root.cfg.weekNumbers
            firstDay: root.cfg.firstDay
            fillDays: root.cfg.fillDays
            weekendAccent: root.cfg.weekendAccent

            notes: root.notesDoc
            notesOn: root.cfg.notes
            upcoming: root.cfg.upcoming
            activeKey: sticker.visible ? sticker.dateKey : ""

            fontFamily: root.face
            fontSize: root.cfg.fontSize
            colorFg: colors.fg
            colorAccent: colors.accent
            colorDim: colors.dim
            colorToday: colors.today
            colorNote: colors.note
            colorHoliday: colors.holiday
            colorPaper: colors.paper
            holidays: holidayDays.days

            onMissedClicked: a => {
                if (rep.reminderOpen()) return
                const p = String(a.at).match(/^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})/)
                const when = p ? new Date(Number(p[1]), Number(p[2]) - 1, Number(p[3]), Number(p[4]), Number(p[5])).getTime() : Date.now()
                rep.showReminder(a, Date.now() - when > 10 * 60000)
            }
            onDayClicked: (key, x, y, w, h) => {
                // The sticker hangs from an invisible item laid over the clicked cell.
                anchor.x = x; anchor.y = y; anchor.width = w; anchor.height = h
                const days = root.notesDoc && root.notesDoc.days ? root.notesDoc.days : {}
                sticker.holidays = holidayDays.days[key] || []
                sticker.open(key, days[key] || [], anchor)
            }
        }

        // The shown months' holidays, from Plasma's calendar plugin (Holidays.qml).
        Holidays {
            id: holidayDays
            active: root.cfg.holidays
            months: view.shownMonths
            kind: root.cfg.holidayKind
            world: root.cfg.worldDays
        }

        Item { id: anchor; visible: false }
        Item { id: remindAnchor; visible: false }

        Sticker {
            id: sticker
            designStyle: root.cfg.designStyle
            accounts: root.notesDoc && root.notesDoc.accounts ? root.notesDoc.accounts : []
            noteAccount: root.cfg.noteAccount.length > 0 ? root.cfg.noteAccount : "local"
            reminders: root.cfg.reminders
            remindHour: root.remindHour
            remindLead: root.cfg.remindLead

            fontFamily: root.face
            fontSize: root.cfg.fontSize
            colorFg: colors.fg
            colorAccent: colors.accent
            colorDim: colors.dim
            colorValue: colors.today
            colorNote: colors.note
            colorHoliday: colors.holiday
            colorPaper: colors.paper
            paperOpacity: root.cfg.paperOpacity
            frame: root.cfg.frame
            columns: root.cfg.stickerColumns
            animation: root.cfg.stickerAnimation

            onSave: (key, text, lead, uid) => root.saveNote(key, text, lead, uid)
        }

        Reminder {
            id: reminder
            designStyle: root.cfg.designStyle
            accounts: root.notesDoc && root.notesDoc.accounts ? root.notesDoc.accounts : []
            snoozeMinutes: root.cfg.snoozeMinutes
            hour: root.remindHour

            fontFamily: root.face
            fontSize: root.cfg.fontSize
            colorFg: colors.fg
            colorAccent: colors.accent
            colorDim: colors.dim
            colorValue: colors.today
            colorNote: colors.note
            colorPaper: colors.paper
            paperOpacity: root.cfg.paperOpacity
            frame: root.cfg.frame
            columns: root.cfg.stickerColumns
            animation: root.cfg.stickerAnimation

            onChoose: (what, a) => root.settle(what, a)
        }
    }
}
