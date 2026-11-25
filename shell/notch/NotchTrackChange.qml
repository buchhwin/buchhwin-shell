import QtQuick
import qs.theme
import qs.services
import "../../services/media/MediaLogic.js" as Media

// A track change in the notch, for a few seconds. It is the one of the three
// displays that has no surface of its own to fall back on: a volume key has an
// OSD and a notification has a popup, and a new song has never announced
// itself at all. So this is the whole feature, and on a screen without a notch
// - or with the switch off - nothing happens, which is exactly what happened
// before.
//
// It watches the title rather than the player's state: pause and resume are
// not a new track, and announcing them would make the notch flicker every time
// somebody taps space. And it announces a title once it has held for a moment
// while something plays (MediaLogic.trackHold, announceTrack): a browser
// changes its player's title for every video the pointer rests on, and the
// notch used to show each of YouTube's hover previews by name.
QtObject {
    id: announcer

    readonly property string title: MprisService.title
    readonly property string artist: MprisService.artist
    // The focused screen at the moment the track is announced, as the OSD
    // and the popups take it (round 22). It was the screen of the last panel
    // opened - a monitor the user had left, or one without a notch, where
    // the track showed nowhere.
    property string screenName: ""
    // The first title after the shell starts is not a change, it is what was
    // already playing. Announcing it would put a display in the notch every
    // time the session comes up.
    property bool armed: false
    property bool showing: false
    // When the title last changed (ms), for the burst window.
    property real lastChangeAt: 0

    readonly property bool inNotch: showing && title.length > 0
        && NotchService.takesDisplay("media", screenName)

    function publish() {
        NotchService.setDisplay("media", screenName, inNotch ? {
            kind: "media",
            icon: MprisService.playing ? Icons.play : Icons.pause,
            iconSource: MprisService.artUrl,
            title: title,
            subtitle: artist
        } : null)
    }

    property Connections watcher: Connections {
        target: MprisService
        function onTitleChanged() {
            // A title shown is taken down with its track; the new one waits.
            announcer.showing = false
            hide.stop()
            const now = Date.now()
            const hold = Media.trackHold(now - announcer.lastChangeAt, Metrics.notchTrackSettle, Metrics.notchTrackBurst)
            announcer.lastChangeAt = now
            settle.stop()
            if (!announcer.armed || !announcer.title.length || LockStateService.locked) return
            settle.interval = hold
            settle.restart()
        }
    }

    property Timer settle: Timer {
        onTriggered: {
            if (LockStateService.locked || !Media.announceTrack(MprisService.playing, announcer.title)) return
            const focused = PanelService.focusedScreen()
            announcer.screenName = focused ? focused.name : ""
            announcer.showing = true
            hide.restart()
        }
    }

    property Timer arm: Timer {
        interval: Animations.startupQuiet
        running: true
        onTriggered: announcer.armed = true
    }

    // Under the session lock nobody sees the notch: no track is announced
    // (each was a morph open, a cover load, a hold and a morph closed behind
    // the lock, a playlist's worth overnight), and one on show goes. The
    // unlock announces nothing old; the next new track shows as ever.
    property Connections lock: Connections {
        target: LockStateService
        function onLockedChanged() {
            if (!LockStateService.locked) return
            settle.stop()
            hide.stop()
            announcer.showing = false
        }
    }

    property Timer hide: Timer {
        interval: Metrics.notchTrackTimeout
        onTriggered: announcer.showing = false
    }

    onInNotchChanged: publish()
    onTitleChanged: publish()
}
