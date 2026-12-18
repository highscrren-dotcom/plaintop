import QtQuick

import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory {
        name: i18nc("settings page", "Appearance")
        icon: "preferences-desktop-theme"
        source: "configGeneral.qml"
    }

    ConfigCategory {
        name: i18nc("settings page", "Notes & Reminders")
        icon: "view-pim-notes"
        source: "configNotes.qml"
    }

    ConfigCategory {
        name: i18nc("settings page", "Holidays")
        icon: "view-calendar-holiday"
        source: "configHolidays.qml"
    }

    ConfigCategory {
        name: i18nc("settings page", "Accounts")
        icon: "preferences-system-users"
        source: "configAccounts.qml"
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
