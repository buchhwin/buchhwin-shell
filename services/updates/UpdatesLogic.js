.pragma library
.import "../appearance/TimeFormat.js" as TimeFormat

// Update check for Settings > Updates: counts what scripts/updates-check.sh
// reports (dnf5 JSON, flatpak remote-ls columns) and decides when the
// automatic check and the forced metadata refresh are due.

var HOUR = 3600000
var MINUTE = 60000
// A failed automatic check (offline) is retried after this long.
var RETRY_MS = HOUR
// The automatic check's interval.
var CHECK_HOURS = 24
var MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

function emptyResult() {
    return { packages: [], flatpaks: [], packagesKnown: false, flatpaksKnown: false,
             packagesCached: false, flatpaksCached: false, packageError: "", flatpakError: "",
             offline: false, checked: false }
}

// "@NAME EXIT" headers → { NAME: { code, text } }; text before the first
// header is ignored.
function parseSections(text) {
    const sections = {}
    let current = null
    for (const line of String(text || "").split("\n")) {
        const match = /^@([a-z][a-z-]*) (-?\d+)$/.exec(line)
        if (match) {
            current = { code: parseInt(match[2]), lines: [] }
            sections[match[1]] = current
        } else if (current) {
            current.lines.push(line)
        }
    }
    const result = {}
    for (const name in sections) result[name] = { code: sections[name].code, text: sections[name].lines.join("\n").trim() }
    return result
}

// dnf check-upgrade --json exits 0 (JSON) or 100 (text mode) when upgrades exist.
function succeeded(section) {
    return !!section && (section.code === 0 || section.code === 100)
}

// Drops a zero or missing epoch ("0:1.2-3", "(none):1.2-3" → "1.2-3").
function cleanEvr(evr) {
    return String(evr || "").replace(/^(\(none\)|0):/, "")
}

function safeName(value) {
    return typeof value === "string" && /^[A-Za-z0-9][A-Za-z0-9._+~^:-]*$/.test(value) && value.length <= 200
}

// dnf5 check-upgrade --json → [{ name, arch, version, repository }], null for broken output.
function parseDnf(text) {
    let data = null
    try { data = JSON.parse(String(text || "").trim() || "{}") } catch (error) { return null }
    if (!data || typeof data !== "object" || Array.isArray(data)) return null
    const list = Array.isArray(data.upgrades) ? data.upgrades : []
    const seen = {}
    const result = []
    for (const item of list) {
        if (!item || !safeName(item.name) || !safeName(item.arch)) continue
        const key = item.name + "." + item.arch
        if (seen[key]) continue
        seen[key] = true
        result.push({ name: item.name, arch: item.arch, version: cleanEvr(item.evr),
                      repository: typeof item.repository === "string" ? item.repository : "" })
    }
    return result
}

// flatpak remote-ls --updates --columns=application,name,version,branch,origin,ref
function parseFlatpakUpdates(text, installation) {
    const result = []
    for (const line of String(text || "").split("\n")) {
        const parts = line.split("\t")
        if (parts.length < 6 || !safeName(parts[0])) continue
        result.push({ id: parts[0], name: parts[1] || parts[0], to: parts[2], branch: parts[3], installation: installation })
    }
    return result
}

function lastLine(text) {
    const lines = String(text || "").split("\n").map(line => line.trim())
        .filter(line => line.length && !/^(Updating and loading repositories|Repositories loaded)/.test(line)
                && !/^[>\s]*\d+%|\[[=\s-]*\]/.test(line))
    const line = lines.length ? lines[lines.length - 1].replace(/^error:\s*/i, "") : ""
    return line.length > 160 ? line.slice(0, 157) + "…" : line
}

// checkupdates (Arch) says only "Cannot fetch updates" when its private
// `pacman -Sy` cannot reach a mirror.
function isOffline(stderr) {
    return /Cannot fetch updates|Curl error|Could not resolve|Couldn't resolve|Could not connect|Network is unreachable|Temporary failure in name resolution|No route to host|Failed to download metadata|Unable to load summary|Timeout was reached/i.test(String(stderr || ""))
}

// Readable text for a failed section. tool: "dnf" or "flatpak".
function errorText(tool, section, stderr) {
    const label = tool === "dnf" ? "System packages" : "Flatpaks"
    if (!section) return label + ": no result"
    // The check names what is missing where it knows better (Arch:
    // checkupdates and its package); dnf5 and flatpak are the defaults.
    if (section.code === 127) return lastLine(stderr) || (tool === "dnf" ? "dnf5 is not installed" : "Flatpak is not installed")
    if (section.code === 124) return label + ": the check timed out"
    if (isOffline(stderr)) return "Offline: the update servers could not be reached"
    const detail = lastLine(stderr)
    return label + ": check failed" + (detail.length ? " (" + detail + ")" : " (exit " + section.code + ")")
}

function parseReport(text) {
    const sections = parseSections(text)
    const result = emptyResult()
    const stderr = name => sections[name + "-stderr"] ? sections[name + "-stderr"].text : ""

    // System packages.
    const dnf = sections["dnf"]
    const cached = sections["dnf-cached"]
    let packages = succeeded(dnf) ? parseDnf(dnf.text) : null
    if (dnf && (!succeeded(dnf) || packages === null)) {
        result.packageError = packages === null && succeeded(dnf) ? "System packages: unreadable dnf output" : errorText("dnf", dnf, stderr("dnf"))
        result.offline = result.offline || isOffline(stderr("dnf"))
        if (succeeded(cached)) {
            packages = parseDnf(cached.text)
            result.packagesCached = packages !== null
        }
    }
    if (packages !== null) {
        result.packages = packages.map(item => ({ name: item.name, arch: item.arch, to: item.version }))
        result.packagesKnown = true
    }

    // Flatpaks of both installations.
    const flatpaks = []
    let flatpakKnown = false
    const flatpakErrors = []
    for (const installation of ["system", "user"]) {
        const name = "flatpak-" + installation
        const live = sections[name]
        if (!live) continue
        // No flatpak at all: no Flatpaks to update, nothing to warn about (it is optional), and
        // no answer from the network either.
        if (live.code === 127) { flatpakKnown = true; continue }
        let source = live
        if (live.code !== 0) {
            const error = errorText("flatpak", live, stderr(name))
            if (flatpakErrors.indexOf(error) < 0) flatpakErrors.push(error)
            result.offline = result.offline || isOffline(stderr(name))
            source = sections[name + "-cached"] && sections[name + "-cached"].code === 0 ? sections[name + "-cached"] : null
            if (source) result.flatpaksCached = true
        }
        if (!source) continue
        flatpakKnown = true
        for (const item of parseFlatpakUpdates(source.text, installation)) flatpaks.push(item)
    }
    result.flatpaks = flatpaks
    result.flatpaksKnown = flatpakKnown
    result.flatpakError = flatpakErrors.join(" · ")
    // A check counts when at least one source answered from the network.
    result.checked = (!!dnf && succeeded(dnf) && result.packagesKnown && !result.packagesCached)
        || ["system", "user"].some(installation => sections["flatpak-" + installation] && sections["flatpak-" + installation].code === 0)
    return result
}

// ---- labels -----------------------------------------------------------------

function plural(count, singular, pluralText) {
    return count + " " + (count === 1 ? singular : pluralText)
}

function total(result) {
    return result.packages.length + result.flatpaks.length
}

// "12 updates available" / "Up to date".
function summary(result) {
    const count = total(result)
    if (!result.packagesKnown && !result.flatpaksKnown) return "Not checked yet"
    return count ? plural(count, "update", "updates") + " available" : "Up to date"
}

function notifyTitle(result) {
    return plural(total(result), "update", "updates") + " available"
}

// Whether a notification is one notifyTitle wrote: shell-update.sh's "updated" and "failed"
// notices go out under the same app name and are not taken down with them.
function isNotice(summary) {
    return /^\d+ updates? available$/.test(String(summary || ""))
}

function notifyBody(result) {
    const parts = []
    if (result.packages.length) parts.push(plural(result.packages.length, "system package", "system packages"))
    if (result.flatpaks.length) parts.push(plural(result.flatpaks.length, "Flatpak", "Flatpaks"))
    return parts.join(" · ")
}

// "Just now", "5 minutes ago", "Today, 14:05", "Yesterday, 09:30", "Sep 12, 18:00";
// the time on a 12-hour clock when `twelve` (SettingsService.twelveHourClock).
function checkedText(time, now, twelve) {
    if (!time) return "Never"
    const diff = now - time
    if (diff >= 0 && diff < MINUTE) return "Just now"
    if (diff >= 0 && diff < HOUR) return plural(Math.floor(diff / MINUTE), "minute", "minutes") + " ago"
    const date = new Date(time)
    const today = new Date(now)
    const clock = TimeFormat.time(date, twelve === true, ":")
    // Calendar days, not 24-hour windows: on the night the clocks change a
    // day is 23 or 25 hours long, and "yesterday" measured as `dayStart -
    // 24h` then started an hour into it or an hour before it.
    const dayOf = value => new Date(value.getFullYear(), value.getMonth(), value.getDate()).getTime()
    const yesterday = new Date(today.getFullYear(), today.getMonth(), today.getDate() - 1)
    if (dayOf(date) === dayOf(today)) return "Today, " + clock
    if (dayOf(date) === dayOf(yesterday)) return "Yesterday, " + clock
    return MONTHS[date.getMonth()] + " " + date.getDate() + (date.getFullYear() !== today.getFullYear() ? " " + date.getFullYear() : "") + ", " + clock
}

// ---- schedule and notifications ---------------------------------------------

// A stored time, or 0 for one later than now: a clock that was once ahead (RTC, NTP) must not
// hold the checks back until it is caught up.
function past(time, now) {
    const value = Number(time) || 0
    return value > now ? 0 : value
}

// Automatic check: interval passed since the last successful check and no
// failed attempt within the retry delay.
function checkDue(now, state) {
    if (now - past(state.lastCheck, now) < CHECK_HOURS * HOUR) return false
    return now - past(state.lastAttempt, now) >= RETRY_MS
}

// dnf --refresh at most once per interval.
function refreshDue(now, state) {
    return now - past(state.lastRefresh, now) >= CHECK_HOURS * HOUR
}

// What a finished check makes of the state, the list and the page's line (UpdatesService.finish).
// `previous`: the list shown so far; `report`: parseReport's; `run`: { started, refresh, automatic,
// realSession, notify (the setting) }. -> { state, result, message, messageError, notify }.
// A check counts (lastCheck) only when a source answered from the network; a source that failed
// without a cache keeps the last known list; a notice goes out for updates not notified before, from
// the automatic check in the real session only, and a set seen on the page counts as notified too.
function finishCheck(state, previous, report, run) {
    const next = Object.assign({}, report)
    const before = previous || emptyResult()
    const errors = [next.packageError, next.flatpakError].filter((item, index, list) => item.length && list.indexOf(item) === index)
    const nextState = Object.assign({}, state, { lastAttempt: run.started })
    if (next.checked) nextState.lastCheck = run.started
    if (run.refresh && next.packagesKnown && !next.packagesCached) nextState.lastRefresh = run.started
    if (!next.packagesKnown && before.packagesKnown) next.packages = before.packages
    if (!next.flatpaksKnown && before.flatpaksKnown) next.flatpaks = before.flatpaks
    next.packagesKnown = next.packagesKnown || before.packagesKnown
    next.flatpaksKnown = next.flatpaksKnown || before.flatpaksKnown
    nextState.result = next
    let notify = false
    if (run.realSession && next.checked) {
        const keys = itemKeys(next)
        notify = run.automatic === true && run.notify === true && newKeys(keys, state.notified).length > 0
        nextState.notified = keys
    }
    return {
        state: nextState, result: next, notify: notify,
        message: errors.length ? errors.join(" · ") + (next.packagesCached || next.flatpaksCached ? " · showing cached data" : "") : "",
        messageError: errors.length > 0
    }
}

function itemKeys(result) {
    return result.packages.map(item => "rpm:" + item.name + "." + item.arch + "@" + item.to)
        .concat(result.flatpaks.map(item => "flatpak:" + item.installation + "/" + item.id + "/" + item.branch + "@" + item.to))
        .sort()
}

// Updates not part of the last notified set.
function newKeys(keys, notified) {
    const known = {}
    for (const key of notified || []) known[key] = true
    return keys.filter(key => !known[key])
}

function parseState(text) {
    let data = null
    try { data = JSON.parse(String(text || "")) } catch (error) { data = null }
    const number = value => typeof value === "number" && isFinite(value) && value > 0 ? value : 0
    const state = { lastCheck: 0, lastAttempt: 0, lastRefresh: 0, notified: [], result: null, shell: null }
    if (!data || typeof data !== "object" || data.version !== 1) return state
    state.lastCheck = number(data.lastCheck)
    state.lastAttempt = number(data.lastAttempt)
    state.lastRefresh = number(data.lastRefresh)
    state.notified = Array.isArray(data.notified) ? data.notified.filter(key => typeof key === "string").slice(0, 2000) : []
    if (data.result && Array.isArray(data.result.packages) && Array.isArray(data.result.flatpaks))
        state.result = Object.assign(emptyResult(), data.result)
    if (data.shell && typeof data.shell === "object" && Array.isArray(data.shell.commits))
        state.shell = Object.assign(emptyShell(), data.shell)
    return state
}

function serializeState(state) {
    return JSON.stringify({ version: 1, lastCheck: state.lastCheck, lastAttempt: state.lastAttempt,
                            lastRefresh: state.lastRefresh, notified: state.notified, result: state.result,
                            shell: state.shell }, null, 2) + "\n"
}

// ---- the shell itself -----------------------------------------------------------
// scripts/shell-update.sh check: the checkout the session runs from against
// the remote it follows. `repo` is "ok" (follows a remote), "local" (follows
// none - the development machine's stable worktree) or "none" (not a git
// checkout at all).

function emptyShell() {
    return { known: false, repo: "", dir: "", branch: "", upstream: "", head: "",
             behind: 0, ahead: 0, dirty: false, commits: [], fetched: false, error: "" }
}

function parseShellReport(text) {
    const sections = parseSections(text)
    const shell = emptyShell()
    const repo = sections["repo"]
    if (!repo) { shell.error = "The shell check produced no report"; return shell }
    const lines = repo.text.split("\n")
    shell.known = true
    shell.repo = ["ok", "local", "none"].indexOf(lines[0]) >= 0 ? lines[0] : "none"
    shell.dir = lines[1] || ""
    shell.branch = lines[2] || ""
    shell.upstream = lines[3] || ""
    shell.head = lines[4] || ""
    if (shell.repo !== "ok") return shell
    const fetch = sections["fetch"]
    if (fetch && fetch.code !== 0) {
        const reason = fetch.text.split("\n")[0]
        shell.error = /Could not resolve|Could not connect|Connection timed out|Network is unreachable/i.test(fetch.text)
            ? "Offline: the shell's remote could not be reached"
            : "The shell's remote could not be fetched" + (reason.length ? " (" + reason + ")" : "")
    }
    shell.fetched = !!fetch && fetch.code === 0 && fetch.text !== "skipped"
    const count = name => sections[name] ? Math.max(0, parseInt(sections[name].text) || 0) : 0
    shell.behind = count("behind")
    shell.ahead = count("ahead")
    shell.dirty = !!sections["dirty"] && sections["dirty"].text.length > 0
    shell.commits = (sections["log"] ? sections["log"].text.split("\n") : []).filter(line => line.length).map(line => {
        const tab = line.indexOf("\t")
        return tab < 0 ? { hash: "", subject: line } : { hash: line.slice(0, tab), subject: line.slice(tab + 1) }
    })
    return shell
}

function shellSummary(shell) {
    if (!shell || !shell.known) return "Not checked yet"
    if (shell.repo === "none") return "Not a git checkout"
    if (shell.repo === "local") return "Development checkout, follows no remote"
    if (shell.behind > 0) return shell.behind + (shell.behind === 1 ? " commit" : " commits") + " behind " + shell.upstream
    return "Up to date"
}

function shellSubtitle(shell) {
    if (!shell || !shell.known || shell.repo === "none") return shell && shell.dir ? shell.dir : ""
    const parts = [shell.branch + " at " + shell.head]
    if (shell.ahead > 0) parts.push(shell.ahead + " local " + (shell.ahead === 1 ? "commit" : "commits"))
    if (shell.dirty) parts.push("local changes")
    if (shell.error.length) parts.push(shell.error)
    return parts.join(" · ")
}

// Fast-forward only, so nothing of the user's is ever merged over.
function shellUpdatable(shell) {
    return !!shell && shell.known && shell.repo === "ok" && shell.behind > 0 && shell.ahead === 0 && !shell.dirty
}

function shellCheckCommand(script, offline) {
    return offline ? [script, "check", "--offline"] : [script, "check"]
}

// Through a transient unit: the update ends in a shell restart, which would
// kill a child of the shell halfway through. --wait keeps the client until the
// update has finished, so the page knows it runs (a restart ends the client,
// never the unit), and its exit is the update's.
function shellUpdateCommand(script) {
    return ["systemd-run", "--user", "--quiet", "--wait", "--collect", "--unit=buchhwin-shell-update",
            "--description=buchhwin-shell update", script, "apply"]
}

// ---- commands -----------------------------------------------------------------

function checkCommand(script, refresh, cacheOnly) {
    const argv = [script]
    if (cacheOnly) argv.push("--cache-only")
    else if (refresh) argv.push("--refresh")
    return argv
}

// The page's terminal runs as a user service of this name (launch-terminal.sh --unit), not as a
// child of the shell: a shell that stops ends its children, and with them a package manager
// mid-transaction. By name it can be watched, also by a shell started while it runs. It closes by itself
// once the command succeeded; a failed one keeps its window with the exit status.
var UPGRADE_UNIT = "buchhwin-upgrade"

// The whole system, then every Flatpak. On Arch an AUR helper upgrades the
// repositories and the AUR together; without one pacman asks for the
// password itself.
function terminalUpgradeCommand(terminalScript, arch) {
    const system = arch
        ? "if command -v paru >/dev/null 2>&1; then paru -Syu; "
          + "elif command -v yay >/dev/null 2>&1; then yay -Syu; "
          + "else sudo pacman -Syu; fi"
        : "sudo dnf upgrade --refresh"
    return [terminalScript, "--unit", UPGRADE_UNIT, "--hold-on-error", "--title", "System upgrade", "--", "sh", "-c",
            "{ " + system + "; } && { ! command -v flatpak >/dev/null 2>&1 || flatpak update -y; }"]
}

// Prints "active" once when the unit runs, and returns once it no longer
// does. It waits for the unit's main process with util-linux `waitpid` (a
// pidfd, no polling); the 2 s check after it is the fallback without waitpid
// or a main PID, and otherwise sees the unit gone at its first look.
function unitWatchCommand(unit) {
    return ["sh", "-c", "systemctl --user -q is-active \"$1\" || exit 0; echo active; "
            + "pid=$(systemctl --user show -p MainPID --value \"$1\" 2>/dev/null); "
            + "case $pid in ''|0|*[!0-9]*) ;; *) command -v waitpid >/dev/null 2>&1 && waitpid -e \"$pid\" 2>/dev/null ;; esac; "
            + "while systemctl --user -q is-active \"$1\"; do sleep 2; done", "sh", unit]
}

// ---- the shell's own version (Settings > About) ----------------------------------
// `git log -1 --format=%h%x09%cs%x09%s` of the checkout the shell runs from:
// [{ hash, date, subject }], the newest first.
function parseLog(text) {
    return String(text || "").split("\n").map(line => line.split("\t")).filter(parts => parts.length >= 3
        && /^[0-9a-f]{4,40}$/.test(parts[0]) && /^\d{4}-\d{2}-\d{2}$/.test(parts[1]))
        .map(parts => ({ hash: parts[0], date: parts[1], subject: parts.slice(2).join("\t").trim() }))
}

// "2026-10-19" → "Oct 19" ("Oct 19 2025" in another year than `now`'s): the
// order checkedText writes a day in, on this page and beside it.
function shortDate(day, now) {
    const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(day || ""))
    if (!match) return ""
    const month = MONTHS[parseInt(match[2], 10) - 1]
    if (!month) return ""
    const text = month + " " + parseInt(match[3], 10)
    return now && new Date(now).getFullYear() !== parseInt(match[1], 10) ? text + " " + match[1] : text
}

// "e5a68ce · Oct 19", or "" for a checkout git does not know.
function versionLine(commits, now) {
    const head = (commits || [])[0]
    if (!head) return ""
    const date = shortDate(head.date, now)
    return head.hash + (date.length ? " · " + date : "")
}

function logCommand(dir) {
    return ["git", "-C", String(dir || "."), "log", "-1", "--format=%h%x09%cs%x09%s"]
}
