import QtQuick

// Compact graphical progress meter for non-text visual styles.
// Always disabled for mouse input so click-through masks stay exact.
Item {
    id: meter

    enabled: false

    property real value: 0
    property string barMode: "graphical" // graphical, pill, segmented, hairline
    property color fillColor: "#8FB6E0"
    property color trackColor: "#6B7280"
    property bool glow: false

    readonly property real frac: Math.max(0, Math.min(1, value / 100))
    readonly property int trackHeight: barMode === "hairline" ? 2
        : (barMode === "pill" ? 7 : (barMode === "segmented" ? 6 : 5))
    readonly property real barRadius: (barMode === "pill" || barMode === "graphical")
        ? Math.floor(trackHeight / 2) : 0

    implicitWidth: 120
    implicitHeight: 14

    // Continuous track (graphical, pill, hairline)
    Item {
        visible: meter.barMode !== "segmented"
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: meter.trackHeight

        Rectangle {
            anchors.fill: parent
            radius: meter.barRadius
            color: meter.trackColor
            opacity: meter.barMode === "hairline" ? 0.28 : 0.22
        }

        // Glow halo behind active bar when Neon style is active
        Rectangle {
            visible: meter.glow && meter.frac > 0
            x: 0
            y: -1
            width: Math.max(meter.frac > 0 ? 3 : 0, Math.round(parent.width * meter.frac))
            height: parent.height + 2
            radius: meter.barRadius + 1
            color: meter.fillColor
            opacity: 0.25
        }

        Rectangle {
            x: 0
            y: 0
            width: Math.max(meter.frac > 0 ? 2 : 0, Math.round(parent.width * meter.frac))
            height: parent.height
            radius: meter.barRadius
            color: meter.fillColor
            opacity: 0.95
        }

        // Indicator dot at tip for Editorial Paper / hairline style
        Rectangle {
            visible: meter.barMode === "hairline"
            width: 5; height: 5; radius: 2.5
            x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * meter.frac) - 2))
            anchors.verticalCenter: parent.verticalCenter
            color: meter.fillColor
        }
    }

    // Segmented cells (Cyber HUD)
    Row {
        visible: meter.barMode === "segmented"
        anchors.verticalCenter: parent.verticalCenter
        readonly property int count: Math.max(4, Math.min(20, Math.floor(parent.width / 8)))
        readonly property real cellGap: 2
        readonly property real cellWidth: Math.max(2, (parent.width - (count - 1) * cellGap) / count)
        readonly property int lit: Math.round(meter.frac * count)
        spacing: cellGap

        Repeater {
            model: parent.count
            Rectangle {
                required property int index
                width: parent.cellWidth
                height: meter.trackHeight
                color: index < parent.lit ? meter.fillColor : meter.trackColor
                opacity: index < parent.lit ? 0.95 : 0.22
            }
        }
    }
}
