import QtQuick
import QtQuick.Layouts

import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

import "Styles.js" as Styles
import "FontHelper.js" as FontHelper

// Plasmoid host for the player. The model, the lines and the controls live in
// PlayerView.qml next to this file; this one is the shell-facing part — size, settings,
// chrome, and click-through.
PlasmoidItem {
    id: root

    // The widget lives on the wallpaper: no plate, no frame. The user can put one back
    // through the standard dialog.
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
        font.family: root.face
        font.pointSize: root.cfg.fontSize
        renderType: Text.NativeRendering
        textFormat: Text.PlainText
    }

    // Constant size hint for the active style, columns and font so containment never relayouts on play/pause.
    readonly property real boardWidth: Math.ceil(cell.advanceWidth * Math.max(22, cfg.columns))
        + innerPadLeft + innerPadRight
    readonly property real boardHeight: Math.ceil(lineProbe.implicitHeight * 5) + innerPadY * 2

    Layout.minimumWidth: boardWidth
    Layout.minimumHeight: boardHeight
    Layout.preferredWidth: boardWidth
    Layout.preferredHeight: boardHeight

    // The shell's edit mode: the one moment a click-through widget must take the mouse.
    readonly property bool shellEditMode: (Plasmoid.containment && Plasmoid.containment.corona)
        ? Plasmoid.containment.corona.editMode : false

    Passthrough {
        host: root
        clickThrough: root.cfg.clickThrough
        shellEditMode: root.shellEditMode
        mode: "rect"
        active: root.cfg.controls && (root.fullRepresentationItem?.playerActive ?? false)
        wrapperMask: root.fullRepresentationItem ? root.fullRepresentationItem.wrapperMask : null
        rootMask: root.fullRepresentationItem ? root.fullRepresentationItem.rootMask : null
    }

    fullRepresentation: Item {
        id: rep

        implicitWidth: root.boardWidth
        implicitHeight: root.boardHeight

        readonly property Item wrapperMask: wrapperMaskItem
        readonly property Item rootMask: rootMaskItem
        readonly property bool playerActive: view.player !== null

        function maskRect(into) {
            const chain = [root.x, root.y, rep.x, rep.y, view.x, view.y]
            const c = view.controlsRect
            return (into && chain) ? view.mapToItem(into, c.x, c.y, c.width, c.height) : Qt.rect(0, 0, 0, 0)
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
            baseValue: root.cfg.colorAccent
            basePaper: root.cfg.colorPaper
        }

        PlayerView {
            id: view
            anchors.fill: parent

            playerFilter: root.cfg.player
            playerNameMode: root.cfg.playerNameMode
            showAlbum: root.cfg.album
            showControls: root.cfg.controls
            columns: Math.max(22, root.cfg.columns)

            designStyle: root.cfg.designStyle
            styleSpec: root.styleSpec
            padLeft: root.innerPadLeft
            padTop: root.innerPadY

            fontFamily: root.face
            fontSize: root.cfg.fontSize
            colorFg: colors.fg
            colorAccent: colors.accent
            colorDim: colors.dim
        }
    }
}
