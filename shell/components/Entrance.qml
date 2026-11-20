import QtQuick
import qs.theme

// A row's entrance as its list appears, the launcher's simple list's
// (round 20) and every walked list's since round 23: in from a little lower
// and faded up, one row after another (`index` x Animations.stagger). Set as
// the row's transform: `transform: Entrance { item: row; index: row.index;
// since: panel.openedAt }`.
//
// It plays when `since` changes (the list was opened or shown again - rows
// that were kept), and as a row is made if the list appeared within the
// last moment (rows made for the opening) or `always` (a keyed list whose
// new rows come in as the query changes: the launcher). Only the first
// `limit` rows, only visible ones, never under reduced motion; nothing runs
// at rest.
Translate {
    id: root
    property Item item: null
    property int index: 0
    // A time stamp (Date.now()) of the list's opening; 0 = never.
    property real since: 0
    property bool always: false
    property int limit: Metrics.launcherSimpleRows
    property real distance: Metrics.spaceMd

    function play() {
        if (!item || !item.visible || !Animations.motionEnabled || index < 0 || index >= limit) return
        entrance.stop()
        item.opacity = 0
        root.y = distance
        entrance.start()
    }
    // A row made later than this after the opening is a filter's, not the
    // opening's: it is just there.
    readonly property int window: Animations.popupOpen + Animations.control
    onSinceChanged: if (since > 0) play()
    Component.onCompleted: if (always || (since > 0 && Date.now() - since < window)) play()

    property SequentialAnimation entrance: SequentialAnimation {
        PauseAnimation { duration: Math.max(0, root.index) * Animations.stagger }
        ParallelAnimation {
            NumberAnimation { target: root.item; property: "opacity"; to: 1; duration: Animations.hover; easing.type: Animations.easingEnter }
            NumberAnimation { target: root; property: "y"; to: 0; duration: Animations.control; easing.type: Animations.easingEnter }
        }
    }
}
