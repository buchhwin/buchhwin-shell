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
    placement: NotchService.centrePlacement(screen ? screen.name : "")
    cardWidth: Metrics.launcherWidth
    scrimColor: Colors.scrim
    property int currentIndex: 0
    readonly property var filtered: {
        const query = search.text.trim().toLowerCase()
        return query.length ? ClipboardService.entries.filter(entry => entry.text.toLowerCase().includes(query)) : ClipboardService.entries
    }
    // The list's model is the ids, a row reads its entry by its id: on the entries themselves
    // (a new array on every removal and keystroke) the view was reset, jumped to the top and
    // made every row and its picture again. Strings diff by value (DashboardPanel says why
    // not `objectProp`).
    readonly property var filteredIds: filtered.map(entry => entry.id)
    readonly property var byId: {
        const result = {}
        for (const entry of ClipboardService.entries) result[entry.id] = entry
        return result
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
    onFilteredChanged: currentIndex = Math.max(0, Math.min(currentIndex, filtered.length - 1))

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
                Keys.onDownPressed: root.currentIndex = Math.max(0, Math.min(root.filtered.length - 1, root.currentIndex + 1))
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
                model: ScriptModel { values: root.shown ? root.filteredIds : [] }
                currentIndex: root.currentIndex
                boundsBehavior: Flickable.StopAtBounds
                // The selection glides from row to row, the launcher's way; moved by its
                // own binding, never by the view.
                highlightFollowsCurrentItem: false
                highlight: GlideHighlight { target: list.currentItem; level: 1 }
                // A new list can move the view's own currentIndex and break the binding
                // above, leaving the glide on another row than the selection. Put it back
                // when the two part.
                onCurrentIndexChanged: if (currentIndex !== root.currentIndex)
                    currentIndex = Qt.binding(() => root.currentIndex)
                // The keys' selection is brought into view, never the pointer's. From the
                // selection and after forceLayout(), not from the view's own currentIndex
                // while it takes a new list: then it finds none of its rows and lets every
                // one go (the launcher's revealSelected).
                Connections {
                    target: root
                    function onCurrentIndexChanged() {
                        if (list.pointerSelects) return
                        list.forceLayout()
                        if (list.count > 0)
                            list.positionViewAtIndex(Math.max(0, Math.min(root.currentIndex, list.count - 1)), ListView.Contain)
                    }
                }
                ScrollFeel { view: list }
                // The pointer moves the selection, as in the launcher, so the glide is the
                // one card; never bringing a row into view, and never for a row that moved
                // under a resting pointer (PointerMotion).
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
                    required property string modelData
                    required property int index
                    readonly property var entry: root.byId[modelData] || ({ id: modelData, text: "", image: false })
                    width: list.width
                    implicitHeight: entry.image ? Metrics.coverSize + Metrics.spaceSm * 2 : Metrics.rowHeight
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
                        onClicked: root.activate(row.entry)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Metrics.spaceMd
                        anchors.rightMargin: Metrics.spaceMd
                        spacing: Metrics.spaceMd

                        ShellIcon {
                            visible: !row.entry.image
                            Layout.preferredWidth: Metrics.iconLg
                            glyph: "󰦨"
                            size: Metrics.iconMd
                            color: Colors.mutedText
                        }
                        Rectangle {
                            visible: row.entry.image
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
                                source: ClipboardService.thumbnail(row.entry)
                            }
                        }
                        ShellText {
                            Layout.fillWidth: true
                            text: row.entry.image ? row.entry.text : row.entry.text.replace(/\s+/g, " ")
                            muted: row.entry.image
                            color: muted ? Colors.mutedText : Colors.text
                        }
                        // Deleted for good - `cliphist delete` and the thumbnail - so the
                        // trash can (Icons.remove), not the dismiss cross. One click, as
                        // every row's own remove in the shell and Del on the selected row.
                        ShellButton {
                            focusOnTab: false
                            toolTip: "Remove from history"
                            icon: Icons.remove; variant: "ghost"; compact: true
                            onClicked: ClipboardService.remove(row.entry)
                        }
                    }
                }
            }
        }

        // With the history off, the panel says what is the matter and leads to the switch
        // (Settings > Desktop), rather than promising that copying will fill it. Two states
        // rather than one with a hidden button: a hidden action still takes its row.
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
