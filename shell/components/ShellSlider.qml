import QtQuick
import qs.theme
import "WheelLogic.js" as Wheel

// One slider: a thick capsule whose fill is the value (round 20, after
// Nothing OS; `slim` in Settings rows).
// value is normalized from `from` to `to`; `moved` fires while dragging so
// services can apply the value (they debounce if needed).
Item {
    id: root
    property real from: 0
    property real to: 1
    property real value: 0
    property bool enabledState: true
    // Opt-in keyboard focus, like the other controls. The slider already takes
    // focus from a click (that is what the wheel rule reads), so this only adds
    // it to the tab order.
    property bool focusOnTab: true
    readonly property bool pressed: mouse.pressed
    property real liveValue: value
    // Where the fill starts. `from` fills from the left end, as a level does;
    // a value with a middle (pointer speed from slow through 0 to fast) sets
    // its middle, and the fill runs from there to the knob on either side.
    property real origin: from
    signal moved(real value)
    signal released(real value)

    readonly property real ratio: to > from ? Math.max(0, Math.min(1, ((pressed ? liveValue : value) - from) / (to - from))) : 0
    readonly property real originRatio: to > from ? Math.max(0, Math.min(1, (origin - from) / (to - from))) : 0
    // What is drawn. The *value* springs, not the pixels: animating the fill's
    // width and the knob's x also animated every resize of the slider, so a
    // page that relaid itself left knobs gliding after the track. Under the
    // finger it follows directly, or the spring would fight the hand.
    property real shownRatio: ratio
    // `false` for a value that only ever creeps on by itself (a track's
    // position, a second at a time): the spring ran for ~180 ms after every
    // tick to move the knob under two pixels, which redrew the panel - and
    // the blur behind it - for a sixth of every second of playback.
    property bool glide: true
    Behavior on shownRatio {
        enabled: Animations.motionEnabled && !root.pressed && root.glide
        SpringMotion { kind: "fast"; precision: 0.001 }
    }

    activeFocusOnTab: focusOnTab && enabledState
    // A key is a whole gesture: `moved` and then `released`, as a wheel step
    // is. Only `released` used to come, and the volume and brightness
    // sliders, which apply on `moved`, did nothing at all - while the key
    // was still taken, so it did not move on either.
    function commit(target) {
        root.moved(target)
        root.released(target)
    }
    // Where `steps` wheel steps take the value: a hundredth of the range each,
    // the way the wheel turned, and no further than either end. NaN for no
    // step at all.
    function wheelTarget(steps) {
        if (!steps) return NaN
        // A hundredth per notch, as the arrows (round 20: 5 % was too coarse).
        return Math.max(from, Math.min(to, value + steps * (to - from) / 100))
    }
    // What the events of one turn of the wheel left over: a step is a notch
    // of it, however finely the wheel slices it (WheelLogic.js). One step per
    // event made a high-resolution wheel's eighth of a notch a whole step.
    property var wheelCarry: null
    // One wheel event, from the MouseArea below or from a test with a plain
    // object of the same fields. Returns whether the slider took it; what it
    // did not take goes on to the list around it (ScrollFeel). The rule is
    // WheelLogic.sliderStep: the wheel moves a slider that has the focus or
    // one under Ctrl, and a touchpad swipe only under Ctrl - a swipe over a
    // focused slider took every one of its 12 to 41 updates as a step and
    // ran the volume to an end; it scrolls the page now. Qt starts and ends a
    // swipe with an event that turned nothing (ScrollBegin, ScrollEnd); those
    // are always handed on, and reading them as "down" once moved a focused
    // slider a step at each end of the swipe.
    function wheel(event) {
        const answer = Wheel.sliderStep(root.wheelCarry, event.phase, event.angleDelta.y, event.pixelDelta.y,
                                        root.activeFocus, (event.modifiers & Qt.ControlModifier) !== 0)
        root.wheelCarry = answer.carry
        if (!answer.taken) return false
        const next = root.wheelTarget(answer.steps)
        if (!isNaN(next)) root.commit(next)
        return true
    }
    // Disabled, the keys are not the slider's: they go on to the panel.
    // An arrow is a hundredth of the range (round 20: a twentieth, 5 %, was
    // too coarse for a volume); Page Up/Down keep the big steps.
    Keys.onLeftPressed: event => {
        if (enabledState) root.commit(Math.max(from, value - (to - from) / 100))
        else if (event) event.accepted = false
    }
    Keys.onRightPressed: event => {
        if (enabledState) root.commit(Math.min(to, value + (to - from) / 100))
        else if (event) event.accepted = false
    }
    // Up and Down are left to the panel, which moves between controls with
    // them; the bigger steps and the ends are here.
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
    // Named by the row it sits in (SettingRow and ListRow hand their label
    // over) or by the caller - a slider anywhere else ("Output volume",
    // "Brightness") says what it moves here, or a screen reader announces
    // "slider, 40%" and nothing more. The value is the item's own `value`,
    // which Qt's slider role reads; the text says it as a share of the range.
    property string accessibleName: ""
    Accessible.role: Accessible.Slider
    Accessible.name: root.accessibleName
    Accessible.description: Math.round(root.ratio * 100) + "%"
    // The thinner capsule, for a slider in a Settings row. Not `compact`: a
    // tile's own `compact` read in a slider's bindings found this one, and
    // the control center's brightness drew both of its forms (round 20).
    property bool slim: false
    // The control center's bar (round 24): thick, with its glyph inside at
    // the start, where the fill always is - the glyph says what the bar moves,
    // so no title or figure stands beside it.
    property bool large: false
    property string glyph: ""
    // The glyph as a button of its own (the volume's mute): a click on it is
    // `glyphClicked`, not a value.
    property bool glyphClickable: false
    signal glyphClicked()
    // A value that is set but not in effect (a muted volume): the fill fades.
    property bool dimmed: false
    readonly property real trackHeight: large ? Metrics.sliderTrackLarge : slim ? Metrics.sliderTrackCompact : Metrics.sliderTrack
    implicitWidth: Metrics.sliderWidth
    implicitHeight: Math.max(trackHeight, Metrics.sliderHit)
    opacity: enabledState ? 1 : Effects.disabledOpacity

    // One capsule: the track is the whole range, the fill the value. A level
    // filling from the left end keeps its round start even at 0, so the
    // capsule never looks empty and broken; a value with a middle fills from
    // there to the value on either side.
    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: root.trackHeight
        // Flattened with the shell's corners as the buttons and toggles
        // beside it are (Metrics.pillRadius; round 22: a full capsule next to
        // rounded rectangles at a small corner setting).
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

        // The glyph inside the start of the bar, in the fill's label ink: the
        // fill never starts narrower than the bar is tall, so it is always
        // under the glyph.
        ShellIcon {
            id: glyphIcon
            visible: root.glyph.length > 0
            x: (parent.height - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            glyph: root.glyph
            size: Metrics.iconSm
            color: Colors.labelOn(fill.color)
        }

        // The value's end: a short upright stroke inside the fill, in the
        // fill's own label ink. Longer while held.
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
            // Not over the glyph at the start of a large bar.
            visible: !glyphIcon.visible || x > parent.height
            opacity: Effects.mutedOpacity
            Behavior on height { NumberAnimation { duration: Animations.move(Animations.press); easing.type: Animations.easing } }
        }

        // The track carries the focus ring: it marks the slider the wheel
        // will move.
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
        // Scrolling a page must not change sliders it passes over: what the
        // slider does not take (`wheel` above) goes on to the scrolling view.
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
