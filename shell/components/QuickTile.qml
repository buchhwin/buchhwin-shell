import QtQuick
import QtQuick.Layouts
import qs.theme

// Control-center tile: a pill whose filled circle is the switch's state. With a
// page of its own, the circle switches and the rest of the tile opens the page.
ShellCard {
    id: root
    property string icon: ""
    property string title: ""
    // Only what the glyph cannot say; never "On" or "Off", which the circle shows.
    property string subtitle: ""
    property bool checked: false
    // `false` for a tile that is no switch: the click is `activated`.
    property bool showToggle: true
    property bool showChevron: false
    // leavesPanel: the chevron opens Settings rather than a page of this panel.
    property bool leavesPanel: false
    property bool available: true
    // Opt-in: only surfaces where arrow keys do not already navigate set it.
    property bool focusOnTab: false
    signal toggled(bool checked)
    signal activated()
    signal detailsRequested()

    // As FitLogic names the cell's shape; outside a sized surface it keeps the row.
    property string shape: "small"
    readonly property bool iconOnly: shape === "icon"
    readonly property bool stacked: shape === "tall"

    readonly property bool down: tileMouse.pressed && tileMouse.containsMouse
    // The state a click asked for, held while the service gets there in steps
    // (rfkill, NetworkManager, a tunnel), so the circle does not flicker;
    // released once the real state has stood a moment or on timeout.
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
    // The glyph holds with the circle: `heldIcon` shows from the click until
    // the request settles and `iconSettled`, so the service's steps do not flicker.
    property string heldIcon: ""
    property bool iconSettled: true
    property bool glyphHeld: false
    readonly property string shownIcon: glyphHeld && heldIcon.length ? heldIcon : icon
    function releaseGlyph() { if (glyphHeld && !requestPending && iconSettled) glyphHeld = false }
    // Later, not inside the change: `icon` and `iconSettled` update through
    // two bindings, and releasing between them flashes the old glyph.
    onRequestPendingChanged: Qt.callLater(releaseGlyph)
    onIconSettledChanged: Qt.callLater(releaseGlyph)
    Timer { id: glyphTimer; interval: root.requestTimeout; onTriggered: root.glyphHeld = false }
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
    // Every key asks `available`: the device may go while the tile has focus.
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

    // A dimmed tile neither lights up nor answers: there is nothing to switch.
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

    component StateCircle: Rectangle {
        id: stateCircle
        property real diameter: Metrics.tileCircle
        implicitWidth: diameter
        implicitHeight: diameter
        width: diameter
        height: diameter
        radius: diameter / 2
        readonly property bool hot: root.splitTargets && circleMouse.containsMouse
        color: root.lit ? (hot ? Colors.accentFillHover : Colors.accentFill) : (hot ? Colors.trackHover : Colors.track)
        Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
        scale: root.splitTargets && circleMouse.pressed && circleMouse.containsMouse ? Effects.pressScale : 1
        Behavior on scale { NumberAnimation { duration: Animations.press; easing.type: Animations.easing } }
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
            // A form swapped under the pointer takes its hover and press with it.
            Component.onDestruction: {
                if (containsMouse) root.circleHovered = false
                if (pressed) root.circlePressed = false
            }
        }
        // Cross-fade, new in quick and old out late, so the circle never blinks empty.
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

    // The line under the title grows into place, so the title glides instead
    // of jumping; the last words stay drawn while it folds away.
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

    // Only the shown form is built: each carries a circle with its mouse, glyphs and fade.
    Loader {
        anchors.fill: parent
        sourceComponent: root.iconOnly ? iconForm : root.stacked ? stackedForm : rowForm
    }

    // ---- icon: the circle alone -----------------------------------------
    Component {
        id: iconForm
        Item {
            StateCircle {
                anchors.centerIn: parent
                diameter: Math.min(Metrics.tileCircle, root.height - Metrics.spaceXs * 2, root.width - Metrics.spaceXs * 2)
            }
        }
    }

    // ---- stacked: the circle over the title -----------------------------
    Component {
        id: stackedForm
        Item {
            ColumnLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Metrics.spaceMd
                anchors.rightMargin: Metrics.spaceMd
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
        }
    }

    // ---- row: the circle, the title, the line under it ------------------
    Component {
        id: rowForm
        Item {
            RowLayout {
                // The circle sits as far from top, bottom and left: concentric with the pill's end.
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
    }
}
