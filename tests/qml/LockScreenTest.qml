//@ pragma ShellId buchhwin-shell-lock
import Quickshell
import QtQuick
import qs.services
import qs.shell.lock
import "Harness.js" as T
import "../../services/lock/LockLogic.js" as L
import "../../services/LayoutLogic.js" as LayoutLogic

// The lock screen as the lock process runs it, offscreen without a session
// lock (`surfaces: false`), on the PAM fixtures in tests/fixtures/pam - never
// the real services: nothing is submitted before the screen is seen to use a
// fixture. No directory, so unlocking removes no files.
ShellRoot {
    id: root

    // A password submitted before the reader speaks: test-fingerprint-late is
    // silent for a second like pam_fprintd, then waits 4 s for a finger. The
    // password goes to test-password at once when the reader speaks. The fixtures
    // need a nested lock directory (LockLogic.testHooksAllowed): the runner's.
    LockScreen {
        id: early
        nested: true
        dir: Quickshell.env("XDG_RUNTIME_DIR") + "/buchhwin-shell/lock-nested"
        requestedService: "test-fingerprint-late"
        lidHook: "0"
        surfaces: false
        // The quiet stack below is checked a few seconds after this unlocks.
        quitOnUnlock: false
    }
    // A wrong password on test-password: PAM_AUTH_ERR, the path a wrong
    // password takes at a real login.
    LockScreen {
        id: wrong
        nested: true
        dir: Quickshell.env("XDG_RUNTIME_DIR") + "/buchhwin-shell/lock-nested"
        requestedService: "test-password"
        lidHook: "0"
        surfaces: false
    }
    // A stack that fails without asking anything (as a missing
    // /etc/pam.d/buchhwin-lock does): nothing shakes, and each next
    // conversation waits longer than the last.
    LockScreen {
        id: quiet
        nested: true
        dir: Quickshell.env("XDG_RUNTIME_DIR") + "/buchhwin-shell/lock-nested"
        requestedService: "test-key-absent"
        lidHook: "0"
        surfaces: false
    }
    // The state behind a face, for what the face asks of the session.
    LockScreen {
        id: faceState
        nested: true
        dir: Quickshell.env("XDG_RUNTIME_DIR") + "/buchhwin-shell/lock-nested"
        requestedService: "test-password"
        lidHook: "0"
        surfaces: false
    }
    LockFace {
        id: face
        width: 1920
        height: 1200
        lockState: faceState
        screenName: ""
    }

    // A face over a stand-in state, for its power row and the notch's click: the
    // stand-in only records, so no click here reaches session-action.sh.
    QtObject {
        id: standIn
        property real fade: 1
        property bool busy: false
        property bool statusIsError: false
        property var lockItems: LayoutLogic.lockItems(LayoutLogic.defaultLock())
        property bool keyStage: false
        property bool keyOffered: false
        property bool keyHeld: false
        property string dir: ""
        property bool unlocking: false
        property var screenNames: []
        property string password: ""
        property int lockoutLeft: -1
        property bool keyTouch: false
        property string keyNotice: ""
        property string inputScreen: ""
        property bool fingerprintStage: false
        property string fingerprint: ""
        property bool capsLock: false
        property int fingerprintMisses: 0
        signal shaking(int dots)
        property var powered: []
        property int retries: 0
        function noteInput(screenName, gained) {}
        function submit() {}
        function useKey() {}
        function leaveKey() {}
        function type(text) {}
        function erase(word) {}
        function pressEscape() {}
        function keyActivity() {}
        function retryFingerprint() { retries += 1 }
        function power(action) { powered = powered.concat([action]) }
    }
    LockFace {
        id: standInFace
        width: 1920
        height: 1200
        lockState: standIn
        screenName: ""
    }
    function mouseAreas(item) {
        const found = []
        const walk = node => {
            if (!node) return
            if (node.pressAndHoldInterval !== undefined && node.cursorShape !== undefined) found.push(node)
            for (const kid of node.children || []) walk(kid)
        }
        walk(item)
        return found
    }

    function find(item, test) {
        if (!item) return null
        if (test(item)) return item
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) {
            const found = find(kids[i], test)
            if (found) return found
        }
        return null
    }
    function lockOf(types) {
        return LayoutLogic.sanitizeLock({ lock: types.map((type, index) => ({ id: "lock-" + (index + 1),
            items: [{ type: type, display: "full", size: "small", w: 2, h: 2, options: {} }] })) })
    }
    function itemsOf(types) { return LayoutLogic.lockItems(lockOf(types)) }

    readonly property real started: Date.now()
    function at() { return Date.now() - started }

    // The early submit, as it went.
    property bool fixturesInUse: false
    property real submittedAt: -1
    property real stageAt: -1
    property bool submittedBeforeStage: false
    Connections {
        target: early
        function onFingerprintStageChanged() { if (early.fingerprintStage && root.stageAt < 0) root.stageAt = root.at() }
        function onUnlockingChanged() { if (early.unlocking) root.earlyUnlocked() }
    }

    Timer {
        // Within the reader's first second of silence, as a quick retry after
        // a typo lands there (a conversation starts 1 s after every shake).
        interval: 400
        running: root.fixturesInUse
        onTriggered: {
            early.password = "lock-test-password"
            root.submittedBeforeStage = !early.fingerprintStage
            root.submittedAt = root.at()
            early.submit()
            wrong.password = "not-the-password"
            wrong.submit()
        }
    }
    Timer {
        // The reader's wait has ended by now; the password must have been asked before.
        interval: 7000
        running: root.fixturesInUse
        onTriggered: root.earlyUnlocked()
    }

    // ---- what a face asks of the session -------------------------------------
    // A turn after everything has completed, the face's own parts included.
    Timer {
        id: faceChecks
        interval: 100
        onTriggered: {
            T.eq([CalendarService.trackers, WeatherService.trackers], [0, 0],
                 "the face asks for neither the calendar nor the weather")
            const backdrop = root.find(face, item => item.blurMax !== undefined && item.source !== undefined)
            T.ok(backdrop !== null, "the face has its blurred backdrop")
            if (backdrop)
                T.eq([backdrop.layer.enabled, backdrop.layer.textureSize.width, backdrop.layer.textureSize.height],
                     [true, 480, 300], "the backdrop's layer is a quarter of the screen")

            // Caps Lock: read at the first key of the lock and then only on its own
            // key, not a hyprctl per key (it finds no Hyprland here).
            T.eq(faceState.capsReads, 0, "nothing is read before a key")
            faceState.keyActivity(Qt.Key_A)
            faceState.keyActivity(Qt.Key_B)
            faceState.keyActivity(Qt.Key_Shift)
            faceState.keyActivity(Qt.Key_Return)
            T.eq(faceState.capsReads, 1, "the first key reads Caps Lock, the others do not")
            faceState.keyActivity(Qt.Key_CapsLock)

            // The power row: a click arms, a second within half a second (a double
            // click) does nothing, one after it does the action.
            const reboot = root.find(standInFace, item => item.confirming !== undefined && item.modelData && item.modelData.id === "reboot")
            const rebootArea = reboot ? root.mouseAreas(reboot)[0] : null
            T.ok(rebootArea !== null && rebootArea !== undefined, "the face has its Restart button")
            if (rebootArea) {
                rebootArea.clicked(null)
                rebootArea.clicked(null)
                T.eq([standIn.powered, standInFace.confirmAction], [[], "reboot"], "a double click on Restart only arms it")
                standInFace.armedAt -= 500
                rebootArea.clicked(null)
                T.eq([standIn.powered, standInFace.confirmAction], [["reboot"], ""], "a second click half a second later restarts")
            }
            // The notch: a click on it after the reader's timeout starts the reader
            // again, and only then.
            const notch = root.find(standInFace, item => item.entrance !== undefined && item.showsInput !== undefined)
            T.ok(notch !== null, "the face has its notch")
            const clickNotch = () => { for (const area of root.mouseAreas(notch)) if (area.enabled) area.clicked(null) }
            standIn.fingerprint = ""
            clickNotch()
            T.eq(standIn.retries, 0, "a click on the notch with the reader not ended starts nothing")
            standIn.fingerprint = "ended"
            notch.wanted = false
            clickNotch()
            T.eq(standIn.retries, 1, "after the reader's timeout a click starts it again")
        }
    }

    property bool done: false
    function earlyUnlocked() {
        if (done) return
        done = true
        T.ok(submittedBeforeStage, "the password went in before the reader spoke")
        T.ok(stageAt > submittedAt && submittedAt >= 0, "and the reader spoke after it (" + submittedAt + " ms, then " + stageAt + " ms)")
        T.ok(early.unlocking, "the early password unlocks")
        T.ok(early.passwordOnly, "through the password-only service, not the reader's own prompt")
        T.ok(stageAt >= 0 && at() - stageAt < 3000, "while the reader would still be waiting (" + (at() - stageAt) + " ms after it spoke)")

        // The wrong password failed once, as at a login: one shake, the field
        // empty again, nothing said in words and nothing unlocked.
        T.eq([wrong.shakes, wrong.unlocking, wrong.password, wrong.status, wrong.passwordOnly],
             [1, false, "", "", false], "a wrong password shakes once and starts over")

        T.eq(faceState.capsReads, 2, "and Caps Lock's own key reads it again")

        // The quiet stack's tries come at about 0, 1, 3 and 7 s: give it 4.5 s.
        quietChecks.interval = Math.max(1, 4500 - at())
        quietChecks.start()
    }
    Timer {
        id: quietChecks
        onTriggered: {
            T.eq([quiet.shakes, quiet.unlocking, quiet.prompted], [0, false, false],
                 "a stack that fails without asking shakes nothing")
            T.ok(quiet.quietEnds >= 2 && quiet.quietEnds <= 4 && L.restartDelay(quiet.quietEnds) > L.RESTART_DELAY,
                 "and is tried again ever more slowly (" + quiet.quietEnds + " tries in " + root.at() + " ms)")
            T.finish("LockScreenTest")
        }
    }

    Component.onCompleted: {
        // ---- the arrangement, read from layout.json ------------------------
        // Only the lock section, and the same items the whole file's sanitizer
        // gives - for the fixture, for a file without one and for nonsense.
        const fixture = {
            configVersion: 5, dock: { pins: ["@files"] },
            lock: { lock: [{ id: "lock-1", items: [{ type: "clock", display: "full", size: "small", w: 2, h: 2, options: {} }] },
                           { id: "lock-2", items: [{ type: "date", display: "full", size: "small", w: 9, h: 9, options: {} }] }] }
        }
        for (const config of [fixture, { configVersion: 3 }, { lock: "nonsense" }, { lock: { lock: [] } }, [], 7]) {
            T.eq(LayoutLogic.lockItems(LayoutLogic.sanitizeLock(config && typeof config === "object" ? config.lock : null)),
                 LayoutLogic.lockItems(LayoutLogic.sanitize(config).lock),
                 "the lock section alone gives what the whole file gives (" + JSON.stringify(config).slice(0, 40) + ")")
        }
        const fresh = wrong.lockItems
        wrong.readLayout(JSON.stringify({ configVersion: 3, lock: LayoutLogic.defaultLock() }))
        T.ok(wrong.lockItems === fresh, "a file with the default arrangement keeps the items as they are")
        wrong.readLayout(JSON.stringify(fixture))
        const read = wrong.lockItems
        T.eq(read.map(item => item.type), ["clock", "date"], "the file's arrangement is read")
        const elsewhere = JSON.parse(JSON.stringify(fixture))
        elsewhere.dock.pins = ["@files", "@terminal"]
        wrong.readLayout(JSON.stringify(elsewhere))
        T.ok(wrong.lockItems === read, "a write elsewhere in the file rebuilds nothing")
        const changed = JSON.parse(JSON.stringify(fixture))
        changed.lock.lock.pop()
        wrong.readLayout(JSON.stringify(changed))
        T.eq(wrong.lockItems.map(item => item.type), ["clock"], "a changed arrangement is taken")

        // Keys: control characters never reach the password (Delete is "\x7f").
        faceState.type("\x7f")
        faceState.type("a")
        faceState.type("\x7f\x08")
        faceState.type("\u0085")
        T.eq(faceState.password, "a", "Delete, Backspace's text and C1 codes type nothing")
        faceState.password = ""

        faceState.lockItems = itemsOf(["clock", "date"])
        faceChecks.start()

        // ---- the conversations -----------------------------------------------
        // Every screen here must be on a fixture before anything is typed.
        T.eq([early.mainService, early.passwordService, wrong.mainService, faceState.mainService, quiet.mainService],
             ["test-fingerprint-late", "test-password", "test-password", "test-password", "test-key-absent"], "the screens use the fixtures")
        fixturesInUse = early.mainService === "test-fingerprint-late" && early.passwordService === "test-password"
            && wrong.mainService === "test-password" && quiet.mainService === "test-key-absent"
            && L.systemService(early.passwordService) === false
        if (!fixturesInUse) {
            done = true
            T.finish("LockScreenTest")
        }
    }
}
