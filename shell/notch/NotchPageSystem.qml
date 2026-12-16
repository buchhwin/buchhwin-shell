import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/system/SystemLogic.js" as Logic

// The open notch's system page (round 26; its second look, 16.12. - the
// user: large and visual, rings instead of many bars). A ring each for the
// processor, the graphics card, the memory and the disk, its share large in
// the middle under its glyph and one figure under it - the processor's and
// the card's temperature, the memory used of all, the disk's free space;
// along the bottom the network's speed down and up, the fan and the busiest
// process. Signs and figures, no words; a reading this machine does not
// have (NaN, no file) leaves its ring or its figure out rather than showing
// a dash. Everything is read only while this page shows: it is one of
// SystemStatsService's trackers - the meters, the sensors, the network and
// the processes - from its first frame to its last, and a notch that is
// closed or on another page reads nothing. The disk's temperature is not
// shown and not asked for (a drive command on every read, trackDisk).
// A ring fills in the notch's accent and turns the look's warning colour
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
    readonly property var busiest: SystemStatsService.processes.length ? SystemStatsService.processes[0] : null

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Metrics.notchExpandedPadding
        anchors.leftMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        anchors.rightMargin: Metrics.notchExpandedPadding + Metrics.notchSimpleSide
        spacing: Metrics.spaceMd

        // The rings, spread evenly. Delegates that stay, each reading its
        // entry (SystemMeters' lesson: as the model, a new array every
        // sample rebuilt them).
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0
            Repeater {
                model: root.meters.length
                Item {
                    id: meter
                    required property int index
                    readonly property var entry: root.meters[index] || ({ glyph: "", name: "", share: 0, extra: "", extraLevel: "" })
                    readonly property string level: root.shareLevel(entry.share)
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Accessible.role: Accessible.ProgressBar
                    Accessible.name: entry.name

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: Metrics.spaceSm
                        NotchRing {
                            Layout.alignment: Qt.AlignHCenter
                            value: meter.entry.share
                            color: root.levelInk(meter.level, Colors.notchAccent)
                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 0
                                ShellIcon {
                                    Layout.alignment: Qt.AlignHCenter
                                    glyph: meter.entry.glyph
                                    size: Metrics.iconSm
                                    color: meter.level.length ? root.levelInk(meter.level, root.glyphInk) : root.glyphInk
                                }
                                DigitText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: String(Math.round(Math.max(0, Math.min(1, meter.entry.share)) * 100))
                                    color: Colors.notchText
                                    pixelSize: Typography.headlineSize * 1.3
                                    weight: Typography.bold
                                    bold: true
                                }
                            }
                        }
                        // The second figure: a temperature in its heat's
                        // colour, the memory used of all, the disk's free space.
                        ShellText {
                            Layout.alignment: Qt.AlignHCenter
                            visible: meter.entry.extra.length > 0
                            text: meter.entry.extra
                            role: "small"
                            color: root.levelInk(meter.entry.extraLevel, Colors.notchMutedText)
                            font.features: { "tnum": 1 }
                        }
                    }
                }
            }
        }

        // Down and up, the fan, the busiest process - one quiet line.
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Metrics.spaceXl
            RowLayout {
                visible: root.net !== null
                spacing: Metrics.spaceXs
                Accessible.name: "Network"
                ShellIcon { glyph: "󰁅"; size: Metrics.iconSm; color: root.glyphInk }
                ShellText {
                    text: root.net ? SystemStatsService.formatRate(root.net.rx) : ""
                    role: "small"
                    color: Colors.notchText
                    font.features: { "tnum": 1 }
                }
                ShellIcon {
                    Layout.leftMargin: Metrics.spaceSm
                    glyph: "󰁝"
                    size: Metrics.iconSm
                    color: root.glyphInk
                }
                ShellText {
                    text: root.net ? SystemStatsService.formatRate(root.net.tx) : ""
                    role: "small"
                    color: Colors.notchText
                    font.features: { "tnum": 1 }
                }
            }
            RowLayout {
                visible: isFinite(root.fan)
                spacing: Metrics.spaceXs
                Accessible.name: "Fan"
                ShellIcon { glyph: "\u{f0210}"; size: Metrics.iconSm; color: root.glyphInk }
                ShellText {
                    text: isFinite(root.fan) ? root.fan + " rpm" : ""
                    role: "small"
                    color: Colors.notchText
                    font.features: { "tnum": 1 }
                }
            }
            // The busiest process and its share of the whole machine, as
            // the popup lists it.
            RowLayout {
                visible: root.busiest !== null
                spacing: Metrics.spaceXs
                Accessible.name: "Busiest process"
                ShellIcon { glyph: "\u{f029a}"; size: Metrics.iconSm; color: root.glyphInk }
                ShellText {
                    Layout.maximumWidth: Metrics.notchPageStatName
                    text: root.busiest ? root.busiest.name : ""
                    role: "small"
                    color: Colors.notchMutedText
                    elide: Text.ElideRight
                }
                ShellText {
                    text: root.busiest ? Logic.processShare(root.busiest.cpu, root.cpus).toFixed(1) + "%" : ""  // digits: font - a figure in a line
                    role: "small"
                    color: Colors.notchMutedText
                    font.features: { "tnum": 1 }
                }
            }
        }
    }
}
