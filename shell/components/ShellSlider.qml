import QtQuick
import qs.theme
import "WheelLogic.js" as Wheel

// One slider: a thick capsule whose fill is the value. `moved` fires while
// dragging, `released` at the end.
Item {
    id: root
    property real from: 0
    property real to: 1
    property real value: 0
    property bool enabledState: true
    // Opt-in tab order; a click already gives focus.
    property bool focusOnTab: true
    readonly property bool pressed: mouse.pressed
    property real liveValue: value
    // Where the fill starts; a value with a middle fills from there either way.
    property real origin: from
    signal moved(real value)
    signal released(real value)

    readonly property real ratio: to > from ? Math.max(0, Math.min(1, ((pressed ? liveValue : value) - from) / (to - from))) : 0
    readonly property real originRatio: to > from ? Math.max(0, Math.min(1, (origin - from) / (to - from))) : 0
    // The value springs, not the pixels, so a resize does not animate the knob;
    // under the finger it follows directly.
    property real shownRatio: ratio
    // Off for a value that creeps on by itself (playback position): the spring
    // would redraw the panel and its blur after every tick.
    property bool glide: true
    Behavior on shownRatio {
        enabled: Animations.motionEnabled && !root.pressed && root.glide
        SpringMotion { kind: "fast"; precision: 0.001 }
    }

    activeFocusOnTab: focusOnTab && enabledState
    // A key is a whole gesture, as a wheel step is: some callers apply on `moved`.
    function commit(target) {
        root.moved(target)
        root.released(target)
    }
    // A hundredth of the range per notch; NaN for no step.
    function wheelTarget(steps) {
        if (!steps) return NaN
        return Math.max(from, Math.min(to, value + steps * (to - from) / 100))
    }
    // A high-resolution wheel's partial notches add up to a whole step.
    property var wheelCarry: null
    // Returns whether the slider took the event; the rest goes on to ScrollFeel.
    // The wheel moves a focused slider or one under Ctrl, a touchpad swipe only under Ctrl.
    function wheel(event) {
        const answer = Wheel.sliderStep(root.wheelCarry, event.phase, event.angleDelta.y, event.pixelDelta.y,
                                        root.activeFocus, (event.modifiers & Qt.ControlModifier) !== 0)
        root.wheelCarry = answer.carry
        if (!answer.taken) return false
        const next = root.wheelTarget(answer.steps)
        if (!isNaN(next)) root.commit(next)
        return true
    }
    // Disabled, the keys go on to the panel.
    Keys.onLeftPressed: event => {
        if (enabledState) root.commit(Math.max(from, value - (to - from) / 100))
        else if (event) event.accepted = false
    }
    Keys.onRightPressed: event => {
        if (enabledState) root.commit(Math.min(to, value + (to - from) / 100))
        else if (event) event.accepted = false
    }
    // Up and Down are left to the panel, which moves between controls with them.
    Keys.onPressed: event => {
        if (!enabledState) return
        const span = to - from
        const target = event.key === Qt.Key_Home ? from
            : event.key === Qt.Key_End ? to
            : event.key === Qt.Key_PageUp ? Math.min(to, value + span / 5)
            : event.key === Qt.Key_PageDown ? Math.max(from, value - span / 5)
            : NaN
        if (isNaN(target)) return
        event.accepted = true
        root.commit(target)
    }
    // A screen reader otherwise announces only "slider, 40%"; rows hand their label over.
    property string accessibleName: ""
    Accessible.role: Accessible.Slider
    Accessible.name: root.accessibleName
    Accessible.description: Math.round(root.ratio * 100) + "%"
    // Not named `compact`: a tile's own `compact` would resolve to this one in bindings.
    property bool slim: false
    // The control center's bar: thick, its glyph inside at the start instead of a title.
    property bool large: false
    property string glyph: ""
    // The glyph as its own button (the volume's mute).
    property bool glyphClickable: false
    signal glyphClicked()
    // A value that is set but not in effect (a muted volume): the fill fades.
    property bool dimmed: false
    readonly property real trackHeight: large ? Metrics.sliderTrackLarge : slim ? Metrics.sliderTrackCompact : Metrics.sliderTrack
    implicitWidth: Metrics.sliderWidth
    implicitHeight: Math.max(trackHeight, Metrics.sliderHit)
    opacity: enabledState ? 1 : Effects.disabledOpacity

        // A level filling from the left keeps its round start even at 0.
    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: root.trackHeight
        // Flattened with the shell's corners, like the buttons beside it.
        radius: Metrics.pillRadius(height)
        color: mouse.containsMouse && root.enabledState ? Colors.trackHover : Colors.track
        Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }

        Rectangle {
            id: fill
            readonly property bool fromStart: root.originRatio <= 0
            readonly property real span: parent.width * Math.abs(root.shownRatio - root.originRatio)
            x: parent.width * Math.min(root.originRatio, root.shownRatio)
            width: fromStart ? Math.max(parent.height, span) : span
            height: parent.height
            radius: parent.radius
            color: mouse.containsMouse && root.enabledState ? Colors.accentFillHover : Colors.accentFill
            opacity: root.dimmed ? Effects.mutedOpacity : 1
            Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
            Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
        }

        // The fill is never narrower than the bar is tall, so it is always under the glyph.
        ShellIcon {
            id: glyphIcon
            visible: root.glyph.length > 0
            x: (parent.height - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            glyph: root.glyph
            size: Metrics.iconSm
            color: Colors.labelOn(fill.color)
        }

        // The value's end: a short upright stroke, longer while held.
        Rectangle {
            id: stroke
            width: Metrics.sliderStroke
            height: parent.height * (root.pressed ? 0.62 : 0.42)
            radius: Metrics.pillRadius(width)
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(parent.height / 2 - width / 2,
                        Math.min(parent.width - parent.height / 2 - width / 2,
                                 parent.width * root.shownRatio - (root.shownRatio >= root.originRatio ? parent.height / 2 : -parent.height / 2) - width / 2))
            color: Colors.labelOn(fill.color)
            // Not on a large bar: its fill's edge is the value.
            visible: !root.large
            opacity: Effects.mutedOpacity
            Behavior on height { NumberAnimation { duration: Animations.move(Animations.press); easing.type: Animations.easing } }
        }

        // The ring marks the slider the wheel will move.
        FocusRing { active: root.activeFocus; controlRadius: track.radius }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        anchors.topMargin: -Metrics.spaceXs
        anchors.bottomMargin: -Metrics.spaceXs
        hoverEnabled: true
        enabled: root.enabledState
        cursorShape: Qt.PointingHandCursor
        preventStealing: true

        function valueAt(x) {
            const ratio = Math.max(0, Math.min(1, (x - track.x) / Math.max(1, track.width)))
            return root.from + ratio * (root.to - root.from)
        }
        onPressed: event => {
            root.forceActiveFocus()
            root.liveValue = valueAt(event.x)
            root.moved(root.liveValue)
        }
        onPositionChanged: event => { if (pressed) { root.liveValue = valueAt(event.x); root.moved(root.liveValue) } }
        onReleased: root.released(root.liveValue)
        // Scrolling a page must not change sliders it passes over.
        onWheel: event => { event.accepted = root.wheel(event) }
    }

    // The glyph's own click, above the bar's.
    MouseArea {
        visible: root.glyphClickable && root.glyph.length > 0
        enabled: root.enabledState
        x: track.x
        y: track.y
        width: track.height
        height: track.height
        cursorShape: Qt.PointingHandCursor
        onClicked: root.glyphClicked()
    }
}
