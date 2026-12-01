import QtQuick
import org.kde.plasma.core as PlasmaCore

// The menu of an active line, built atop shared Sheet.qml:
// displays the line's actions, destructive confirmations, or command error notices
// in the active widget design style.
Sheet {
    id: menu

    type: PlasmaCore.Dialog.PopupMenu
    location: PlasmaCore.Types.TopEdge

    property var action: ({ title: "", items: [] })
    property int mode: 0               // 0 items, 1 question, 2 notice
    property var pending: null
    property string noticeText: ""
    property int current: 0
    signal run(var item)

    animation: 1
    rowCount: rows.length
    columns: menuColumns

    function openMenu(act, anchor) {
        action = act
        mode = 0
        current = 0
        visualParent = anchor
        beginReveal()
        visible = true
    }
    function ask(act, it, anchor) {
        action = act
        pending = it
        mode = 1
        current = 1
        visualParent = anchor
        beginReveal()
        visible = true
    }
    function notice(title, text, anchor) {
        action = { title: title, items: [] }
        noticeText = String(text || "")
        mode = 2
        current = 0
        visualParent = anchor
        beginReveal()
        visible = true
    }

    readonly property var effectiveItems: {
        const items = (action && action.items) ? action.items.slice() : []
        if (mode === 0 && !items.some(it => it && it.configure === true)) {
            items.push({
                text: i18nc("line action: open the widget's settings dialog", "widget settings…"),
                configure: true
            })
        }
        return items
    }

    readonly property var options: {
        switch (mode) {
        case 1: return [i18nc("the question before a destructive action: proceed", "yes"),
                        i18nc("the question before a destructive action: leave it", "no")]
        case 2: return [i18nc("closes a notice", "ok")]
        }
        const out = []
        for (let i = 0; i < effectiveItems.length; i++)
            out.push(String(effectiveItems[i].text))
        return out
    }

    readonly property string heading: {
        const t = (action && action.title) ? String(action.title) : ""
        if (mode === 1 && pending)
            return (t.length > 0 ? t + ": " : "") + String(pending.text) + "?"
        return t
    }

    function choose(index) {
        if (index < 0 || index >= options.length) return
        if (mode === 0) {
            const it = effectiveItems[index]
            if (it.confirm) {
                pending = it
                mode = 1
                current = 1
                return
            }
            visible = false
            run(it)
        } else if (mode === 1) {
            const it = pending
            visible = false
            if (index === 0) run(it)
        } else {
            visible = false
        }
    }

    onVisibleChanged: if (visible) Qt.callLater(() => column.forceActiveFocus())

    readonly property var noticeLines: {
        if (mode !== 2) return []
        return noticeText.split("\n").filter(l => l.trim().length > 0).slice(0, 6)
    }

    readonly property int menuColumns: {
        let w = Array.from(heading).length + 2
        for (let i = 0; i < options.length; i++) w = Math.max(w, Array.from(options[i]).length + 2)
        for (let i = 0; i < noticeLines.length; i++) w = Math.max(w, Array.from(noticeLines[i]).length)
        return Math.max(16, Math.min(60, w))
    }

    readonly property var rows: {
        const out = []
        if (menu.asciiFrame) {
            out.push({ text: menu.topRule(heading, menuColumns), role: "dim", pick: -1 })
        } else if (heading.length > 0) {
            out.push({ text: menu.pad(heading, menuColumns), role: "accent", pick: -1 })
            out.push({ sep: true, text: "", role: "dim", pick: -1 })
        }
        for (let i = 0; i < noticeLines.length; i++)
            out.push({ text: menu.framed(noticeLines[i], menuColumns), role: "fg", pick: -1 })
        for (let i = 0; i < options.length; i++)
            out.push({ text: menu.framed((i === current ? "> " : "  ") + options[i], menuColumns),
                       role: i === current ? "value" : "fg", pick: i })
        if (menu.asciiFrame)
            out.push({ text: menu.bottomRule(menuColumns), role: "dim", pick: -1 })
        return out
    }

    component Piece: Text {
        font.family: menu.fontFamily
        font.pointSize: menu.fontSize
        renderType: Text.NativeRendering
        textFormat: Text.PlainText
    }

    Column {
        id: column
        spacing: 0
        focus: true

        Keys.onEscapePressed: menu.visible = false
        Keys.onUpPressed: menu.current = (menu.current + menu.options.length - 1) % Math.max(1, menu.options.length)
        Keys.onDownPressed: menu.current = (menu.current + 1) % Math.max(1, menu.options.length)
        Keys.onReturnPressed: menu.choose(menu.current)
        Keys.onEnterPressed: menu.choose(menu.current)
        Keys.onSpacePressed: menu.choose(menu.current)

        Repeater {
            model: menu.rows.length

            Item {
                id: row
                required property int index
                readonly property var spec: menu.rows[index] || ({ text: "", role: "dim", pick: -1 })
                readonly property bool isSep: spec.sep === true
                width: isSep ? column.width : rowText.width
                height: isSep ? 7 : rowText.height

                Rectangle {
                    visible: row.isSep
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 1
                    color: menu.colorDim
                    opacity: 0.35
                }

                readonly property var chars: row.isSep ? [] : Array.from(String(row.spec.text))
                readonly property bool sided: menu.asciiFrame && chars.length >= 4 && chars[0] === menu.f[3]
                                              && chars[chars.length - 1] === menu.f[3]
                Row {
                    id: rowText
                    visible: !row.isSep
                    Piece {
                        text: row.sided ? row.chars.slice(0, 2).join("") : ""
                        color: menu.colorDim
                    }
                    Piece {
                        text: row.sided ? row.chars.slice(2, -2).join("") : row.chars.join("")
                        color: menu.paint(row.spec.role)
                    }
                    Piece {
                        text: row.sided ? row.chars.slice(-2).join("") : ""
                        color: menu.colorDim
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: row.spec.pick >= 0
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: menu.current = row.spec.pick
                    onClicked: menu.choose(row.spec.pick)
                }
            }
        }
    }

    Component.onCompleted: menu.focusBody()
}
