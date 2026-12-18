.pragma library

// The lid's decisions beyond its own switch (IdleService): a dock coming or going with the lid
// shut, an undock seen while the screens were off for idleness, and a wake with the lid still
// shut. What the lid action itself does is DisplayLogic.lidClose.

// What a dock change does with the lid shut (IdleService.onDockedChanged):
//   "panel" – docked: the laptop panel goes off, nothing suspends
//   "apply" – undocked: the lid action, as if the lid had just closed
//   "wait"  – undocked while the screens are off for idleness: some docks drop their screens
//             then, so it waits for a sign the laptop really left (undockSettles)
//   ""      – the lid is open: nothing
function dockChange(lidShut, docked, screenOff) {
    if (lidShut !== true) return ""
    if (docked === true) return "panel"
    return screenOff === true ? "wait" : "apply"
}

// Whether an undock seen while the screens were off turned out real, so the lid action applies
// after all: on "battery", the charger went too (the dock's power is gone); on "screens", the
// screens came back and a moment later there is still no dock. Only while the lid is still shut
// and nothing docked again. `state`: { lidShut, docked, onBattery, screenOff }.
function undockSettles(event, state) {
    const now = state || {}
    if (now.lidShut !== true || now.docked === true) return false
    if (event === "battery") return now.onBattery === true
    if (event === "screens") return now.screenOff !== true
    return false
}

// After a resume: whether the lid's sleep applies again. The lid was shut when it slept and is
// still shut now (`closedNow`, UPower's LidIsClosed read after the wake): a wake in a bag from
// USB, Bluetooth or the charger, which no lid edge reports. `steps` from DisplayLogic.lidClose.
function resumeSleeps(lidShut, closedNow, steps) {
    return lidShut === true && closedNow === true && !!(steps && steps.suspend)
}
