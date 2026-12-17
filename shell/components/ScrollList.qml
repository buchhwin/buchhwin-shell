import QtQuick
import qs.theme

// A list card that grows with its content up to maxHeight. It insets its content because a
// Rectangle does not clip children to its radius; `card: false` is for rows that are cards already.
Item {
    id: root
    default property alias content: column.data
    // Exposed so a drag near the edge can scroll the list it sits in.
    readonly property alias view: flick
    property string title: ""
    property real maxHeight: 360
    property bool card: true
    property real padding: card ? Metrics.spaceXs : 0
    // The inset every titled card has (CardSection). Rows start right under the title: a row carries
    // its own air, and an extra gap would cut the last row of lists sized in rows.
    readonly property real titleInset: card ? Metrics.spaceLg : 0
    readonly property real headHeight: title.length > 0
        ? Math.max(0, titleInset - padding) + head.implicitHeight : 0
    readonly property real contentMax: Math.max(0, maxHeight - padding * 2 - headHeight)

    implicitHeight: Math.min(column.implicitHeight, contentMax) + padding * 2 + headHeight

    ShellCard {
        anchors.fill: parent
        visible: root.card
    }

    ShellText {
        id: head
        visible: root.title.length > 0
        text: root.title
        role: "title"
        elide: Text.ElideRight
        x: root.titleInset
        y: Math.max(root.padding, root.titleInset)
        width: Math.max(0, root.width - x * 2)
    }

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.margins: root.padding
        anchors.topMargin: root.padding + root.headHeight
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollFeel { id: feel; view: flick }

        Column {
            id: column
            width: flick.width
            spacing: Metrics.spaceXxs
        }
    }

    // A hint that there is more below: a bare Flickable says nothing about it.
    Rectangle {
        id: hint
        visible: flick.contentHeight > flick.height + 1
        x: flick.x + flick.width - width
        y: flick.y + flick.visibleArea.yPosition * flick.height
        width: Metrics.scrollHintWidth
        height: Math.max(Metrics.spaceLg, flick.visibleArea.heightRatio * flick.height)
        radius: width / 2
        color: Colors.scrollHint
        opacity: flick.moving || feel.scrolling ? 1 : Effects.mutedOpacity
        Behavior on opacity {
            NumberAnimation { duration: Animations.hover; easing.type: Animations.easing }
        }
    }
}
