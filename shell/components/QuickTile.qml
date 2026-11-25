import QtQuick
import QtQuick.Layouts
import qs.theme

// Control-center tile: a switch as a pill (round 24, after the user's
// reference). The filled circle around the glyph is the state - the accent
// when on, the quiet track tone when off. A tile with a page of its own
// (`showChevron`: the Wi-Fi list, the Bluetooth devices, ...) is two
// targets, each with its own hover: the circle is the switch, the rest of
// the tile opens the page (the user, 25.11.); a right-click or Return opens
// it too. A tile without a page is the switch all over. No chevron is
// drawn and no tooltip says any of it (signs, not words).
//
// Three forms, one per shape of the cell it was given (`shape`, from
// FitLogic; the surface hands it over):
//
//   icon     a single row - the circle alone
//   stacked  four rows or more in one column - the circle above the title,
//            which is what height without width is good for
//   row      everything else: the circle, the title, the line under it
ShellCard {
    id: root
    property string icon: ""
    property string title: ""
    // Only what the glyph cannot say (a network's name, a device, an "until");
    // never "On" or "Off", which the circle shows.
    property string subtitle: ""
    property bool checked: false
    // A tile that is no switch (`false`): the click is `activated`.
    property bool showToggle: true
    property bool showChevron: false
    // The chevron leads to another page of this panel; leavesPanel says it
    // opens Settings instead, which is a different promise.
    property bool leavesPanel: false
    property bool available: true
    // Opt-in keyboard focus, like ShellButton and ShellToggle: only surfaces
    // where arrow keys do not already navigate switch it on.
    property bool focusOnTab: false
    signal toggled(bool checked)
    signal activated()
    signal detailsRequested()

    // The shape of the cell, as FitLogic names it. A tile used outside a
    // surface the user sizes keeps the row.
    property string shape: "small"
    readonly property bool iconOnly: shape === "icon"
    readonly property bool stacked: shape === "tall"

    readonly property bool down: tileMouse.pressed && tileMouse.containsMouse
    // **The state a click asked for, held** (round 24, the user: switching
    // Wi-Fi on, the circle "buggt rum"). A service gets there in steps:
    // NetworkManager lifts the radio's block (the adapter counts as
    // unavailable until then) and only then says enabled, a tunnel takes
    // seconds, BlueZ powers up after its rfkill. The circle went off-dim,
    // on-dim, on - or back and forth - with every step. Now it goes to the
    // asked state once, holds it while the service is busy, and settles on
    // the real one when that has stood a moment (or after
    // Animations.switchRequestTimeout: a request that failed goes back
    // once). `holdsRequest: false` for a tile whose click does not switch
    // anything (VPN without a tunnel opens Settings).
    property bool holdsRequest: true
    property bool requestPending: false
    property bool requested: false
    readonly property bool shownChecked: requestPending ? requested : checked
    readonly property bool shownAvailable: requestPending || available
    onCheckedChanged: {
        if (!requestPending) return
        if (checked === requested) settleTimer.restart()
        else settleTimer.stop()
    }
    Timer { id: settleTimer; interval: Animations.popupOpen; onTriggered: root.requestPending = false }
    property int requestTimeout: Animations.switchRequestTimeout
    Timer { id: requestTimer; interval: root.requestTimeout; onTriggered: { settleTimer.stop(); root.requestPending = false } }
    readonly property bool lit: root.shownChecked && root.shownAvailable
    // **The glyph holds with the circle** (round 24, the user: switching
    // Wi-Fi on, its glyph "blinkt kurz"). Under a held request the service's
    // steps changed it each time - Wi-Fi off, the empty fan while it looks
    // for a network, the signal - and every change was a fade out and in.
    // A tile that names `heldIcon` (the asked state's plain glyph, by
    // `requested`) shows that from the click until the request has settled
    // and the page says the real glyph is final (`iconSettled`: Wi-Fi
    // connected, or off), then changes once, cross-faded. Never longer than
    // the request's own timeout.
    property string heldIcon: ""
    property bool iconSettled: true
    property bool glyphHeld: false
    readonly property string shownIcon: glyphHeld && heldIcon.length ? heldIcon : icon
    function releaseGlyph() { if (glyphHeld && !requestPending && iconSettled) glyphHeld = false }
    // Later, not inside the change: `icon` and `iconSettled` follow one
    // service change (Wi-Fi's network) through two bindings, and let go
    // between them the glyph showed the old state for a frame.
    onRequestPendingChanged: Qt.callLater(releaseGlyph)
    onIconSettledChanged: Qt.callLater(releaseGlyph)
    Timer { id: glyphTimer; interval: root.requestTimeout; onTriggered: root.glyphHeld = false }
    // The circle is a target of its own on a tile with a page; the tile's
    // hover and press then leave it out.
    readonly property bool splitTargets: root.showChevron && root.showToggle
    property bool circleHovered: false
    property bool circlePressed: false

    function press() {
        if (!root.available) return
        if (!root.showToggle) { root.activated(); return }
        const next = !root.shownChecked
        if (root.holdsRequest) {
            root.requested = next
            root.requestPending = true
            requestTimer.restart()
            if (root.heldIcon.length) { root.glyphHeld = true; glyphTimer.restart() }
            // Asked back to where it stands: nothing to wait for.
            if (root.checked === next) settleTimer.restart()
            else settleTimer.stop()
        }
        root.toggled(next)
    }
    function openDetails() {
        if (root.available && root.showChevron) root.detailsRequested()
    }

    activeFocusOnTab: focusOnTab && available
    // Every way in asks `available`, like ShellToggle's `enabledState`: a tile
    // that loses its device while it has the focus must not act on a key.
    Keys.onSpacePressed: root.press()
    Keys.onReturnPressed: root.showChevron ? root.openDetails() : root.press()
    Keys.onEnterPressed: root.showChevron ? root.openDetails() : root.press()
    Accessible.role: root.showToggle ? Accessible.CheckBox : Accessible.Button
    Accessible.name: root.title
    Accessible.description: root.subtitle
    Accessible.checkable: root.showToggle
    Accessible.checked: root.shownChecked
    Accessible.onToggleAction: root.press()
    Accessible.onPressAction: root.press()
    FocusRing { active: root.activeFocus; controlRadius: root.radius }

    interactive: true
    hovered: tileMouse.containsMouse && !(splitTargets && circleHovered)
    pressed: down && !(splitTargets && circlePressed)
    radius: Metrics.tileRadius
    implicitHeight: Metrics.tileHeight
    opacity: shownAvailable ? 1 : Effects.disabledOpacity
    Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }

    // A dimmed tile neither lights up nor answers: without the device there
    // is nothing to switch, and a hover would promise otherwise.
    MouseArea {
        id: tileMouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.available
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton || root.splitTargets) root.openDetails()
            else root.press()
        }
    }

    // The state: filled with the accent while on, a quiet circle while off.
    component StateCircle: Rectangle {
        id: stateCircle
        property real diameter: Metrics.tileCircle
        implicitWidth: diameter
        implicitHeight: diameter
        width: diameter
        height: diameter
        radius: diameter / 2
        // Off, the sliders' track: every tile keeps its circle, and only the
        // fill says on or off. Its own hover where it is a target of its own.
        readonly property bool hot: root.splitTargets && circleMouse.containsMouse
        color: root.lit ? (hot ? Colors.accentFillHover : Colors.accentFill) : (hot ? Colors.trackHover : Colors.track)
        Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
        scale: root.splitTargets && circleMouse.pressed && circleMouse.containsMouse ? Effects.pressScale : 1
        Behavior on scale { NumberAnimation { duration: Animations.press; easing.type: Animations.easing } }
        // The switch, on a tile with a page; on the others the tile is.
        MouseArea {
            id: circleMouse
            anchors.fill: parent
            visible: stateCircle.visible
            enabled: root.available && root.splitTargets
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onContainsMouseChanged: root.circleHovered = containsMouse
            onPressedChanged: root.circlePressed = pressed
            onClicked: root.press()
        }
        // A change of glyph is a cross-fade: the new one comes up over the
        // old, which goes as it arrives (in quick, out late), so the circle
        // is never without one - fading the old out first and the new in
        // after showed as a blink.
        property bool frontA: true
        ShellIcon {
            id: glyphA
            anchors.centerIn: parent
            size: Math.min(Metrics.iconMd, parent.diameter / 2)
            color: root.lit ? Colors.accentFillText : Colors.text
            Component.onCompleted: glyph = root.shownIcon
        }
        ShellIcon {
            id: glyphB
            anchors.centerIn: parent
            size: glyphA.size
            color: glyphA.color
            opacity: 0
        }
        Connections {
            target: root
            function onShownIconChanged() {
                const front = stateCircle.frontA ? glyphA : glyphB
                const back = stateCircle.frontA ? glyphB : glyphA
                glyphFade.stop()
                if (front.glyph === root.shownIcon) { front.opacity = 1; back.opacity = 0; return }
                back.glyph = root.shownIcon
                stateCircle.frontA = !stateCircle.frontA
                if (!Animations.enabled || !stateCircle.visible) { back.opacity = 1; front.opacity = 0; return }
                fadeIn.target = back
                fadeOut.target = front
                glyphFade.start()
            }
        }
        ParallelAnimation {
            id: glyphFade
            NumberAnimation { id: fadeIn; property: "opacity"; to: 1; duration: Animations.hover; easing.type: Animations.easing }
            NumberAnimation { id: fadeOut; property: "opacity"; to: 0; duration: Animations.hover; easing.type: Animations.easingLeave }
        }
    }

    // The line under the title comes and goes by growing into its place and
    // fading (round 24, the user: the Wi-Fi tile's title jumped up as the
    // network's name appeared): the title glides to its new middle. The
    // last words stay drawn while the line folds away.
    component Subline: ShellText {
        id: subline
        readonly property bool wanted: root.subtitle.length > 0
        property string kept: root.subtitle
        text: wanted ? root.subtitle : kept
        role: "small"
        muted: true
        visible: wanted || opacity > 0
        opacity: wanted ? 1 : 0
        clip: true
        Layout.preferredHeight: wanted ? implicitHeight : 0
        Behavior on opacity { enabled: Animations.enabled; NumberAnimation { duration: Animations.control; easing.type: Animations.easing } }
        Behavior on Layout.preferredHeight { enabled: Animations.enabled; NumberAnimation { duration: Animations.control; easing.type: Animations.easing } }
        Connections {
            target: root
            function onSubtitleChanged() { if (root.subtitle.length) subline.kept = root.subtitle }
        }
    }

    // ---- icon: the circle alone -----------------------------------------
    StateCircle {
        anchors.centerIn: parent
        visible: root.iconOnly
        diameter: Math.min(Metrics.tileCircle, root.height - Metrics.spaceXs * 2, root.width - Metrics.spaceXs * 2)
    }

    // ---- stacked: the circle over the title -----------------------------
    ColumnLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Metrics.spaceMd
        anchors.rightMargin: Metrics.spaceMd
        visible: root.stacked
        spacing: Metrics.spaceSm

        StateCircle { Layout.alignment: Qt.AlignHCenter }
        ShellText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.title
            font.weight: Typography.semibold
        }
        Subline {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
        }
    }

    // ---- row: the circle, the title, the line under it ------------------
    RowLayout {
        visible: !root.iconOnly && !root.stacked
        // Centred in the cell rather than stretched across it, and the circle
        // as far from the pill's top, bottom and left edge alike: concentric
        // with its round end.
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: (Math.min(root.height, Metrics.tileHeight) - circle.diameter) / 2
        anchors.rightMargin: Metrics.spaceLg
        spacing: Metrics.spaceMd

        StateCircle {
            id: circle
            diameter: Math.min(Metrics.tileCircle, root.height - Metrics.spaceXs * 2)
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            ShellText { Layout.fillWidth: true; text: root.title; font.weight: Typography.semibold }
            Subline { Layout.fillWidth: true }
        }
    }
}
