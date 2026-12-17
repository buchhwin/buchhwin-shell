import QtQuick
import qs.theme
import "ScrollLogic.js" as Logic

// Browser-like wheel and touchpad scrolling for one Flickable, declared inside
// it: `ScrollFeel { view: list }`. A WheelHandler cannot hand an unused event on.
MouseArea {
    id: feel

    required property Flickable view

    property real notch: Metrics.scrollNotch
    property real fingerFactor: Metrics.scrollFingerFactor
    // 0 jumps: Reduced and Off (Animations.scroll).
    property int duration: Animations.scroll
    property bool fling: Animations.motionEnabled
    property int flingDecay: Animations.scrollFling
    property real flingMax: Metrics.scrollFlingMax

    // For the "more below" hints: a position set from here never sets `moving`.
    readonly property bool scrolling: ticker.running || settle.running

    // z -1 under the content item: asked after the rows, before the Flickable.
    parent: view ? view.contentItem : null
    x: view ? view.contentX : 0
    y: view ? view.contentY : 0
    width: view ? view.width : 0
    height: view ? view.height : 0
    z: -1
    enabled: view !== null && view.interactive
    // Only the wheel: presses, drags and hover belong to the rows and the Flickable.
    acceptedButtons: Qt.NoButton

    // `last` is where this put the list, so a move from elsewhere (keys, a
    // drag) is noticed and wins.
    property var motions: ({
        y: { kind: "", from: 0, to: 0, start: 0, velocity: 0, last: 0 },
        x: { kind: "", from: 0, to: 0, start: 0, velocity: 0, last: 0 }
    })
    property var samples: ({ y: [], x: [] })
    // Latches a swipe to the view it started on, as a browser does: handed on
    // at the end, the Flickable would jump back to where the swipe began.
    property bool latched: false

    function now() { return Date.now() }

    function position(axis) { return axis === "y" ? view.contentY : view.contentX }
    function place(axis, value) {
        if (axis === "y") view.contentY = value
        else view.contentX = value
        motions[axis].last = position(axis)
    }
    function bounds(axis) {
        return axis === "y"
            ? Logic.range(view.originY, view.contentHeight, view.height, view.topMargin, view.bottomMargin)
            : Logic.range(view.originX, view.contentWidth, view.width, view.leftMargin, view.rightMargin)
    }
    // An automatic direction may be either; the bounds then decide.
    function flicks(axis) {
        const direction = view.flickableDirection
        if (direction === Flickable.AutoFlickDirection || direction === Flickable.AutoFlickIfNeeded) return true
        return (direction & (axis === "y" ? Flickable.VerticalFlick : Flickable.HorizontalFlick)) !== 0
    }

    function stop(axis) {
        motions[axis].kind = ""
    }
    function stopAll() {
        stop("y")
        stop("x")
        ticker.running = false
    }

    // "moved", "kept" (still gliding to where this asks: keep the wheel) or
    // "" (nowhere to go: hand it on).
    function wheelAxis(axis, angle) {
        if (angle === 0 || !flicks(axis)) return ""
        const motion = motions[axis]
        const range = bounds(axis)
        const here = position(axis)
        const delta = Logic.wheelPixels(angle, feel.notch)
        const gliding = motion.kind === "ease"
        const base = gliding ? motion.to : here
        if (!Logic.hasRoom(base, delta, range.low, range.high))
            return gliding && Logic.hasRoom(here, delta, range.low, range.high) ? "kept" : ""
        const to = Logic.clamp(base + delta, range.low, range.high)
        if (feel.duration <= 0) {
            stop(axis)
            place(axis, to)
            return "moved"
        }
        motion.kind = "ease"
        motion.from = here
        motion.to = to
        motion.start = now()
        motion.last = here
        ticker.running = true
        return "moved"
    }

    function fingerAxis(axis, pixels) {
        if (!flicks(axis)) return ""
        stop(axis)
        if (pixels === 0) return samples[axis].length > 0 ? "kept" : ""
        const range = bounds(axis)
        const here = position(axis)
        const delta = Logic.fingerPixels(pixels, feel.fingerFactor)
        if (!Logic.hasRoom(here, delta, range.low, range.high)) return ""
        place(axis, Logic.clamp(here + delta, range.low, range.high))
        samples[axis] = Logic.keepSamples(samples[axis], { t: now(), d: delta })
        return "moved"
    }

    function release(axis) {
        const velocity = feel.fling ? Logic.releaseVelocity(samples[axis], now(), feel.flingMax) : 0
        samples[axis] = []
        if (velocity === 0) return
        const motion = motions[axis]
        motion.kind = "fling"
        motion.from = position(axis)
        motion.velocity = velocity
        motion.start = now()
        motion.last = motion.from
        ticker.running = true
    }

    // Returns whether the event was used; the caller hands it on otherwise.
    function handle(event) {
        if (!view) return false
        const phase = event.phase
        // Begin and end are news for every list under the pointer, so never kept.
        if (phase === Qt.ScrollBegin) {
            stopAll()
            samples = { y: [], x: [] }
            latched = false
            return false
        }
        if (phase === Qt.ScrollEnd) {
            release("y")
            release("x")
            latched = false
            return false
        }
        // Touchpad events come in phases, wheel notches without; pixelDelta
        // cannot tell them apart, as Qt on Wayland fills it for a notch too.
        const finger = phase === Qt.ScrollUpdate || phase === Qt.ScrollMomentum
        const results = finger
            ? [fingerAxis("y", event.pixelDelta.y), fingerAxis("x", event.pixelDelta.x)]
            : [wheelAxis("y", event.angleDelta.y), wheelAxis("x", event.angleDelta.x)]
        const used = results.some(result => result.length > 0)
        if (used) settle.restart()
        // A swipe this view carried stays latched to it to the end.
        if (finger) {
            if (used) latched = true
            else if (latched) return true
        }
        return used
    }

    onWheel: event => { event.accepted = feel.handle(event) }

    // Nothing may keep moving a view that stopped taking input.
    onEnabledChanged: if (!enabled) stopAll()

    FrameAnimation {
        id: ticker
        running: false
        onTriggered: feel.step()
    }
    function step() {
        if (!view) {
            stopAll()
            return
        }
        const time = now()
        let busy = false
        for (const axis of ["y", "x"]) {
            const motion = motions[axis]
            if (!motion.kind) continue
            if (Math.abs(position(axis) - motion.last) > Logic.EPSILON) {
                stop(axis)
                continue
            }
            const elapsed = time - motion.start
            const range = bounds(axis)
            let next = motion.kind === "ease"
                ? Logic.easedAt(motion.from, motion.to, elapsed, feel.duration)
                : motion.from + Logic.flingOffset(motion.velocity, feel.flingDecay, elapsed)
            let done = motion.kind === "ease" ? elapsed >= feel.duration
                : Logic.flingDone(motion.velocity, feel.flingDecay, elapsed)
            // The end of the list stops a glide and a fling alike.
            const held = Logic.clamp(next, range.low, range.high)
            if (held !== next) done = true
            place(axis, held)
            if (done) stop(axis)
            else busy = true
        }
        if (!busy) ticker.running = false
    }

    // Outlasts the last event a little, so the hint does not blink between notches.
    Timer {
        id: settle
        interval: Math.max(Animations.hover, feel.duration)
    }
}
