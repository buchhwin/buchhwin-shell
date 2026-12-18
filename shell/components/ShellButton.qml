import QtQuick
import QtQuick.Layouts
import qs.theme

// One UI button. A destructive one sets `confirm`: the first click arms it, the second acts, and it
// disarms itself if nothing follows; a dialog over a list would hide the row it is about.
Rectangle {
    id: root
    property string text: ""
    property string icon: ""
    // A glyph after the words for a link onwards (Icons.forward): a leading chevron reads as going back.
    property string trailingIcon: ""
    property string variant: "surface"
    property int iconSize: Metrics.iconSm
    property bool compact: false
    property bool enabledState: true
    // Drawn by the window's ToolTipLayer; a window without one shows no tooltips.
    property string toolTip: ""
    // Opt-in keyboard focus (forms); the ring shows wherever focus arrives.
    property bool focusOnTab: true
    signal clicked()

    property bool confirm: false
    // Fallback only: callers name their verb ("Remove?", "Forget?").
    property string confirmText: "Sure?"
    // An armed button always shows its words, even an icon-only one: no doubt about the next click.
    property bool armed: false
    // When it was armed: the answer counts from half a second on (as in the power menu),
    // so a double click cannot arm and act at once.
    property real armedAt: 0
    readonly property string shownText: armed ? confirmText : text
    readonly property string shownVariant: armed ? "danger" : variant

    readonly property bool hovered: mouse.containsMouse
    readonly property bool down: mouse.pressed && mouse.containsMouse
    // A disabled accent button drops the accent: a faded accent disc reads as a selected tint, not off.
    readonly property bool accentOff: shownVariant === "accent" && !enabledState
    // The plain red on a danger wash was under 4:1, hence Colors.dangerOnSoft.
    readonly property color foreground: accentOff ? Colors.mutedText
        : shownVariant === "accent" ? Colors.accentFillText
        : shownVariant === "danger" ? Colors.dangerOnSoft : Colors.text

    activeFocusOnTab: focusOnTab && enabledState
    implicitHeight: compact ? Metrics.controlHeightSm : Metrics.controlHeight
    // A ghost button at a row's edge takes this back as a negative margin so its words line up.
    readonly property real sidePadding: compact ? Metrics.controlPaddingSm : Metrics.controlPadding
    implicitWidth: shownText.length ? row.implicitWidth + sidePadding * 2 : implicitHeight
    radius: Metrics.pillRadius(height)
    opacity: enabledState ? 1 : Effects.disabledOpacity
    color: accentOff ? Colors.surface2
        : shownVariant === "accent"
        ? (down ? Colors.accentFillPressed : hovered ? Colors.accentFillHover : Colors.accentFill)
        : shownVariant === "ghost"
            ? (down ? Colors.pressed : hovered ? Colors.hover : "transparent")
            : shownVariant === "danger"
                ? (down ? Colors.dangerSoftPressed : hovered ? Colors.dangerSoftHover : Colors.dangerSoft)
                : (down ? Colors.controlFillPressed : hovered ? Colors.controlFillHover : Colors.controlFill)
    scale: down ? Effects.pressScale : 1
    Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
    Behavior on scale { NumberAnimation { duration: Animations.move(Animations.press); easing.type: Animations.easing } }

    FocusRing { active: root.activeFocus; controlRadius: root.radius }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: Metrics.spaceSm
        ShellIcon {
            visible: root.icon.length > 0
            glyph: root.icon
            size: root.iconSize
            color: root.foreground
        }
        ShellText {
            visible: root.shownText.length > 0
            Layout.maximumWidth: Metrics.buttonTextMax
            text: root.shownText
            role: root.compact ? "small" : "body"
            color: root.foreground
        }
        ShellIcon {
            visible: root.trailingIcon.length > 0
            glyph: root.trailingIcon
            size: root.iconSize
            color: root.foreground
        }
    }

    // Every press goes through here, so the keyboard cannot skip a destructive button's question.
    function activate() {
        root.hideTip()
        // A disabled button can keep focus (its player went away), and keys would otherwise still act.
        if (!root.enabledState) return
        if (root.confirm && !root.armed) {
            root.armed = true
            root.armedAt = Date.now()
            disarm.restart()
            return
        }
        if (root.confirm && Date.now() - root.armedAt < Animations.confirmGuard) return
        root.disarmNow()
        root.clicked()
    }

    Keys.onReturnPressed: root.activate()
    Keys.onEnterPressed: root.activate()
    Keys.onSpacePressed: root.activate()

    Accessible.role: Accessible.Button
    Accessible.name: root.shownText || root.toolTip
    Accessible.onPressAction: root.activate()

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabledState
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activate()
        onEntered: tip.arm()
        onExited: tip.release()
    }

    // `tipLayer` stays a function because ToolTipTest drives it directly.
    ToolTipHost {
        id: tip
        anchorItem: root
        text: root.toolTip
    }
    function tipLayer() { return tip.findLayer() }
    function showTip() { tip.show() }
    function hideTip() { tip.release() }
    // Disarms when left alone, so a stale armed button cannot destroy on what looks like a first click.
    function disarmNow() {
        root.armed = false
        disarm.stop()
    }
    Timer {
        id: disarm
        interval: Animations.confirmTimeout
        onTriggered: root.armed = false
    }
    onVisibleChanged: if (!visible) root.disarmNow()
    onEnabledStateChanged: if (!enabledState) { tip.release(); root.disarmNow() }
    Component.onDestruction: root.hideTip()
}
