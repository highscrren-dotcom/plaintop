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

TestCase {
    name: "StylesAndComponents"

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
            "org.s1dd1.plaincalendar"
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
            "Styles.js", "Palettes.js", "FontHelper.js"
        ]
        const sharedComponents = [
            "StyleChrome.qml", "StyleBar.qml", "Passthrough.qml", "Sheet.qml",
            "config/ConfigSection.qml", "config/CollapsibleSection.qml",
            "config/StyleGallery.qml", "config/PaletteGallery.qml",
            "config/FontPicker.qml", "config/ConfigMousePage.qml"
        ]
        const widgets = [
            {
                base: "../monitor/package/contents/",
                ui: ["main.qml", "MonitorData.qml", "MonitorView.qml", "SensorRegistry.qml",
                     "ActionMenu.qml", "configGeneral.qml", "configBlocks.qml", "configMouse.qml"]
            },
            {
                base: "../spectrum/package/contents/",
                ui: ["main.qml", "Spectrum.qml", "Ring.qml", "PlayerView.qml",
                     "configGeneral.qml", "configPlayer.qml", "configMouse.qml"]
            },
            {
                base: "../player/package/contents/",
                ui: ["main.qml", "PlayerView.qml", "configGeneral.qml", "configPlayer.qml", "configMouse.qml"]
            },
            {
                base: "../weather/package/contents/",
                ui: ["main.qml", "WeatherView.qml", "configGeneral.qml", "configLocation.qml", "configMouse.qml"]
            },
            {
                base: "../calendar/package/contents/",
                ui: ["main.qml", "CalendarView.qml", "Sticker.qml", "Reminder.qml", "Holidays.qml",
                     "configGeneral.qml", "configNotes.qml", "configHolidays.qml",
                     "configAccounts.qml", "configMouse.qml"]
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
}
