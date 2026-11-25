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
// somebody taps space. A new title shows at once - after a short gather
// (Metrics.notchTrackGather), so its artist and cover, which a player sends
// one by one, come with it - and only while something plays
// (MediaLogic.announceTrack). While tracks are skipped through, the display
// on show stays open and the next one takes its place (NotchDisplayContent
// fades the words and cover over). A browser's player (YouTube and the like,
// MediaLogic.browserPlayer) is never announced; the media card and the
// player still show it (round 24, the user).
QtObject {
    id: announcer

    readonly property string title: MprisService.title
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
    // What is on show, taken when the gather ends, so a skip changes the
    // title, the artist and the cover together.
    property string shownTitle: ""
    property string shownArtist: ""
    property string shownArt: ""

    readonly property bool inNotch: showing && shownTitle.length > 0
        && NotchService.takesDisplay("media", screenName)

    function publish() {
        NotchService.setDisplay("media", screenName, inNotch ? {
            kind: "media",
            icon: MprisService.playing ? Icons.play : Icons.pause,
            iconSource: shownArt,
            title: shownTitle,
            subtitle: shownArtist
        } : null)
    }

    function take() {
        shownTitle = MprisService.title
        shownArtist = MprisService.artist
        shownArt = MprisService.artUrl
        publish()
    }

    property Connections watcher: Connections {
        target: MprisService
        function onTitleChanged() {
            gather.stop()
            if (!announcer.armed || LockStateService.locked) return
            // Nothing to name, or a browser's: what is on show goes.
            if (!announcer.title.length || Media.browserPlayer(MprisService.active)) {
                hide.stop()
                announcer.showing = false
                return
            }
            gather.restart()
        }
        // The artist and the cover of the track on show, arriving after it
        // (a remote cover is fetched first): taken in place.
        function onArtistChanged() { if (announcer.showing && !gather.running) announcer.take() }
        function onArtUrlChanged() { if (announcer.showing && !gather.running) announcer.take() }
        function onPlayingChanged() { if (announcer.showing) announcer.publish() }
    }

    property Timer gather: Timer {
        interval: Metrics.notchTrackGather
        onTriggered: {
            // Paused, the next title is not news; the one on show is stale.
            if (LockStateService.locked || !Media.announceTrack(MprisService.playing, announcer.title)
                    || Media.browserPlayer(MprisService.active)) {
                hide.stop()
                announcer.showing = false
                return
            }
            if (!announcer.showing) {
                const focused = PanelService.focusedScreen()
                announcer.screenName = focused ? focused.name : ""
            }
            announcer.take()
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
            gather.stop()
            hide.stop()
            announcer.showing = false
        }
    }

    property Timer hide: Timer {
        interval: Metrics.notchTrackTimeout
        onTriggered: announcer.showing = false
    }

    onInNotchChanged: publish()
}
