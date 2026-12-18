import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services

// CPU, memory and disk rows, shared by the system popup and the dashboard's card so the two
// readouts of one number cannot disagree.
ColumnLayout {
    id: root
    // A popup always shows all three; a dashboard cell works the count out from its height.
    property int maxRows: 3
    // The first thing a narrow cell gives up: the percentage is the point.
    property bool showDetail: true

    spacing: Metrics.spaceMd

    readonly property var stats: [
        { glyph: "󰻠", label: "CPU", usage: SystemStatsService.cpu, detail: "" },
        { glyph: "󰍛", label: "Memory", usage: SystemStatsService.ram,
          detail: SystemStatsService.memory
              ? SystemStatsService.formatBytes(SystemStatsService.memory.used * 1024)
                + " of " + SystemStatsService.formatBytes(SystemStatsService.memory.total * 1024) : "" },
        // "used of total", the same sentence as the rows above, so no row reads the other way round.
        { glyph: "󰋊", label: "Disk", usage: SystemStatsService.diskUsage,
          detail: SystemStatsService.disk
              ? SystemStatsService.formatBytes(SystemStatsService.disk.used)
                + " of " + SystemStatsService.formatBytes(SystemStatsService.disk.total) : "" }
    ]

    // Rows read their entry rather than using `stats` as the model: a new array every sample rebuilt
    // the rows, and a rebuilt bar starts at its new width, so it never glided.
    Repeater {
        model: root.stats.length
        ColumnLayout {
            id: stat
            required property int index
            readonly property var entry: root.stats[index]
            visible: index < root.maxRows
            Layout.fillWidth: true
            spacing: Metrics.spaceXs
            readonly property color barColor: entry.usage > 0.9 ? Colors.danger
                : entry.usage > 0.75 ? Colors.warning : Colors.accentFill

            RowLayout {
                Layout.fillWidth: true
                spacing: Metrics.spaceSm
                ShellIcon { glyph: stat.entry.glyph; size: Metrics.iconSm; color: Colors.mutedText }
                ShellText { text: stat.entry.label }
                ShellText {
                    Layout.fillWidth: true
                    visible: root.showDetail
                    text: stat.entry.detail
                    role: "small"; muted: true
                    elide: Text.ElideRight
                }
                // Without the detail line nothing else pushes the percentage to the right edge.
                Item { Layout.fillWidth: !root.showDetail }
                ShellText {
                    text: SystemStatsService.percent(stat.entry.usage)
                    font.features: { "tnum": 1 }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: Metrics.meterHeight
                // Flattened with the shell's corners, as the sliders beside it.
                radius: Metrics.pillRadius(height)
                color: Colors.track
                // The fill keeps its round start down to the lowest level, as LevelBar's.
                Rectangle {
                    readonly property real share: Math.max(0, Math.min(1, stat.entry.usage))
                    width: share > 0 ? Math.max(parent.height, parent.width * share) : 0
                    height: parent.height
                    radius: parent.radius
                    color: stat.barColor
                    Behavior on width {
                        NumberAnimation { duration: Animations.move(Animations.control); easing.type: Animations.easing }
                    }
                }
            }
        }
    }
}
