import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami

// Unified click-through settings body reusable across all five widgets.
ConfigSection {
    id: section

    // "full" | "player" | "actions" | "days"
    property string mode: "full"
    property bool clickThrough: false

    signal clickThroughToggled(bool enabled)

    title: i18nc("settings section", "Desktop Mouse Behavior")

    readonly property string description: {
        switch (mode) {
        case "player":
            return i18n("Clicks outside the playback controls pass straight through to the desktop or windows behind the widget. Playback buttons and right-click on the controls stay clickable; in Plasma Edit Mode the entire widget becomes draggable.")
        case "actions":
            return i18n("Empty areas and passive lines let mouse clicks pass through to the desktop. Interactive lines configured with click actions stay clickable, and Plasma Edit Mode always restores full move/configure handles.")
        case "days":
            return i18n("Empty spacing lets clicks pass through to the desktop. When notes are enabled, calendar day cells remain clickable to open day stickers; in Plasma Edit Mode the whole widget can always be dragged or configured.")
        default:
            return i18n("All mouse clicks and scrolling pass through the widget directly to the desktop wallpaper or icons underneath. To move, resize, or open settings again, enter Plasma Edit Mode on your desktop.")
        }
    }

    CheckBox {
        id: clickBox
        text: i18n("Let clicks pass through to the desktop")
        checked: section.clickThrough
        onToggled: section.clickThroughToggled(checked)
    }

    Kirigami.InlineMessage {
        Layout.fillWidth: true
        visible: true
        type: clickBox.checked ? Kirigami.MessageType.Information : Kirigami.MessageType.Neutral
        text: section.description
    }
}
