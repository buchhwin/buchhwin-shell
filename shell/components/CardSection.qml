import QtQuick
import QtQuick.Layouts
import qs.theme

// A card with an optional title, an optional description and padded content:
// the control center's pages, the dashboard's blocks and the popups group
// their controls with it, so a card looks the same wherever it appears. A
// Rectangle does not clip its children to its radius, so the content is
// inset rather than filling the card.
ShellCard {
    id: root
    property string title: ""
    property string description: ""
    // The card's explanation, behind a small "i" after the title (InfoTip);
    // `description` is for a state (a battery's time left) and is shown.
    property string hint: ""
    readonly property string hintText: hint
    property real padding: Metrics.spaceLg
    property real spacing: Metrics.spaceMd
    // Where the title sits from the card's edges: one inset for every titled
    // card, whatever its content padding (a card of ListRows pads less, as
    // the rows bring their own inset).
    property real titleInset: padding < Metrics.spaceMd ? Metrics.spaceLg : padding
    // The body takes the card's whole height when a layout makes the card
    // taller than its content (cards standing equally tall); the content says
    // how it spreads (its Layout.fillHeight).
    property bool fillBody: false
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
            ShellText { text: root.description; muted: true; visible: text.length > 0; Layout.fillWidth: true; wrapMode: Text.Wrap }
        }
        ColumnLayout {
            id: body
            Layout.fillWidth: true
            Layout.fillHeight: root.fillBody
            spacing: root.spacing
        }
    }
}
