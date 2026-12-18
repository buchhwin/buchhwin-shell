#!/usr/bin/env bash
set -euo pipefail

# Run one tests/qml/*Test.qml file in an offscreen, sandboxed Quickshell
# instance. Tests print "TESTS PASSED" or "TESTS FAILED" through console.info;
# Quickshell cannot exit itself, so the runner stops it once a marker appears.
test_file=$(readlink -f -- "$1")
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/buchhwin-qmltest.XXXXXX")
run_dir="$sandbox/run"
trap 'rm -rf -- "$sandbox" "$run_dir"' EXIT
output="$sandbox/output.log"

# Quickshell only loads files below the config root, so tests run from a copy
# of the repository with the test file placed at its root. Only what Git would
# commit (tracked and new files, not ignored ones): no agent worktrees, local
# handouts or caches in every sandbox. Without Git, those are left out by name.
project_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)
root="$sandbox/root"
mkdir -p "$root"
if [[ $(git -C "$project_dir" rev-parse --show-toplevel 2>/dev/null) == "$project_dir" ]]; then
  # A tracked file deleted in the work tree is still listed: tar would refuse it.
  git -C "$project_dir" ls-files -z -co --exclude-standard \
    | (cd -- "$project_dir" && while IFS= read -r -d '' file; do
        [[ -e $file || -L $file ]] && printf '%s\0' "$file"; done) \
    | tar -C "$project_dir" --null -T - -cf - | tar -C "$root" -xf -
else
  tar -C "$project_dir" --exclude=.git --exclude=.claude --exclude=.cache --exclude=docs \
    --exclude=__pycache__ -cf - . | tar -C "$root" -xf -
fi
sed -e 's#"\.\./\.\./#"#g' -e 's#"\.\./fixtures/#"tests/fixtures/#g' -e 's#"Harness\.js"#"tests/qml/Harness.js"#g' \
  "$test_file" > "$root/__test__.qml"

# Without the session's compositor and shell: a service a test pulls in would
# reach the live Hyprland through the signature (DisplayService's write paths
# are one condition away from its read). BUCHHWIN_SHELL_PATH is the session
# shell's own path.
# A runtime directory of its own too: Quickshell leaves an instance directory
# per start in $XDG_RUNTIME_DIR/quickshell until logout, and the session's
# PipeWire socket stays out of reach. Its IPC socket must fit the 108-byte
# limit (by-id/<id>/ipc.sock adds ~40), so a long TMPDIR gets one in /tmp.
# Nor the session's bus: NotificationService would queue for the
# notification name there. Nor the system bus: pages and services would build
# from this machine's NetworkManager, BlueZ and UPower, which CI has not, and a
# write call would reach them. The addresses name sockets that never exist.
if (( ${#run_dir} > 64 )); then
  run_dir=$(mktemp -d /tmp/buchhwin-qmlrun.XXXXXX)
else
  mkdir -m 700 "$run_dir"
fi
env -u WAYLAND_DISPLAY -u DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u BUCHHWIN_SHELL_PATH QT_QPA_PLATFORM=offscreen \
  XDG_CONFIG_HOME="$sandbox/config" XDG_STATE_HOME="$sandbox/state" \
  XDG_CACHE_HOME="$sandbox/cache" XDG_RUNTIME_DIR="$run_dir" \
  DBUS_SESSION_BUS_ADDRESS="unix:path=$sandbox/no-bus" DBUS_SYSTEM_BUS_ADDRESS="unix:path=$sandbox/no-system-bus" \
  quickshell -p "$root/__test__.qml" >"$output" 2>&1 &
pid=$!

# A test fails on the Qt complaints the smoke test reads from the session log
# (binding loop, recursive rearrange): a defect even if every assertion passed.
# They are read before and again after PASSED has settled: most tests finish in
# Component.onCompleted, so a warning can share PASSED's poll or land just after.
# A plain Error or RangeError thrown in a test's code too, in the engine's form
# "file.qml[line:col]: Error: ...": a stepped test moves on after a throw and
# skips the rest of its step. Not a helper's "stderr: Error: ..." line.
failures='TESTS FAILED|TypeError|ReferenceError|SyntaxError|\]: (Range|URI|Eval)?Error: |is not a type|failed to load|Binding loop|recursive rearrange|Unable to assign|Cannot assign'
# About 15 s; BUCHHWIN_QML_TEST_POLLS (tenths of a second) only for the
# runner's own test of a hanging one.
status=2
for (( poll = 0; poll < ${BUCHHWIN_QML_TEST_POLLS:-150}; poll++ )); do
  if grep -qE "$failures" "$output"; then status=1; sleep 0.2; break; fi
  if grep -q 'TESTS PASSED' "$output" || ! kill -0 "$pid" 2>/dev/null; then
    sleep 0.3
    if grep -qE "$failures" "$output" || ! grep -q 'TESTS PASSED' "$output"; then status=1; else status=0; fi
    break
  fi
  sleep 0.1
done
kill "$pid" 2>/dev/null || true
wait "$pid" 2>/dev/null || true

# ERROR too: a test that does not load prints "ERROR: Failed to load
# configuration" and a "caused by" line under it.
sed -E 's/\x1b\[[0-9;]*m//g' "$output" | grep -E 'FAIL|TESTS|SKIPPED|Error|ERROR|caused by|WARN|Binding loop|recursive rearrange|Unable to assign|Cannot assign' || true
if [[ $status -eq 2 ]]; then
  printf 'Timed out: %s\n' "$test_file" >&2
fi
exit "$status"
