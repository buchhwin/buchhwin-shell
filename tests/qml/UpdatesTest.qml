import Quickshell
import Quickshell.Io
import QtQuick
import "Harness.js" as T
import "../../services/updates/UpdatesLogic.js" as U

ShellRoot {
    // Synthetic report in the format of scripts/updates-check.sh.
    FileView { id: sample; path: Qt.resolvedUrl("../fixtures/updates-report.txt").toString().replace("file://", ""); blockLoading: true }

    Component.onCompleted: {
        const H = U.HOUR

        // Sections
        const sections = U.parseSections("noise\n@dnf 100\n{}\n@dnf-stderr 1\nline one\nline two\n\n@end 0\n")
        T.eq(Object.keys(sections), ["dnf", "dnf-stderr", "end"], "section names")
        T.eq(sections["dnf"], { code: 100, text: "{}" }, "section code and text")
        T.eq(sections["dnf-stderr"].text, "line one\nline two", "multi-line section trimmed")
        T.eq(U.parseSections(""), {}, "empty report")
        T.ok(U.succeeded({ code: 100 }) && U.succeeded({ code: 0 }) && !U.succeeded({ code: 1 }) && !U.succeeded(undefined), "dnf exit codes")

        // dnf5 JSON
        T.eq(U.parseDnf("{}"), [], "no upgrades is an empty object")
        T.eq(U.parseDnf(""), [], "empty output")
        T.eq(U.parseDnf("Unknown argument \"--json\""), null, "non-JSON output")
        T.eq(U.parseDnf("[1]"), null, "array is not a dnf result")
        T.eq(U.parseDnf(JSON.stringify({ upgrades: [
            { name: "a", arch: "x86_64", evr: "0:1.0-1", repository: "updates" },
            { name: "a", arch: "x86_64", evr: "1.0-2", repository: "updates" },
            { name: "bad name", arch: "x86_64", evr: "1" }, null,
            { name: "b", arch: "noarch", evr: "2:3-4" }] })),
            [{ name: "a", arch: "x86_64", version: "1.0-1" },
             { name: "b", arch: "noarch", version: "2:3-4" }], "upgrades parsed, duplicates and junk dropped")
        T.eq(U.cleanEvr("(none):26.1.8-1.fc44"), "26.1.8-1.fc44", "rpm epoch placeholder")
        T.eq(U.cleanEvr("1:3.5.3-2.fc44"), "1:3.5.3-2.fc44", "real epoch kept")

        // Full report
        const result = U.parseReport(sample.text())
        T.ok(result.packagesKnown && result.flatpaksKnown && result.checked, "report known and checked")
        T.eq([result.packageError, result.flatpakError, result.offline], ["", "", false], "no errors")
        T.eq(result.packages.map(item => item.name),
             ["example-browser", "kernel-core", "libexample", "mesa-dri-drivers", "openssl-libs", "python3-example", "sudo"],
             "packages as dnf lists them")
        T.eq(result.packages[4], { name: "openssl-libs", arch: "x86_64", to: "1:3.5.4-1.fc44" }, "a package's key parts")
        T.eq(result.flatpaks.map(item => item.name + "/" + item.installation),
             ["Example Chat/system", "Mesa/system", "Example Office/user", "Mesa/user"], "both installations")
        T.eq(U.total(result), 11, "total")

        // Labels
        T.eq(U.summary(result), "11 updates available", "summary")
        T.eq(U.summary(U.emptyResult()), "Not checked yet", "unchecked summary")
        T.eq(U.summary(Object.assign(U.emptyResult(), { packagesKnown: true })), "Up to date", "up to date")
        T.eq(U.notifyTitle(result), "11 updates available", "notification title")
        T.eq(U.notifyBody(result), "7 system packages · 4 Flatpaks", "notification body")
        T.eq(U.notifyBody(Object.assign(U.emptyResult(), { flatpaks: [{}] })), "1 Flatpak", "singular body")

        // Empty and failing checks
        const empty = U.parseReport("@dnf 0\n{}\n@flatpak-system 0\n\n@flatpak-user 0\n\n@end 0\n")
        T.eq([empty.packages.length, empty.flatpaks.length, empty.checked, U.summary(empty)], [0, 0, true, "Up to date"], "nothing to update")
        const offline = U.parseReport([
            "@dnf 1", "", "@dnf-stderr 1", "Updating and loading repositories:",
            "Failed to download metadata (metalink: \"https://mirrors.example.org/metalink\") for repository \"updates\": Download failed: Curl error (6): Could not resolve hostname",
            "@dnf-cached 0", "{\"upgrades\":[{\"name\":\"a\",\"arch\":\"x86_64\",\"evr\":\"2-1\",\"repository\":\"updates\"}]}",
            "@flatpak-system 1", "", "@flatpak-system-stderr 1", "error: Unable to load summary from remote flathub: While fetching https://dl.example.org/summary.idx: [6] Could not resolve hostname",
            "@flatpak-system-cached 0", "org.example.App\tApp\t2.0\tstable\tflathub\tapp/org.example.App/x86_64/stable",
            "@flatpak-user 0", "", "@end 0"].join("\n"))
        T.eq([offline.offline, offline.packagesCached, offline.flatpaksCached], [true, true, true], "offline uses the cache")
        T.eq(offline.packageError, "Offline: the update servers could not be reached", "offline text")
        T.ok(U.isOffline("==> ERROR: Cannot fetch updates"), "checkupdates offline (Arch)")
        T.eq(offline.flatpakError, "Offline: the update servers could not be reached", "flatpak offline text")
        T.eq([offline.packages.length, offline.flatpaks.length], [1, 1], "cached data shown")
        T.ok(offline.checked, "user installation answered")
        const allOffline = U.parseReport("@dnf 1\n\n@dnf-stderr 1\nCurl error (7): Could not connect to server\n@flatpak-system 1\n\n@flatpak-user 1\n\n@end 0")
        T.eq([allOffline.checked, allOffline.packagesKnown, allOffline.flatpaksKnown], [false, false, false], "nothing known offline without a cache")
        const missing = U.parseReport("@dnf 127\n@flatpak-system 127\n@flatpak-user 127\n@end 0")
        T.eq([missing.packageError, missing.flatpakError], ["dnf5 is not installed", ""], "dnf5 missing is said; Flatpak is optional")
        T.eq([missing.flatpaksKnown, missing.flatpaks, missing.checked], [true, [], false],
             "no flatpak is no Flatpaks to update, and no answer from the network")
        // Arch: the check names what is missing itself.
        const noCheckupdates = U.parseReport("@dnf 127\n\n@dnf-stderr 127\ncheckupdates is not installed (package pacman-contrib)\n\n@end 0")
        T.eq(noCheckupdates.packageError, "checkupdates is not installed (package pacman-contrib)", "Arch: missing checkupdates named")
        // Arch: pacman-updates.py's JSON, the AUR among it.
        const arch = U.parseReport(["@dnf 0",
            '{"upgrades": [{"name": "mesa", "arch": "x86_64", "evr": "1:26.2.5-1", "repository": "extra"},'
            + ' {"name": "brave-bin", "arch": "x86_64", "evr": "1:1.97.60-1", "repository": "aur"}]}', "", "@end 0"].join("\n"))
        T.eq(arch.packages.map(item => [item.name, item.to]), [["mesa", "1:26.2.5-1"], ["brave-bin", "1:1.97.60-1"]],
             "Arch: repository and AUR updates")
        T.ok(arch.packagesKnown && !arch.packageError, "Arch: a clean answer")
        T.eq(U.errorText("dnf", { code: 124 }, ""), "System packages: the check timed out", "timeout")
        T.eq(U.errorText("dnf", { code: 1 }, "Updating and loading repositories:\nerror: Cannot open repository file"), "System packages: check failed (Cannot open repository file)", "generic error")
        T.eq(U.errorText("flatpak", { code: 1 }, ""), "Flatpaks: check failed (exit 1)", "error without text")
        T.eq(U.parseReport("@dnf 0\nnot json\n@end 0").packageError, "System packages: unreadable dnf output", "unreadable output")

        // The shell itself: scripts/shell-update.sh check
        const shellOk = U.parseShellReport(["@repo 0", "ok", "/home/x/.local/share/buchhwin-shell", "main", "origin/main", "abc1234",
            "@fetch 0", "", "@behind 0", "2", "@ahead 0", "0", "@dirty 0", "", "@end 0"].join("\n"))
        T.eq([shellOk.known, shellOk.repo, shellOk.branch, shellOk.upstream, shellOk.head], [true, "ok", "main", "origin/main", "abc1234"], "shell report header")
        T.eq([shellOk.behind, shellOk.ahead, shellOk.dirty], [2, 0, false], "shell counts")
        // An older script's @log section is passed over.
        T.eq(U.parseShellReport("@repo 0\nok\n/x\nmain\norigin/main\nabc1234\n@behind 0\n1\n@log 0\nabc\tx\n@end 0").behind, 1, "an old report still reads")
        T.eq(U.shellSummary(shellOk), "2 commits behind origin/main", "shell summary")
        T.eq(U.shellSubtitle(shellOk), "main at abc1234", "shell subtitle")
        T.ok(U.shellUpdatable(shellOk), "clean and behind is updatable")
        const shellDirty = Object.assign({}, shellOk, { dirty: true, ahead: 1 })
        T.ok(!U.shellUpdatable(shellDirty), "local changes or local commits are not")
        T.eq(U.shellSubtitle(shellDirty), "main at abc1234 · 1 local commit · local changes", "the subtitle says why")
        const shellOffline = U.parseShellReport("@repo 0\nok\n/x\nmain\norigin/main\nabc1234\n@fetch 128\nfatal: unable to access: Could not resolve host\n@behind 0\n1\n@ahead 0\n0\n@dirty 0\n\n@log 0\nabc\tx\n@end 0")
        T.eq([shellOffline.error, shellOffline.behind], ["Offline: the shell's remote could not be reached", 1], "offline keeps what was fetched last")
        const shellSkipped = U.parseShellReport("@repo 0\nok\n/x\nmain\norigin/main\nabc1234\n@fetch 0\nskipped\n@behind 0\n0\n@ahead 0\n0\n@dirty 0\n\n@log 0\n\n@end 0")
        T.eq([shellSkipped.error, U.shellSummary(shellSkipped)], ["", "Up to date"], "an offline check is not a fetch")
        const shellLocal = U.parseShellReport("@repo 0\nlocal\n/x/stable\nstable\n\nabc1234\n@end 0")
        T.eq([shellLocal.repo, U.shellSummary(shellLocal), U.shellUpdatable(shellLocal)], ["local", "Development checkout, follows no remote", false], "the development machine")
        const shellNone = U.parseShellReport("@repo 0\nnone\n/x\n@end 0")
        T.eq([shellNone.repo, U.shellSummary(shellNone), U.shellSubtitle(shellNone)], ["none", "Not a git checkout", "/x"], "no checkout")
        T.eq([U.parseShellReport("").known, U.shellSummary(U.emptyShell())], [false, "Not checked yet"], "no report")
        T.eq(U.shellCheckCommand("/s", true), ["/s", "check", "--offline"], "offline check command")
        T.eq(U.shellUpdateCommand("/s").slice(-2), ["/s", "apply"], "the update runs the script's apply")
        T.eq(U.shellUpdateCommand("/s")[0], "systemd-run", "through a transient unit")
        T.ok(U.shellUpdateCommand("/s").indexOf("--wait") > 0, "waited for, so the page knows while it runs")
        const stateWithShell = U.parseState(U.serializeState(Object.assign(U.parseState(""), { shell: shellOk })))
        T.eq([stateWithShell.shell.behind, stateWithShell.shell.upstream], [2, "origin/main"], "the shell state survives the state file")
        T.eq(U.parseState(JSON.stringify({ version: 1, shell: { known: true, behind: 3 } })).shell.behind, 3, "a saved shell state without commits is kept")
        T.eq(U.parseState("").shell, null, "and is null before the first check")

        // Time labels (local time)
        const now = new Date(2026, 8, 17, 14, 30).getTime()
        T.eq(U.checkedText(0, now), "Never", "never checked")
        T.eq(U.checkedText(now - 20000, now), "Just now", "just now")
        T.eq(U.checkedText(now - 5 * U.MINUTE, now), "5 minutes ago", "minutes")
        T.eq(U.checkedText(now - U.MINUTE, now), "1 minute ago", "one minute")
        T.eq(U.checkedText(new Date(2026, 8, 17, 9, 5).getTime(), now), "Today, 09:05", "today")
        T.eq(U.checkedText(new Date(2026, 8, 16, 22, 40).getTime(), now), "Yesterday, 22:40", "yesterday")
        T.eq(U.checkedText(new Date(2026, 8, 12, 18, 0).getTime(), now), "Sep 12, 18:00", "older")
        T.eq(U.checkedText(new Date(2025, 11, 31, 8, 0).getTime(), now), "Dec 31 2025, 08:00", "other year")
        T.eq(U.checkedText(new Date(2026, 8, 17, 9, 5).getTime(), now, true), "Today, 9:05 AM", "on a 12-hour clock")
        // Calendar days, not 24-hour windows: on DST nights "yesterday" as
        // dayStart - 24h would be off by an hour.
        const afterFallBack = new Date(2026, 9, 26, 0, 30).getTime()
        T.eq(U.checkedText(new Date(2026, 9, 25, 0, 10).getTime(), afterFallBack), "Yesterday, 00:10",
             "the first minutes of yesterday are yesterday on a 25-hour day")
        const afterSpringForward = new Date(2026, 2, 30, 0, 30).getTime()
        T.eq(U.checkedText(new Date(2026, 2, 28, 23, 30).getTime(), afterSpringForward), "Mar 28, 23:30",
             "the day before yesterday is not yesterday on a 23-hour day")
        T.eq(U.checkedText(new Date(2026, 8, 17, 23, 59).getTime(), now), "Today, 23:59", "a later time today is today")

        // Schedule: once a day
        T.ok(U.checkDue(now, { lastCheck: 0, lastAttempt: 0 }), "never checked is due")
        T.ok(!U.checkDue(now, { lastCheck: now - 23 * H, lastAttempt: now - 23 * H }), "within the day")
        T.ok(U.checkDue(now, { lastCheck: now - 25 * H, lastAttempt: now - 25 * H }), "a day passed")
        T.ok(!U.checkDue(now, { lastCheck: now - 25 * H, lastAttempt: now - 10 * U.MINUTE }), "failed attempt waits for the retry")
        T.ok(U.checkDue(now, { lastCheck: now - 25 * H, lastAttempt: now - 2 * H }), "retry after an hour")
        T.ok(U.refreshDue(now, { lastRefresh: now - 25 * H }), "refresh after a day")
        T.ok(!U.refreshDue(now, { lastRefresh: now - 12 * H }), "no refresh within the day")
        // A clock once ahead stamped the future: due now, not once it is caught up.
        T.ok(U.checkDue(now, { lastCheck: now + 30 * 24 * H, lastAttempt: 0 }), "a check stamped in the future is due")
        T.ok(U.checkDue(now, { lastCheck: 0, lastAttempt: now + 5 * H }), "an attempt stamped in the future holds nothing back")
        T.ok(U.refreshDue(now, { lastRefresh: now + 30 * 24 * H }), "nor does a refresh")

        // Only the package notice is taken down by the next one.
        T.eq(["1 update available", "12 updates available", "buchhwin-shell updated", "buchhwin-shell update failed", ""].map(U.isNotice),
             [true, true, false, false, false], "the notices notifyTitle writes, not shell-update's")
        T.ok(U.isNotice(U.notifyTitle(result)), "notifyTitle's own")

        // A finished check (UpdatesService.finish).
        const run = { started: now, refresh: true, automatic: true, realSession: true, notify: true }
        const first = U.finishCheck(U.parseState(""), U.emptyResult(), result, run)
        T.eq([first.state.lastCheck, first.state.lastAttempt, first.state.lastRefresh], [now, now, now], "an answered check counts")
        T.ok(first.notify && first.state.notified.length === 11, "new updates from the automatic check are notified")
        T.eq([first.message, first.messageError], ["", false], "and say nothing on the page")
        const again = U.finishCheck(first.state, first.result, result, Object.assign({}, run, { started: now + H }))
        T.ok(!again.notify, "the same set is not notified twice")
        T.ok(!U.finishCheck(U.parseState(""), U.emptyResult(), result, Object.assign({}, run, { automatic: false })).notify,
             "Check now does not notify")
        T.ok(!U.finishCheck(U.parseState(""), U.emptyResult(), result, Object.assign({}, run, { notify: false })).notify,
             "nor with the setting off")
        const nested = U.finishCheck(U.parseState(""), U.emptyResult(), result, Object.assign({}, run, { realSession: false }))
        T.ok(!nested.notify && nested.state.notified.length === 0, "a test session neither notifies nor marks")
        const down = U.finishCheck(first.state, first.result, allOffline, Object.assign({}, run, { started: now + 2 * H }))
        T.eq([down.state.lastCheck, down.state.lastAttempt], [now, now + 2 * H], "all offline: an attempt, not a check")
        T.eq([down.result.packages.length, down.result.flatpaks.length], [7, 4], "the last list stays")
        T.ok(down.messageError && down.message.indexOf("Offline") === 0 && !down.notify, "and the page says why")
        const half = U.finishCheck(first.state, first.result, offline, Object.assign({}, run, { started: now + 3 * H, refresh: true }))
        T.eq([half.state.lastCheck, half.state.lastRefresh], [now + 3 * H, now], "one source answered: a check, but no refresh from a cache")
        T.ok(/ · showing cached data$/.test(half.message), "cached data is named")
        const noFlatpak = U.finishCheck(U.parseState(""), U.emptyResult(), missing, run)
        T.eq([noFlatpak.state.lastCheck, noFlatpak.message], [0, "dnf5 is not installed"], "nothing answered: no check, no Flatpak warning")

        // Notification sets
        const keys = U.itemKeys(result)
        T.eq(keys.length, 11, "one key per update")
        T.ok(keys.indexOf("rpm:sudo.x86_64@1.9.17-3.p2.fc44") >= 0 && keys.indexOf("flatpak:user/org.example.Office/stable@9.5.0") >= 0, "key format")
        T.eq(U.newKeys(keys, keys), [], "same set is not new")
        T.eq(U.newKeys(keys, keys.slice(1)), [keys[0]], "one new update")
        T.eq(U.newKeys(keys.slice(1), keys), [], "a smaller set is not new")
        T.eq(U.newKeys(["a"], undefined), ["a"], "nothing notified yet")

        // State file
        const state = U.parseState(U.serializeState({ lastCheck: 5, lastAttempt: 6, lastRefresh: 7, notified: ["a"], result: result }))
        T.eq([state.lastCheck, state.lastAttempt, state.lastRefresh, state.notified], [5, 6, 7, ["a"]], "state round trip")
        T.eq(state.result.packages.length, 7, "stored result")
        T.eq(U.parseState("{\"version\":2,\"lastCheck\":5}").lastCheck, 0, "unknown version")
        T.eq(U.parseState("garbage"), { lastCheck: 0, lastAttempt: 0, lastRefresh: 0, notified: [], result: null, shell: null }, "broken state")
        T.eq(U.parseState("{\"version\":1,\"lastCheck\":-3,\"notified\":[1,\"x\"],\"result\":{\"packages\":1}}"),
             { lastCheck: 0, lastAttempt: 0, lastRefresh: 0, notified: ["x"], result: null, shell: null }, "invalid values dropped")

        // Commands
        T.eq(U.checkCommand("/s/updates-check.sh", false, false), ["/s/updates-check.sh"], "normal check")
        T.eq(U.checkCommand("/s/updates-check.sh", true, false), ["/s/updates-check.sh", "--refresh"], "forced refresh")
        T.eq(U.checkCommand("/s/updates-check.sh", true, true), ["/s/updates-check.sh", "--cache-only"], "cache only never refreshes")
        // The terminal is a user service of its own, not the shell's child: a
        // reload or deploy would end the package manager in it.
        const upgrade = U.terminalUpgradeCommand("/s/launch-terminal.sh", true)
        T.eq(upgrade.slice(0, 9), ["/s/launch-terminal.sh", "--unit", "buchhwin-upgrade", "--hold-on-error", "--title", "System upgrade", "--", "sh", "-c"],
             "the upgrade runs in the session's terminal, held only on an error, titled, as a unit of its own")
        T.eq(upgrade.length, 10, "the upgrade is one script for sh -c")
        T.ok(/paru -Syu/.test(upgrade[9]) && /else sudo pacman -Syu/.test(upgrade[9]), "Arch: an AUR helper first, pacman without one")
        const fedora = U.terminalUpgradeCommand("/s/launch-terminal.sh", false)[9]
        T.ok(/^\{ sudo dnf upgrade --refresh; \} && /.test(fedora), "Fedora: dnf")
        T.ok(/&& \{ ! command -v flatpak >\/dev\/null 2>&1 \|\| flatpak update -y; \}$/.test(upgrade[9]) && fedora.endsWith("flatpak update -y; }"),
             "then every Flatpak, once the system upgrade succeeded")
        T.eq(U.UPGRADE_UNIT, "buchhwin-upgrade", "the unit the page watches")
        const watch = U.unitWatchCommand("buchhwin-upgrade")
        T.eq([watch[0], watch[1], watch[3], watch[4]], ["sh", "-c", "sh", "buchhwin-upgrade"], "the unit name is an argument, not part of the script")
        T.ok(/is-active "\$1" \|\| exit 0; echo active;/.test(watch[2]) && /while systemctl --user -q is-active "\$1"; do sleep 2; done/.test(watch[2]),
             "the watcher says 'active' once and returns when the unit is gone")
        T.ok(/MainPID --value "\$1"/.test(watch[2]) && /waitpid -e "\$pid"/.test(watch[2]) && watch[2].indexOf("waitpid") < watch[2].indexOf("while"),
             "it waits for the unit's main process without polling, the 2 s check after it the fallback")
        T.finish("UpdatesTest")
    }
}
