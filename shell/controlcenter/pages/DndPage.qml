import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components

ColumnLayout {
    spacing: Metrics.pageGap

    CardSection {
        Layout.fillWidth: true
        padding: Metrics.spaceXs
        spacing: Metrics.spaceXxs

        Repeater {
            model: [
                { mode: "off", label: "Off", icon: "󰂚" },
                { mode: "1h", label: "For 1 hour", icon: Icons.busy },
                { mode: "tomorrow", label: "Until tomorrow morning", icon: Icons.untilMorning },
                { mode: "manual", label: "Until I turn it off", icon: "󰂛" }
            ]
            ListRow {
                focusOnTab: false
                required property var modelData
                Layout.fillWidth: true
                level: 1
                icon: modelData.icon
                selected: (modelData.mode === "off" && !NotificationService.dndActive)
                    || (NotificationService.dndActive && NotificationService.dndMode === modelData.mode)
                // A Do Not Disturb that Focus turned on ends with Focus, not
                // when the user turns it off: the selected row
                // says so in its title, rather than "Until I turn it off"
                // over a line that said otherwise. A click makes it the
                // user's own, which that title then names.
                readonly property bool owned: selected && modelData.mode === "manual" && NotificationService.dndBy.length > 0
                title: owned ? NotificationService.dndLabel : modelData.label
                subtitle: selected && NotificationService.dndActive && !owned ? NotificationService.dndLabel : ""
                onClicked: NotificationService.setDnd(modelData.mode)
            }
        }
    }

    CardSection {
        Layout.fillWidth: true

        // One name and a chip per occasion, as Settings > Notifications: three
        // switches said "Mute automatically" three times. A game is a game's
        // window in front (Steam, gamescope).
        ShellText {
            Layout.fillWidth: true
            text: "Mute automatically"
        }
        Flow {
            Layout.fillWidth: true
            spacing: Metrics.spaceSm
            Repeater {
                model: [{ key: "notifications.suppressFullscreen", label: "Fullscreen" },
                        { key: "notifications.suppressGames", label: "Games" },
                        { key: "notifications.suppressSharing", label: "Screen sharing" }]
                ChipButton {
                    compact: true
                    toggle: true
                    required property var modelData
                    title: modelData.label
                    active: SettingsService.value(modelData.key) === true
                    onClicked: SettingsService.set(modelData.key, !active)
                }
            }
        }
        // Why, when it is (NotificationService.quietReason).
        ShellText {
            Layout.fillWidth: true
            visible: NotificationService.autoSuppressed
            text: NotificationService.quietReason === "sharing" ? "Muted while the screen is shared"
                : NotificationService.quietReason === "game" ? "Muted while a game is in front"
                : "Automatically muted right now"
            role: "small"
            color: Colors.warning
        }
    }
}
