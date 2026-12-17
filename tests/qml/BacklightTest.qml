import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/brightness/BacklightLogic.js" as B

// Which /sys/class/backlight entry is the backlight (BacklightLogic).
ShellRoot {
    Component.onCompleted: {
        T.eq(B.backlightDevice("raw intel_backlight\nfirmware acpi_video0\n"), "acpi_video0", "firmware before raw")
        T.eq(B.backlightDevice("raw nvidia_0\nplatform nvidia_wmi_ec_backlight"), "nvidia_wmi_ec_backlight", "platform before raw")
        T.eq(B.backlightDevice("raw amdgpu_bl1"), "amdgpu_bl1", "the one there is")
        T.eq(B.backlightDevice("raw b_bl\nraw a_bl"), "a_bl", "by name among equals")
        T.eq([B.backlightDevice(""), B.backlightDevice("raw"), B.backlightDevice("raw ../x")], ["", "", ""], "none, and nothing odd")
        T.finish("BacklightTest")
    }
}
