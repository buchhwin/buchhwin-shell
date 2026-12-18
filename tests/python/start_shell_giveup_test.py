#!/usr/bin/env python3
"""scripts/start-shell.sh when it gives up, and the start after that.

Five crashes in a minute used to end in a log line only. Now the compositor
draws a notice (`hyprctl notify`, naming the key that starts the shell again,
moved or not), and a fallback swayidle keeps the lock before sleep and the
idle lock until a shell is back; the next start ends it and takes the notice
off the screen. All of it on stand-ins in a sandbox: a quickshell that
crashes (exit 139, no real coredump - pitfall 58), a hyprctl that records, a
swayidle that records and waits, a compositor socket and a display socket of
the sandbox's own. Nothing here reaches the session that runs the test.
"""

import json
import os
import pathlib
import signal
import socket
import subprocess
import sys
import tempfile
import time

ROOT = pathlib.Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts" / "start-shell.sh"
failures = []


def check(condition, message):
    if not condition:
        failures.append(message)


def write(path, text, mode=0o644):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)
    path.chmod(mode)


def unix_socket(path):
    path.parent.mkdir(parents=True, exist_ok=True)
    holder = socket.socket(socket.AF_UNIX)
    holder.bind(str(path))
    return holder


def alive(pid):
    try:
        os.kill(pid, 0)
    except OSError:
        return False
    # A zombie is gone for this purpose.
    try:
        return pathlib.Path("/proc/%d/status" % pid).read_text().find("State:\tZ") < 0
    except OSError:
        return False


with tempfile.TemporaryDirectory(prefix="buchhwin-giveup.") as base:
    sb = pathlib.Path(base).resolve()
    bin_dir, run_dir, cfg = sb / "bin", sb / "run", sb / "cfg"
    config_home, state_home = sb / "config", sb / "state"
    write(cfg / "shell.qml", "")
    # The configuration's own lock command, as IdleService names it.
    write(cfg / "scripts" / "session-action.sh", "#!/bin/sh\nexit 0\n", 0o755)
    sockets = [unix_socket(run_dir / "hypr" / "sig-test" / ".socket.sock"), unix_socket(run_dir / "wayland-giveup")]
    write(run_dir / "hypr" / "sig-test" / "hyprland.lock", "1\nwayland-giveup\n")
    settings = config_home / "buchhwin-shell" / "settings.json"
    write(settings, json.dumps({"power": {"lockBeforeSleep": True,
                                          "battery": {"lockMinutes": 5, "screenOffMinutes": 5, "suspendMinutes": 15},
                                          "ac": {"lockMinutes": 0, "screenOffMinutes": 0, "suspendMinutes": 0}}}))
    # quickshell: its version answered, never listed, and every start counted;
    # CRASH=1 crashes, EXIT ends it with that status (255: the configuration
    # did not load), else a clean exit.
    write(bin_dir / "quickshell", """#!/usr/bin/env bash
[[ ${1:-} == --version ]] && { echo "Quickshell 0.3.2 (revision test)"; exit 0; }
[[ ${1:-} == list ]] && exit 1
n=$(cat "$COUNT" 2>/dev/null || echo 0); echo $((n+1)) > "$COUNT"
[[ ${CRASH:-0} == 1 ]] && exit 139
[[ -n ${EXIT:-} ]] && exit "$EXIT"
exit 0
""", 0o755)
    write(bin_dir / "hyprctl", '#!/usr/bin/env bash\nprintf "%s\\n" "$*" >> "$HYPRCTL_LOG"\nexit 0\n', 0o755)
    # Its first word swayidle, its arguments those it was given - what
    # start-shell.sh checks before it ends one. The sleep goes with it (a lone
    # `sleep` after -c would be exec'ed and take the command line with it).
    write(bin_dir / "swayidle", """#!/usr/bin/env bash
printf '%s\\n' "$*" >> "$SWAYIDLE_LOG"
exec -a swayidle bash -c 'sleep 30 & trap "kill $!; exit 0" TERM; wait' "$@"
""", 0o755)
    for name in ("pgrep", "pkill"):
        write(bin_dir / name, "#!/bin/sh\nexit 1\n", 0o755)
    write(bin_dir / "busctl", "#!/bin/sh\nprintf 'NAME PID PROCESS USER CONNECTION UNIT SESSION DESCRIPTION\\n'\n", 0o755)
    write(bin_dir / "systemctl", "#!/bin/sh\nexit 0\n", 0o755)

    count, hyprctl_log, swayidle_log = sb / "count", sb / "hyprctl.log", sb / "swayidle.log"
    environment = {key: value for key, value in os.environ.items()
                   if not key.startswith(("HYPRLAND_", "BUCHHWIN_", "MALLOC_", "QS_", "XDG_"))}
    environment.update(PATH="%s:%s" % (bin_dir, os.environ.get("PATH", "/usr/bin:/bin")),
                       XDG_RUNTIME_DIR=str(run_dir), XDG_CONFIG_HOME=str(config_home), XDG_STATE_HOME=str(state_home),
                       XDG_CACHE_HOME=str(sb / "cache"), WAYLAND_DISPLAY="wayland-giveup",
                       HYPRLAND_INSTANCE_SIGNATURE="sig-test", HOME=str(sb), COUNT=str(count),
                       HYPRCTL_LOG=str(hyprctl_log), SWAYIDLE_LOG=str(swayidle_log),
                       BUCHHWIN_RESTART_PAUSE="0.05", BUCHHWIN_REAP_STEPS="10")
    fallback = run_dir / "buchhwin-shell" / "fallback-idle.sig-test"
    log = state_home / "buchhwin-shell" / "quickshell.log"
    started = []

    def start(**extra):
        count.write_text("0")
        env = dict(environment, **extra)
        done = subprocess.run(["bash", str(SCRIPT), str(cfg)], env=env, stdin=subprocess.DEVNULL,
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=120)
        return done.returncode

    def read(path):
        try:
            return path.read_text()
        except OSError:
            return ""

    try:
        # ---- five crashes in a minute ---------------------------------------------
        status = start(CRASH="1")
        check(read(count).strip() == "6", "gives up after five restarts (got %s runs)" % read(count).strip())
        check(status == 139, "and ends with the crash's status (got %d)" % status)
        notices = [line for line in read(hyprctl_log).splitlines() if line.startswith("notify ")]
        check(notices == ["notify 0 1800000 0 buchhwin-shell stopped after 5 crashes in a minute - Super+Ctrl+R starts it again"],
              "the compositor shows the notice, with the key that starts the shell (%s)" % notices)
        program = "'%s/scripts/session-action.sh'" % cfg
        lock = program + " lock"
        # Screen off and suspend as the shell would, each for its power source
        # (the charger's "never" adds nothing).
        check(read(swayidle_log).strip() == "-w before-sleep %s timeout 300 %s timeout 300 %s idle-screen-off battery resume %s screen-on"
              " timeout 900 %s idle-suspend battery" % (lock, lock, program, program, program),
              "the fallback locks before sleep and after the shorter lock timeout, and turns the screen off and"
              " suspends on battery (%s)" % read(swayidle_log).strip())
        pid = int(read(fallback).strip() or 0)
        if pid:
            started.append(pid)
        check(pid > 0 and alive(pid), "the fallback is running and written down (pid %s)" % pid)
        check("started a fallback lock" in read(log) and "not restarting it again" in read(log), "and the log says both")

        # ---- the next start takes it back ------------------------------------------
        hyprctl_log.write_text("")
        start()
        check(read(count).strip() == "1", "the next start starts the shell (got %s runs)" % read(count).strip())
        deadline = time.monotonic() + 5
        while pid and alive(pid) and time.monotonic() < deadline:
            time.sleep(0.05)
        check(pid > 0 and not alive(pid), "and ends the fallback")
        check(not fallback.exists(), "and forgets it")
        check("dismissnotify" in read(hyprctl_log).splitlines(), "and takes the notice off the screen (%s)" % read(hyprctl_log))
        check("ended the fallback lock" in read(log), "and the log says so")

        # ---- a pid that is not the fallback is left alone --------------------------
        stranger = subprocess.Popen(["sleep", "30"])
        started.append(stranger.pid)
        write(fallback, "%d\n" % stranger.pid)
        start()
        check(stranger.poll() is None, "a pid that is not this configuration's swayidle is never ended")
        check(not fallback.exists(), "but the stale file goes")

        # ---- nothing to lock, or a nested session: no fallback ----------------------
        swayidle_log.write_text("")
        nothing = {"lockMinutes": 0, "screenOffMinutes": 0, "suspendMinutes": 0}
        write(settings, json.dumps({"power": {"lockBeforeSleep": False, "battery": nothing, "ac": nothing}}))
        start(CRASH="1")
        check(read(swayidle_log) == "" and not fallback.exists(), "no lock before sleep and no timeout: no fallback")
        write(settings, json.dumps({"power": {"lockBeforeSleep": True}}))
        start(CRASH="1", BUCHHWIN_NESTED="1")
        check(read(swayidle_log) == "", "a nested session gets no fallback (%s)" % read(swayidle_log))
        notices = [line for line in read(hyprctl_log).splitlines() if line.startswith("notify ")]
        check(len(notices) == 2, "but the notice all the same (%s)" % notices)
        write(settings, json.dumps({"power": {"lockBeforeSleep": True, "battery": nothing, "ac": nothing}}))
        swayidle_log.write_text("")
        start(CRASH="1")
        check(read(swayidle_log).strip() == "-w before-sleep %s" % lock, "lock before sleep only (%s)" % read(swayidle_log).strip())
        pid = int(read(fallback).strip() or 0)
        if pid:
            started.append(pid)
        # Nothing set: the shell's defaults (screen off after 5 and 10 minutes,
        # suspend after 15 on battery).
        start()
        write(settings, json.dumps({"power": {"lockBeforeSleep": True}}))
        swayidle_log.write_text("")
        start(CRASH="1")
        defaults = ("-w before-sleep %s timeout 300 %s idle-screen-off battery resume %s screen-on"
                    " timeout 900 %s idle-suspend battery timeout 600 %s idle-screen-off ac resume %s screen-on"
                    % (lock, program, program, program, program, program))
        check(read(swayidle_log).strip() == defaults, "the defaults where nothing is set (%s)" % read(swayidle_log).strip())
        pid = int(read(fallback).strip() or 0)
        if pid:
            started.append(pid)

        # ---- a shell that could not start ------------------------------------------
        # Exit 255 at once (a configuration that does not load): not restarted,
        # but said, with the log's place, and the fallback locks.
        start()
        hyprctl_log.write_text("")
        swayidle_log.write_text("")
        status = start(EXIT="255")
        check(read(count).strip() == "1" and status == 255, "a failed start is not restarted (%s runs, status %d)"
              % (read(count).strip(), status))
        notices = [line for line in read(hyprctl_log).splitlines() if line.startswith("notify ")]
        check(notices == ["notify 0 1800000 0 buchhwin-shell could not start - see ~/state/buchhwin-shell/quickshell.log"
                          " - Super+Ctrl+R starts it again"], "a failed start is shown, once, with its log (%s)" % notices)
        check(read(swayidle_log).strip() == defaults, "and the fallback locks (%s)" % read(swayidle_log).strip())
        pid = int(read(fallback).strip() or 0)
        if pid:
            started.append(pid)
        check(pid > 0 and alive(pid), "the fallback is running (pid %s)" % pid)
        check("could not start (status 255)" in read(log), "and the log says so")
        # The next start takes both back, as after giving up.
        hyprctl_log.write_text("")
        start()
        deadline = time.monotonic() + 5
        while pid and alive(pid) and time.monotonic() < deadline:
            time.sleep(0.05)
        check(pid > 0 and not alive(pid) and "dismissnotify" in read(hyprctl_log).splitlines(),
              "the next start ends the fallback and takes the notice away (%s)" % read(hyprctl_log))
        # Any other error of its own is one too.
        hyprctl_log.write_text("")
        start(EXIT="1")
        check("could not start" in read(hyprctl_log), "status 1 is a failed start too (%s)" % read(hyprctl_log))
        pid = int(read(fallback).strip() or 0)
        if pid:
            started.append(pid)
        start()
        # A clean stop (a reload, a deploy, `quickshell kill`), a SIGTERM's
        # status, or a compositor that is gone: quiet, no fallback.
        for extra, what in ((dict(), "a clean exit"), (dict(EXIT="143"), "a SIGTERM"),
                            (dict(EXIT="255", HYPRLAND_INSTANCE_SIGNATURE="sig-gone"), "a compositor that is gone")):
            hyprctl_log.write_text("")
            swayidle_log.write_text("")
            start(**extra)
            notices = [line for line in read(hyprctl_log).splitlines() if line.startswith("notify ")]
            check(notices == [] and read(swayidle_log) == "", "%s says nothing (%s, %s)" % (what, notices, read(swayidle_log)))
    finally:
        for pid in started:
            try:
                os.kill(pid, signal.SIGTERM)
            except OSError:
                pass
        if "stranger" in globals():
            stranger.wait(timeout=5)
        for holder in sockets:
            holder.close()

if failures:
    for failure in failures:
        print("FAIL", failure)
    print("TESTS FAILED start_shell_giveup_test")
    sys.exit(1)
print("TESTS PASSED start_shell_giveup_test")
