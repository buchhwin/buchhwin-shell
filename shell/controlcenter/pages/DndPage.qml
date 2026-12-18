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
                { mode: "manual", label: "Until turned off", icon: "󰂛" }
            ]
            ListRow {
                focusOnTab: false
                required property var modelData
                Layout.fillWidth: true
                level: 1
                icon: modelData.icon
                selected: (modelData.mode === "off" && !NotificationService.dndActive)
                    || (NotificationService.dndActive && NotificationService.dndMode === modelData.mode)
                title: modelData.label
                // Only the hour's end ("Until 14:00"), as Stay awake's list beside it: the
                // other rows' titles say it all.
                subtitle: selected && NotificationService.dndActive && NotificationService.dndTimed
                    ? NotificationService.dndLabel : ""
                onClicked: NotificationService.setDnd(modelData.mode)
            }
        }
    }

    CardSection {
        Layout.fillWidth: true

        // As Settings > Notifications.
        RowLayout {
            Layout.fillWidth: true
            ShellText {
                Layout.fillWidth: true
                text: "Mute in fullscreen"
            }
            ShellToggle {
                focusOnTab: false
                accessibleName: "Mute in fullscreen"
                checked: SettingsService.value("notifications.suppressFullscreen") === true
                onToggled: value => SettingsService.set("notifications.suppressFullscreen", value)
            }
        }
        // Why, when it is (NotificationService.quietReason).
        ShellText {
            Layout.fillWidth: true
            visible: NotificationService.autoSuppressed
            text: "Automatically muted right now"
            role: "small"
            color: Colors.warning
        }
    }
}
