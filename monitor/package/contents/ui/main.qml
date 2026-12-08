import QtQuick
import QtQuick.Layouts

import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support

import "../code/description.js" as Description
import "Styles.js" as Styles
import "FontHelper.js" as FontHelper

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground | PlasmaCore.Types.ConfigurableBackground

    preferredRepresentation: fullRepresentation

    readonly property var cfg: Plasmoid.configuration
    readonly property string face: FontHelper.resolveFace(cfg.fontFamily)
    readonly property var styleSpec: Styles.get(cfg.designStyle)
    readonly property int innerPadLeft: styleSpec.padX + styleSpec.padLeftExtra
    readonly property int innerPadTop: styleSpec.padY
    readonly property int innerPadRight: styleSpec.padX
    readonly property int effectiveHeight: Math.max(cfg.widgetHeight, cfg.padTop + Math.ceil(fullRepresentationItem && fullRepresentationItem.contentHeight ? fullRepresentationItem.contentHeight : 0))

    Layout.minimumWidth: cfg.widgetWidth
    Layout.minimumHeight: effectiveHeight
    Layout.preferredWidth: cfg.widgetWidth
    Layout.preferredHeight: effectiveHeight

    readonly property var blocks: {
        const raw = cfg.blocksJson
        if (raw && raw.length > 0) {
            try {
                const parsed = JSON.parse(raw)
                if (Array.isArray(parsed) && parsed.length > 0)
                    return parsed
            } catch (e) {
                console.warn("plaintop: the description in the settings does not parse, using the packaged one:", e)
            }
        }
        return Description.BLOCKS
    }

    TextMetrics {
        id: cell
        font.family: root.face
        font.pointSize: root.cfg.fontSize
        text: "0"
    }

    readonly property real secondX: root.cfg.secondColumn > 0 ? root.cfg.secondColumn : Math.round(root.cfg.widgetWidth / 2)

    MonitorData {
        id: monitorData
        blocks: root.blocks
        rate: root.cfg.updateInterval
        processInterval: root.cfg.processInterval
        barWidth: root.cfg.barWidth
        barFill: root.cfg.barFill
        barEmpty: root.cfg.barEmpty
        separatorChar: root.cfg.separatorChar
        separatorWidth: root.cfg.separatorWidth
        sparkGlyphs: root.cfg.sparkGlyphs
        actions: root.cfg.actions
        servicesScript: Qt.resolvedUrl("../code/services.sh").toString().replace("file://", "")
        healthScript: Qt.resolvedUrl("../code/health.sh").toString().replace("file://", "")
        columns: Math.max(20, Math.floor(((monitorData.twoColumns ? root.secondX : root.cfg.widgetWidth)
                                          - root.cfg.padLeft - root.innerPadLeft - root.innerPadRight)
                                         / Math.max(1, cell.advanceWidth)))
        columns2: Math.max(20, Math.floor((root.cfg.widgetWidth - root.secondX - root.innerPadRight)
                                          / Math.max(1, cell.advanceWidth)))
    }

    // ── Click-through via shared Passthrough ──────────────────────────────────
    readonly property bool shellEditMode: (Plasmoid.containment && Plasmoid.containment.corona)
        ? Plasmoid.containment.corona.editMode : false

    Passthrough {
        id: passthrough
        host: root
        clickThrough: root.cfg.clickThrough
        shellEditMode: root.shellEditMode
        mode: root.cfg.actions ? (fallback ? "rect" : "func") : "full"
        active: root.cfg.actions
        wrapperMask: root.fullRepresentationItem ? root.fullRepresentationItem.wrapperMask : null
        rootMask: root.fullRepresentationItem ? root.fullRepresentationItem.rootMask : null
    }

    // ── Running actions ───────────────────────────────────────────────────────
    property var pendingTitles: ({})

    P5Support.DataSource {
        id: runner
        engine: "executable"
        interval: 0
        onNewData: function(source, data) {
            disconnectSource(source)
            const title = root.pendingTitles[source] || ""
            delete root.pendingTitles[source]
            const code = Number(data["exit code"])
            if (code !== 0 && !isNaN(code)) {
                const err = String(data.stderr || "").trim().split("\n")[0]
                root.fullRepresentationItem?.showNotice(title,
                    err.length > 0 ? err : i18nc("a line action failed: its exit code", "exit code %1", code))
            }
        }
    }

    function command(it) {
        let cmd = String(it.run || "")
        if (it.editor === true)
            cmd = (String(root.cfg.editor).trim() || "kate") + " " + cmd
        if (it.terminal === true) {
            const body = it.hold === true ? cmd + "; printf '\\n[Enter] '; read -r _" : cmd
            cmd = (String(root.cfg.terminal).trim() || "konsole -e") + " sh -c " + monitorData.sh(body)
        } else if (it.gui === true || it.editor === true) {
            cmd = "sh -c " + monitorData.sh(cmd)
        }
        if (it.terminal === true || it.gui === true || it.editor === true)
            cmd = "if command -v systemd-run >/dev/null 2>&1; then setsid -f systemd-run --user --scope --quiet --collect -- "
                + cmd + " >/dev/null 2>&1; else setsid -f " + cmd + " >/dev/null 2>&1; fi"
        return cmd
    }

    function runItem(title, it) {
        if (!it) return
        if (it.configure === true) {
            Plasmoid.internalAction("configure").trigger()
            return
        }
        const key = command(it) + " # " + Date.now() + "." + Math.floor(Math.random() * 1e6)
        root.pendingTitles[key] = String(title || "")
        runner.connectSource(key)
    }

    fullRepresentation: Item {
        id: rep

        enabled: !passthrough.passing || root.cfg.actions

        implicitWidth: root.cfg.widgetWidth
        implicitHeight: root.effectiveHeight
        readonly property real contentHeight: view.contentHeight

        readonly property QtObject wrapperMask: passthrough.fallback ? wrapperBounds : wrapperFn
        readonly property QtObject rootMask: passthrough.fallback ? rootBounds : rootFn

        function hit(frame, p) {
            if (!frame) return false
            const q = view.mapFromItem(frame, p.x, p.y)
            return view.activeAt(q.x, q.y)
        }
        QtObject {
            id: wrapperFn
            function contains(p: point): bool { return rep.hit(root.parent, p) }
        }
        QtObject {
            id: rootFn
            function contains(p: point): bool { return rep.hit(root, p) }
        }

        Item { id: wrapperBounds; visible: false }
        Item { id: rootBounds; visible: false }
        Timer {
            id: boundsTimer
            interval: 80
            onTriggered: rep.refreshBounds()
        }
        function refreshBounds() {
            const b = view.activeBounds()
            const place = function(item, frame) {
                const r = frame ? view.mapToItem(frame, b.x, b.y, b.width, b.height) : b
                item.x = r.x; item.y = r.y; item.width = r.width; item.height = r.height
            }
            place(wrapperBounds, root.parent)
            place(rootBounds, root)
        }
        Connections {
            target: monitorData
            function onLinesChanged() { if (passthrough.fallback) boundsTimer.restart() }
            function onLines2Changed() { if (passthrough.fallback) boundsTimer.restart() }
        }
        Connections {
            target: passthrough
            function onFallbackChanged() { if (passthrough.fallback) boundsTimer.restart() }
        }

        function showNotice(title, text) {
            menu.notice(title, text, anchor)
        }

        StyleChrome {
            x: root.cfg.padLeft
            y: root.cfg.padTop
            width: Math.max(80, parent.width - x)
            height: Math.max(80, parent.height - y, Math.ceil(view.contentHeight))
            styleId: root.cfg.designStyle
            colorFg: colors.fg
            colorAccent: colors.accent
            colorDim: colors.dim
            colorValue: colors.value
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
            baseValue: root.cfg.colorValue
            basePaper: root.cfg.colorPaper
        }

        MonitorView {
            id: view
            anchors.fill: parent
            lines: monitorData.lines
            lines2: monitorData.lines2
            secondColumn: root.secondX

            designStyle: root.cfg.designStyle
            styleSpec: root.styleSpec

            fontFamily: root.face
            fontSize: root.cfg.fontSize
            padLeft: root.cfg.padLeft
            padTop: root.cfg.padTop
            innerPadLeft: root.innerPadLeft
            innerPadTop: root.innerPadTop

            colorFg: colors.fg
            colorAccent: colors.accent
            colorDim: colors.dim
            colorValue: colors.value

            onActivate: (action, button, column, index, area) => {
                anchor.x = area.x
                anchor.y = area.y
                anchor.width = area.width
                anchor.height = area.height
                const items = action.items || []
                const first = items.length > 0 ? items[0] : null
                if (button === Qt.RightButton || first === null) {
                    view.framedColumn = column
                    view.framedIndex = index
                    menu.openMenu(action, anchor)
                } else if (first.confirm === true) {
                    view.framedColumn = column
                    view.framedIndex = index
                    menu.ask(action, first, anchor)
                } else {
                    root.runItem(action.title, first)
                }
            }
        }

        Item { id: anchor; visible: false; width: 1; height: 1 }

        ActionMenu {
            id: menu
            designStyle: root.cfg.designStyle
            fontFamily: root.face
            fontSize: root.cfg.fontSize
            colorFg: colors.fg
            colorAccent: colors.accent
            colorDim: colors.dim
            colorValue: colors.value
            colorPaper: colors.paper
            paperOpacity: root.cfg.paperOpacity
            frame: root.cfg.frame
            onRun: it => root.runItem(menu.action ? menu.action.title : "", it)
            onVisibleChanged: if (!visible) { view.framedColumn = -1; view.framedIndex = -1 }
        }
    }
}
