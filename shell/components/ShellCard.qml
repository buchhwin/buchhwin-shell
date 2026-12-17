import QtQuick
import qs.theme

// A card on a panel. Interactive cards (tiles, chips) take the One UI press feedback.
Rectangle {
    id: root
    property bool interactive: false
    property bool hovered: false
    property bool pressed: false
    property bool highlighted: false
    // A solid accent fill rather than a tint, where the look asks for it (Colors.solidOn); content then
    // takes Colors.accentFillText.
    property bool solid: false
    // 1 = on a panel, 2 = inside a card.
    property int level: 1

    readonly property color baseColor: level >= 2 ? Colors.surface2 : Colors.surface1
    readonly property color hoverColor: level >= 2 ? Colors.surface2Hover : Colors.surface1Hover
    readonly property color pressedColor: level >= 2 ? Colors.surface2Pressed : Colors.surface1Pressed

    radius: Metrics.radiusCard
    color: highlighted && solid ? Colors.accentFill
        : highlighted ? Colors.accentSoft
        : interactive && pressed ? pressedColor
        : interactive && hovered ? hoverColor : baseColor
    border.width: Metrics.borderWidth
    border.color: highlighted && solid ? Colors.accentFill
        : highlighted ? Colors.accentBorder
        : level >= 2 ? Colors.borderInner : Colors.border
    scale: interactive && pressed ? Effects.pressScaleWide : 1

    Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
    Behavior on scale { NumberAnimation { duration: Animations.move(Animations.press); easing.type: Animations.easing } }
}
