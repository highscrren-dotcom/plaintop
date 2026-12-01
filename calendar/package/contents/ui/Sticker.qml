import QtQuick
import org.kde.plasma.core as PlasmaCore

// The sticker: a day's entries and notes editable in place, built atop shared Sheet.qml.
Sheet {
    id: sticker

    type: PlasmaCore.Dialog.PopupMenu
    location: PlasmaCore.Types.Floating
    hideOnWindowDeactivate: true

    property string dateKey: ""
    property var entries: []
    property var accounts: []
    property var holidays: []
    property string noteAccount: "local"
    property bool reminders: true
    property string remindHour: "09:00"
    property int remindLead: 10

    property string original: ""
    property string noteText: ""
    property TextEdit editorItem: null
    property string noteTime: ""
    property TextInput timeItem: null
    property int chosenLead: 10
    property bool chosenBang: false
    signal save(string dateKey, string text, int lead, string uid)

    animation: 2
    rowCount: rows.length

    property var notes: []
    property int current: 0
    readonly property bool currentSaved: current >= 0 && current < notes.length && String(notes[current].uid || "").length > 0

    function timedOf(n) { return validTime(n.time).length > 0 || /^\s*\d{1,2}[:.]\d{2}/.test(n.body) }
    function composeOf(n) {
        if (String(n.body).trim().length === 0) return ""
        const t = validTime(n.time)
        if (t.length > 0) return t + " " + String(n.body).replace(/^\s+/, "")
        if (!timedOf(n) && n.bang && !/^\s*!/.test(n.body)) return "!" + n.body
        return String(n.body)
    }
    function sigOf(n) { return composeOf(n) + "|" + (timedOf(n) ? n.lead : "") }
    function editing() { return { uid: "", time: noteTime, body: noteText, bang: chosenBang, lead: chosenLead } }
    function noteOf(e) {
        const own = (e.text !== undefined && e.text !== null && String(e.text).length > 0)
            ? String(e.text) : e.summary + (e.description.length > 0 ? "\n" + e.description : "")
        let time = "", body = own, bang = false
        const m = own.match(/^(\d{1,2})[:.](\d{2})(?:[ \t]+|$)([\s\S]*)$/)
        if (m && validTime(m[1] + ":" + m[2]).length > 0) {
            time = validTime(m[1] + ":" + m[2])
            body = m[3]
        } else if (own.startsWith("!")) {
            bang = true
            body = own.slice(1)
        }
        const n = { uid: String(e.uid || ""), time: time, body: body, bang: bang,
                    lead: (e.time && e.lead !== undefined) ? Number(e.lead) : leadDefault }
        n.original = sigOf(n)
        return n
    }
    function blankNote() {
        const n = { uid: "", time: "", body: "", bang: false, lead: leadDefault }
        n.original = sigOf(n)
        return n
    }
    function keep() {
        if (current < 0 || current >= notes.length) return
        const list = notes.slice()
        const n = Object.assign({}, list[current])
        n.time = noteTime; n.body = noteText; n.bang = chosenBang; n.lead = chosenLead
        list[current] = n
        notes = list
    }
    function load(i) {
        current = i
        const n = notes[i]
        noteText = n.body
        noteTime = n.time
        chosenBang = n.bang
        chosenLead = n.lead
        if (editorItem) editorItem.text = n.body
        if (timeItem) timeItem.text = n.time
    }
    function focusEditor() {
        if (editorItem) {
            editorItem.forceActiveFocus()
            editorItem.cursorPosition = editorItem.length
        }
    }
    function select(i) {
        if (i === current) return
        keep()
        load(i)
        Qt.callLater(focusEditor)
    }
    function addNote() {
        keep()
        const list = notes.slice()
        list.push(blankNote())
        notes = list
        load(list.length - 1)
        Qt.callLater(focusEditor)
    }
    function deleteCurrent() {
        if (current < 0 || current >= notes.length) return
        const target = notes[current]
        if (target.uid && String(target.uid).length > 0)
            save(dateKey, "", -1, String(target.uid))
        const list = notes.slice()
        list.splice(current, 1)
        if (list.length === 0) {
            noteText = ""
            noteTime = ""
            notes = [blankNote()]
            load(0)
            visible = false
            return
        }
        notes = list
        load(Math.min(current, list.length - 1))
        Qt.callLater(focusEditor)
    }
    function noteLabel(i) {
        const n = i === current ? editing() : notes[i]
        if (!n) return ""
        const t = validTime(n.time)
        const first = String(n.body).split("\n")[0].trim()
        const text = (t.length > 0 ? t + " " : (n.bang && !timedOf(n) ? "!" : "")) + first
        return text.length > 0 ? text : i18nc("the sticker: a note with no text yet", "(empty)")
    }

    function validTime(t) {
        const m = String(t).match(/^\s*(\d{1,2})[:.](\d{2})\s*$/)
        return (m && Number(m[1]) < 24 && Number(m[2]) < 60) ? String(Number(m[1])).padStart(2, "0") + ":" + m[2] : ""
    }
    readonly property string timeSet: validTime(noteTime)
    readonly property bool timed: timeSet.length > 0 || /^\s*\d{1,2}[:.]\d{2}/.test(noteText)
    readonly property int leadDefault: remindLead > 0 ? remindLead : 10
    function leadText(l) {
        return l < 0 ? i18nc("the sticker's reminder choice", "none")
             : l === 60 ? i18nc("the sticker's reminder choice", "an hour before")
             : i18ncp("the sticker's reminder choice", "%1 min before", "%1 min before", l)
    }
    readonly property var allDayChoices: [
        { text: i18nc("the sticker's reminder choice", "none"), bang: false },
        { text: i18nc("the sticker's reminder choice: at an hour of the note's day", "at %1", remindHour), bang: true }
    ]
    readonly property var timedChoices: {
        const leads = [-1, leadDefault]
        if (leadDefault !== 60) leads.push(60)
        if (leads.indexOf(chosenLead) < 0) leads.push(chosenLead)
        return leads.map(l => ({ text: leadText(l), lead: l }))
    }
    readonly property var choices: timed ? timedChoices : allDayChoices
    function chosen(c) { return timed ? c.lead === chosenLead : c.bang === chosenBang }
    function choose(i) {
        const c = choices[i]
        if (!c) return
        if (timed) chosenLead = c.lead
        else chosenBang = c.bang
    }
    function composed() { return composeOf(editing()) }

    readonly property string labelTime: i18nc("the sticker's time field", "time:")
    readonly property string labelRemind: i18nc("the sticker's reminder row", "remind:")
    readonly property int labelWidth: Math.max(Array.from(labelTime).length, Array.from(labelRemind).length) + 1
    function linesFor(set) {
        const room = width_ - labelWidth
        const out = [[]]
        let used = 0
        for (let i = 0; i < set.length; i++) {
            const w = Array.from(set[i].text).length + 2
            const line = out[out.length - 1]
            if (line.length > 0 && used + 1 + w > room) {
                out.push([i])
                used = w
            } else {
                used += (line.length > 0 ? 1 : 0) + w
                line.push(i)
            }
        }
        return out
    }
    readonly property var remindLines: linesFor(choices)
    readonly property int remindLineCount: Math.max(linesFor(allDayChoices).length, linesFor(timedChoices).length)
    function usedWidth(line) {
        let w = 0
        for (let j = 0; j < line.length; j++)
            w += (j > 0 ? 1 : 0) + Array.from(choices[line[j]].text).length + 2
        return w
    }

    function open(key, dayEntries, anchor) {
        const list = dayEntries || []
        const mine = []
        for (let i = 0; i < list.length; i++)
            if (list[i].own && list[i].account === noteAccount)
                mine.push(noteOf(list[i]))
        if (mine.length === 0)
            mine.push(blankNote())
        notes = mine
        load(0)
        original = noteText
        dateKey = key
        entries = list
        visualParent = anchor
        beginReveal()
        visible = true
    }

    onVisibleChanged: {
        if (visible) {
            Qt.callLater(focusEditor)
        } else {
            keep()
            let fresh = notes.every(x => x.uid.length === 0)
            for (const n of notes) {
                if (sigOf(n) === n.original) continue
                const text = composeOf(n)
                if (text.length === 0 && n.uid.length === 0) continue
                const uid = n.uid.length > 0 ? n.uid : (fresh ? "" : "new")
                if (n.uid.length === 0) fresh = false
                save(dateKey, text, timedOf(n) ? n.lead : -1, uid)
            }
        }
    }

    function accountName(id) {
        for (let i = 0; i < accounts.length; i++)
            if (accounts[i].id === id)
                return accounts[i].name || id
        return id
    }
    function accountError(id) {
        for (let i = 0; i < accounts.length; i++)
            if (accounts[i].id === id)
                return accounts[i].error || ""
        return ""
    }

    readonly property var rows: {
        const out = []
        const pushSep = function() {
            if (sticker.asciiFrame)
                out.push({ text: sticker.midRule(sticker.width_), role: "dim" })
            else
                out.push({ sep: true, text: "", role: "dim" })
        }
        const p = dateKey.split("-").map(Number)
        const day = p.length === 3 ? new Date(p[0], p[1] - 1, p[2]) : new Date()
        if (sticker.asciiFrame)
            out.push({ text: sticker.topRule("", sticker.width_), role: "dim" })
        out.push({ text: sticker.framed(day.toLocaleDateString(Qt.locale(), "dddd, d MMMM yyyy").toUpperCase()), role: "accent" })
        for (const h of holidays)
            out.push({ text: sticker.framed("* " + h.title), role: h["public"] ? "accent" : "holiday" })

        const groups = []
        for (let i = 0; i < entries.length; i++) {
            const e = entries[i]
            if (e.own && e.account === noteAccount)
                continue
            let g = null
            for (const x of groups) if (x.id === e.account) g = x
            if (g === null) {
                g = { id: e.account, items: [] }
                groups.push(g)
            }
            g.items.push(e)
        }
        if (groups.length > 0)
            pushSep()
        for (const g of groups) {
            const err = accountError(g.id)
            out.push({ text: sticker.framed(accountName(g.id) + (err.length > 0 ? "  · " + i18nc("the account's last fetch failed", "offline") : "")), role: "dim" })
            for (const e of g.items) {
                let head = ""
                if (e.kind === "todo")
                    head = (e.done ? "[x] " : "[ ] ")
                else if (e.time.length > 0)
                    head = e.time + " "
                else if (e.own && e.alarm === true)
                    head = "!"
                out.push({ text: sticker.framed(head + e.summary), role: e.done ? "dim" : "fg" })
                if (e.description.length > 0)
                    out.push({ text: sticker.framed("  " + e.description.split("\n")[0]), role: "dim" })
            }
        }
        if (notes.length > 1 || (notes.length === 1 && notes[0].uid.length > 0)) {
            pushSep()
            for (let i = 0; i < notes.length; i++)
                out.push({ note: true, line: i })
            out.push({ note: true, line: -1 })
        }
        pushSep()
        out.push({ editor: true })
        pushSep()
        out.push({ time: true })
        for (let k = 0; k < remindLineCount; k++)
            out.push({ remind: true, line: k })
        if (sticker.currentSaved)
            out.push({ deleteAction: true })
        pushSep()
        const where = noteAccount === "local" ? "" : "  · " + accountName(noteAccount)
        out.push({ text: sticker.framed(i18nc("the sticker's hint line", "Esc closes · an empty note deletes it") + where), role: "dim" })
        if (sticker.asciiFrame)
            out.push({ text: sticker.bottomRule(sticker.width_), role: "dim" })
        return out
    }

    component Line: Text {
        color: sticker.colorFg
        font.family: sticker.fontFamily
        font.pointSize: sticker.fontSize
        renderType: Text.NativeRendering
        textFormat: Text.PlainText
    }

    FocusScope {
        id: sheetContainer
        focus: true
        implicitWidth: column.width
        implicitHeight: column.height

        TextMetrics {
            id: cell
            font.family: sticker.fontFamily
            font.pointSize: sticker.fontSize
            text: "0"
        }

        Column {
            id: column
            spacing: 0

            Repeater {
                model: sticker.rows.length

                Item {
                    id: row
                    required property int index
                    readonly property var spec: sticker.rows[index] || ({ text: "", role: "dim" })
                    readonly property bool isSep: spec.sep === true
                    readonly property bool isEditor: spec.editor === true
                    readonly property bool isTime: spec.time === true
                    readonly property bool isRemind: spec.remind === true
                    readonly property bool isNote: spec.note === true
                    readonly property bool isDelete: spec.deleteAction === true
                    readonly property bool isPlain: !isSep && !isEditor && !isTime && !isRemind && !isNote && !isDelete
                    function claim() {
                        if (isEditor) {
                            editor.text = sticker.noteText
                            sticker.editorItem = editor
                        } else if (isTime) {
                            timeInput.text = sticker.noteTime
                            sticker.timeItem = timeInput
                        }
                    }
                    onIsEditorChanged: claim()
                    onIsTimeChanged: claim()
                    Component.onCompleted: claim()
                    Component.onDestruction: {
                        if (sticker.editorItem === editor) sticker.editorItem = null
                        if (sticker.timeItem === timeInput) sticker.timeItem = null
                    }
                    readonly property Item shownRow: isEditor ? editRow
                        : isTime ? timeRow
                        : isRemind ? remindRow
                        : isNote ? noteRow
                        : isDelete ? deleteRow
                        : lineText
                    width: isSep ? column.width : shownRow.width
                    height: isSep ? 7 : shownRow.height
                    opacity: index < sticker.revealed ? 1 : 0

                    Rectangle {
                        visible: row.isSep
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 1
                        color: sticker.colorDim
                        opacity: 0.35
                    }

                    readonly property var chars: row.isPlain ? Array.from(String(row.spec.text)) : []
                    readonly property bool sided: sticker.asciiFrame && chars.length >= 4
                        && chars[0] === sticker.f[3] && chars[chars.length - 1] === sticker.f[3]
                    Row {
                        id: lineText
                        visible: row.isPlain
                        Line {
                            text: row.sided ? row.chars.slice(0, 2).join("") : ""
                            color: sticker.colorDim
                        }
                        Line {
                            text: row.sided ? row.chars.slice(2, -2).join("") : row.chars.join("")
                            color: sticker.paint(row.isPlain ? row.spec.role : "dim")
                        }
                        Line {
                            text: row.sided ? row.chars.slice(-2).join("") : ""
                            color: sticker.colorDim
                        }
                    }

                    Row {
                        id: editRow
                        visible: row.isEditor
                        spacing: 0

                        Line {
                            visible: sticker.asciiFrame
                            text: sticker.asciiFrame ? (sticker.f[3] + " \n").repeat(Math.max(1, editor.lineCount)).replace(/\n$/, "") : ""
                            color: sticker.colorDim
                        }
                        TextEdit {
                            id: editor
                            width: sticker.width_ * cell.advanceWidth
                            font.family: sticker.fontFamily
                            font.pointSize: sticker.fontSize
                            color: sticker.colorNote
                            selectionColor: sticker.colorDim
                            wrapMode: TextEdit.Wrap
                            renderType: Text.NativeRendering
                            textFormat: TextEdit.PlainText
                            selectByMouse: true
                            onTextChanged: if (row.isEditor) sticker.noteText = text
                            Keys.onEscapePressed: sticker.visible = false
                        }
                        Line {
                            visible: sticker.asciiFrame
                            text: sticker.asciiFrame ? (" " + sticker.f[3] + "\n").repeat(Math.max(1, editor.lineCount)).replace(/\n$/, "") : ""
                            color: sticker.colorDim
                        }
                    }

                    Row {
                        id: noteRow
                        visible: row.isNote
                        readonly property bool adder: row.isNote && row.spec.line < 0
                        readonly property bool marked: row.isNote && row.spec.line === sticker.current
                        Line { visible: sticker.asciiFrame; text: sticker.f[3] + " "; color: sticker.colorDim }
                        Line {
                            text: !row.isNote ? ""
                                : sticker.pad(noteRow.adder ? "+ " + i18nc("the sticker's line that starts another note", "new note")
                                                            : (noteRow.marked ? "> " : "  ") + sticker.noteLabel(row.spec.line))
                            color: noteRow.marked ? sticker.colorNote : noteRow.adder ? sticker.colorDim : sticker.colorFg
                            MouseArea {
                                anchors.fill: parent
                                enabled: row.isNote
                                cursorShape: Qt.PointingHandCursor
                                onClicked: noteRow.adder ? sticker.addNote() : sticker.select(row.spec.line)
                            }
                        }
                        Line { visible: sticker.asciiFrame; text: " " + sticker.f[3]; color: sticker.colorDim }
                    }

                    Row {
                        id: timeRow
                        visible: row.isTime
                        Line { visible: sticker.asciiFrame; text: sticker.f[3] + " "; color: sticker.colorDim }
                        Line { text: sticker.labelTime.padEnd(sticker.labelWidth); color: sticker.colorDim }
                        TextInput {
                            id: timeInput
                            width: 5 * cell.advanceWidth
                            font.family: sticker.fontFamily
                            font.pointSize: sticker.fontSize
                            color: sticker.colorNote
                            selectionColor: sticker.colorDim
                            renderType: Text.NativeRendering
                            inputMask: "99:99;_"
                            selectByMouse: true
                            onTextEdited: if (row.isTime) sticker.noteTime = text
                            readonly property bool blank: text.replace(/[^0-9]/g, "").length === 0
                            onCursorPositionChanged: if (activeFocus && blank && cursorPosition !== 0) cursorPosition = 0
                            onActiveFocusChanged: if (activeFocus) Qt.callLater(() => blank ? (cursorPosition = 0) : selectAll())
                            Keys.onEscapePressed: sticker.visible = false
                            Keys.onReturnPressed: if (sticker.editorItem) sticker.editorItem.forceActiveFocus()
                        }
                        Line { text: " ".repeat(Math.max(0, sticker.width_ - sticker.labelWidth - 5)); color: sticker.colorDim }
                        Line { visible: sticker.asciiFrame; text: " " + sticker.f[3]; color: sticker.colorDim }
                    }

                    Row {
                        id: remindRow
                        visible: row.isRemind
                        readonly property var items: row.isRemind ? (sticker.remindLines[row.spec.line] || []) : []
                        Line { visible: sticker.asciiFrame; text: sticker.f[3] + " "; color: sticker.colorDim }
                        Line {
                            text: (row.spec.line === 0 ? sticker.labelRemind : "").padEnd(sticker.labelWidth)
                            color: sticker.colorDim
                        }
                        Repeater {
                            model: remindRow.items.length
                            Line {
                                required property int index
                                readonly property int choice: remindRow.items[index]
                                readonly property var c: sticker.choices[choice] || ({ text: "" })
                                readonly property bool marked: sticker.chosen(c)
                                text: (index > 0 ? " " : "") + (marked ? "> " : "  ") + c.text
                                color: marked ? sticker.colorNote : sticker.colorFg
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: sticker.choose(parent.choice)
                                }
                            }
                        }
                        Line {
                            text: " ".repeat(Math.max(0, sticker.width_ - sticker.labelWidth - sticker.usedWidth(remindRow.items)))
                            color: sticker.colorDim
                        }
                        Line { visible: sticker.asciiFrame; text: " " + sticker.f[3]; color: sticker.colorDim }
                    }

                    Row {
                        id: deleteRow
                        visible: row.isDelete
                        Line { visible: sticker.asciiFrame; text: sticker.f[3] + " "; color: sticker.colorDim }
                        Line {
                            text: sticker.pad(i18nc("delete button inside sticker popup", "[× delete note]"))
                            color: sticker.colorAccent
                            MouseArea {
                                anchors.fill: parent
                                enabled: row.isDelete
                                cursorShape: Qt.PointingHandCursor
                                onClicked: sticker.deleteCurrent()
                            }
                        }
                        Line { visible: sticker.asciiFrame; text: " " + sticker.f[3]; color: sticker.colorDim }
                    }
                }
            }
        }
    }
}
