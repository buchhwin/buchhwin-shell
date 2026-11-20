.pragma library

// When the wall clock jumped (services/WallClock.qml). Qt's timers run on the
// monotonic clock, which stands still while the machine sleeps; the wall
// clock does not. Two ticks of a timer `intervalMs` apart are that far apart
// on the monotonic clock, so a wall clock that moved much more (a suspend in
// between) or much less (the time set back) has jumped. Half a step of slack,
// and at least 5 s, so a busy moment or an NTP nudge is no jump.
function jumped(previousMs, nowMs, intervalMs) {
    const slack = Math.max(5000, intervalMs / 2)
    return Math.abs((nowMs - previousMs) - intervalMs) > slack
}

// The same for the ticks of a minute clock (WallClock.minute): they come at
// most `stepMs` apart on the monotonic clock, the first after a start or a
// re-arm sooner, so only a wall clock that moved more than a step and the
// slack, or went back by more than the slack, has jumped. A clock set back
// by less than that is a minute clock's own business.
function tickJumped(previousMs, nowMs, stepMs) {
    const slack = Math.max(5000, stepMs / 2)
    const moved = nowMs - previousMs
    return moved > stepMs + slack || moved < -slack
}
