import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// The dashboard's notes: one plain text file in the state directory
// (notes.txt, the user's alone - the open notch's Notes page shows the same
// one; NotesFile reads and writes it), saved a moment after the typing stops
// and at once when the dashboard closes. Read on the first open of a
// dashboard that carries it - not as the card is built with the dashboard at
// the start - and again on every open, so a note changed elsewhere meanwhile
// is the one shown (unless the card still holds typing of its own, which is
// newer).
CardSection {
    id: root
    // Whether the dashboard is open.
    property bool active: false
    property string fitClass: "small"
    // The cell's height, from the item that fills it: the note takes what
    // the title leaves, and scrolls inside that.
    property real cellHeight: 0
    readonly property alias read: notes.read
    readonly property alias unreadable: notes.unreadable

    padding: Metrics.spaceLg

    function save() { notes.save() }
    onActiveChanged: {
        if (!active) notes.save()
        else notes.load()
    }
    // Added while the dashboard is open.
    Component.onCompleted: if (active) notes.load()
    // A card taken off the dashboard keeps what was typed into it.
    Component.onDestruction: notes.save()

    NotesFile { id: notes; editor: area }

    ShellText {
        id: heading
        Layout.fillWidth: true
        visible: root.fitClass !== "icon"
        text: "Notes"
        role: "title"
    }

    Flickable {
        id: view
        Layout.fillWidth: true
        // The rest of the cell, so a click anywhere below the last line
        // still lands in the note.
        Layout.preferredHeight: Math.max(Typography.bodySize * 2,
            root.cellHeight - root.padding * 2 - (heading.visible ? heading.implicitHeight + root.spacing : 0))
        contentWidth: width
        contentHeight: area.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollFeel { view: view }

        TextEdit {
            id: area
            width: view.width
            height: Math.max(implicitHeight, view.height)
            enabled: root.read && !root.unreadable
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            selectByMouse: true
            persistentSelection: false
            color: Colors.text
            selectionColor: Colors.accentSoft
            selectedTextColor: Colors.text
            font.family: Typography.family
            font.weight: Typography.regular
            font.pixelSize: Typography.bodySize
            renderType: Typography.renderType
            Accessible.role: Accessible.EditableText
            Accessible.name: "Notes"
            // Tab leaves the note for the next control, as in any form;
            // a tab character is not worth a trap for the keyboard.
            Keys.onTabPressed: event => { event.accepted = false }
            Keys.onBacktabPressed: event => { event.accepted = false }
            // The caret stays in sight as the note grows past the card.
            onCursorRectangleChanged: {
                const rect = cursorRectangle
                if (rect.y < view.contentY) view.contentY = rect.y
                else if (rect.y + rect.height > view.contentY + view.height)
                    view.contentY = rect.y + rect.height - view.height
            }

            ShellText {
                visible: area.text.length === 0 && !area.activeFocus
                text: root.unreadable ? "The notes file cannot be read" : "Write something down …"
                muted: true
            }
        }
    }
}
