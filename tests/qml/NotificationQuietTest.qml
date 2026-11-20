import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/notifications/QuietLogic.js" as Q

// When popups keep quiet by themselves (QuietLogic): a portal share counted
// from PipeWire's nodes, a fullscreen Citrix desktop that holds nothing back,
// popups sent to another screen instead of being held, and the word about
// what came meanwhile.
ShellRoot {
    Component.onCompleted: {
        // Shares: xdph's video nodes by name; a webcam and audio are none.
        const nodes = [{ name: "alsa_output.pci-0000_00_1f.3.analog-stereo" }, { name: "v4l2_input.pci-0000_00_14.0-usb-0_6_1.0" },
                       { name: "xdph-streaming-0" }, { name: "Brave" }, { name: "xdph-streaming-3" }, null, {}]
        T.eq(Q.shareCount(nodes), 2, "two portal shares among the nodes")
        T.eq([Q.shareCount([]), Q.shareCount(null), Q.shareCount([{ name: "xdpw-stream-1" }])], [0, 0, 1],
             "none, nothing, and wlr's portal counts too")
        T.eq(Q.isShareNode({ name: "my-xdph-streaming" }), false, "only a name that starts with it")

        // Exceptions.
        T.eq(Q.classList(" Wfica, Example  other,"), ["wfica", "example", "other"], "commas, spaces, any case")
        T.eq([Q.isException("Wfica", "Wfica"), Q.isException("wfica", "WFICA"), Q.isException("mpv", "Wfica"),
              Q.isException("", "Wfica"), Q.isException("Wfica", "")],
             [true, true, false, false, false], "Citrix's window class is one, a player is not")

        // Where the popups go.
        const desk = [{ name: "DP-8", fullscreen: true }, { name: "DP-10", fullscreen: true }, { name: "DP-13", fullscreen: false }]
        T.eq(Q.popupScreen("DP-8", desk, true), "DP-13", "Citrix across the two big screens: the portrait one")
        T.eq(Q.popupScreen("DP-8", desk, false), "", "not with the setting off")
        T.eq(Q.popupScreen("DP-13", desk, true), "", "the focused screen without fullscreen keeps them")
        T.eq(Q.popupScreen("eDP-1", [{ name: "eDP-1", fullscreen: true }], true), "", "one screen: nowhere else to go")
        T.eq(Q.popupScreen("DP-8", [{ name: "DP-8", fullscreen: true }, { name: "DP-10", fullscreen: true }], true), "",
             "every screen covered: they stay")
        T.eq(Q.popupScreen("DP-1", desk, true), "", "a focused screen the list does not know keeps them")

        // Why it is quiet.
        const base = { suppressSharing: true, shares: 0, suppressGames: true, gameActive: false,
                       suppressFullscreen: true, fullscreenActive: false, appId: "", exceptions: "Wfica", elsewhere: false }
        const with_ = change => Object.assign({}, base, change)
        T.eq(Q.reason(base), "", "nothing going on")
        T.eq(Q.reason(with_({ shares: 1 })), "sharing", "a share")
        T.eq(Q.reason(with_({ shares: 1, suppressSharing: false })), "", "not with sharing's setting off")
        T.eq(Q.reason(with_({ gameActive: true })), "game", "a game in front")
        T.eq(Q.reason(with_({ fullscreenActive: true, appId: "mpv" })), "fullscreen", "a fullscreen film")
        T.eq(Q.reason(with_({ fullscreenActive: true, appId: "Wfica" })), "", "a fullscreen Citrix desktop holds nothing back")
        T.eq(Q.reason(with_({ fullscreenActive: true, appId: "mpv", elsewhere: true })), "",
             "popups sent to another screen are not held either")
        T.eq(Q.reason(with_({ fullscreenActive: true, appId: "steam_app_1", gameActive: true, elsewhere: true })), "game",
             "a game keeps them back on every screen")
        T.eq(Q.reason(with_({ fullscreenActive: true, suppressFullscreen: false })), "", "fullscreen's setting off")
        T.eq(Q.reason(with_({ shares: 2, gameActive: true })), "sharing", "sharing is said first")
        T.eq(Q.reason(null), "", "no state, no reason")
        T.eq(Q.reason(with_({ shares: 1, suppressSharing: "yes" })), "", "only a real true turns a setting on")

        T.finish("NotificationQuietTest")
    }
}
