import QtQuick
import qs.theme

// The selection as one card that glides to the row it marks, the launcher's
// simple list's (round 20) and every list walked by keys or the pointer since
// round 23: a quiet surface2 fill with a short accent mark at its left, the
// same on every list, so the row under it keeps the plain inks (Colors.text,
// mutedText - measured on innerBase, which is this fill on a panel; on a card
// it takes innerBase itself, `level`).
//
// It follows `target`, an item in its own parent's coordinates: a view's
// currentItem as the view's `highlight` (with highlightFollowsCurrentItem
// off - a view that follows by itself pulls a half-shown row into sight,
// pitfall 97), or a row of a column it sits beside. No target hides it; the
// first target after none is taken at once, so the card never flies in from
// the corner. `free` leaves its place to a view that moves it itself.
//
// Nothing runs at rest: the Behaviors only play while the target moves.
Rectangle {
    id: root
    property Item target: null
    property bool free: false
    // The accent mark; off for cells that are not rows (the emoji grid).
    property bool mark: true
    // Drawn this far inside the target on every side (a cell with a margin).
    property real inset: 0
    // On a card (level 1) the fill does not stack on the card's: it is the
    // inner card's own tone, the one the inks are measured on.
    property int level: 0

    // Glides only once it stands somewhere.
    property bool settled: false
    readonly property bool glides: Animations.motionEnabled && settled
    onTargetChanged: {
        if (!target) settled = false
        else if (!settled) Qt.callLater(() => { if (root.target) root.settled = true })
    }

    visible: free || target !== null
    radius: target && target.radius !== undefined && !inset ? target.radius : Metrics.radiusMd
    color: level > 0 ? Colors.innerBase : Colors.surface2

    Binding on x { when: !root.free && root.target !== null; value: root.target ? root.target.x + root.inset : 0; restoreMode: Binding.RestoreNone }
    Binding on y { when: !root.free && root.target !== null; value: root.target ? root.target.y + root.inset : 0; restoreMode: Binding.RestoreNone }
    Binding on width { when: !root.free && root.target !== null; value: root.target ? root.target.width - root.inset * 2 : 0; restoreMode: Binding.RestoreNone }
    Binding on height { when: !root.free && root.target !== null; value: root.target ? root.target.height - root.inset * 2 : 0; restoreMode: Binding.RestoreNone }
    Behavior on x { enabled: root.glides && !root.free; NumberAnimation { duration: Animations.control; easing.type: Animations.easing } }
    Behavior on y { enabled: root.glides && !root.free; NumberAnimation { duration: Animations.control; easing.type: Animations.easing } }
    Behavior on width { enabled: root.glides && !root.free; NumberAnimation { duration: Animations.control; easing.type: Animations.easing } }
    Behavior on height { enabled: root.glides && !root.free; NumberAnimation { duration: Animations.control; easing.type: Animations.easing } }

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
