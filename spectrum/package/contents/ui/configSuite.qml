import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

import "config" as SharedCfg

KCM.SimpleKCM {
    ColumnLayout {
        anchors {
            left: parent.left
            right: parent.right
        }
        spacing: Kirigami.Units.largeSpacing

        SharedCfg.SuitePage {
            currentPluginId: "org.s1dd1.plainspectrum"
        }
    }
}
