import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import qs.theme
import qs.services
import qs.shell.components
import "../../services/appearance/ContrastLogic.js" as Contrast

// What the notch shows while it *is* the display: a glyph on the left and,
// depending on the kind, a level track or two lines of text on the right.
//
// It is deliberately one row the height of the notch rather than a card: the
// notch is a strip, and a display that made it as tall as the overview would
// be the overview with different content in it - which is the thing this was
// meant to replace, not to imitate.
Item {
    id: display
    required property var content
    // What is drawn: the content, except while one track takes the place of
    // another on show - then the words and the cover fade out, change and
    // fade in again, the notch staying open (round 24; it used to close and
    // wait). Anything else changes at once.
    // Not bound to `content`: the handler below has to see the one before.
    property var shown: ({})
    Component.onCompleted: shown = content
    onContentChanged: {
        const before = shown
        if (Animations.motionEnabled && before && content && before.kind === "media" && content.kind === "media"
                && before.title !== content.title) {
            swap.restart()
            return
        }
        swap.stop()
        row.opacity = 1
        shown = content
    }
    SequentialAnimation {
        id: swap
        NumberAnimation { target: row; property: "opacity"; to: 0; duration: Animations.notchTrackSwap / 2; easing.type: Animations.easing }
        ScriptAction { script: display.shown = display.content }
        NumberAnimation { target: row; property: "opacity"; to: 1; duration: Animations.notchTrackSwap / 2; easing.type: Animations.easing }
    }
    // A notification opened up by a click: the body wraps instead of eliding.
    property bool open: false
    readonly property string kind: shown && shown.kind ? shown.kind : ""
    // A critical title in the warning ink lifted to small text's 4.5:1 on the
    // notch's black: Nothing's red reaches only 4:1, which a glyph may have.
    readonly property color criticalTitleInk: Contrast.readable(String(Colors.warningOnDark), String(Colors.notch))
    readonly property bool levelled: kind === "osd" && shown.level !== undefined
    // A plain level as a ring beside its figure; a stepped one keeps its
    // boxes, which say how many steps there are.
    readonly property bool ringed: levelled && !shown.segments && NotchService.osdRing
    readonly property real fraction: Math.max(0, Math.min(1, shown && shown.level ? shown.level : 0))

    // A level's value with no title is a reading ("40%"), drawn in the look's
    // digits: under dots the notch went from a dot clock to an Inter figure
    // on every volume key (round 22). Only a level's: a message ("All
    // microphones muted", a mode's name) comes without one and stays the words below,
    // with their width cap and elide (round 23: it was a dot-font sentence
    // that widened the notch by the whole name). A level's words ("Muted", the
    // keyboard light's "Low") are the font too - DigitText decides that.
    readonly property bool figure: levelled && !(shown.title !== undefined && String(shown.title).length > 0)
        && shown.value !== undefined && String(shown.value).length > 0

    readonly property bool opened: open && kind === "notification"
    // A notification is two lines even when it is not opened: on a small
    // notch (28 px) the title touched the top edge and the line under
    // it the bottom radius, so it is as tall as the two need (round 23).
    implicitHeight: opened ? Math.max(NotchService.bodyHeight, row.implicitHeight + Metrics.spaceMd * 2)
        : kind === "notification" ? Math.max(NotchService.bodyHeight, row.implicitHeight + Metrics.spaceXs * 2)
        : NotchService.bodyHeight
    implicitWidth: row.implicitWidth + NotchService.bodyPadding * 2

    RowLayout {
        id: row
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: display.opened ? undefined : parent.verticalCenter
        y: display.opened ? Metrics.spaceMd : 0
        spacing: Metrics.spaceSm

        ShellIcon {
            glyph: display.shown && display.shown.icon ? display.shown.icon : ""
            visible: glyph.length > 0
            size: Metrics.iconSm
            // A critical notification in the warning ink, as its card's border
            // is; the notch is black in either theme (warningOnDark).
            color: display.shown && display.shown.critical ? Colors.warningOnDark : Colors.notchText
        }

        // An app icon, for a notification that brought one.
        Image {
            Layout.preferredWidth: Metrics.iconSm
            Layout.preferredHeight: Metrics.iconSm
            visible: source.toString().length > 0
            source: display.shown && display.shown.iconSource ? display.shown.iconSource : ""
            sourceSize.width: Metrics.iconSm * 2
            sourceSize.height: Metrics.iconSm * 2
            fillMode: Image.PreserveAspectFit
            asynchronous: true
        }

        // A level, for the on-screen displays. The stepped keyboard light gets
        // its boxes here too, because a stepped light on a plain track is the
        // lie that was already fixed once.
        Item {
            Layout.preferredWidth: Metrics.notchLevelWidth
            Layout.preferredHeight: Metrics.sliderTrackCompact
            Layout.alignment: Qt.AlignVCenter
            visible: display.levelled && !display.ringed

            Rectangle {
                anchors.fill: parent
                visible: !display.shown.segments
                // Flattened with the shell's corners, as every control (round 22).
                radius: Metrics.pillRadius(height)
                color: Colors.notchTrack
                // The sliders' capsule: a round start down to the lowest level.
                Rectangle {
                    readonly property real share: Math.max(0, Math.min(1, display.shown.level || 0))
                    width: share > 0 ? Math.max(parent.height, parent.width * share) : 0
                    height: parent.height
                    radius: parent.radius
                    color: display.shown.muted ? Colors.notchMutedText : Colors.notchAccent
                }
            }

            Row {
                anchors.fill: parent
                visible: display.shown.segments > 0
                spacing: Metrics.spaceXxs
                Repeater {
                    model: display.shown.segments || 0
                    Rectangle {
                        required property int index
                        width: Math.max(1, (parent.width - Metrics.spaceXxs * (display.shown.segments - 1))
                                           / Math.max(1, display.shown.segments))
                        height: parent.height
                        radius: Metrics.pillRadius(height)
                        color: index < Math.round((display.shown.level || 0) * display.shown.segments)
                            ? Colors.notchAccent : Colors.notchTrack
                    }
                }
            }
        }

        // The words: a value for an OSD, a title and a line under it for a
        // notification or a track.
        ColumnLayout {
            spacing: 0
            visible: (display.shown && display.shown.title !== undefined && String(display.shown.title).length > 0)
                || (display.shown && display.shown.value !== undefined && String(display.shown.value).length > 0)

            DigitText {
                visible: display.figure
                Layout.maximumWidth: display.opened ? Metrics.notchDisplayOpenTextWidth : Metrics.notchDisplayTextWidth
                elide: Text.ElideRight
                text: display.figure ? String(display.shown.value) : ""
                pixelSize: Typography.smallSize
                // The figure beside a ring is the reading, so it is set firmly;
                // dots on the notch are bold, as its clock's.
                weight: display.ringed ? Typography.semibold : Typography.regular
                bold: true
                color: Colors.notchText
            }
            ShellText {
                visible: !display.figure
                Layout.maximumWidth: display.opened ? Metrics.notchDisplayOpenTextWidth : Metrics.notchDisplayTextWidth
                text: display.shown && display.shown.title !== undefined && String(display.shown.title).length
                    ? display.shown.title : (display.shown ? display.shown.value || "" : "")
                role: "small"
                // The figure beside a ring is the reading, so it is set firmly.
                font.weight: display.ringed ? Typography.semibold : Typography.regular
                color: display.shown && display.shown.critical ? display.criticalTitleInk : Colors.notchText
                elide: Text.ElideRight
            }
            ShellText {
                Layout.maximumWidth: display.opened ? Metrics.notchDisplayOpenTextWidth : Metrics.notchDisplayTextWidth
                visible: text.length > 0
                text: display.shown && display.shown.subtitle ? display.shown.subtitle : ""
                role: "caption"
                color: Colors.notchMutedText
                wrapMode: display.opened ? Text.Wrap : Text.NoWrap
                maximumLineCount: display.opened ? Metrics.notchDisplayOpenLines : 1
                elide: Text.ElideRight
            }
        }

        // The level as a ring, filling clockwise from the top.
        Shape {
            id: ring
            Layout.preferredWidth: Metrics.notchRingSize
            Layout.preferredHeight: Metrics.notchRingSize
            Layout.alignment: Qt.AlignVCenter
            visible: display.ringed
            preferredRendererType: Shape.CurveRenderer
            readonly property real r: (Metrics.notchRingSize - Metrics.notchRingStroke) / 2
            ShapePath {
                fillColor: "transparent"
                strokeColor: Colors.notchTrack
                strokeWidth: Metrics.notchRingStroke
                PathAngleArc {
                    centerX: Metrics.notchRingSize / 2; centerY: Metrics.notchRingSize / 2
                    radiusX: ring.r; radiusY: ring.r
                    startAngle: 0; sweepAngle: 360
                }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: display.shown && display.shown.muted ? Colors.notchMutedText : Colors.notchAccent
                strokeWidth: Metrics.notchRingStroke
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: Metrics.notchRingSize / 2; centerY: Metrics.notchRingSize / 2
                    radiusX: ring.r; radiusY: ring.r
                    startAngle: -90; sweepAngle: 360 * display.fraction
                }
            }
        }
    }
}
