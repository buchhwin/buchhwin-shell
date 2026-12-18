import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import "../../services/origin/OriginLogic.js" as Origin
import "../components/PanelPlaceLogic.js" as Place
import "../../services/notifications/NotificationLogic.js" as Logic

// Up to three popups out of the notch on the focused monitor, or in its
// top-right corner when that screen shows none: a notification belongs to the notch, and
// that is what a notch is for. With a fullscreen window on the focused
// monitor and another one free, on that one instead
// (NotificationService.popupScreenName).
PanelWindow {
    id: window
    // Whether there is a popup to place: without one the notch's and the dock's moves
    // (hover, expand, a reveal) are not followed, as nothing is drawn. The first popup
    // brings them in the same turn, before the window maps.
    readonly property bool active: NotificationService.popups.length > 0
    readonly property var targetScreen: NotificationService.popupScreenName.length
        ? (Quickshell.screens.find(item => item.name === NotificationService.popupScreenName) || PanelService.focusedScreen())
        : PanelService.focusedScreen()
    readonly property string screenName: targetScreen ? targetScreen.name : ""
    // The collapsed notch on this screen, or null: a notch hidden behind a
    // fullscreen window reports none and the popups go back to the corner
    // they have always used.
    readonly property var clockRect: active ? LayoutService.notchRect(screenName) : null
    readonly property bool clockOnRight: clockRect !== null && targetScreen !== null && clockRect.x > targetScreen.width / 2
    readonly property real notchInset: LayoutService.notchInset(screenName)
    // The edge the notch stands on: the top, or a side it was dragged to.
    readonly property string notchEdge: LayoutService.notchEdge(screenName)
    readonly property bool notchVertical: notchEdge === "left" || notchEdge === "right"
    readonly property var notch: active ? Origin.notchBody(clockRect, NotchService.states[screenName]) : null
    // Downwards from the top edge, sideways from a notch on a side: the stack
    // grows away from the thing it came out of.
    readonly property var fromNotch: notchVertical
        ? Origin.beside(notch, Metrics.notificationWidth, window.implicitHeight,
                        targetScreen ? targetScreen.width : 0,
                        targetScreen ? targetScreen.height : 0,
                        Metrics.screenMargin, Metrics.spaceSm, notchEdge === "right")
        : Origin.under(notch, Metrics.notificationWidth,
                       targetScreen ? targetScreen.width : 0,
                       Metrics.screenMargin, Metrics.spaceSm)
    // The corner they have always used, when there is no notch to come out of.
    readonly property real cornerTop: Math.max(
        clockOnRight ? clockRect.y + clockRect.height + Metrics.spaceSm : Metrics.screenMargin,
        // A notch on a side takes nothing off the top, so it must not be
        // subtracted from it.
        !notchVertical && window.notchInset >= 0 ? window.notchInset + Metrics.spaceSm : 0)
    readonly property var settled: fromNotch !== null ? fromNotch
        : Origin.atTopRight(Metrics.notificationWidth, targetScreen ? targetScreen.width : 0,
                            cornerTop, Metrics.screenMargin)
    // The dock beside the corner: the stack stands clear of it rather than over it. Read
    // only while the dock is on, so a popup never starts the dock's service.
    readonly property var dockState: active && SettingsService.value("dock.enabled") === true
        ? Object.assign({ position: DockService.position, shown: DockService.shownOn[screenName] === true,
             reach: DockService.reachOn[screenName] || 0 },
           Place.dockSpan(DockService.bodies[screenName], DockService.position,
                          targetScreen ? targetScreen.x : 0, targetScreen ? targetScreen.y : 0))
        : null
    readonly property var place: Place.clearOfDock(settled, Metrics.notificationWidth, window.implicitHeight,
        targetScreen ? targetScreen.width : 0, targetScreen ? targetScreen.height : 0,
        dockState, notchEdge, notchInset, Metrics.spaceSm)

    screen: targetScreen
    // Nothing until there is somewhere to be: a place worked out from a screen
    // whose width is not known yet is the left-hand margin. Nothing under
    // the session lock either: an urgent popup waits there unseen
    // (NotificationService.sessionLocked).
    visible: place !== null && active && !PanelService.isOpen("notifications")
        && !NotificationService.sessionLocked && !remapping
    // A screen that goes away takes a surface mapped there with it for good, even when
    // `screen` falls back: on every screens change it is let go for a turn and made anew.
    property bool remapping: false
    Connections {
        target: Quickshell
        function onScreensChanged() {
            window.remapping = true
            Qt.callLater(() => { window.remapping = false })
        }
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    // One pair of anchors for the surface's whole life; only the margins move: a mapped
    // layer surface does not reliably take a new anchor.
    anchors { top: true; left: true }
    margins {
        top: window.place ? window.place.y : 0
        left: window.place ? window.place.x : 0
    }
    implicitWidth: Metrics.notificationWidth
    implicitHeight: Math.max(1, column.implicitHeight)
    WlrLayershell.namespace: "buchhwin-notification-popup"
    WlrLayershell.layer: WlrLayer.Overlay
    // The keyboard only while a popup has a reply field (KDE Connect's messages) and the
    // pointer is over the popups, or while a reply is typed. Hyprland gives a layer that
    // takes the keys on demand the focus the moment it maps, and again whenever the pointer
    // moves over it, so a stack that asked for them at once would take them from the window
    // being typed in. Asked for once the pointer is here, they come with its next move, and
    // go back to that window when it leaves.
    readonly property bool hasReplies: NotificationService.popups.some(item => item && item.hasInlineReply === true)
    // The card whose reply field has the keys, or null.
    property var replyCard: null
    readonly property bool takesReplies: hasReplies && (stackHover.hovered || replyCard !== null)
    WlrLayershell.keyboardFocus: takesReplies ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    ColumnLayout {
        id: column
        width: parent.width
        spacing: Metrics.spaceSm

        // On the cards' parent: an ancestor keeps the hover while the pointer is over a
        // card's own handlers and buttons.
        HoverHandler { id: stackHover }

        Repeater {
            // A ScriptModel, not the array itself: a Repeater on a plain array rebuilds
            // every delegate whenever the array is assigned, so closing one card would make
            // the others fade in again. The model diffs by identity and keeps the cards
            // that are still there.
            model: ScriptModel { values: NotificationService.popups }
            NotificationCard {
                id: card
                required property var modelData
                Layout.fillWidth: true
                notification: modelData
                popup: true
                // Closed by hand (a click, an action, a reply): seen as well, unlike one that
                // ran out.
                onClosed: {
                    NotificationService.markSeen(modelData)
                    NotificationService.hidePopup(modelData)
                }
                onReplyingChanged: {
                    if (replying) window.replyCard = card
                    else if (window.replyCard === card) window.replyCard = null
                }
                Component.onDestruction: if (window.replyCard === card) window.replyCard = null
                opacity: 0
                Component.onCompleted: opacity = 1
                Behavior on opacity { NumberAnimation { duration: Animations.popupOpen; easing.type: Animations.easingEnter } }

                // It travels out of the notch rather than fading in below it:
                // drawn where it rests and carried back onto the notch while
                // it appears, which is the motion a panel growing out of a
                // pill already makes. `opacity` is the progress, so there is
                // one animation rather than three that have to agree.
                // From where the stack really stands (`place`, which keeps off
                // the dock), so the card still lands on its origin.
                readonly property var homeward: window.fromNotch && window.place && Animations.motionEnabled
                    ? Origin.offsetTo(window.notch,
                                      { x: window.place.x, y: window.place.y + card.y,
                                        width: card.width, height: card.height })
                    : null
                transformOrigin: Item.Center
                scale: card.homeward ? Effects.hoverScaleFrom + (1 - Effects.hoverScaleFrom) * card.opacity : 1
                transform: Translate {
                    x: card.homeward ? card.homeward.x * (1 - card.opacity) : 0
                    y: card.homeward ? card.homeward.y * (1 - card.opacity) : 0
                }

                Timer {
                    id: expiry
                    readonly property int timeout: card.modelData.expireTimeout > 0
                        ? card.modelData.expireTimeout : SettingsService.value("notifications.popupTimeoutMs")
                    interval: timeout
                    running: !card.critical && !card.hovered && !card.replying
                    onTriggered: NotificationService.hidePopup(card.modelData)
                }
                // Replaced in place while it is up (a new message in the same
                // thread): the new words get the whole time again. Only a
                // running timer - one held by the pointer or the notch stays
                // held. A job's progress keeps its time: it is the same news.
                function renewed() {
                    if (expiry.running && !Logic.isProgress(card.modelData)) expiry.restart()
                }
                Connections {
                    target: card.modelData
                    function onSummaryChanged() { card.renewed() }
                    function onBodyChanged() { card.renewed() }
                }
            }
        }
    }
}
