import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.plasma.plasma5support as P5Support

import "config" as SharedCfg

KCM.SimpleKCM {
    id: page

    property bool cfg_clickThrough: false
    property alias cfg_relayPort: portField.value

    property string relayStatusText: i18n("Checking local audio relay…")
    property int relayMessageType: Kirigami.MessageType.Information
    property bool relayReachable: false
    property bool cavaFound: true
    property var stateXhr: null
    property string setupFeedback: ""
    property bool setupFailed: false

    readonly property string bundledRelay: Qt.resolvedUrl("../code/relay.py").toString().replace("file://", "")
    readonly property string bundledUnit: Qt.resolvedUrl("../code/plainspectrum-relay.service").toString().replace("file://", "")

    function probeState() {
        if (stateXhr !== null)
            return
        const req = new XMLHttpRequest()
        stateXhr = req
        req.onreadystatechange = function() {
            if (req.readyState !== XMLHttpRequest.DONE)
                return
            if (stateXhr === req)
                stateXhr = null
            if (req.status === 200) {
                try {
                    const st = JSON.parse(req.responseText)
                    relayReachable = true
                    cavaFound = st.cava !== false
                    if (!cavaFound) {
                        relayMessageType = Kirigami.MessageType.Error
                        relayStatusText = i18n("Relay is running, but the \"cava\" binary was not found in PATH.")
                    } else if (st.error && String(st.error).length > 0) {
                        relayMessageType = Kirigami.MessageType.Warning
                        relayStatusText = i18n("Backend: %1 · %2", String(st.method || "auto"), String(st.error))
                    } else {
                        relayMessageType = Kirigami.MessageType.Positive
                        relayStatusText = i18n("Connected · backend %1 (%2) · %3 frames",
                                               String(st.method || "auto"),
                                               String(st.source || "auto"),
                                               Number(st.frames || 0))
                    }
                } catch (e) {
                    relayReachable = false
                    relayMessageType = Kirigami.MessageType.Warning
                    relayStatusText = i18n("Relay answered with unexpected data on port %1.", page.cfg_relayPort)
                }
            } else {
                relayReachable = false
                relayMessageType = Kirigami.MessageType.Warning
                relayStatusText = i18n("Relay is offline on port %1. Click \"Enable & Start Relay\" below.", page.cfg_relayPort)
            }
        }
        req.open("GET", "http://127.0.0.1:" + page.cfg_relayPort + "/state")
        req.send()
    }

    Timer {
        interval: 2000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: page.probeState()
    }

    P5Support.DataSource {
        id: svcRunner
        engine: "executable"
        interval: 0
        onNewData: function(source, data) {
            disconnectSource(source)
            const code = Number(data["exit code"])
            const out = String(data.stdout || "").trim()
            const err = String(data.stderr || "").trim()
            if (out.indexOf("MISSING_CAVA") >= 0) {
                page.cavaFound = false
                page.setupFailed = true
                page.setupFeedback = i18n("Please install \"cava\" first using your distribution package manager below, then start the relay.")
            } else if (code === 0) {
                page.setupFailed = false
                page.setupFeedback = i18n("Audio relay user service enabled and started.")
            } else {
                page.setupFailed = true
                page.setupFeedback = err.length > 0 ? err : (out.length > 0 ? out : i18n("Service setup exited with code %1.", code))
            }
            page.probeState()
        }
    }

    function shQuote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'"
    }

    function setupRelay(restartOnly) {
        const destShare = "$HOME/.local/share/plainspectrum"
        const destUnitDir = "$HOME/.config/systemd/user"
        const envDir = "$HOME/.config/plainspectrum"
        let script
        if (restartOnly) {
            script = "systemctl --user restart plainspectrum-relay.service"
        } else {
            script = [
                "command -v cava >/dev/null 2>&1 || echo MISSING_CAVA",
                "mkdir -p " + destShare + " " + destUnitDir + " " + envDir,
                "cp -f " + shQuote(bundledRelay) + " " + destShare + "/relay.py",
                "chmod +x " + destShare + "/relay.py",
                "cp -f " + shQuote(bundledUnit) + " " + destUnitDir + "/plainspectrum-relay.service",
                "touch " + envDir + "/relay.env",
                "grep -q '^PLAINSPECTRUM_PORT=' " + envDir + "/relay.env || printf 'PLAINSPECTRUM_PORT=%s\\n' "
                    + Number(page.cfg_relayPort) + " >> " + envDir + "/relay.env",
                "systemctl --user daemon-reload",
                "systemctl --user enable --now plainspectrum-relay.service"
            ].join(" && ")
        }
        svcRunner.connectSource("sh -c " + shQuote(script) + " # " + Date.now())
    }

    Component.onDestruction: {
        if (stateXhr) {
            stateXhr.abort()
            stateXhr = null
        }
    }

    ColumnLayout {
        anchors {
            left: parent.left
            right: parent.right
        }
        spacing: Kirigami.Units.largeSpacing

        SharedCfg.ConfigMousePage {
            mode: "player"
            clickThrough: page.cfg_clickThrough
            onClickThroughToggled: checked => page.cfg_clickThrough = checked
        }

        SharedCfg.ConfigSection {
            title: i18nc("settings section", "Audio Relay Service")
            subtitle: i18n("Reads live system audio via PipeWire or PulseAudio through a lightweight user service powered by cava.")

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: true
                type: page.relayMessageType
                text: page.relayStatusText
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Button {
                    icon.name: "media-playback-start"
                    text: i18n("Enable & Start Relay")
                    onClicked: page.setupRelay(false)
                }
                Button {
                    icon.name: "view-refresh"
                    text: i18n("Restart Relay")
                    enabled: page.relayReachable
                    onClicked: page.setupRelay(true)
                }
                Item { Layout.fillWidth: true }
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: page.setupFeedback.length > 0
                type: page.setupFailed ? Kirigami.MessageType.Error : Kirigami.MessageType.Positive
                text: page.setupFeedback
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: !page.cavaFound
                type: Kirigami.MessageType.Warning
                text: i18n("Install cava: Arch/CachyOS: sudo pacman -S cava · Debian/Ubuntu: sudo apt install cava · Fedora: sudo dnf install cava")
            }

            SharedCfg.CollapsibleSection {
                title: i18n("Relay Port & Environment")
                summary: i18n("Local HTTP port and audio override file")

                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: Kirigami.Units.largeSpacing
                    rowSpacing: Kirigami.Units.smallSpacing

                    Label { text: i18n("Relay port:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                    SpinBox { id: portField; from: 1024; to: 65535; editable: true }
                }

                Label {
                    text: i18n("Optional audio overrides (device source, frequency range) live in ~/.config/plainspectrum/relay.env.")
                    opacity: 0.72
                    font: Kirigami.Theme.smallFont
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }
        }
    }
}
