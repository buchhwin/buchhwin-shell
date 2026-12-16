import QtQuick
import qs.theme
import qs.services
import qs.shell.components
import "../components/WheelLogic.js" as Wheel

// A level you can set, as a standing capsule: the volume or the brightness
// (`options.target`), filled from below with the glyph at its foot and the
// value in the look's digits at its head. Drag or click it, scroll over it,
// or use the arrow keys. Lying down where the cell is wider than tall
// (`options.vertical: false`). It reads the services the volume and the
// brightness OSD use - no timer of its own.
Item {
    id: root
    property var instance: null
    property real scaleFactor: 1
    property string sizeClass: "small"
    property bool hovered: false
    property string alignment: "right"
    property bool inGroup: false
    property bool vertical: true
    property color textColor: Colors.text
    property color mutedTextColor: Colors.mutedText
    property real availableWidth: -1
    // The cell's height where the surface says it (the notch overview): a
    // standing capsule fills it rather than overflowing a short one.
    property real availableHeight: -1
    // The groove: the theme's on a panel, the notch hands its own over.
    property color trackColor: Colors.track
    // Black in both themes (the notch says so): the level takes the accent
    // made for black, as WidgetBase.levelFill does.
    property bool onDark: false
    // A level in the accent, as every other level - the sliders, the OSD,
    // the volume meter, the battery bar (round 22: this one filled with the
    // text ink, a white capsule beside blue sliders in the Default look).
    // Under the Ink swatch the accent is that ink anyway.
    readonly property color fillColor: muted ? mutedTextColor : onDark ? Colors.notchAccent : Colors.accentFill

    readonly property var options: instance && instance.options ? instance.options : ({})
    readonly property string target: options.target === "brightness" ? "brightness" : "volume"
    // Lying, as every other slider (round 20); standing only where asked.
    readonly property bool standing: options.vertical === true
    readonly property bool hasData: target === "volume" ? AudioService.sink !== null : BrightnessService.available
    readonly property real level: target === "volume" ? AudioService.volume : BrightnessService.value
    readonly property bool muted: target === "volume" && AudioService.muted
    readonly property string glyph: target === "volume" ? AudioService.volumeIcon(AudioService.volume, AudioService.muted) : "󰃟"
    property real dragged: -1
    readonly property real shown: Math.max(0, Math.min(1, dragged >= 0 ? dragged : level))
    // Whether the fill has reached the figure's middle, by the geometry, as
    // the glyph at the foot is inked: a fixed 85% put the figure in the
    // text ink on the fill from about 79% (standing) or 82% (lying) - white
    // on white under the Ink accent - and in the fill's ink on the track past it.
    readonly property bool figureCovered: standing
        ? Math.max(track.width, track.height * shown) >= track.height - figure.y - figure.height / 2
        : Math.max(track.height, track.width * shown) >= figure.x + figure.width / 2

    function apply(value) {
        const next = Math.max(0, Math.min(1, value))
        if (target === "volume") AudioService.setVolume(AudioService.sink, next)
        else BrightnessService.set(next)
    }

    readonly property real length: (sizeClass === "large" ? Metrics.levelLengthLarge : Metrics.levelLength) * scaleFactor
    // Standing it is the thick capsule; lying, the sliders' 24 px.
    readonly property real thickness: (standing ? Metrics.levelThickness : Metrics.sliderTrack) * scaleFactor
    // Lying in a cell the surface sizes (the notch overview's field), it
    // fills the cell's width: stopped at its own length it was a capsule
    // inside the field's capsule, 56 px short of it at both ends (round 24).
    implicitWidth: standing ? thickness : (availableWidth > 0 ? availableWidth : length * 1.6)
    implicitHeight: standing ? (availableHeight > 0 ? Math.min(length, availableHeight) : length) : thickness

    activeFocusOnTab: true
    Accessible.role: Accessible.Slider
    Accessible.name: target === "volume" ? "Volume" : "Brightness"
    Accessible.description: Math.round(shown * 100) + "%"
    Keys.onUpPressed: apply(level + 0.01)
    Keys.onRightPressed: apply(level + 0.01)
    Keys.onDownPressed: apply(level - 0.01)
    Keys.onLeftPressed: apply(level - 0.01)

    Rectangle {
        id: track
        anchors.fill: parent
        // Flattened with the shell's corners, as every control (round 22).
        radius: Metrics.pillRadius(Math.min(width, height))
        color: root.trackColor
        clip: true
        Rectangle {
            readonly property real reach: root.standing ? track.height : track.width
            // The fill keeps the capsule's round end even near empty.
            width: root.standing ? track.width : Math.max(track.height, reach * root.shown)
            height: root.standing ? Math.max(track.width, reach * root.shown) : track.height
            x: 0
            y: root.standing ? track.height - height : 0
            radius: track.radius
            color: root.fillColor
            Behavior on height { enabled: Animations.motionEnabled && root.dragged < 0; SpringMotion { kind: "fast" } }
            Behavior on width { enabled: Animations.motionEnabled && root.dragged < 0; SpringMotion { kind: "fast" } }
        }
        // The glyph at the foot, inked against whatever is under it: the fill
        // reaches it from the first percent on.
        ShellIcon {
            x: root.standing ? (track.width - width) / 2 : Metrics.spaceSm
            y: root.standing ? track.height - height - Metrics.spaceSm : (track.height - height) / 2
            glyph: root.glyph
            size: (root.standing ? Metrics.iconSm : Metrics.iconXs) * root.scaleFactor
            color: Colors.textOn(root.fillColor)
        }
        DigitText {
            id: figure
            visible: root.sizeClass !== "small" || !root.standing
            x: root.standing ? (track.width - width) / 2 : track.width - width - Metrics.spaceSm
            y: root.standing ? Metrics.spaceSm : (track.height - height) / 2
            text: Math.round(root.shown * 100) + "%"
            pixelSize: Typography.captionSize * root.scaleFactor
            // Words on the fill once it reaches them: the label ink (4.5:1).
            color: root.figureCovered ? Colors.labelOn(root.fillColor) : root.textColor
            // Bold dots, as every label-sized number (WidgetBase, round 22).
            bold: true
        }
    }
    FocusRing { active: root.activeFocus; controlRadius: track.radius }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        function at(event) {
            return root.standing ? 1 - event.y / Math.max(1, height) : event.x / Math.max(1, width)
        }
        onPressed: event => { root.dragged = Math.max(0, Math.min(1, at(event))); root.apply(root.dragged) }
        onPositionChanged: event => { if (pressed) { root.dragged = Math.max(0, Math.min(1, at(event))); root.apply(root.dragged) } }
        onReleased: root.dragged = -1
        onCanceled: root.dragged = -1
        // A step is a distance, as on the volume widget (WheelLogic.step).
        property var carry: null
        onWheel: event => {
            carry = Wheel.step(carry, event.phase, event.angleDelta.y, event.pixelDelta.y)
            // A hundredth per notch, as every slider since round 20.
            if (carry.steps !== 0) root.apply(root.level + carry.steps * 0.01)
        }
    }
}
