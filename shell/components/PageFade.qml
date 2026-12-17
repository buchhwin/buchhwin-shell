import QtQuick
import qs.theme

// Fades a panel's content in again when its page changes while it is open; the card's height
// glides meanwhile (ShellPanel). Full motion only, and only once `live`.
//     Loader { id: pageLoader; ...
//         PageFade { target: pageLoader; key: root.page; live: root.openProgress === 1 } }
NumberAnimation {
    property var key
    // Off while the panel opens and closes: the first page comes in with the panel's own fade.
    property bool live: true
    property: "opacity"
    from: 0
    to: 1
    duration: Animations.navigation
    easing.type: Animations.easingEnter
    onKeyChanged: if (live && Animations.motionEnabled && target) restart()
}
