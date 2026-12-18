import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import "Harness.js" as T
import "../../services/updates/UpdatesLogic.js" as U

// UpdatesLogic.unitWatchCommand, the watch over the upgrade terminal's unit and
// the security key's setup (TerminalJob), run against stand-ins: a systemctl
// that is active for as many is-active calls as asked and names a MainPID, a
// waitpid and a sleep that only record. Each case runs in a PATH of the
// stand-ins alone, so the host's systemctl and waitpid are never reached.
ShellRoot {
    id: root
    readonly property string base: Paths.cacheDir + "/unit-watch"
    property int at: 0
    // [name, dir, ACTIVE_CALLS, MAIN_PID]; dir "with" has a waitpid, "without" has none.
    readonly property var cases: [
        ["a main process", "with", 1, "4242"],
        ["no main process (MainPID 0)", "with", 2, "0"],
        ["a main process, no waitpid", "without", 1, "4242"],
        ["a unit that is not running", "with", 0, "4242"]
    ]
    property var results: []

    // The stand-ins, written once: sh linked in, systemctl, sleep and waitpid in shell builtins only.
    Process {
        id: setup
        running: true
        command: ["sh", "-c", "set -e; rm -rf -- \"$1\"; for d in with without; do mkdir -p \"$1/$d\"; "
            + "ln -s \"$(command -v sh)\" \"$1/$d/sh\"; "
            + "printf '%s\\n' '#!/bin/sh' 'echo \"systemctl $*\" >> \"$STUB_DIR/calls\"' 'case \"$*\" in' "
            + "'  *is-active*) n=0; [ -f \"$STUB_DIR/n\" ] && read n < \"$STUB_DIR/n\"; n=$((n + 1)); echo \"$n\" > \"$STUB_DIR/n\"; [ \"$n\" -le \"$ACTIVE_CALLS\" ] ;;' "
            + "'  *MainPID*) echo \"$MAIN_PID\" ;;' 'esac' > \"$1/$d/systemctl\"; "
            + "printf '%s\\n' '#!/bin/sh' 'echo \"sleep $*\" >> \"$STUB_DIR/calls\"' > \"$1/$d/sleep\"; chmod +x \"$1/$d/systemctl\" \"$1/$d/sleep\"; done; "
            + "printf '%s\\n' '#!/bin/sh' 'echo \"waitpid $*\" >> \"$STUB_DIR/calls\"' > \"$1/with/waitpid\"; chmod +x \"$1/with/waitpid\"",
            "sh", root.base]
        onExited: code => {
            T.eq(code, 0, "the stand-ins are in place")
            root.next()
        }
    }

    Process {
        id: watch
        stdout: StdioCollector {
            onStreamFinished: {
                root.results = root.results.concat([text])
                root.next()
            }
        }
    }

    function next() {
        if (at >= cases.length) return check()
        const [, dir, activeCalls, mainPid] = cases[at++]
        const stubs = base + "/" + dir
        const command = U.unitWatchCommand("buchhwin-upgrade")
        // Its own script through the stand-ins' sh, then what it called.
        watch.command = ["sh", "-c", "rm -f -- \"$1/calls\" \"$1/n\"; d=$1; shift; \"$@\"; echo \"exit $?\"; cat -- \"$d/calls\"", "sh", stubs,
                         "env", "-i", "PATH=" + stubs, "STUB_DIR=" + stubs, "ACTIVE_CALLS=" + activeCalls, "MAIN_PID=" + mainPid,
                         stubs + "/" + command[0]].concat(command.slice(1))
        watch.running = true
    }

    function check() {
        const lines = results.map(text => text.trim().split("\n"))
        const isActive = "systemctl --user -q is-active buchhwin-upgrade"
        const show = "systemctl --user show -p MainPID --value buchhwin-upgrade"
        T.eq(lines[0], ["active", "exit 0", isActive, show, "waitpid -e 4242", isActive],
             "a main process: 'active' once, then waitpid on it, and the check after it finds the unit gone")
        T.eq(lines[1], ["active", "exit 0", isActive, show, isActive, "sleep 2", isActive],
             "MainPID 0: no waitpid, the 2 s check runs until the unit is gone")
        T.eq(lines[2], ["active", "exit 0", isActive, show, isActive],
             "no waitpid on the machine: the check alone")
        T.eq(lines[3], ["exit 0", isActive], "a unit that is not running: nothing said, nothing waited for")
        T.finish("UnitWatchTest")
    }
}
