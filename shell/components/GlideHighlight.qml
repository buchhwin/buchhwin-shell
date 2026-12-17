import QtQuick
import qs.theme

// The selection as one card that glides to the row it marks, with a short accent mark, so rows
// keep their plain inks. Follows `target` (with the view's highlightFollowsCurrentItem off, which
// would pull half-shown rows into sight); the first target after none is taken without a glide.
Rectangle {
    id: root
    property Item target: null
    // Off for cells that are not rows (the emoji grid).
    property bool mark: true
    // Drawn this far inside the target on every side (a cell with a margin).
    property real inset: 0
    // On a card the inner tone stacked on the card's would take mutedText under 4.5:1. A light card
    // takes innerBase, a dark one surface1 over it: a translucent dark card can be brighter than innerBase.
    property int level: 0

    property bool settled: false
    readonly property bool glides: Animations.motionEnabled && settled
    onTargetChanged: {
        if (!target) settled = false
        else if (!settled) Qt.callLater(() => { if (root.target) root.settled = true })
    }

    visible: target !== null
    radius: target && target.radius !== undefined && !inset ? target.radius : Metrics.radiusMd
    color: level === 0 ? Colors.surface2 : Colors.surfaceDark ? Colors.surface1 : Colors.innerBase

    Binding on x { when: root.target !== null; value: root.target ? root.target.x + root.inset : 0; restoreMode: Binding.RestoreNone }
    Binding on y { when: root.target !== null; value: root.target ? root.target.y + root.inset : 0; restoreMode: Binding.RestoreNone }
    Binding on width { when: root.target !== null; value: root.target ? root.target.width - root.inset * 2 : 0; restoreMode: Binding.RestoreNone }
    Binding on height { when: root.target !== null; value: root.target ? root.target.height - root.inset * 2 : 0; restoreMode: Binding.RestoreNone }
    Behavior on x { enabled: root.glides; NumberAnimation { duration: Animations.control; easing.type: Animations.easing } }
    Behavior on y { enabled: root.glides; NumberAnimation { duration: Animations.control; easing.type: Animations.easing } }
    Behavior on width { enabled: root.glides; NumberAnimation { duration: Animations.control; easing.type: Animations.easing } }
    Behavior on height { enabled: root.glides; NumberAnimation { duration: Animations.control; easing.type: Animations.easing } }

    Rectangle {
        visible: root.mark
        x: Metrics.spaceXxs
        anchors.verticalCenter: parent.verticalCenter
        width: Metrics.launcherSimpleMark
        height: parent.height * 0.42
        radius: width / 2
        color: Colors.accentFill
    }
}
