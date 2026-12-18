import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

// Lists all six Plaintop Suite widgets, shows which ones are installed locally,
// and opens Plasma's native Get New Widgets dialog for missing ones (falling back
// to store.kde.org in the browser if knewstuff-dialog6 is unavailable).
ConfigSection {
    id: suite

    property string currentPluginId: ""
    property bool autoDetect: true
    property var installedMap: ({})
    property string statusMessage: ""
    property bool statusError: false
    property string pendingFallbackUrl: ""
    property bool refreshInFlight: false

    title: i18nc("settings section", "Plaintop Suite")
    subtitle: i18n("Six matching desktop widgets sharing 11 visual styles, 25 palettes, and one-click desktop-wide theme sync.")

    readonly property var suiteWidgets: [
        {
            id: "org.s1dd1.plaintop",
            name: "plaintop",
            storeId: "2372814",
            icon: "utilities-system-monitor",
            role: i18nc("suite widget role", "Text system monitor: CPU, GPU, RAM, disks, network, health, actions"),
            needsRelay: false
        },
        {
            id: "org.s1dd1.plainspectrum",
            name: "plainspectrum",
            storeId: "2372815",
            icon: "audio-volume-high",
            role: i18nc("suite widget role", "Audio visualizer: ring, arc or line via cava"),
            needsRelay: true
        },
        {
            id: "org.s1dd1.plainplayer",
            name: "plainplayer",
            storeId: "2373633",
            icon: "media-playback-start",
            role: i18nc("suite widget role", "Now playing: track, slash position bar and MPRIS controls"),
            needsRelay: false
        },
        {
            id: "org.s1dd1.plainweather",
            name: "plainweather",
            storeId: "2373634",
            icon: "weather-clear",
            role: i18nc("suite widget role", "Weather: current conditions, ASCII sky icon and forecast"),
            needsRelay: false
        },
        {
            id: "org.s1dd1.plaincalendar",
            name: "plaincalendar",
            storeId: "2377077",
            icon: "office-calendar",
            role: i18nc("suite widget role", "Wall calendar: 1 or 3 months, notes, reminders, CalDAV and holidays"),
            needsRelay: false
        },
        {
            id: "org.s1dd1.plainprinter",
            name: "plainprinter",
            storeId: "2384684",
            icon: "printer",
            role: i18nc("suite widget role", "Bambu Lab 3D printer monitor: progress, temps, fans, AMS, camera"),
            needsRelay: true
        }
    ]

    function parseInstalledList(text) {
        const found = ({})
        const lines = String(text || "").split(/\r?\n/)
        for (let i = 0; i < lines.length; i++) {
            const id = lines[i].trim()
            if (/^org\.s1dd1\.plain[a-z0-9_-]+$/.test(id))
                found[id] = true
        }
        if (suite.currentPluginId && suite.currentPluginId.length > 0)
            found[suite.currentPluginId] = true
        return found
    }

    function buildOpenCommand(storeId) {
        const id = String(storeId || "").trim()
        if (!/^\d+$/.test(id))
            return ""
        return "if command -v knewstuff-dialog6 >/dev/null 2>&1; then "
            + "(setsid knewstuff-dialog6 --url kns://plasmoids.knsrc/api.kde-look.org/" + id
            + " </dev/null >/dev/null 2>&1 &); else echo FALLBACK; fi"
    }

    function buildBrowseAllCommand() {
        return "if command -v knewstuff-dialog6 >/dev/null 2>&1; then "
            + "(setsid knewstuff-dialog6 plasmoids.knsrc"
            + " </dev/null >/dev/null 2>&1 &); else echo FALLBACK; fi"
    }

    function refreshInstalled() {
        suite.refreshInFlight = true
        suite.statusError = false
        detectExec.connectSource("kpackagetool6 -t Plasma/Applet --list 2>/dev/null # " + Date.now())
    }

    function openWidget(storeId) {
        const id = String(storeId || "").trim()
        const cmd = buildOpenCommand(id)
        if (!cmd)
            return
        suite.pendingFallbackUrl = "https://store.kde.org/p/" + id
        suite.statusError = false
        suite.statusMessage = ""
        actionExec.connectSource(cmd + " # " + Date.now())
    }

    function browseAll() {
        suite.pendingFallbackUrl = "https://store.kde.org/u/highscrren-dotcom"
        suite.statusError = false
        suite.statusMessage = ""
        actionExec.connectSource(buildBrowseAllCommand() + " # " + Date.now())
    }

    function isInstalled(pluginId) {
        if (pluginId === suite.currentPluginId)
            return true
        return Boolean(suite.installedMap && suite.installedMap[pluginId])
    }

    P5Support.DataSource {
        id: detectExec
        engine: "executable"
        interval: 0
        onNewData: function(source, data) {
            disconnectSource(source)
            suite.refreshInFlight = false
            const code = Number(data["exit code"])
            if (code === 0) {
                suite.installedMap = suite.parseInstalledList(data.stdout)
                suite.statusError = false
                suite.statusMessage = ""
            } else {
                suite.installedMap = suite.parseInstalledList("")
                suite.statusError = true
                suite.statusMessage = i18n("Could not query installed widgets via kpackagetool6.")
            }
        }
    }

    P5Support.DataSource {
        id: actionExec
        engine: "executable"
        interval: 0
        onNewData: function(source, data) {
            disconnectSource(source)
            const out = String(data.stdout || "").trim()
            const code = Number(data["exit code"])
            const fallback = suite.pendingFallbackUrl
            suite.pendingFallbackUrl = ""
            if ((out.indexOf("FALLBACK") >= 0 || code !== 0) && fallback.length > 0)
                Qt.openUrlExternally(fallback)
        }
    }

    Component.onCompleted: {
        suite.installedMap = suite.parseInstalledList("")
        if (suite.autoDetect)
            suite.refreshInstalled()
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        Repeater {
            model: suite.suiteWidgets

            Rectangle {
                id: card
                required property var modelData
                readonly property bool isCurrent: modelData.id === suite.currentPluginId
                readonly property bool installed: suite.isInstalled(modelData.id)

                Layout.fillWidth: true
                implicitHeight: cardRow.implicitHeight + 16
                radius: Math.max(6, Kirigami.Units.cornerRadius)
                color: card.isCurrent
                    ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.12)
                    : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.04)
                border.width: 1
                border.color: card.isCurrent
                    ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.55)
                    : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.14)

                RowLayout {
                    id: cardRow
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: 10
                        rightMargin: 10
                    }
                    spacing: Kirigami.Units.smallSpacing * 2

                    Kirigami.Icon {
                        source: card.modelData.icon
                        implicitWidth: Kirigami.Units.iconSizes.medium
                        implicitHeight: Kirigami.Units.iconSizes.medium
                        Layout.alignment: Qt.AlignVCenter
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing

                            Label {
                                text: card.modelData.name
                                font.bold: true
                            }

                            Label {
                                visible: card.modelData.needsRelay
                                text: i18n("Needs local relay (see GitHub)")
                                font: Kirigami.Theme.smallFont
                                opacity: 0.68
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Item { Layout.fillWidth: !card.modelData.needsRelay }
                        }

                        Label {
                            Layout.fillWidth: true
                            text: card.modelData.role
                            font: Kirigami.Theme.smallFont
                            opacity: 0.78
                            wrapMode: Text.WordWrap
                        }
                    }

                    Rectangle {
                        visible: card.isCurrent
                        implicitWidth: curLabel.implicitWidth + 14
                        implicitHeight: curLabel.implicitHeight + 6
                        radius: Math.max(4, Kirigami.Units.cornerRadius)
                        color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.18)
                        border.width: 1
                        border.color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.4)

                        Label {
                            id: curLabel
                            anchors.centerIn: parent
                            text: i18nc("suite widget status", "Current")
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            font.weight: Font.DemiBold
                        }
                    }

                    RowLayout {
                        visible: !card.isCurrent && card.installed
                        spacing: Kirigami.Units.smallSpacing

                        Label {
                            text: "✓ " + i18nc("suite widget status", "Installed")
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            font.weight: Font.DemiBold
                            color: Kirigami.Theme.positiveTextColor
                        }

                        ToolButton {
                            icon.name: "globe"
                            onClicked: Qt.openUrlExternally("https://store.kde.org/p/" + card.modelData.storeId)
                            ToolTip.visible: hovered
                            ToolTip.text: i18n("Open on KDE Store")
                        }
                    }

                    Button {
                        visible: !card.isCurrent && !card.installed
                        icon.name: "download"
                        text: i18nc("suite action", "Get…")
                        onClicked: suite.openWidget(card.modelData.storeId)
                    }
                }
            }
        }
    }

    Kirigami.InlineMessage {
        Layout.fillWidth: true
        visible: true
        type: Kirigami.MessageType.Information
        text: i18n("In Plasma's Get New Widgets dialog, search for \"plaintop\" to see all 6 widgets together.")
    }

    Kirigami.InlineMessage {
        Layout.fillWidth: true
        visible: suite.statusMessage.length > 0
        type: suite.statusError ? Kirigami.MessageType.Warning : Kirigami.MessageType.Positive
        text: suite.statusMessage
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        Button {
            icon.name: "get-hot-new-stuff"
            text: i18n("Browse in Get New Widgets")
            onClicked: suite.browseAll()
        }

        Button {
            icon.name: "globe"
            text: i18n("GitHub & install.sh --all")
            onClicked: Qt.openUrlExternally("https://github.com/highscrren-dotcom/plaintop")
        }

        Item { Layout.fillWidth: true }

        Button {
            icon.name: "view-refresh"
            text: i18n("Refresh")
            enabled: !suite.refreshInFlight
            onClicked: suite.refreshInstalled()
        }
    }
}
