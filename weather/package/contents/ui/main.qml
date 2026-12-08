import QtQuick
import QtQuick.Layouts

import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

import "Sources.js" as Sources
import "Icons.js" as Icons
import "Styles.js" as Styles
import "FontHelper.js" as FontHelper

// Plasmoid host for the weather widget. Size, settings, chrome, and full click-through
// live here; requests and formatting live in WeatherView.qml.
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
        textFormat: Text.PlainText
        font.family: root.face
        font.pointSize: root.cfg.fontSize
        renderType: Text.NativeRendering
    }

    Text {
        id: iconProbe
        visible: false
        text: Icons.BLANK.join("\n")
        textFormat: Text.PlainText
        font.family: root.face
        font.pixelSize: Math.max(1, root.cfg.iconSize)
        lineHeightMode: Text.FixedHeight
        lineHeight: Math.max(1, root.cfg.iconSize)
        renderType: Text.NativeRendering
    }

    readonly property int dayRows: Math.max(0, Math.min(Sources.get(cfg.source).maxDays, cfg.days))
    readonly property real lineHeight: lineProbe.implicitHeight
    readonly property real iconWidth: cfg.icon === 1 ? iconProbe.implicitWidth + cell.advanceWidth : 0
    readonly property real iconHeight: cfg.icon === 1 ? Icons.HEIGHT * Math.max(1, cfg.iconSize) : 0
    readonly property real boardWidth: Math.ceil(iconWidth + cell.advanceWidth * Math.max(10, cfg.columns))
        + innerPadLeft + innerPadRight
    readonly property real boardHeight: Math.ceil(lineHeight * (1 + (cfg.attribution ? 1 : 0))
                                                  + Math.max(iconHeight, lineHeight * (1 + dayRows)))
        + innerPadY * 2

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
        mode: "full"
    }

    fullRepresentation: Item {
        id: rep

        // Input off on the widget itself: in edit mode the wrapper takes the mouse, not us.
        enabled: !root.cfg.clickThrough

        implicitWidth: root.boardWidth
        implicitHeight: root.boardHeight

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

        WeatherView {
            anchors.fill: parent

            designStyle: root.cfg.designStyle
            styleSpec: root.styleSpec
            padLeft: root.innerPadLeft
            padTop: root.innerPadY

            latitude: root.cfg.latitude
            longitude: root.cfg.longitude
            placeName: root.cfg.placeName
            timezone: root.cfg.timezone
            guessedLat: root.cfg.guessedLat
            guessedLon: root.cfg.guessedLon
            guessedName: root.cfg.guessedName
            source: root.cfg.source
            apiKey: root.cfg.apiKey
            units: root.cfg.units
            days: root.cfg.days
            attribution: root.cfg.attribution
            columns: Math.max(10, root.cfg.columns)
            icon: root.cfg.icon
            iconSize: root.cfg.iconSize
            cachedJson: root.cfg.lastWeather
            cachedTime: root.cfg.lastFetched

            fontFamily: root.face
            fontSize: root.cfg.fontSize
            colorFg: colors.fg
            colorAccent: colors.accent
            colorDim: colors.dim

            // The cache (the answer in the common shape, with its source) and the guess live
            // in the config, so they survive a shell restart (verified in the offscreen host,
            // 2026-09-23) and the widget has something to draw before its first request
            // completes.
            onFetched: (json, iso) => {
                root.cfg.lastWeather = json
                root.cfg.lastFetched = iso
            }
            onGuessed: (lat, lon, name) => {
                root.cfg.guessedLat = lat
                root.cfg.guessedLon = lon
                root.cfg.guessedName = name
            }
        }
    }
}
