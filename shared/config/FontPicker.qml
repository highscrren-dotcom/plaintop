import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami

import "../FontHelper.js" as FontHelper

// Monospace font selector with size spinner, fallback resolution, and live preview.
ConfigSection {
    id: picker

    property string family: "JetBrainsMono Nerd Font Mono"
    property int pointSize: 10
    property bool showSize: true
    property color samplePaper: "#141820"
    property color sampleFg: "#C8CCD4"
    property color sampleAccent: "#E05561"

    signal familyEdited(string newFamily)
    signal sizeEdited(int newSize)

    title: i18nc("settings section", "Typography")
    subtitle: i18n("Monospace fonts keep columns and progress bars aligned.")

    readonly property var familyList: FontHelper.monospaceFamilies(family, allBox.checked)
    readonly property string resolvedFace: FontHelper.resolveFace(family)

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.smallSpacing

        Label {
            text: i18n("Font family:")
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
        }
        ComboBox {
            id: combo
            Layout.fillWidth: true
            model: picker.familyList
            currentIndex: Math.max(0, picker.familyList.indexOf(picker.family))
            onActivated: index => {
                const chosen = picker.familyList[index]
                if (chosen) picker.familyEdited(chosen)
            }
        }

        Item { visible: picker.showSize }
        CheckBox {
            id: allBox
            text: i18n("Include proportional fonts (all system fonts)")
            checked: false
        }

        Label {
            visible: picker.showSize
            text: i18nc("font size", "Size:")
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
        }
        SpinBox {
            id: sizeSpin
            visible: picker.showSize
            from: 6
            to: 32
            value: picker.pointSize
            onValueModified: picker.sizeEdited(value)
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: sampleRow.implicitHeight + 16
        radius: Math.max(4, Kirigami.Units.cornerRadius)
        color: picker.samplePaper
        border.width: 1
        border.color: Qt.rgba(picker.sampleFg.r, picker.sampleFg.g, picker.sampleFg.b, 0.18)

        RowLayout {
            id: sampleRow
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                margins: 10
            }
            spacing: 8

            Label {
                text: "SYS"
                color: picker.sampleAccent
                font.family: picker.resolvedFace
                font.pointSize: picker.pointSize
            }
            Label {
                text: "34% ///////   21:05 · 12°C"
                color: picker.sampleFg
                font.family: picker.resolvedFace
                font.pointSize: picker.pointSize
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }
}
