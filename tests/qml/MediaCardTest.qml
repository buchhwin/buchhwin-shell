import Quickshell
import QtQuick
import qs.services
import qs.shell.components
import "Harness.js" as T

// The media card counts as watching the player (MprisService.trackers, a tick a second)
// only while its host is open and it shows the seek bar: a tight tile, as the control
// center's and the dashboard's defaults are, has none and asks for no tick. A card that
// opens the player lights and presses as a tile; one that does not, does neither.
ShellRoot {
    id: root
    property Item box: Item {
        width: 400; height: 600
        MediaCard { id: wide; width: 300; height: 120; shape: "wide"; watched: true; clickOpens: true }
        MediaCard { id: small; y: 200; width: 120; height: 200; shape: "small"; watched: true }
        MediaCard { id: large; y: 300; width: 400; height: 300; shape: "large"; watched: false }
    }
    Component.onCompleted: {
        T.ok(!wide.seekShown && !small.seekShown, "tight cards show no seek bar")
        T.eq(MprisService.trackers, 0, "so an open host with them asks for no tick")
        T.ok(!wide.tracked && !small.tracked && !large.tracked, "and no card counts")
        T.ok(wide.interactive && !small.interactive, "only a card that opens the player is a tile to press")
        T.ok(!wide.hovered && !wide.pressed, "untouched, it is neither hovered nor pressed")
        T.finish("MediaCardTest")
    }
}
