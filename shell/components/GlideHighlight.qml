import QtQuick
import qs.theme

// The selection as one card that glides to the row it marks, the launcher's
// simple list's (round 20) and every list walked by keys or the pointer since
// round 23: a quiet fill with a short accent mark at its left, the same on
// every list, so the row under it keeps the plain inks (Colors.text,
// mutedText). On a panel it is surface2, the inner card's tone the inks are
// measured on (innerBase); on a card (`level`) see there (ColorsTest holds
// the inks on both).
//
// It follows `target`, an item in its own parent's coordinates: a view's
// currentItem as the view's `highlight` (with highlightFollowsCurrentItem
// off - a view that follows by itself pulls a half-shown row into sight,
// pitfall 97), or a row of a column it sits beside. No target hides it; the
// first target after none is taken at once, so the card never flies in from
// the corner.
//
// Nothing runs at rest: the Behaviors only play while the target moves.
Rectangle {
    id: root
    property Item target: null
    // The accent mark; off for cells that are not rows (the emoji grid).
    property bool mark: true
    // Drawn this far inside the target on every side (a cell with a margin).
    property real inset: 0
    // On a card (level 1) the fill does not stack the inner card's tone on
    // the card's: that would take mutedText under 4.5:1. A light card takes
    // innerBase, the inner tone itself - measured on a light panel at its
    // least opacity over black, the darkest it gets, so it is always the
    // step darker than the card. A dark card takes surface1 laid over it, a
    // card on the card: innerBase is the inner tone on the dark panel's
    // colour without its opacity, and a translucent dark card over a lighter
    // wallpaper is brighter than that - the selection read as a dent, or
    // not at all, in every look.
    property int level: 0

    // Glides only once it stands somewhere.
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
