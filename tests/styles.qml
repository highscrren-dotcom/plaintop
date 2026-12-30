// Stand for the 11 unified design styles, 25 palettes, PlayerView formatting,
// and Qt.createComponent() verification across all prepared QML files in all 5 widgets.
//
// How to run: ./install.sh --check-styles, or after --pack:
//   QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/styles.qml

import QtQuick
import QtTest

import "../shared/Styles.js" as Styles
import "../shared/Palettes.js" as Palettes
import "../shared/FontHelper.js" as FontHelper
import "../shared/AdaptiveColors.js" as AdaptiveColors

TestCase {
    id: testRoot
    name: "StylesAndComponents"
    width: 400
    height: 300
    visible: true
    when: windowShown

    function test_01_eleven_styles() {
        compare(Styles.LIST.length, 11, "expected 11 unified styles")
        const expected = [
            "plainext", "glass", "terminal", "cyberhud", "card",
            "paper", "pill", "neon", "minimal", "retro", "sidebar"
        ]
        const seen = ({})
        for (let i = 0; i < Styles.LIST.length; i++) {
            const s = Styles.LIST[i]
            verify(Boolean(s.id), "style has non-empty id")
            verify(!seen[s.id], "duplicate style id: " + s.id)
            seen[s.id] = true
            verify(expected.indexOf(s.id) >= 0, "unexpected style id: " + s.id)
            verify(String(s.name || "").length > 0, "style has name: " + s.id)
            verify(String(s.hint || "").length > 0, "style has hint: " + s.id)
            verify(String(s.barMode || "").length > 0, "style has barMode: " + s.id)
            verify(String(s.todayMode || "").length > 0, "style has todayMode: " + s.id)
        }
        compare(Styles.get("unknown-style").id, "plainext", "unknown style falls back to plainext")
        compare(Styles.indexOf("glass"), 1, "indexOf finds style")
    }

    function test_02_palettes_all_widgets() {
        compare(Palettes.LIST.length, 25, "expected 25 palettes")
        const plugins = [
            "org.s1dd1.plaintop",
            "org.s1dd1.plainspectrum",
            "org.s1dd1.plainplayer",
            "org.s1dd1.plainweather",
            "org.s1dd1.plaincalendar",
            "org.s1dd1.plainprinter"
        ]
        for (let i = 0; i < Palettes.LIST.length; i++) {
            const p = Palettes.LIST[i]
            verify(Boolean(p.id), "palette has id")
            verify(Boolean(p.swatch && p.swatch.paper && p.swatch.fg && p.swatch.accent && p.swatch.value),
                   "swatch incomplete for " + p.id)
            for (let k = 0; k < plugins.length; k++) {
                const c = Palettes.colorsFor(p.id, plugins[k])
                verify(c && String(c.colorPaper || "").length > 0,
                       "colorPaper missing in " + p.id + " for " + plugins[k])
            }
        }
    }

    function test_03_font_helper() {
        compare(FontHelper.resolveFace("__nonexistent_plaintop_font__"), "monospace", "missing font resolves to monospace")
        const fams = FontHelper.monospaceFamilies("", false)
        verify(fams.length >= 1, "monospace list has at least fallback")
    }

    function test_04_player_name_mode() {
        const comp = Qt.createComponent(Qt.resolvedUrl("../player/package/contents/ui/PlayerView.qml"))
        compare(comp.status, Component.Ready, "PlayerView load error: " + comp.errorString())
        const obj = comp.createObject(this)
        verify(obj !== null, "PlayerView instantiates cleanly")
        compare(obj.formatIdentity("Mozilla LibreWolf", 0), "Mozilla LibreWolf", "mode 0 keeps raw identity")
        compare(obj.formatIdentity("Mozilla LibreWolf", 1), "LibreWolf", "mode 1 strips Mozilla prefix")
        compare(obj.formatIdentity("Mozilla Firefox", 1), "Firefox", "mode 1 strips Firefox Mozilla prefix")
        compare(obj.formatIdentity("Spotify", 1), "Spotify", "mode 1 keeps regular player name")
        compare(obj.formatIdentity("Mozilla LibreWolf", 2), "", "mode 2 hides player name")
        compare(obj.formatIdentity("Mozilla LibreWolf", 3), "", "mode 3 hides player name")
        obj.destroy()
    }

    function test_05_all_prepared_qml_compile() {
        const sharedUi = [
            "Styles.js", "Palettes.js", "FontHelper.js", "AdaptiveColors.js"
        ]
        const sharedComponents = [
            "StyleChrome.qml", "StyleBar.qml", "Passthrough.qml", "Sheet.qml",
            "ColorAdapter.qml",
            "config/ConfigSection.qml", "config/CollapsibleSection.qml",
            "config/StyleGallery.qml", "config/PaletteGallery.qml",
            "config/FontPicker.qml", "config/ConfigMousePage.qml",
            "config/SuitePage.qml"
        ]
        const widgets = [
            {
                base: "../monitor/package/contents/",
                ui: ["main.qml", "MonitorData.qml", "MonitorView.qml", "SensorRegistry.qml",
                     "ActionMenu.qml", "configGeneral.qml", "configBlocks.qml", "configMouse.qml",
                     "configSuite.qml"]
            },
            {
                base: "../spectrum/package/contents/",
                ui: ["main.qml", "Spectrum.qml", "Ring.qml", "PlayerView.qml",
                     "configGeneral.qml", "configPlayer.qml", "configMouse.qml", "configSuite.qml"]
            },
            {
                base: "../player/package/contents/",
                ui: ["main.qml", "PlayerView.qml", "configGeneral.qml", "configPlayer.qml",
                     "configMouse.qml", "configSuite.qml"]
            },
            {
                base: "../weather/package/contents/",
                ui: ["main.qml", "WeatherView.qml", "configGeneral.qml", "configLocation.qml",
                     "configMouse.qml", "configSuite.qml"]
            },
            {
                base: "../calendar/package/contents/",
                ui: ["main.qml", "CalendarView.qml", "Sticker.qml", "Reminder.qml", "Holidays.qml",
                     "configGeneral.qml", "configNotes.qml", "configHolidays.qml",
                     "configAccounts.qml", "configMouse.qml", "configSuite.qml"]
            },
            {
                base: "../printer/package/contents/",
                ui: ["main.qml", "PrinterView.qml", "SpeedSheet.qml", "ControlSheet.qml", "configGeneral.qml",
                     "configPrinter.qml", "configMouse.qml", "configSuite.qml"]
            }
        ]
        for (let i = 0; i < widgets.length; i++) {
            const w = widgets[i]
            const cfgComp = Qt.createComponent(Qt.resolvedUrl(w.base + "config/config.qml"))
            compare(cfgComp.status, Component.Ready, w.base + "config/config.qml: " + cfgComp.errorString())

            const files = w.ui.concat(sharedComponents)
            for (let j = 0; j < files.length; j++) {
                const url = Qt.resolvedUrl(w.base + "ui/" + files[j])
                const comp = Qt.createComponent(url)
                compare(comp.status, Component.Ready, url + ": " + comp.errorString())
            }
        }
    }

    function test_06_spectrum_growth_directions() {
        const comp = Qt.createComponent(Qt.resolvedUrl("../spectrum/package/contents/ui/Ring.qml"))
        compare(comp.status, Component.Ready, "Ring load error: " + comp.errorString())
        const ring = comp.createObject(this, {
            layoutMode: 1,
            bars: 2,
            element: 1,
            minLength: 0,
            maxLength: 100,
            thickness: 4,
            blockSize: 8,
            blockGap: 2,
            smoothMs: 0,
            hideWhenQuiet: false
        })
        verify(ring !== null, "Ring instantiates")
        ring.width = Qt.binding(() => ring.implicitWidth)
        ring.height = Qt.binding(() => ring.implicitHeight)
        wait(50)

        let pivot = null
        for (let i = 0; i < ring.children.length; i++) {
            const c = ring.children[i]
            if (c && c.level !== undefined) {
                pivot = c
                break
            }
        }
        verify(pivot !== null, "found tick pivot")

        function findLoader() {
            for (let i = 0; i < pivot.children.length; i++) {
                const c = pivot.children[i]
                if (c && c.item !== undefined)
                    return c
            }
            return null
        }

        const loader = findLoader()
        verify(loader !== null && loader.item !== null, "found stack loader")
        pivot.level = 0.3

        function litYPositions(stack) {
            const out = []
            for (let i = 0; i < stack.children.length; i++) {
                const b = stack.children[i]
                if (b && b.color !== undefined && b.opacity > 0.5)
                    out.push(pivot.y + stack.y + b.y)
            }
            return out.sort((a, b) => a - b)
        }

        // growth = 0 (up): 3 lit blocks in lower half, touching bottom edge.
        ring.growth = 0
        wait(20)
        let stack = loader.item
        let ys = litYPositions(stack)
        compare(ys.length, 3, "up: 3 lit blocks")
        verify(ys[0] >= ring.height / 2, "up: blocks in lower half, ys=" + JSON.stringify(ys))
        verify(ys[2] + ring.blockSize >= ring.height - ring.thickness - 2, "up: lowest block near bottom, ys=" + JSON.stringify(ys))

        // growth = 1 (down): 3 lit blocks in upper half, touching top edge.
        ring.growth = 1
        wait(20)
        ys = litYPositions(stack)
        compare(ys.length, 3, "down: 3 lit blocks")
        verify(ys[2] + ring.blockSize <= ring.height / 2, "down: blocks in upper half, ys=" + JSON.stringify(ys))
        verify(ys[0] <= ring.thickness + 2, "down: topmost block near top, ys=" + JSON.stringify(ys))

        // growth = 2 (both ways): pivot centered, 3 lit blocks centered vertically, outer extremes unlit.
        ring.growth = 2
        wait(20)
        compare(pivot.y, ring.height / 2, "both ways: pivot vertically centered")
        ys = litYPositions(stack)
        compare(ys.length, 3, "both ways: 3 lit blocks")
        verify(ys[0] >= 0 && ys[2] + ring.blockSize <= ring.height, "both ways: inside bounds, ys=" + JSON.stringify(ys))
        const mid = (ys[0] + ys[2] + ring.blockSize) / 2
        verify(Math.abs(mid - ring.height / 2) <= 10, "both ways: lit blocks centered around height/2, mid=" + mid)

        // Solid bar (element = 0) with both ways in Line layout.
        ring.element = 0
        pivot.level = 0.5
        wait(20)
        const bar = loader.item
        verify(bar !== null, "bar loaded")
        const barTop = pivot.y + bar.y
        const barBottom = barTop + bar.height
        verify(barTop >= 0 && barBottom <= ring.height, "bar inside bounds: " + barTop + ".." + barBottom)
        verify(Math.abs((barTop + barBottom) / 2 - ring.height / 2) <= 1, "bar centered vertically")

        // Ring layout (layoutMode = 0) with inward (growth = 1) segmented blocks.
        ring.layoutMode = 0
        ring.radius = 100
        ring.element = 1
        ring.growth = 1
        pivot.level = 0.3
        wait(20)
        stack = loader.item
        const ringYs = []
        for (let i = 0; i < stack.children.length; i++) {
            const b = stack.children[i]
            if (b && b.color !== undefined && b.opacity > 0.5)
                ringYs.push(stack.y + b.y)
        }
        ringYs.sort((a, b) => a - b)
        compare(ringYs.length, 3, "ring inward: 3 lit blocks")
        compare(ringYs[0], -100, "ring inward: first block sits on the ring (-radius)")
        verify(ringYs[2] > ringYs[0] && ringYs[2] < 0, "ring inward: blocks climb inward toward 0: " + JSON.stringify(ringYs))

        ring.destroy()
    }

    function _solidBuffer(r, g, b, w, h) {
        const data = new Uint8ClampedArray(w * h * 4)
        for (let i = 0; i < data.length; i += 4) {
            data[i] = r; data[i + 1] = g; data[i + 2] = b; data[i + 3] = 255
        }
        return data
    }

    function test_07_adaptive_colors_and_monitor_content_height() {
        const stock = {
            fg: "#C8CCD4", accent: "#E05561", dim: "#6B7280",
            value: "#8FB6E0", paper: "#141820", today: "#8FB6E0",
            note: "#8FB6E0", holiday: "#C8A35A", spectrumLow: "#C8CCD4", spectrumHigh: ""
        }

        // 1. Static mode keeps input palette and empty spectrumHigh untouched.
        const stRes = AdaptiveColors.resolve({ mode: "static", base: stock })
        compare(stRes.fg, "#C8CCD4", "static preserves fg")
        compare(stRes.paper, "#141820", "static preserves paper")
        compare(stRes.spectrumHigh, "", "static preserves empty spectrumHigh")

        // 2. Neutral snowy wallpaper sample triggers crisp light-surface / dark-ink polarity.
        const snowSample = AdaptiveColors.analyzePixels(_solidBuffer(245, 247, 250, 16, 16), 16, 16)
        verify(snowSample.isBright, "snowy sample detected as bright")
        verify(snowSample.isAchromatic, "snowy near-white detected as achromatic")
        const wpLight = AdaptiveColors.resolve({
            mode: "wallpaper", base: stock, sample: snowSample,
            styleSpec: Styles.get("card"), paperOpacity: 94
        })
        verify(AdaptiveColors.relLum(AdaptiveColors.parseHex(wpLight.fg)) < 0.15, "bright bg selects dark fg ink: " + wpLight.fg)
        verify(AdaptiveColors.relLum(AdaptiveColors.parseHex(wpLight.paper)) > 0.70, "bright bg selects light card paper: " + wpLight.paper)
        verify(AdaptiveColors.contrastRatio(AdaptiveColors.parseHex(wpLight.fg), AdaptiveColors.parseHex(wpLight.paper)) >= 5.0, "wallpaper light card meets >= 5.0 contrast")

        // 3. Adaptive mode respects opaque card surface vs transparent background.
        const adaptPlainOnSnow = AdaptiveColors.resolve({
            mode: "adaptive", base: stock, sample: snowSample,
            styleSpec: Styles.get("plainext"), paperOpacity: 94
        })
        verify(AdaptiveColors.relLum(AdaptiveColors.parseHex(adaptPlainOnSnow.fg)) < 0.25, "transparent style on snow adapts light fg to dark")
        const adaptCardOnSnow = AdaptiveColors.resolve({
            mode: "adaptive", base: stock, sample: snowSample,
            styleSpec: Styles.get("card"), paperOpacity: 94
        })
        compare(adaptCardOnSnow.fg, "#C8CCD4", "opaque dark card shields fg from flipping dark over bright wallpaper")

        // 4. Deep cobalt wallpaper sample triggers dark-tinted card + split-comp accent.
        const blueSample = AdaptiveColors.analyzePixels(_solidBuffer(11, 79, 140, 16, 16), 16, 16)
        verify(!blueSample.isBright, "cobalt sample detected as dark")
        verify(!blueSample.isAchromatic, "cobalt sample detected as chromatic")
        const wpDark = AdaptiveColors.resolve({
            mode: "wallpaper", base: stock, sample: blueSample,
            styleSpec: Styles.get("glass"), paperOpacity: 50
        })
        verify(AdaptiveColors.relLum(AdaptiveColors.parseHex(wpDark.fg)) > 0.55, "dark bg selects light fg ink: " + wpDark.fg)
        verify(wpDark.accent !== wpDark.value, "wallpaper accent and value stay distinct")

        // 5. System Accent mode builds distinct analogous/triadic roles.
        const accRes = AdaptiveColors.resolve({
            mode: "accent", base: stock, sample: blueSample,
            styleSpec: Styles.get("card"), paperOpacity: 94, themeAccent: "#E67E22"
        })
        verify(accRes.accent !== accRes.value && accRes.value !== accRes.holiday, "accent mode produces multi-hue palette")
        verify(AdaptiveColors.contrastRatio(AdaptiveColors.parseHex(accRes.fg), AdaptiveColors.parseHex(accRes.paper)) >= 5.0, "accent mode guarantees fg contrast")

        // 6. Live ColorAdapter local region sampling over split bright/dark wallpaperOverride.
        const hostBox = Qt.createQmlObject('import QtQuick; Item { width: 200; height: 100 }', testRoot)
        const wp = Qt.createQmlObject('import QtQuick; Rectangle { width: 200; height: 100; Rectangle { x: 0; y: 0; width: 100; height: 100; color: "#F5F7FA" } Rectangle { x: 100; y: 0; width: 100; height: 100; color: "#0B4F8C" } }', hostBox)
        const hL = Qt.createQmlObject('import QtQuick; Item { x: 10; y: 10; width: 70; height: 70 }', hostBox)
        const hR = Qt.createQmlObject('import QtQuick; Item { x: 120; y: 10; width: 70; height: 70 }', hostBox)
        const caComp = Qt.createComponent(Qt.resolvedUrl("../shared/ColorAdapter.qml"))
        compare(caComp.status, Component.Ready, caComp.errorString())
        const caL = caComp.createObject(hostBox, { host: hL, wallpaperOverride: wp, mode: "wallpaper", localSample: true })
        const caR = caComp.createObject(hostBox, { host: hR, wallpaperOverride: wp, mode: "wallpaper", localSample: true })
        waitForRendering(wp)
        tryVerify(function() { return caL.sample !== null && caR.sample !== null }, 3000, "ColorAdapter samples both split regions")
        verify(caL.globalSample !== null && caR.globalSample !== null, "ColorAdapter populates globalSample for suite cohesion")
        verify(caL.sample.isBright && !caR.sample.isBright, "local sampling distinguishes left bright vs right dark wallpaper half")
        verify(AdaptiveColors.relLum(AdaptiveColors.parseHex(caL.fg)) < 0.2 && AdaptiveColors.relLum(AdaptiveColors.parseHex(caR.fg)) > 0.55, "local ColorAdapter picks opposite ink polarities on same wallpaper")
        hostBox.destroy()

        // 7. MonitorView.contentHeight grows beyond widgetHeight for multi-disk lists (Issue #2 overflow).
        const mvComp = Qt.createComponent(Qt.resolvedUrl("../monitor/package/contents/ui/MonitorView.qml"))
        compare(mvComp.status, Component.Ready, mvComp.errorString())
        function makeLines(n) {
            const arr = []
            for (let i = 0; i < n; i++) arr.push({ parts: [{ text: "DSK /mnt/d" + i + "  42%", role: "fg" }] })
            return arr
        }
        const mvFew = mvComp.createObject(testRoot, {
            width: 320, height: 100, innerPadTop: 12,
            lines: makeLines(2), lines2: []
        })
        const mvMany = mvComp.createObject(testRoot, {
            width: 320, height: 100, innerPadTop: 12,
            lines: makeLines(20), lines2: []
        })
        waitForRendering(mvMany)
        tryVerify(function() {
            return mvMany.contentHeight > mvFew.contentHeight + mvMany.lineHeight * 15
        }, 2000, "MonitorView.contentHeight reflects extra lines (" + mvFew.contentHeight + " vs " + mvMany.contentHeight + ")")
        mvFew.destroy()
        mvMany.destroy()
    }

    function test_08_suite_page_catalog_and_commands() {
        const comp = Qt.createComponent(Qt.resolvedUrl("../monitor/package/contents/ui/config/SuitePage.qml"))
        compare(comp.status, Component.Ready, "SuitePage load error: " + comp.errorString())
        const page = comp.createObject(testRoot, {
            currentPluginId: "org.s1dd1.plaintop",
            autoDetect: false
        })
        verify(page !== null, "SuitePage instantiates cleanly")
        compare(page.suiteWidgets.length, 6, "suite lists all 6 widgets")
        const seen = ({})
        for (let i = 0; i < page.suiteWidgets.length; i++) {
            const w = page.suiteWidgets[i]
            verify(/^org\.s1dd1\.plain[a-z]+$/.test(w.id), "valid plugin id: " + w.id)
            verify(!seen[w.id], "unique plugin id: " + w.id)
            seen[w.id] = true
            verify(/^\d+$/.test(w.storeId), "numeric storeId for " + w.id + ": " + w.storeId)
            const cmd = page.buildOpenCommand(w.storeId)
            verify(cmd.indexOf("kns://plasmoids.knsrc/api.kde-look.org/" + w.storeId) >= 0,
                   "open command targets kns:// URI for " + w.id)
        }
        compare(page.buildOpenCommand("abc;rm -rf /"), "", "rejects non-numeric storeId")
        compare(page.buildOpenCommand(""), "", "rejects empty storeId")
        verify(page.buildBrowseAllCommand().indexOf("knewstuff-dialog6 plasmoids.knsrc") >= 0,
               "browse-all command targets plasmoids.knsrc")

        const parsed = page.parseInstalledList(
            "Listing KPackageType::Plasma/Applet\norg.kde.plasma.clock\n  org.s1dd1.plainweather  \norg.s1dd1.plainprinter\n"
        )
        compare(parsed["org.s1dd1.plaintop"], true, "current plugin always marked installed")
        compare(parsed["org.s1dd1.plainweather"], true, "weather parsed with trimming")
        compare(parsed["org.s1dd1.plainprinter"], true, "printer parsed")
        compare(Boolean(parsed["org.s1dd1.plaincalendar"]), false, "uninstalled widget stays false")
        compare(Boolean(parsed["org.kde.plasma.clock"]), false, "foreign widgets ignored")
        page.destroy()
    }
}
