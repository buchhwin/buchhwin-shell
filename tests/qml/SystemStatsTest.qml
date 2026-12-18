import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/system/SystemLogic.js" as S
import "../../services/media/MediaLogic.js" as M

ShellRoot {
    Component.onCompleted: {
        // CPU
        const first = S.cpuTimes("cpu  100 0 50 800 50 0 0 0 0 0\ncpu0 1 2 3 4")
        T.eq(first, { idle: 850, total: 1000, cpus: 1 }, "idle includes iowait, one per-CPU line")
        const second = S.cpuTimes("cpu  200 0 100 900 50 0 0 0 0 0")
        T.near(S.cpuUsage(first, second), 0.6, "busy share between samples", 1e-9)
        T.eq([S.cpuUsage(null, second), S.cpuUsage(second, second)], [-1, -1], "no usable pair")
        T.eq([S.cpuTimes(""), S.cpuTimes("intr 1 2 3")], [null, null], "unexpected /proc/stat")
        T.eq(second.cpus, 1, "no per-CPU lines: one CPU")
        const twelve = ["cpu  200 0 100 900 50 0 0 0 0 0"].concat(Array.from({ length: 12 }, (unused, index) => "cpu" + index + " 1 2 3 4"))
            .concat(["intr 1 2 3", "cpufreq 9"]).join("\n")
        T.eq(S.cpuTimes(twelve).cpus, 12, "the per-CPU lines counted, nothing else that starts with cpu")
        // A busy VM: its guest time is counted in user already, so guest and guest_nice
        // (the last two fields) are not added again.
        const guestA = S.cpuTimes("cpu  1000 0 0 7000 0 0 0 0 1000 0")
        const guestB = S.cpuTimes("cpu  1100 0 0 7700 0 0 0 0 1100 0")
        T.eq(guestA, { idle: 7000, total: 8000, cpus: 1 }, "the total is user to steal")
        T.near(S.cpuUsage(guestA, guestB), 0.125, "one of eight CPUs running a guest is an eighth busy", 1e-9)
        // The popup's process figures are the whole machine's, like its meter.
        T.near(S.processShare(54.8, 12), 4.5667, "a process's top figure shared out over the CPUs", 1e-3)
        T.eq([S.processShare(400, 4), S.processShare(12.5, 0), S.processShare("x", 4), S.processShare(-3, 2)], [100, 12.5, 0, 0],
             "four busy cores of four are all of it; no count, a bad figure")

        // Memory and disk
        const mem = S.memory("MemTotal:       16000000 kB\nMemFree:  1000000 kB\nMemAvailable:    4000000 kB\n")
        T.eq([mem.total, mem.used], [16000000, 12000000], "used = total - available")
        T.near(mem.usage, 0.75, "memory usage", 1e-9)
        T.eq(S.memory("MemTotal: 1000 kB\nMemFree: 250 kB").used, 750, "old kernels without MemAvailable")
        T.eq(S.memory("nothing"), null, "no MemTotal")
        const root = S.disk("    1B-Size     1B-Used\n500000000000 125000000000\n")
        T.eq([root.total, root.used, root.usage], [500000000000, 125000000000, 0.25], "df bytes")
        T.eq([S.disk("header only\n"), S.disk("h\n0 0")], [null, null], "unusable df output")
        // With df's available column: free is what can still be written (ext4's reserved
        // blocks, btrfs's estimate), and the share is df's Use%.
        const reserved = S.disk(" 1B-Size 1B-Used 1B-Avail\n1000000000000 400000000000 550000000000\n")
        T.eq([reserved.free, Math.round(reserved.usage * 10000) / 10000], [550000000000, 0.4211], "df's avail and its Use%")
        T.eq(root.free, 375000000000, "without it: size less used")
        // A part of a whole, the unit said once and the whole's.
        T.eq([S.formatBytesOf(7400000000, 16400000000), S.formatBytesOf(950000000, 16400000000),
              S.formatBytesOf(512000000, 800000000), S.formatBytesOf(0, 0)],
             ["7.4/16.4 GB", "0.9/16.4 GB", "512/800 MB", "0/0 B"], "used of total in the total's unit")
        T.eq(S.loadAverage("0.60 0.97 0.90 1/619 1234"), [0.6, 0.97, 0.9], "load average")
        T.eq(S.loadAverage(""), [], "no load average")

        T.eq([S.formatBytes(0), S.formatBytes(512), S.formatBytes(7400000000), S.formatBytes(512000000000), S.formatBytes(1900000000000)],
             ["0 B", "512 B", "7.4 GB", "512 GB", "1.9 TB"], "byte formatting")
        T.eq([S.percent(0.254), S.percent(2), S.percent("x")], ["25%", "100%", "0%"], "percent")

        // Media: stream of a player and loop order
        const streams = [
            { appName: "Firefox", binary: "firefox", appId: "", pid: 900 },
            { appName: "Chromium", binary: "chromium-browser", appId: "", pid: 4242 },
            { appName: "spotify", binary: "spotify", appId: "", pid: 77 },
            { appName: "Elisa", binary: "elisa", appId: "org.kde.elisa", pid: 5 }
        ]
        T.eq(M.streamIndex({ identity: "Spotify", desktopEntry: "com.spotify.Client", dbusName: "org.mpris.MediaPlayer2.spotify" }, streams), 2, "identity match")
        T.eq(M.streamIndex({ identity: "Chrome", desktopEntry: "", dbusName: "org.mpris.MediaPlayer2.chromium.instance4242" }, streams), 1, "pid from the bus name wins")
        T.eq(M.streamIndex({ identity: "Mozilla Firefox", desktopEntry: "firefox", dbusName: "org.mpris.MediaPlayer2.firefox.instance_1_23" }, streams), 0, "desktop entry match")
        T.eq(M.streamIndex({ identity: "Music", desktopEntry: "org.kde.elisa", dbusName: "org.mpris.MediaPlayer2.elisa" }, streams), 3, "last desktop entry segment")
        T.eq(M.streamIndex({ identity: "mpv", desktopEntry: "", dbusName: "org.mpris.MediaPlayer2.mpv" }, streams), -1, "no stream")
        T.eq([M.streamIndex(null, streams), M.streamIndex({ identity: "x" }, [])], [-1, -1], "nothing to match")
        T.eq([M.nextLoopState(0), M.nextLoopState(2), M.nextLoopState(1)], [2, 1, 0], "loop order off → list → track → off")

        T.finish("SystemStatsTest")
    }
}
