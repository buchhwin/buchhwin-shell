.pragma library

// Minimal assertion helper for QML/JS unit tests run by tests/run-qml-test.sh.
var failures = []
var passed = 0

// JSON writes NaN and Infinity as null and drops undefined and functions (or
// writes them as null in a list), so T.eq(NaN, null), T.eq(f, undefined) and
// T.eq({ a: undefined }, {}) all passed. Those are marked first and written
// out by name. -0 stays 0: tests compare it with 0 on purpose. The mark is
// a NUL, which JSON escapes: only a string that holds one could look like a
// mark (a private-use character would be a glyph's - Nerd Fonts live there).
// JSON also writes an invalid Date as null (its toJSON runs before this sees
// it, so the holder's own value is read) and a Map or Set as {}: those are
// written out by name and contents too.
const MARK = "\u0000"
function marked(key, value) {
    const raw = this[key]
    if (raw instanceof Date && isNaN(raw.getTime())) return MARK + "Invalid Date"
    if (raw instanceof Map) return [MARK + "Map"].concat(Array.from(raw.entries()))
    if (raw instanceof Set) return [MARK + "Set"].concat(Array.from(raw.values()))
    if (value === undefined) return MARK + "undefined"
    if (typeof value === "function") return MARK + "function"
    if (typeof value === "number" && !isFinite(value)) return MARK + String(value)
    return value
}

function format(value) {
    try {
        return JSON.stringify(value, marked).replace(/"\\u0000([^"]*)"/g, "$1")
    } catch (error) {
        return String(value)
    }
}

// Whether two values are the same to eq, without counting an assertion.
function same(actual, expected) {
    return format(actual) === format(expected)
}

function ok(condition, message) {
    if (condition) passed += 1
    else failures.push(message)
}

function eq(actual, expected, message) {
    ok(same(actual, expected), message + ": expected " + format(expected) + ", got " + format(actual))
}

function near(actual, expected, message, epsilon) {
    const limit = epsilon === undefined ? 1e-9 : epsilon
    ok(typeof actual === "number" && Math.abs(actual - expected) <= limit,
       message + ": expected ~" + expected + ", got " + format(actual))
}

// The function under test refusing its input: a TypeError or ReferenceError is
// a renamed or missing function (or a slip inside it), not that refusal.
function throwsError(callback, message) {
    try {
        callback()
        failures.push(message + ": expected an error")
    } catch (error) {
        if (error instanceof TypeError || error instanceof ReferenceError)
            failures.push(message + ": expected a refusal, got " + error.name + ": " + error.message)
        else passed += 1
    }
}

// Asks `pred` every 20 ms until it holds or `timeoutMs` (3000) passed, then
// calls done(held): for a step that needs something loaded, where a fixed
// delay is too short on a busy machine. `parent` owns the Timer it polls with.
function waitUntil(parent, pred, timeoutMs, done) {
    const timer = Qt.createQmlObject("import QtQuick; Timer { interval: 20; repeat: true }", parent)
    let left = Math.ceil((timeoutMs || 3000) / 20)
    const held = () => { try { return !!pred() } catch (error) { return false } }
    timer.triggered.connect(() => {
        const now = held()
        if (!now && --left > 0) return
        timer.stop()
        timer.destroy()
        done(now)
    })
    timer.start()
}

// A part of a test this machine cannot run (a program not installed): named in
// the log, and scripts/test.sh lists it with the skipped sections.
function skip(name, reason) {
    console.info("SKIPPED " + name + ": " + reason)
}

// A test that asserted nothing has not passed: its checks sat in a loop over an
// empty list or on a path that never ran.
function finish(name) {
    if (!failures.length && passed === 0) failures.push("no assertion ran")
    for (const failure of failures) console.info("FAIL " + name + ": " + failure)
    if (failures.length) console.info("TESTS FAILED " + name + " (" + failures.length + " failed, " + passed + " passed)")
    else console.info("TESTS PASSED " + name + " (" + passed + " assertions)")
}
