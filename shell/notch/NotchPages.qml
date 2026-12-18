import QtQuick
import qs.theme
import qs.services

// The open notch's pages: Start - the time, the day, what plays, the workspaces and the
// day's next event - and under it what is playing, the weather, the month, the timer and
// the stopwatch, a note and a checklist, the system's load. Start is as tall as its own
// line, and every other page is one larger size (Metrics.notchPage*): turning from Start
// the notch grows. The notch decides which page shows (Notch.qml `page`, paged by the
// wheel, two fingers or the dots here).
// Only the page shown is built: each is a file loaded by its path when it is turned to
// (none is compiled with the notch at the start) and let go once it has turned away. A turn
// is a short slide with a fade at the notch's content pace; a fade alone in reduced motion,
// nothing in Off.
Item {
    id: root
    required property var notch
    property string page: "start"
    // 1: the page comes from below (the next one), -1: from above.
    property int direction: 1
    property bool clockHidden: false
    signal clockClicked()

    implicitWidth: Metrics.notchPageWidth
    implicitHeight: shownSlot.pageHeight

    // The page shown, and what the notch asks of it: the time for the clock
    // that travels (Start's alone), and what it draws for `notch get`.
    readonly property Item shownSlot: firstCurrent ? first : second
    readonly property Item clock: shownSlot.name === "start" && shownSlot.item ? shownSlot.item.clock : null
    readonly property var bodyTypes: shownSlot.item && shownSlot.item.bodyTypes ? shownSlot.item.bodyTypes
        : shownSlot.name.length ? [shownSlot.name] : []
    // A field of the page shown has the keys (Notch.qml `typing`): a page sliding out has
    // no say, whatever its fields still hold.
    readonly property bool typing: shownSlot.item !== null && shownSlot.item.typing === true

    readonly property var files: ({ start: "NotchSimple.qml", media: "NotchPageMedia.qml", weather: "NotchPageWeather.qml",
                                    calendar: "NotchPageCalendar.qml", timer: "NotchPageTimer.qml", notes: "NotchPageNotes.qml",
                                    system: "NotchPageSystem.qml" })
    // Turned while the notch opens (its content not shown yet) or closes:
    // at once, nobody sees it.
    readonly property bool animates: Animations.enabled && notch.contentShown

    property bool firstCurrent: true
    onPageChanged: turn()
    Component.onCompleted: first.enter(page, 0)
    function turn() {
        const leaving = firstCurrent ? first : second
        const coming = firstCurrent ? second : first
        if (leaving.name === page) return
        coming.enter(page, animates ? direction : 0)
        leaving.leave(animates ? direction : 0)
        firstCurrent = !firstCurrent
    }

    component PageSlot: Loader {
        id: slot
        property string name: ""
        property bool current: false
        width: root.width
        height: pageHeight
        // Start's own height, the other pages' one.
        readonly property real pageHeight: name === "start" ? (item ? item.implicitHeight : 0) : Metrics.notchPageHeight
        visible: name.length > 0
        // How far a page travels as it turns: a step, not the whole height.
        readonly property real travel: Animations.motionEnabled ? Metrics.spaceXxl * 2 : 0
        transform: Translate { id: shift }
        function enter(next, way) {
            motion.stop()
            current = true
            name = next
            const props = next === "start" ? { notch: root.notch, showEvent: true } : { notch: root.notch }
            setSource(Qt.resolvedUrl(root.files[next] || root.files.start), props)
            if (way === 0) { shift.y = 0; opacity = 1; return }
            shift.y = way * travel
            opacity = 0
            moveTo.to = 0
            fadeTo.to = 1
            motion.start()
        }
        function leave(way) {
            motion.stop()
            current = false
            if (way === 0) { name = ""; source = ""; return }
            moveTo.to = -way * travel
            fadeTo.to = 0
            motion.start()
        }
        onLoaded: if (name === "start") {
            item.clockHidden = Qt.binding(() => root.clockHidden)
            item.clockClicked.connect(root.clockClicked)
        }
        ParallelAnimation {
            id: motion
            NumberAnimation { id: moveTo; target: shift; property: "y"; duration: Animations.notchContentFade; easing.type: Animations.easing }
            NumberAnimation { id: fadeTo; target: slot; property: "opacity"; duration: Animations.notchContentFade; easing.type: Animations.easing }
            onFinished: if (!slot.current) { slot.name = ""; slot.source = "" }
        }
    }
    PageSlot { id: first }
    PageSlot { id: second }

    // Where the page shown stands among them: a dot each at the right edge,
    // the shown one a short bar in the notch's accent; a click on one turns
    // to it. Only with more than one page.
    Column {
        id: dots
        visible: root.notch.pageList.length > 1
        anchors.right: parent.right
        anchors.rightMargin: Math.round((Metrics.notchExpandedPadding + Metrics.notchSimpleSide - Metrics.notchPageDot) / 2)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Metrics.spaceXs
        Repeater {
            model: root.notch.pageList
            Item {
                id: dot
                required property string modelData
                readonly property bool shown: modelData === root.page
                width: Metrics.notchPageDot
                height: shown ? Metrics.notchPageDotLong : Metrics.notchPageDot
                Behavior on height { NumberAnimation { duration: Animations.move(Animations.hover); easing.type: Animations.easing } }
                Accessible.role: Accessible.Button
                Accessible.name: modelData
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: dot.shown ? Colors.notchAccent : dotMouse.containsMouse ? Colors.notchText : Colors.notchSubtleText
                }
                // A larger target than the dot: a few pixels are hard to hit.
                MouseArea {
                    id: dotMouse
                    anchors.fill: parent
                    anchors.margins: -Metrics.spaceXs
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.notch.showPage(dot.modelData)
                }
            }
        }
    }
}
