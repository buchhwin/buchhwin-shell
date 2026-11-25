import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// The launcher's simple style (Settings > Launcher > Style, round 20): a
// search line, a hairline, and one list - an icon tile, the name, what it
// is. It runs on the launcher's own query, results, selection and keys
// (Launcher.qml), so the modes (":" "=" "$" ...), Tab, Ctrl+P and the pins
// work as in the grid. The motion: the selection glides from row to row,
// and the rows come in one after another as the launcher opens.
ColumnLayout {
    id: simple
    required property var launcher
    spacing: Metrics.spaceMd

    readonly property real rowPitch: Metrics.launcherSimpleRow + Metrics.spaceXxs
    // As many rows as there are results, up to the list's seven: two results
    // make a card two rows tall rather than a tall card with five empty rows
    // (round 23, the user: it looked unfinished). Nothing found keeps two
    // rows' room for the empty state. The card follows (ShellPanel's
    // cardHeight -1) and glides between heights; the surface does not shrink
    // while open, so nothing is resized while drawn (pitfall 213).
    readonly property int shownRows: simple.launcher.results.length > 0
        ? Math.min(simple.launcher.results.length, Metrics.launcherSimpleRows) : Metrics.launcherSimpleEmptyRows
    // The height at seven rows, for placing the card: centred by its full
    // height, it grows and shrinks at its bottom instead of moving on every key.
    readonly property real fullHeight: implicitHeight + (Metrics.launcherSimpleRows - shownRows) * rowPitch

    // ---- the search line ------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Metrics.spaceSm
        Layout.rightMargin: Metrics.spaceSm
        Layout.topMargin: Metrics.spaceXs
        spacing: Metrics.spaceMd
        // The glyph and the type every search field has (ShellTextField: the
        // picker's and the overview's), round 24 - the launcher's were a size
        // larger.
        ShellIcon {
            glyph: simple.launcher.mode.id === "apps" ? Icons.search : simple.launcher.mode.icon
            size: Metrics.iconSm
            color: Colors.mutedText
        }
        Item {
            id: field
            Layout.fillWidth: true
            implicitHeight: input.implicitHeight
            property alias text: input.text
            // What the launcher's `searchField` is asked for (ShellPanel's
            // keyForward, setMode, cycleMode).
            function focusInput() { input.forceActiveFocus() }
            Component.onCompleted: {
                simple.launcher.searchField = field
                if (simple.launcher.query.length) input.text = simple.launcher.query
            }
            Component.onDestruction: if (simple.launcher.searchField === field) simple.launcher.searchField = null
            TextInput {
                id: input
                width: parent.width
                color: Colors.text
                // ShellTextField's selection: the soft accent under the text's
                // own colour.
                selectionColor: Colors.accentSoft
                selectedTextColor: Colors.text
                font.family: Typography.family
                font.weight: Typography.regular
                font.pixelSize: Typography.bodySize
                clip: true
                // ShellTextField's steady caret (pitfall 205): Qt's blinks
                // twice a second, and every blink redrew the launcher's
                // translucent surface and Hyprland blurred behind it again,
                // the pointer still or not. Its own is cut at once (focus
                // turns it on again) and this one is drawn instead.
                onCursorVisibleChanged: if (cursorVisible) cursorVisible = false
                Rectangle {
                    visible: input.activeFocus && !input.readOnly
                    x: input.cursorRectangle.x
                    y: input.cursorRectangle.y
                    width: Math.max(1, Metrics.borderWidth)
                    height: input.cursorRectangle.height
                    color: input.color
                }
                onTextChanged: { simple.launcher.query = text; simple.launcher.selectedIndex = 0 }
                Keys.onPressed: event => simple.launcher.handleKey(event)
                Accessible.name: "Search"
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                // The glyph says "search"; another mode says its name.
                visible: input.text.length === 0 && simple.launcher.mode.id !== "apps"
                text: simple.launcher.mode.label + " …"
                color: Colors.mutedText
                font: input.font
                textFormat: Text.PlainText
                renderType: Typography.renderType
            }
        }
    }
    Divider { Layout.fillWidth: true }

    // ---- the list ---------------------------------------------------------
    Item {
        Layout.fillWidth: true
        implicitHeight: simple.rowPitch * simple.shownRows - Metrics.spaceXxs

        ListView {
            id: list
            anchors.fill: parent
            clip: true
            spacing: Metrics.spaceXxs
            boundsBehavior: Flickable.StopAtBounds
            ScrollFeel { id: feel; view: list }
            model: ScriptModel {
                values: simple.launcher.resultRows.keys
                // Every new list shows the selected row (round 22, as the
                // grid's list does): with the selection staying at 0 after
                // a scroll, the first result of a new query sat above the
                // viewport.
                onValuesChanged: list.revealSelected()
            }
            currentIndex: simple.launcher.selectedIndex
            // A new list (a new query, or the launcher opened with one) can
            // move the view's own currentIndex as rows come and go - it is
            // then no longer this binding, and the glide stood on the last
            // row while the first was the selection (round 23). Put the
            // selection back whenever the two part.
            onCurrentIndexChanged: if (currentIndex !== simple.launcher.selectedIndex)
                currentIndex = Qt.binding(() => simple.launcher.selectedIndex)
            // The selection is one card that glides to the row it marks -
            // moved by this binding, not by the view (round 22, pitfall 97):
            // a view that follows its current item pulls a half-shown one into
            // sight, and with the hover selecting rows that slid under a
            // resting pointer, a wheel scroll near the edge fought itself.
            highlightFollowsCurrentItem: false
            highlight: GlideHighlight { target: list.currentItem }
            // The selected row is brought into view when the keys move the
            // selection and when a new list comes, never when the pointer
            // chose it. From the selection, not the view's currentIndex, and
            // after forceLayout(): positioned before the view has taken a new
            // list it finds none of its rows and lets every one go, and every
            // row played its entrance again (pitfall 136).
            property bool pointerSelects: false
            Connections {
                target: simple.launcher
                function onSelectedIndexChanged() { if (!list.pointerSelects) list.revealSelected() }
            }
            function revealSelected() {
                forceLayout()
                if (count > 0) positionViewAtIndex(Math.max(0, Math.min(simple.launcher.selectedIndex, count - 1)), ListView.Contain)
            }
            function pointAt(index) {
                // A row gliding under a resting pointer is "entered" too:
                // only a still list selects (WallpaperLogic.hoverSelects).
                if (feel.scrolling || list.moving || simple.launcher.selectedIndex === index) return
                pointerSelects = true
                simple.launcher.selectedIndex = index
                pointerSelects = false
            }

            delegate: Item {
                id: row
                required property string modelData
                required property int index
                readonly property var entry: simple.launcher.resultRows.byKey[modelData] || ({})
                width: list.width
                height: Metrics.launcherSimpleRow

                // The entrance: in from a little lower, one row after another,
                // as the launcher opens and as a new query brings a row.
                transform: Entrance { item: row; index: row.index; since: simple.launcher.openedAt; always: true }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Metrics.spaceMd + Metrics.launcherSimpleMark
                    anchors.rightMargin: Metrics.spaceMd
                    spacing: Metrics.spaceMd
                    Rectangle {
                        Layout.preferredWidth: Metrics.launcherSimpleTile
                        Layout.preferredHeight: Metrics.launcherSimpleTile
                        radius: Metrics.radiusMd
                        color: Colors.innerBase
                        Image {
                            anchors.centerIn: parent
                            visible: (row.entry.iconSource || "").length > 0
                            width: Metrics.iconLg; height: Metrics.iconLg
                            source: row.entry.iconSource || ""
                            sourceSize.width: Metrics.iconLg * 2
                            sourceSize.height: Metrics.iconLg * 2
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                        }
                        ShellIcon {
                            anchors.centerIn: parent
                            visible: !(row.entry.iconSource || "").length
                            glyph: row.entry.icon || ""
                            size: Metrics.iconMd
                            color: Colors.text
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        ShellText {
                            Layout.fillWidth: true
                            text: row.entry.title || ""
                            role: "bodyLarge"
                            font.weight: Typography.semibold
                            elide: Text.ElideRight
                        }
                        ShellText {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: row.entry.subtitle || ""
                            role: "small"; muted: true
                            elide: Text.ElideRight
                        }
                    }
                    ShellIcon {
                        visible: row.entry.appId !== undefined && LauncherService.isPinned(row.entry.appId)
                        glyph: Icons.pin
                        size: Metrics.iconXs
                        color: Colors.accentForeground
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    // The pointer selects only when it moves over a still
                    // list: one that scrolls under a resting pointer must not
                    // take the selection away from the keys.
                    onPositionChanged: list.pointAt(row.index)
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            if (row.entry.appId) simple.launcher.pin(row.entry.appId)
                            return
                        }
                        simple.launcher.selectedIndex = row.index
                        simple.launcher.run(false)
                    }
                }
            }
        }

        EmptyState {
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - Metrics.spaceLg * 2)
            visible: simple.launcher.results.length === 0
            icon: simple.launcher.mode.icon
            title: simple.launcher.mode.id === "calculator" ? "Type an expression"
                : simple.launcher.mode.id === "run" ? "Run a command"
                : simple.launcher.mode.id === "files" && simple.launcher.query.length < 3 ? "Type a file name"
                : "No results"
        }
    }
}
