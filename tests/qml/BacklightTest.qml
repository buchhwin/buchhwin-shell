import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/brightness/BacklightLogic.js" as B

// Which /sys/class/backlight entry is the backlight, and what is written to it (BacklightLogic).
ShellRoot {
    Component.onCompleted: {
        T.eq(B.backlightDevice("raw intel_backlight\nfirmware acpi_video0\n"), "acpi_video0", "firmware before raw")
        T.eq(B.backlightDevice("raw nvidia_0\nplatform nvidia_wmi_ec_backlight"), "nvidia_wmi_ec_backlight", "platform before raw")
        T.eq(B.backlightDevice("raw amdgpu_bl1"), "amdgpu_bl1", "the one there is")
        T.eq(B.backlightDevice("raw b_bl\nraw a_bl"), "a_bl", "by name among equals")
        T.eq([B.backlightDevice(""), B.backlightDevice("raw"), B.backlightDevice("raw ../x")], ["", "", ""], "none, and nothing odd")

        // The slider's level written as the raw value it shows, so the next read does not move it.
        T.eq(B.rawFor(0.124, 96000), 11904, "the raw value, not a rounded percentage (11520)")
        T.eq(B.rawFor(1, 255), 255, "all of it")
        T.eq([B.rawFor(0, 96000), B.rawFor(-1, 96000)], [1, 1], "never black")
        T.eq([B.rawFor(0.5, 0), B.rawFor(NaN, 100)], [0, 1], "no maximum, no value")

        // The keys' presses added up into one call.
        T.eq(B.stepCommand("intel_backlight", 1), ["brightnessctl", "-q", "-d", "intel_backlight", "-e4", "-n2", "set", "5%+"], "one press up")
        T.eq(B.stepCommand("intel_backlight", -3), ["brightnessctl", "-q", "-d", "intel_backlight", "-e4", "-n2", "set", "15%-"], "three down as one")
        T.eq(B.stepCommand("", 2), ["brightnessctl", "-q", "-e4", "-n2", "set", "10%+"], "no device known: brightnessctl's own")
        T.eq(B.stepCommand("intel_backlight", 0), null, "up and down cancelled: no call")

        // A held key: the presses while one call runs are kept and sent as one when it ends.
        let state = B.queueStep(0, 1, false)
        T.eq(state, { held: 0, send: 1 }, "the first press runs at once")
        state = B.queueStep(state.held, 1, true)
        state = B.queueStep(state.held, 1, true)
        T.eq(state, { held: 2, send: 0 }, "two more while it runs are held")
        T.eq(B.queueStep(state.held, 0, false), { held: 0, send: 2 }, "and sent as one when it ends")
        state = B.queueStep(0, 1, true)
        state = B.queueStep(state.held, -1, true)
        T.eq(B.queueStep(state.held, 0, false), { held: 0, send: 0 }, "up and down while it runs cancel: nothing more to run")
        T.eq(B.queueStep(undefined, 0, false), { held: 0, send: 0 }, "nothing held, nothing pressed")

        // The level on the keys' -e4 curve: each 5 % key step is 5 points of it.
        T.eq([B.levelOf(96000, 96000), B.levelOf(0, 96000), B.levelOf(5, 0)], [1, 0, 0], "full, off, no maximum")
        T.near(B.levelOf(Math.round(96000 * Math.pow(0.95, 4)), 96000), 0.95, "one key down from full reads 95 %, not 81 %", 0.001)
        T.near(B.levelOf(6000, 96000), 0.5, "a sixteenth of the raw value is half", 0.001)
        T.eq(B.rawForLevel(0.5, 96000), 6000, "half on the slider is that raw value back")
        T.eq([B.rawForLevel(1, 255), B.rawForLevel(0, 96000)], [255, 1], "all of it, and never black")
        T.finish("BacklightTest")
    }
}
