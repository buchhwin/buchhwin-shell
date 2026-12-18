import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/system/SystemLogic.js" as Logic

// CPU, RAM and disk pills/widgets: usage bars, load average, the busiest
// processes and a button for the system monitor app. Below the meters the
// sensors this machine has - how hot the CPU, the GPU and the disk are, the
// GPU's load and the fan - and how fast the network goes, read only while
// the popup is open (SystemStatsService, SensorLogic).
PopupPanel {
    id: root
    panelId: "systemPopup"
    heading: "System"
    detail: SystemStatsService.load.length ? "Load " + SystemStatsService.load.map(value => value.toFixed(2)).join("  ") : ""
    glyph: "󰻠"
    footerText: SystemStatsService.monitorApp ? "Open " + SystemStatsService.monitorApp.name : ""
    footerGlyph: "󰄪"
    onFooterClicked: SystemStatsService.openMonitor()
    // Across, not down: the meters, the sensors and the busiest processes side by side, the
    // three equally tall.
    cardWidth: Metrics.popupSystemWidth

    // Three cards of one height: the tallest one's content sets it, each card starts with a
    // heading row of the same height at the same inset, and the rows of a shorter card
    // spread over the height (fillBody, each row's fillHeight) instead of leaving a hole
    // under it. The sensors and the processes keep one row pitch.
    component StatCard: CardSection {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        fillBody: true
        spacing: Metrics.spaceSm
    }
    component Heading: RowLayout {
        id: headingRow
        property string text: ""
        property bool figures: false
        Layout.fillWidth: true
        // At the top of its card whatever the card's height: spare height a layout cannot
        // give to the rows is shared out, and the heading would sit centred in its share.
        Layout.alignment: Qt.AlignTop
        spacing: Metrics.spaceSm
        // The card's title as every popup's card has it (CardSection's "title"); the
        // processes' column heads stay labels, on the title's baseline.
        ShellText { Layout.fillWidth: true; Layout.alignment: Qt.AlignBaseline; text: headingRow.text; role: "title" }
        SectionLabel { visible: headingRow.figures; Layout.alignment: Qt.AlignBaseline; Layout.preferredWidth: Metrics.statColumnWidth; horizontalAlignment: Text.AlignRight; text: "CPU" }
        SectionLabel { visible: headingRow.figures; Layout.alignment: Qt.AlignBaseline; Layout.preferredWidth: Metrics.statColumnWidth; horizontalAlignment: Text.AlignRight; text: "Mem" }
    }

    body: RowLayout {
        id: stats
        spacing: Metrics.pageGap
        // How many CPUs the per-process figures are shares of (each is a
        // share of one CPU, as top gives it), from the CPU meter's own read
        // of /proc/stat (SystemLogic.cpuTimes).
        readonly property int cpus: SystemStatsService.lastCpu ? SystemStatsService.lastCpu.cpus || 1 : 1
        Component.onCompleted: {
            SystemStatsService.track()
            SystemStatsService.trackProcesses()
            SystemStatsService.trackSensors()
            SystemStatsService.trackDisk()
            SystemStatsService.trackNetwork()
        }
        Component.onDestruction: {
            SystemStatsService.untrack()
            SystemStatsService.untrackProcesses()
            SystemStatsService.untrackSensors()
            SystemStatsService.untrackDisk()
            SystemStatsService.untrackNetwork()
        }

        StatCard {
            Heading { text: "Usage" }
            // The three meters spread over the card's height, as the rows
            // beside them: a layout cannot stretch them, it can only space
            // them out over the height it is given.
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitHeight: meters.implicitHeight
                SystemMeters { id: meters; anchors.fill: parent }
            }
        }

        // One line per reading the machine has: a laptop without a fan
        // sensor, or a desktop without a GPU load file, leaves the row out
        // rather than showing a dash.
        readonly property var sensorRows: {
            const rows = []
            const temp = (glyph, label, value, extra) => {
                if (isFinite(value)) rows.push({ glyph: glyph, label: label, value: SystemStatsService.formatTemp(value),
                                                 extra: extra || "", level: SystemStatsService.tempLevel(value) })
            }
            temp("\u{f050f}", "CPU", SystemStatsService.cpuTemp)
            temp("\u{f08ae}", "GPU", SystemStatsService.gpuTemp,
                 isFinite(SystemStatsService.gpuBusy) ? SystemStatsService.percent(SystemStatsService.gpuBusy) + " busy" : "")
            if (!isFinite(SystemStatsService.gpuTemp) && isFinite(SystemStatsService.gpuBusy))
                rows.push({ glyph: "\u{f08ae}", label: "GPU", value: SystemStatsService.percent(SystemStatsService.gpuBusy), extra: "", level: "" })
            temp("\u{f02ca}", "Disk", SystemStatsService.diskTemp)
            if (isFinite(SystemStatsService.fanRpm))
                rows.push({ glyph: "\u{f0210}", label: "Fan", value: SystemStatsService.fanRpm > 0 ? SystemStatsService.fanRpm + " rpm" : "Off",
                            extra: "", level: "" })
            const net = SystemStatsService.netRates
            if (net) rows.push({ glyph: "\u{f04e2}", label: "Network", value: "\u2193 " + SystemStatsService.formatRate(net.rx),
                                 extra: "\u2191 " + SystemStatsService.formatRate(net.tx), level: "" })
            return rows
        }

        StatCard {
            visible: stats.sensorRows.length > 0
            // Named as the processes' card is, so "CPU 39°" does not read as a meter.
            Heading { text: "Sensors" }
            // A row per reading, kept by position: the list is new on every
            // tick, and its length changes only when a reading comes or goes.
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0
                Repeater {
                    model: stats.sensorRows.length
                    RowLayout {
                        id: sensor
                        required property int index
                        readonly property var entry: stats.sensorRows[index] || ({ glyph: "", label: "", value: "", extra: "", level: "" })
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredHeight: Metrics.controlHeightSm
                        // A row of texts is no taller than its texts unless
                        // told it may be: without this the rows kept their
                        // pitch and the spare height went to the heading.
                        Layout.maximumHeight: Number.POSITIVE_INFINITY
                        spacing: Metrics.spaceSm
                        ShellIcon {
                            glyph: sensor.entry.glyph
                            size: Metrics.iconSm
                            color: sensor.entry.level === "danger" ? Colors.danger : sensor.entry.level === "warning" ? Colors.warning : Colors.mutedText
                        }
                        ShellText { Layout.fillWidth: true; text: sensor.entry.label; elide: Text.ElideRight }
                        ShellText {
                            visible: sensor.entry.extra.length > 0
                            text: sensor.entry.extra
                            role: "small"; muted: true
                            font.features: { "tnum": 1 }
                        }
                        ShellText {
                            Layout.minimumWidth: Metrics.statColumnWidth
                            horizontalAlignment: Text.AlignRight
                            text: sensor.entry.value
                            font.features: { "tnum": 1 }
                        }
                    }
                }
            }
        }

        StatCard {
            Heading { text: "Processes"; figures: true }
            EmptyState {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: SystemStatsService.processes.length === 0
                row: true
                icon: Icons.busy
                title: "Measuring …"
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: SystemStatsService.processes.length > 0
                spacing: 0
                // Kept by position, as the sensors' rows: the list is new on every
                // sample, and only the figures in it change.
                Repeater {
                    model: SystemStatsService.processes.length
                    RowLayout {
                        id: process
                        required property int index
                        readonly property var entry: SystemStatsService.processes[index] || ({ name: "", cpu: 0, memory: 0 })
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredHeight: Metrics.controlHeightSm
                        // As the sensors' rows: free to spread.
                        Layout.maximumHeight: Number.POSITIVE_INFINITY
                        spacing: Metrics.spaceSm
                        ShellText { Layout.fillWidth: true; text: process.entry.name; elide: Text.ElideRight }
                        ShellText {
                            Layout.preferredWidth: Metrics.statColumnWidth
                            horizontalAlignment: Text.AlignRight
                            // The whole machine's share, as the CPU meter gives it: the
                            // process figure is per CPU, so one busy process would read
                            // 54.8 % beside "CPU 5 %".
                            text: Logic.processShare(process.entry.cpu, stats.cpus).toFixed(1) + "%"  // digits: font - a row of a list
                            font.features: { "tnum": 1 }
                        }
                        ShellText {
                            Layout.preferredWidth: Metrics.statColumnWidth
                            horizontalAlignment: Text.AlignRight
                            text: process.entry.memory.toFixed(1) + "%"  // digits: font - a row of a list
                            muted: true
                            font.features: { "tnum": 1 }
                        }
                    }
                }
            }
        }
    }
}
