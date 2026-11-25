import Quickshell
import QtQuick
import qs.theme
import qs.shell.components
import "Harness.js" as T

// A tile whose device is missing is dimmed, and dimmed means it does nothing:
// no click, no key, no hover that promises a click.
//
// A control-center switch tile against a service that gets there in steps
// (round 24, the user: switching Wi-Fi on, the circle "buggt rum"). The
// stand-in plays NetworkManager's order as its log shows it on this machine:
// the adapter counted unavailable until the radio's block is lifted, then
// "enabled" about 190 ms after the click. The circle goes once to the asked
// state and stays there; a request the service never meets goes back once.
// And the two targets: the circle switches, the rest of a tile with a page
// opens the page.
ShellRoot {
    id: root
    property var litSeen: []
    property int toggles: 0
    property int details: 0

    QuickTile {
        id: tile
        showChevron: true
        checked: false
        available: true
        onToggled: value => root.toggles += 1
        onDetailsRequested: root.details += 1
        onLitChanged: root.litSeen = root.litSeen.concat([lit])
    }
    property int fired: 0
    Item {
        width: 400
        height: 200
        QuickTile {
            id: dimmed
            width: 200
            title: "Wi-Fi"
            showChevron: true
            available: false
            onToggled: root.fired += 1
            onActivated: root.fired += 1
            onDetailsRequested: root.fired += 1
        }
    }
    Component.onCompleted: {
        const area = dimmed.children.find(child => child instanceof MouseArea)
        T.ok(area !== undefined, "the tile has its mouse area")
        T.eq(area.enabled, false, "a dimmed tile takes no click and shows no hover")
        T.eq([dimmed.hovered, dimmed.pressed], [false, false], "and draws neither")

        // The keys a focused tile answers: none of them may reach the signals.
        dimmed.Keys.spacePressed(null)
        dimmed.Keys.returnPressed(null)
        dimmed.Keys.enterPressed(null)
        T.eq(root.fired, 0, "nor a key")

        dimmed.available = true
        T.eq(area.enabled, true, "with the device back it answers the mouse")
        dimmed.Keys.spacePressed(null)
        dimmed.Keys.returnPressed(null)
        T.eq(root.fired, 2, "and the keys: Space switches, Return opens the page")
    }
    QuickTile {
        id: plain
        checked: false
        onToggled: value => plain.checked = value
    }

    // Wi-Fi switched on, in NetworkManager's steps: the glyph was off, the
    // empty fan while it looks, then the signal - three glyphs and two
    // blinks. Held, it shows the plain fan from the click and changes once,
    // when the network is there.
    property var glyphsSeen: []
    property bool onNetwork: false
    property bool radioUp: false
    QuickTile {
        id: wifi
        showChevron: true
        checked: false
        icon: "off"
        heldIcon: requested ? "fan" : "off"
        iconSettled: requested ? root.onNetwork : !root.radioUp
        subtitle: root.onNetwork ? "Home" : ""
        onShownIconChanged: root.glyphsSeen = root.glyphsSeen.concat([shownIcon])
    }

    property int step: 0
    Timer {
        interval: 60
        repeat: true
        running: true
        onTriggered: {
            switch (root.step++) {
            case 0:
                T.ok(tile.splitTargets && !plain.splitTargets, "a tile with a page has two targets, one without has one")
                tile.press()
                T.eq([root.toggles, tile.lit, tile.requestPending], [1, true, true], "the click lights the circle at once and holds it")
                // The service's steps: available off, on, then the radio.
                tile.available = false
                tile.available = true
                break
            case 1:
                T.ok(tile.lit, "still lit while the service is on its way")
                tile.checked = true
                break
            case 4:
                tile.checked = false   // a step back mid-way
                break
            case 5:
                tile.checked = true
                break
            case 12:
                T.eq(tile.requestPending, false, "settled on the real state once it stood")
                T.eq(root.litSeen, [true], "the circle went once: off to on, nothing between")
                // A request that fails: held, then back once.
                root.litSeen = []
                tile.requestTimeout = 300
                tile.press()
                T.eq(tile.lit, false, "asked off: off at once")
                break
            case 20:
                T.eq([tile.lit, tile.requestPending], [true, false], "never met: back to the real state, once")
                T.eq(root.litSeen, [false, true], "off, then back on - two changes, no flicker")
                // A tile without a page switches all over; with one, its
                // body opens the page.
                plain.press()
                T.eq(plain.checked, true, "a plain tile switches")
                tile.openDetails()
                T.eq(root.details, 1, "the page opens")
                root.glyphsSeen = []
                wifi.press()
                T.eq(wifi.shownIcon, "fan", "switched on, the plain glyph at once")
                root.radioUp = true
                wifi.icon = "searching"
                break
            case 21:
                wifi.checked = true
                break
            case 30:
                T.eq(wifi.requestPending, false, "the switch has settled")
                T.eq(wifi.shownIcon, "fan", "and the glyph still holds while no network is there")
                // The network and its signal arrive together (the page's two
                // bindings on one service change, in either order).
                root.onNetwork = true
                wifi.icon = "bars"
                break
            case 31:
                T.eq(root.glyphsSeen, ["fan", "bars"], "the glyph changed once: the plain fan, then the signal")
                // Off again: the off glyph at once, held through the steps.
                root.glyphsSeen = []
                wifi.press()
                wifi.icon = "searching"
                root.onNetwork = false
                break
            case 32:
                wifi.checked = false
                root.radioUp = false
                wifi.icon = "off"
                break
            case 40:
                T.eq(root.glyphsSeen, ["off"], "switched off: one change, straight to off")
                T.eq(wifi.glyphHeld, false, "and the hold has ended")
                T.finish("QuickTileTest")
                running = false
                break
            }
        }
    }
}
