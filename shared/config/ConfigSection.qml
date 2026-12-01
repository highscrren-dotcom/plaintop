import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami

// Clean settings card grouped by topic using core Kirigami/QuickControls
// (avoids kirigamiaddons.formcard for compatibility with Plasma 6.3 / Debian 13).
Rectangle {
    id: section

    property string title: ""
    property string subtitle: ""
    default property alias content: inner.data

    Layout.fillWidth: true
    implicitHeight: body.implicitHeight + Kirigami.Units.largeSpacing * 2

    radius: Kirigami.Units.cornerRadius
    color: Kirigami.Theme.backgroundColor
    border.width: 1
    border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g,
                          Kirigami.Theme.textColor.b, 0.14)

    ColumnLayout {
        id: body
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: Kirigami.Units.largeSpacing
        }
        spacing: Kirigami.Units.smallSpacing

        ColumnLayout {
            visible: section.title.length > 0 || section.subtitle.length > 0
            Layout.fillWidth: true
            spacing: 2

            Label {
                visible: section.title.length > 0
                text: section.title
                font.bold: true
                Layout.fillWidth: true
            }
            Label {
                visible: section.subtitle.length > 0
                text: section.subtitle
                font: Kirigami.Theme.smallFont
                opacity: 0.72
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
        }

        ColumnLayout {
            id: inner
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
        }
    }
}
