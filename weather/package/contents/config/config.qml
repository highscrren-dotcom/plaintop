import QtQuick

import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory {
        name: i18nc("settings page", "Appearance")
        icon: "preferences-desktop-theme"
        source: "configGeneral.qml"
    }

    ConfigCategory {
        name: i18nc("settings page", "Location & Forecast")
        icon: "find-location"
        source: "configLocation.qml"
    }

    ConfigCategory {
        name: i18nc("settings page", "Interaction")
        icon: "input-mouse"
        source: "configMouse.qml"
    }

    ConfigCategory {
        name: i18nc("settings page", "Plaintop Suite")
        icon: "view-grid"
        source: "configSuite.qml"
    }
}
