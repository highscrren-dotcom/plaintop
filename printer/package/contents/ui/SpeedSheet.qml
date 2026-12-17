import QtQuick
import org.kde.plasma.core as PlasmaCore

// Compact print-speed selector built atop shared Sheet.qml.
// Sends POST /control/speed only when the relay is explicitly configured for
// LAN Only + Developer Mode (readOnly === false); otherwise shows all four
// profiles with a clear ACS / Cloud Mode read-only notice.
Sheet {
    id: sheet

    type: PlasmaCore.Dialog.PopupMenu
    location: PlasmaCore.Types.TopEdge

    property int currentLevel: 2
    property bool readOnly: true
    property bool busy: false
    property string errorText: ""
    property int focusedIndex: 1

    signal pickSpeed(int level)

    readonly property var profiles: [
        { level: 1, label: i18nc("print speed", "Silent") + " · 50%" },
        { level: 2, label: i18nc("print speed", "Standard") + " · 100%" },
        { level: 3, label: i18nc("print speed", "Sport") + " · 124%" },
        { level: 4, label: i18nc("print speed", "Ludicrous") + " · 166%" }
    ]

    readonly property string heading: i18n("Print Speed")
    readonly property var footerLines: {
        const out = []
        if (busy)
            out.push({ text: i18n("Sending command…"), role: "value" })
        if (errorText.length > 0)
            out.push({ text: errorText, role: "accent" })
        if (readOnly) {
            out.push({ text: i18n("Read-only (ACS / Cloud Mode)"), role: "dim" })
            out.push({ text: i18n("Control needs LAN + Dev Mode"), role: "dim" })
        }
        return out
    }

    animation: 1
    rowCount: rows.length
    columns: sheetColumns

    function openFor(level, isReadOnly, anchor) {
        currentLevel = Math.max(1, Math.min(4, Math.round(Number(level || 2))))
        readOnly = Boolean(isReadOnly)
        busy = false
        errorText = ""
        focusedIndex = currentLevel - 1
        visualParent = anchor
        beginReveal()
        visible = true
    }

    function choose(index) {
        if (readOnly || busy || index < 0 || index >= profiles.length)
            return
        pickSpeed(profiles[index].level)
    }

    onVisibleChanged: if (visible) Qt.callLater(() => column.forceActiveFocus())

    readonly property int sheetColumns: {
        let w = Array.from(heading).length + 4
        for (let i = 0; i < profiles.length; i++)
            w = Math.max(w, Array.from(profiles[i].label).length + 4)
        for (let i = 0; i < footerLines.length; i++)
            w = Math.max(w, Array.from(footerLines[i].text).length + 2)
        return Math.max(24, Math.min(52, w))
    }

    readonly property var rows: {
        const out = []
        if (sheet.asciiFrame) {
            out.push({ text: sheet.topRule(heading, sheetColumns), role: "dim", pick: -1 })
        } else {
            out.push({ text: sheet.pad(heading, sheetColumns), role: "accent", pick: -1 })
            out.push({ sep: true, text: "", role: "dim", pick: -1 })
        }
        for (let i = 0; i < profiles.length; i++) {
            const p = profiles[i]
            const active = p.level === currentLevel
            const mark = active ? "● " : "  "
            const role = active ? "accent" : (!readOnly && i === focusedIndex ? "value" : (readOnly ? "dim" : "fg"))
            out.push({ text: sheet.framed(mark + p.label, sheetColumns), role: role, pick: readOnly ? -1 : i })
        }
        if (footerLines.length > 0) {
            out.push({ sep: !sheet.asciiFrame, text: sheet.asciiFrame ? sheet.midRule(sheetColumns) : "", role: "dim", pick: -1 })
            for (let j = 0; j < footerLines.length; j++)
                out.push({ text: sheet.framed(footerLines[j].text, sheetColumns), role: footerLines[j].role, pick: -1 })
        }
        if (sheet.asciiFrame)
            out.push({ text: sheet.bottomRule(sheetColumns), role: "dim", pick: -1 })
        return out
    }

    component Piece: Text {
        font.family: sheet.fontFamily
        font.pointSize: sheet.fontSize
        renderType: Text.NativeRendering
        textFormat: Text.PlainText
    }

    Column {
        id: column
        spacing: 0
        focus: true

        Keys.onEscapePressed: sheet.visible = false
        Keys.onUpPressed: if (!sheet.readOnly) sheet.focusedIndex = (sheet.focusedIndex + sheet.profiles.length - 1) % sheet.profiles.length
        Keys.onDownPressed: if (!sheet.readOnly) sheet.focusedIndex = (sheet.focusedIndex + 1) % sheet.profiles.length
        Keys.onReturnPressed: sheet.choose(sheet.focusedIndex)
        Keys.onEnterPressed: sheet.choose(sheet.focusedIndex)
        Keys.onSpacePressed: sheet.choose(sheet.focusedIndex)

        Repeater {
            model: sheet.rows.length

            Item {
                id: row
                required property int index
                readonly property var spec: sheet.rows[index] || ({ text: "", role: "dim", pick: -1 })
                readonly property bool isSep: spec.sep === true
                width: isSep ? column.width : rowText.width
                height: isSep ? 7 : rowText.height

                Rectangle {
                    visible: row.isSep
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 1
                    color: sheet.colorDim
                    opacity: 0.35
                }

                readonly property var chars: row.isSep ? [] : Array.from(String(row.spec.text))
                readonly property bool sided: sheet.asciiFrame && chars.length >= 4 && chars[0] === sheet.f[3] && chars[chars.length - 1] === sheet.f[3]
                Row {
                    id: rowText
                    visible: !row.isSep
                    Piece {
                        text: row.sided ? row.chars.slice(0, 2).join("") : ""
                        color: sheet.colorDim
                    }
                    Piece {
                        text: row.sided ? row.chars.slice(2, -2).join("") : row.chars.join("")
                        color: sheet.paint(row.spec.role)
                    }
                    Piece {
                        text: row.sided ? row.chars.slice(-2).join("") : ""
                        color: sheet.colorDim
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: row.spec.pick >= 0 && !sheet.busy
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: sheet.focusedIndex = row.spec.pick
                    onClicked: sheet.choose(row.spec.pick)
                }
            }
        }
    }

    Component.onCompleted: sheet.focusBody()
}
