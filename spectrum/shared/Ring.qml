import QtQuick

// Visual side of the visualizer. A tick is a rectangle inside a zero-sized pivot, so
// ring, arc and line differ only in where the pivot stands and how far it is turned —
// a new shape costs a formula, not a second renderer.
//
// Shared by the plasmoid and the standalone window. Levels arrive from a Spectrum
// handed over as `source`; nothing here polls anything.
Item {
    id: face

    // Data source (shared/Spectrum.qml).
    property QtObject source: null

    // Shape.
    property int layoutMode: 0        // 0 ring, 1 line
    property int bars: 160
    property int radius: 360
    property int span: 360
    property int startAngle: 0
    property int spacing: 2
    property int thickness: 5
    property int minLength: 10
    property int maxLength: 170
    property int growth: 0            // 0 outward/up, 1 inward/down, 2 both ways
    // Element.
    property int element: 0           // 0 solid bar, 1 stack of blocks
    property int blockSize: 6
    property int blockGap: 3
    property bool rounded: false
    // Appearance.
    property color tint: "#C8CCD4"
    property string tintHigh: ""
    property int opacityPercent: 100
    property bool guide: false
    // Dynamics.
    property int smoothMs: 70
    property int fadeMs: 500
    property bool hideWhenQuiet: true
    // Channel ordering (used for symmetric high-band gradient) and unified style.
    property bool mirror: false
    property bool reverse: false
    property string designStyle: "plainext"
    property var styleSpec: ({})

    readonly property int count: Math.max(2, bars)
    readonly property bool isRing: layoutMode === 0
    readonly property real base: isRing ? radius : 0
    readonly property real reach: minLength + maxLength
    readonly property bool styled: designStyle !== "plainext" && Boolean(styleSpec)
    readonly property bool showGuide: guide || (styled && Boolean(styleSpec.spectrumGuide))
    readonly property bool showDoubleGuide: styled && Boolean(styleSpec.spectrumDoubleGuide)
    readonly property bool showHalo: styled && Boolean(styleSpec.spectrumHalo)
    readonly property bool effectiveRounded: rounded || (styled && Boolean(styleSpec.spectrumRounded))
    readonly property int effectiveElement: (styled && Boolean(styleSpec.spectrumBlocks)) ? 1 : element

    function bandRatio(i) {
        let k = reverse ? count - 1 - i : i
        if (mirror) {
            const half = Math.floor(count / 2)
            k = k < half ? k : count - 1 - k
            return half > 1 ? k / (half - 1) : 0
        }
        return count > 1 ? k / (count - 1) : 0
    }

    // Size follows the geometry, never the live data: a hint that follows the data makes
    // a containment relayout every frame and drops the widget into the corner.
    implicitWidth: isRing ? 2 * (radius + reach + thickness) : count * (thickness + spacing)
    implicitHeight: isRing ? 2 * (radius + reach + thickness) : reach + thickness

    // The whole face fades on silence: one animation instead of one per tick.
    opacity: (!hideWhenQuiet || !source || source.sounding) ? opacityPercent / 100 : 0
    Behavior on opacity { NumberAnimation { duration: face.fadeMs } }

    Connections {
        target: face.source

        function onLevelsReady(values) {
            for (let i = 0; i < values.length; i++) {
                const item = ticks.itemAt(i)
                if (item)
                    item.level = values[i]
            }
        }
    }

    // Thin inner guide ring plus optional style double radar ring, halo, and line baseline.
    Rectangle {
        visible: face.isRing && face.showGuide
        width: face.radius * 2
        height: width
        radius: width / 2
        anchors.centerIn: parent
        color: "transparent"
        border.width: 1
        border.color: face.tint
        opacity: 0.35
        antialiasing: true
    }

    Rectangle {
        visible: face.isRing && face.showDoubleGuide
        width: (face.radius + Math.max(16, Math.round(face.maxLength * 0.45))) * 2
        height: width
        radius: width / 2
        anchors.centerIn: parent
        color: "transparent"
        border.width: 1
        border.color: face.tintHigh.length > 0 ? Qt.color(face.tintHigh) : face.tint
        opacity: 0.22
        antialiasing: true
    }

    Rectangle {
        visible: face.isRing && face.showHalo
        width: face.radius * 2 + 8
        height: width
        radius: width / 2
        anchors.centerIn: parent
        color: "transparent"
        border.width: 4
        border.color: face.tintHigh.length > 0 ? Qt.color(face.tintHigh) : face.tint
        opacity: 0.16
        antialiasing: true
    }

    Rectangle {
        visible: !face.isRing && (face.showGuide || face.showDoubleGuide)
        x: 0
        y: face.growth === 1 ? 0
           : (face.growth === 2 ? Math.round(face.height / 2) : Math.max(0, face.height - 1))
        width: face.width
        height: 1
        color: face.tint
        opacity: 0.28
    }

    Repeater {
        id: ticks
        model: face.count

        // The pivot has no size of its own: it only says where the tick stands and which
        // way it points.
        Item {
            id: pivot
            required property int index
            property real level: 0

            readonly property real step: face.isRing
                ? face.span / face.count
                : face.thickness + face.spacing
            readonly property real len: face.minLength + level * face.maxLength

            x: face.isRing ? parent.width / 2 : index * step + face.thickness / 2
            y: face.isRing
                ? parent.height / 2
                : (face.growth === 1 ? face.thickness / 2
                   : (face.growth === 2 ? parent.height / 2 : parent.height - face.thickness / 2))
            rotation: face.isRing ? face.startAngle + index * step : 0

            // Second colour mixed symmetrically across logical frequency bands (mirror/reverse aware).
            readonly property color shade: face.tintHigh.length > 0
                ? Qt.tint(face.tint,
                          Qt.rgba(Qt.color(face.tintHigh).r,
                                  Qt.color(face.tintHigh).g,
                                  Qt.color(face.tintHigh).b,
                                  face.bandRatio(index)))
                : face.tint

            Loader {
                sourceComponent: face.effectiveElement === 1 ? blocksElement : barElement
            }

            Component {
                id: barElement

                Rectangle {
                    width: face.thickness
                    height: pivot.len
                    radius: face.effectiveRounded ? width / 2 : 0
                    x: -width / 2
                    y: face.growth === 1
                        ? -face.base
                        : (face.growth === 2 ? -(face.base + height / 2) : -(face.base + height))
                    color: pivot.shade
                    antialiasing: face.effectiveRounded

                    Behavior on height {
                        NumberAnimation {
                            duration: face.smoothMs
                            easing.type: Easing.OutQuad
                        }
                    }
                }
            }

            Component {
                id: blocksElement

                // A ladder of fixed blocks, lit from the inside out. Its height is the
                // full reach, not the current level: with the height following the data
                // the whole ladder would slide every frame.
                //
                // ⚠️ The ids matter here. Inside a Repeater delegate `parent` is already
                // this Item, so `parent.parent` points at the pivot — reaching for `lit`
                // that way yielded undefined, every block got opacity 0, and switching to
                // blocks made the ring vanish. Verified and fixed 2026-09-21.
                Item {
                    id: stack

                    readonly property int slots: Math.max(1, Math.floor(
                        face.reach / (face.blockSize + face.blockGap)))
                    readonly property int lit: Math.round(pivot.level * slots)
                    readonly property real stepH: face.blockSize + face.blockGap
                    readonly property real spanH: slots * face.blockSize + (slots - 1) * face.blockGap
                    readonly property int centerStart: Math.floor((slots - lit) / 2)

                    width: face.thickness
                    height: face.reach
                    x: -width / 2
                    y: face.growth === 1
                        ? -face.base
                        : (face.growth === 2 ? -(face.base + height / 2) : -(face.base + height))

                    Repeater {
                        model: stack.slots

                        delegate: Rectangle {
                            required property int index
                            width: face.thickness
                            height: face.blockSize
                            radius: face.effectiveRounded ? width / 2 : 0
                            // growth 0 (up/outward): block 0 on the base, climbing up (-y).
                            // growth 1 (down/inward): block 0 on the base, climbing down (+y).
                            // growth 2 (both ways): blocks centered in the stack, lighting symmetrically outward.
                            y: face.growth === 1
                                ? index * stack.stepH
                                : (face.growth === 2
                                    ? (stack.height - stack.spanH) / 2 + index * stack.stepH
                                    : stack.height - (index + 1) * face.blockSize - index * face.blockGap)
                            color: pivot.shade
                            opacity: face.growth === 2
                                ? (stack.lit > 0 && index >= stack.centerStart && index < stack.centerStart + stack.lit ? 1 : 0)
                                : (index < stack.lit ? 1 : 0)
                            antialiasing: face.effectiveRounded

                            Behavior on opacity { NumberAnimation { duration: face.smoothMs } }
                        }
                    }
                }
            }
        }
    }
}
