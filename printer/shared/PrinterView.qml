import QtQuick

// Pure QML view for Bambu Lab 3D printers talking to the local plainprinter relay
// (http://127.0.0.1:8789). Shared without any Plasmoid import so QtTest stands can
// inject status payloads directly via applyStatus() with autoPoll: false.
Item {
    id: view

    // ── Signals ───────────────────────────────────────────────────────────────
    signal openSpeedMenu(rect anchorRect)
    signal requestJobAction(string action, rect anchorRect)
    signal requestLightToggle(string nextMode)
    signal openTempControl(string target, int currentTarget, int maxVal, rect anchorRect)
    signal openFanControl(string fan, int currentPct, rect anchorRect)
    signal openAmsDryControl(int amsId, bool isDrying, rect anchorRect)
    signal openUrl(string url)
    signal openSettings()

    // ── Relay & behavior inputs ───────────────────────────────────────────────
    property int relayPort: 8789
    property int pollInterval: 2
    property int cameraRefreshSec: 3
    property int previewHeight: 180
    property bool previewDefaultOpen: false
    property bool autoPoll: true
    property bool controlBusy: false

    property bool showTemps: true
    property bool showFans: true
    property bool showDiagnostics: true
    property bool showAms: true
    property bool showExternalSpool: false
    property bool showCameraButton: true
    property bool showPlateButton: true

    property int columns: 52
    property string designStyle: "plainext"
    property var styleSpec: ({})
    property int padLeft: 0
    property int padRight: 0
    property int padTop: 0

    property string fontFamily: "JetBrainsMono Nerd Font Mono"
    property int fontSize: 10
    property color colorFg: "#C8CCD4"
    property color colorAccent: "#E05561"
    property color colorDim: "#6B7280"
    property color colorValue: "#8FB6E0"
    property color colorPaper: "#141820"

    // ── State ─────────────────────────────────────────────────────────────────
    property var status: null
    property bool relayReachable: true
    property bool initialPollDone: false
    property bool pollInFlight: false
    property string previewMode: "none" // "none" | "camera" | "plate"
    property int cameraSeq: 0

    // ── Style helpers ─────────────────────────────────────────────────────────
    readonly property string barMode: String((styleSpec && styleSpec.barMode) || "text")
    readonly property string barFillChar: String((styleSpec && styleSpec.barFillChar) || "/")
    readonly property string barEmptyChar: String((styleSpec && styleSpec.barEmptyChar) || "")
    readonly property string ruleChar: String((styleSpec && styleSpec.ruleChar) || "-")
    readonly property bool barGlow: Boolean(styleSpec && styleSpec.glow)
    readonly property bool isGraphicalBar: barMode === "graphical" || barMode === "pill"
        || barMode === "segmented" || barMode === "hairline"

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
        textFormat: Text.PlainText
        font.family: view.fontFamily
        font.pointSize: view.fontSize
        renderType: Text.NativeRendering
    }
    readonly property real charWidth: Math.max(1, cell.advanceWidth)
    readonly property real lineHeight: Math.max(1, lineProbe.implicitHeight)

    // ── Derived model ─────────────────────────────────────────────────────────
    readonly property string connection: status ? String(status.connection || "offline") : (initialPollDone && !relayReachable ? "norelay" : "connecting")
    readonly property bool readOnly: status ? (status.read_only !== false) : true
    readonly property bool canControl: !readOnly && relayReachable && connection === "online"
    readonly property var limits: (status && status.limits) ? status.limits : ({ nozzle_max: 300, bed_max: 100, fan_pwm_max: 255, ams_dry_temp_min: 45, ams_dry_temp_max: 65, ams_dry_hours_min: 1, ams_dry_hours_max: 24 })
    readonly property bool showJobControls: canControl && (rawState === "RUNNING" || rawState === "PREPARE" || rawState === "PAUSE")
    readonly property bool hasTelemetry: Boolean(status && status.has_telemetry)
    readonly property var job: (status && status.job) ? status.job : ({})
    readonly property var printerInfo: (status && status.printer) ? status.printer : ({})
    readonly property var temps: (status && status.temps) ? status.temps : ({})
    readonly property var mechanics: (status && status.mechanics) ? status.mechanics : ({})
    readonly property var diag: (status && status.diagnostics) ? status.diagnostics : ({})
    readonly property var amsInfo: (status && status.ams) ? status.ams : ({ present: false, units: [] })
    readonly property var extSpool: (status && status.external_spool) ? status.external_spool : null
    readonly property var camInfo: (status && status.camera) ? status.camera : ({ available: false })
    readonly property var plateInfo: (status && status.plate) ? status.plate : ({ available: false, loading: false, etag: "" })
    readonly property int speedLevel: Math.round(Number(mechanics.speed_level || 0))

    readonly property string rawState: {
        if (!relayReachable && initialPollDone) return "NO_RELAY"
        if (connection === "unconfigured") return "UNCONFIGURED"
        if (connection === "offline") return "OFFLINE"
        if (connection === "connecting" && !hasTelemetry) return "CONNECTING"
        return String(job.state || "IDLE").toUpperCase()
    }

    readonly property bool activeAccentState: rawState === "RUNNING" || rawState === "PREPARE" || rawState === "PAUSE" || rawState === "FAILED"
    readonly property color stateColor: {
        if (activeAccentState) return view.colorAccent
        if (rawState === "FINISH") return view.colorValue
        return view.colorDim
    }

    readonly property bool showProgress: hasTelemetry && (
        String(job.name || "").length > 0
        || rawState === "RUNNING"
        || rawState === "PREPARE"
        || rawState === "PAUSE"
        || rawState === "FINISH"
        || rawState === "FAILED"
    )

    readonly property int jobPercent: Math.max(0, Math.min(100, Math.round(Number(job.percent || 0))))
    readonly property bool showConfigureButton: rawState === "UNCONFIGURED" || rawState === "NO_RELAY"
    readonly property bool camAvailable: Boolean(camInfo && camInfo.available) && relayReachable && connection === "online"
    readonly property bool plateAvailable: Boolean(plateInfo && plateInfo.available) && relayReachable
    readonly property bool plateLoading: Boolean(plateInfo && plateInfo.loading)

    readonly property string headerLeft: {
        const name = String(printerInfo.name || "BAMBU LAB").toUpperCase()
        return name + " · " + localizedState(rawState)
    }

    readonly property string headerRight: {
        if (!relayReachable && initialPollDone)
            return ":" + view.relayPort
        if (connection === "offline" && Number(status?.last_seen_ts || 0) > 0)
            return formatAge(Number(status.last_seen_ts))
        const parts = []
        const nzDia = String(printerInfo.nozzle_diameter || "")
        const nzType = shortNozzleType(String(printerInfo.nozzle_type || ""))
        if (nzDia.length > 0)
            parts.push(nzType.length > 0 ? (nzDia + " " + nzType) : nzDia)
        const wifi = String(diag.wifi_signal || "")
        if (wifi.length > 0)
            parts.push(wifi)
        return parts.join(" · ")
    }

    readonly property string jobLineText: {
        if (!relayReachable && initialPollDone)
            return i18n("Relay unreachable on 127.0.0.1:%1", view.relayPort)
        if (connection === "unconfigured")
            return i18n("Open settings to connect your printer")
        if (connection === "connecting" && !hasTelemetry)
            return i18n("Connecting to printer…")
        const nm = String(job.name || "")
        if (nm.length > 0)
            return nm
        if (rawState === "OFFLINE")
            return i18n("Printer is powered off or unreachable")
        return i18n("No active print job")
    }

    readonly property string etaText: {
        const rem = Math.round(Number(job.remaining_min || 0))
        if (rem <= 0)
            return rawState === "FINISH" ? "0m" : ""
        return formatDuration(rem)
    }

    readonly property string layerText: {
        const layer = Math.round(Number(job.layer || 0))
        const total = Math.round(Number(job.total_layers || 0))
        return total > 0 ? i18n("Layer %1/%2", layer, total) : ""
    }

    readonly property string speedText: {
        const spdName = localizedSpeed(String(mechanics.speed_name || ""))
        const spdMag = Number(mechanics.speed_mag || 0)
        if (spdName.length === 0)
            return ""
        return spdMag > 0 ? (spdName + " " + spdMag + "%") : spdName
    }

    readonly property string lightText: {
        const light = String(mechanics.light || "")
        if (light === "on") return i18n("Light on")
        if (light === "off") return i18n("Light off")
        if (light === "flashing") return i18n("Light flash")
        return ""
    }

    readonly property string stageText: {
        const stg = String(job.stage_name || "")
        return (stg.length > 0 && rawState !== "FINISH" && rawState !== "IDLE") ? stg : ""
    }

    readonly property string metaLineText: {
        const parts = []
        if (layerText.length > 0) parts.push(layerText)
        if (speedText.length > 0) parts.push(speedText)
        if (lightText.length > 0) parts.push(lightText)
        if (stageText.length > 0) parts.push(stageText)
        return parts.join(" · ")
    }

    readonly property string fansLineText: {
        const fans = (mechanics && mechanics.fans) ? mechanics.fans : ({})
        const parts = []
        if (fans.cooling !== undefined && fans.cooling !== null)
            parts.push(i18nc("part cooling fan", "Part") + " " + Math.round(Number(fans.cooling)) + "%")
        if (fans.aux !== undefined && fans.aux !== null)
            parts.push(i18nc("auxiliary fan", "Aux") + " " + Math.round(Number(fans.aux)) + "%")
        if (fans.chamber !== undefined && fans.chamber !== null)
            parts.push(i18nc("chamber fan", "Chmb") + " " + Math.round(Number(fans.chamber)) + "%")
        return parts.join("  ")
    }

    readonly property var diagEntries: {
        const out = []
        if (!showDiagnostics || !hasTelemetry)
            return out
        const errCode = Number(diag.print_error || 0)
        if (errCode !== 0) {
            const hex = String(diag.print_error_hex || errCode)
            out.push({
                text: "! " + i18n("Error %1", hex) + " ↗",
                url: wikiUrlForHex(hex)
            })
        }
        const hms = (diag.hms && diag.hms.length) ? diag.hms : []
        for (let i = 0; i < hms.length && out.length < 3; i++) {
            const item = hms[i]
            const code = String(item.code || "")
            const sev = localizedSeverity(String(item.severity || "unknown"))
            const mod = String(item.module || "")
            const detail = mod.length > 0 ? (sev + " · " + mod) : sev
            out.push({
                text: "! HMS " + code + " (" + detail + ") ↗",
                url: wikiUrlForHex(code)
            })
        }
        return out
    }

    readonly property var diagLines: {
        const out = []
        for (let i = 0; i < diagEntries.length; i++)
            out.push(diagEntries[i].text)
        return out
    }

    readonly property bool showAmsSection: Boolean(showAms && amsInfo && amsInfo.present && amsInfo.units && amsInfo.units.length > 0)
    readonly property bool showExternalLine: Boolean(showExternalSpool && extSpool && !extSpool.empty)
    readonly property bool hasInteractiveControls: showCameraButton || showPlateButton || showConfigureButton || showJobControls || (showProgress && speedText.length > 0) || (canControl && hasTelemetry) || (diagEntries && diagEntries.length > 0)

    readonly property string previewSource: {
        if (previewMode === "camera") {
            if (!camAvailable || cameraSeq <= 0)
                return ""
            return "http://127.0.0.1:" + view.relayPort + "/snapshot.jpg?t=" + view.cameraSeq
        }
        if (previewMode === "plate") {
            if (!plateAvailable)
                return ""
            return "http://127.0.0.1:" + view.relayPort + "/plate.png?e=" + encodeURIComponent(String(plateInfo.etag || ""))
        }
        return ""
    }

    readonly property string previewFallbackText: {
        if (previewMode === "camera") {
            if (!relayReachable)
                return i18n("Relay unreachable")
            if (connection !== "online")
                return i18n("Printer offline")
            if (!camInfo.available)
                return String(camInfo.reason || i18n("Camera unavailable"))
            if (previewImg.status === Image.Error)
                return i18n("Camera frame error")
            return i18n("Loading camera…")
        }
        if (previewMode === "plate") {
            if (plateLoading)
                return i18n("Loading model preview…")
            if (!plateAvailable)
                return i18n("No model preview")
            if (previewImg.status === Image.Error)
                return i18n("Preview decode error")
            return i18n("Loading model preview…")
        }
        return ""
    }

    readonly property real contentHeight: col.implicitHeight
    readonly property rect controlsRect: {
        const _deps = [view.width, col.implicitHeight, toggleRow.x, toggleRow.y, toggleRow.width, toggleRow.height, metaRow.y, speedHitItem.x, speedHitItem.width, lightHitItem.x, lightHitItem.width, tempsRow.y, nozzleTempHit.width, bedTempHit.width, fansRow.y, amsCol.y, amsCol.height, diagCol.y, diagCol.height, view.padLeft, view.padTop, view.showCameraButton, view.showPlateButton, view.showConfigureButton, view.showJobControls, view.canControl, view.diagEntries.length]
        if (!_deps)
            return Qt.rect(0, 0, 0, 0)
        return activeBounds()
    }

    // ── Hit testing for multi-zone Passthrough (mode: "func") ─────────────────
    function hitRects() {
        const rects = []
        if (toggleRow.visible && toggleRow.width > 0 && toggleRow.height > 0)
            rects.push(toggleRow.mapToItem(view, 0, 0, toggleRow.width, toggleRow.height))
        if (view.showProgress && speedHitItem.visible && speedHitItem.width > 0 && speedHitItem.height > 0)
            rects.push(speedHitItem.mapToItem(view, 0, 0, speedHitItem.width, speedHitItem.height))
        if (view.canControl && view.showProgress && lightHitItem.visible && lightHitItem.width > 0 && lightHitItem.height > 0)
            rects.push(lightHitItem.mapToItem(view, 0, 0, lightHitItem.width, lightHitItem.height))
        if (view.canControl && tempsRow.visible) {
            if (nozzleTempHit.visible && nozzleTempHit.width > 0 && nozzleTempHit.height > 0)
                rects.push(nozzleTempHit.mapToItem(view, 0, 0, nozzleTempHit.width, nozzleTempHit.height))
            if (bedTempHit.visible && bedTempHit.width > 0 && bedTempHit.height > 0)
                rects.push(bedTempHit.mapToItem(view, 0, 0, bedTempHit.width, bedTempHit.height))
        }
        if (view.canControl && fansRow.visible && fansControlsRow.children) {
            for (let f = 0; f < fansControlsRow.children.length; f++) {
                const fc = fansControlsRow.children[f]
                if (fc && fc.isFanHit === true && fc.visible && fc.width > 0 && fc.height > 0)
                    rects.push(fc.mapToItem(view, 0, 0, fc.width, fc.height))
            }
        }
        if (view.canControl && amsCol.visible && amsCol.children) {
            for (let u = 0; u < amsCol.children.length; u++) {
                const uc = amsCol.children[u]
                if (uc && uc.dryBtnItem && uc.dryBtnItem.visible && uc.dryBtnItem.width > 0 && uc.dryBtnItem.height > 0)
                    rects.push(uc.dryBtnItem.mapToItem(view, 0, 0, uc.dryBtnItem.width, uc.dryBtnItem.height))
            }
        }
        if (diagCol.visible && diagCol.children) {
            for (let i = 0; i < diagCol.children.length; i++) {
                const c = diagCol.children[i]
                if (c && c.isDiagRow === true && c.visible && c.width > 0 && c.height > 0)
                    rects.push(c.mapToItem(view, 0, 0, c.width, c.height))
            }
        }
        return rects
    }

    function activeAt(px, py) {
        const rects = hitRects()
        for (let i = 0; i < rects.length; i++) {
            const r = rects[i]
            if (px >= r.x && px <= r.x + r.width && py >= r.y - 2 && py <= r.y + r.height + 2)
                return true
        }
        return false
    }

    function activeBounds() {
        const rects = hitRects()
        if (rects.length === 0)
            return Qt.rect(0, 0, 0, 0)
        let x1 = rects[0].x
        let y1 = rects[0].y
        let x2 = rects[0].x + rects[0].width
        let y2 = rects[0].y + rects[0].height
        for (let i = 1; i < rects.length; i++) {
            const r = rects[i]
            x1 = Math.min(x1, r.x)
            y1 = Math.min(y1, r.y)
            x2 = Math.max(x2, r.x + r.width)
            y2 = Math.max(y2, r.y + r.height)
        }
        return Qt.rect(x1, y1, Math.max(0, x2 - x1), Math.max(0, y2 - y1))
    }

    // ── Formatting & link helpers ─────────────────────────────────────────────
    function wikiUrlForHex(code) {
        const clean = String(code || "").replace(/[^0-9A-Fa-f]/g, "").toUpperCase()
        if (clean.length === 0)
            return ""
        return "https://e.bambulab.com/?e=" + clean
    }

    function triggerLink(url) {
        if (!url || url.length === 0)
            return
        view.openUrl(url)
        if (view.autoPoll)
            Qt.openUrlExternally(url)
    }

    function localizedState(st) {
        switch (st) {
        case "IDLE": return i18nc("printer state", "IDLE")
        case "PREPARE": return i18nc("printer state", "PREPARE")
        case "RUNNING": return i18nc("printer state", "PRINTING")
        case "PAUSE": return i18nc("printer state", "PAUSED")
        case "FINISH": return i18nc("printer state", "FINISH")
        case "FAILED": return i18nc("printer state", "FAILED")
        case "OFFLINE": return i18nc("printer state", "OFFLINE")
        case "UNCONFIGURED": return i18nc("printer state", "SETUP")
        case "NO_RELAY": return i18nc("printer state", "NO RELAY")
        default: return i18nc("printer state", "CONNECTING")
        }
    }

    function localizedSpeed(name) {
        switch (name) {
        case "Silent": return i18nc("print speed", "Silent")
        case "Standard": return i18nc("print speed", "Standard")
        case "Sport": return i18nc("print speed", "Sport")
        case "Ludicrous": return i18nc("print speed", "Ludicrous")
        default: return name
        }
    }

    function localizedSeverity(sev) {
        switch (sev) {
        case "fatal": return i18nc("hms severity", "fatal")
        case "serious": return i18nc("hms severity", "serious")
        case "common": return i18nc("hms severity", "common")
        case "info": return i18nc("hms severity", "info")
        default: return i18nc("hms severity", "unknown")
        }
    }

    function shortNozzleType(t) {
        const lower = t.toLowerCase()
        if (lower.indexOf("hardened") >= 0) return "HS"
        if (lower.indexOf("stainless") >= 0) return "SS"
        if (lower.indexOf("brass") >= 0) return "BR"
        return t
    }

    function formatDuration(totalMin) {
        const m = Math.max(0, Math.round(totalMin))
        const h = Math.floor(m / 60)
        const r = m % 60
        if (h > 0 && r > 0)
            return h + i18nc("hours short", "h") + " " + r + i18nc("minutes short", "m")
        if (h > 0)
            return h + i18nc("hours short", "h")
        return r + i18nc("minutes short", "m")
    }

    function formatAge(unixTs) {
        const sec = Math.max(0, Math.round(Date.now() / 1000 - unixTs))
        if (sec < 60)
            return i18n("%1s ago", sec)
        if (sec < 3600)
            return i18n("%1m ago", Math.floor(sec / 60))
        return i18n("%1h ago", Math.floor(sec / 3600))
    }

    function fmtTemp(node) {
        if (!node) return "—"
        const a = (node.actual !== undefined && node.actual !== null) ? Math.round(Number(node.actual)) + "°" : "—"
        if (node.target !== undefined && node.target !== null)
            return a + "/" + Math.round(Number(node.target)) + "°"
        return a
    }

    function isHot(node) {
        if (!node) return false
        return (Number(node.target || 0) > 0) || (Number(node.actual || 0) >= 50)
    }

    function amsHeaderText(unit) {
        const idx = Number(unit.id || 0) + 1
        const bits = [i18n("AMS #%1", idx)]
        if (unit.humidity_pct !== undefined && unit.humidity_pct !== null)
            bits.push(Math.round(Number(unit.humidity_pct)) + "%")
        else if (unit.humidity_level !== undefined && unit.humidity_level !== null)
            bits.push(i18n("H%1", unit.humidity_level))
        if (unit.temp !== undefined && unit.temp !== null)
            bits.push(Math.round(Number(unit.temp)) + "°")
        if (unit.drying && Number(unit.dry_time_min || 0) > 0)
            bits.push(i18n("dry %1", formatDuration(Number(unit.dry_time_min))))
        const label = " " + bits.join(" · ") + " "
        const ch = (view.ruleChar && view.ruleChar.length > 0) ? view.ruleChar : "─"
        const fill = Math.max(2, view.columns - label.length - 2)
        const left = ch.repeat(2)
        const right = ch.repeat(fill)
        return left + label + right
    }

    function trayLabel(tray) {
        if (!tray || tray.empty)
            return "—"
        const typ = String(tray.type || "?")
        if (tray.remain !== undefined && tray.remain !== null)
            return typ + " " + Math.round(Number(tray.remain)) + "%"
        return typ
    }

    // ── Public API (used by live polling and QtTest stands) ───────────────────
    function applyStatus(obj) {
        status = obj
        relayReachable = true
        initialPollDone = true
    }

    function togglePreview(mode) {
        if (previewMode === mode) {
            previewMode = "none"
            return
        }
        previewMode = mode
        if (mode === "camera")
            cameraSeq += 1
    }

    function triggerSpeedMenu() {
        const r = speedHitItem.mapToItem(view, 0, 0, speedHitItem.width, speedHitItem.height)
        view.openSpeedMenu(r)
    }

    function pollNow() {
        if (!autoPoll || pollInFlight)
            return
        pollInFlight = true
        const xhr = new XMLHttpRequest()
        xhr.open("GET", "http://127.0.0.1:" + view.relayPort + "/status")
        xhr.timeout = 3000
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            pollInFlight = false
            initialPollDone = true
            if (xhr.status === 200) {
                try {
                    const parsed = JSON.parse(xhr.responseText)
                    if (parsed && typeof parsed === "object") {
                        status = parsed
                        relayReachable = true
                        if (previewMode === "camera" && cameraSeq === 0 && Boolean(parsed.camera?.available) && parsed.connection === "online")
                            cameraSeq = 1
                        return
                    }
                } catch (_err) {
                    // Fall through to unreachable state on corrupt JSON
                }
            }
            relayReachable = false
        }
        xhr.onerror = function() {
            pollInFlight = false
            initialPollDone = true
            relayReachable = false
        }
        xhr.ontimeout = function() {
            pollInFlight = false
            initialPollDone = true
            relayReachable = false
        }
        xhr.send()
    }

    Component.onCompleted: {
        if (previewDefaultOpen) {
            if (showCameraButton)
                previewMode = "camera"
            else if (showPlateButton)
                previewMode = "plate"
        }
        if (autoPoll)
            pollNow()
    }

    Timer {
        interval: Math.max(1000, view.pollInterval * 1000)
        repeat: true
        running: view.autoPoll
        onTriggered: view.pollNow()
    }

    Timer {
        id: cameraTimer
        interval: Math.max(2000, view.cameraRefreshSec * 1000)
        repeat: true
        running: view.autoPoll && view.previewMode === "camera" && view.visible && view.camAvailable
        onTriggered: view.cameraSeq += 1
    }

    // ── Layout ────────────────────────────────────────────────────────────────
    Column {
        id: col
        x: view.padLeft
        y: view.padTop
        width: Math.max(100, view.width - view.padLeft - view.padRight)
        spacing: Math.max(2, Math.round(view.lineHeight * 0.14))

        // 1. Header
        Item {
            width: col.width
            height: view.lineHeight

            Text {
                anchors.left: parent.left
                anchors.right: headerRightText.left
                anchors.rightMargin: view.charWidth
                anchors.verticalCenter: parent.verticalCenter
                text: view.headerLeft
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: view.stateColor
                font.family: view.fontFamily
                font.pointSize: view.fontSize
                font.bold: true
                renderType: Text.NativeRendering
            }
            Text {
                id: headerRightText
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: view.headerRight
                textFormat: Text.PlainText
                color: view.colorDim
                font.family: view.fontFamily
                font.pointSize: view.fontSize
                renderType: Text.NativeRendering
            }
        }

        // 2. Job name + [Configure] / [cam] / [mod] toggles
        Item {
            width: col.width
            height: view.lineHeight

            Text {
                anchors.left: parent.left
                anchors.right: toggleRow.visible ? toggleRow.left : parent.right
                anchors.rightMargin: toggleRow.visible ? view.charWidth : 0
                anchors.verticalCenter: parent.verticalCenter
                text: view.jobLineText
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: view.hasTelemetry && String(view.job.name || "").length > 0 ? view.colorFg : view.colorDim
                font.family: view.fontFamily
                font.pointSize: view.fontSize
                renderType: Text.NativeRendering
            }

            Row {
                id: toggleRow
                visible: view.showConfigureButton || view.showJobControls || view.showCameraButton || view.showPlateButton
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Math.max(4, Math.round(view.charWidth))

                Item {
                    id: pauseResumeHit
                    visible: view.showJobControls
                    width: prBtnText.implicitWidth
                    height: view.lineHeight

                    Text {
                        id: prBtnText
                        anchors.centerIn: parent
                        text: view.rawState === "PAUSE" ? "[▶]" : "[‖]"
                        textFormat: Text.PlainText
                        color: prMa.containsMouse ? view.colorAccent : view.colorFg
                        opacity: view.controlBusy ? 0.45 : 1.0
                        font.family: view.fontFamily
                        font.pointSize: view.fontSize
                        font.underline: prMa.containsMouse
                        renderType: Text.NativeRendering
                    }
                    MouseArea {
                        id: prMa
                        anchors.fill: parent
                        enabled: view.showJobControls && !view.controlBusy
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const act = view.rawState === "PAUSE" ? "resume" : "pause"
                            view.requestJobAction(act, pauseResumeHit.mapToItem(view, 0, 0, pauseResumeHit.width, pauseResumeHit.height))
                        }
                    }
                }

                Item {
                    id: stopHit
                    visible: view.showJobControls
                    width: stopBtnText.implicitWidth
                    height: view.lineHeight

                    Text {
                        id: stopBtnText
                        anchors.centerIn: parent
                        text: "[■]"
                        textFormat: Text.PlainText
                        color: stopMa.containsMouse ? view.colorAccent : view.colorDim
                        opacity: view.controlBusy ? 0.45 : 1.0
                        font.family: view.fontFamily
                        font.pointSize: view.fontSize
                        font.underline: stopMa.containsMouse
                        renderType: Text.NativeRendering
                    }
                    MouseArea {
                        id: stopMa
                        anchors.fill: parent
                        enabled: view.showJobControls && !view.controlBusy
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.requestJobAction("stop", stopHit.mapToItem(view, 0, 0, stopHit.width, stopHit.height))
                    }
                }

                Item {
                    visible: view.showConfigureButton
                    width: cfgBtnText.implicitWidth
                    height: view.lineHeight

                    Text {
                        id: cfgBtnText
                        anchors.centerIn: parent
                        text: "[" + i18nc("setup button", "Configure") + "]"
                        textFormat: Text.PlainText
                        color: cfgMa.containsMouse ? view.colorAccent : view.colorValue
                        font.family: view.fontFamily
                        font.pointSize: view.fontSize
                        font.underline: cfgMa.containsMouse
                        renderType: Text.NativeRendering
                    }
                    MouseArea {
                        id: cfgMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.openSettings()
                    }
                }

                Item {
                    visible: view.showCameraButton
                    width: camBtnText.implicitWidth
                    height: view.lineHeight

                    Text {
                        id: camBtnText
                        anchors.centerIn: parent
                        text: "[" + i18nc("camera toggle", "cam") + "]"
                        textFormat: Text.PlainText
                        color: (view.previewMode === "camera" || camMa.containsMouse) ? view.colorAccent : (view.camAvailable ? view.colorFg : view.colorDim)
                        opacity: view.previewMode === "camera" || camMa.containsMouse || view.camAvailable ? 1.0 : 0.5
                        font.family: view.fontFamily
                        font.pointSize: view.fontSize
                        font.underline: camMa.containsMouse
                        renderType: Text.NativeRendering
                    }
                    MouseArea {
                        id: camMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.togglePreview("camera")
                    }
                }

                Item {
                    visible: view.showPlateButton
                    width: plateBtnText.implicitWidth
                    height: view.lineHeight

                    Text {
                        id: plateBtnText
                        anchors.centerIn: parent
                        text: "[" + i18nc("model preview toggle", "mod") + "]"
                        textFormat: Text.PlainText
                        color: (view.previewMode === "plate" || plateMa.containsMouse) ? view.colorAccent : (view.plateAvailable ? view.colorFg : view.colorDim)
                        opacity: view.previewMode === "plate" || plateMa.containsMouse || view.plateAvailable ? 1.0 : 0.5
                        font.family: view.fontFamily
                        font.pointSize: view.fontSize
                        font.underline: plateMa.containsMouse
                        renderType: Text.NativeRendering
                    }
                    MouseArea {
                        id: plateMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.togglePreview("plate")
                    }
                }
            }
        }

        // 3. Progress bar (text or shared StyleBar depending on active style)
        Item {
            visible: view.showProgress
            width: col.width
            height: view.lineHeight

            readonly property string rightStats: view.jobPercent + "%" + (view.etaText.length > 0 ? (" " + view.etaText) : "")
            readonly property int barChars: Math.max(8, Math.floor((col.width - progStats.implicitWidth - view.charWidth) / view.charWidth))
            readonly property int filledChars: Math.round(view.jobPercent * barChars / 100)
            readonly property string emptyGlyph: view.barEmptyChar.length > 0 ? view.barEmptyChar : "·"

            Row {
                visible: !view.isGraphicalBar
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    text: view.barFillChar.repeat(parent.parent.filledChars)
                    textFormat: Text.PlainText
                    color: view.activeAccentState ? view.colorAccent : view.colorValue
                    font.family: view.fontFamily
                    font.pointSize: view.fontSize
                    renderType: Text.NativeRendering
                }
                Text {
                    text: parent.parent.emptyGlyph.repeat(Math.max(0, parent.parent.barChars - parent.parent.filledChars))
                    textFormat: Text.PlainText
                    color: view.colorDim
                    opacity: 0.45
                    font.family: view.fontFamily
                    font.pointSize: view.fontSize
                    renderType: Text.NativeRendering
                }
            }

            StyleBar {
                visible: view.isGraphicalBar
                anchors.left: parent.left
                anchors.right: progStats.left
                anchors.rightMargin: view.charWidth
                anchors.verticalCenter: parent.verticalCenter
                height: view.lineHeight
                value: view.jobPercent
                barMode: view.barMode
                fillColor: view.activeAccentState ? view.colorAccent : view.colorValue
                trackColor: view.colorDim
                glow: view.barGlow
            }

            Text {
                id: progStats
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: parent.rightStats
                textFormat: Text.PlainText
                color: view.colorFg
                font.family: view.fontFamily
                font.pointSize: view.fontSize
                renderType: Text.NativeRendering
            }
        }

        // 4. Layer / clickable speed / light / stage meta line
        Row {
            id: metaRow
            visible: view.showProgress && view.metaLineText.length > 0
            width: col.width
            height: view.lineHeight
            spacing: 0

            Text {
                id: layerPart
                visible: view.layerText.length > 0
                anchors.verticalCenter: parent.verticalCenter
                text: view.layerText
                textFormat: Text.PlainText
                color: view.colorDim
                font.family: view.fontFamily
                font.pointSize: view.fontSize
                renderType: Text.NativeRendering
            }
            Text {
                id: sep1
                visible: view.layerText.length > 0 && view.speedText.length > 0
                anchors.verticalCenter: parent.verticalCenter
                text: " · "
                textFormat: Text.PlainText
                color: view.colorDim
                font.family: view.fontFamily
                font.pointSize: view.fontSize
                renderType: Text.NativeRendering
            }
            Item {
                id: speedHitItem
                visible: view.speedText.length > 0
                width: speedPartText.implicitWidth
                height: view.lineHeight

                Text {
                    id: speedPartText
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.speedText
                    textFormat: Text.PlainText
                    color: speedMa.containsMouse ? view.colorAccent : view.colorFg
                    font.family: view.fontFamily
                    font.pointSize: view.fontSize
                    font.underline: speedMa.containsMouse
                    renderType: Text.NativeRendering
                }
                MouseArea {
                    id: speedMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.triggerSpeedMenu()
                }
            }
            Text {
                id: sep2
                visible: (view.layerText.length > 0 || view.speedText.length > 0) && view.lightText.length > 0
                anchors.verticalCenter: parent.verticalCenter
                text: " · "
                textFormat: Text.PlainText
                color: view.colorDim
                font.family: view.fontFamily
                font.pointSize: view.fontSize
                renderType: Text.NativeRendering
            }
            Item {
                id: lightHitItem
                visible: view.lightText.length > 0
                width: lightPart.implicitWidth
                height: view.lineHeight

                Text {
                    id: lightPart
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.lightText
                    textFormat: Text.PlainText
                    color: (view.canControl && lightMa.containsMouse) ? view.colorAccent : (view.canControl ? view.colorFg : view.colorDim)
                    opacity: view.controlBusy && view.canControl ? 0.45 : 1.0
                    font.family: view.fontFamily
                    font.pointSize: view.fontSize
                    font.underline: view.canControl && lightMa.containsMouse
                    renderType: Text.NativeRendering
                }
                MouseArea {
                    id: lightMa
                    anchors.fill: parent
                    enabled: view.canControl && !view.controlBusy
                    hoverEnabled: view.canControl
                    cursorShape: view.canControl ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        const cur = String(view.mechanics.light || "")
                        view.requestLightToggle(cur === "on" ? "off" : "on")
                    }
                }
            }
            Text {
                id: stagePart
                visible: view.stageText.length > 0
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, metaRow.width - (layerPart.visible ? layerPart.width : 0) - (sep1.visible ? sep1.width : 0) - (speedHitItem.visible ? speedHitItem.width : 0) - (sep2.visible ? sep2.width : 0) - (lightHitItem.visible ? lightHitItem.width : 0))
                text: ((view.layerText.length > 0 || view.speedText.length > 0 || view.lightText.length > 0) ? " · " : "") + view.stageText
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: view.colorDim
                font.family: view.fontFamily
                font.pointSize: view.fontSize
                renderType: Text.NativeRendering
            }
        }

        // 5. Temperatures (chamber shown only when model reports real chamber sensor)
        Row {
            id: tempsRow
            visible: view.showTemps && view.hasTelemetry
            width: col.width
            height: view.lineHeight
            spacing: 0

            Text {
                text: i18n("Nozzle") + " "
                textFormat: Text.PlainText
                color: view.colorDim
                font.family: view.fontFamily
                font.pointSize: view.fontSize
                renderType: Text.NativeRendering
            }
            Item {
                id: nozzleTempHit
                width: nozzleTempText.implicitWidth
                height: view.lineHeight

                Text {
                    id: nozzleTempText
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.fmtTemp(view.temps.nozzle)
                    textFormat: Text.PlainText
                    color: (view.canControl && nzMa.containsMouse) ? view.colorAccent : (view.isHot(view.temps.nozzle) ? view.colorAccent : view.colorValue)
                    opacity: view.controlBusy && view.canControl ? 0.45 : 1.0
                    font.family: view.fontFamily
                    font.pointSize: view.fontSize
                    font.underline: view.canControl && nzMa.containsMouse
                    renderType: Text.NativeRendering
                }
                MouseArea {
                    id: nzMa
                    anchors.fill: parent
                    enabled: view.canControl && !view.controlBusy
                    hoverEnabled: view.canControl
                    cursorShape: view.canControl ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: view.openTempControl("nozzle", Math.round(Number(view.temps.nozzle?.target || 0)), Math.round(Number(view.limits.nozzle_max || 300)), nozzleTempHit.mapToItem(view, 0, 0, nozzleTempHit.width, nozzleTempHit.height))
                }
            }
            Text {
                text: "   " + i18n("Bed") + " "
                textFormat: Text.PlainText
                color: view.colorDim
                font.family: view.fontFamily
                font.pointSize: view.fontSize
                renderType: Text.NativeRendering
            }
            Item {
                id: bedTempHit
                width: bedTempText.implicitWidth
                height: view.lineHeight

                Text {
                    id: bedTempText
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.fmtTemp(view.temps.bed)
                    textFormat: Text.PlainText
                    color: (view.canControl && bedMa.containsMouse) ? view.colorAccent : (view.isHot(view.temps.bed) ? view.colorAccent : view.colorValue)
                    opacity: view.controlBusy && view.canControl ? 0.45 : 1.0
                    font.family: view.fontFamily
                    font.pointSize: view.fontSize
                    font.underline: view.canControl && bedMa.containsMouse
                    renderType: Text.NativeRendering
                }
                MouseArea {
                    id: bedMa
                    anchors.fill: parent
                    enabled: view.canControl && !view.controlBusy
                    hoverEnabled: view.canControl
                    cursorShape: view.canControl ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: view.openTempControl("bed", Math.round(Number(view.temps.bed?.target || 0)), Math.round(Number(view.limits.bed_max || 100)), bedTempHit.mapToItem(view, 0, 0, bedTempHit.width, bedTempHit.height))
                }
            }
            Text {
                visible: Boolean(view.temps.chamber && view.temps.chamber.supported)
                text: "   " + i18n("Chmb") + " "
                textFormat: Text.PlainText
                color: view.colorDim
                font.family: view.fontFamily
                font.pointSize: view.fontSize
                renderType: Text.NativeRendering
            }
            Text {
                visible: Boolean(view.temps.chamber && view.temps.chamber.supported)
                text: view.fmtTemp(view.temps.chamber)
                textFormat: Text.PlainText
                color: view.isHot(view.temps.chamber) ? view.colorAccent : view.colorValue
                font.family: view.fontFamily
                font.pointSize: view.fontSize
                renderType: Text.NativeRendering
            }
        }

        // 6. Fans (individual clickable items when control enabled)
        Row {
            id: fansRow
            visible: view.showFans && view.hasTelemetry && view.fansLineText.length > 0
            width: col.width
            height: view.lineHeight
            spacing: 0

            Text {
                text: i18n("Fans") + "   "
                textFormat: Text.PlainText
                color: view.colorDim
                font.family: view.fontFamily
                font.pointSize: view.fontSize
                renderType: Text.NativeRendering
            }

            Row {
                id: fansControlsRow
                spacing: view.charWidth * 2
                height: view.lineHeight

                Item {
                    id: fanCoolingHit
                    readonly property bool isFanHit: true
                    readonly property var val: view.mechanics.fans ? view.mechanics.fans.cooling : null
                    visible: val !== undefined && val !== null
                    width: fanCoolingText.implicitWidth
                    height: view.lineHeight

                    Text {
                        id: fanCoolingText
                        anchors.verticalCenter: parent.verticalCenter
                        text: i18nc("part cooling fan", "Part") + " " + Math.round(Number(fanCoolingHit.val || 0)) + "%"
                        textFormat: Text.PlainText
                        color: (view.canControl && fanCoolingMa.containsMouse) ? view.colorAccent : view.colorFg
                        font.family: view.fontFamily
                        font.pointSize: view.fontSize
                        font.underline: view.canControl && fanCoolingMa.containsMouse
                        renderType: Text.NativeRendering
                    }
                    MouseArea {
                        id: fanCoolingMa
                        anchors.fill: parent
                        enabled: view.canControl && !view.controlBusy
                        hoverEnabled: view.canControl
                        cursorShape: view.canControl ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: view.openFanControl("cooling", Math.round(Number(fanCoolingHit.val || 0)), fanCoolingHit.mapToItem(view, 0, 0, fanCoolingHit.width, fanCoolingHit.height))
                    }
                }

                Item {
                    id: fanAuxHit
                    readonly property bool isFanHit: true
                    readonly property var val: view.mechanics.fans ? view.mechanics.fans.aux : null
                    visible: val !== undefined && val !== null
                    width: fanAuxText.implicitWidth
                    height: view.lineHeight

                    Text {
                        id: fanAuxText
                        anchors.verticalCenter: parent.verticalCenter
                        text: i18nc("auxiliary fan", "Aux") + " " + Math.round(Number(fanAuxHit.val || 0)) + "%"
                        textFormat: Text.PlainText
                        color: (view.canControl && fanAuxMa.containsMouse) ? view.colorAccent : view.colorFg
                        font.family: view.fontFamily
                        font.pointSize: view.fontSize
                        font.underline: view.canControl && fanAuxMa.containsMouse
                        renderType: Text.NativeRendering
                    }
                    MouseArea {
                        id: fanAuxMa
                        anchors.fill: parent
                        enabled: view.canControl && !view.controlBusy
                        hoverEnabled: view.canControl
                        cursorShape: view.canControl ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: view.openFanControl("aux", Math.round(Number(fanAuxHit.val || 0)), fanAuxHit.mapToItem(view, 0, 0, fanAuxHit.width, fanAuxHit.height))
                    }
                }

                Item {
                    id: fanChamberHit
                    readonly property bool isFanHit: true
                    readonly property var val: view.mechanics.fans ? view.mechanics.fans.chamber : null
                    visible: val !== undefined && val !== null
                    width: fanChamberText.implicitWidth
                    height: view.lineHeight

                    Text {
                        id: fanChamberText
                        anchors.verticalCenter: parent.verticalCenter
                        text: i18nc("chamber fan", "Chmb") + " " + Math.round(Number(fanChamberHit.val || 0)) + "%"
                        textFormat: Text.PlainText
                        color: (view.canControl && fanChamberMa.containsMouse) ? view.colorAccent : view.colorFg
                        font.family: view.fontFamily
                        font.pointSize: view.fontSize
                        font.underline: view.canControl && fanChamberMa.containsMouse
                        renderType: Text.NativeRendering
                    }
                    MouseArea {
                        id: fanChamberMa
                        anchors.fill: parent
                        enabled: view.canControl && !view.controlBusy
                        hoverEnabled: view.canControl
                        cursorShape: view.canControl ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: view.openFanControl("chamber", Math.round(Number(fanChamberHit.val || 0)), fanChamberHit.mapToItem(view, 0, 0, fanChamberHit.width, fanChamberHit.height))
                    }
                }
            }
        }

        // 7. Diagnostics (clickable HMS + print_error -> official Bambu Lab Wiki redirector)
        Column {
            id: diagCol
            visible: view.diagEntries.length > 0
            width: col.width
            spacing: Math.max(1, Math.round(view.lineHeight * 0.1))

            Repeater {
                model: view.diagEntries.length

                Item {
                    id: diagRow
                    required property int index
                    readonly property bool isDiagRow: true
                    readonly property var entry: view.diagEntries[index] || ({ text: "", url: "" })
                    width: col.width
                    height: view.lineHeight

                    Text {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: diagRow.entry.text
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: view.colorAccent
                        opacity: diagMa.containsMouse ? 1.0 : 0.9
                        font.family: view.fontFamily
                        font.pointSize: view.fontSize
                        font.underline: diagMa.containsMouse
                        renderType: Text.NativeRendering
                    }
                    MouseArea {
                        id: diagMa
                        anchors.fill: parent
                        enabled: String(diagRow.entry.url || "").length > 0
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.triggerLink(diagRow.entry.url)
                    }
                }
            }
        }

        // 8. Auto-appearing AMS / AMS 2 Pro section
        Column {
            id: amsCol
            visible: view.showAmsSection
            width: col.width
            spacing: Math.max(2, Math.round(view.lineHeight * 0.14))

            Repeater {
                model: view.showAmsSection ? view.amsInfo.units : []

                Column {
                    id: unitCol
                    required property var modelData
                    readonly property var unitData: modelData
                    readonly property Item dryBtnItem: dryBtn
                    width: col.width
                    spacing: Math.max(1, Math.round(view.lineHeight * 0.1))

                    Item {
                        width: col.width
                        height: view.lineHeight

                        Text {
                            anchors.left: parent.left
                            anchors.right: dryBtn.visible ? dryBtn.left : parent.right
                            anchors.rightMargin: dryBtn.visible ? view.charWidth : 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: view.amsHeaderText(unitCol.unitData)
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: unitCol.unitData.drying ? view.colorAccent : view.colorDim
                            font.family: view.fontFamily
                            font.pointSize: view.fontSize
                            renderType: Text.NativeRendering
                        }

                        Item {
                            id: dryBtn
                            visible: view.canControl
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: dryBtnText.implicitWidth
                            height: view.lineHeight

                            Text {
                                id: dryBtnText
                                anchors.centerIn: parent
                                text: unitCol.unitData.drying ? ("[" + i18nc("stop ams drying", "stop dry") + "]") : ("[" + i18nc("start ams drying", "dry") + "]")
                                textFormat: Text.PlainText
                                color: (unitCol.unitData.drying || dryMa.containsMouse) ? view.colorAccent : view.colorFg
                                opacity: view.controlBusy ? 0.45 : 1.0
                                font.family: view.fontFamily
                                font.pointSize: view.fontSize
                                font.underline: dryMa.containsMouse
                                renderType: Text.NativeRendering
                            }
                            MouseArea {
                                id: dryMa
                                anchors.fill: parent
                                enabled: view.canControl && !view.controlBusy
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: view.openAmsDryControl(Number(unitCol.unitData.id || 0), Boolean(unitCol.unitData.drying), dryBtn.mapToItem(view, 0, 0, dryBtn.width, dryBtn.height))
                            }
                        }
                    }

                    Grid {
                        width: col.width
                        columns: 2
                        columnSpacing: view.charWidth * 2
                        rowSpacing: Math.max(1, Math.round(view.lineHeight * 0.08))

                        Repeater {
                            model: (unitCol.unitData && unitCol.unitData.trays && unitCol.unitData.trays.length) ? unitCol.unitData.trays : []

                            Row {
                                id: trayRow
                                required property var modelData
                                readonly property var trayData: modelData
                                width: Math.max(60, Math.floor((col.width - view.charWidth * 2) / 2))
                                height: view.lineHeight
                                spacing: Math.max(4, Math.round(view.charWidth * 0.5))

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "[" + (Number(trayRow.trayData.id || 0) + 1) + "]"
                                    textFormat: Text.PlainText
                                    color: trayRow.trayData.active ? view.colorAccent : view.colorDim
                                    font.family: view.fontFamily
                                    font.pointSize: view.fontSize
                                    font.bold: Boolean(trayRow.trayData.active)
                                    renderType: Text.NativeRendering
                                }
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(8, Math.round(view.lineHeight * 0.55))
                                    height: width
                                    radius: 1
                                    color: (!trayRow.trayData.empty && String(trayRow.trayData.color || "").length > 0) ? trayRow.trayData.color : "transparent"
                                    border.width: 1
                                    border.color: trayRow.trayData.active ? view.colorAccent : view.colorDim
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(20, parent.width - view.charWidth * 5.5)
                                    elide: Text.ElideRight
                                    text: view.trayLabel(trayRow.trayData)
                                    textFormat: Text.PlainText
                                    color: trayRow.trayData.active ? view.colorAccent : (trayRow.trayData.empty ? view.colorDim : view.colorFg)
                                    font.family: view.fontFamily
                                    font.pointSize: view.fontSize
                                    font.bold: Boolean(trayRow.trayData.active)
                                    renderType: Text.NativeRendering
                                }
                            }
                        }
                    }
                }
            }
        }

        // 9. Optional external spool (vt_tray)
        Row {
            visible: view.showExternalLine
            width: col.width
            height: view.lineHeight
            spacing: Math.max(4, Math.round(view.charWidth * 0.5))

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: i18n("Spool")
                textFormat: Text.PlainText
                color: (view.extSpool && view.extSpool.active) ? view.colorAccent : view.colorDim
                font.family: view.fontFamily
                font.pointSize: view.fontSize
                renderType: Text.NativeRendering
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(8, Math.round(view.lineHeight * 0.55))
                height: width
                radius: 1
                color: (view.extSpool && String(view.extSpool.color || "").length > 0) ? view.extSpool.color : "transparent"
                border.width: 1
                border.color: (view.extSpool && view.extSpool.active) ? view.colorAccent : view.colorDim
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: view.trayLabel(view.extSpool)
                textFormat: Text.PlainText
                color: (view.extSpool && view.extSpool.active) ? view.colorAccent : view.colorFg
                font.family: view.fontFamily
                font.pointSize: view.fontSize
                renderType: Text.NativeRendering
            }
        }

        // 10. Unified collapsible preview panel (camera :6000/RTSPS or plate_1.png)
        Item {
            visible: view.previewMode !== "none"
            width: col.width
            height: Math.max(100, view.previewHeight)

            Rectangle {
                anchors.fill: parent
                radius: Math.min(8, Number((view.styleSpec && view.styleSpec.radius) || 0))
                color: Qt.rgba(view.colorPaper.r, view.colorPaper.g, view.colorPaper.b, 0.55)
                border.width: 1
                border.color: Qt.rgba(view.colorDim.r, view.colorDim.g, view.colorDim.b, 0.35)
                clip: true

                Image {
                    id: previewImg
                    anchors.fill: parent
                    anchors.margins: 4
                    asynchronous: true
                    cache: false
                    fillMode: Image.PreserveAspectFit
                    source: view.autoPoll ? view.previewSource : ""
                }

                Text {
                    visible: previewImg.status !== Image.Ready
                    anchors.centerIn: parent
                    width: parent.width - 16
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: view.previewFallbackText
                    textFormat: Text.PlainText
                    color: view.colorDim
                    font.family: view.fontFamily
                    font.pointSize: view.fontSize
                    renderType: Text.NativeRendering
                }
            }
        }
    }
}
