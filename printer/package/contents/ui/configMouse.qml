import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

import "config" as SharedCfg

KCM.SimpleKCM {
    id: page

    property bool cfg_clickThrough: false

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
    }
}
