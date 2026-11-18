import QtQuick
import qs.shell.widgets
import qs.theme
import qs.services
WidgetBase {
    id: root
    icon: NotificationService.dndActive ? "󰂛" : NotificationService.unread > 0 ? "󰂞" : "󰂚"
    iconColor: NotificationService.unread > 0 && !NotificationService.dndActive ? root.accentInk : root.glyphInk
    label: NotificationService.unread > 0 ? String(NotificationService.unread) : ""
    // A count, so the look's digits, as every number in a bar (round 22).
    digitLabel: true
    name: "Notifications"
    detail: NotificationService.dndActive ? NotificationService.dndLabel
        : NotificationService.unread > 0 ? "unread" : "nothing new"
}
