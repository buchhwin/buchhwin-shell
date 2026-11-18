import Quickshell
import QtQuick
import qs.theme
import qs.services
import "Harness.js" as T
import "../../shell/widgets"

// The level widgets (volume and brightness sliders): the registry hands the
// target over in `options`, the capsule stands by default and lies down when
// asked, a large one is longer, and the value is a share from below.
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
            T.ok(volume.standing && volume.implicitHeight > volume.implicitWidth, "a capsule standing up")
            T.ok(brightness.implicitHeight > volume.implicitHeight, "a large one is longer")
            T.ok(!lying.standing && lying.implicitWidth > lying.implicitHeight && lying.implicitWidth <= 90,
                 "lying down when asked, inside the room it is given")
            // The sandbox reads the machine's backlight (sysfs is not
            // sandboxed), so only the range is the test's.
            T.ok([volume.shown, brightness.shown].every(value => value >= 0 && value <= 1), "a level is a share, 0 to 1")
            T.eq(brightness.hasData, BrightnessService.available, "something to set only with a backlight")
            T.eq(volume.Accessible.name, "Volume", "it says what it sets")
            T.finish("LevelWidgetTest")
        }
    }
}
