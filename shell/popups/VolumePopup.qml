import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import qs.shell.controlcenter.pages

// Volume pill/widget: the output's and the microphone's levels and one per playing app;
// the devices are chosen in Settings.
PopupPanel {
    id: root
    panelId: "volumePopup"
    heading: "Audio"
    // The output by its name, without a profile that names no device ("Analog Stereo").
    detail: AudioService.deviceName(AudioService.sink)
    glyph: AudioService.volumeIcon(AudioService.volume, AudioService.muted)
    glyphActive: !AudioService.muted && AudioService.sink !== null
    footerText: "Audio settings"
    onFooterClicked: PanelService.open("settings", { page: "audio" })
    body: AudioPage {}
}
