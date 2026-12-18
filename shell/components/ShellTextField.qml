import QtQuick
import QtQuick.Layouts
import qs.theme

// One UI input: a filled capsule with an icon, placeholder and optional busy
// indicator. Focus shows the focus ring every other control shows.
Rectangle {
    id: root
    property alias text: input.text
    // Typed into since the last Return; Settings keeps a page loaded while set.
    property bool edited: false
    // What Escape goes back to: the text on focus or at the last Return, so a
    // field that writes as it changes is not stored empty.
    property string savedText: ""
    objectName: "shellTextField"
    property alias echoMode: input.echoMode
    readonly property alias inputActiveFocus: input.activeFocus
    property string icon: ""
    property string placeholder: ""
    property bool busy: false
    // Tab / Shift+Tab move between fields that opt in (forms).
    property bool focusOnTab: true
    property bool selectAllOnFocus: false
    // The hero field of a panel: taller, card-shaped, in the title size.
    property bool large: false
    // Off for a surface's only field that holds the focus while it is open:
    // an outline that never goes away reads as a stuck border.
    property bool focusOutline: true
    // An invalid value: a danger outline, the focus ring still drawn on focus.
    property bool error: false
    // Disabled, it takes neither the focus nor a key nor a click.
    property bool enabledState: true
    property string accessibleName: ""
    signal accepted()
    signal escapePressed()
    // Delete with an empty field (TextInput would swallow the key otherwise).
    signal deleteOnEmpty()
    // First refusal on every key, so a panel can drive a list from its search field.
    signal keyPressed(var event)

    // Returns false when the text is already saved, leaving Escape to the owner.
    function revert() {
        if (input.text === root.savedText) return false
        input.text = root.savedText
        root.edited = false
        return true
    }

    // Focus a panel hands the field as it opens is quiet: no ring.
    property bool quietFocus: false
    function focusInput(reason) {
        // Or the quiet flag outlives a focus that never comes.
        if (!root.enabledState) return
        quietFocus = reason === undefined
        input.forceActiveFocus(reason === undefined ? Qt.OtherFocusReason : reason)
    }

    implicitHeight: large ? Metrics.controlHeight + Metrics.spaceLg : Metrics.controlHeight
    radius: large ? Metrics.radiusCard : Metrics.pillRadius(height)
    color: input.activeFocus ? Colors.controlFillHover : Colors.controlFill
    opacity: enabledState ? 1 : Effects.disabledOpacity
    border.width: Metrics.borderWidth
    border.color: error ? Colors.danger : large ? Colors.border : "transparent"
    Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }

    // Not for the focus a panel hands its field on open: the field holds it
    // all along, so the ring would mark nothing.
    FocusRing { active: input.activeFocus && root.focusOutline && !root.quietFocus; controlRadius: root.radius }

    // The whole capsule takes a click, its glyph and padding too, not only the line of text
    // (which lies above this and keeps its own clicks).
    MouseArea {
        anchors.fill: parent
        enabled: root.enabledState
        cursorShape: Qt.IBeamCursor
        onPressed: root.focusInput(Qt.MouseFocusReason)
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Metrics.spaceLg
        anchors.rightMargin: Metrics.spaceLg
        spacing: Metrics.spaceSm
        ShellIcon {
            visible: root.icon.length > 0
            glyph: root.icon
            size: root.large ? Metrics.iconMd : Metrics.iconSm
            color: root.large ? Colors.accentForeground : Colors.mutedText
        }
        TextInput {
            id: input
            Layout.fillWidth: true
            color: Colors.text
            selectionColor: Colors.accentSoft
            font.family: Typography.family
            font.weight: Typography.regular
            font.pixelSize: root.large ? Typography.titleSize : Typography.bodySize
            selectedTextColor: Colors.text
            clip: true
            enabled: root.enabledState
            activeFocusOnTab: root.focusOnTab
            Accessible.role: Accessible.EditableText
            Accessible.name: root.accessibleName || root.placeholder
            onActiveFocusChanged: {
                if (!activeFocus) {
                    root.quietFocus = false
                    // The copy goes with the focus: the field may hold a passphrase.
                    root.savedText = ""
                    return
                }
                root.savedText = text
                if (root.selectAllOnFocus) selectAll()
            }
            onAccepted: {
                // Taken first: the owner's handler can close the panel and the field with it.
                const field = root
                field.edited = false
                field.accepted()
                // After the handler, which may have emptied the field for the
                // next entry, and only if it kept the focus.
                if (field && field.inputActiveFocus) field.savedText = field.text
            }
            onTextEdited: root.edited = true
            // A caret that stands still: each blink of Qt's redraws the whole
            // window and its blur, so this one is drawn instead.
            onCursorVisibleChanged: if (cursorVisible) cursorVisible = false
            Rectangle {
                visible: input.activeFocus && !input.readOnly
                x: input.cursorRectangle.x
                y: input.cursorRectangle.y
                width: Math.max(1, Metrics.borderWidth)
                height: input.cursorRectangle.height
                color: input.color
            }
            Keys.onPressed: event => root.keyPressed(event)
            Keys.onDeletePressed: event => {
                if (text.length) { event.accepted = false; return }
                root.deleteOnEmpty()
            }
            // Escape restores savedText; only an Escape with nothing to restore
            // goes on to the owner, so one press never does both.
            Keys.onEscapePressed: event => {
                if (root.revert()) return
                event.accepted = false
                root.escapePressed()
            }
            ShellText {
                visible: parent.text.length === 0
                anchors.verticalCenter: parent.verticalCenter
                text: root.placeholder
                // The size of what is typed in its place, or the text jumps on the first key.
                font.pixelSize: input.font.pixelSize
                // Read like text (4.5:1); subtleText is for marks, not words.
                color: Colors.mutedText
            }
        }
        ShellIcon {
            visible: root.busy
            glyph: Icons.refresh
            size: Metrics.iconSm
            color: Colors.mutedText
            RotationAnimation on rotation {
                running: root.busy && root.visible && Animations.motionEnabled
                from: 0
                to: 360
                loops: Animation.Infinite
                duration: Animations.spinner
            }
        }
    }
}
