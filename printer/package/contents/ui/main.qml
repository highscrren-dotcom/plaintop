import QtQuick
import QtQuick.Layouts

import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

import "Styles.js" as Styles
import "FontHelper.js" as FontHelper

// Plasmoid host for the Bambu Lab printer monitor. All telemetry and local
// protocol logic lives in plainprinter-relay; secrets never enter Plasma config.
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

    readonly property real boardWidth: Math.ceil(cell.advanceWidth * Math.max(36, cfg.columns))
        + innerPadLeft + innerPadRight
    readonly property real boardHeight: Math.ceil(
        (root.fullRepresentationItem ? root.fullRepresentationItem.viewContentHeight : 110)
    ) + innerPadY * 2

    Layout.minimumWidth: boardWidth
    Layout.minimumHeight: boardHeight
    Layout.preferredWidth: boardWidth
    Layout.preferredHeight: boardHeight

    readonly property bool shellEditMode: (Plasmoid.containment && Plasmoid.containment.corona)
        ? Plasmoid.containment.corona.editMode : false

    Passthrough {
        id: passthrough
        host: root
        clickThrough: root.cfg.clickThrough
        shellEditMode: root.shellEditMode
        mode: passthrough.fallback ? "rect" : "func"
        active: root.fullRepresentationItem ? root.fullRepresentationItem.hasInteractiveControls : false
        wrapperMask: root.fullRepresentationItem ? root.fullRepresentationItem.wrapperMask : null
        rootMask: root.fullRepresentationItem ? root.fullRepresentationItem.rootMask : null
    }

    fullRepresentation: Item {
        id: rep

        enabled: !passthrough.passing || view.hasInteractiveControls

        implicitWidth: root.boardWidth
        implicitHeight: root.boardHeight

        readonly property QtObject wrapperMask: passthrough.fallback ? wrapperBounds : wrapperFn
        readonly property QtObject rootMask: passthrough.fallback ? rootBounds : rootFn
        readonly property bool hasInteractiveControls: view.hasInteractiveControls
        readonly property real viewContentHeight: view.contentHeight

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
            target: view
            function onStatusChanged() { if (passthrough.fallback) boundsTimer.restart() }
            function onPreviewModeChanged() { if (passthrough.fallback) boundsTimer.restart() }
        }
        Connections {
            target: passthrough
            function onFallbackChanged() { if (passthrough.fallback) boundsTimer.restart() }
        }

        function sendSpeed(level) {
            speedSheet.busy = true
            speedSheet.errorText = ""
            const xhr = new XMLHttpRequest()
            xhr.open("POST", "http://127.0.0.1:" + root.cfg.relayPort + "/control/speed")
            xhr.setRequestHeader("Content-Type", "application/json")
            xhr.timeout = 4000
            xhr.onreadystatechange = function() {
                if (xhr.readyState !== XMLHttpRequest.DONE)
                    return
                speedSheet.busy = false
                if (xhr.status === 200) {
                    speedSheet.visible = false
                    view.pollNow()
                    return
                }
                let msg = i18n("Speed change failed (HTTP %1)", xhr.status)
                try {
                    const parsed = JSON.parse(xhr.responseText)
                    if (parsed && parsed.error)
                        msg = String(parsed.error)
                } catch (_err) {
                    // keep HTTP fallback message
                }
                speedSheet.errorText = msg
            }
            xhr.onerror = function() {
                speedSheet.busy = false
                speedSheet.errorText = i18n("Relay unreachable")
            }
            xhr.ontimeout = xhr.onerror
            xhr.send(JSON.stringify({ level: level }))
        }

        StyleChrome {
            anchors.fill: parent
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

        PrinterView {
            id: view
            anchors.fill: parent

            relayPort: root.cfg.relayPort
            pollInterval: root.cfg.pollInterval
            cameraRefreshSec: root.cfg.cameraRefreshSec
            previewHeight: root.cfg.previewHeight
            previewDefaultOpen: root.cfg.previewDefaultOpen

            showTemps: root.cfg.showTemps
            showFans: root.cfg.showFans
            showDiagnostics: root.cfg.showDiagnostics
            showAms: root.cfg.showAms
            showExternalSpool: root.cfg.showExternalSpool
            showCameraButton: root.cfg.showCameraButton
            showPlateButton: root.cfg.showPlateButton

            columns: Math.max(36, root.cfg.columns)
            designStyle: root.cfg.designStyle
            styleSpec: root.styleSpec
            padLeft: root.innerPadLeft
            padRight: root.innerPadRight
            padTop: root.innerPadY

            fontFamily: root.face
            fontSize: root.cfg.fontSize
            colorFg: colors.fg
            colorAccent: colors.accent
            colorDim: colors.dim
            colorValue: colors.value
            colorPaper: colors.paper

            onOpenSettings: Plasmoid.internalAction("configure").trigger()
            onOpenSpeedMenu: rect => {
                anchor.x = rect.x
                anchor.y = rect.y
                anchor.width = rect.width
                anchor.height = rect.height
                speedSheet.openFor(view.speedLevel, view.readOnly, anchor)
            }
        }

        Item { id: anchor; visible: false; width: 1; height: 1 }

        SpeedSheet {
            id: speedSheet
            designStyle: root.cfg.designStyle
            fontFamily: root.face
            fontSize: root.cfg.fontSize
            colorFg: colors.fg
            colorAccent: colors.accent
            colorDim: colors.dim
            colorValue: colors.value
            colorPaper: colors.paper
            paperOpacity: root.cfg.paperOpacity
            onPickSpeed: level => rep.sendSpeed(level)
        }
    }
}
