import QtQuick
import org.kde.plasma.core as PlasmaCore
import "Styles.js" as Styles

// Unified popup window for ActionMenu, Sticker and Reminder:
// PlasmaCore.Dialog with NoBackground, shared frame/chrome styling, paper surface,
// unfold/fade animation and automatic implicit size syncing (docs/GOTCHAS.md).
PlasmaCore.Dialog {
    id: sheet

    location: PlasmaCore.Types.Floating
    backgroundHints: PlasmaCore.Dialog.NoBackground
    hideOnWindowDeactivate: true

    property string designStyle: "plainext"
    property string fontFamily: "JetBrainsMono Nerd Font Mono"
    property int fontSize: 10
    property color colorFg: "#C8CCD4"
    property color colorAccent: "#E05561"
    property color colorDim: "#6B7280"
    property color colorValue: "#8FB6E0"
    property color colorNote: "#8FB6E0"
    property color colorHoliday: "#C8A35A"
    property color colorPaper: "#141820"
    property int paperOpacity: 94
    property string frame: "┌─┐│└┘├┤"
    property int columns: 40
    property int animation: 2   // 0 none, 1 fade, 2 unfold
    property int rowCount: 0

    default property alias contentData: body.data

    readonly property var styleSpec: Styles.get(designStyle)
    readonly property bool asciiFrame: styleSpec.popupMode === "ascii"
    readonly property int width_: Math.max(16, columns)
    readonly property var f: {
        const a = Array.from(frame)
        while (a.length < 8) a.push(a.length === 1 ? a[0] : "+")
        return a
    }

    function pad(text, w) {
        const lim = w !== undefined ? w : width_
        const chars = Array.from(String(text || ""))
        if (chars.length > lim)
            return chars.slice(0, Math.max(0, lim - 1)).join("") + "…"
        return String(text || "") + " ".repeat(Math.max(0, lim - chars.length))
    }
    function framed(text, w) {
        const inner = pad(text, w)
        return asciiFrame ? (f[3] + " " + inner + " " + f[3]) : inner
    }
    function topRule(heading, w) {
        const lim = w !== undefined ? w : width_
        const h = String(heading || "")
        if (asciiFrame) {
            const t = Array.from(h).length > 0 ? " " + pad(h, Math.min(Array.from(h).length, Math.max(1, lim - 2))) + " " : ""
            return f[0] + f[1] + t + f[1].repeat(Math.max(0, lim + 1 - Array.from(t).length)) + f[2]
        }
        return h
    }
    function bottomRule(w) {
        const lim = w !== undefined ? w : width_
        return asciiFrame ? (f[4] + f[1].repeat(lim + 2) + f[5]) : ""
    }
    function midRule(w) {
        const lim = w !== undefined ? w : width_
        return asciiFrame ? (f[6] + f[1].repeat(lim + 2) + f[7]) : "─".repeat(lim)
    }
    function paint(role) {
        switch (role) {
        case "accent": return sheet.colorAccent
        case "dim": return sheet.colorDim
        case "value": return sheet.colorValue
        case "note": return sheet.colorNote
        case "holiday": return sheet.colorHoliday
        default: return sheet.colorFg
        }
    }

    property int revealed: 1000
    function beginReveal() {
        revealed = animation === 2 ? 0 : 1000
    }
    function focusBody() {
        body.forceActiveFocus()
    }
    function syncSize() {
        rootItem.width = rootItem.implicitWidth
        rootItem.height = rootItem.implicitHeight
    }
    onVisibleChanged: {
        if (visible) {
            syncSize()
            if (animation === 2)
                unfold.restart()
        }
    }

    // All non-Item helpers MUST stay inside mainItem (GOTCHAS.md #10).
    mainItem: FocusScope {
        id: rootItem
        focus: true

        readonly property int padLeft: sheet.asciiFrame ? 0 : (12 + sheet.styleSpec.padLeftExtra)
        readonly property int padRight: sheet.asciiFrame ? 0 : 12
        readonly property int padY: sheet.asciiFrame ? 0 : 10

        Timer {
            id: unfold
            interval: 22
            repeat: true
            running: false
            onTriggered: {
                sheet.revealed++
                if (sheet.revealed > Math.max(1, sheet.rowCount))
                    stop()
            }
        }

        implicitWidth: body.implicitWidth + padLeft + padRight
        implicitHeight: body.implicitHeight + 2 * padY
        // PlasmaCore.Dialog keeps its first size if only bound declaratively (GOTCHAS.md).
        onImplicitWidthChanged: width = implicitWidth
        onImplicitHeightChanged: height = implicitHeight

        StyleChrome {
            anchors.fill: parent
            styleId: sheet.styleSpec.surface ? sheet.designStyle : "card"
            colorFg: sheet.colorFg
            colorAccent: sheet.colorAccent
            colorDim: sheet.colorDim
            colorValue: sheet.colorValue
            colorPaper: sheet.colorPaper
            paperOpacity: sheet.paperOpacity
            visible: !sheet.asciiFrame
        }

        Rectangle {
            visible: sheet.asciiFrame
            anchors.fill: parent
            color: sheet.colorPaper
            opacity: sheet.paperOpacity / 100
        }

        FocusScope {
            id: body
            focus: true
            x: rootItem.padLeft
            y: rootItem.padY
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
            opacity: sheet.visible || sheet.animation !== 1 ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: sheet.animation === 1 ? 140 : 0 } }
        }
    }
}
