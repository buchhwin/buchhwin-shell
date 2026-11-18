import Quickshell
import QtQuick
import qs.theme
import qs.services
import "Harness.js" as T
import "../../shell/widgets"

// The level widgets (volume and brightness sliders): the registry hands the
// target over in `options`, the capsule lies like every slider (round 20)
// and stands only when asked, a large one is longer, and the value is a share.
ShellRoot {
    id: root
    property int waits: 0

    FloatingWindow {
        implicitWidth: 600
        implicitHeight: 400
        visible: true
        Row {
            LevelWidget { id: volume; instance: ({ options: WidgetRegistry.types.volumeLevel.options }) }
            LevelWidget { id: brightness; instance: ({ options: WidgetRegistry.types.brightnessLevel.options }); sizeClass: "large" }
            LevelWidget { id: lying; instance: ({ options: { target: "volume", vertical: false } }); availableWidth: 90 }
            LevelWidget { id: unknown; instance: ({ options: { target: "nonsense" } }) }
            LevelWidget { id: standing; instance: ({ options: { target: "volume", vertical: true } }) }
            LevelWidget { id: onNotch; instance: ({ options: { target: "brightness" } }); onDark: true }
        }
    }

    Timer {
        interval: 50
        running: true
        onTriggered: {
            T.eq([volume.target, brightness.target, unknown.target], ["volume", "brightness", "volume"],
                 "the target from the registry's options; anything else is the volume")
            T.eq([WidgetRegistry.types.volumeLevel.file, WidgetRegistry.types.brightnessLevel.file], ["LevelWidget.qml", "LevelWidget.qml"],
                 "one file for both")
            T.ok(!volume.standing && volume.implicitWidth > volume.implicitHeight, "a capsule lying, as every slider")
            T.eq(volume.implicitHeight, Metrics.sliderTrack, "as thick as the sliders")
            T.ok(brightness.implicitWidth > volume.implicitWidth, "a large one is longer")
            T.ok(standing.standing && standing.implicitHeight > standing.implicitWidth, "standing only where asked")
            T.ok(!lying.standing && lying.implicitWidth > lying.implicitHeight && lying.implicitWidth <= 90,
                 "lying down when asked, inside the room it is given")
            // The sandbox reads the machine's backlight (sysfs is not
            // sandboxed), so only the range is the test's.
            T.ok([volume.shown, brightness.shown].every(value => value >= 0 && value <= 1), "a level is a share, 0 to 1")
            T.eq(brightness.hasData, BrightnessService.available, "something to set only with a backlight")
            T.eq(volume.Accessible.name, "Volume", "it says what it sets")
            // Round 22: a level in the accent, as every other level.
            T.ok(Qt.colorEqual(onNotch.fillColor, Colors.notchAccent), "on the notch the accent made for black")
            T.ok(volume.muted ? Qt.colorEqual(volume.fillColor, volume.mutedTextColor) : Qt.colorEqual(volume.fillColor, Colors.accentFill),
                 "on a panel the accent's fill (muted: the muted ink)")
            T.finish("LevelWidgetTest")
        }
    }
}
