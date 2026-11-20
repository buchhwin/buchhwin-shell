import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services

// CPU, memory and disk one under the other: a glyph, a name, the figures and a
// bar. Two surfaces draw this - the system popup behind the bar's pill and the
// dashboard's "System" card - and for a while they drew it twice, from two
// forty-line copies that had already drifted apart: one said how much of the
// disk was used, the other how much was free. Two readouts of one number that
// disagree are worse than one that is merely terse.
//
// What actually differs between the two is here as properties; everything else
// is the same block.
ColumnLayout {
    id: root
    // How many of the three there is room for. A popup opens at the size it
    // needs and always shows all three; a dashboard cell is given its height
    // and works the count out from it.
    property int maxRows: 3
    // The figures beside each name are the first thing a narrow cell gives up:
    // the percentage is the point and "12.4 GB of 31.1 GB" is the footnote.
    property bool showDetail: true

    spacing: Metrics.spaceMd

    readonly property var stats: [
        { glyph: "󰻠", label: "CPU", usage: SystemStatsService.cpu, detail: "" },
        { glyph: "󰍛", label: "Memory", usage: SystemStatsService.ram,
          detail: SystemStatsService.memory
              ? SystemStatsService.formatBytes(SystemStatsService.memory.used * 1024)
                + " of " + SystemStatsService.formatBytes(SystemStatsService.memory.total * 1024) : "" },
        // "used of total", the same sentence as the line above it, so the two
        // rows can be read without noticing that one of them turned around.
        { glyph: "󰋊", label: "Disk", usage: SystemStatsService.diskUsage,
          detail: SystemStatsService.disk
              ? SystemStatsService.formatBytes(SystemStatsService.disk.used)
                + " of " + SystemStatsService.formatBytes(SystemStatsService.disk.total) : "" }
    ]

    // Three rows that stay, each reading its entry: `stats` is a new array of
    // new objects on every sample, and as the model it rebuilt all three rows
    // every two seconds - and a bar that is built anew starts at its new
    // width, so the glide below never ran.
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
                // Without the detail line there is nothing to push the
                // percentage to the right edge, so this does it instead.
                Item { Layout.fillWidth: !root.showDetail }
                ShellText {
                    text: SystemStatsService.percent(stat.entry.usage)
                    font.features: { "tnum": 1 }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: Metrics.meterHeight
                // Flattened with the shell's corners, as the sliders beside
                // it (round 23).
                radius: Metrics.pillRadius(height)
                color: Colors.track
                Rectangle {
                    width: parent.width * Math.max(0, Math.min(1, stat.entry.usage))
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
