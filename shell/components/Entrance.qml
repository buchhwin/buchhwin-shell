import QtQuick
import qs.theme

// A row's entrance as its list appears: up from a little lower and faded in, one row after another.
// Plays when `since` changes, or as a row is made right after an opening or with `always`; past
// `limit` rows the opening uses the last step, or a long list would fill from the bottom.
Translate {
    id: root
    property Item item: null
    property int index: 0
    // A time stamp (Date.now()) of the list's opening; 0 = never.
    property real since: 0
    property bool always: false
    property int limit: Metrics.launcherSimpleRows
    property real distance: Metrics.spaceMd

    function play(opening) {
        if (!item || !item.visible || !Animations.motionEnabled || index < 0 || (!opening && index >= limit)) return
        if (!entrance) entrance = entranceMaker.createObject(root)
        entrance.stop()
        item.opacity = 0
        root.y = distance
        entrance.start()
    }
    // A row made later than this after the opening is a filter's, not the opening's: it is just there.
    readonly property int window: Animations.popupOpen + Animations.control
    onSinceChanged: if (since > 0) play(true)
    Component.onCompleted: {
        if (since > 0 && Date.now() - since < window) play(true)
        else if (always) play(false)
    }

    // Made on the first play: a row made after the opening, or any row with motion off,
    // never plays one, and a grid of them would hold five objects a cell for nothing.
    property SequentialAnimation entrance: null
    readonly property Component entranceMaker: Component {
        SequentialAnimation {
            PauseAnimation { duration: Math.max(0, Math.min(root.index, root.limit - 1)) * Animations.stagger }
            ParallelAnimation {
                NumberAnimation { target: root.item; property: "opacity"; to: 1; duration: Animations.hover; easing.type: Animations.easingEnter }
                NumberAnimation { target: root; property: "y"; to: 0; duration: Animations.control; easing.type: Animations.easingEnter }
            }
        }
    }
}
