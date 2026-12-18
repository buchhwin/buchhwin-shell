import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// Super+F1: every key combination the session knows, in the groups the
// settings page uses, with a search field. Read-only - the shortcuts
// themselves are set in hypr/hyprland.lua.
ShellPanel {
    id: root
    keyForward: search
    panelId: "shortcutSheet"
    placement: NotchService.centrePlacement(screen ? screen.name : "")
    cardWidth: Metrics.shortcutSheetWidth
    cardHeight: Metrics.shortcutSheetHeight
    scrimColor: Colors.scrimStrong

    property string query: ""
    // Only while shown, like the clipboard's and the launcher's lists, so no row is built
    // for a hidden sheet. `shown` turns true in the same turn the window maps (ShellPanel),
    // so the first frame of an open already has the rows.
    readonly property var groups: shown ? ShortcutService.grouped(query) : []
    readonly property int count: groups.reduce((total, group) => total + group.rows.length, 0)

    // The field is cleared with the filter: the sheet is built once and kept, field and
    // all, so resetting `query` alone would reopen it on the old search text over an
    // unfiltered list. The binds are read as it opens, not at start.
    onWantedChanged: if (wanted) {
        search.text = ""
        query = ""
        ShortcutService.refresh()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Metrics.panelGap

        PanelHeader {
            Layout.fillWidth: true
            title: "Keyboard shortcuts"
            // The count alone: the Settings button beside it is where they are edited.
            subtitle: String(root.count)

            ShellButton {
                focusOnTab: false
                icon: Icons.settings
                text: "Settings"
                variant: "ghost"
                compact: true
                onClicked: PanelService.open("settings", { page: "shortcuts" })
            }
        }

        ShellTextField {
            focusOnTab: false
            id: search
            Layout.fillWidth: true
            icon: Icons.search
            placeholder: "Search shortcuts …"
            onTextChanged: root.query = text
        }

        // Takes the sheet's height while the sheet is hidden: with no item left to fill it,
        // the column would spread the spare height between its rows.
        EmptyState {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.groups.length === 0
            icon: ShortcutService.binds.length ? Icons.search : Icons.busy
            title: ShortcutService.binds.length ? "No shortcut matches" : "Loading …"
        }

        Flickable {
            id: sheet
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.groups.length > 0
            contentHeight: columns.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollFeel { id: sheetFeel; view: sheet }

            // A hint that there is more below, the one every ScrollList has: the sheet is a
            // fixed size and its columns run past it. On the Flickable itself, over its
            // right edge - declared inside it would land in the content and scroll away
            // with the rows.
            Rectangle {
                parent: sheet
                visible: sheet.contentHeight > sheet.height + 1
                x: sheet.width - width
                y: sheet.visibleArea.yPosition * sheet.height
                z: 1
                width: Metrics.scrollHintWidth
                height: Math.max(Metrics.spaceLg, sheet.visibleArea.heightRatio * sheet.height)
                radius: width / 2
                color: Colors.scrollHint
                opacity: sheet.moving || sheetFeel.scrolling ? 1 : Effects.mutedOpacity
                Behavior on opacity {
                    NumberAnimation { duration: Animations.hover; easing.type: Animations.easing }
                }
            }

            // As many columns as the card is wide enough for, and **not** a `GridLayout`: a
            // grid makes every row as tall as its tallest cell, leaving gaps under short
            // groups. These are real columns, each packed tight from the top;
            // `ShortcutService.columnise` decides which group goes where.
            readonly property int columnCount:
                Math.max(1, Math.min(3, Math.floor(width / Metrics.shortcutColumnWidth)))

            RowLayout {
                id: columns
                width: sheet.width
                spacing: Metrics.spaceXl

                Repeater {
                    model: ShortcutService.columnise(root.groups, sheet.columnCount)
                    ColumnLayout {
                        id: column
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredWidth: 1
                        spacing: Metrics.spaceLg

                        Repeater {
                            model: column.modelData
                            CardSection {
                                id: group
                                required property var modelData
                                Layout.fillWidth: true
                                padding: Metrics.spaceMd
                                spacing: Metrics.spaceXxs
                                title: modelData.title

                                Repeater {
                                    model: group.modelData.rows
                                    RowLayout {
                                        id: bindRow
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.minimumHeight: Metrics.controlHeight
                                        spacing: Metrics.spaceMd
                                        ShellText {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: bindRow.modelData.title
                                            font.family: bindRow.modelData.raw ? Typography.monoFamily : Typography.family
                                            color: bindRow.modelData.raw ? Colors.mutedText : Colors.text
                                        }
                                        KeyChips { keys: bindRow.modelData.keys }
                                    }
                                }
                            }
                        }

                        // The columns are level, not equal; whatever is left
                        // under the shortest one is this, not a stretched card.
                        Item { Layout.fillHeight: true }
                    }
                }
            }
        }
    }
}
