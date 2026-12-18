import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import qs.theme

// A capsule showing the value that opens into a filterable list; at its longest label's width unless a form stretches it.
ColumnLayout {
    id: root
    property var options: []             // [{ value, label }]
    property string current: ""
    property bool filterable: options.length > 12
    property bool expanded: false
    property string filter: ""
    property real listHeight: Metrics.selectListHeight
    property bool previewFonts: false
    property string placeholder: ""
    property bool focusOnTab: true
    property string accessibleName: ""
    // Dimmed, it neither opens nor steps.
    property bool enabledState: true
    signal selected(string value)
    spacing: Metrics.spaceXs

    // The header label's own font; read in the binding so a font loaded later measures again.
    FontMetrics { id: labelMetrics; font: headerLabel.font }
    readonly property real closedWidth: {
        if (options.length > 12) return Metrics.selectMaxWidth
        labelMetrics.font
        labelMetrics.height
        let most = labelMetrics.advanceWidth(placeholder)
        for (const option of options) most = Math.max(most, labelMetrics.advanceWidth(option.label || ""))
        return Math.max(Metrics.selectMinWidth, Math.min(Metrics.selectMaxWidth,
            Math.ceil(most) + Metrics.spaceLg * 2 + Metrics.spaceSm + Metrics.iconSm))
    }
    // Open, the list gets room for its rows.
    Layout.preferredWidth: expanded ? Math.max(closedWidth, Metrics.selectMaxWidth) : closedWidth
    opacity: enabledState ? 1 : Effects.disabledOpacity

    // A filter takes the focus as the list opens, so typing filters at once; after a click quietly, without a ring. Closing hands the focus back where it came from, so Escape does not close Settings with the list still open.
    property Item returnFocus: null
    property bool quietFilter: false
    property bool quietHeader: false
    function openList(fromKeyboard) {
        if (!root.enabledState || root.expanded) return
        filterInput.text = ""
        root.filter = ""
        root.returnFocus = fromKeyboard ? header : Window.activeFocusItem
        root.expanded = true
        if (!root.filterable) {
            if (fromKeyboard) return
            root.quietHeader = !header.activeFocus
            header.forceActiveFocus(Qt.MouseFocusReason)
            return
        }
        root.quietFilter = !fromKeyboard
        filterInput.forceActiveFocus(fromKeyboard ? Qt.TabFocusReason : Qt.MouseFocusReason)
    }
    function closeList() {
        if (!root.expanded) return
        // Read before the list goes: hiding the filter takes its focus away.
        const back = filterInput.activeFocus || (header.activeFocus && root.quietHeader) ? root.returnFocus : null
        root.expanded = false
        root.returnFocus = null
        if (back && back.visible) back.forceActiveFocus(Qt.OtherFocusReason)
    }
    // An open list goes with its window: Settings keeps its page and the list was still open when it came back.
    Window.onWindowChanged: if (!Window.window) root.closeList()
    Window.onVisibilityChanged: if (Window.visibility === Window.Hidden) root.closeList()
    function toggleList(fromKeyboard) {
        if (root.expanded) root.closeList()
        else root.openList(fromKeyboard)
    }
    onEnabledStateChanged: if (!enabledState) root.closeList()

    // The keys live on the header; a panel walking its controls calls focusInput() (ShellPanel.navigateKey).
    function focusInput(reason) {
        header.forceActiveFocus(reason === undefined ? Qt.OtherFocusReason : reason)
    }
    // The line a row's label centres on while the open list grows the select.
    readonly property real firstLineHeight: header.height

    readonly property int currentIndex: options.findIndex(option => option.value === root.current)
    function step(delta) {
        root.quietHeader = false
        if (!root.enabledState || !options.length) return
        const next = Math.max(0, Math.min(options.length - 1, (currentIndex < 0 ? 0 : currentIndex) + delta))
        if (options[next].value !== root.current) root.selected(options[next].value)
    }

    // The row the keyboard is on while open; -1 starts at the value.
    property int walked: -1
    readonly property int walkIndex: {
        if (!expanded || !visibleOptions.length) return -1
        const here = visibleOptions.findIndex(option => option.value === root.current)
        const start = here >= 0 ? here : 0
        return Math.max(0, Math.min(visibleOptions.length - 1, walked < 0 ? start : walked))
    }
    function walk(delta) {
        root.quietHeader = false
        if (!visibleOptions.length) return
        walked = Math.max(0, Math.min(visibleOptions.length - 1, walkIndex + delta))
    }
    function takeWalked() {
        const option = visibleOptions[walkIndex]
        if (option && option.value !== root.current) root.selected(option.value)
        root.closeList()
    }
    onExpandedChanged: walked = -1
    onFilterChanged: walked = -1

    readonly property var currentOption: options.find(option => option.value === current) || null
    readonly property var visibleOptions: filter.length
        ? options.filter(option => option.label.toLowerCase().includes(filter.toLowerCase())) : options

    Rectangle {
        id: header
        // One tab stop: the arrows walk the values (or the open list), Space opens it; dimmed, the arrows go on to the panel.
        activeFocusOnTab: root.focusOnTab && root.enabledState
        Keys.onUpPressed: event => {
            if (!root.enabledState) event.accepted = false
            else if (root.expanded) root.walk(-1)
            else root.step(-1)
        }
        Keys.onDownPressed: event => {
            if (!root.enabledState) event.accepted = false
            else if (root.expanded) root.walk(1)
            else root.step(1)
        }
        Keys.onReturnPressed: event => { if (root.expanded) root.takeWalked(); else event.accepted = false }
        Keys.onEnterPressed: event => { if (root.expanded) root.takeWalked(); else event.accepted = false }
        Keys.onSpacePressed: root.toggleList(true)
        Keys.onEscapePressed: event => { if (root.expanded) root.closeList(); else event.accepted = false }
        // No ring for a focus a click handed over; a key brings it back.
        FocusRing { active: header.activeFocus && !root.quietHeader; controlRadius: header.radius }
        onActiveFocusChanged: if (!activeFocus) root.quietHeader = false
        Accessible.role: Accessible.ComboBox
        Accessible.name: root.accessibleName
        Accessible.description: root.currentOption ? root.currentOption.label : root.current
        Layout.fillWidth: true
        implicitHeight: Metrics.controlHeight
        radius: Metrics.pillRadius(height)
        readonly property bool hovered: headerMouse.containsMouse && root.enabledState
        readonly property bool down: headerMouse.pressed && hovered
        color: down ? Colors.controlFillPressed
            : hovered || root.expanded ? Colors.controlFillHover : Colors.controlFill
        border.width: Metrics.borderWidth
        border.color: root.expanded ? Colors.accentBorder : "transparent"
        scale: down ? Effects.pressScale : 1
        Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
        Behavior on scale { NumberAnimation { duration: Animations.move(Animations.press); easing.type: Animations.easing } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Metrics.spaceLg
            anchors.rightMargin: Metrics.spaceLg
            spacing: Metrics.spaceSm
            ShellText {
                id: headerLabel
                Layout.fillWidth: true
                text: root.currentOption ? root.currentOption.label : root.current.length ? root.current : root.placeholder
                color: root.currentOption || root.current.length ? Colors.text : Colors.mutedText
                font.family: root.previewFonts && root.current.length ? root.current : Typography.family
            }
            ShellIcon {
                glyph: Icons.collapse
                size: Metrics.iconSm
                color: Colors.mutedText
                rotation: root.expanded ? -180 : 0
                Behavior on rotation { NumberAnimation { duration: Animations.move(Animations.control); easing.type: Animations.easing } }
            }
        }
        MouseArea {
            id: headerMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: root.enabledState
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggleList(false)
        }
    }

    Rectangle {
        Layout.fillWidth: true
        visible: root.expanded
        implicitHeight: listColumn.implicitHeight + Metrics.spaceSm * 2
        radius: Metrics.radiusCard
        color: Colors.solidSurface
        border.width: Metrics.borderWidth
        border.color: Colors.border

        ColumnLayout {
            id: listColumn
            anchors.fill: parent
            anchors.margins: Metrics.spaceSm
            spacing: Metrics.spaceXxs

            Rectangle {
                id: filterBox
                Layout.fillWidth: true
                visible: root.filterable
                implicitHeight: Metrics.controlHeightSm + Metrics.spaceXs
                radius: Metrics.pillRadius(height)
                color: Colors.controlFill
                // The ring once the focus came from the keyboard.
                FocusRing { active: filterInput.activeFocus && !root.quietFilter; controlRadius: filterBox.radius }
                TextInput {
                    id: filterInput
                    anchors.fill: parent
                    anchors.leftMargin: Metrics.spaceMd
                    anchors.rightMargin: Metrics.spaceMd
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    color: Colors.text
                    font.family: Typography.family
                    font.weight: Typography.regular
                    font.pixelSize: Typography.smallSize
                    onTextChanged: root.filter = text
                    onActiveFocusChanged: if (!activeFocus) root.quietFilter = false
                    // Up, Down, Enter and Escape from the filter; Enter with nothing left keeps the list open to correct it.
                    Keys.onUpPressed: root.walk(-1)
                    Keys.onDownPressed: root.walk(1)
                    Keys.onReturnPressed: if (root.visibleOptions.length) root.takeWalked()
                    Keys.onEnterPressed: if (root.visibleOptions.length) root.takeWalked()
                    Keys.onEscapePressed: root.closeList()
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "Filter"
                    // Text contrast (4.5:1).
                    ShellText { visible: parent.text.length === 0; anchors.verticalCenter: parent.verticalCenter; text: "Filter …"; role: "small"; color: Colors.mutedText }
                }
            }

            // An empty box would read as still loading.
            ShellText {
                Layout.fillWidth: true
                Layout.leftMargin: Metrics.spaceMd
                Layout.preferredHeight: Metrics.controlHeight
                visible: root.filter.length > 0 && root.visibleOptions.length === 0
                verticalAlignment: Text.AlignVCenter
                text: "No matches"
                role: "small"
                muted: true
            }

            // Built only while open: a font list is long.
            Loader {
                Layout.fillWidth: true
                active: root.expanded
                sourceComponent: ListView {
                    id: list
                    implicitHeight: Math.min(contentHeight, root.listHeight)
                    clip: true
                    model: root.visibleOptions
                    boundsBehavior: Flickable.StopAtBounds
                    // A glide moved by its own binding, never by the view: a view following its current item pulled rows under a resting pointer.
                    currentIndex: root.walkIndex
                    highlightFollowsCurrentItem: false
                    highlight: GlideHighlight { target: list.currentItem; level: 1 }
                    property bool pointerWalks: false
                    PointerMotion { id: motion }
                    function reveal() {
                        forceLayout()
                        if (root.walkIndex >= 0 && count > 0) positionViewAtIndex(Math.min(root.walkIndex, count - 1), ListView.Contain)
                    }
                    // After the change is taken: a filter changes the rows and the walk together.
                    Component.onCompleted: reveal()
                    Connections {
                        target: root
                        function onWalkIndexChanged() { if (!list.pointerWalks) Qt.callLater(list.reveal) }
                    }
                    // Its own wheel while it can scroll, the page's at an end.
                    ScrollFeel { view: list }
                    delegate: ListRow {
                        id: optionRow
                        required property var modelData
                        required property int index
                        width: list.width
                        implicitHeight: Metrics.controlHeight
                        title: modelData.label
                        // Walked by the arrows from the header or filter, not a Tab stop: a
                        // row chosen from its own focus took the focus with it as it went.
                        focusOnTab: false
                        // The value has a check in the accent (3:1 on the glide too).
                        glided: true
                        pointerMotion: motion
                        onPointed: if (root.walkIndex !== optionRow.index) {
                            list.pointerWalks = true
                            root.walked = optionRow.index
                            list.pointerWalks = false
                        }
                        ShellIcon {
                            visible: modelData.value === root.current
                            glyph: Icons.check
                            size: Metrics.iconSm
                            color: Colors.accentForeground
                        }
                        onClicked: { root.selected(modelData.value); root.closeList() }
                    }
                }
            }
        }
    }
}
