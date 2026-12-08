import QtQuick
import QtQuick.Layouts

import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

import "Styles.js" as Styles
import "FontHelper.js" as FontHelper

// Plasmoid host for the spectrum visualizer. Reads band data from shared Spectrum.qml,
// renders via shared Ring.qml, and optionally embeds shared PlayerView inside the ring.
PlasmoidItem {
    id: root

    // The visualizer lives on the wallpaper: no plate, no frame. The user can put one
    // back through the standard dialog.
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground | PlasmaCore.Types.ConfigurableBackground

    preferredRepresentation: fullRepresentation

    readonly property var cfg: Plasmoid.configuration
    readonly property string playerFace: FontHelper.resolveFace(cfg.playerFontFamily)
    readonly property var styleSpec: Styles.get(cfg.designStyle)
    readonly property int innerPadLeft: cfg.layout === 1 ? (styleSpec.padX + styleSpec.padLeftExtra) : 0
    readonly property int innerPadRight: cfg.layout === 1 ? styleSpec.padX : 0
    readonly property int innerPadY: cfg.layout === 1 ? styleSpec.padY : 0

    // Constant size hint for the active geometry and style padding.
    readonly property real boardWidth: (cfg.layout === 0
        ? 2 * (cfg.radius + cfg.minLength + cfg.maxLength + cfg.thickness)
        : Math.max(2, cfg.bars) * (cfg.thickness + cfg.spacing)) + innerPadLeft + innerPadRight
    readonly property real boardHeight: (cfg.layout === 0
        ? 2 * (cfg.radius + cfg.minLength + cfg.maxLength + cfg.thickness)
        : cfg.minLength + cfg.maxLength + cfg.thickness) + innerPadY * 2

    Layout.minimumWidth: boardWidth
    Layout.minimumHeight: boardHeight
    Layout.preferredWidth: boardWidth
    Layout.preferredHeight: boardHeight

    TextMetrics {
        id: playerCell
        font.family: root.playerFace
        font.pointSize: root.cfg.playerFontSize
        text: "0"
    }
    // ⚠️ A real Text, not FontMetrics: with NativeRendering a line comes out at the
    // hinted height (docs/GOTCHAS.md).
    Text {
        id: playerLineProbe
        visible: false
        text: "0"
        font.family: root.playerFace
        font.pointSize: root.cfg.playerFontSize
        renderType: Text.NativeRendering
        textFormat: Text.PlainText
    }
    readonly property real playerWidth: Math.ceil(playerCell.advanceWidth * Math.max(22, cfg.playerColumns))
    readonly property real playerHeight: Math.ceil(playerLineProbe.implicitHeight * 5)

    Spectrum {
        id: spectrum
        relayPort: root.cfg.relayPort
        bars: root.cfg.bars
        dataRate: root.cfg.dataRate
        idleRate: root.cfg.idleRate
        hideWhenQuiet: root.cfg.hideWhenQuiet
        quietThreshold: root.cfg.quietThreshold
        quietDelayMs: root.cfg.quietDelayMs
        mirror: root.cfg.mirror
        reverse: root.cfg.reverse
        mono: root.cfg.monoSpectrum
    }

    // The shell's edit mode: the one moment a click-through widget must take the mouse.
    readonly property bool shellEditMode: (Plasmoid.containment && Plasmoid.containment.corona)
        ? Plasmoid.containment.corona.editMode : false

    Passthrough {
        host: root
        clickThrough: root.cfg.clickThrough
        shellEditMode: root.shellEditMode
        mode: "rect"
        active: root.cfg.playerShow && root.cfg.playerControls
            && (root.fullRepresentationItem?.playerActive ?? false)
        wrapperMask: root.fullRepresentationItem ? root.fullRepresentationItem.wrapperMask : null
        rootMask: root.fullRepresentationItem ? root.fullRepresentationItem.rootMask : null
    }

    fullRepresentation: Item {
        id: rep

        implicitWidth: root.boardWidth
        implicitHeight: root.boardHeight

        readonly property Item wrapperMask: wrapperMaskItem
        readonly property Item rootMask: rootMaskItem
        readonly property bool playerActive: Boolean(playerLoader.item && playerLoader.item.controlsRect.width > 0)

        // The embedded player's controls row mapped through the loader's item into the
        // wrapper's and into the PlasmoidItem's coordinates; an empty rectangle without
        // the player. With NoBackground the wrapper's padding is 0 and the two are the same
        // rectangle; mapped anyway, so a background put back through the dialog does not
        // shift the mask off the glyphs. mapToItem() is a function, so the positions along
        // the chain are read first: a binding follows what it reads, and this one then
        // follows a move of any link — the board moves with the ring's geometry.
        function maskRect(into) {
            const view = playerLoader.item
            const chain = [root.x, root.y, rep.x, rep.y, playerLoader.x, playerLoader.y]
            if (!into || !view || !chain)
                return Qt.rect(0, 0, 0, 0)
            const c = view.controlsRect
            return view.mapToItem(into, c.x, c.y, c.width, c.height)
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
            visible: root.cfg.layout === 1
            anchors.fill: parent
            styleId: root.cfg.designStyle
            colorFg: colors.fg
            colorAccent: colors.accent
            colorDim: colors.dim
            colorValue: colors.spectrumLow
            colorPaper: colors.paper
            paperOpacity: root.cfg.paperOpacity
        }

        ColorAdapter {
            id: colors
            host: rep
            containment: Plasmoid.containment
            mode: root.cfg.colorMode
            localSample: root.cfg.adaptiveLocal
            styleSpec: (root.cfg.layout === 1 || ringDisc.visible) ? root.styleSpec : null
            paperOpacity: root.cfg.paperOpacity
            baseFg: root.cfg.playerColorFg
            baseAccent: root.cfg.playerColorAccent
            baseDim: root.cfg.playerColorDim
            baseValue: root.cfg.color
            basePaper: root.cfg.colorPaper
            baseSpectrumLow: root.cfg.color
            baseSpectrumHigh: root.cfg.colorHigh
        }

        Rectangle {
            id: ringDisc
            enabled: false
            z: -10
            visible: root.cfg.layout === 0 && root.cfg.designStyle !== "plainext"
                && Boolean(root.styleSpec.spectrumPlate) && (!root.cfg.hideWhenQuiet || spectrum.sounding)
            anchors.centerIn: ring
            width: root.cfg.radius * 2
            height: width
            radius: width / 2
            readonly property color paperCol: Qt.color(colors.paper)
            readonly property real plateAlpha: root.styleSpec.surface
                ? Math.max(0, Math.min(1, root.styleSpec.surfaceOpacity * (Math.max(0, Math.min(100, root.cfg.paperOpacity)) / 94)))
                : 0
            readonly property color rimCol: root.styleSpec.borderRole === "accent"
                ? Qt.color(colors.accent)
                : (root.styleSpec.borderRole === "fg" ? Qt.color(colors.fg) : Qt.color(colors.dim))
            color: Qt.rgba(paperCol.r, paperCol.g, paperCol.b, plateAlpha)
            border.width: root.styleSpec.borderWidth
            border.color: Qt.rgba(rimCol.r, rimCol.g, rimCol.b, root.styleSpec.borderAlpha)
            antialiasing: true
            opacity: ring.opacity
        }

        Ring {
            id: ring
            x: root.cfg.layout === 1 ? root.innerPadLeft : Math.round((parent.width - width) / 2)
            y: root.cfg.layout === 1 ? root.innerPadY : Math.round((parent.height - height) / 2)
            source: spectrum

            designStyle: root.cfg.designStyle
            styleSpec: root.styleSpec
            mirror: root.cfg.mirror
            reverse: root.cfg.reverse

            layoutMode: root.cfg.layout
            bars: root.cfg.bars
            radius: root.cfg.radius
            span: root.cfg.span
            startAngle: root.cfg.startAngle
            spacing: root.cfg.spacing
            thickness: root.cfg.thickness
            minLength: root.cfg.minLength
            maxLength: root.cfg.maxLength
            growth: root.cfg.growth
            element: root.cfg.element
            blockSize: root.cfg.blockSize
            blockGap: root.cfg.blockGap
            rounded: root.cfg.rounded
            tint: colors.spectrumLow
            tintHigh: colors.spectrumHigh
            opacityPercent: root.cfg.opacityPercent
            guide: root.cfg.guide
            smoothMs: root.cfg.smoothMs
            fadeMs: root.cfg.fadeMs
            hideWhenQuiet: root.cfg.hideWhenQuiet
        }

        Loader {
            id: playerLoader
            active: root.cfg.playerShow
            width: root.playerWidth
            height: root.playerHeight
            x: Math.round(ring.x + ring.width / 2 - width / 2)
            y: Math.round(ring.isRing
                ? ring.y + ring.height / 2 - height / 2
                : (root.cfg.growth === 1
                    ? Math.min(parent.height - height, ring.y + ring.height)
                    : Math.max(0, ring.y - height)))

            sourceComponent: PlayerView {
                quietWhenNoPlayer: true

                playerFilter: root.cfg.playerFilter
                playerNameMode: root.cfg.playerNameMode
                showAlbum: root.cfg.playerAlbum
                showControls: root.cfg.playerControls
                columns: Math.max(22, root.cfg.playerColumns)

                designStyle: root.cfg.designStyle
                styleSpec: root.styleSpec

                fontFamily: root.playerFace
                fontSize: root.cfg.playerFontSize
                colorFg: colors.fg
                colorAccent: colors.accent
                colorDim: colors.dim
            }
        }

        Text {
            id: relayNotice
            visible: !spectrum.relayUp
            anchors.horizontalCenter: parent.horizontalCenter
            y: !playerLoader.active
                ? Math.round((parent.height - height) / 2)
                : (playerLoader.y + playerLoader.height / 2 > parent.height / 2
                    ? playerLoader.y - height - 4
                    : playerLoader.y + playerLoader.height + 4)
            color: colors.spectrumLow
            opacity: 0.72
            font.family: "monospace"
            text: i18n("Audio relay offline (port %1)\nOpen Configure → Interaction & Audio to enable", root.cfg.relayPort)
            horizontalAlignment: Text.AlignHCenter
            // Not a mouse target under the partial mask (the trap above, test_10).
            textFormat: Text.PlainText
        }
    }
}
