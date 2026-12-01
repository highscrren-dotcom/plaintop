import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami

// Expandable card hiding advanced controls until needed.
Rectangle {
    id: box

    property string title: ""
    property string summary: ""
    property bool expanded: false
    default property alias content: inner.data

    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + Kirigami.Units.largeSpacing * 2

    radius: Kirigami.Units.cornerRadius
    color: Kirigami.Theme.backgroundColor
    border.width: 1
    border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g,
                          Kirigami.Theme.textColor.b, 0.14)

    ColumnLayout {
        id: col
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: Kirigami.Units.largeSpacing
        }
        spacing: box.expanded ? Kirigami.Units.smallSpacing : 0

        ToolButton {
            Layout.fillWidth: true
            onClicked: box.expanded = !box.expanded
            contentItem: RowLayout {
                spacing: Kirigami.Units.smallSpacing
                Kirigami.Icon {
                    source: box.expanded ? "arrow-down" : "arrow-right"
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: Kirigami.Units.iconSizes.small
                }
                Label {
                    text: box.title
                    font.bold: true
                }
                Label {
                    visible: box.summary.length > 0 && !box.expanded
                    text: "· " + box.summary
                    font: Kirigami.Theme.smallFont
                    opacity: 0.68
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                Item { Layout.fillWidth: box.summary.length === 0 || box.expanded }
            }
        }

        ColumnLayout {
            id: inner
            visible: box.expanded
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
        }
    }
}
