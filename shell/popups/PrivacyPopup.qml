import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

// Privacy pill/widget: screen sharing and the apps recording from the
// microphone, with a microphone switch.
PopupPanel {
    id: root
    panelId: "privacyPopup"
    heading: "Privacy"
    detail: HyprlandService.screencastActive && AudioService.micInUse ? "Screen and microphone in use"
        : HyprlandService.screencastActive ? "Screen is shared"
        : AudioService.micInUse ? "Microphone in use" : "Nothing is recording"
    glyph: HyprlandService.screencastActive ? "󰹑" : "󰍬"
    glyphActive: HyprlandService.screencastActive || AudioService.micInUse
    footerText: "Audio settings"
    onFooterClicked: PanelService.open("settings", { page: "audio" })

    body: ColumnLayout {
        spacing: Metrics.pageGap

        // Both cards alike: a row per state at a card row's geometry (ListRow level 1), so
        // the glyphs and the texts of "nothing" and of what records stand in one column.
        CardSection {
            Layout.fillWidth: true
            title: "Screen"
            padding: Metrics.spaceSm
            spacing: Metrics.spaceXxs
            // States, not buttons: nothing happens on a click.
            ListRow {
                focusOnTab: false
                Layout.fillWidth: true
                visible: !HyprlandService.screencastActive
                interactive: false
                level: 1
                icon: "󰹑"
                title: "No app is sharing the screen"
            }
            ListRow {
                focusOnTab: false
                Layout.fillWidth: true
                visible: HyprlandService.screencastActive
                interactive: false
                level: 1
                icon: "󰹑"
                title: "Screen is being shared"
                subtitle: "An app records or shares a screen or window"
                active: true
            }
        }

        CardSection {
            Layout.fillWidth: true
            title: "Microphone"
            padding: Metrics.spaceSm
            spacing: Metrics.spaceXxs

            ListRow {
                focusOnTab: false
                Layout.fillWidth: true
                visible: AudioService.captureStreams.length === 0
                interactive: false
                level: 1
                icon: "󰍭"
                title: "No app is using the microphone"
            }
            Repeater {
                // Kept rows: PipeWire's nodes keep their identity, the list
                // of them is new whenever any node comes or goes.
                model: ScriptModel { values: AudioService.captureStreams }
                ListRow {
                    focusOnTab: false
                    required property var modelData
                    Layout.fillWidth: true
                    interactive: false
                    level: 1
                    readonly property string iconName: AudioService.streamIcon(modelData)
                    iconSource: iconName.length ? Quickshell.iconPath(iconName, true) : ""
                    icon: "󰍬"
                    title: AudioService.streamName(modelData)
                    subtitle: AudioService.micMuted ? "Recording (microphone muted)" : "Recording"
                    active: !AudioService.micMuted
                }
            }

            ListRow {
                Layout.fillWidth: true
                level: 1
                icon: AudioService.micMuted ? "󰍭" : "󰍬"
                // The card says "Microphone"; the switch names which one.
                title: AudioService.source !== null ? AudioService.deviceName(AudioService.source) : "Microphone"
                subtitle: AudioService.source === null ? "No input device" : AudioService.micMuted ? "Muted for all apps" : "On"
                onClicked: AudioService.toggleMute(AudioService.source)
                ShellToggle {
                    checked: !AudioService.micMuted
                    enabledState: AudioService.source !== null
                    onToggled: AudioService.toggleMute(AudioService.source)
                }
            }
        }
    }
}
