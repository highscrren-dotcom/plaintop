import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

import "config" as SharedCfg

KCM.SimpleKCM {
    id: page

    property bool cfg_clickThrough: false
    property alias cfg_actions: actionsBox.checked
    property alias cfg_terminal: terminalField.text
    property alias cfg_editor: editorField.text
    property alias cfg_frame: frameField.text

    ColumnLayout {
        anchors {
            left: parent.left
            right: parent.right
        }
        spacing: Kirigami.Units.largeSpacing

        SharedCfg.ConfigMousePage {
            mode: "actions"
            clickThrough: page.cfg_clickThrough
            onClickThroughToggled: checked => page.cfg_clickThrough = checked
        }

        SharedCfg.ConfigSection {
            title: i18nc("settings section", "Active Lines & Action Menu")

            CheckBox {
                id: actionsBox
                text: i18n("A click runs the line's action, right-click opens its action menu")
            }

            Label {
                text: i18n("Bars open System Monitor, disks open folders, services open logs or control actions, processes offer termination confirmation, and headers open settings.")
                opacity: 0.72
                font: Kirigami.Theme.smallFont
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Label { text: i18n("Terminal:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                TextField { id: terminalField; Layout.fillWidth: true; placeholderText: "konsole -e" }

                Label { text: i18n("Editor:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                TextField { id: editorField; Layout.fillWidth: true; placeholderText: "kate" }

                Label { text: i18n("ASCII menu frame:"); Layout.alignment: Qt.AlignRight | Qt.AlignVCenter }
                TextField { id: frameField; Layout.preferredWidth: Kirigami.Units.gridUnit * 8; maximumLength: 8; placeholderText: "┌─┐│└┘├┤" }
            }
        }
    }
}
