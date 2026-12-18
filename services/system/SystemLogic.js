.pragma library

// Parsing for CPU, memory and disk usage and the busiest processes
// (SystemStatsService, the CPU/RAM/disk widgets and the system popup).

// First line of /proc/stat → { idle, total } jiffies (idle includes iowait),
// and `cpus`, the count of the per-CPU lines after it (1 when there are none):
// what a process's top figure is shared out over (processShare). The total is
// user to steal: guest and guest_nice are counted in user and nice already
// (as ProcessLogic.snapshot), so a busy VM would have counted twice.
function cpuTimes(statText) {
    const lines = String(statText || "").split("\n")
    const line = lines[0].trim()
    if (!line.startsWith("cpu ")) return null
    const fields = line.split(/\s+/).slice(1, 9).map(Number)
    if (fields.length < 4 || fields.some(value => isNaN(value))) return null
    const cpus = lines.filter(item => /^cpu\d+\s/.test(item)).length
    return { idle: fields[3] + (fields[4] || 0), total: fields.reduce((sum, value) => sum + value, 0), cpus: Math.max(1, cpus) }
}

// Share of busy time between two samples (0..1); -1 without a usable pair.
function cpuUsage(previous, current) {
    if (!previous || !current || current.total <= previous.total) return -1
    const busy = 1 - (current.idle - previous.idle) / (current.total - previous.total)
    return Math.max(0, Math.min(1, busy))
}

// /proc/meminfo → { total, used, usage } in KiB; used = total - available.
function memory(meminfoText) {
    const values = {}
    for (const line of String(meminfoText || "").split("\n")) {
        const match = line.match(/^(\w+):\s+(\d+)/)
        if (match) values[match[1]] = Number(match[2])
    }
    if (!values.MemTotal) return null
    const available = values.MemAvailable !== undefined ? values.MemAvailable : (values.MemFree || 0)
    const used = Math.max(0, values.MemTotal - available)
    return { total: values.MemTotal, used: used, usage: used / values.MemTotal }
}

// `df -B1 --output=size,used,avail /` → { total, used, free, usage } in bytes. Free is what df says
// can still be written (not size less used: ext4's reserved blocks, btrfs's estimate), and the share is
// df's Use%, used over used and free. Without the third column (an older caller) free is size less used.
function disk(dfText) {
    const line = String(dfText || "").split("\n").slice(1).find(item => item.trim().length)
    if (!line) return null
    const [total, used, avail] = line.trim().split(/\s+/).map(Number)
    if (!(total > 0) || isNaN(used)) return null
    const free = avail >= 0 ? avail : Math.max(0, total - used)
    return { total: total, used: used, free: free, usage: used + free > 0 ? Math.min(1, used / (used + free)) : 0 }
}

// /proc/loadavg → [1 min, 5 min, 15 min].
function loadAverage(text) {
    const values = String(text || "").trim().split(/\s+/).slice(0, 3).map(Number)
    return values.length === 3 && values.every(value => !isNaN(value)) ? values : []
}

// top's %CPU is a share of one CPU (Irix mode: busy on four cores says 400 %), while the meter above
// the list is the whole machine's. → percent of the whole machine.
function processShare(percent, cpus) {
    const value = Number(percent)
    const count = Math.max(1, Math.floor(Number(cpus) || 1))
    return isNaN(value) ? 0 : Math.max(0, value) / count
}

// Bytes → "512 MB", "7.4 GB", "1.9 TB" (decimal units like df -H and KDE).
function formatBytes(bytes) {
    const value = Number(bytes)
    if (!(value > 0)) return "0 B"
    const units = ["B", "KB", "MB", "GB", "TB"]
    let unit = 0
    let scaled = value
    while (scaled >= 1000 && unit < units.length - 1) { scaled /= 1000; unit += 1 }
    return (scaled >= 100 || unit === 0 ? Math.round(scaled) : scaled.toFixed(1)) + " " + units[unit]
}

// A part of a whole in the whole's unit, the unit said once: "7.4/16.4 GB", and 950 MB of 16.4 GB
// "1.0/16.4 GB" or so (not "950/16.4 GB").
function formatBytesOf(part, whole) {
    const total = formatBytes(whole)
    const power = Math.max(0, ["B", "KB", "MB", "GB", "TB"].indexOf(total.split(" ")[1]))
    const scaled = Math.max(0, Number(part) || 0) / Math.pow(1000, power)
    return (scaled >= 100 || power === 0 ? Math.round(scaled) : scaled.toFixed(1)) + "/" + total
}

function percent(ratio) {
    return Math.round(Math.max(0, Math.min(1, Number(ratio) || 0)) * 100) + "%"
}
