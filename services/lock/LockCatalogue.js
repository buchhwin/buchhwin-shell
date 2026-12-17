.pragma library
.import "../arrange/FitLogic.js" as Fit

// What the lock screen can show above its login block; the stored list says which.
// Its own table rather than the control center's or the dashboard's: "clock" here is the lock
// screen's clock, not a pill or a card. **Nothing here is interactive**: a control on a lock screen
// is a way around it. A layout file clamps every cell to six `Metrics.lockGridUnit` rows, so nothing
// may start above six.
var catalogue = [
    { type: "clock", w: 2, h: 5, minW: 2, minH: 2 },
    { type: "date", w: 2, h: 1 }
]

function entry(type) {
    return catalogue.find(item => item.type === String(type || "")) || null
}

// Where an item begins (LayoutLogic.defaultLock); a stored list carries its
// own sizes.
function size(type) {
    const found = entry(type)
    return found ? { w: found.w, h: found.h } : { w: 1, h: 1 }
}

// The smallest cell an item is worth.
function minSize(type) {
    return Fit.minSize(entry(type))
}

function isKnown(type) {
    return entry(type) !== null
}
