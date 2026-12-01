import QtQuick

import org.kde.plasma.private.mpris as Mpris

// The player as text. Reads one MPRIS player through Plasma's own kmpris model and draws
// it the way the monitor draws its lines: monospace, no frames, a slash bar for the
// position. The controls are text too — three glyphs with a mouse area under each.
//
// Shared by two hosts — the player widget and the visualizer, which draws it in the
// centre of its ring — so install.sh copies this file into both packages from
// player/shared/. Strings go through the bare i18n() of whichever plasmoid loads the
// copy: the domain follows the host, and both catalogs carry these strings.
//
// The data is org.kde.plasma.private.mpris, the module behind Plasma's media controller:
// its Mpris2Model lists every player on the session bus, row 0 being a multiplexer that
// follows whoever is playing. Should that private module ever break, the same properties
// are reachable through org.kde.plasma.workspace.dbus (a Properties object on
// org.mpris.MediaPlayer2.<name> over SessionBus) — a fallback, not implemented.
Item {
    id: view

    // Which player to follow. Empty: the multiplexer, whoever is playing. Otherwise the
    // row whose identity or desktop entry contains the text, case-insensitively — "vlc",
    // "spotify", "strawberry" — with the multiplexer as the fallback when none does.
    property string playerFilter: ""
    // 0 = raw MPRIS identity, 1 = strip browser vendor prefix ("Mozilla LibreWolf" -> "LibreWolf"),
    // 2 = hide player name (keep "NOW PLAYING"), 3 = hide entire header line.
    property int playerNameMode: 0
    property bool showAlbum: true
    property bool showControls: true
    property int columns: 44
    // With no player on the bus the widget says so; inside the visualizer's ring the same
    // moment should draw nothing at all, so the host sets this and the lines come out empty.
    property bool quietWhenNoPlayer: false

    property string designStyle: "plainext"
    property var styleSpec: ({})
    property int padLeft: 0
    property int padTop: 0

    property string fontFamily: "JetBrainsMono Nerd Font Mono"
    property int fontSize: 10
    property color colorFg: "#C8CCD4"
    property color colorAccent: "#E05561"
    property color colorDim: "#6B7280"

    readonly property string barMode: String((styleSpec && styleSpec.barMode) || "text")
    readonly property string barFillChar: String((styleSpec && styleSpec.barFillChar) || "/")
    readonly property string barEmptyChar: String((styleSpec && styleSpec.barEmptyChar) || " ")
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
        font.family: view.fontFamily
        font.pointSize: view.fontSize
        renderType: Text.NativeRendering
        textFormat: Text.PlainText
    }
    readonly property real charWidth: Math.max(1, cell.advanceWidth)
    readonly property real lineHeight: Math.max(1, lineProbe.implicitHeight)

    Mpris.Mpris2Model { id: mpris2Model }

    // Every row of the model as a small object, so a player can be found by name with
    // the roles addressed by name rather than by number. The rows are few.
    Instantiator {
        id: rows
        model: mpris2Model
        delegate: QtObject {
            required property int index
            required property string identity
            required property string desktopEntry
            required property bool isMultiplexer
            required property var container
            // The name arrives after the row: match again when it does.
            onIdentityChanged: view.pick()
            onDesktopEntryChanged: view.pick()
        }
        onObjectAdded: (index, object) => view.pick()
        onObjectRemoved: (index, object) => view.pick()
    }

    // The container of the row that matches the filter; null means "use the multiplexer".
    // The model's own currentPlayer is left alone: its bookkeeping across players coming
    // and going is what Plasma's controller relies on, and it already means "whoever plays".
    property var chosen: null
    readonly property var player: chosen ?? (mpris2Model.currentPlayer ?? null)

    onPlayerFilterChanged: pick()

    function pick() {
        const want = playerFilter.trim().toLowerCase()
        let found = null
        if (want.length > 0) {
            for (let i = 0; i < rows.count; ++i) {
                const r = rows.objectAt(i)
                if (!r || r.isMultiplexer)
                    continue
                if (r.identity.toLowerCase().includes(want) || r.desktopEntry.toLowerCase().includes(want)) {
                    found = r.container
                    break
                }
            }
        }
        chosen = found
    }

    // What the widget shows, read through `?.`: the player is null whenever nothing is on
    // the bus, and the multiplexer's container goes away with the last player.
    function formatIdentity(rawName, mode) {
        const raw = String(rawName || "").trim()
        if (mode === 2 || mode === 3)
            return ""
        if (mode === 1 && raw.length > 0) {
            const cleaned = raw.replace(/^Mozilla\s+/i, "").replace(/^Google\s+/i, "").trim()
            return cleaned.length > 0 ? cleaned : raw
        }
        return raw
    }

    readonly property string rawIdentity: player?.identity ?? ""
    readonly property string identity: formatIdentity(rawIdentity, playerNameMode)
    readonly property string track: player?.track ?? ""
    readonly property string artist: player?.artist ?? ""
    readonly property string album: player?.album ?? ""
    readonly property double length: player?.length ?? 0          // µs
    readonly property real rate: player?.rate ?? 1
    readonly property int status: player?.playbackStatus ?? Mpris.PlaybackStatus.Unknown
    readonly property bool playing: status === Mpris.PlaybackStatus.Playing
    readonly property bool paused: status === Mpris.PlaybackStatus.Paused
    // The status word after the controls lights up while this runs (see controlsRow).
    Timer { id: statusFlash; interval: 1200 }
    onPlayingChanged: if (player !== null) statusFlash.restart()
    readonly property bool canGoNext: player?.canGoNext ?? false
    readonly property bool canGoPrevious: player?.canGoPrevious ?? false
    readonly property bool canPlay: player?.canPlay ?? false
    readonly property bool canPause: player?.canPause ?? false

    // The position is not polled by the model: it holds what the player last reported —
    // a Seeked signal or an explicit query — and the widget counts on from there at the
    // playback rate, asking the player again every ten seconds while playing; the model
    // asks by itself on a track, rate or status change. Plasma's own controller does the same.
    property double position: 0                                     // µs

    Connections {
        target: view.player
        function onPositionChanged() { view.position = view.player.position }
    }

    onPlayerChanged: {
        position = player?.position ?? 0
        player?.updatePosition()
    }

    Timer {
        id: clock
        interval: 1000
        repeat: true
        running: view.playing && view.player !== null
        property int ticks: 0
        onRunningChanged: ticks = 0
        onTriggered: {
            view.position += view.rate * 1000000
            if (view.length > 0 && view.position > view.length)
                view.position = view.length
            if (++ticks % 10 === 0)
                view.player.updatePosition()
        }
    }

    // ── Formatting ────────────────────────────────────────────────────────────
    // Written here, not through a Formatter: the ready-made ones insert invisible
    // U+2009/U+200B characters and the monospace columns drift (docs/GOTCHAS.md).

    // m:ss, or h:mm:ss when the track is an hour or longer.
    function timeText(us, hours) {
        const s = Math.max(0, Math.round(us / 1000000))
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60), sec = s % 60
        const head = hours ? h + ":" + String(m).padStart(2, "0") : String(m)
        return head + ":" + String(sec).padStart(2, "0")
    }

    // Progress bar for text styles ("/" in PlainExt, block/hash chars in Terminal/Retro).
    function bar(pct, width) {
        const k = Math.max(0, Math.min(width, Math.round(pct * width / 100)))
        const fc = (barMode === "block" || barMode === "hash") ? (Array.from(barFillChar)[0] || "/") : "/"
        const ec = (barMode === "block" || barMode === "hash") ? (Array.from(barEmptyChar)[0] || " ") : " "
        return fc.repeat(k) + ec.repeat(width - k)
    }

    // Cuts a line of parts to the column width, ending it with an ellipsis. Code points,
    // not UTF-16 units, so a dash or a non-Latin title is not cut in half.
    function fit(parts) {
        let left = columns
        const out = []
        for (let i = 0; i < parts.length; ++i) {
            const chars = Array.from(parts[i].text)
            if (chars.length > left) {
                out.push({ text: chars.slice(0, Math.max(0, left - 1)).join("") + "…", role: parts[i].role })
                break
            }
            out.push(parts[i])
            left -= chars.length
            // The parts so far fill the line exactly and more is to come: the ellipsis
            // takes the last column, so the dropped part still shows as a cut.
            if (left === 0 && parts.slice(i + 1).some(p => p.text.length > 0)) {
                out[i] = { text: chars.slice(0, -1).join("") + "…", role: parts[i].role }
                break
            }
        }
        return out
    }

    // ── Lines ─────────────────────────────────────────────────────────────────
    // Lines plus optional graphical progress descriptor for styled progress meters.
    readonly property var viewModel: {
        const out = []
        let progress = null
        const header = typeof i18nc === "function" ? i18nc("the widget's header line", "NOW PLAYING") : "NOW PLAYING"
        if (!player) {
            if (quietWhenNoPlayer)
                return { lines: out, progress: null }
            const noPlayerText = typeof i18nc === "function" ? i18nc("no MPRIS player on the bus", "no player") : "no player"
            out.push([{ text: header, role: "fg" },
                      { text: "  " + noPlayerText, role: "dim" }])
            return { lines: out, progress: null }
        }
        if (playerNameMode !== 3) {
            if (identity.length > 0)
                out.push(fit([{ text: header, role: "fg" }, { text: "  " + identity, role: "dim" }]))
            else
                out.push(fit([{ text: header, role: "fg" }]))
        }

        if (artist.length > 0 && track.length > 0)
            out.push(fit([{ text: artist + " — ", role: "fg" }, { text: track, role: "accent" }]))
        else if (track.length > 0)
            out.push(fit([{ text: track, role: "accent" }]))
        else if (artist.length > 0)
            out.push(fit([{ text: artist, role: "fg" }]))

        if (showAlbum && album.length > 0)
            out.push(fit([{ text: album, role: "dim" }]))

        if (!playing && !paused) {
            const stoppedText = typeof i18nc === "function" ? i18nc("playback status", "stopped") : "stopped"
            out.push([{ text: stoppedText, role: "dim" }])
            return { lines: out, progress: null }
        }
        // With the controls hidden a pause has nowhere else to show: it goes after the time.
        const pausedWord = typeof i18nc === "function" ? i18nc("playback status", "paused") : "paused"
        const note = (paused && !showControls) ? "  " + pausedWord : ""
        let line
        if (length > 0) {
            const hours = Math.round(length / 1000000) >= 3600
            const total = timeText(length, hours)
            const elapsed = timeText(Math.min(position, length), hours).padStart(total.length)
            const time = elapsed + " / " + total
            const width = columns - 2 - time.length - note.length
            const pct = Math.max(0, Math.min(100, position * 100 / length))
            if (width > 0)
                progress = { index: out.length, pct: pct, width: width, time: time, note: note }
            line = (width > 0 ? bar(pct, width) + "  " : "") + time
        } else {
            line = timeText(position, Math.round(position / 1000000) >= 3600)
        }
        const parts = [{ text: line, role: "fg" }]
        if (note.length > 0)
            parts.push({ text: note, role: "dim" })
        out.push(fit(parts))
        return { lines: out, progress: progress }
    }
    readonly property var lines: viewModel.lines
    readonly property var progressInfo: viewModel.progress

    function paint(role) {
        switch (role) {
        case "accent": return view.colorAccent
        case "dim": return view.colorDim
        default: return view.colorFg
        }
    }

    // The controls row's rectangle in the view's coordinates: from the first glyph to the end
    // of the last, the row's height. Empty while the row is hidden — no player, or the
    // controls switched off — so that nothing in the widget takes the mouse then. The hosts
    // put this rectangle on the applet's wrapper as its containmentMask (decision 11), and
    // only this area takes clicks while the rest passes them through. Summed by hand rather
    // than through mapToItem(): a binding follows only the properties it reads, and the
    // column, the row and the glyphs are each the direct child of the previous one.
    readonly property rect controlsRect: controlsRow.visible
        ? Qt.rect(board.x + controlsRow.x + prevControl.x, board.y + controlsRow.y,
                  nextControl.x + nextControl.width - prevControl.x, controlsRow.height)
        : Qt.rect(0, 0, 0, 0)

    // A widget line: monospace text, colour and size set in place.
    // ⚠️ textFormat: PlainText is what keeps the widget out of the mouse's way: a Text with
    // the default AutoText accepts the left button (qquicktext.cpp), and under the partial
    // mask any child that accepts the button arms the wrapper's press-and-hold timer, so an
    // ordinary click on the text would enter the desktop's edit mode 800 ms later —
    // tests/passthrough.qml, test_10. Every Text here derives from this one.
    component Line: Text {
        color: view.colorFg
        font.family: view.fontFamily
        font.pointSize: view.fontSize
        renderType: Text.NativeRendering
        textFormat: Text.PlainText
    }

    // A control: a glyph and a mouse area, subtle hover pill in styled modes. Dim when
    // the player says it cannot do it — the call would silently do nothing anyway.
    component Control: Line {
        property bool can: true
        signal pressed()
        color: can ? view.colorFg : view.colorDim
        Rectangle {
            enabled: false
            z: -1
            visible: view.designStyle !== "plainext" && parent.can && controlArea.containsMouse
            anchors.fill: parent
            anchors.margins: -2
            radius: Math.min(6, Number(view.styleSpec && view.styleSpec.radius) || 3)
            color: view.colorAccent
            opacity: 0.22
        }
        MouseArea {
            id: controlArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: parent.can ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: parent.pressed()
        }
    }

    Column {
        id: board
        x: view.padLeft
        y: view.padTop
        spacing: 0

        Repeater {
            model: view.lines.length

            Item {
                id: lineWrap
                required property int index
                readonly property var parts: view.lines[index] || []
                readonly property bool isGraphProg: view.isGraphicalBar
                    && view.progressInfo !== null && index === view.progressInfo.index
                implicitWidth: isGraphProg ? progressRow.implicitWidth : lineRow.implicitWidth
                implicitHeight: view.lineHeight

                Row {
                    id: lineRow
                    visible: !lineWrap.isGraphProg
                    spacing: 0

                    Repeater {
                        model: lineWrap.parts.length

                        Line {
                            required property int index
                            readonly property var part: lineWrap.parts[index] || ({ text: "", role: "fg" })
                            text: part.text
                            color: view.paint(part.role)
                        }
                    }
                }

                Row {
                    id: progressRow
                    visible: lineWrap.isGraphProg
                    height: view.lineHeight
                    spacing: 0
                    readonly property var pInfo: view.progressInfo || ({ pct: 0, width: 10, time: "", note: "" })
                    readonly property color barFillCol: (view.barGlow || view.barMode === "segmented")
                        ? view.colorAccent : view.colorFg

                    Item {
                        id: meterBox
                        enabled: false
                        width: Math.max(24, Math.round(progressRow.pInfo.width * view.charWidth))
                        height: view.lineHeight
                        readonly property real frac: Math.max(0, Math.min(1, progressRow.pInfo.pct / 100))
                        readonly property int trackH: view.barMode === "hairline" ? 2
                            : (view.barMode === "pill" ? 7 : (view.barMode === "segmented" ? 6 : 5))
                        readonly property real rad: (view.barMode === "pill" || view.barMode === "graphical")
                            ? Math.floor(trackH / 2) : 0

                        Item {
                            visible: view.barMode !== "segmented"
                            anchors.verticalCenter: parent.verticalCenter
                            width: meterBox.width
                            height: meterBox.trackH

                            Rectangle {
                                anchors.fill: parent
                                radius: meterBox.rad
                                color: view.colorDim
                                opacity: view.barMode === "hairline" ? 0.28 : 0.22
                            }
                            Rectangle {
                                visible: view.barGlow && meterBox.frac > 0
                                x: 0; y: -1
                                width: Math.max(2, Math.round(parent.width * meterBox.frac))
                                height: parent.height + 2
                                radius: meterBox.rad + 1
                                color: progressRow.barFillCol
                                opacity: 0.28
                            }
                            Rectangle {
                                x: 0; y: 0
                                width: meterBox.frac > 0 ? Math.max(2, Math.round(parent.width * meterBox.frac)) : 0
                                height: parent.height
                                radius: meterBox.rad
                                color: progressRow.barFillCol
                                opacity: 0.90
                            }
                            Rectangle {
                                visible: view.barMode === "hairline"
                                width: 5; height: 5; radius: 2.5
                                x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * meterBox.frac) - 2))
                                anchors.verticalCenter: parent.verticalCenter
                                color: view.colorAccent
                            }
                        }

                        Row {
                            id: segRow
                            visible: view.barMode === "segmented"
                            anchors.verticalCenter: parent.verticalCenter
                            readonly property int count: Math.max(4, Math.min(20, Math.floor(meterBox.width / 8)))
                            readonly property real cellGap: 2
                            readonly property real cellW: Math.max(2, (meterBox.width - (count - 1) * cellGap) / count)
                            readonly property int lit: Math.round(meterBox.frac * count)
                            spacing: cellGap

                            Repeater {
                                model: segRow.count
                                Rectangle {
                                    required property int index
                                    width: segRow.cellW
                                    height: meterBox.trackH
                                    color: index < segRow.lit ? progressRow.barFillCol : view.colorDim
                                    opacity: index < segRow.lit ? 0.95 : 0.22
                                }
                            }
                        }
                    }

                    Line {
                        text: lineWrap.isGraphProg ? ("  " + progressRow.pInfo.time) : ""
                        color: view.colorFg
                    }
                    Line {
                        visible: lineWrap.isGraphProg && progressRow.pInfo.note.length > 0
                        text: lineWrap.isGraphProg ? progressRow.pInfo.note : ""
                        color: view.colorDim
                    }
                }
            }
        }

        // The only part of the widget that takes the mouse — see controlsRect above. The
        // three MouseAreas are the widget's only input items; a hover area over the whole
        // board would take hover everywhere (tests/passthrough.qml, test_13).
        Row {
            id: controlsRow
            visible: view.showControls && view.player !== null
            spacing: 0

            Control {
                id: prevControl
                text: "<<"
                can: view.canGoPrevious
                onPressed: view.player?.Previous()
            }
            Line { text: "   " }
            Control {
                text: view.playing ? "||" : "> "
                can: view.playing ? view.canPause : view.canPlay
                onPressed: view.player?.PlayPause()
            }
            Line { text: "   " }
            Control {
                id: nextControl
                text: ">>"
                can: view.canGoNext
                onPressed: view.player?.Next()
            }
            // The state in a word after the controls — "playing" as well as "paused", so
            // the row reads the same either way — lit in the accent colour for a moment
            // when it changes: the press is answered where the eye is, before the bar
            // visibly moves, and a player that takes a second to follow (the SMTC of an
            // Electron app) still shows what was asked.
            Line {
                visible: view.playing || view.paused
                text: "  " + (view.playing
                    ? (typeof i18nc === "function" ? i18nc("playback status", "playing") : "playing")
                    : (typeof i18nc === "function" ? i18nc("playback status", "paused") : "paused"))
                color: statusFlash.running ? view.colorAccent : view.colorDim
                Behavior on color { ColorAnimation { duration: 350 } }
            }
        }
    }
}
