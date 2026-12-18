import QtQuick
import QtQuick.Layouts
import qs.theme

// A card with an optional title and description; the content is inset because a Rectangle does not clip to its radius.
ShellCard {
    id: root
    property string title: ""
    property string description: ""
    // Behind a small "i" (InfoTip); `description` is a state and is shown.
    property string hint: ""
    readonly property string hintText: hint
    property real padding: Metrics.spaceLg
    property real spacing: Metrics.spaceMd
    // One title inset for every card, whatever its content padding.
    property real titleInset: padding < Metrics.spaceMd ? Metrics.spaceLg : padding
    // For cards standing equally tall; the content says how it spreads.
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
            // A list card (small padding, rows close together) keeps a normal card's gap
            // under its title, so its first row does not sit on it.
            Layout.bottomMargin: root.padding < Metrics.spaceMd ? Math.max(0, Metrics.spaceMd - root.spacing) : 0
            ShellText {
                id: titleText
                readonly property real lineHeight: lineCount > 0 ? contentHeight / lineCount : implicitHeight
                text: root.title
                role: "title"
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                // After the title's last word, centred on the first line.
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
