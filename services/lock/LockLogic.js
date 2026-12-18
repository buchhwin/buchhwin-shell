.pragma library

// Lock screen helpers (shell/lock/). Unit tested in tests/qml/LockTest.qml.

// What to do when a PAM conversation ends. PamResult values are passed in so the logic stays
// independent of the QML enum.
// unlock  – authenticated
// retry   – rejected: clear and start a new conversation
// message – show `text`, restart after a pause
// A rejected password only shakes; only a lockout keeps a message, as a shake cannot explain a wait:
// `notice`, what a lockout module said during the attempt (`lockoutNotice`). PAM's own MaxTries is
// over with the conversation - the next one starts a moment later - so it is a plain retry, without
// the hourglass a timed lockout shows.
function afterPam(result, results, notice) {
    if (result === results.Success) return { action: "unlock", text: "", shake: false }
    if (notice) return { action: "message", text: String(notice), shake: true }
    return { action: "retry", text: "", shake: true }
}

// The pause before the next conversation, after `quiet` conversations in a row that ended without
// asking anything (no prompt: a missing PAM file, a module that keeps failing at once, a lockout):
// 1 s after one that asked, then 2, 4, 8 … up to 30 s, so a stack that can only fail does not run
// a conversation every second. A submit starts one at once whatever the pause.
var RESTART_DELAY = 1000
var RESTART_DELAY_MAX = 30000

function restartDelay(quiet) {
    var count = Math.max(0, Math.floor(Number(quiet) || 0))
    return count <= 1 ? RESTART_DELAY : Math.min(RESTART_DELAY_MAX, RESTART_DELAY * Math.pow(2, count - 1))
}

// pam_faillock answers a locked account with "The account is locked …" and "(9 minutes left to
// unlock)", then fails like a wrong password. Those messages are kept; anything else PAM says is not.
function lockoutNotice(messages) {
    return (messages || []).map(function (m) { return String(m).trim() })
        .filter(function (m) { return /lock/i.test(m) }).join(" ")
}

// A locked account's minutes out of what PAM said (lockoutNotice): the number, 0 for a lockout
// without one, -1 for anything else. The lock notch draws it as its one figure.
function lockoutMinutes(status) {
    var text = String(status || "")
    // "locked", never "unlock": the key's refusal says that word.
    if (!/\blocked\b|too many attempts|minutes?\s+left/i.test(text)) return -1
    var found = /(\d+)\s+minutes?\s+left/i.exec(text)
    return found ? Number(found[1]) : 0
}

// The minutes still left of a lockout: `minutes` as PAM said them (pam_faillock rounds up), `since`
// when it said so and `now` the current time, in ms. The lockout ends `minutes` after `since`; the
// figure is the minutes to that end, rounded up as PAM's, never more than said and never below 0.
// -1 and 0 stay as they are.
function lockoutLeft(minutes, since, now) {
    if (!(minutes > 0)) return minutes
    var left = Math.ceil((lockoutEnd(minutes, since) - Number(now)) / 60000)
    if (!isFinite(left)) return minutes
    return Math.max(0, Math.min(minutes, left))
}

// When a lockout of `minutes` said at `since` (ms) ends, in ms; NaN for none.
function lockoutEnd(minutes, since) {
    return minutes > 0 ? Number(since) + minutes * 60000 : NaN
}

// What a key adds to the password: its text without control characters (Delete's "\x7f", Ctrl+letter's
// C0 codes, C1 0x80-0x9f), which nobody means to type.
function typedText(text) {
    return Array.from(String(text || "")).filter(function (c) {
        var code = c.codePointAt(0)
        return code >= 32 && !(code >= 127 && code <= 159)
    }).join("")
}

// The typed password is drawn on one screen only (all lock surfaces share one buffer and one PAM
// conversation): the one whose surface has the keyboard. Follows the surfaces as they gain the keyboard
// or receive a key (`gained` true for both); losing it moves nothing, so a moment without a holder
// neither hides the dots nor spreads them to every screen.
function inputScreenAfter(current, screenName, gained) {
    var name = String(screenName || "")
    return gained === true && name.length ? name : String(current || "")
}

// Whether `screenName` draws the field (open notch, dots, submit arrow, shake, message). Exactly one
// screen does: the keyboard's (`inputScreen`); until one reported it, or once it is gone (`screens`),
// the first screen stands in, so there is never a lock screen without a field.
function showsInput(screenName, inputScreen, screens) {
    var name = String(screenName || "")
    var names = Array.isArray(screens) ? screens.map(function (s) { return String(s || "") }).filter(function (s) { return s.length > 0 }) : []
    var input = String(inputScreen || "")
    if (input.length && (!names.length || names.indexOf(input) >= 0)) return name === input
    return !names.length || name === names[0]
}

// The clock's size for its cell: the digits fill it by its height, never wider than the cell.
function clockSize(cellWidth, cellHeight) {
    var w = Math.max(0, Number(cellWidth) || 0)
    var h = Math.max(0, Number(cellHeight) || 0)
    return Math.max(1, Math.round(Math.min(h * 0.72, w * 0.3)))
}

// Caps Lock from `hyprctl -j devices`, on any keyboard.
function keyboardState(json) {
    var data
    try { data = typeof json === "string" ? JSON.parse(json) : json } catch (error) { return { capsLock: false } }
    var keyboards = data && Array.isArray(data.keyboards) ? data.keyboards : []
    return { capsLock: keyboards.some(function (k) { return k.capsLock === true }) }
}

// The lock screen's own process: lock.qml names itself with `//@ pragma ShellId buchhwin-shell-lock`
// (LockTest checks that the two agree). The session's services stay inert in this process (a second
// IdleService there would act on the lid and the panel); the lock only displays.
var LOCK_SHELL_ID = "buchhwin-shell-lock"

// The shell id of this process: from the Quickshell singleton, or an id as such. `Quickshell.shellId`
// came with Quickshell 0.3; Fedora's 0.2.1 lacks it, so there it is read from the cache directory
// (`…/quickshell/by-shell/<id>`; lock.qml and shell.qml set no CacheDir pragma).
function shellIdOf(shell) {
    if (shell === undefined || shell === null || typeof shell !== "object") return String(shell || "")
    if (shell.shellId !== undefined) return String(shell.shellId || "")
    var match = /\/by-shell\/([^/]+)\/*$/.exec(String(shell.cacheDir || ""))
    return match ? match[1] : ""
}

function lockProcess(shell) {
    return shellIdOf(shell) === LOCK_SHELL_ID
}

// Whether the shell runs in the desktop's own session rather than a test or a probe
// (IdleService.realSession, BluetoothService.agentAllowed): not nested, and its config home is the
// session's - BUCHHWIN_CONFIG_HOME, which the session entry exports, else ~/.config. A sandbox with
// a config home of its own stays away from the host's sleep, lid and pairing agent; a custom
// XDG_CONFIG_HOME the session itself was given does not, nor does a trailing slash. `env` reads a
// variable (Quickshell.env), "" or undefined when unset.
function sessionIsReal(env) {
    if (env("BUCHHWIN_NESTED") === "1") return false
    var strip = function (text) { return String(text || "").replace(/\/+$/, "") }
    var config = strip(env("XDG_CONFIG_HOME"))
    if (!config.length) return true
    var session = strip(env("BUCHHWIN_CONFIG_HOME"))
    return config === (session.length ? session : strip(env("HOME")) + "/.config")
}

// The test hooks (PAM fixture, lid override, preview windows instead of a session lock) need more
// than BUCHHWIN_NESTED=1, which can leak into a real session: a lock with test-permit would accept any
// password. The lock directory says who started it: scripts/session-action.sh names it `…/lock` for
// the real session and `…/lock-nested` for a nested one, and anything else (or none) refuses the hooks.
// A lock started by hand for nested screenshots passes BUCHHWIN_LOCK_DIR=…/lock-nested.
function testHooksAllowed(nested, lockDir) {
    if (nested !== true) return false
    return /\/lock-nested\/?$/.test(String(lockDir || ""))
}

// What the lock screen's marker (`locked` in its directory) says to the desktop shell
// (LockStateService). The lock writes the compositor's instance signature into it once locked and
// removes it on unlock; another compositor's marker is a crash's leftover and says nothing. An empty
// marker (read mid-write) or "1" counts as locked, as does any marker when the reader knows no
// signature of its own. Unit tested.
function markerLocked(text, signature) {
    var written = String(text === undefined || text === null ? "" : text).trim()
    var own = String(signature || "")
    if (!written.length || written === "1" || !own.length) return true
    return written === own
}

// Only nested test sessions may use the test PAM services (tests/fixtures/pam).
// `hooks` is testHooksAllowed. test-key-absent stands in for a main service too: a stack
// that fails without asking anything (LockScreenTest).
var TEST_SERVICES = ["test-permit", "test-deny", "test-fingerprint", "test-password", "test-fingerprint-late", "test-key-absent"]

function pamService(hooks, requested) {
    if (hooks === true && TEST_SERVICES.indexOf(requested) >= 0) return requested
    return "buchhwin-lock"
}

// Service for a password-only conversation, without pam_fprintd: used when the password is
// submitted while the fingerprint reader still blocks the prompt. `installed`:
// /etc/pam.d/buchhwin-lock-password exists, else the main service is kept. The nested fixture
// test-fingerprint pairs with test-permit, and test-fingerprint-late with test-password.
function passwordService(service, installed) {
    if (service === "buchhwin-lock") return installed ? "buchhwin-lock-password" : "buchhwin-lock"
    if (service === "test-fingerprint") return "test-permit"
    if (service === "test-fingerprint-late") return "test-password"
    return service
}

// A password submitted before the conversation said anything waits to be asked for (`pending`). If
// the reader then announces itself instead, pam_fprintd would wait 30 s for a finger first, so the
// password goes the password-only way at once - when there is such a service.
function passwordInstead(stage, pending, service, passwordOnlyService) {
    return stage === true && pending === true && passwordOnlyService !== service
}

// Fingerprint unlock mode (setting lock.fingerprint): "auto" offers the reader only while the lid is
// open (closed on a dock, the sensor is out of reach), "on" always, "off" never. Unknown = "auto".
var FINGERPRINT_MODES = ["auto", "on", "off"]

function fingerprintEnabled(mode, lidClosed) {
    if (mode === "off") return false
    if (mode === "on") return true
    return lidClosed !== true
}

// `busctl get-property org.freedesktop.UPower … LidIsClosed` prints "b true" or
// "b false". Errors, timeouts and missing UPower count as an open lid.
function parseLidClosed(output, exitCode) {
    return exitCode === 0 && /^b\s+true$/.test(String(output || "").trim())
}

// Nested test hook BUCHHWIN_LOCK_LID_CLOSED=1|0: true/false, otherwise null
// (read UPower). Ignored without the test hooks (`hooks`, testHooksAllowed).
function lidOverride(hooks, value) {
    if (hooks !== true) return null
    if (value === "1") return true
    if (value === "0") return false
    return null
}

// Whether the next conversation starts on the password-only service: when the
// fingerprint is disabled and that service differs from the main one (without
// /etc/pam.d/buchhwin-lock-password the main service stays).
function startPasswordOnly(fingerprintOn, service, passwordOnlyService) {
    return !fingerprintOn && passwordOnlyService !== service
}

// System services live in /etc/pam.d, test services in tests/fixtures/pam.
function systemService(service) {
    return service === "buchhwin-lock" || service === "buchhwin-lock-password" || service === "buchhwin-lock-key"
}

// Security key unlock (setting lock.securityKey): "auto" asks a plugged-in
// key first, "off" never. Unknown modes count as "auto".
var SECURITY_KEY_MODES = ["auto", "off"]
// The nested fixtures for the key's conversation: test-key asks a PIN
// ("lock-test-pin") and a touch, test-key-absent ends at once, as pam_u2f
// does without a key, and test-key-error ends as a system error.
var KEY_TEST_SERVICES = ["test-key", "test-key-absent", "test-key-error"]

// The key's own service (pam_u2f, session/pam/buchhwin-lock-key) or "": off,
// not installed by scripts/security-key.py, or a test lock without a key
// fixture. `requested` counts only with the test hooks.
function keyService(hooks, requested, installed, mode) {
    if (mode === "off") return ""
    if (hooks === true) return KEY_TEST_SERVICES.indexOf(requested) >= 0 ? requested : ""
    return installed === true ? "buchhwin-lock-key" : ""
}

// The lock never spends the key's last PIN tries: at 0 its FIDO part must be reset, which removes its
// other sign-ins too. It asks a key only while it has more than KEY_MIN_TRIES left, and after
// KEY_MAX_WRONG PINs that did not unlock it asks no key until the next lock.
var KEY_MIN_TRIES = 3
var KEY_MAX_WRONG = 2
// A test lock's key (keyPinsHook unset): plenty of tries.
var KEY_TEST_PINS = '{"ok": true, "fido2Token": true, "pins": [{"set": true, "retries": 8}]}'

// The plugged keys' PIN tries from `scripts/security-key.py pins` (its last
// line), read without the PIN:
//   ok      – every key with a PIN has more than KEY_MIN_TRIES left
//   few     – one has KEY_MIN_TRIES or fewer
//   none    – no key plugged in (pam_u2f would end at once)
//   unknown – the tries could not be read: no fido2-token, no answer, a key
//             with a PIN that did not say its tries
// `retries`: the smallest count read, -1 without one. A key without a PIN
// counts for nothing: pam_u2f (pinverification=1) refuses it unasked.
function keyTries(text) {
    var unknown = { state: "unknown", retries: -1 }
    var answer = null
    try {
        answer = JSON.parse(String(text || "").trim().split("\n").pop() || "null")
    } catch (error) {
        return unknown
    }
    if (!answer || answer.ok !== true || answer.fido2Token !== true || !Array.isArray(answer.pins)) return unknown
    if (!answer.pins.length) return { state: "none", retries: -1 }
    var least = -1
    for (var i = 0; i < answer.pins.length; ++i) {
        var pin = answer.pins[i]
        if (!pin || typeof pin !== "object") return unknown
        var counted = typeof pin.retries === "number" && isFinite(pin.retries) && pin.retries >= 0
        if (!counted && pin.set === false) continue
        if (!counted) return unknown
        least = least < 0 ? pin.retries : Math.min(least, pin.retries)
    }
    return { state: least >= 0 && least <= KEY_MIN_TRIES ? "few" : "ok", retries: least }
}

// The tries after a PIN that did not unlock: one fewer. A missing touch after
// the right PIN ends the same way and is counted too - the safe side.
function keyTriesAfterWrong(tries) {
    if (!tries || typeof tries.retries !== "number" || tries.retries < 0) return tries
    var left = Math.max(0, tries.retries - 1)
    return { state: left <= KEY_MIN_TRIES ? "few" : "ok", retries: left }
}

// Why the lock asks no key now, or "" while it may: `tries` from keyTries
// (null before the first read), `wrong` the PINs this lock gave the key that
// did not unlock.
//   wrong   – KEY_MAX_WRONG of them: no key until the next lock
//   few     – the key has KEY_MIN_TRIES or fewer left
//   unknown – its tries could not be read
//   reading – not read yet
function keyPause(tries, wrong) {
    if (wrong >= KEY_MAX_WRONG) return "wrong"
    if (!tries) return "reading"
    if (tries.state === "few" || tries.state === "unknown") return tries.state
    return ""
}

// Whether a pause holds the key back for this lock (its switch shows held): a reason from
// keyPause, not "reading", which is no reason yet.
function keyHeld(reason) {
    return reason === "wrong" || reason === "few" || reason === "unknown"
}

// Whether a start begins with the key's conversation: there is one, the lock
// has not used its turn (the first start, or a click on "Use security key"),
// no password is waiting to be checked - a password already sent never
// meets the key's PIN prompt - and a plugged key has tries to spare
// (keyTries "ok", keyPause "").
function startsWithKey(service, turn, pending, tries, wrong) {
    return String(service || "").length > 0 && turn === true && pending !== true
        && !!tries && tries.state === "ok" && keyPause(tries, wrong) === ""
}

// A message of the key's conversation. pam_u2f asks for the PIN only once it
// found a key holding one of the user's credentials ("Please enter the PIN:
// ", the one prompt in that service), then says "Please touch the FIDO
// authenticator." (cue).
//   pin   – the PIN is asked
//   touch – the key waits for a touch
//   ""    – anything else
function keyEvent(message, responseRequired) {
    if (responseRequired === true) return "pin"
    return /touch|authenticator|security key/i.test(String(message || "")) ? "touch" : ""
}

// What the end of the key's conversation leads to.
//   unlock  – the key took
//   next    – it asked nothing (no key plugged in): the usual start, at once
//   refused – the PIN was asked and the key said no (a wrong PIN, no touch):
//             a sign, then the usual start a moment later
// `alert`: the glyph turns to the warning colour - for a refusal, and for "no key" when the user
// asked for the key (`manual`); a key that is simply not plugged in at the start says nothing.
function afterKey(success, asked, manual) {
    if (success === true) return { action: "unlock", alert: false }
    if (asked === true) return { action: "refused", alert: true }
    return { action: "next", alert: manual === true }
}

// Classifies a PAM message from pam_fprintd (sent without a response).
//   prompt   – "Place your finger on …", "Swipe your finger across …"
//   retry    – bad scan, "… try again"
//   mismatch – "Failed to match fingerprint" (the reader keeps trying)
//   ended    – timeout or reader error; the password prompt follows
//   ""       – not a fingerprint message
// `inStage`: a fingerprint message came before (generic errors then count).
function fingerprintEvent(message, isError, responseRequired, inStage) {
    if (responseRequired) return ""
    var text = String(message || "").trim()
    if (!text.length) return ""
    if (/failed to match fingerprint/i.test(text)) return "mismatch"
    if (/verification timed out/i.test(text)) return "ended"
    if (/fprintd|finger verification/i.test(text)) return "ended"
    if (/\bagain\b|too (short|fast)|not centered/i.test(text) && /finger|swipe|scan|reader|sensor/i.test(text)) return "retry"
    if (/^(place|swipe|touch|put) your .*(finger|thumb)/i.test(text)) return "prompt"
    if (inStage && isError) return "ended"
    return ""
}
