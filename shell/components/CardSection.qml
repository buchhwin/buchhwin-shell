import QtQuick
import QtQuick.Layouts
import qs.theme

// A card with an optional title, an optional description and padded content.
// The one way to put a group of controls on a card: settings sections, control
// center pages, dashboard blocks and popups all use it, so a card looks the
// same wherever it appears. A Rectangle does not clip its children to its
// radius, so the content is inset rather than filling the card.
ShellCard {
    id: root
    property string title: ""
    property string description: ""
    // The section's explanation, behind a small "i" after the title (InfoTip):
    // it shows when the pointer rests on the mark, so a page of sections reads
    // as titles and controls instead of a column of small print under each
    // title. `description` stays for what is a state rather than an
    // explanation - a battery's time left - and is shown as before.
    property string hint: ""
    // Said after the hint in the same bubble, by whoever wraps the card -
    // Settings' sections put where their settings are kept there.
    property string hintNote: ""
    readonly property string hintText: [hint, hintNote].filter(text => text.length > 0).join("\n\n")
    property real padding: Metrics.spaceLg
    property real spacing: Metrics.spaceMd
    // Where the title sits from the card's edges: one inset for every titled
    // card, whatever its content padding. A card of rows pads by spaceSm or
    // less because ListRow brings its own inset, and its title sat at 8/8
    // beside the 16/16 of every other card (the privacy popup). A card padded
    // for plain content keeps the title on that content's edge.
    property real titleInset: padding < Metrics.spaceMd ? Metrics.spaceLg : padding
    // A section whose title opens and closes it, as Windows' settings do
    // (round 20, Settings' sections): a chevron after the title, the body
    // shown only while `expanded`.
    property bool collapsible: false
    // A section that opens folded and is built only once it is first opened
    // (round 22, the user: Settings still lagged): its rows as one item
    // (`lazyBody: ColumnLayout { ... }`), made the first time the section
    // opens and kept from then on. A page's folded sections held a few
    // hundred items each that were built, bound and re-evaluated on every
    // settings write without ever being seen. It starts closed; Settings
    // opens it by a search, a link or a click, as any other.
    property Component lazyBody: null
    property bool expanded: lazyBody === null
    // Kept from the first opening on (set here, not from the Loader's own
    // onLoaded, which re-ran its `active` while it was being set).
    onExpandedChanged: if (expanded && lazyBody !== null) lazyLoader.kept = true
    // The body takes the card's whole height when a layout makes the card
    // taller than its content (round 22: the system popup's three cards
    // stand equally tall, and their rows spread instead of leaving a hole
    // under the shorter ones). The content says how it spreads (its
    // Layout.fillHeight).
    property bool fillBody: false
    // How many things the card holds (a Repeater counts with its rows), for
    // a caller that opens and closes only a card with much in it.
    readonly property int contentCount: body.children.length
    default property alias content: body.data
    implicitHeight: column.implicitHeight + root.padding * 2

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: root.fillBody ? parent.bottom : undefined
        anchors.margins: root.padding
        spacing: root.spacing

        ColumnLayout {
            spacing: Metrics.spaceXxs
            visible: root.title.length > 0
            Layout.fillWidth: true
            Layout.leftMargin: Math.max(0, root.titleInset - root.padding)
            Layout.rightMargin: Math.max(0, root.titleInset - root.padding)
            Layout.topMargin: Math.max(0, root.titleInset - root.padding)
            RowLayout {
                Layout.fillWidth: true
                spacing: Metrics.spaceSm
            ShellText {
                id: titleText
                readonly property real lineHeight: lineCount > 0 ? contentHeight / lineCount : implicitHeight
                text: root.title
                role: "title"
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                // After the title's last word, as SettingRow places its mark
                // after a label, and centred on the first line.
                InfoTip {
                    text: root.hintText
                    x: Math.max(0, Math.min(titleText.contentWidth + Metrics.spaceXs, titleText.width - implicitWidth))
                    y: Math.max(0, Math.round((titleText.lineHeight - implicitHeight) / 2))
                }
            }
            ShellIcon {
                visible: root.collapsible
                glyph: Icons.collapse
                // Down while closed, up while open.
                rotation: root.expanded ? 180 : 0
                Behavior on rotation { enabled: Animations.motionEnabled; NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                size: Metrics.iconXs
                color: Colors.mutedText
            }
            }
            ShellText { text: root.description; muted: true; visible: text.length > 0; Layout.fillWidth: true; wrapMode: Text.Wrap }
        }
        ColumnLayout {
            id: body
            Layout.fillWidth: true
            Layout.fillHeight: root.fillBody
            visible: root.lazyBody === null && (!root.collapsible || root.expanded)
            spacing: root.spacing
        }
        // The lazy body: nothing until the section first opens, then kept
        // (`kept`), so folding it again is as cheap as before.
        Loader {
            id: lazyLoader
            property bool kept: false
            Layout.fillWidth: true
            visible: root.lazyBody !== null && (!root.collapsible || root.expanded)
            active: root.lazyBody !== null && (kept || !root.collapsible || root.expanded)
            sourceComponent: root.lazyBody
            onLoaded: if (item.spacing !== undefined) item.spacing = Qt.binding(() => root.spacing)
        }
    }
    // The title's row opens and closes a collapsible section; the "i" in it
    // keeps its own hover (it is above this, in the column).
    // And from the keyboard (round 21): a Tab stop that Space and Return
    // open and close, named and stated for a screen reader - the rows of a
    // closed section were out of the keyboard's reach.
    MouseArea {
        id: foldArea
        visible: root.collapsible && root.title.length > 0
        x: 0; y: 0
        width: root.width
        height: root.padding + titleText.height + Metrics.spaceXs
        z: -1
        cursorShape: Qt.PointingHandCursor
        activeFocusOnTab: visible
        Accessible.role: Accessible.Button
        Accessible.name: root.title
        Accessible.description: root.expanded ? "Expanded" : "Collapsed"
        Accessible.onPressAction: root.expanded = !root.expanded
        Keys.onSpacePressed: root.expanded = !root.expanded
        Keys.onReturnPressed: root.expanded = !root.expanded
        Keys.onEnterPressed: root.expanded = !root.expanded
        onClicked: root.expanded = !root.expanded
        FocusRing { active: foldArea.activeFocus; controlRadius: Metrics.radiusMd }
    }
}
