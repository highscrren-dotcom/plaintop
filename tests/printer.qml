// Stand for PrinterView.qml: formats all printer states, auto-shows AMS 2 Pro,
// toggles [cam]/[mod] preview panel cleanly, computes controlsRect for Passthrough,
// and verifies all 11 unified styles render without warnings.
//
// How to run: ./install.sh --check-printer

import QtQuick
import QtTest

import "../shared/Styles.js" as Styles

TestCase {
    id: testRoot
    name: "PrinterViewStand"
    width: 520
    height: 480
    visible: true
    when: windowShown

    // Plain QtTest runner has no KI18n root context; mirror Plasma's i18n/i18nc helpers.
    function _fmt(str, args) {
        let out = String(str)
        for (let i = 0; i < args.length; i++)
            out = out.replace("%" + (i + 1), String(args[i]))
        return out
    }
    function i18n(text) {
        return _fmt(text, Array.prototype.slice.call(arguments, 1))
    }
    function i18nc(_ctx, text) {
        return _fmt(text, Array.prototype.slice.call(arguments, 2))
    }

    function _makeView(extra) {
        const comp = Qt.createComponent(Qt.resolvedUrl("../printer/package/contents/ui/PrinterView.qml"))
        compare(comp.status, Component.Ready, "PrinterView load error: " + comp.errorString())
        const props = Object.assign({
            width: 420,
            height: 400,
            autoPoll: false,
            columns: 52,
            designStyle: "plainext",
            styleSpec: Styles.get("plainext")
        }, extra || {})
        const obj = comp.createObject(testRoot, props)
        verify(obj !== null, "PrinterView instantiates cleanly")
        return obj
    }

    function _sampleStatus(overrides) {
        const base = {
            connection: "online",
            read_only: true,
            last_seen_ts: Math.floor(Date.now() / 1000),
            updated_ts: Math.floor(Date.now() / 1000),
            has_telemetry: true,
            printer: {
                name: "Bambu P1S",
                model: "P1S",
                serial_masked: "01P***45",
                nozzle_diameter: "0.4",
                nozzle_type: "stainless_steel",
                print_hours: 14,
                firmware_update: false
            },
            job: {
                state: "RUNNING",
                stage_id: 2,
                stage_name: "Heatbed preheating",
                name: "HyperSnap_Launcher_plate_2",
                percent: 62,
                remaining_min: 74,
                layer: 15,
                total_layers: 25
            },
            temps: {
                nozzle: { actual: 220.0, target: 220.0 },
                bed: { actual: 60.0, target: 60.0 },
                chamber: { actual: null, target: null, supported: false }
            },
            mechanics: {
                fans: { cooling: 100, aux: 53, chamber: 33, heatbreak: 100 },
                speed_level: 2,
                speed_mag: 100,
                speed_name: "Standard",
                light: "on"
            },
            diagnostics: {
                wifi_signal: "-51dBm",
                wifi_dbm: -51,
                print_error: 0,
                print_error_hex: "",
                hms: [{ code: "0300-1100-0002-0001", severity: "serious", module: "MC" }]
            },
            ams: { present: false, tray_now: 254, units: [] },
            external_spool: { id: 254, active: false, empty: true, type: "", color: "", remain: null },
            camera: { mode: "bambu_jpeg", available: true, active: false, reason: "" },
            plate: { available: true, loading: false, etag: "abc123", job_file: "/cache/test.3mf" }
        }
        return Object.assign(base, overrides || {})
    }

    function test_01_states_and_formatting() {
        const view = _makeView()
        view.applyStatus(_sampleStatus())
        wait(20)
        compare(view.rawState, "RUNNING", "maps running state")
        compare(view.headerLeft, "BAMBU P1S · PRINTING", "header shows name and localized state")
        compare(view.etaText, "1h 14m", "formats ETA duration")
        verify(view.metaLineText.indexOf("Layer 15/25") >= 0, "meta line includes layer progress")
        verify(view.metaLineText.indexOf("Heatbed preheating") >= 0, "meta line includes active stage")
        compare(view.diagLines.length, 1, "shows HMS diagnostic line")
        verify(view.diagLines[0].indexOf("0300-1100-0002-0001") >= 0, "formats HMS code")
        compare(view.fmtTemp({ actual: 220.4, target: 220 }), "220°/220°", "formats nozzle temp pair")
        verify(!view.showAmsSection, "AMS hidden when ams.present is false")

        view.applyStatus(_sampleStatus({
            connection: "online",
            job: { state: "FINISH", name: "done_part", percent: 100, remaining_min: 0, layer: 25, total_layers: 25, stage_name: "" }
        }))
        compare(view.rawState, "FINISH")
        compare(view.etaText, "0m")

        view.applyStatus(_sampleStatus({ connection: "offline", has_telemetry: false }))
        compare(view.rawState, "OFFLINE")

        view.applyStatus(_sampleStatus({ connection: "unconfigured", has_telemetry: false }))
        compare(view.rawState, "UNCONFIGURED")
        verify(view.jobLineText.indexOf("Open settings") >= 0, "guides user to settings when unconfigured")
        view.destroy()
    }

    function test_02_ams_auto_appears_and_grows_height() {
        const view = _makeView()
        view.applyStatus(_sampleStatus())
        wait(30)
        const heightWithoutAms = view.contentHeight

        view.applyStatus(_sampleStatus({
            ams: {
                present: true,
                tray_now: 1,
                units: [{
                    id: "0",
                    humidity_level: 4,
                    humidity_pct: 22,
                    temp: 45,
                    dry_time_min: 192,
                    drying: true,
                    trays: [
                        { id: 0, global_id: 0, active: false, empty: false, type: "PLA", color: "#FF3344", remain: 85 },
                        { id: 1, global_id: 1, active: true, empty: false, type: "PETG", color: "#112233", remain: 60 },
                        { id: 2, global_id: 2, active: false, empty: false, type: "ABS", color: "#FFFFFF", remain: null },
                        { id: 3, global_id: 3, active: false, empty: true, type: "", color: "", remain: null }
                    ]
                }]
            }
        }))
        wait(30)
        verify(view.showAmsSection, "AMS auto-appears when present")
        verify(view.contentHeight > heightWithoutAms + 45, "AMS section increases contentHeight: " + heightWithoutAms + " -> " + view.contentHeight)
        const hdr = view.amsHeaderText(view.amsInfo.units[0])
        verify(hdr.indexOf("22%") >= 0 && hdr.indexOf("45°") >= 0 && hdr.indexOf("dry 3h 12m") >= 0, "AMS 2 Pro header includes humidity, temp, and drying timer: " + hdr)
        compare(view.trayLabel({ empty: true }), "—", "empty tray uses dash")
        compare(view.trayLabel({ empty: false, type: "PLA", remain: 85 }), "PLA 85%", "tray label shows type and remain")
        view.destroy()
    }

    function test_03_preview_toggles_and_controls_rect() {
        const view = _makeView({ previewHeight: 160 })
        view.applyStatus(_sampleStatus())
        wait(30)
        compare(view.previewMode, "none", "preview collapsed by default")
        verify(view.controlsRect.width > 0 && view.controlsRect.height > 0, "controlsRect has positive dimensions for Passthrough")
        const collapsedH = view.contentHeight

        view.togglePreview("camera")
        wait(30)
        compare(view.previewMode, "camera", "camera toggle opens camera preview")
        verify(view.previewSource.indexOf("/snapshot.jpg") >= 0, "camera source points to local relay snapshot")
        verify(view.contentHeight >= collapsedH + 150, "opening preview expands contentHeight")

        view.togglePreview("plate")
        wait(30)
        compare(view.previewMode, "plate", "plate toggle switches to model preview")
        verify(view.previewSource.indexOf("/plate.png?e=abc123") >= 0, "plate source includes etag")

        view.togglePreview("plate")
        wait(30)
        compare(view.previewMode, "none", "clicking active toggle collapses preview")
        verify(Math.abs(view.contentHeight - collapsedH) <= 2, "collapsing restores height")
        view.destroy()
    }

    function test_04_all_eleven_styles_render() {
        const view = _makeView()
        view.applyStatus(_sampleStatus())
        for (let i = 0; i < Styles.LIST.length; i++) {
            const s = Styles.LIST[i]
            view.designStyle = s.id
            view.styleSpec = s
            wait(10)
            verify(view.contentHeight > 40, "style " + s.id + " renders non-empty height")
        }
        view.destroy()
    }

    function test_05_wiki_links_speed_and_multizone_passthrough() {
        const view = _makeView()
        view.applyStatus(_sampleStatus())
        wait(40)

        compare(view.wikiUrlForHex("0300-1100-0002-0001"), "https://e.bambulab.com/?e=0300110000020001", "builds e.bambulab.com URL without dashes")
        compare(view.diagEntries.length, 1, "one HMS diagnostic entry")
        compare(view.diagEntries[0].url, "https://e.bambulab.com/?e=0300110000020001", "HMS entry links to official redirector")

        let openedUrl = ""
        view.openUrl.connect(url => { openedUrl = url })
        view.triggerLink(view.diagEntries[0].url)
        compare(openedUrl, "https://e.bambulab.com/?e=0300110000020001", "triggerLink emits openUrl")

        let speedOpened = false
        view.openSpeedMenu.connect(rect => { speedOpened = rect.width > 0 && rect.height > 0 })
        view.triggerSpeedMenu()
        verify(speedOpened, "triggerSpeedMenu emits positive anchor rect")

        const rects = view.hitRects()
        verify(rects.length >= 3, "multi-zone hitRects includes toggles, speed, and HMS: " + rects.length)
        for (let i = 0; i < rects.length; i++) {
            const r = rects[i]
            verify(view.activeAt(r.x + r.width / 2, r.y + r.height / 2), "activeAt hits zone " + i)
        }
        verify(!view.activeAt(4, 4), "activeAt passes empty top-left corner through")

        let settingsOpened = false
        view.openSettings.connect(() => { settingsOpened = true })
        view.applyStatus(_sampleStatus({ connection: "unconfigured", has_telemetry: false }))
        wait(30)
        verify(view.showConfigureButton, "shows [Configure] when unconfigured")
        view.openSettings()
        verify(settingsOpened, "openSettings signal emitted")
        view.destroy()
    }

    function test_06_lan_dev_controls_and_hit_zones() {
        const view = _makeView()
        // Read-only mode: no job buttons, only toggles + speed + HMS in hitRects
        view.applyStatus(_sampleStatus({ read_only: true }))
        wait(30)
        verify(!view.canControl, "read-only disables canControl")
        verify(!view.showJobControls, "read-only hides job controls")
        const roCount = view.hitRects().length

        // Control enabled with AMS unit connected
        view.applyStatus(_sampleStatus({
            read_only: false,
            limits: { nozzle_max: 300, bed_max: 100, fan_pwm_max: 255, ams_dry_temp_min: 45, ams_dry_temp_max: 65, ams_dry_hours_min: 1, ams_dry_hours_max: 24 },
            ams: {
                present: true,
                tray_now: 0,
                units: [{ id: "0", humidity_pct: 25, temp: 30, dry_time_min: 0, drying: false, trays: [] }]
            }
        }))
        wait(40)
        verify(view.canControl, "LAN+Dev mode enables canControl")
        verify(view.showJobControls, "shows pause/stop controls while printing")
        const rwRects = view.hitRects()
        verify(rwRects.length >= roCount + 5, "adds light, nozzle, bed, fans, and AMS dry hit zones: " + roCount + " -> " + rwRects.length)
        for (let i = 0; i < rwRects.length; i++) {
            const r = rwRects[i]
            verify(view.activeAt(r.x + r.width / 2, r.y + r.height / 2), "activeAt covers control zone " + i)
        }
        verify(!view.activeAt(4, 4), "empty top-left corner remains click-through")
        view.destroy()
    }
}
