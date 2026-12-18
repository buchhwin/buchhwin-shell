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
        T.finish("BacklightTest")
    }
}
