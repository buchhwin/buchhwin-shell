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
    // Opened again: the rows play their entrance once more.
    property int opening: 0
    Connections {
        target: simple.launcher
        function onWantedChanged() { if (simple.launcher.wanted) simple.opening++ }
    }

    // ---- the search line ------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Metrics.spaceSm
        Layout.rightMargin: Metrics.spaceSm
        Layout.topMargin: Metrics.spaceXs
        spacing: Metrics.spaceMd
        ShellIcon {
            glyph: simple.launcher.mode.id === "apps" ? Icons.search : simple.launcher.mode.icon
            size: Metrics.iconMd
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
                selectionColor: Colors.accentFill
                selectedTextColor: Colors.accentFillText
                font.family: Typography.family
                font.pixelSize: Typography.titleSize
                clip: true
                onTextChanged: { simple.launcher.query = text; simple.launcher.selectedIndex = 0 }
                Keys.onPressed: event => simple.launcher.handleKey(event)
                Accessible.name: "Search"
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: input.text.length === 0
                text: simple.launcher.mode.id === "apps" ? "Search …" : simple.launcher.mode.label + " …"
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
        implicitHeight: simple.rowPitch * Metrics.launcherSimpleRows - Metrics.spaceXxs

        ListView {
            id: list
            anchors.fill: parent
            clip: true
            spacing: Metrics.spaceXxs
            boundsBehavior: Flickable.StopAtBounds
            ScrollFeel { view: list }
            model: ScriptModel { values: simple.launcher.resultRows.keys }
            currentIndex: simple.launcher.selectedIndex
            // The selection is one card that glides to the row it marks.
            highlightFollowsCurrentItem: true
            highlightMoveDuration: Animations.motionEnabled ? Animations.control : 0
            highlightMoveVelocity: -1
            highlightResizeDuration: 0
            highlight: Rectangle {
                radius: Metrics.radiusMd
                color: Colors.surface2
                Rectangle {
                    x: Metrics.spaceXxs
                    anchors.verticalCenter: parent.verticalCenter
                    width: Metrics.launcherSimpleMark
                    height: parent.height * 0.42
                    radius: width / 2
                    color: Colors.accentFill
                }
            }
            Connections {
                target: simple.launcher
                function onSelectedIndexChanged() {
                    if (list.count > 0) list.positionViewAtIndex(Math.min(simple.launcher.selectedIndex, list.count - 1), ListView.Contain)
                }
            }

            delegate: Item {
                id: row
                required property string modelData
                required property int index
                readonly property var entry: simple.launcher.resultRows.byKey[modelData] || ({})
                width: list.width
                height: Metrics.launcherSimpleRow

                // The entrance: in from a little lower, one row after another.
                property real shift: 0
                opacity: 1
                transform: Translate { y: row.shift }
                function enter() {
                    if (!Animations.motionEnabled || row.index >= Metrics.launcherSimpleRows) return
                    entrance.stop()
                    row.opacity = 0
                    row.shift = Metrics.spaceMd
                    entrance.start()
                }
                Component.onCompleted: enter()
                Connections {
                    target: simple
                    function onOpeningChanged() { row.enter() }
                }
                SequentialAnimation {
                    id: entrance
                    PauseAnimation { duration: Math.max(0, row.index) * Animations.stagger }
                    ParallelAnimation {
                        NumberAnimation { target: row; property: "opacity"; to: 1; duration: Animations.hover; easing.type: Animations.easingEnter }
                        NumberAnimation { target: row; property: "shift"; to: 0; duration: Animations.control; easing.type: Animations.easingEnter }
                    }
                }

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
                    // The pointer selects only when it moves: a list that
                    // scrolls under a resting pointer must not take the
                    // selection away from the keys.
                    onPositionChanged: simple.launcher.selectedIndex = row.index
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
