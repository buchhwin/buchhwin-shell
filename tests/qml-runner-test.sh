#!/usr/bin/env bash
# tests/run-qml-test.sh itself, on throwaway tests: a clean one, a binding
# loop while loading, a TypeError and a thrown Error 100 ms after PASSED, a
# failing assertion, a test that asserts nothing, one that never finishes and
# one that does not load, a long TMPDIR, and probes that the session's
# Hyprland signature, the caller's runtime directory and the caller's session
# and system buses stay out of reach.
set -uo pipefail
project_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)
command -v quickshell >/dev/null 2>&1 || { printf 'qml runner test: quickshell is not installed\n'; exit 77; }
sb=$(mktemp -d "${TMPDIR:-/tmp}/buchhwin-runnertest.XXXXXX")
trap 'rm -rf -- "$sb"' EXIT
failures=0

probe() {
  local name=$1 body=$2 assertion=${3:-true}
  cat > "$sb/${name}Test.qml" <<EOF
import Quickshell
import QtQuick
import "Harness.js" as T

ShellRoot {
$body
    Component.onCompleted: {
        T.ok($assertion, "$name")
        T.finish("$name")
    }
}
EOF
}
# A test file written out whole, for the probes the template cannot make.
raw() { cat > "$sb/${1}Test.qml"; }
expect() {
  local name=$1 want=$2 what=$3 rc=0
  "$project_dir/tests/run-qml-test.sh" "$sb/${name}Test.qml" >"$sb/$name.log" 2>&1 || rc=$?
  if [[ $rc -ne $want ]]; then
    printf 'FAIL qml runner: %s (exit %s, want %s)\n' "$what" "$rc" "$want"
    sed 's/^/    /' "$sb/$name.log"
    failures=$((failures + 1))
  fi
}

probe Clean ''
probe Loop '    Item { property int a: b + 1; property int b: a + 1 }'
probe Late '    Timer { interval: 100; running: true; onTriggered: { const gone = null; console.log(gone.length) } }'
# The session's Hyprland signature and shell path stay outside: a service a
# test pulls in would reach the live compositor through them.
probe Session '' '!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") && !Quickshell.env("BUCHHWIN_SHELL_PATH")'
# Not in the caller's runtime directory: Quickshell leaves an instance
# directory there for every start, in the user's tmpfs until logout.
mkdir -m 700 "$sb/caller-run"
probe Runtime '' 'Quickshell.env("XDG_RUNTIME_DIR").length > 0 && Quickshell.env("XDG_RUNTIME_DIR") !== "'"$sb/caller-run"'"'
# Nor the caller's session bus: NotificationService would queue for the
# notification name there.
probe Bus '' 'Quickshell.env("DBUS_SESSION_BUS_ADDRESS") !== "unix:path=/nonexistent/caller-bus"'
# Nor the system bus: pages would build from this machine's NetworkManager and
# BlueZ, which CI has not.
probe SystemBus '' 'Quickshell.env("DBUS_SYSTEM_BUS_ADDRESS").length > 0 && Quickshell.env("DBUS_SYSTEM_BUS_ADDRESS") !== "unix:path=/nonexistent/caller-system-bus"'
probe Failing '' 'false'
probe Thrown '    Timer { interval: 100; running: true; onTriggered: { throw new Error("invalid window address") } }'
raw Empty <<'QML'
import Quickshell
import QtQuick
import "Harness.js" as T

ShellRoot {
    Component.onCompleted: {
        for (const row of []) T.ok(row, "never reached")
        T.finish("Empty")
    }
}
QML
raw Hang <<'QML'
import Quickshell
import QtQuick

ShellRoot {}
QML
raw Broken <<'QML'
import Quickshell
import QtQuick

ShellRoot {
    Item { width: }
}
QML

expect Clean 0 "a clean test passes"
expect Loop 1 "a binding loop next to PASSED fails the test"
expect Late 1 "a TypeError right after PASSED fails the test"
HYPRLAND_INSTANCE_SIGNATURE=runner-probe BUCHHWIN_SHELL_PATH=/nowhere \
  expect Session 0 "the session's signature and shell path do not reach a test"
XDG_RUNTIME_DIR="$sb/caller-run" expect Runtime 0 "a test runs in a runtime directory of its own"
DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent/caller-bus expect Bus 0 "a test does not reach the caller's session bus"
DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent/caller-system-bus expect SystemBus 0 "a test does not reach the system bus"
expect Failing 1 "a failing assertion fails the test"
expect Thrown 1 "an Error thrown in a test's code after PASSED fails the test"
expect Empty 1 "a test that asserted nothing fails"
expect Broken 1 "a test that does not load fails"
# Never finishes: a timeout (2), on a short budget so the suite does not wait 15 s.
BUCHHWIN_QML_TEST_POLLS=20 expect Hang 2 "a test that never finishes times out"
# A TMPDIR too long for the IPC socket: the runtime directory moves to /tmp.
long_tmp="$sb/$(printf 'a%.0s' {1..70})"
mkdir -p "$long_tmp"
TMPDIR=$long_tmp expect Clean 0 "a clean test passes under a long TMPDIR"
if [[ -n $(ls -A "$sb/caller-run" 2>/dev/null) ]]; then
  printf "FAIL qml runner: a test left something in the caller's runtime directory: %s\n" "$(ls -A "$sb/caller-run")"
  failures=$((failures + 1))
fi

if (( failures )); then printf 'TESTS FAILED qml runner (%d failed)\n' "$failures"; exit 1; fi
printf 'TESTS PASSED qml runner\n'
