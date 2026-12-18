import QtQuick
import qs.theme

// The small "i" after a label with more to say; the explanation appears in a bubble that moves nothing.
// Not a ShellButton: there is nothing to click.
Item {
    id: root
    property string text: ""
    property int size: Metrics.iconXs
    // Another sign for a note of another kind: a padlock for what is changed
    // elsewhere, a warning in its own ink.
    property string glyph: Icons.info
    property color ink: Colors.subtleText

    implicitWidth: size
    implicitHeight: size
    visible: root.text.length > 0

    ToolTipHost {
        id: tip
        anchorItem: root
        text: root.text
    }

    // Exposed so tests can drive them (hover never registers in a nested session). SettingRow calls
    // `arm` on keyboard focus, with the same wait, so tabbing past rows does not flash every bubble.
    function findLayer() { return tip.findLayer() }
    function arm() { tip.arm() }
    function show() { tip.show() }
    function hide() { tip.release() }

    ShellIcon {
        id: glyph
        anchors.centerIn: parent
        glyph: root.glyph
        size: root.size
        // Quiet at rest, brighter under the pointer so the wait reads as something happening. subtleText
        // keeps 3:1 on a card in both themes; faded mutedText did not.
        color: hover.hovered ? Colors.text : root.ink
        Behavior on color { ColorAnimation { duration: Animations.hover; easing.type: Animations.easing } }
    }

    // A HoverHandler, not a MouseArea: a MouseArea with `hoverEnabled` swallows the hover beneath it.
    HoverHandler {
        id: hover
        cursorShape: Qt.WhatsThisCursor
        onHoveredChanged: hovered ? tip.arm() : tip.release()
    }

    onVisibleChanged: if (!visible) tip.release()
    onTextChanged: if (!text.length) tip.release()
}
