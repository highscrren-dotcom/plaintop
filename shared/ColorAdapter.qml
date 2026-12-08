import QtQuick
import org.kde.kirigami as Kirigami

import "AdaptiveColors.js" as AdaptiveColors

// Non-visual color resolution adapter attached inside a widget's fullRepresentation.
// Kept visible=true, opacity=0, enabled=false so Qt Quick renders the internal 96x54
// Canvas when sampling the desktop wallpaper without intercepting events or leaking grab objects.
Item {
    id: adapter

    visible: true
    opacity: 0
    enabled: false
    width: 1
    height: 1
    z: -1000

    property Item host: null
    property var containment: null
    property Item wallpaperOverride: null

    property string mode: "static"
    property bool localSample: true

    property var styleSpec: null
    property int paperOpacity: 94

    property string baseFg: "#C8CCD4"
    property string baseAccent: "#E05561"
    property string baseDim: "#6B7280"
    property string baseValue: "#8FB6E0"
    property string basePaper: "#141820"
    property string baseToday: "#8FB6E0"
    property string baseNote: "#8FB6E0"
    property string baseHoliday: "#C8A35A"
    property string baseSpectrumLow: "#C8CCD4"
    property string baseSpectrumHigh: ""

    property string themeAccentOverride: ""
    property string themeBgOverride: ""

    readonly property bool needsWallpaper: mode === "adaptive" || mode === "wallpaper" || mode === "accent"
    readonly property Item _wallpaper: wallpaperOverride
        ? wallpaperOverride
        : (containment && containment.wallpaperGraphicsObject ? containment.wallpaperGraphicsObject : null)

    SystemPalette {
        id: sysPal
        colorGroup: SystemPalette.Active
    }

    readonly property string _themeAccent: {
        if (themeAccentOverride.length > 0) return themeAccentOverride
        const kh = Kirigami.Theme.highlightColor
        if (kh && kh.a > 0.01 && (kh.r > 0.02 || kh.g > 0.02 || kh.b > 0.02))
            return AdaptiveColors.toHex(kh)
        const sh = sysPal.highlight
        if (sh && sh.a > 0.01 && (sh.r > 0.02 || sh.g > 0.02 || sh.b > 0.02))
            return AdaptiveColors.toHex(sh)
        return "#3DAEE9"
    }

    readonly property string _themeBg: {
        if (themeBgOverride.length > 0) return themeBgOverride
        const kb = Kirigami.Theme.backgroundColor
        if (kb && kb.a > 0.01 && (kb.r > 0.02 || kb.g > 0.02 || kb.b > 0.02))
            return AdaptiveColors.toHex(kb)
        const sb = sysPal.window
        if (sb && sb.a > 0.01 && (sb.r > 0.02 || sb.g > 0.02 || sb.b > 0.02))
            return AdaptiveColors.toHex(sb)
        return "#1B1E20"
    }

    property var sample: null
    property var globalSample: null

    readonly property int _sampleW: 96
    readonly property int _sampleH: 54
    property var _fullPixels: null
    property int _captureToken: 0
    property var _grabResult: null
    property string _lastRegionKey: ""

    readonly property var resolved: AdaptiveColors.resolve({
        mode: mode,
        sample: needsWallpaper ? sample : null,
        globalSample: needsWallpaper ? globalSample : null,
        styleSpec: styleSpec,
        paperOpacity: paperOpacity,
        themeAccent: _themeAccent,
        themeBg: _themeBg,
        base: {
            fg: baseFg,
            accent: baseAccent,
            dim: baseDim,
            value: baseValue,
            paper: basePaper,
            today: baseToday,
            note: baseNote,
            holiday: baseHoliday,
            spectrumLow: baseSpectrumLow,
            spectrumHigh: baseSpectrumHigh
        }
    })

    readonly property string fg: resolved.fg
    readonly property string accent: resolved.accent
    readonly property string dim: resolved.dim
    readonly property string value: resolved.value
    readonly property string paper: resolved.paper
    readonly property string today: resolved.today
    readonly property string note: resolved.note
    readonly property string holiday: resolved.holiday
    readonly property string spectrumLow: resolved.spectrumLow
    readonly property string spectrumHigh: resolved.spectrumHigh

    function refresh() {
        _lastRegionKey = ""
        if (!needsWallpaper) {
            _fullPixels = null
            sample = null
            globalSample = null
            _grabResult = null
            probeImg.source = ""
            return
        }
        captureDebounce.restart()
    }

    function _regionBounds() {
        const wp = _wallpaper
        if (!localSample || !host || !wp || !(wp.width > 1) || !(wp.height > 1)) {
            return { x0: 0, y0: 0, x1: _sampleW, y1: _sampleH, key: "full" }
        }
        let rect
        try {
            rect = host.mapToItem(wp, 0, 0, Math.max(1, host.width), Math.max(1, host.height))
        } catch (e) {
            return { x0: 0, y0: 0, x1: _sampleW, y1: _sampleH, key: "full" }
        }
        const rx = Math.max(0, Math.min(wp.width, rect.x))
        const ry = Math.max(0, Math.min(wp.height, rect.y))
        const rx2 = Math.max(rx + 1, Math.min(wp.width, rect.x + rect.width))
        const ry2 = Math.max(ry + 1, Math.min(wp.height, rect.y + rect.height))
        const x0 = Math.max(0, Math.min(_sampleW - 1, Math.floor((rx / wp.width) * _sampleW)))
        const y0 = Math.max(0, Math.min(_sampleH - 1, Math.floor((ry / wp.height) * _sampleH)))
        const x1 = Math.max(x0 + 1, Math.min(_sampleW, Math.ceil((rx2 / wp.width) * _sampleW)))
        const y1 = Math.max(y0 + 1, Math.min(_sampleH, Math.ceil((ry2 / wp.height) * _sampleH)))
        return { x0: x0, y0: y0, x1: x1, y1: y1, key: x0 + "," + y0 + "," + x1 + "," + y1 }
    }

    function _recomputeFromPixels(force) {
        if (!needsWallpaper || !_fullPixels) return
        if (!localSample && globalSample) {
            _lastRegionKey = "full"
            sample = globalSample
            return
        }
        const b = _regionBounds()
        if (!force && b.key === _lastRegionKey) return
        _lastRegionKey = b.key
        const res = AdaptiveColors.analyzeRegion(_fullPixels, _sampleW, _sampleH, b.x0, b.y0, b.x1, b.y1)
        if (res) sample = res
    }

    function _startCapture() {
        if (!needsWallpaper) return
        const wp = _wallpaper
        if (!wp || typeof wp.grabToImage !== "function" || !(wp.width > 1) || !(wp.height > 1))
            return
        const token = ++_captureToken
        try {
            const ok = wp.grabToImage(function(res) {
                if (token !== adapter._captureToken || !adapter.needsWallpaper || !res) return
                adapter._grabResult = res
                probeImg.source = ""
                probeImg.source = res.url
            }, Qt.size(_sampleW, _sampleH))
            if (!ok) _grabResult = null
        } catch (e) {
            _grabResult = null
        }
    }

    onNeedsWallpaperChanged: {
        if (!needsWallpaper) {
            captureDebounce.stop()
            _captureToken++
            _fullPixels = null
            _grabResult = null
            probeImg.source = ""
            sample = null
            globalSample = null
        } else {
            refresh()
        }
    }

    onLocalSampleChanged: {
        _lastRegionKey = ""
        if (_fullPixels) _recomputeFromPixels(true)
        else if (needsWallpaper) captureDebounce.restart()
    }

    on_WallpaperChanged: {
        _fullPixels = null
        globalSample = null
        _lastRegionKey = ""
        if (needsWallpaper) captureDebounce.restart()
    }

    onHostChanged: {
        _lastRegionKey = ""
        if (needsWallpaper) regionTimer.restart()
    }

    Connections {
        target: adapter.host
        ignoreUnknownSignals: true
        function onWidthChanged() { if (adapter.needsWallpaper && adapter.localSample) regionTimer.restart() }
        function onHeightChanged() { if (adapter.needsWallpaper && adapter.localSample) regionTimer.restart() }
        function onXChanged() { if (adapter.needsWallpaper && adapter.localSample) regionTimer.restart() }
        function onYChanged() { if (adapter.needsWallpaper && adapter.localSample) regionTimer.restart() }
    }

    Connections {
        target: adapter.containment
        ignoreUnknownSignals: true
        function onWallpaperGraphicsObjectChanged() {
            if (adapter.needsWallpaper) captureDebounce.restart()
        }
    }

    Connections {
        target: adapter._wallpaper
        ignoreUnknownSignals: true
        function onSourceChanged() { if (adapter.needsWallpaper) captureDebounce.restart() }
        function onWallpaperChanged() { if (adapter.needsWallpaper) captureDebounce.restart() }
        function onCurrentImageChanged() { if (adapter.needsWallpaper) captureDebounce.restart() }
        function onAccentColorChanged() { if (adapter.needsWallpaper) captureDebounce.restart() }
        function onColorChanged() { if (adapter.needsWallpaper) captureDebounce.restart() }
        function onWidthChanged() { if (adapter.needsWallpaper) captureDebounce.restart() }
        function onHeightChanged() { if (adapter.needsWallpaper) captureDebounce.restart() }
    }

    Image {
        id: probeImg
        visible: true
        opacity: 0
        width: adapter._sampleW
        height: adapter._sampleH
        cache: false
        asynchronous: false
        onStatusChanged: {
            if (status === Image.Ready) {
                sampleCanvas.requestPaint()
            } else if (status === Image.Error) {
                adapter._grabResult = null
            }
        }
    }

    Canvas {
        id: sampleCanvas
        visible: true
        opacity: 0
        enabled: false
        width: adapter._sampleW
        height: adapter._sampleH
        renderTarget: Canvas.Image
        onPaint: {
            if (!adapter.needsWallpaper || probeImg.status !== Image.Ready) return
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            ctx.drawImage(probeImg, 0, 0, width, height)
            const imgData = ctx.getImageData(0, 0, width, height)
            if (imgData && imgData.data && imgData.data.length > 0) {
                adapter._fullPixels = new Uint8ClampedArray(imgData.data)
                adapter.globalSample = AdaptiveColors.analyzePixels(adapter._fullPixels, width, height)
                adapter._recomputeFromPixels(true)
            }
            adapter._grabResult = null
            probeImg.source = ""
        }
    }

    Timer {
        id: captureDebounce
        interval: 250
        repeat: false
        onTriggered: adapter._startCapture()
    }

    Timer {
        id: regionTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (adapter._fullPixels) adapter._recomputeFromPixels(false)
            else if (adapter.needsWallpaper) adapter._startCapture()
        }
    }

    // Track widget moves across containment during Edit Mode with zero GPU work when stationary
    Timer {
        id: movePollTimer
        interval: 2500
        repeat: true
        running: adapter.needsWallpaper && adapter.localSample && adapter._wallpaper !== null && adapter._fullPixels !== null
        onTriggered: adapter._recomputeFromPixels(false)
    }

    // Fallback refresh for slideshows / PotD wallpaper transitions that omit standard QML signals
    Timer {
        id: wallpaperPollTimer
        interval: 30000
        repeat: true
        running: adapter.needsWallpaper && adapter._wallpaper !== null
        onTriggered: adapter._startCapture()
    }

    Component.onCompleted: {
        if (needsWallpaper) captureDebounce.restart()
    }
}
