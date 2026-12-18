import QtQuick

import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory {
        name: i18nc("settings page", "Appearance")
        icon: "preferences-desktop-theme"
        source: "configGeneral.qml"
    }

    ConfigCategory {
        name: i18nc("settings page", "Player")
        icon: "media-playback-start"
        source: "configPlayer.qml"
    }

    ConfigCategory {
        name: i18nc("settings page", "Interaction & Audio")
        icon: "audio-volume-high"
        source: "configMouse.qml"
    }

    ConfigCategory {
        name: i18nc("settings page", "Plaintop Suite")
        icon: "view-grid"
        source: "configSuite.qml"
    }
}
