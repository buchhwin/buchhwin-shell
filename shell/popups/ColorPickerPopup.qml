import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// The colour picker's own window: what has been picked, and the way to pick
// again. A click on a swatch copies it back to the clipboard - the history is
// there to be used, not only to be looked at.
PopupPanel {
    id: root
    panelId: "colorPicker"
    heading: "Colors"
    detail: ColorPickerService.history.length
        ? ColorPickerService.history.length + " picked · " + ShortcutService.keyHint("SUPER + SHIFT + C", true) + " picks another"
        : ShortcutService.keyHint("SUPER + SHIFT + C", true) + " picks one off the screen"
    glyph: "󰈊"
    glyphActive: ColorPickerService.history.length > 0
    // No footer: clearing the history is a button in the body, not a link that looks like
    // the other popups' "X settings".

    body: ColumnLayout {
        id: content
        spacing: Metrics.pageGap

        // The swatch copied last, for a moment: its hex gives way to a check, the sign that
        // the copy went through (wl-copy says nothing, and the popup stays as it was).
        property string copied: ""
        function copy(colour) {
            ColorPickerService.copy(colour)
            copied = colour
            copiedTimer.restart()
        }
        Timer { id: copiedTimer; interval: Metrics.osdTimeout; onTriggered: content.copied = "" }

        ShellButton {
            Layout.fillWidth: true
            icon: "󰈊"
            text: "Pick a color"
            variant: "accent"
            onClicked: {
                // The overlay covers the screen, so this panel goes first -
                // two full-screen surfaces both wanting the keyboard is the
                // one arrangement neither of them survives.
                PanelService.close("colorPicker")
                ColorPickerService.open()
            }
        }

        EmptyState {
            Layout.fillWidth: true
            visible: ColorPickerService.history.length === 0
            icon: "󰈊"
            title: "Nothing picked yet"
            description: "Pick a color off the screen and it lands here and in the clipboard"
        }

        Flow {
            Layout.fillWidth: true
            visible: ColorPickerService.history.length > 0
            spacing: Metrics.spaceSm

            Repeater {
                model: ColorPickerService.history
                // A chip rather than a square: it carries its own hex, so the
                // row can be read without hovering anything, and it is as wide
                // as that number needs - a square with the number written
                // across it spills into its neighbours.
                Rectangle {
                    id: swatch
                    required property string modelData
                    implicitWidth: hex.implicitWidth + Metrics.spaceMd * 2
                    implicitHeight: Metrics.colorSwatch
                    radius: Metrics.radiusInner
                    color: swatch.modelData
                    border.width: swatchMouse.containsMouse ? Metrics.focusBorderWidth : Metrics.borderWidth
                    border.color: swatchMouse.containsMouse ? Colors.accentLine : Colors.border

                    // A stop for the panel's keys (NavLogic) like every other
                    // control here, and Return or Space copies as a click does.
                    property bool focusOnTab: true
                    activeFocusOnTab: focusOnTab
                    Keys.onReturnPressed: content.copy(swatch.modelData)
                    Keys.onEnterPressed: content.copy(swatch.modelData)
                    Keys.onSpacePressed: content.copy(swatch.modelData)
                    Accessible.role: Accessible.Button
                    Accessible.name: "Copy " + swatch.modelData.toUpperCase()
                    Accessible.onPressAction: content.copy(swatch.modelData)
                    readonly property bool justCopied: content.copied === swatch.modelData
                    FocusRing { active: swatch.activeFocus; controlRadius: swatch.radius }

                    // In whichever ink reads on it: a fixed one disappears into half the
                    // colours anybody picks.
                    // Kept in place while the check stands over it, so the chip keeps its
                    // width.
                    ShellText {
                        id: hex
                        anchors.centerIn: parent
                        opacity: swatch.justCopied ? 0 : 1
                        text: swatch.modelData.slice(1).toUpperCase()
                        role: "small"
                        font.features: { "tnum": 1 }
                        // Small words, so 4.5:1 (labelOn); textOn's 3:1 is
                        // for marks.
                        color: Colors.labelOn(swatch.modelData)
                    }
                    ShellIcon {
                        anchors.centerIn: parent
                        visible: swatch.justCopied
                        glyph: Icons.check
                        size: Metrics.iconSm
                        // A mark: textOn's 3:1.
                        color: Colors.textOn(swatch.modelData)
                    }

                    MouseArea {
                        id: swatchMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: content.copy(swatch.modelData)
                    }
                }
            }
        }

        // The whole history, for good; only there while there is something to clear.
        ShellButton {
            Layout.alignment: Qt.AlignRight
            visible: ColorPickerService.history.length > 0
            // A glyph, as the notification centre's and the clipboard's Clear.
            icon: Icons.remove
            toolTip: "Clear"
            variant: "ghost"
            compact: true
            // At once, no question.
            onClicked: ColorPickerService.clearHistory()
        }
    }
}
