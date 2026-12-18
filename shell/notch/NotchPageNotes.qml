import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/notch/ChecklistLogic.js" as Checklist

// The open notch's Notes page: at the left the note - the dashboard's own (notes.txt,
// NotesFile), saved as it is typed and at once as the page goes; at the right a short
// checklist - a field to add to it at the top and under it as many items as the page has
// rows for, each ticked off with a press on its ring and taken away with its cross
// (checklist.json, ChecklistLogic). Both files are private (0600, in the state directory),
// read as the page is turned to and never held otherwise. Glyphs, no placeholders, no
// headings.
// The keys: while this page shows, the notch takes the keyboard on a click (Notch.qml
// `takesKeys`, OnDemand) and gives it back as the page turns or the notch closes; `typing`
// tells it (through NotchPages) a field here has them, so a press moved in the text
// selects rather than turning the page. Escape closes the notch, as
// anywhere on it; Tab goes from the note to the field.
Item {
    id: root
    required property var notch
    readonly property var bodyTypes: ["notes"]

    // Read by the notch through NotchPages while this page is the one shown.
    readonly property bool typing: area.activeFocus || input.activeFocus

    NotesFile { id: notes; editor: area }
    Component.onCompleted: notes.load()
    Component.onDestruction: notes.save()

    // ---- the checklist's file --------------------------------------------
    property var items: []
    property bool listRead: false
    property bool listUnreadable: false
    // Made the user's alone at this page's first save (NotesFile `madePrivate`): an atomic
    // write keeps the mode of the file it replaces, so later saves need no chmod.
    property bool listPrivate: false
    function keep(next) {
        if (next === null || listUnreadable || !listRead) return
        items = next
        listFile.setText(Checklist.serialize(next))
    }
    FileView {
        id: listFile
        path: Paths.stateDir + "/checklist.json"
        atomicWrites: true
        printErrors: false
        onLoaded: {
            root.items = Checklist.parse(listFile.text())
            root.listRead = true
        }
        // Not there yet is an empty list; anything else is a file that is there and is left
        // alone, never overwritten.
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) root.listRead = true
            else root.listUnreadable = true
        }
        onSaved: if (!root.listPrivate) {
            root.listPrivate = true
            Quickshell.execDetached(["chmod", "600", "--", listFile.path])
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: Metrics.notchExpandedPadding
        anchors.leftMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        anchors.rightMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        spacing: Metrics.spaceXl

        // ---- the note -----------------------------------------------------
        // A sheet in the notch's grey, lighter while it has the keys; empty,
        // a pencil in its middle says what it is for.
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            radius: Metrics.radiusCard
            color: area.activeFocus ? Colors.notchTrack : Colors.notchButton
            Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
            ShellIcon {
                anchors.centerIn: parent
                visible: area.text.length === 0 && !area.activeFocus
                glyph: notes.unreadable ? Icons.warning : Icons.modify
                size: Metrics.iconXl
                color: notes.unreadable ? Colors.dangerOnDark : Colors.notchSubtleText
            }
            // The whole sheet, so a press anywhere below the last line still
            // lands in the note. It never scrolls by a wheel or a drag (the
            // wheel turns the page): it follows the caret alone.
            Flickable {
                id: view
                anchors.fill: parent
                anchors.margins: Metrics.spaceMd
                contentWidth: width
                contentHeight: area.implicitHeight
                clip: true
                interactive: false
                TextEdit {
                    id: area
                    width: view.width
                    height: Math.max(implicitHeight, view.height)
                    enabled: notes.read && !notes.unreadable
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    persistentSelection: false
                    color: Colors.notchText
                    selectionColor: Colors.notchAccent
                    selectedTextColor: Colors.notchAccentText
                    font.family: Typography.family
                    font.weight: Typography.regular
                    font.pixelSize: Typography.bodySize
                    renderType: Typography.renderType
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "Notes"
                    // Tab goes on to the checklist's field.
                    Keys.onTabPressed: event => { input.forceActiveFocus(); event.accepted = true }
                    onCursorRectangleChanged: {
                        const rect = cursorRectangle
                        if (rect.y < view.contentY) view.contentY = rect.y
                        else if (rect.y + rect.height > view.contentY + view.height)
                            view.contentY = rect.y + rect.height - view.height
                    }
                    // A file that is there and cannot be read: said once, in
                    // the danger's colour - the note is not written over.
                    ShellText {
                        visible: notes.unreadable
                        width: parent.width
                        text: "The notes file cannot be read"
                        role: "small"
                        color: Colors.dangerOnDark
                        wrapMode: Text.Wrap
                    }
                }
            }
        }

        // ---- the checklist ----------------------------------------------
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            spacing: Metrics.spaceXs

            // The field: the add glyph, and what is typed; Enter adds it and
            // keeps the field for the next. Gone dim while the list is full.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Metrics.notchPageCheckRow + Metrics.spaceXs
                Layout.bottomMargin: Metrics.spaceXs
                radius: height / 2
                color: input.activeFocus ? Colors.notchTrack : Colors.notchButton
                opacity: Checklist.hasRoom(root.items) && !root.listUnreadable ? 1 : Effects.disabledOpacity
                Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Metrics.spaceSm
                    anchors.rightMargin: Metrics.spaceMd
                    spacing: Metrics.spaceSm
                    ShellIcon {
                        glyph: root.listUnreadable ? Icons.warning : Icons.add
                        size: Metrics.iconSm
                        color: root.listUnreadable ? Colors.dangerOnDark : input.activeFocus ? Colors.notchAccent : Colors.notchMutedText
                    }
                    TextInput {
                        id: input
                        Layout.fillWidth: true
                        enabled: root.listRead && !root.listUnreadable && Checklist.hasRoom(root.items)
                        clip: true
                        maximumLength: Checklist.MAX_TEXT
                        color: Colors.notchText
                        // As the note's beside it and the timer's field.
                        selectionColor: Colors.notchAccent
                        selectedTextColor: Colors.notchAccentText
                        selectByMouse: true
                        font.family: Typography.family
                        font.pixelSize: Typography.bodySize
                        renderType: Typography.renderType
                        Accessible.role: Accessible.EditableText
                        Accessible.name: "Add to the checklist"
                        onAccepted: {
                            const next = Checklist.added(root.items, text)
                            if (next === null) return
                            root.keep(next)
                            text = ""
                        }
                        Keys.onBacktabPressed: event => { area.forceActiveFocus(); event.accepted = true }
                    }
                }
            }

            Repeater {
                model: root.items
                Item {
                    id: row
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.preferredHeight: Metrics.notchPageCheckRow
                    HoverHandler { id: rowHover }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Metrics.spaceSm
                        spacing: Metrics.spaceSm
                        // The ring: ticked off in the accent with its check.
                        Rectangle {
                            id: tick
                            Layout.preferredWidth: Metrics.notchPageCheck
                            Layout.preferredHeight: Metrics.notchPageCheck
                            radius: width / 2
                            color: row.modelData.done ? Colors.notchAccent : "transparent"
                            border.width: row.modelData.done ? 0 : Metrics.notchPageCheckBorder
                            border.color: tickMouse.containsMouse ? Colors.notchText : Colors.notchMutedText
                            Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                            Accessible.role: Accessible.CheckBox
                            Accessible.name: row.modelData.text
                            Accessible.checked: row.modelData.done
                            Accessible.onToggleAction: root.keep(Checklist.toggled(root.items, row.index))
                            Accessible.onPressAction: root.keep(Checklist.toggled(root.items, row.index))
                            ShellIcon {
                                anchors.centerIn: parent
                                visible: row.modelData.done
                                glyph: Icons.check
                                size: Metrics.iconXs
                                color: Colors.notchAccentText
                            }
                            MouseArea {
                                id: tickMouse
                                anchors.fill: parent
                                anchors.margins: -Metrics.spaceXs
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.keep(Checklist.toggled(root.items, row.index))
                            }
                        }
                        ShellText {
                            Layout.fillWidth: true
                            text: row.modelData.text
                            color: row.modelData.done ? Colors.notchSubtleText : Colors.notchText
                            font.strikeout: row.modelData.done
                            elide: Text.ElideRight
                        }
                        // Taken away: the cross, under the pointer only.
                        ShellIcon {
                            id: drop
                            opacity: rowHover.hovered ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                            glyph: Icons.remove
                            size: Metrics.iconSm
                            color: dropMouse.containsMouse ? Colors.notchText : Colors.notchMutedText
                            Accessible.role: Accessible.Button
                            Accessible.name: "Remove"
                            // Shown on hover only, but always there for a screen reader.
                            Accessible.onPressAction: root.keep(Checklist.removed(root.items, row.index))
                            MouseArea {
                                id: dropMouse
                                anchors.fill: parent
                                anchors.margins: -Metrics.spaceXs
                                enabled: rowHover.hovered
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.keep(Checklist.removed(root.items, row.index))
                            }
                        }
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }
    }
}
