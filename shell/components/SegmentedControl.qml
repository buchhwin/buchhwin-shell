import QtQuick
import QtQuick.Layouts
import qs.theme

// Two or three short choices at their own width (never stretched); more, or long labels, are a ShellSelect. "underline" slides an accent line instead of the capsule.
Item {
    id: root
    property var options: []          // [{ value, label, icon, badge }]
    property string current: options.length ? options[0].value : ""
    property string style: "pill"
    // Compact: only the active segment shows its label, the others their icon.
    property bool compact: false
    // Where the segments stand when the control is wider than they are.
    property int alignment: Qt.AlignRight
    // Every segment takes the widest one's width.
    property real widest: 0
    function measureWidest() {
        let most = 0
        for (let i = 0; i < segmentRepeater.count; ++i) {
            const item = segmentRepeater.itemAt(i)
            if (item) most = Math.max(most, item.implicitWidth)
        }
        widest = most
    }
    onOptionsChanged: Qt.callLater(measureWidest)
    // Background corner radius; embedded controls match their container.
    property real backgroundRadius: Metrics.pillRadius(implicitHeight)
    property bool focusOnTab: true
    // Dimmed, nothing answers: mouse, arrows or screen reader.
    property bool enabledState: true
    signal selected(string value)

    readonly property int currentIndex: options.findIndex(option => option.value === root.current)
    function step(delta) {
        if (!root.enabledState || !options.length) return
        const next = Math.max(0, Math.min(options.length - 1, (currentIndex < 0 ? 0 : currentIndex) + delta))
        if (options[next].value !== root.current) root.selected(options[next].value)
    }
    function choose(value) {
        if (root.enabledState) root.selected(value)
    }

    activeFocusOnTab: focusOnTab && enabledState
    opacity: enabledState ? 1 : Effects.disabledOpacity
    // One tab stop; Left and Right move inside. Up and Down stay with the panel's walk between controls.
    Keys.onLeftPressed: root.step(-1)
    Keys.onRightPressed: root.step(1)
    Keys.onUpPressed: event => event.accepted = false
    Keys.onDownPressed: event => event.accepted = false
    FocusRing { active: root.activeFocus; controlRadius: root.backgroundRadius }

    property string accessibleName: ""
    Accessible.role: root.style === "underline" ? Accessible.PageTabList : Accessible.ComboBox
    Accessible.name: root.accessibleName
    Accessible.description: root.currentIndex >= 0 ? (root.options[root.currentIndex].label || "") : ""

    property real activeX: 0
    property real activeWidth: 0
    property bool indicatorReady: false
    function syncIndicator(segment) {
        activeX = segment.x
        activeWidth = segment.width
        indicatorReady = activeWidth > 0
    }

    implicitHeight: style === "underline" ? Metrics.controlHeight + Metrics.spaceXs : Metrics.controlHeight
    // The row sits inside the trough's inset, so the control asks for it too.
    implicitWidth: row.implicitWidth + row.anchors.leftMargin + row.anchors.rightMargin

    // The trough and the segments at their own width.
    Item {
        id: frame
        width: Math.min(root.width, root.implicitWidth)
        height: root.height
        x: root.alignment & Qt.AlignHCenter ? (root.width - width) / 2
            : root.alignment & Qt.AlignLeft ? 0 : root.width - width

        Rectangle {
            anchors.fill: parent
            visible: root.style === "pill"
            radius: root.backgroundRadius
            color: Colors.sunken
            border.width: Metrics.borderWidth
            border.color: Colors.border
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Metrics.borderWidth
            visible: root.style === "underline"
            color: Colors.border
        }
    }

    // Sliding selection: a capsule for "pill", a line for "underline".
    Rectangle {
        id: indicator
        // Nothing selected, nothing drawn: the capsule would sit empty where it last was.
        visible: root.indicatorReady && root.currentIndex >= 0
        x: row.x + root.activeX + (root.style === "underline" ? Metrics.spaceLg : 0)
        width: Math.max(0, root.activeWidth - (root.style === "underline" ? Metrics.spaceLg * 2 : 0))
        y: root.style === "underline" ? parent.height - height : Metrics.spaceXxs + Metrics.borderWidth
        height: root.style === "underline" ? Metrics.focusBorderWidth : parent.height - (Metrics.spaceXxs + Metrics.borderWidth) * 2
        radius: root.style === "underline" ? height : Metrics.pillRadius(height)
        // A mark, not a fill: the accent made readable on the surface (3:1).
        color: root.style === "underline" ? Colors.accentLine : Colors.segmentSelected
        border.width: root.style === "underline" ? 0 : Metrics.borderWidth
        border.color: Colors.segmentBorder
        Behavior on x { enabled: Animations.motionEnabled; SpringMotion { kind: "fast" } }
        Behavior on width { enabled: Animations.motionEnabled; SpringMotion { kind: "fast" } }
    }

    RowLayout {
        id: row
        anchors.fill: frame
        anchors.margins: root.style === "pill" ? Metrics.spaceXxs + Metrics.borderWidth : 0
        spacing: root.style === "pill" ? Metrics.spaceXxs : 0

        Repeater {
            id: segmentRepeater
            model: root.options
            delegate: Item {
                id: segment
                required property var modelData
                readonly property bool active: modelData.value === root.current
                readonly property bool iconOnly: root.compact && !segment.active
                    && (segment.modelData.icon || "").length > 0
                readonly property bool hovered: segmentMouse.containsMouse && root.enabledState
                Layout.fillHeight: true
                Layout.preferredWidth: root.compact ? implicitWidth : Math.max(implicitWidth, root.widest)
                onImplicitWidthChanged: Qt.callLater(root.measureWidest)
                implicitWidth: segmentRow.implicitWidth + Metrics.controlPaddingSm * 2
                // Never below the label: a wide font would overlap segments.
                Layout.minimumWidth: Math.min(implicitWidth, root.width / Math.max(1, root.options.length))

                onActiveChanged: if (active) root.syncIndicator(segment)
                onXChanged: if (active) root.syncIndicator(segment)
                onWidthChanged: if (active) root.syncIndicator(segment)
                Component.onCompleted: if (active) root.syncIndicator(segment)

                Accessible.role: root.style === "underline" ? Accessible.PageTab : Accessible.RadioButton
                Accessible.name: segment.modelData.label || ""
                Accessible.checkable: true
                Accessible.checked: segment.active
                Accessible.onPressAction: root.choose(segment.modelData.value)

                // A tooltip only where it adds something: a glyph's label or the option's own tip.
                ToolTipHost {
                    id: tip
                    anchorItem: segment
                    text: !root.enabledState ? ""
                        : (segment.modelData.toolTip || "").length ? segment.modelData.toolTip
                        : segment.iconOnly ? (segment.modelData.label || "") : ""
                    onTextChanged: if (!text.length) release()
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: root.style === "pill" ? 0 : Metrics.spaceXs
                    anchors.bottomMargin: root.style === "pill" ? 0 : Metrics.spaceXs
                    radius: Metrics.pillRadius(height)
                    color: segmentMouse.pressed && segment.hovered ? Colors.pressed
                        : segment.hovered && !segment.active ? Colors.hover : "transparent"
                    Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
                }

                RowLayout {
                    id: segmentRow
                    anchors.centerIn: parent
                    // Never wider than the segment; a cap read from the segment's width was a recursive rearrange.
                    width: Math.min(implicitWidth, Math.max(0, segment.width - Metrics.controlPaddingSm * 2))
                    spacing: Metrics.spaceSm
                    ShellIcon {
                        visible: (segment.modelData.icon || "").length > 0
                        glyph: segment.modelData.icon || ""
                        size: Metrics.iconSm
                        color: segment.active ? Colors.accentForeground : Colors.mutedText
                    }
                    ShellText {
                        visible: !segment.iconOnly
                        text: segment.modelData.label
                        color: segment.active ? (root.style === "pill" ? Colors.text : Colors.accentForeground) : Colors.mutedText
                        // The label gives way when the row is narrower than its content.
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        visible: (segment.modelData.badge || "").length > 0 && (!root.compact || segment.active)
                        Layout.preferredWidth: badgeText.implicitWidth + Metrics.spaceSm * 2
                        Layout.preferredHeight: badgeText.implicitHeight + Metrics.spaceXxs * 2
                        radius: Metrics.pillRadius(height)
                        color: segment.active ? Colors.accentFill : Colors.surface2
                        ShellText {
                            id: badgeText
                            anchors.centerIn: parent
                            text: segment.modelData.badge || ""
                            role: "caption"
                            color: segment.active ? Colors.accentFillText : Colors.mutedText
                        }
                    }
                }

                MouseArea {
                    id: segmentMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.enabledState
                    cursorShape: Qt.PointingHandCursor
                    onEntered: tip.arm()
                    onExited: tip.release()
                    onClicked: {
                        tip.release()
                        root.choose(segment.modelData.value)
                    }
                }
            }
        }
    }
}
