import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/system/SystemLogic.js" as Logic

// The open notch's system page (round 26). On the left a bar each for the
// processor (its temperature beside it), the graphics card (its own), the
// memory (used of all) and the disk (what is free); on the right the
// network's speed down and up, the fan, the load average and the three
// busiest processes. Signs and figures, no words; a reading this machine
// does not have (NaN, no file) leaves its row out rather than showing a
// dash. Everything is read only while this page shows: it is one of
// SystemStatsService's trackers - the meters, the sensors, the network and
// the processes - from its first frame to its last, and a notch that is
// closed or on another page reads nothing. The disk's temperature is not
// shown and not asked for (a drive command on every read, trackDisk).
// A bar fills in the notch's accent and turns the look's warning colour
// past three quarters and red past nine tenths, a temperature at 80 °C and
// 90 °C, as the system popup's do; the glyphs take the accent with
// notch.accentGlyphs "overview" or "all".
Item {
    id: root
    required property var notch
    readonly property var bodyTypes: ["system"]

    Component.onCompleted: {
        SystemStatsService.track()
        SystemStatsService.trackSensors()
        SystemStatsService.trackNetwork()
        SystemStatsService.trackProcesses()
    }
    Component.onDestruction: {
        SystemStatsService.untrack()
        SystemStatsService.untrackSensors()
        SystemStatsService.untrackNetwork()
        SystemStatsService.untrackProcesses()
    }

    readonly property color glyphInk: NotchService.pageGlyphsInAccent ? Colors.notchAccent : Colors.notchText
    function shareLevel(share) { return share > 0.9 ? "danger" : share > 0.75 ? "warning" : "" }
    function levelInk(level, otherwise) {
        return level === "danger" ? Colors.dangerOnDark : level === "warning" ? Colors.warningOnDark : otherwise
    }
    function temp(celsius) { return isFinite(celsius) ? SystemStatsService.formatTemp(celsius) : "" }
    function bytes(kib) { return SystemStatsService.formatBytes(kib * 1024) }
    // How many CPUs a process's figure is a share of (top's figure is of
    // one), from the meter's own read of /proc/stat, as the popup has it.
    readonly property int cpus: SystemStatsService.lastCpu ? SystemStatsService.lastCpu.cpus || 1 : 1

    readonly property var memory: SystemStatsService.memory
    readonly property var disk: SystemStatsService.disk
    readonly property var meters: {
        const rows = [{ glyph: "󰻠", name: "CPU", share: SystemStatsService.cpu, extra: temp(SystemStatsService.cpuTemp),
                        extraLevel: SystemStatsService.tempLevel(SystemStatsService.cpuTemp) }]
        if (isFinite(SystemStatsService.gpuBusy))
            rows.push({ glyph: "\u{f08ae}", name: "GPU", share: SystemStatsService.gpuBusy, extra: temp(SystemStatsService.gpuTemp),
                        extraLevel: SystemStatsService.tempLevel(SystemStatsService.gpuTemp) })
        rows.push({ glyph: "󰍛", name: "Memory", share: SystemStatsService.ram,
                    extra: memory ? bytes(memory.used).replace(/ .*/, "") + "/" + bytes(memory.total) : "", extraLevel: "" })
        if (disk)
            rows.push({ glyph: "\u{f02ca}", name: "Disk", share: SystemStatsService.diskUsage,
                        extra: SystemStatsService.formatBytes(disk.total - disk.used), extraLevel: "" })
        return rows
    }
    readonly property var net: SystemStatsService.netRates
    readonly property real fan: SystemStatsService.fanRpm
    readonly property var load: SystemStatsService.load
    readonly property int processCount: Math.min(3, SystemStatsService.processes.length)

    RowLayout {
        anchors.fill: parent
        anchors.margins: Metrics.notchExpandedPadding
        anchors.leftMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        anchors.rightMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        spacing: Metrics.spaceXl

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            Item { Layout.fillHeight: true }
            // Rows that stay, each reading its entry (SystemMeters' lesson: as
            // the model, a new array every sample rebuilt them).
            Repeater {
                model: root.meters.length
                RowLayout {
                    id: meter
                    required property int index
                    readonly property var entry: root.meters[index] || ({ glyph: "", name: "", share: 0, extra: "", extraLevel: "" })
                    readonly property string level: root.shareLevel(entry.share)
                    readonly property color ink: root.levelInk(level, Colors.notchAccent)
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.maximumHeight: Metrics.iconXl + Metrics.spaceSm
                    spacing: Metrics.spaceMd
                    Accessible.role: Accessible.ProgressBar
                    Accessible.name: entry.name
                    ShellIcon {
                        Layout.preferredWidth: Metrics.iconLg
                        glyph: meter.entry.glyph
                        size: Metrics.iconMd
                        color: meter.level.length ? meter.ink : root.glyphInk
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: Metrics.notchPageMeter
                        radius: Metrics.pillRadius(height)
                        color: Colors.notchTrack
                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(1, meter.entry.share))
                            height: parent.height
                            radius: parent.radius
                            color: meter.ink
                            Behavior on width {
                                NumberAnimation { duration: Animations.move(Animations.control); easing.type: Animations.easing }
                            }
                        }
                    }
                    ShellText {
                        Layout.preferredWidth: Metrics.iconXl + Metrics.spaceSm
                        horizontalAlignment: Text.AlignRight
                        text: SystemStatsService.percent(meter.entry.share)
                        color: Colors.notchText
                        font.features: { "tnum": 1 }
                    }
                    // The second figure: a temperature in its heat's colour,
                    // the memory used of all, the disk's free space.
                    ShellText {
                        Layout.preferredWidth: Metrics.notchPageStatExtra
                        text: meter.entry.extra
                        role: "caption"
                        color: root.levelInk(meter.entry.extraLevel, Colors.notchMutedText)
                        font.features: { "tnum": 1 }
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }

        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: Metrics.borderWidth
            color: Colors.notchFieldBorder
        }

        ColumnLayout {
            Layout.preferredWidth: Metrics.notchPageStatSide
            Layout.maximumWidth: Metrics.notchPageStatSide
            Layout.fillHeight: true
            spacing: Metrics.spaceXs

            Item { Layout.fillHeight: true }
            // Down and up, from the second read on.
            RowLayout {
                Layout.fillWidth: true
                visible: root.net !== null
                spacing: Metrics.spaceXs
                Accessible.name: "Network"
                ShellIcon { glyph: "󰁅"; size: Metrics.iconSm; color: root.glyphInk }
                ShellText {
                    Layout.rightMargin: Metrics.spaceMd
                    text: root.net ? SystemStatsService.formatRate(root.net.rx) : ""
                    color: Colors.notchText
                    font.features: { "tnum": 1 }
                }
                ShellIcon { glyph: "󰁝"; size: Metrics.iconSm; color: root.glyphInk }
                ShellText {
                    Layout.fillWidth: true
                    text: root.net ? SystemStatsService.formatRate(root.net.tx) : ""
                    color: Colors.notchText
                    elide: Text.ElideRight
                    font.features: { "tnum": 1 }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: isFinite(root.fan)
                spacing: Metrics.spaceXs
                Accessible.name: "Fan"
                ShellIcon {
                    glyph: "\u{f0210}"
                    size: Metrics.iconSm
                    color: root.glyphInk
                }
                ShellText {
                    Layout.fillWidth: true
                    text: isFinite(root.fan) ? root.fan + " rpm" : ""
                    color: Colors.notchText
                    font.features: { "tnum": 1 }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: root.load.length > 0
                spacing: Metrics.spaceXs
                Accessible.name: "Load"
                ShellIcon {
                    glyph: "\u{f029a}"
                    size: Metrics.iconSm
                    color: root.glyphInk
                }
                ShellText {
                    Layout.fillWidth: true
                    text: root.load.map(value => value.toFixed(2)).join("  ")  // digits: font - three small figures in a row
                    color: Colors.notchText
                    elide: Text.ElideRight
                    font.features: { "tnum": 1 }
                }
            }
            // The three busiest, as the popup lists them: each one's share
            // of the whole machine.
            Repeater {
                model: root.processCount
                RowLayout {
                    id: process
                    required property int index
                    readonly property var entry: SystemStatsService.processes[index] || ({ name: "", cpu: 0 })
                    Layout.fillWidth: true
                    spacing: Metrics.spaceSm
                    ShellText {
                        Layout.fillWidth: true
                        text: process.entry.name
                        role: "caption"
                        color: Colors.notchMutedText
                        elide: Text.ElideRight
                    }
                    ShellText {
                        text: Logic.processShare(process.entry.cpu, root.cpus).toFixed(1) + "%"  // digits: font - a row of a list
                        role: "caption"
                        color: Colors.notchMutedText
                        font.features: { "tnum": 1 }
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }
    }
}
