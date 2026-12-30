import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore

import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.plasma.plasma5support as P5Support

import "config" as SharedCfg

KCM.SimpleKCM {
    id: page

    property alias cfg_relayPort: portField.value
    property alias cfg_pollInterval: pollField.value
    property alias cfg_cameraRefreshSec: camRefreshField.value
    property alias cfg_previewHeight: previewHeightField.value
    property alias cfg_previewDefaultOpen: previewOpenBox.checked
    property alias cfg_showTemps: tempsBox.checked
    property alias cfg_showFans: fansBox.checked
    property alias cfg_showDiagnostics: diagBox.checked
    property alias cfg_showAms: amsBox.checked
    property alias cfg_showExternalSpool: extSpoolBox.checked
    property alias cfg_showCameraButton: camBtnBox.checked
    property alias cfg_showPlateButton: plateBtnBox.checked

    readonly property string setupScript: Qt.resolvedUrl("../code/setup.py").toString().replace("file://", "")

    property bool setupBusy: false
    property string setupState: ""
    property int setupType: Kirigami.MessageType.Information
    property string savedSerialMasked: ""
    property bool savedHasSerial: false
    property bool savedHasCode: false
    property bool ffmpegInstalled: true
    property var discovered: []

    property string testState: ""
    property int testType: Kirigami.MessageType.Information

    // Secrets never enter Plasmoid.configuration or CLI args; they travel via
    // hex-encoded inbox.ini inside ~/.config/plainprinter/ (mode 0700), which
    // setup.py deletes immediately after writing relay.env (mode 0600).
    Settings {
        id: inbox
        location: StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/plainprinter/inbox.ini"
    }

    function hex(text) {
        const bytes = unescape(encodeURIComponent(String(text || "")))
        let out = ""
        for (let i = 0; i < bytes.length; i++)
            out += ("0" + bytes.charCodeAt(i).toString(16)).slice(-2)
        return out
    }

    function detectModelHint(serial) {
        const s = String(serial || "").trim().toUpperCase()
        const p = s.slice(0, 3)
        switch (p) {
        case "00M": return { model: "X1C", rtsps: true }
        case "00W": return { model: "X1", rtsps: true }
        case "03W": return { model: "X1E", rtsps: true }
        case "01S": return { model: "P1P", rtsps: false }
        case "01P": return { model: "P1S", rtsps: false }
        case "030": return { model: "A1 mini", rtsps: false }
        case "039": return { model: "A1", rtsps: false }
        case "094": return { model: "H2D", rtsps: true }
        default: return { model: "", rtsps: false }
        }
    }

    readonly property var liveModelHint: detectModelHint(serialField.text.length > 0 ? serialField.text : savedSerialMasked)

    P5Support.DataSource {
        id: runner
        engine: "executable"
        interval: 0
        property var pending: ({})
        function run(args, cb) {
            const cmd = "python3 '" + page.setupScript.replace(/'/g, "'\\''") + "' " + args
            const key = cmd + " # " + Date.now() + "." + Math.floor(Math.random() * 1e6)
            pending[key] = cb
            connectSource(key)
        }
        onNewData: function(source, data) {
            disconnectSource(source)
            const cb = pending[source]
            delete pending[source]
            if (cb)
                cb(String(data.stdout || ""), String(data.stderr || ""))
        }
    }

    function loadSetupStatus() {
        runner.run("status", function(out, err) {
            try {
                const info = JSON.parse(out)
                if (info && info.ok) {
                    hostField.text = String(info.host || "192.168.1.53")
                    nameField.text = String(info.name || "")
                    allowControlBox.checked = Boolean(info.allow_control)
                    savedHasSerial = Boolean(info.has_serial)
                    savedSerialMasked = String(info.serial_masked || "")
                    savedHasCode = Boolean(info.has_access_code)
                    ffmpegInstalled = info.ffmpeg_installed !== false
                    if (Number(info.relay_port || 0) >= 1024)
                        portField.value = Number(info.relay_port)
                    if (info.service_active) {
                        setupType = info.connection === "online" ? Kirigami.MessageType.Positive : Kirigami.MessageType.Information
                        setupState = i18n("Relay running (%1 · %2)", String(info.model || "Bambu Lab"), String(info.connection || "connecting"))
                    }
                    return
                }
            } catch (_e) {
                // fall through
            }
            if (err && err.trim().length > 0) {
                setupType = Kirigami.MessageType.Warning
                setupState = err.trim()
            }
        })
    }

    function discoverPrinters() {
        setupBusy = true
        discovered = []
        setupType = Kirigami.MessageType.Information
        setupState = i18n("Scanning local network (SSDP)…")
        runner.run("discover --timeout 3.5", function(out) {
            setupBusy = false
            try {
                const info = JSON.parse(out)
                const list = (info && info.printers && info.printers.length) ? info.printers : []
                discovered = list
                if (list.length > 0) {
                    setupType = Kirigami.MessageType.Positive
                    setupState = i18n("Found printers on LAN: %1", list.length)
                } else {
                    setupType = Kirigami.MessageType.Information
                    setupState = i18n("No printers replied to SSDP — enter IP manually from printer screen")
                }
                return
            } catch (_e) {
                // fall through
            }
            setupType = Kirigami.MessageType.Warning
            setupState = i18n("LAN scan failed — enter IP manually")
        })
    }

    function saveAndStartRelay() {
        setupBusy = true
        setupType = Kirigami.MessageType.Information
        setupState = i18n("Saving credentials and starting relay…")
        runner.run("prepare-inbox", function(prepOut) {
            try {
                const prep = JSON.parse(prepOut)
                if (!prep || !prep.ok) {
                    setupBusy = false
                    setupType = Kirigami.MessageType.Error
                    setupState = i18n("Failed to prepare secure inbox")
                    return
                }
            } catch (_e) {
                setupBusy = false
                setupType = Kirigami.MessageType.Error
                setupState = i18n("Setup helper did not answer")
                return
            }
            inbox.setValue("setup/host", hex(hostField.text.trim()))
            inbox.setValue("setup/serial", hex(serialField.text.trim()))
            inbox.setValue("setup/access_code", hex(codeField.text.trim()))
            inbox.setValue("setup/name", hex(nameField.text.trim()))
            inbox.setValue("setup/relay_port", hex(String(portField.value)))
            inbox.setValue("setup/allow_control", hex(allowControlBox.checked ? "1" : "0"))
            inbox.sync()
            runner.run("apply", function(applyOut) {
                setupBusy = false
                try {
                    const res = JSON.parse(applyOut)
                    if (res && res.ok) {
                        serialField.text = ""
                        codeField.text = ""
                        savedHasSerial = true
                        savedSerialMasked = String(res.serial_masked || "")
                        savedHasCode = true
                        ffmpegInstalled = !res.ffmpeg_needed
                        setupType = res.connection === "online" ? Kirigami.MessageType.Positive : Kirigami.MessageType.Information
                        setupState = i18n("Saved · %1 · %2", String(res.model || "Bambu Lab"), String(res.connection || "connecting"))
                        return
                    }
                    setupType = Kirigami.MessageType.Error
                    setupState = String((res && res.error) || i18n("Failed to apply configuration"))
                    return
                } catch (_e) {
                    // fall through
                }
                setupType = Kirigami.MessageType.Error
                setupState = i18n("Failed to apply configuration")
            })
        })
    }

    function testRelay() {
        page.testState = i18n("Checking relay…")
        page.testType = Kirigami.MessageType.Information
        const xhr = new XMLHttpRequest()
        xhr.open("GET", "http://127.0.0.1:" + portField.value + "/health")
        xhr.timeout = 2500
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            if (xhr.status === 200) {
                try {
                    const info = JSON.parse(xhr.responseText)
                    page.testType = Kirigami.MessageType.Positive
                    page.testState = i18n("Relay OK (%1 · %2)", String(info.model || "Bambu Lab"), String(info.connection || "unknown"))
                    return
                } catch (_err) {
                    // Fall through to error message
                }
            }
            page.testType = Kirigami.MessageType.Error
            page.testState = i18n("Relay did not answer on 127.0.0.1:%1", portField.value)
        }
        xhr.onerror = function() {
            page.testType = Kirigami.MessageType.Error
            page.testState = i18n("Relay did not answer on 127.0.0.1:%1", portField.value)
        }
        xhr.ontimeout = xhr.onerror
        xhr.send()
    }

    Component.onCompleted: loadSetupStatus()

    ColumnLayout {
        anchors {
            left: parent.left
            right: parent.right
        }
        spacing: Kirigami.Units.largeSpacing

        SharedCfg.ConfigSection {
            title: i18nc("settings section", "Printer Connection")

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18n("IP / host:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                TextField {
                    id: hostField
                    Layout.fillWidth: true
                    placeholderText: "192.168.1.53"
                }

                Label { text: i18n("Serial number (SN):"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                TextField {
                    id: serialField
                    Layout.fillWidth: true
                    placeholderText: page.savedHasSerial ? i18n("%1 (saved — leave blank to keep)", page.savedSerialMasked) : "01P00A000000000"
                }

                Label { text: i18n("LAN Access Code:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                TextField {
                    id: codeField
                    Layout.fillWidth: true
                    echoMode: TextInput.Password
                    placeholderText: page.savedHasCode ? i18n("Saved — leave blank to keep") : "8 characters"
                }

                Label { text: i18n("Display name (optional):"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                TextField {
                    id: nameField
                    Layout.fillWidth: true
                    placeholderText: i18n("Auto from model")
                }
            }

            Label {
                Layout.fillWidth: true
                visible: page.liveModelHint.model.length > 0
                wrapMode: Text.WordWrap
                opacity: 0.8
                text: page.liveModelHint.rtsps ? i18n("Detected model: %1 (camera via RTSPS :322)", page.liveModelHint.model) : i18n("Detected model: %1 (camera via TLS :6000)", page.liveModelHint.model)
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: page.liveModelHint.rtsps && !page.ffmpegInstalled
                type: Kirigami.MessageType.Warning
                text: i18n("RTSPS camera on X1/H2D requires ffmpeg to be installed.")
            }

            CheckBox {
                id: allowControlBox
                text: i18n("Allow printer control (pause/stop, light, speed, temps, fans, AMS dry — LAN + Dev Mode only)")
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Button {
                    text: i18n("Find on LAN")
                    icon.name: "network-wired"
                    enabled: !page.setupBusy
                    onClicked: page.discoverPrinters()
                }
                Button {
                    text: i18n("Save & start relay")
                    icon.name: "document-save"
                    enabled: !page.setupBusy
                    onClicked: page.saveAndStartRelay()
                }
            }

            Flow {
                Layout.fillWidth: true
                visible: page.discovered && page.discovered.length > 0
                spacing: Kirigami.Units.smallSpacing

                Repeater {
                    model: page.discovered ? page.discovered.length : 0
                    Button {
                        required property int index
                        readonly property var item: page.discovered[index]
                        text: String(item.name || item.model) + " (" + String(item.host) + ")"
                        onClicked: {
                            hostField.text = String(item.host || "")
                            if (item.serial)
                                serialField.text = String(item.serial)
                            if (item.name)
                                nameField.text = String(item.name)
                        }
                    }
                }
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: page.setupState.length > 0
                type: page.setupType
                text: page.setupState
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: true
                type: Kirigami.MessageType.Neutral
                text: i18n("Find IP & Access Code in printer Settings → WLAN, SN in Settings → Device (or Bambu Handy). Secrets are stored in ~/.config/plainprinter/relay.env (mode 0600), never in Plasma config.")
            }
        }

        SharedCfg.ConfigSection {
            title: i18nc("settings section", "Local Relay Service")

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18n("Relay port:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: portField; from: 1024; to: 65535 }

                Label { text: i18n("Poll interval, s:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: pollField; from: 1; to: 30 }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Button {
                    text: i18n("Test connection")
                    icon.name: "network-connect"
                    onClicked: page.testRelay()
                }
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: page.testState.length > 0
                type: page.testType
                text: page.testState
            }
        }

        SharedCfg.ConfigSection {
            title: i18nc("settings section", "Displayed Blocks")

            CheckBox { id: tempsBox; text: i18n("Temperatures (nozzle, bed, chamber if supported)") }
            CheckBox { id: fansBox; text: i18n("Fans (part, aux, chamber where available)") }
            CheckBox { id: diagBox; text: i18n("Diagnostics (clickable HMS codes & errors → Bambu Wiki)") }
            CheckBox { id: amsBox; text: i18n("Auto-show AMS / AMS 2 Pro when connected") }
            CheckBox { id: extSpoolBox; text: i18n("External spool holder (vt_tray)") }
        }

        SharedCfg.ConfigSection {
            title: i18nc("settings section", "Collapsible Preview")

            CheckBox { id: camBtnBox; text: i18n("Show [cam] camera preview toggle") }
            CheckBox { id: plateBtnBox; text: i18n("Show [mod] model plate preview toggle") }
            CheckBox { id: previewOpenBox; text: i18n("Open preview panel by default") }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18n("Camera refresh, s:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: camRefreshField; from: 2; to: 30 }

                Label { text: i18n("Preview height, px:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                SpinBox { id: previewHeightField; from: 100; to: 360 }
            }
        }
    }
}
