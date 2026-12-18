//@ pragma ShellId buchhwin-shell-lock
import Quickshell
import QtQuick
import qs.services
import qs.shell.lock
import "Harness.js" as T
import "../../services/lock/LockLogic.js" as L

// The security key on the lock screen (LockScreen.keyStage), offscreen on the
// PAM fixtures: test-key stands in for pam_u2f with a key (PIN "lock-test-pin",
// then a touch), test-key-absent without one, test-password follows. Each
// screen plays one way through, and none ever gives the key a password. PIN
// tries come from each screen's keyPinsHook (8 by default), never a key.
ShellRoot {
    id: root

    component KeyLock: LockScreen {
        nested: true
        dir: Quickshell.env("XDG_RUNTIME_DIR") + "/buchhwin-shell/lock-nested"
        requestedService: "test-password"
        lidHook: "0"
        surfaces: false
        quitOnUnlock: false
        // How often the PIN was asked, and whether the key waited for a touch.
        property int pinPrompts: 0
        property bool touched: false
        // What was said in words (nothing, on the key's way), and how often the
        // glyph turned to the warning colour.
        property var statuses: []
        property int alerts: 0
        // What the screen does when the PIN is asked (a turn later), or null.
        property var pinAnswer: null
        // Clicks on "Use security key" the test made.
        property int clicks: 0
        onKeyPinChanged: {
            if (!keyPin) return
            pinPrompts += 1
            if (pinAnswer) Qt.callLater(pinAnswer)
        }
        onKeyTouchChanged: if (keyTouch) touched = true
        onStatusChanged: if (status.length) statuses = statuses.concat([status])
        onStatusIsErrorChanged: if (statusIsError) alerts += 1
    }

    // No key plugged in: nothing asked, nothing said, and the password works.
    KeyLock { id: absent; requestedKeyService: "test-key-absent" }
    // The key's service failing as a system error, reported twice by PAM:
    // the second report is the key's too, and no shake meets the password.
    KeyLock { id: broken; requestedKeyService: "test-key-error" }
    // The PIN, a touch, unlocked.
    KeyLock {
        id: pin
        requestedKeyService: "test-key"
        pinAnswer: () => { pin.password = "lock-test-pin"; pin.submit() }
    }
    // A password typed before the key asked: the key is left, the PIN never
    // gets it.
    KeyLock {
        id: early
        requestedKeyService: "test-key"
        password: "lock-test-password"
    }
    // A wrong PIN: a sign on the glyph, the password follows, the PIN is not asked again.
    KeyLock {
        id: wrong
        requestedKeyService: "test-key"
        pinAnswer: () => { if (wrong.pinPrompts === 1) { wrong.password = "wrong-pin"; wrong.submit() } }
    }
    // Escape at the PIN: the password instead, the PIN never sent.
    KeyLock {
        id: escaped
        requestedKeyService: "test-key"
        pinAnswer: () => escaped.pressEscape()
    }
    // Few tries left on the key: it is never asked, a click on "Use security
    // key" does nothing, its switch is held, and the password works.
    KeyLock { id: few; requestedKeyService: "test-key"; keyPinsHook: root.pins(3) }
    // The tries could not be read (no fido2-token): the same.
    KeyLock { id: unread; requestedKeyService: "test-key"; keyPinsHook: JSON.stringify({ ok: true, fido2Token: false, pins: [] }) }
    // Two wrong PINs, the second after "Use security key": the key is not
    // asked again in this lock, whatever is clicked.
    KeyLock {
        id: twice
        requestedKeyService: "test-key"
        pinAnswer: () => { twice.password = "wrong-pin"; twice.submit() }
    }
    // 4 tries and one wrong PIN: 3 left, so the key is not asked again.
    KeyLock {
        id: four
        requestedKeyService: "test-key"
        keyPinsHook: root.pins(4)
        pinAnswer: () => { four.password = "wrong-pin"; four.submit() }
    }
    // "Use security key" reads the tries again: 3 by now (another sign-in
    // used some), so the key is not asked.
    KeyLock {
        id: reread
        requestedKeyService: "test-key"
        pinAnswer: () => { reread.keyPinsHook = root.pins(3); reread.pressEscape() }
    }
    function pins(retries) { return JSON.stringify({ ok: true, fido2Token: true, pins: [{ set: true, retries: retries }] }) }
    // The face of the few-tries screen: the held switch where the link was.
    LockFace { id: fewFace; width: 1920; height: 1200; lockState: few; screenName: "" }
    property bool fewLinkShown: true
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
    // A click on "Use security key", as the face makes it.
    function click(screen) {
        screen.clicks += 1
        screen.useKey()
    }

    // The usual start asks for the password: give it, once per screen.
    function answer(screen) {
        if (screen.unlocking || screen.keyStage || screen.busy) return
        screen.password = "lock-test-password"
        screen.submit()
    }
    Timer {
        interval: 200
        repeat: true
        running: root.fixturesInUse
        onTriggered: {
            for (const screen of [absent, broken, early, escaped]) {
                if (!screen.keyStage && screen.keyService.length && !screen.keyTurn) root.answer(screen)
            }
            // The wrong PIN's screen gets the password once the key is done with.
            if (wrong.pinPrompts === 1 && !wrong.keyStage && !wrong.keyTurn && wrong.alerts) root.answer(wrong)
            for (const screen of [few, unread]) {
                if (screen.keyTries === null || screen.keyStage || screen.busy || screen.unlocking) continue
                if (screen === few && !few.clicks) {
                    root.fewLinkShown = root.find(fewFace, item => item.objectName === "keySwitch").visible
                }
                if (!screen.clicks) root.click(screen)
                else root.answer(screen)
            }
            // The first wrong PIN said, then the key once more by a click; after
            // the second, a click that asks nothing, then the password.
            if (twice.keyWrong === 1 && twice.clicks === 0 && !twice.keyStage && twice.alerts) root.click(twice)
            if (twice.keyWrong === 2 && !twice.keyStage) {
                if (twice.clicks === 1) root.click(twice)
                else root.answer(twice)
            }
            if (four.keyWrong === 1 && !four.keyStage) {
                if (!four.clicks) root.click(four)
                else root.answer(four)
            }
            if (reread.pinPrompts === 1 && !reread.keyStage) {
                if (!reread.clicks) root.click(reread)
                else if (!reread.keyWanted && reread.keyPause === "few") root.answer(reread)
            }
        }
    }

    property bool fixturesInUse: false
    // Checked once every screen has unlocked (each case ends on the password), and a
    // moment later for what follows the unlock; given up at 11 s, under the runner's
    // ~15 s, so the checks name what is missing.
    onFixturesInUseChanged: if (fixturesInUse) T.waitUntil(root, () => [absent, broken, pin, early, wrong, escaped, few,
            unread, twice, four, reread].every(screen => screen.unlocking), 11000, () => settle.start())
    Timer { id: settle; interval: 300; onTriggered: root.check() }

    function check() {
        T.eq([absent.unlocking, absent.pinPrompts, absent.keyPinsSent, absent.shakes, absent.statuses, absent.alerts],
             [true, 0, 0, 0, [], 0], "no key: nothing asked or said, and the password unlocks")
        T.eq([broken.unlocking, broken.pinPrompts, broken.shakes, broken.statuses, broken.alerts],
             [true, 0, 0, [], 0], "a key service failing as a system error: no shake, and the password unlocks")
        T.eq([pin.unlocking, pin.pinPrompts, pin.keyPinsSent, pin.touched, pin.passwordOnly],
             [true, 1, 1, true, false], "the PIN, then a touch, unlocks")
        T.eq([early.unlocking, early.pinPrompts, early.keyPinsSent], [true, 0, 0],
             "a password typed before the key asked unlocks, and the key never got it")
        T.eq([wrong.unlocking, wrong.pinPrompts, wrong.keyPinsSent], [true, 1, 1],
             "a wrong PIN once, the PIN not asked again, the password unlocks")
        T.ok(wrong.alerts > 0 && !wrong.statuses.some(text => /unlock/.test(text)),
             "the refusal is a sign on the glyph, not words: " + JSON.stringify(wrong.statuses))
        T.eq([escaped.unlocking, escaped.pinPrompts, escaped.keyPinsSent], [true, 1, 0], "Escape leaves the PIN for the password")
        T.eq([few.unlocking, few.clicks, few.pinPrompts, few.keyPinsSent, few.keyPause], [true, 1, 0, 0, "few"],
             "3 tries left: the key is not asked, not even on a click, and the password unlocks")
        T.eq([few.keyHeld, root.fewLinkShown], [true, false], "the key is held, and the closed notch shows no button for it")
        T.eq([unread.unlocking, unread.clicks, unread.pinPrompts, unread.keyPause], [true, 1, 0, "unknown"],
             "tries that could not be read: the key is not asked, the password unlocks")
        T.eq([twice.unlocking, twice.clicks, twice.pinPrompts, twice.keyPinsSent, twice.keyWrong, twice.keyPause], [true, 2, 2, 2, 2, "wrong"],
             "two wrong PINs, then a click asks the key nothing, and the password unlocks")
        T.eq(twice.keyHeld, true, "and the key is held for this lock")
        T.eq([four.unlocking, four.clicks, four.pinPrompts, four.keyPinsSent, four.keyTries, four.keyPause],
             [true, 1, 1, 1, { state: "few", retries: 3 }, "few"], "4 tries and one wrong PIN: 3 left, the key is not asked again")
        T.eq([reread.unlocking, reread.clicks, reread.pinPrompts, reread.keyPinsSent, reread.keyWrong, reread.keyPause],
             [true, 1, 1, 0, 0, "few"], "a click reads the tries again, and 3 left keeps the key from being asked")
        T.finish("LockKeyTest")
    }

    Component.onCompleted: {
        // Every screen must be on a fixture before anything is typed.
        const screens = [absent, broken, pin, early, wrong, escaped, few, unread, twice, four, reread]
        T.eq(screens.map(screen => [screen.mainService, screen.keyService]),
             [["test-password", "test-key-absent"], ["test-password", "test-key-error"]]
             .concat(screens.slice(2).map(screen => ["test-password", "test-key"])),
             "the screens use the fixtures")
        T.eq(screens.map(screen => L.systemService(screen.keyService) || L.systemService(screen.mainService)),
             screens.map(screen => false), "none of them reaches a system service")
        T.eq(screens.map(screen => screen.testHooks), screens.map(screen => true), "and all of them read the tries from their hook")
        fixturesInUse = screens.every(screen => !L.systemService(screen.keyService) && !L.systemService(screen.mainService)
                                                && screen.keyService.length > 0)
        if (!fixturesInUse) T.finish("LockKeyTest")
    }
}
