#!/usr/bin/env bash
set -euo pipefail

# scripts/lib/nested-guard.sh's nested_guard, the one barrier between the
# nested input tools (scripts/nested-keys, scripts/nested-pointer) and the real
# session: against a sandboxed nested directory, a stub hyprctl and two sleeps
# standing in for the compositor, each refusal returns 1 with its reason and
# only the full match returns 0. Nothing here reaches the host's Hyprland.
project_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)
command -v jq >/dev/null 2>&1 || { printf 'nested-guard test: jq is not installed\n'; exit 77; }
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/buchhwin-nestedguard.XXXXXX")
nested_pid="" plain_pid=""
cleanup() {
  kill $nested_pid $plain_pid 2>/dev/null || true
  rm -rf -- "$sandbox"
}
trap cleanup EXIT
failures=0
check() {
  if eval "$2"; then :; else printf 'FAIL nested-guard: %s\n' "$1"; failures=$((failures + 1)); fi
}

bin="$sandbox/bin"
mkdir -p "$bin"
# hyprctl answers from the environment: $FAKE_INSTANCES and $FAKE_MONITORS.
cat > "$bin/hyprctl" <<'EOF'
#!/bin/sh
case "$*" in
  "-j instances") printf '%s\n' "${FAKE_INSTANCES:-[]}" ;;
  "-j monitors") printf '%s\n' "${FAKE_MONITORS:-[]}" ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$bin/hyprctl"

# The compositor stand-ins: one started as nested-session.sh starts Hyprland,
# one with the variable set to something else (a reused pid).
env BUCHHWIN_NESTED=1 sleep 300 & nested_pid=$!
env BUCHHWIN_NESTED=0 sleep 300 & plain_pid=$!
dead_pid=$(bash -c 'echo $$')

base="$sandbox/nested"
mkdir -p "$base"
printf 'nested-sig\n' > "$base/instance"
printf 'wayland-9\n' > "$base/wayland-display"
printf '%s\n' "$nested_pid" > "$base/hyprland.pid"
instances() { printf '[{"instance":"%s","wl_socket":"%s","pid":%s}]' "$1" "$2" "$3"; }

# guard SIGNATURE DISPLAY [VAR=VALUE ...]: nested_guard in a clean environment
# with the stubs first in PATH; its status, then its message in $sandbox/err.
guard() {
  local signature=$1 display=$2 status=0
  shift 2
  env -i PATH="$bin:/usr/bin:/bin" HOME="$sandbox" XDG_RUNTIME_DIR="$sandbox" BUCHHWIN_NESTED_DIR="$base" \
    HYPRLAND_INSTANCE_SIGNATURE="$signature" WAYLAND_DISPLAY="$display" \
    FAKE_INSTANCES="$(instances nested-sig wayland-9 "$nested_pid")" \
    FAKE_MONITORS='[{"name":"BUCHTEST"}]' "$@" \
    bash -c 'set -euo pipefail; source "$1"; nested_guard' _ "$project_dir/scripts/lib/nested-guard.sh" \
    2>"$sandbox/err" || status=$?
  printf '%s' "$status"
}
said() { grep -q -- "$1" "$sandbox/err"; }

check "the nested session itself passes" '[[ $(guard nested-sig wayland-9) == 0 ]]'
check "the real session's signature is refused" '[[ $(guard real-sig wayland-9) == 1 ]] && said "HYPRLAND_INSTANCE_SIGNATURE is not the nested one"'
check "the real session's display is refused" '[[ $(guard nested-sig wayland-1) == 1 ]] && said "WAYLAND_DISPLAY is not the nested one"'
check "no signature at all is refused" '[[ $(guard "" wayland-9) == 1 ]] && said "HYPRLAND_INSTANCE_SIGNATURE"'
check "a compositor that does not list the nested instance is refused" \
  '[[ $(guard nested-sig wayland-9 FAKE_INSTANCES="$(instances real-sig wayland-1 1)") == 1 ]] && said "hyprctl does not list the nested instance"'
check "an instance under another pid is refused" \
  '[[ $(guard nested-sig wayland-9 FAKE_INSTANCES="$(instances nested-sig wayland-9 1)") == 1 ]] && said "hyprctl does not list"'
check "a session without the test output is refused" \
  '[[ $(guard nested-sig wayland-9 FAKE_MONITORS="[{\"name\":\"eDP-1\"}]") == 1 ]] && said "output BUCHTEST is missing"'

printf '%s\n' "$plain_pid" > "$base/hyprland.pid"
check "a pid whose process has BUCHHWIN_NESTED other than 1 is refused" \
  '[[ $(guard nested-sig wayland-9 FAKE_INSTANCES="$(instances nested-sig wayland-9 "$plain_pid")") == 1 ]] && said "is not a nested buchhwin Hyprland"'
printf '%s\n' "$dead_pid" > "$base/hyprland.pid"
check "a compositor that is gone is refused" '[[ $(guard nested-sig wayland-9) == 1 ]] && said "is not running"'
printf 'not-a-pid\n' > "$base/hyprland.pid"
check "a pid file without a pid is refused" '[[ $(guard nested-sig wayland-9) == 1 ]] && said "is not running"'
rm -f -- "$base/hyprland.pid"
check "a nested directory without its files is refused" '[[ $(guard nested-sig wayland-9) == 1 ]] && said "no nested session files"'

if (( failures )); then
  printf 'nested-guard: %d check(s) failed\n' "$failures" >&2
  exit 1
fi
printf 'nested-guard: ok\n'
