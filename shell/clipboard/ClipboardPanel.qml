import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// Super+V: clipboard history. Type to filter, arrows to move, Enter copies
// the entry back to the clipboard, Delete removes it.
ShellPanel {
    id: root
    keyForward: search
    panelId: "clipboard"
    placement: "top-center"
    cardWidth: Metrics.launcherWidth
    scrimColor: Colors.scrim
    property int currentIndex: 0
    readonly property var filtered: {
        const query = search.text.trim().toLowerCase()
        return query.length ? ClipboardService.entries.filter(entry => entry.text.toLowerCase().includes(query)) : ClipboardService.entries
    }

    function activate(entry) {
        if (!entry) return
        ClipboardService.copy(entry)
        PanelService.close("clipboard")
    }

    onWantedChanged: {
        if (wanted) {
            search.text = ""
            currentIndex = 0
            ClipboardService.refresh()
        }
    }
    onFilteredChanged: currentIndex = Math.min(currentIndex, Math.max(0, filtered.length - 1))

    ColumnLayout {
        width: parent.width
        spacing: Metrics.panelGap

        RowLayout {
            spacing: Metrics.spaceSm
            ShellTextField {
                focusOnTab: false
                id: search
                Layout.fillWidth: true
                icon: Icons.search
                placeholder: ClipboardService.enabled ? "Search clipboard …" : "History is turned off in Settings"
                onAccepted: root.activate(root.filtered[root.currentIndex])
                Keys.onUpPressed: root.currentIndex = Math.max(0, root.currentIndex - 1)
                Keys.onDownPressed: root.currentIndex = Math.min(root.filtered.length - 1, root.currentIndex + 1)
                onDeleteOnEmpty: {
                    const entry = root.filtered[root.currentIndex]
                    if (entry) ClipboardService.remove(entry)
                }
            }
            ShellButton {
                focusOnTab: false
                icon: Icons.remove; text: "Clear"; variant: "ghost"
                enabledState: ClipboardService.entries.length > 0
                // The whole history and its thumbnails, at once, without a
                // question.
                onClicked: ClipboardService.wipe()
            }
        }

        CardSection {
            Layout.fillWidth: true
            visible: root.filtered.length > 0
            padding: Metrics.spaceXs

            ListView {
                id: list
                Layout.fillWidth: true
                implicitHeight: Math.min(contentHeight, Metrics.launcherHeight - Metrics.controlHeight * 3)
                clip: true
                // Rows (and their decoded images) only while the panel shows.
                model: root.shown ? root.filtered : []
                currentIndex: root.currentIndex
                boundsBehavior: Flickable.StopAtBounds
                // The selection glides from row to row, the launcher's way;
                // moved by its own binding, never by the view (pitfall 97).
                highlightFollowsCurrentItem: false
                highlight: GlideHighlight { target: list.currentItem; level: 1 }
                // A new list can move the view's own currentIndex and break the
                // binding above - the glide then stood on another row than the
                // selection (round 23). Put it back when the two part.
                onCurrentIndexChanged: {
                    if (currentIndex !== root.currentIndex) currentIndex = Qt.binding(() => root.currentIndex)
                    else if (!pointerSelects) positionViewAtIndex(currentIndex, ListView.Contain)
                }
                ScrollFeel { view: list }
                // The pointer moves the selection, as in the launcher, so the
                // glide is the one card; never bringing a row into view, and
                // never for a row that moved under a resting pointer
                // (PointerMotion, pitfall 97).
                property bool pointerSelects: false
                PointerMotion { id: pointerMoves }
                Connections {
                    target: root
                    function onOpenedAtChanged() { pointerMoves.reset() }
                }
                function pointAt(index) {
                    if (root.currentIndex === index) return
                    pointerSelects = true
                    root.currentIndex = index
                    pointerSelects = false
                }

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    width: list.width
                    implicitHeight: modelData.image ? Metrics.coverSize + Metrics.spaceSm * 2 : Metrics.rowHeight
                    // The same shape as ListRow, which this row cannot be: its
                    // image entries carry a wide thumbnail. No fill of its own,
                    // not even under the pointer: the pointer moves the glide,
                    // the one card (plain inks).
                    radius: Metrics.radiusCard
                    color: "transparent"
                    // In one after another as the panel opens.
                    transform: Entrance { item: row; index: row.index; since: root.openedAt }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPositionChanged: mouse => { if (pointerMoves.moved(rowMouse, mouse.x, mouse.y)) list.pointAt(row.index) }
                        onClicked: root.activate(row.modelData)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Metrics.spaceMd
                        anchors.rightMargin: Metrics.spaceMd
                        spacing: Metrics.spaceMd

                        ShellIcon {
                            visible: !row.modelData.image
                            Layout.preferredWidth: Metrics.iconLg
                            glyph: "󰦨"
                            size: Metrics.iconMd
                            color: Colors.mutedText
                        }
                        Rectangle {
                            visible: row.modelData.image
                            Layout.preferredWidth: Metrics.clipboardThumbWidth
                            Layout.preferredHeight: Metrics.coverSize
                            radius: Metrics.radiusTiny
                            color: Colors.surface2
                            clip: true
                            Image {
                                anchors.fill: parent
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: false
                                // Decoded at the row's size: the "thumb" is the
                                // whole clipboard image, a screenshot 33 MB.
                                sourceSize.width: Math.ceil(Metrics.clipboardThumbWidth * 2)
                                sourceSize.height: Math.ceil(Metrics.coverSize * 2)
                                source: ClipboardService.thumbnail(row.modelData)
                            }
                        }
                        ShellText {
                            Layout.fillWidth: true
                            text: row.modelData.image ? row.modelData.text : row.modelData.text.replace(/\s+/g, " ")
                            muted: row.modelData.image
                            color: muted ? Colors.mutedText : Colors.text
                        }
                        // Deleted for good - `cliphist delete` and the
                        // thumbnail - so the trash can (Icons.remove), not the
                        // dismiss cross. One click, as every row's own remove
                        // in the shell takes and as Del on the selected row
                        // does.
                        ShellButton {
                            focusOnTab: false
                            toolTip: "Remove from history"
                            icon: Icons.remove; variant: "ghost"; compact: true
                            onClicked: ClipboardService.remove(row.modelData)
                        }
                    }
                }
            }
        }

        // With the history off, "Nothing copied yet" promised that copying
        // would fill it; the panel says what is the matter instead and leads
        // to the switch (Settings > Desktop extras). Two states rather than
        // one with a hidden button: a hidden action still takes its row.
        readonly property bool historyOff: ClipboardService.entries.length === 0 && !ClipboardService.loading
            && !search.text.length && !ClipboardService.enabled
        EmptyState {
            Layout.fillWidth: true
            visible: root.filtered.length === 0 && !parent.historyOff
            icon: ClipboardService.loading ? Icons.busy : Icons.copy
            title: ClipboardService.loading ? "Loading …" : search.text.length ? "No results" : "Nothing copied yet"
        }
        EmptyState {
            Layout.fillWidth: true
            visible: parent.historyOff
            icon: Icons.copy
            title: "Clipboard history is off"
            description: "Nothing you copy is kept while it is off"
            ShellButton {
                icon: Icons.settings
                text: "Clipboard settings"
                compact: true
                onClicked: PanelService.open("settings", { page: "desktop", section: "Clipboard" })
            }
        }

        ShellText {
            Layout.fillWidth: true
            text: "Enter copies · Del deletes · Esc closes"
            role: "caption"
            horizontalAlignment: Text.AlignHCenter
        }
    }
}
