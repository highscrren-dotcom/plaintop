import QtQuick
import "Styles.js" as Styles

// Decorative visual chrome for all 11 unified widget designs.
// Always disabled for mouse input so click-through and partial masks never break.
Item {
    id: chrome

    enabled: false
    z: -10

    property string styleId: "plainext"
    property color colorFg: "#C8CCD4"
    property color colorAccent: "#E05561"
    property color colorDim: "#6B7280"
    property color colorValue: "#8FB6E0"
    property color colorPaper: "#141820"
    property int paperOpacity: 94

    readonly property var spec: Styles.get(styleId)
    readonly property int padLeft: spec.padX + spec.padLeftExtra
    readonly property int padRight: spec.padX
    readonly property int padTop: spec.padY
    readonly property int padBottom: spec.padY

    function roleColor(role) {
        switch (role) {
        case "accent": return chrome.colorAccent
        case "value": return chrome.colorValue
        case "fg": return chrome.colorFg
        default: return chrome.colorDim
        }
    }

    readonly property color borderCol: roleColor(spec.borderRole)
    readonly property real cardOpacity: spec.surface
        ? Math.max(0, Math.min(1, spec.surfaceOpacity * (Math.max(0, Math.min(100, paperOpacity)) / 94)))
        : 0

    // Outer neon halo (Neon Glow style)
    Rectangle {
        visible: chrome.spec.glow && chrome.cardOpacity > 0
        anchors.fill: panel
        anchors.margins: -3
        radius: chrome.spec.radius + 3
        color: "transparent"
        border.width: 3
        border.color: chrome.colorAccent
        opacity: 0.22
    }

    // Main card / panel surface
    Rectangle {
        id: panel
        visible: chrome.spec.surface && chrome.cardOpacity > 0
        anchors.fill: parent
        radius: chrome.spec.radius
        color: Qt.rgba(chrome.colorPaper.r, chrome.colorPaper.g, chrome.colorPaper.b, chrome.cardOpacity)
        border.width: chrome.spec.borderWidth
        border.color: Qt.rgba(chrome.borderCol.r, chrome.borderCol.g, chrome.borderCol.b, chrome.spec.borderAlpha)
        antialiasing: chrome.spec.radius > 0
    }

    // Glass top specular highlight (Frosted Glass)
    Rectangle {
        visible: chrome.spec.topHighlight && panel.visible
        x: Math.max(6, chrome.spec.radius * 0.7)
        y: 1
        width: Math.max(0, panel.width - 2 * x)
        height: 1
        color: chrome.colorFg
        opacity: 0.22
    }

    // Left vertical accent rail (Accent Rail style)
    Rectangle {
        visible: chrome.spec.rail && panel.visible
        x: 0
        y: 0
        width: 3
        height: panel.height
        radius: Math.min(3, chrome.spec.radius)
        color: chrome.colorAccent
        opacity: 0.95
    }

    // Top & bottom editorial rules (Editorial Paper style)
    Rectangle {
        visible: chrome.spec.doubleRule && panel.visible
        x: 0; y: 0
        width: panel.width; height: 2
        color: chrome.colorAccent
        opacity: 0.85
    }
    Rectangle {
        visible: chrome.spec.doubleRule && panel.visible
        x: 0; y: Math.max(0, panel.height - 1)
        width: panel.width; height: 1
        color: chrome.colorDim
        opacity: 0.55
    }

    // Inner bezel + scanlines (Retro CRT style)
    Rectangle {
        visible: chrome.spec.scanlines && panel.visible
        anchors.fill: panel
        anchors.margins: 4
        radius: Math.max(0, chrome.spec.radius - 4)
        color: "transparent"
        border.width: 1
        border.color: chrome.colorDim
        opacity: 0.32
    }
    Repeater {
        model: (chrome.spec.scanlines && panel.visible && panel.height > 12) ? Math.floor((panel.height - 8) / 4) : 0
        Rectangle {
            required property int index
            x: 5
            y: 4 + index * 4
            width: Math.max(0, panel.width - 10)
            height: 1
            color: chrome.colorFg
            opacity: 0.045
        }
    }

    // Terminal Box crisp inner corner ticks
    Item {
        visible: chrome.spec.tuiFrame && panel.visible
        anchors.fill: panel
        Repeater {
            model: 4
            Rectangle {
                required property int index
                width: 4; height: 4
                color: chrome.colorAccent
                opacity: 0.8
                x: (index % 2 === 0) ? 0 : Math.max(0, parent.width - width)
                y: (index < 2) ? 0 : Math.max(0, parent.height - height)
            }
        }
    }

    // Cyber HUD four L-shaped corner brackets
    Item {
        visible: chrome.spec.corners && panel.visible
        anchors.fill: panel
        readonly property int arm: 11
        readonly property int thick: 2

        // Top-left
        Rectangle { x: 0; y: 0; width: parent.arm; height: parent.thick; color: chrome.colorAccent; opacity: 0.9 }
        Rectangle { x: 0; y: 0; width: parent.thick; height: parent.arm; color: chrome.colorAccent; opacity: 0.9 }
        // Top-right
        Rectangle { x: parent.width - width; y: 0; width: parent.arm; height: parent.thick; color: chrome.colorAccent; opacity: 0.9 }
        Rectangle { x: parent.width - width; y: 0; width: parent.thick; height: parent.arm; color: chrome.colorAccent; opacity: 0.9 }
        // Bottom-left
        Rectangle { x: 0; y: parent.height - height; width: parent.arm; height: parent.thick; color: chrome.colorAccent; opacity: 0.9 }
        Rectangle { x: 0; y: parent.height - height; width: parent.thick; height: parent.arm; color: chrome.colorAccent; opacity: 0.9 }
        // Bottom-right
        Rectangle { x: parent.width - width; y: parent.height - height; width: parent.arm; height: parent.thick; color: chrome.colorAccent; opacity: 0.9 }
        Rectangle { x: parent.width - width; y: parent.height - height; width: parent.thick; height: parent.arm; color: chrome.colorAccent; opacity: 0.9 }
    }
}
