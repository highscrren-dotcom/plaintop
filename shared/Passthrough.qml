import QtQuick

// Shared Plasma 6 click-through controller for all five widgets.
// Modes:
//   "full": disable AppletContainer and set 0x0 PlasmoidItem mask (weather, inactive monitor/calendar)
//   "rect": keep AppletContainer enabled, apply rectangular wrapperMask & rootMask (player, spectrum, calendar with notes)
//   "func": keep AppletContainer enabled, apply QObject.contains(point) mask with rect fallback probe (monitor with active lines)
Item {
    id: pt

    visible: false
    enabled: false

    required property Item host
    property bool clickThrough: false
    property bool shellEditMode: false
    property string mode: "full"
    property bool active: true
    property var wrapperMask: null
    property var rootMask: null
    property bool fallback: false

    readonly property bool passing: clickThrough && !shellEditMode
    readonly property bool partial: passing && active && mode !== "full"

    Item { id: noHitMask; width: 0; height: 0; visible: false }

    Binding {
        target: pt.host ? pt.host.parent : null
        property: "enabled"
        value: !pt.passing || (pt.active && pt.mode !== "full")
        when: pt.host !== null && pt.host.parent !== null && ("editModeCondition" in pt.host.parent)
    }

    Binding {
        target: pt.host ? pt.host.parent : null
        property: "containmentMask"
        value: pt.partial ? pt.wrapperMask : null
        when: pt.host !== null && pt.host.parent !== null && ("editModeCondition" in pt.host.parent)
    }

    // "containmentMask:" on PlasmoidItem fails compilation under QtQuick revision < 2.11;
    // Binding by property name uses QQmlProperty without revision checks (docs/GOTCHAS.md).
    Binding {
        target: pt.host
        property: "containmentMask"
        value: !pt.passing ? null : (pt.partial ? pt.rootMask : noHitMask)
        when: pt.host !== null
    }

    Timer {
        id: probe
        interval: 400
        onTriggered: {
            const w = pt.host ? pt.host.parent : null
            if (!w || !pt.partial || pt.mode !== "func" || pt.fallback)
                return
            if (w.containmentMask === null) {
                console.warn("plaintop: function mask refused — falling back to active bounding rectangle")
                pt.fallback = true
            }
        }
    }

    onPartialChanged: if (partial && mode === "func") probe.restart()
    Component.onCompleted: if (partial && mode === "func") probe.restart()
}
