import QtQuick
import QtQuick.Layouts
import qs.theme

Rectangle {
    id: root
    // The surface the row sits on (0 panel, 1 card, 2 card in a card): a level-0 hover (0.06) on a
    // card (0.07) would be all but invisible.
    property int level: 0
    property bool compact: false
    property string icon: ""
    property string iconSource: ""
    property string title: ""
    property string subtitle: ""
    property string trailingText: ""
    property bool selected: false
    // The keyboard's row, not the chosen one: an open list has both at once.
    property bool highlighted: false
    // Under a gliding selection (GlideHighlight) the row draws no fill of its own, or a hovered row
    // would read as a second, brighter selection; the pointer moves the glide instead (`pointed`).
    property bool glided: false
    // Says `pointed()` only when the pointer really moved over the row, not when the row moved under
    // a resting pointer.
    property PointerMotion pointerMotion: null
    property bool active: false
    property bool chevron: false
    // Lists driven by a field's arrow keys turn this off so they do not gain a tab stop per row.
    property bool focusOnTab: true
    // False for a row that only informs (a status, a device): no hand, hover, press, key or button
    // role. Its trailing controls stay controls.
    property bool interactive: true
    // A non-interactive row is walked through to the controls inside it.
    readonly property bool available: interactive
    default property alias trailing: trailingSlot.data
    signal clicked()
    signal rightClicked()
    signal pointed()

    function activate() { if (root.interactive) root.clicked() }
    // Names a trailing switch or slider that has no name of its own, as SettingRow's label does.
    property string namedAs: ""
    function nameTrailing() {
        const kids = trailingSlot.children
        for (let i = 0; i < kids.length; ++i) {
            const kid = kids[i]
            if (kid.accessibleName === undefined) continue
            if (kid.accessibleName === root.title) continue
            if (kid.accessibleName === "" || kid.accessibleName === root.namedAs) kid.accessibleName = root.title
        }
        root.namedAs = root.title
    }
    onTitleChanged: nameTrailing()
    Component.onCompleted: nameTrailing()
    activeFocusOnTab: focusOnTab && interactive
    Keys.onSpacePressed: root.activate()
    Keys.onReturnPressed: root.activate()
    Keys.onEnterPressed: root.activate()
    Accessible.role: interactive ? Accessible.Button : Accessible.StaticText
    Accessible.name: root.title
    Accessible.description: root.subtitle
    Accessible.onPressAction: root.activate()
    FocusRing { active: root.activeFocus; controlRadius: root.radius }

    readonly property bool down: interactive && rowMouse.pressed && rowMouse.containsMouse
    readonly property bool pointerOver: interactive && rowMouse.containsMouse
    readonly property color hoverColor: level >= 2 ? Colors.surface2Hover
        : level === 1 ? Colors.surface1Hover : Colors.hover
    readonly property color pressedColor: level >= 2 ? Colors.surface2Pressed
        : level === 1 ? Colors.surface1Pressed : Colors.pressed

    implicitHeight: compact ? Metrics.controlHeight + Metrics.spaceXs : Metrics.rowHeight
    radius: Metrics.radiusCard
    color: glided ? (down ? pressedColor : "transparent")
        : selected ? Colors.accentSoft : down ? pressedColor
        : (interactive && rowMouse.containsMouse) || highlighted ? hoverColor : "transparent"
    scale: down ? Effects.pressScaleWide : 1
    Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
    Behavior on scale { NumberAnimation { duration: Animations.move(Animations.press); easing.type: Animations.easing } }

    MouseArea {
        id: rowMouse
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: event => event.button === Qt.RightButton ? root.rightClicked() : root.clicked()
        onPositionChanged: event => { if (root.pointerMotion && root.pointerMotion.moved(rowMouse, event.x, event.y)) root.pointed() }
    }

    // The gaps are the margins of what follows the title, so a trailing slot whose controls
    // are all hidden takes no room and no gap: hiding the slot itself would hide them for good.
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.compact ? Metrics.spaceMd : Metrics.spaceLg
        anchors.rightMargin: root.compact ? Metrics.spaceMd : Metrics.spaceLg
        spacing: 0

        // The accent tint takes the inks made for it (Colors.accentOnSoft, mutedOnSoft).
        TileContent {
            Layout.fillWidth: true
            icon: root.icon
            iconSource: root.iconSource
            title: root.title
            subtitle: root.subtitle
            iconColor: !root.active && !root.selected ? Colors.mutedText
                : root.selected ? Colors.accentOnSoft : Colors.accentForeground
            titleColor: !root.active ? Colors.text : root.selected ? Colors.accentOnSoft : Colors.accentForeground
            subtitleColor: root.selected ? Colors.mutedOnSoft : Colors.mutedText
        }
        ShellText {
            visible: root.trailingText.length > 0
            Layout.leftMargin: Metrics.spaceMd
            Layout.maximumWidth: Metrics.trailingTextMax
            text: root.trailingText; role: "small"
            color: root.selected ? Colors.mutedOnSoft : Colors.mutedText
        }
        // Sized by the controls shown: `childrenRect` counts hidden ones too (an open
        // network's padlock).
        Item {
            id: trailingSlot
            readonly property var shownKids: Array.prototype.filter.call(children, kid => kid.visible)
            implicitWidth: shownKids.reduce((size, kid) => Math.max(size, kid.x + kid.width), 0)
            implicitHeight: shownKids.reduce((size, kid) => Math.max(size, kid.y + kid.height), 0)
            visible: children.length > 0
            Layout.leftMargin: implicitWidth > 0 ? Metrics.spaceMd : 0
            onChildrenChanged: root.nameTrailing()
        }
        ShellIcon {
            visible: root.chevron
            Layout.leftMargin: Metrics.spaceMd
            glyph: Icons.forward; size: Metrics.iconXs; color: Colors.mutedText
        }
    }
}
