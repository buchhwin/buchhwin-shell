import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/audio/AudioLabelLogic.js" as L

// AudioLabelLogic: a device's name split into the port (the row's title) and
// the card (the line under it). The names are the ones PipeWire gives this
// laptop's ALSA card, which only differ in their last words.
ShellRoot {
    Component.onCompleted: {
        const card = "Ryzen HD Audio Controller"
        T.eq(L.split(card + " Speaker", "Speaker", []), { title: "Speaker", subtitle: card },
             "the port PipeWire appended is the title, even for the only output")
        T.eq(L.split(card + " Digital Microphone", "", [card + " Stereo Microphone"]),
             { title: "Digital Microphone", subtitle: card },
             "without a port, the words shared with another device of the list are the card")
        T.eq(L.split(card + " Stereo Microphone", "", [card + " Digital Microphone", "USB Headset Mono"]),
             { title: "Stereo Microphone", subtitle: card }, "the longest share with any other device counts")
        T.eq(L.split("WH-1000XM4", "Headset", ["Ryzen HD Audio Controller Speaker"]), { title: "WH-1000XM4", subtitle: "" },
             "a port the label does not end with, and nothing shared: the label stays whole")
        T.eq(L.split("Speaker", "Speaker", []), { title: "Speaker", subtitle: "" }, "a label that is only the port stays whole")
        T.eq(L.split(card, "", [card + " Speaker"]), { title: card, subtitle: "" },
             "a label that is all card stays whole rather than leaving no title")
        T.eq(L.split("Twin Headset", "", ["Twin Headset"]), { title: "Twin Headset", subtitle: "" },
             "two devices of the same name: nothing to tell them apart by, the whole name")
        T.eq(L.split("  " + card + "   Speaker ", " Speaker", []), { title: "Speaker", subtitle: card }, "spaces do not matter")
        T.eq(L.split("", "", []), { title: "", subtitle: "" }, "nothing")
        T.eq(L.sharedWords(["a", "b", "c"], ["a", "b", "d"]), 2, "shared leading words")

        // The volume popup's header: a profile that names no device goes, a port stays.
        T.eq(L.withoutProfile("Razer Barracuda X 2.4 Analog Stereo", "Analog Stereo"), "Razer Barracuda X 2.4",
             "a USB headset: its name, without 'Analog Stereo'")
        T.eq(L.withoutProfile("Jabra Evolve2 65 Mono", "Mono"), "Jabra Evolve2 65", "nor 'Mono'")
        T.eq(L.withoutProfile(card + " Analog Surround 5.1", "Analog Surround 5.1"), card, "nor a surround profile")
        T.eq(L.withoutProfile(card + " Speaker", "Speaker"), card + " Speaker", "a port that names the device stays")
        T.eq(L.withoutProfile(card + " Digital Stereo (HDMI)", "Digital Stereo (HDMI)"), card + " Digital Stereo (HDMI)",
             "so does the HDMI output's")
        T.eq(L.withoutProfile("Analog Stereo", "Analog Stereo"), "Analog Stereo", "a label that is only the profile stays whole")
        T.eq(L.withoutProfile("WH-1000XM4", ""), "WH-1000XM4", "no profile known: the label")
        T.eq(L.groupByName(["Spotify", "HdxRtcEngine", "HdxRtcEngine", "Firefox", "HdxRtcEngine"]),
             [{ key: "Spotify", indices: [0] }, { key: "HdxRtcEngine", indices: [1, 2, 4] }, { key: "Firefox", indices: [3] }],
             "one row per app name, in the order the apps first appear")
        T.eq(L.groupByName([]), [], "no stream, no row")
        T.eq(L.iconCandidates({ "application.name": "Spotify", "application.process.binary": "spotify" }), ["spotify"],
             "no icon named: the program, its name only once")
        T.eq(L.iconCandidates({ "application.icon-name": "firefox", "application.name": "Firefox", "application.process.binary": "firefox-bin" }),
             ["firefox", "firefox-bin"], "the app's own icon first")
        T.eq(L.iconCandidates({ "application.name": "HdxRtcEngine", "application.process.binary": "HdxRtcEngine" }),
             ["HdxRtcEngine", "hdxrtcengine", "Citrix-Receiver"], "Citrix's sound engine tries Citrix's icon")
        T.eq(L.iconCandidates({}), [], "nothing known, nothing to try")
        T.eq([L.isCitrix({ "application.process.binary": "HdxRtcEngine" }), L.isCitrix({ "application.process.binary": "wfica" }),
              L.isCitrix({ "application.process.binary": "spotify" }), L.isCitrix({})], [true, true, false, false],
             "Citrix by its sound engine's program")
        T.finish("AudioLabelTest")
    }
}
