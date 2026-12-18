import QtQuick

// View side of the text monitor: draws the line descriptors that MonitorData builds.
// Supports PlainExt text-only rendering and 10 unified styled visual modes via styleSpec.
Item {
    id: view

    property var lines: []
    property var lines2: []
    // The second column's left edge in pixels; 0 puts it at half the width.
    property int secondColumn: 0

    property string fontFamily: "JetBrainsMono Nerd Font Mono"
    property int fontSize: 10
    property int padLeft: 48
    property int padTop: 44
    property int innerPadLeft: 0
    property int innerPadTop: 0

    property string designStyle: "plainext"
    property var styleSpec: ({})

    // Palette carried over from conky/plainext.conf — the same PlainExt.
    property color colorFg: "#C8CCD4"
    property color colorAccent: "#E05561"
    property color colorDim: "#6B7280"
    property color colorValue: "#8FB6E0"

    // The line whose menu is open keeps its frame: the column (1 or 2) and the index.
    property int framedColumn: -1
    property int framedIndex: -1

    signal activate(var action, int button, int column, int index, rect area)

    readonly property string barMode: String((styleSpec && styleSpec.barMode) || "text")
    readonly property string ruleMode: String((styleSpec && styleSpec.ruleMode) || "text")
    readonly property string ruleChar: String((styleSpec && styleSpec.ruleChar) || "-")
    readonly property string barFillChar: String((styleSpec && styleSpec.barFillChar) || "/")
    readonly property string barEmptyChar: String((styleSpec && styleSpec.barEmptyChar) || " ")
    readonly property bool barGlow: Boolean(styleSpec && styleSpec.glow)
    readonly property int hoverRadius: Math.min(6, Number(styleSpec && styleSpec.radius) || 0)

    TextMetrics {
        id: cell
        font.family: view.fontFamily
        font.pointSize: view.fontSize
        text: "0"
    }
    Text {
        id: lineProbe
        visible: false
        text: "0"
        font.family: view.fontFamily
        font.pointSize: view.fontSize
        renderType: Text.NativeRendering
        textFormat: Text.PlainText
    }
    readonly property real charWidth: Math.max(1, cell.advanceWidth)
    readonly property real lineHeight: Math.max(1, lineProbe.implicitHeight)
    readonly property real contentHeight: Math.max(leftColumn.implicitHeight, rightColumn.visible ? rightColumn.implicitHeight : 0) + innerPadTop * 2

    function paint(role) {
        switch (role) {
        case "accent": return view.colorAccent
        case "dim": return view.colorDim
        case "value": return view.colorValue
        default: return view.colorFg
        }
    }

    function textBar(pct, width, fillCh, emptyCh) {
        const w = Math.max(1, width)
        const k = Math.max(0, Math.min(w, Math.round((Number(pct) || 0) * w / 100)))
        const fc = Array.from(String(fillCh || "/"))[0] || "/"
        const ec = Array.from(String(emptyCh || " "))[0] || " "
        return fc.repeat(k) + ec.repeat(w - k)
    }

    function activeAt(x, y) {
        const columns = [leftColumn, rightColumn]
        for (let i = 0; i < columns.length; i++) {
            const col = columns[i]
            if (!col.visible) continue
            const c = col.childAt(x - col.x, y - col.y)
            if (c && c.active === true) return true
        }
        return false
    }

    function activeBounds() {
        let r = null
        const columns = [leftColumn, rightColumn]
        for (let i = 0; i < columns.length; i++) {
            const col = columns[i]
            if (!col.visible) continue
            for (let k = 0; k < col.children.length; k++) {
                const c = col.children[k]
                if (!c || c.active !== true) continue
                const x0 = col.x + c.x, y0 = col.y + c.y, x1 = x0 + c.width, y1 = y0 + c.height
                r = r === null ? [x0, y0, x1, y1]
                               : [Math.min(r[0], x0), Math.min(r[1], y0), Math.max(r[2], x1), Math.max(r[3], y1)]
            }
        }
        return r === null ? Qt.rect(0, 0, 0, 0) : Qt.rect(r[0], r[1], r[2] - r[0], r[3] - r[1])
    }

    // PlainText prevents accidental edit-mode long press under partial containment masks (GOTCHAS.md).
    component Line: Text {
        color: view.colorFg
        font.family: view.fontFamily
        font.pointSize: view.fontSize
        renderType: Text.NativeRendering
        textFormat: Text.PlainText
    }

    component LineColumn: Column {
        id: column
        property var items: []
        property int which: 1
        spacing: 0

        Repeater {
            model: column.items.length

            Item {
                id: lineItem
                required property int index
                readonly property var modelData: column.items[index] || ({ kind: "parts", parts: [] })
                readonly property var action: modelData.action || null
                readonly property bool active: action !== null && action !== undefined
                readonly property bool isSep: modelData.separator === true
                readonly property bool isGraphicalSep: isSep
                    && (view.ruleMode === "line" || view.ruleMode === "subtle" || view.ruleMode === "accent")
                readonly property bool isGraphicalBar: modelData.kind !== "clock"
                    && modelData.bar !== undefined
                    && (view.barMode === "graphical" || view.barMode === "pill"
                        || view.barMode === "segmented" || view.barMode === "hairline")
                readonly property bool isTextStyledBar: modelData.kind !== "clock"
                    && modelData.bar !== undefined
                    && (view.barMode === "block" || view.barMode === "hash")

                implicitWidth: modelData.kind === "clock" ? clockRow.implicitWidth
                    : (isGraphicalSep ? sepRow.implicitWidth
                    : (isGraphicalBar ? graphBarRow.implicitWidth
                    : (isTextStyledBar ? styledTextBarRow.implicitWidth : partsRow.implicitWidth)))
                implicitHeight: modelData.kind === "clock" ? clockRow.implicitHeight
                    : (isGraphicalSep ? sepRow.implicitHeight
                    : (isGraphicalBar ? graphBarRow.implicitHeight
                    : (isTextStyledBar ? styledTextBarRow.implicitHeight : partsRow.implicitHeight)))

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -2
                    radius: view.hoverRadius
                    color: view.colorValue
                    opacity: !lineItem.active ? 0
                        : (area.containsMouse ? 0.10
                           : ((view.framedColumn === column.which && view.framedIndex === lineItem.index) ? 0.06 : 0))
                    border.width: 1
                    border.color: view.colorValue
                    visible: lineItem.active
                             && (area.containsMouse
                                 || (view.framedColumn === column.which && view.framedIndex === lineItem.index))
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    enabled: lineItem.active
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => view.activate(lineItem.action, mouse.button, column.which, lineItem.index,
                                                      lineItem.mapToItem(view, 0, 0, lineItem.width, lineItem.height))
                }

                Row {
                    id: clockRow
                    visible: modelData.kind === "clock"
                    spacing: 0

                    Line {
                        id: bigClock
                        text: clockRow.visible ? modelData.big : ""
                        font.pointSize: view.fontSize * 3.4
                        font.bold: true
                        color: view.colorAccent
                    }

                    Line {
                        text: clockRow.visible ? modelData.small : ""
                        font.pointSize: view.fontSize * 1.5
                        color: view.colorValue
                        anchors.baseline: bigClock.baseline
                    }
                }

                // Styled graphical separator
                Item {
                    id: sepRow
                    visible: lineItem.isGraphicalSep
                    readonly property int sepCols: (lineItem.modelData.parts && lineItem.modelData.parts.length > 0)
                        ? Array.from(String(lineItem.modelData.parts[0].text || "")).length : 35
                    implicitWidth: Math.max(40, Math.round(sepCols * view.charWidth))
                    implicitHeight: view.lineHeight
                    width: implicitWidth
                    height: implicitHeight

                    Rectangle {
                        visible: view.ruleMode === "accent"
                        x: 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: 10
                        height: 2
                        color: view.colorAccent
                        opacity: 0.9
                    }
                    Rectangle {
                        x: view.ruleMode === "accent" ? 14 : 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, parent.width - x)
                        height: 1
                        color: view.ruleMode === "accent" ? view.colorAccent
                            : (view.ruleMode === "subtle" ? view.colorFg : view.colorDim)
                        opacity: view.ruleMode === "accent" ? 0.65 : (view.ruleMode === "subtle" ? 0.16 : 0.45)
                    }
                }

                // Styled graphical bar line (glass, card, pill, neon, paper, cyberhud, minimal, sidebar)
                Row {
                    id: graphBarRow
                    visible: lineItem.isGraphicalBar
                    spacing: 0
                    readonly property var b: lineItem.modelData.bar || ({ label: "", width: 10, pct: 0, valueText: "", tail: "", warn: false })
                    readonly property color barFillCol: b.warn ? view.colorAccent : view.colorValue

                    Line {
                        text: graphBarRow.visible ? (graphBarRow.b.label + " ") : ""
                        color: graphBarRow.b.warn ? view.colorAccent : view.colorFg
                    }
                    Item {
                        width: Math.max(24, Math.round(graphBarRow.b.width * view.charWidth))
                        height: view.lineHeight

                        readonly property real frac: Math.max(0, Math.min(1, graphBarRow.b.pct / 100))
                        readonly property int trackH: view.barMode === "hairline" ? 2
                            : (view.barMode === "pill" ? 7 : (view.barMode === "segmented" ? 6 : 5))
                        readonly property real rad: (view.barMode === "pill" || view.barMode === "graphical")
                            ? Math.floor(trackH / 2) : 0

                        Item {
                            visible: view.barMode !== "segmented"
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: parent.trackH

                            Rectangle {
                                anchors.fill: parent
                                radius: parent.parent.rad
                                color: view.colorDim
                                opacity: view.barMode === "hairline" ? 0.28 : 0.22
                            }
                            Rectangle {
                                visible: view.barGlow && parent.parent.frac > 0
                                x: 0; y: -1
                                width: Math.max(2, Math.round(parent.width * parent.parent.frac))
                                height: parent.height + 2
                                radius: parent.parent.rad + 1
                                color: graphBarRow.barFillCol
                                opacity: 0.28
                            }
                            Rectangle {
                                x: 0; y: 0
                                width: parent.parent.frac > 0 ? Math.max(2, Math.round(parent.width * parent.parent.frac)) : 0
                                height: parent.height
                                radius: parent.parent.rad
                                color: graphBarRow.barFillCol
                                opacity: 0.95
                            }
                            Rectangle {
                                visible: view.barMode === "hairline"
                                width: 5; height: 5; radius: 2.5
                                x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * parent.parent.frac) - 2))
                                anchors.verticalCenter: parent.verticalCenter
                                color: graphBarRow.barFillCol
                            }
                        }

                        Row {
                            visible: view.barMode === "segmented"
                            anchors.verticalCenter: parent.verticalCenter
                            readonly property int segCount: Math.max(4, Math.min(20, Math.floor(parent.width / 8)))
                            readonly property real segGap: 2
                            readonly property real segW: Math.max(2, (parent.width - (segCount - 1) * segGap) / segCount)
                            readonly property int lit: Math.round(parent.frac * segCount)
                            spacing: segGap

                            Repeater {
                                model: parent.segCount
                                Rectangle {
                                    required property int index
                                    width: parent.segW
                                    height: parent.parent.trackH
                                    color: index < parent.lit ? graphBarRow.barFillCol : view.colorDim
                                    opacity: index < parent.lit ? 0.95 : 0.22
                                }
                            }
                        }
                    }
                    Line {
                        text: graphBarRow.visible ? (" " + graphBarRow.b.valueText) : ""
                        color: graphBarRow.b.warn ? view.colorAccent : view.colorValue
                    }
                    Line {
                        text: graphBarRow.visible ? graphBarRow.b.tail : ""
                        color: graphBarRow.b.warn ? view.colorAccent : view.colorFg
                    }
                }

                // Styled text bar line (Terminal Box block chars / Retro CRT hash chars)
                Row {
                    id: styledTextBarRow
                    visible: lineItem.isTextStyledBar
                    spacing: 0
                    readonly property var b: lineItem.modelData.bar || ({ label: "", width: 10, pct: 0, valueText: "", tail: "", warn: false })

                    Line {
                        text: styledTextBarRow.visible
                            ? (styledTextBarRow.b.label + " " + view.textBar(styledTextBarRow.b.pct, styledTextBarRow.b.width, view.barFillChar, view.barEmptyChar) + " ")
                            : ""
                        color: styledTextBarRow.b.warn ? view.colorAccent : view.colorFg
                    }
                    Line {
                        text: styledTextBarRow.visible ? styledTextBarRow.b.valueText : ""
                        color: styledTextBarRow.b.warn ? view.colorAccent : view.colorValue
                    }
                    Line {
                        text: styledTextBarRow.visible ? styledTextBarRow.b.tail : ""
                        color: styledTextBarRow.b.warn ? view.colorAccent : view.colorFg
                    }
                }

                // Standard PlainExt text parts (and double/text styled rules)
                Row {
                    id: partsRow
                    visible: modelData.kind !== "clock" && !lineItem.isGraphicalSep && !lineItem.isGraphicalBar && !lineItem.isTextStyledBar
                    spacing: 0

                    Repeater {
                        model: partsRow.visible ? lineItem.modelData.parts.length : 0

                        Line {
                            required property int index
                            readonly property var part: lineItem.modelData.parts[index] || ({ text: "", role: "fg" })
                            text: (lineItem.isSep && (view.ruleMode === "double" || view.ruleChar !== "-"))
                                ? Array.from(view.ruleChar)[0].repeat(Array.from(String(part.text || "")).length)
                                : part.text
                            color: view.paint(part.role)
                        }
                    }
                }
            }
        }
    }

    LineColumn {
        id: leftColumn
        x: view.padLeft + view.innerPadLeft
        y: view.padTop + view.innerPadTop
        items: view.lines
        which: 1
    }

    LineColumn {
        id: rightColumn
        x: (view.secondColumn > 0 ? view.secondColumn : Math.round(view.width / 2)) + Math.round(view.innerPadLeft / 2)
        y: view.padTop + view.innerPadTop
        items: view.lines2
        which: 2
        visible: items.length > 0
    }
}
