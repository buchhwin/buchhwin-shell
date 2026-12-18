import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import qs.shell.controlcenter.pages

// Volume pill/widget: output and input with their levels and devices, and per-app volume.
PopupPanel {
    id: root
    panelId: "volumePopup"
    heading: "Audio"
    detail: AudioService.label(AudioService.sink)
    glyph: AudioService.volumeIcon(AudioService.volume, AudioService.muted)
    glyphActive: !AudioService.muted && AudioService.sink !== null
    footerText: "Audio settings"
    onFooterClicked: PanelService.open("settings", { page: "audio" })

    // Wide like the Wi-Fi popup: output and input side by side, the applications under
    // them - the control center's audio page without its device info.
    cardWidth: Metrics.popupWideWidth
    body: AudioPage { showInfo: false }
}
