import QtQuick
import org.kde.plasma.core as PlasmaCore

// Safe interactive control sheet built atop shared Sheet.qml.
// Zero raw G-code input; mandatory 2-step confirmation for stop, nozzle/bed
// heating, and AMS 2 Pro drying start.
Sheet {
    id: sheet

    type: PlasmaCore.Dialog.PopupMenu
    location: PlasmaCore.Types.TopEdge

    property string mode: "notice"      // "confirm_stop" | "temp" | "fan" | "ams_dry" | "notice"
    property bool confirming: false
    property bool busy: false
    property string errorText: ""
    property string noticeTitle: ""

    property string target: "nozzle"    // "nozzle" | "bed"
    property int tempValue: 0
    property int maxTemp: 300

    property string fanName: "cooling"  // "cooling" | "aux" | "chamber"
    property int fanPercent: 0

    property int amsId: 0
    property bool amsIsDrying: false
    property int dryTemp: 55
    property int dryDuration: 6
    property bool rotateTray: false

    signal submitControl(string endpoint, var payload)

    animation: 1
    rowCount: rows.length
    columns: sheetColumns

    function _reset(anchor) {
        confirming = false
        busy = false
        errorText = ""
        visualParent = anchor
        beginReveal()
        visible = true
    }

    function openStopConfirm(anchor) {
        mode = "confirm_stop"
        _reset(anchor)
    }

    function openTemp(tgt, currentTarget, maxVal, anchor) {
        mode = "temp"
        target = tgt === "bed" ? "bed" : "nozzle"
        maxTemp = Math.max(0, Math.round(Number(maxVal || (target === "bed" ? 100 : 300))))
        tempValue = Math.max(0, Math.min(maxTemp, Math.round(Number(currentTarget || 0))))
        _reset(anchor)
    }

    function openFan(fan, currentPct, anchor) {
        mode = "fan"
        fanName = fan
        fanPercent = Math.max(0, Math.min(100, Math.round(Number(currentPct || 0))))
        _reset(anchor)
    }

    function openAmsDry(unitId, isDrying, anchor) {
        mode = "ams_dry"
        amsId = Math.max(0, Math.min(3, Math.round(Number(unitId || 0))))
        amsIsDrying = Boolean(isDrying)
        dryTemp = 55
        dryDuration = 6
        rotateTray = false
        _reset(anchor)
    }

    function showNotice(title, text, anchor) {
        mode = "notice"
        noticeTitle = String(title || i18n("Printer Control"))
        _reset(anchor)
        errorText = String(text || "")
    }

    function _clampTemp(v) {
        return Math.max(0, Math.min(maxTemp, Math.round(v)))
    }

    function _fanTitle() {
        if (fanName === "aux") return i18n("Aux Fan")
        if (fanName === "chamber") return i18n("Chamber Fan")
        return i18n("Part Cooling Fan")
    }

    readonly property string heading: {
        switch (mode) {
        case "confirm_stop": return i18n("Stop Print")
        case "temp": return target === "bed" ? i18n("Bed Temperature") : i18n("Nozzle Temperature")
        case "fan": return _fanTitle()
        case "ams_dry": return i18n("AMS #%1 Drying", amsId + 1)
        default: return noticeTitle.length > 0 ? noticeTitle : i18n("Printer Control")
        }
    }

    readonly property var bodyItems: {
        const out = []
        if (mode === "confirm_stop") {
            out.push({ text: i18n("Stop current print job?"), role: "accent", act: "" })
            out.push({ text: i18n("[ yes, stop print ]"), role: "accent", act: "stop_yes" })
            out.push({ text: i18n("[ cancel ]"), role: "fg", act: "close" })
            return out
        }
        if (mode === "temp") {
            if (confirming) {
                out.push({ text: target === "bed" ? i18n("Set bed to %1°C?", tempValue) : i18n("Set nozzle to %1°C?", tempValue), role: "accent", act: "" })
                out.push({ text: i18n("[ yes, apply ]"), role: "accent", act: "temp_send" })
                out.push({ text: i18n("[ back ]"), role: "fg", act: "back" })
                return out
            }
            out.push({ text: i18n("Target: %1°C (0..%2)", tempValue, maxTemp), role: "value", act: "" })
            out.push({ text: "[-10°]", role: "fg", act: "t:-10" })
            out.push({ text: "[-5°]", role: "fg", act: "t:-5" })
            out.push({ text: "[+5°]", role: "fg", act: "t:+5" })
            out.push({ text: "[+10°]", role: "fg", act: "t:+10" })
            out.push({ text: i18n("Off (0°)"), role: "dim", act: "ts:0" })
            if (target === "nozzle") {
                out.push({ text: "PLA (220°)", role: "fg", act: "ts:220" })
                out.push({ text: "PETG (250°)", role: "fg", act: "ts:250" })
                out.push({ text: "ABS (270°)", role: "fg", act: "ts:270" })
            } else {
                out.push({ text: "PLA (55°)", role: "fg", act: "ts:55" })
                out.push({ text: "PETG (70°)", role: "fg", act: "ts:70" })
                out.push({ text: "ABS (95°)", role: "fg", act: "ts:95" })
            }
            out.push({ text: i18n("[ apply %1°C ]", tempValue), role: "accent", act: "confirm" })
            out.push({ text: i18n("[ cancel ]"), role: "dim", act: "close" })
            return out
        }
        if (mode === "fan") {
            out.push({ text: i18n("Current: %1%", fanPercent), role: "dim", act: "" })
            const presets = [0, 25, 50, 75, 100]
            for (let i = 0; i < presets.length; i++) {
                const p = presets[i]
                const mark = Math.abs(fanPercent - p) <= 7 ? "● " : "  "
                out.push({ text: mark + p + "%", role: Math.abs(fanPercent - p) <= 7 ? "accent" : "fg", act: "f:" + p })
            }
            out.push({ text: i18n("[ cancel ]"), role: "dim", act: "close" })
            return out
        }
        if (mode === "ams_dry") {
            if (amsIsDrying) {
                out.push({ text: i18n("Active drying cycle"), role: "value", act: "" })
                out.push({ text: i18n("[ stop drying ]"), role: "accent", act: "dry_stop" })
                out.push({ text: i18n("[ cancel ]"), role: "fg", act: "close" })
                return out
            }
            if (confirming) {
                out.push({ text: i18n("Start AMS #%1: %2°C / %3h?", amsId + 1, dryTemp, dryDuration), role: "accent", act: "" })
                out.push({ text: i18n("[ yes, start ]"), role: "accent", act: "dry_send" })
                out.push({ text: i18n("[ back ]"), role: "fg", act: "back" })
                return out
            }
            out.push({ text: i18n("Temp: %1°C (45..65)", dryTemp), role: "value", act: "" })
            out.push({ text: i18n("Temp -5°C"), role: "fg", act: "dt:-5" })
            out.push({ text: i18n("Temp +5°C"), role: "fg", act: "dt:+5" })
            out.push({ text: i18n("Duration: %1h (1..24)", dryDuration), role: "value", act: "" })
            out.push({ text: i18n("Time -1h"), role: "fg", act: "dh:-1" })
            out.push({ text: i18n("Time +1h"), role: "fg", act: "dh:+1" })
            out.push({ text: (rotateTray ? "[x] " : "[ ] ") + i18n("Rotate trays"), role: "fg", act: "dry_rot" })
            out.push({ text: "PLA (50°/6h)", role: "dim", act: "dp:50:6" })
            out.push({ text: "PETG (55°/8h)", role: "dim", act: "dp:55:8" })
            out.push({ text: "ABS (65°/8h)", role: "dim", act: "dp:65:8" })
            out.push({ text: i18n("Requires 24V 4A PSU on AMS 2 Pro"), role: "dim", act: "" })
            out.push({ text: i18n("[ start drying ]"), role: "accent", act: "confirm" })
            out.push({ text: i18n("[ cancel ]"), role: "dim", act: "close" })
            return out
        }
        out.push({ text: i18n("[ ok ]"), role: "fg", act: "close" })
        return out
    }

    function runAction(act) {
        if (!act || busy)
            return
        if (act === "close") {
            visible = false
            return
        }
        if (act === "back") {
            confirming = false
            return
        }
        if (act === "confirm") {
            confirming = true
            return
        }
        if (act === "stop_yes") {
            submitControl("/control/job", { action: "stop" })
            return
        }
        if (act.indexOf("t:") === 0) {
            tempValue = _clampTemp(tempValue + Number(act.slice(2)))
            return
        }
        if (act.indexOf("ts:") === 0) {
            tempValue = _clampTemp(Number(act.slice(3)))
            return
        }
        if (act === "temp_send") {
            submitControl("/control/temp", { target: target, temp: tempValue })
            return
        }
        if (act.indexOf("f:") === 0) {
            const pct = Math.max(0, Math.min(100, Number(act.slice(2))))
            const pwm = Math.max(0, Math.min(255, Math.round(pct * 255 / 100)))
            submitControl("/control/fan", { fan: fanName, pwm: pwm })
            return
        }
        if (act === "dry_stop") {
            submitControl("/control/ams-dry", { ams_id: amsId, mode: 0 })
            return
        }
        if (act.indexOf("dt:") === 0) {
            dryTemp = Math.max(45, Math.min(65, dryTemp + Number(act.slice(3))))
            return
        }
        if (act.indexOf("dh:") === 0) {
            dryDuration = Math.max(1, Math.min(24, dryDuration + Number(act.slice(3))))
            return
        }
        if (act === "dry_rot") {
            rotateTray = !rotateTray
            return
        }
        if (act.indexOf("dp:") === 0) {
            const parts = act.split(":")
            dryTemp = Math.max(45, Math.min(65, Number(parts[1])))
            dryDuration = Math.max(1, Math.min(24, Number(parts[2])))
            return
        }
        if (act === "dry_send") {
            submitControl("/control/ams-dry", {
                ams_id: amsId,
                mode: 1,
                temp: dryTemp,
                cooling_temp: Math.min(45, dryTemp),
                duration: dryDuration,
                rotate_tray: rotateTray
            })
        }
    }

    onVisibleChanged: if (visible) Qt.callLater(() => column.forceActiveFocus())

    readonly property int sheetColumns: {
        let w = Array.from(heading).length + 4
        for (let i = 0; i < bodyItems.length; i++)
            w = Math.max(w, Array.from(bodyItems[i].text).length + 4)
        if (errorText.length > 0)
            w = Math.max(w, Math.min(54, Array.from(errorText).length + 4))
        return Math.max(26, Math.min(56, w))
    }

    readonly property var rows: {
        const out = []
        if (sheet.asciiFrame) {
            out.push({ text: sheet.topRule(heading, sheetColumns), role: "dim", act: "" })
        } else {
            out.push({ text: sheet.pad(heading, sheetColumns), role: "accent", act: "" })
            out.push({ sep: true, text: "", role: "dim", act: "" })
        }
        for (let i = 0; i < bodyItems.length; i++) {
            const it = bodyItems[i]
            out.push({ text: sheet.framed(it.text, sheetColumns), role: it.role, act: it.act })
        }
        if (busy) {
            out.push({ sep: !sheet.asciiFrame, text: sheet.asciiFrame ? sheet.midRule(sheetColumns) : "", role: "dim", act: "" })
            out.push({ text: sheet.framed(i18n("Sending command…"), sheetColumns), role: "value", act: "" })
        }
        if (errorText.length > 0) {
            out.push({ sep: !sheet.asciiFrame, text: sheet.asciiFrame ? sheet.midRule(sheetColumns) : "", role: "dim", act: "" })
            out.push({ text: sheet.framed(errorText, sheetColumns), role: "accent", act: "" })
        }
        if (sheet.asciiFrame)
            out.push({ text: sheet.bottomRule(sheetColumns), role: "dim", act: "" })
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

        Repeater {
            model: sheet.rows.length

            Item {
                id: row
                required property int index
                readonly property var spec: sheet.rows[index] || ({ text: "", role: "dim", act: "" })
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
                        color: rowMa.containsMouse && row.spec.act.length > 0 ? sheet.colorAccent : sheet.paint(row.spec.role)
                        font.underline: rowMa.containsMouse && row.spec.act.length > 0
                    }
                    Piece {
                        text: row.sided ? row.chars.slice(-2).join("") : ""
                        color: sheet.colorDim
                    }
                }

                MouseArea {
                    id: rowMa
                    anchors.fill: parent
                    enabled: row.spec.act.length > 0 && !sheet.busy
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sheet.runAction(row.spec.act)
                }
            }
        }
    }

    Component.onCompleted: sheet.focusBody()
}
