import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import qs.theme

// One setting: an optional icon and the label, with a short muted line under
// it, on the left; the control at the row's right end at its own width. A
// slider or a field (`wide`) takes the end up to Metrics.settingsWideControl.
// A control that does not fit beside the label moves under it instead of
// squeezing the two together.
GridLayout {
    id: root
    property string label: ""
    property string description: ""
    property string icon: ""
    // A longer explanation behind a small "i" after the label (InfoTip): the
    // bubble is drawn on the overlay and moves nothing.
    property string hint: ""
    readonly property string hintText: hint
    property bool wide: false
    // The explanation shows when the row's control takes the focus, so the
    // keyboard reaches it without a tab stop of its own. Walked from
    // `Window.activeFocusItem`: the control is a grandchild of the slot.
    readonly property bool controlFocused: {
        let item = Window.activeFocusItem
        while (item) {
            if (item === slot) return true
            item = item.parent
        }
        return false
    }
    // `arm`, not `show`: tabbing past a row does not flash its bubble.
    onControlFocusedChanged: if (hintText.length) controlFocused ? mark.arm() : mark.hide()

    readonly property real labelNeed: Math.min(name.implicitWidth, Metrics.selectMinWidth)
        + (icon.length ? Metrics.settingsRowIcon + Metrics.spaceMd : 0)
    readonly property real controlWidth: wide ? Math.min(Metrics.settingsWideControl, Math.max(slot.implicitWidth, width / 2))
        : slot.implicitWidth
    readonly property bool stacked: width > 0 && controlWidth + labelNeed + columnSpacing > width
    default property alias control: slot.data

    columns: stacked ? 1 : 2
    columnSpacing: Metrics.spaceLg
    rowSpacing: Metrics.spaceSm

    // The height the label centres on: the control's first line, not the
    // whole slot - a select that opens inline grows the slot by its list
    // (`firstLineHeight`, ShellSelect).
    readonly property bool controlGrown: !stacked && controlLine < slot.height
    readonly property real controlLine: {
        const kids = slot.children
        let line = 0, grows = false
        for (let i = 0; i < kids.length; ++i) {
            const kid = kids[i]
            if (!kid.visible) continue
            if (kid.firstLineHeight !== undefined) {
                grows = true
                line = Math.max(line, kid.firstLineHeight)
            } else {
                line = Math.max(line, kid.height)
            }
        }
        return grows ? line : slot.height
    }

    // The row's label is the control's name for a screen reader: every
    // control that has an `accessibleName` and was not given one gets it.
    property string namedAs: ""
    function nameControls() {
        const kids = slot.children
        for (let i = 0; i < kids.length; ++i) {
            const kid = kids[i]
            if (kid.accessibleName === undefined) continue
            if (kid.accessibleName === root.label) continue
            if (kid.accessibleName === "" || kid.accessibleName === root.namedAs) kid.accessibleName = root.label
        }
        root.namedAs = root.label
    }
    onLabelChanged: nameControls()
    Component.onCompleted: nameControls()

    RowLayout {
        id: labelSide
        Layout.fillWidth: true
        Layout.minimumHeight: root.stacked ? 0 : Metrics.controlHeight
        Layout.alignment: root.controlGrown ? Qt.AlignLeft | Qt.AlignTop : Qt.AlignLeft | Qt.AlignVCenter
        spacing: Metrics.spaceMd

        ShellIcon {
            visible: root.icon.length > 0
            Layout.preferredWidth: Metrics.settingsRowIcon
            glyph: root.icon
            size: Metrics.settingsRowIcon
            color: Colors.mutedText
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Metrics.spaceXxs
            ShellText {
                id: name
                readonly property real lineHeight: lineCount > 0 ? contentHeight / lineCount : implicitHeight
                Layout.fillWidth: true
                visible: text.length > 0
                text: root.label
                wrapMode: Text.Wrap

                // Placed inside the name, after its last word, and positioned
                // rather than laid out: a sibling capped against the row's
                // width is a recursive rearrange.
                InfoTip {
                    id: mark
                    text: root.hintText
                    x: Math.max(0, Math.min(name.contentWidth + Metrics.spaceXs, name.width - implicitWidth))
                    y: Math.max(0, Math.round((name.lineHeight - implicitHeight) / 2))
                }
            }
            ShellText {
                Layout.fillWidth: true
                visible: text.length > 0
                text: root.description
                role: "small"
                muted: true
                wrapMode: Text.Wrap
            }
        }
    }
    RowLayout {
        id: slot
        Layout.fillWidth: root.stacked && root.wide
        Layout.preferredWidth: root.wide && !root.stacked ? root.controlWidth : -1
        Layout.alignment: (root.stacked ? Qt.AlignLeft : Qt.AlignRight) | (root.controlGrown ? Qt.AlignTop : Qt.AlignVCenter)
        spacing: Metrics.spaceSm
        // A control added later (a Repeater, a Loader) is named too.
        onChildrenChanged: root.nameControls()
    }
}
