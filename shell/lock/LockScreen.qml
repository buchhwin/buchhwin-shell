import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import QtQuick
import qs.theme
import qs.services
import "../../services/lock/LockLogic.js" as Logic
import "../../services/LayoutLogic.js" as LayoutLogic

// Session lock, run as its own process (lock.qml, started by
// scripts/session-action.sh in a systemd unit): ext-session-lock through
// WlSessionLock with one surface per screen, one PAM conversation and one
// password shared by all screens; only the screen whose surface has the
// keyboard draws the field, in its notch (`inputScreen`, LockNotch). If this process dies the
// compositor keeps the session locked and the unit restarts it
// (misc:allow_session_lock_restore).
Scope {
    id: root

    // What the environment asks for. Properties rather than constants, so
    // that tests/qml/LockScreenTest.qml can drive this screen with the PAM
    // fixtures offscreen; lock.qml sets none of them.
    property bool nested: Quickshell.env("BUCHHWIN_NESTED") === "1"
    property string dir: Quickshell.env("BUCHHWIN_LOCK_DIR") || ""
    property string requestedService: Quickshell.env("BUCHHWIN_LOCK_PAM_SERVICE") || ""
    property string requestedKeyService: Quickshell.env("BUCHHWIN_LOCK_KEY_SERVICE") || ""
    property string lidHook: Quickshell.env("BUCHHWIN_LOCK_LID_CLOSED") || ""
    property bool previewWanted: Quickshell.env("BUCHHWIN_LOCK_PREVIEW") === "1"
    // false: no session lock, for the test - a test locks nothing.
    property bool surfaces: true
    // false: the process goes on after an unlock, for a test that unlocks
    // several screens in turn (LockKeyTest).
    property bool quitOnUnlock: true
    // The fixtures, the lid override and the preview need a nested session
    // the lock directory confirms (LockLogic.testHooksAllowed).
    readonly property bool testHooks: Logic.testHooksAllowed(nested, dir)
    // Nested test sessions can render the face in normal windows (screenshots).
    readonly property bool preview: testHooks && previewWanted
    readonly property string user: Quickshell.env("USER") || Quickshell.env("LOGNAME") || ""

    // The arrangement above the login block, read straight from the layout file. **Read,
    // never written.** LayoutService is the shell's, and loading it here would make a
    // second writer of one file in a second process. A FileView and the pure sanitizer are
    // all that is needed.
    property var lockItems: LayoutLogic.lockItems(LayoutLogic.defaultLock())
    FileView {
        path: Paths.configDir + "/layout.json"
        watchChanges: true
        printErrors: false
        // `reload()` is FileView's own; a function of that name here would
        // shadow it, and the handler would read the text it already had.
        onFileChanged: reload()
        onLoaded: root.readLayout(text())
    }
    function readLayout(text) {
        if (!text || !text.trim().length) return
        try {
            // Only the lock section, at the top level of the file: sanitizing all of it
            // cost a few milliseconds per read for the same items.
            const parsed = JSON.parse(text)
            const items = LayoutLogic.lockItems(LayoutLogic.sanitizeLock(parsed && typeof parsed === "object" ? parsed.lock : null))
            // The shell writes the file while the screen is locked, mostly without touching
            // this section, and a Repeater over a plain array starts over on each
            // assignment (the rolling clock included).
            if (JSON.stringify(items) === JSON.stringify(lockItems)) return
            lockItems = items
        } catch (error) {
            console.warn("buchhwin-shell: lock layout unreadable:", error)
        }
    }

    property string password: ""
    // The screen that draws the password (LockLogic.showsInput): the last one
    // whose surface gained the keyboard or received a key, reported by each
    // LockFace. "" until the first report.
    property string inputScreen: ""
    // The connected screens, for the one that stands in until then.
    readonly property var screenNames: Quickshell.screens.map(screen => screen.name)
    property bool busy: false
    property bool submitPending: false
    property string status: ""
    property bool statusIsError: false
    // A locked account's minutes as they run down (LockLogic.lockoutLeft):
    // read on the shell's minute clock, to the end PAM's minutes give from
    // when it said them. At that end the lockout is over and its sign goes
    // (`lockoutOver`, one timer only while a lockout runs; the minute clock
    // stands in after a suspend, which holds the timer).
    property double lockoutSince: 0
    readonly property int lockoutLeft: Logic.lockoutLeft(Logic.lockoutMinutes(status), lockoutSince, WallClock.minute.getTime())
    onLockoutLeftChanged: if (lockoutLeft === 0 && Logic.lockoutMinutes(status) > 0) endLockout()
    onStatusChanged: armLockout()
    onLockoutSinceChanged: armLockout()
    function armLockout() {
        const end = Logic.lockoutEnd(Logic.lockoutMinutes(status), lockoutSince)
        if (!isFinite(end)) { lockoutOver.stop(); return }
        lockoutOver.interval = Math.max(1, end - Date.now())
        lockoutOver.restart()
    }
    function endLockout() {
        lockoutOver.stop()
        if (Logic.lockoutMinutes(status) <= 0) return
        status = ""
        statusIsError = false
    }
    Timer { id: lockoutOver; onTriggered: root.endLockout() }
    property int shakes: 0
    // A rejected attempt, with the length of what was typed - said before the
    // buffer is cleared, so the dots that were wrong are the ones that shake.
    signal shaking(int dots)
    function shakeNow() {
        shaking(Array.from(password).length)
        shakes += 1
    }
    property bool capsLock: false
    property bool unlocking: false
    // 0 → 1 while the lock screen appears, back to 0 when unlocking.
    property real fade: 0

    // Fingerprint (pam_fprintd in the lock's PAM stack: system-auth on Fedora,
    // /etc/pam.d/buchhwin-lock itself on Arch): the reader blocks the password
    // prompt until it matches or times out. `fingerprint` is the last event
    // (LockLogic.fingerprintEvent), `fingerprintStage` is true while the reader
    // waits. Submitting meanwhile aborts and checks the password alone.
    property string fingerprint: ""
    property bool fingerprintStage: false
    // What PAM said during the current attempt, for Logic.lockoutNotice.
    property var pamMessages: []
    property int fingerprintMisses: 0
    property bool passwordOnly: false
    property bool passwordServiceInstalled: false
    readonly property string mainService: Logic.pamService(testHooks, requestedService)
    readonly property string passwordService: Logic.passwordService(mainService, passwordServiceInstalled)
    // The /etc/pam.d/buchhwin-lock-password check has finished (test services need none).
    property bool passwordServiceChecked: mainService !== "buchhwin-lock"

    // Fingerprint mode (lock.fingerprint): read before every conversation that
    // may use the reader. "auto" asks UPower whether the lid is closed (docked,
    // the sensor is out of reach); then the conversation is password-only.
    readonly property string fingerprintMode: SettingsService.value("lock.fingerprint")
    readonly property var lidOverride: Logic.lidOverride(testHooks, lidHook)
    property bool lidClosed: false
    property bool lidChecked: false
    // The last start decision; false hides the fingerprint retry.
    property bool fingerprintAllowed: true

    // Security key (pam_u2f in /etc/pam.d/buchhwin-lock-key, set up by
    // scripts/security-key.py; lock.securityKey): asked first, in a conversation of its
    // own, once per lock - at the first start, and again only on a click (useKey). A key
    // that is not plugged in ends it at once and silently; every end that does not unlock
    // goes on with the usual start, so the fingerprint and the password are untouched by
    // it. `keyStage` while it runs, `keyPin` while it waits for the PIN, `keyTouch` while
    // it waits for a finger. What was typed before the PIN prompt is a password and never
    // goes to the key: each wrong PIN counts against the key's own tries, and its FIDO part
    // locks when they run out. So the key is asked only while it has tries to spare, and
    // not after two wrong PINs in this lock (`keyTries`, `keyWrong`, LockLogic.keyPause).
    readonly property string keyMode: SettingsService.value("lock.securityKey")
    property bool keyServiceInstalled: false
    // The /etc/pam.d/buchhwin-lock-key check has finished (test services need none).
    property bool keyServiceChecked: mainService !== "buchhwin-lock"
    readonly property string keyService: Logic.keyService(testHooks, requestedKeyService, keyServiceInstalled, keyMode)
    property bool keyTurn: true
    property bool keyStage: false
    property bool keyPin: false
    property bool keyTouch: false
    property bool keyAsked: false
    property bool keyManual: false
    // From the key's end until the next conversation begins: PamContext can
    // report a system error as well as the result, and the second of them
    // belongs to the key's conversation, not to the one that follows.
    property bool keyClosing: false
    // PINs this lock gave the key (the test holds the "never a password" rule to it).
    property int keyPinsSent: 0
    // The plugged key's PIN tries (LockLogic.keyTries), read without the PIN
    // before the key's first turn and again on each "Use security key"; null
    // until read. A test lock reads `keyPinsHook`, never a key.
    property string keyPinsHook: Logic.KEY_TEST_PINS
    property var keyTries: null
    // PINs of this lock that did not unlock; the PIN of the running
    // conversation was sent; "Use security key" waits for the tries.
    property int keyWrong: 0
    property bool keyPinGiven: false
    property bool keyWanted: false
    readonly property string keyPause: keyService.length > 0 ? Logic.keyPause(keyTries, keyWrong) : ""
    // The key is held back for a reason (its switch shows held where "Use security key" was).
    readonly property bool keyHeld: !keyStage && Logic.keyHeld(keyPause)
    readonly property bool keyOffered: keyService.length > 0 && keyPause === "" && !keyStage && !unlocking && SettingsService.loaded
    onKeyServiceChanged: readKeyTries()
    // A start waits for the settings, the PAM file check and the lid state.
    property bool startQueued: false

    Behavior on fade {
        NumberAnimation {
            duration: root.unlocking ? Animations.lockExit : Animations.lockEnter
            easing.type: root.unlocking ? Animations.easingLeave : Animations.easing
        }
    }
    Component.onCompleted: {
        fade = 1
        readKeyTries()
    }

    // A face reports its surface gaining (or losing) the keyboard, and every
    // key it is given.
    function noteInput(screenName, gained) {
        inputScreen = Logic.inputScreenAfter(inputScreen, screenName, gained)
    }

    function type(text) {
        if (busy || unlocking) return
        // Never a control character (Delete's "\x7f", Ctrl+letter).
        const typed = Logic.typedText(text)
        if (!typed.length) return
        password += typed
        if (!statusIsError && !fingerprintStage && !keyStage) {
            status = ""
            if (fingerprint === "ended") fingerprint = ""
        }
    }
    function erase(word) {
        if (busy || unlocking) return
        password = word ? "" : Array.from(password).slice(0, -1).join("")
    }
    function clear() { if (!busy) password = "" }
    // Escape: leaves the key's conversation for the password, else clears.
    function pressEscape() {
        if (keyStage && !unlocking) leaveKey()
        else clear()
    }

    function submit() {
        if (busy || unlocking || !password.length) return
        if (pam.active && keyStage && !pam.responseRequired) {
            // Sent before the key asked for its PIN: a password, never the PIN.
            submitPending = true
            busy = true
            leaveKey()
        } else if (pam.active && pam.responseRequired) {
            clearStatus()
            busy = true
            if (keyStage) {
                // The PIN leaves the buffer at once: the field waits for the
                // touch, and nothing typed later is added to a PIN.
                const pin = password
                password = ""
                keyPin = false
                keyPinsSent += 1
                keyPinGiven = true
                pam.respond(pin)
                return
            }
            pam.respond(password)
        } else if (pam.active && fingerprintStage && passwordService !== mainService) {
            // The reader still blocks the prompt: leave it, check the password alone.
            pam.abort()
            clearStatus()
            submitPending = true
            busy = true
            startPam(true)
        } else {
            if (!fingerprintStage) clearStatus()
            // The conversation is not waiting for a password yet; answer when it asks.
            submitPending = true
            busy = true
            if (!pam.active) startPam()
        }
    }

    function clearStatus() {
        statusIsError = false
        status = ""
        fingerprint = ""
    }

    // passwordOnly: the service without pam_fprintd. Every other start (after
    // a failure) offers the fingerprint again when the mode allows it.
    function startPam(passwordOnly) {
        if (pam.active || unlocking) return
        if (passwordOnly === true) {
            beginPam(true)
            return
        }
        if (startQueued) return
        startQueued = true
        lidChecked = false
        startWatchdog.restart()
        if (fingerprintMode !== "auto") {
            lidChecked = true
        } else if (lidOverride !== null) {
            lidClosed = lidOverride
            lidChecked = true
        } else if (!lidProc.running) {
            lidProc.running = true
        }
        tryStart(false)
    }

    // force: the watchdog gives up waiting (lid unknown counts as open).
    function tryStart(force) {
        if (!startQueued) return
        const ready = SettingsService.loaded && passwordServiceChecked && keyServiceChecked && lidChecked
                      && (!keyService.length || keyTries !== null)
        if (!ready && !force) return
        if (!lidChecked) lidClosed = false
        startQueued = false
        startWatchdog.stop()
        if (pam.active || unlocking) return
        if (Logic.startsWithKey(keyService, keyTurn, submitPending, keyTries, keyWrong)) {
            beginKey(false)
            return
        }
        fingerprintAllowed = Logic.fingerprintEnabled(fingerprintMode, lidClosed)
        beginPam(Logic.startPasswordOnly(fingerprintAllowed, mainService, passwordService))
    }

    // The key's conversation (see keyService). `manual`: asked for by a click.
    function beginKey(manual) {
        if (pam.active || unlocking) return
        root.passwordOnly = false
        fingerprintStage = false
        fingerprint = ""
        keyTurn = false
        keyPinGiven = false
        keyManual = manual === true
        keyClosing = false
        keyAsked = false
        keyPin = false
        keyTouch = false
        keyStage = true
        pamMessages = []
        if (!pam.start()) {
            keyStage = false
            startPam()
        }
    }
    // The key is left for the password: Escape, a click on "Use password",
    // or a password typed before the PIN prompt. Synchronous like
    // passwordNow; a password already sent goes the password-only way.
    function leaveKey() {
        if (!keyStage || unlocking) return
        if (pam.active) pam.abort()
        // A PIN sent and then left may have been a wrong one.
        if (keyPinGiven) keyMissed()
        // A PIN half typed is no password.
        if (keyPin) password = ""
        keyStage = false
        keyPin = false
        keyTouch = false
        busy = submitPending
        clearStatus()
        startPam(submitPending)
    }
    // "Use security key": the key once more, whatever runs now - once its
    // tries were read again, so that a key plugged in meanwhile is asked and
    // one with few tries left is not.
    function useKey() {
        if (!keyOffered || busy || keyWanted) return
        keyWanted = true
        readKeyTries()
    }
    function readKeyTries() {
        if (!keyService.length || keyTriesProc.running) return
        keyTriesProc.running = true
    }
    function keyTriesRead(text) {
        keyTries = Logic.keyTries(text)
        if (!keyWanted) {
            tryStart(false)
            return
        }
        keyWanted = false
        // Few tries left, or a password sent meanwhile: the password goes on.
        if (!keyOffered || busy) return
        if (pam.active) pam.abort()
        clearStatus()
        password = ""
        submitPending = false
        beginKey(true)
    }
    // A PIN that did not unlock: one try fewer on the key, one more of this lock's.
    function keyMissed() {
        keyPinGiven = false
        keyWrong += 1
        keyTries = Logic.keyTriesAfterWrong(keyTries)
    }
    function keyDone(success) {
        if (!keyStage) return
        if (!success && keyPinGiven) keyMissed()
        const next = Logic.afterKey(success, keyAsked, keyManual)
        keyStage = false
        keyPin = false
        keyTouch = false
        keyClosing = true
        busy = false
        if (next.action === "unlock") {
            unlock()
            return
        }
        status = ""
        // "No key found" (a click asked for it) is a sign too, as a refusal.
        statusIsError = next.alert
        // A refusal stays on the glyph for a moment before the reader speaks;
        // otherwise the usual start follows a turn later, outside
        // PamContext's own signal.
        if (next.action === "refused") restartAfter(true)
        else Qt.callLater(() => root.startPam(root.submitPending))
    }

    function beginPam(passwordOnly) {
        if (pam.active || unlocking) return
        root.passwordOnly = passwordOnly === true
        keyStage = false
        keyClosing = false
        fingerprintStage = false
        pamMessages = []
        prompted = false
        if (!pam.start()) {
            busy = false
            submitPending = false
            statusIsError = true
            status = "Authentication is not available"
            restartAfter(false)
        }
    }

    // Whether the running conversation asked for anything; `quietEnds` counts
    // the conversations in a row that ended without (LockLogic.restartDelay).
    property bool prompted: false
    property int quietEnds: 0
    // The next conversation, after the pause the last one's end calls for.
    function restartAfter(asked) {
        quietEnds = asked ? 0 : quietEnds + 1
        restartTimer.interval = Logic.restartDelay(quietEnds)
        restartTimer.restart()
    }

    // The reader announced itself after the password was submitted (see
    // LockLogic.passwordInstead): leave it and check the password alone, as
    // submit() does during the reader's wait. Called a turn after the message,
    // outside PamContext's own signal; abort() is synchronous and emits
    // neither completed nor error.
    function passwordNow() {
        if (!pam.active || !fingerprintStage || !submitPending || unlocking) return
        pam.abort()
        clearStatus()
        startPam(true)
    }

    // Clicking the fingerprint after a timeout starts the reader again.
    function retryFingerprint() {
        if (busy || unlocking || fingerprintStage || passwordOnly) return
        if (pam.active) pam.abort()
        clearStatus()
        startPam(false)
    }

    // A resume (the wall clock jumped): sleep by the lid locks with the lid
    // shut, so in "auto" the conversation left the reader out. While nothing
    // is typed or sent it starts again, which reads the lid anew: opened, the
    // reader is offered; still shut, it stays the password's.
    function lidMayHaveOpened() {
        if (fingerprintMode !== "auto" || fingerprintAllowed || !pam.active || busy || unlocking
                || keyStage || submitPending || startQueued || password.length) return
        pam.abort()
        startPam(false)
    }
    Connections {
        target: WallClock
        function onJumped() { root.lidMayHaveOpened() }
    }

    // Caps Lock, read with `hyprctl -j devices` at the first key of this lock
    // (it may have been on before) and then only when its own key is pressed:
    // while the lock holds the keyboard nothing else changes it. A press while
    // a read runs is read again after it. `capsReads` counts the reads.
    property bool capsChecked: false
    property bool capsAgain: false
    property int capsReads: 0
    function keyActivity(key) {
        if (capsChecked && key !== Qt.Key_CapsLock) return
        capsChecked = true
        if (keyboardProc.running) {
            capsAgain = true
            return
        }
        capsReads += 1
        keyboardProc.running = true
    }

    function power(action) {
        if (["suspend", "reboot", "poweroff"].indexOf(action) >= 0)
            Quickshell.execDetached([Paths.script("session-action.sh"), action])
    }

    function unlock() {
        if (unlocking) return
        unlocking = true
        password = ""
        fade = 0
        unlockTimer.restart()
    }

    function finish() {
        if (dir.length) Quickshell.execDetached(["sh", "-c", "rm -f -- \"$1\"/*.png \"$1\"/locked", "sh", dir])
        if (!preview) lock.locked = false
        if (quitOnUnlock) quitTimer.restart()
    }

    PamContext {
        id: pam
        config: root.keyStage ? root.keyService : root.passwordOnly ? root.passwordService : root.mainService
        configDirectory: Logic.systemService(config) ? "/etc/pam.d" : Quickshell.shellPath("tests/fixtures/pam")
        user: root.user

        onPamMessage: {
            if (root.keyStage) {
                const keyEvent = Logic.keyEvent(message, responseRequired)
                if (keyEvent === "pin") {
                    // Typed for the password before the key spoke: not its PIN.
                    if (root.password.length || root.submitPending) {
                        Qt.callLater(root.leaveKey)
                        return
                    }
                    root.keyAsked = true
                    root.keyPin = true
                    // A prompt after an answer takes the next one.
                    root.busy = false
                    root.status = "Then touch the key"
                    root.statusIsError = false
                } else if (keyEvent === "touch") {
                    root.keyPin = false
                    root.keyTouch = true
                    root.status = ""
                    root.statusIsError = false
                }
                return
            }
            const event = Logic.fingerprintEvent(message, messageIsError, responseRequired, root.fingerprintStage)
            if (responseRequired) {
                root.prompted = true
                // The reader gave up (or was not used): the password is asked now.
                root.fingerprintStage = false
                if (root.submitPending) {
                    root.submitPending = false
                    respond(root.password)
                } else if (root.busy) {
                    // A second prompt after the answer (a second factor): the
                    // field takes the next answer instead of waiting for good.
                    root.busy = false
                    root.password = ""
                }
            } else if (event.length && !root.passwordOnly) {
                // The reader asking counts as asking: it waits for a finger.
                root.prompted = true
                root.fingerprintStage = event !== "ended"
                root.fingerprint = event
                if (event === "mismatch") root.fingerprintMisses += 1
                // The reader's glyph says it; no words (`status` is read for
                // a lockout's minutes only).
                root.status = ""
                root.statusIsError = event === "mismatch"
                if (Logic.passwordInstead(root.fingerprintStage, root.submitPending, root.mainService, root.passwordService))
                    Qt.callLater(root.passwordNow)
            } else if (message.length) {
                // pam_faillock's "(9 minutes left …)" counts from now too.
                root.lockoutSince = Date.now()
                root.status = message
                root.statusIsError = messageIsError
                root.pamMessages = root.pamMessages.concat([message])
            }
        }
        onCompleted: result => {
            if (root.keyStage || root.keyClosing) {
                root.keyDone(result === PamResult.Success)
                return
            }
            // Something was sent in this conversation (a password, an answer):
            // only that is answered with a shake. A stack that fails without
            // asking shakes nothing, and is asked again ever more slowly.
            const answered = root.busy
            root.busy = false
            root.submitPending = false
            root.fingerprintStage = false
            root.fingerprint = ""
            const next = Logic.afterPam(result, { Success: PamResult.Success, Failed: PamResult.Failed, Error: PamResult.Error, MaxTries: PamResult.MaxTries },
                                        Logic.lockoutNotice(root.pamMessages))
            if (next.shake && answered) root.shakeNow()
            if (next.action === "unlock") {
                root.unlock()
            } else if (next.action === "retry") {
                root.password = ""
                root.status = ""
                root.restartAfter(root.prompted)
            } else {
                root.password = ""
                root.statusIsError = true
                root.lockoutSince = Date.now()
                root.status = next.text
                root.restartAfter(root.prompted)
            }
        }
        onError: error => {
            if (root.keyStage || root.keyClosing) {
                root.keyDone(false)
                return
            }
            // As in onCompleted: a shake only for what was sent. PamContext can
            // report a result as well as the error; whichever comes first
            // answers, the second finds nothing sent.
            const answered = root.busy
            root.busy = false
            root.submitPending = false
            root.fingerprintStage = false
            root.fingerprint = ""
            // No words for a rejected attempt: the shake is the answer.
            if (answered) root.shakeNow()
            root.password = ""
            root.status = ""
            root.statusIsError = false
            root.restartAfter(root.prompted)
        }
    }

    Timer { id: restartTimer; interval: Logic.RESTART_DELAY; onTriggered: root.startPam() }
    // busctl has its own 1 s timeout; never wait longer than this for a start.
    Timer { id: startWatchdog; interval: 1500; onTriggered: root.tryStart(true) }
    Connections {
        target: SettingsService
        function onLoadedChanged() { root.tryStart(false) }
    }
    Timer { id: unlockTimer; interval: Animations.lockExit + 40; onTriggered: root.finish() }
    Timer { id: quitTimer; interval: 150; onTriggered: Qt.quit() }

    WlSessionLock {
        id: lock
        locked: root.surfaces && !root.preview
        // The compositor's signature, so the desktop shell can tell its own
        // lock from a marker a crash left behind (LockLogic.markerLocked).
        onSecureChanged: if (secure) marker.setText((Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "1") + "\n")

        WlSessionLockSurface {
            id: surface
            color: Colors.lockBase
            LockFace {
                anchors.fill: parent
                lockState: root
                screenName: surface.screen ? surface.screen.name : ""
            }
        }
    }

    // The preview's windows (LockPreviewWindows.qml) are lock.qml's to make:
    // a file that names PanelWindow does not load offscreen at all.

    FileView {
        id: marker
        path: root.dir.length ? root.dir + "/locked" : ""
        printErrors: false
    }

    // Preview windows are "locked" as soon as they exist.
    Timer { running: root.preview && root.dir.length > 0; interval: 200; onTriggered: marker.setText("1\n") }

    Process {
        id: keyboardProc
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                const state = Logic.keyboardState(text)
                root.capsLock = state.capsLock
            }
        }
        onExited: if (root.capsAgain) {
            root.capsAgain = false
            Qt.callLater(() => root.keyActivity(Qt.Key_CapsLock))
        }
    }

    // The security key's PAM service exists only once it was set up.
    Process {
        running: root.mainService === "buchhwin-lock"
        command: ["test", "-r", "/etc/pam.d/buchhwin-lock-key"]
        onExited: code => {
            root.keyServiceInstalled = code === 0
            root.keyServiceChecked = true
            root.tryStart(false)
        }
    }

    // The key's PIN tries (readKeyTries), asked without its PIN, so the read
    // costs no try; a test lock prints its hook instead and asks no key.
    Process {
        id: keyTriesProc
        command: root.testHooks ? ["printf", "%s\n", root.keyPinsHook] : [Paths.script("security-key.py"), "pins"]
        stdout: StdioCollector { onStreamFinished: root.keyTriesRead(text) }
    }

    // The password-only PAM service is optional (install/system-install.sh).
    Process {
        running: root.mainService === "buchhwin-lock"
        command: ["test", "-r", "/etc/pam.d/buchhwin-lock-password"]
        onExited: code => {
            root.passwordServiceInstalled = code === 0
            root.passwordServiceChecked = true
            root.tryStart(false)
        }
    }

    // Lid state from UPower (read-only), before each start in "auto" mode.
    Process {
        id: lidProc
        property string output: ""
        property bool outputDone: false
        property int exitCode: -1
        command: ["busctl", "--system", "--timeout=1", "get-property", "org.freedesktop.UPower",
                  "/org/freedesktop/UPower", "org.freedesktop.UPower", "LidIsClosed"]
        function finish() {
            if (!outputDone || exitCode < 0) return
            root.lidClosed = Logic.parseLidClosed(output, exitCode)
            root.lidChecked = true
            root.tryStart(false)
        }
        stdout: StdioCollector { onStreamFinished: { lidProc.output = text; lidProc.outputDone = true; lidProc.finish() } }
        onStarted: { output = ""; outputDone = false; exitCode = -1 }
        onExited: code => { exitCode = code; finish() }
    }

    // Start the conversation right away so the first Enter is answered.
    Timer { running: true; interval: 50; onTriggered: root.startPam() }
}
