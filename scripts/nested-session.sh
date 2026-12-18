#!/usr/bin/env bash
set -euo pipefail

# Start a disposable nested Hyprland with this repository's shell for visual
# and IPC tests from another Wayland session. It never runs session-init.sh (the
# shell starts through start-shell.sh directly) and uses sandboxed XDG
# config/state/cache directories, so the real layout, settings and systemd user
# session stay untouched.
#
#   scripts/nested-session.sh start [WIDTHxHEIGHT] [SCALE]   prints env lines
#   scripts/nested-session.sh stop
# BUCHHWIN_NESTED_FRESH=1 starts from an empty sandbox (see below). It runs
# hypr/hyprland.lua, which reads the nested settings from the environment.

project_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)
# In this user's runtime directory, not a fixed /tmp name anyone could pre-create.
base=${BUCHHWIN_NESTED_DIR:-"${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/buchhwin-nested"}

# The only process this ever kills is a Hyprland started here: the pid in the
# file may have been reused, and only the nested compositor's environment says
# BUCHHWIN_NESTED=1 (as scripts/lib/nested-guard.sh checks).
# Once it is gone, what of the sandbox still runs goes too (a shell killed with
# its compositor leaves its helpers under PID 1). A sandbox process has
# BUCHHWIN_NESTED=1, this sandbox's XDG_CONFIG_HOME and BUCHHWIN_NESTED_MODE; the
# last is set on the compositor alone, so terminals that export the first two
# are not taken. Three greps over every environ at once: per-process it was slow.
sandbox_pids() {
  local files file pid
  # grep exits 2 for other users' environ files: the list is kept anyway.
  files=$(grep -lzx 'BUCHHWIN_NESTED=1' /proc/[0-9]*/environ 2>/dev/null \
            | xargs -r grep -lzxF "XDG_CONFIG_HOME=$base/config" 2>/dev/null \
            | xargs -r grep -lz '^BUCHHWIN_NESTED_MODE=' 2>/dev/null) || true
  for file in $files; do
    pid=${file#/proc/}; pid=${pid%/environ}
    [[ $pid =~ ^[0-9]+$ && -O $file ]] && printf '%s\n' "$pid"
  done
  return 0
}
# Whether the process still runs: a zombie keeps its /proc entry and passes
# `kill -0` (for good under an init that never reaps, a CI container).
process_running() {
  local stat
  { stat=$(<"/proc/$1/stat"); } 2>/dev/null || return 1
  stat=${stat##*) }
  [[ ${stat%% *} != [ZX] ]]
}
# Quickshell's instance directories (tmpfs) for the given pids, by their by-pid
# link: a shell killed with its compositor never removes its own.
quickshell_dirs() {
  local pid target root=${XDG_RUNTIME_DIR:-}/quickshell
  [[ -n ${XDG_RUNTIME_DIR:-} ]] || return 0
  for pid in "$@"; do
    target=$(readlink -- "$root/by-pid/$pid" 2>/dev/null) || continue
    [[ $target == "$root/by-id/"* && ${target##*/} =~ ^[a-z0-9]+$ ]] && printf '%s %s\n' "$pid" "$target"
  done
  return 0
}
# Removes those of the dirs whose process is gone, and the links to them.
remove_quickshell_dirs() {
  local pid dir link root=${XDG_RUNTIME_DIR:-}/quickshell
  while read -r pid dir; do
    [[ -n $pid ]] && ! process_running "$pid" || continue
    rm -rf -- "$dir"
    rm -f -- "$root/by-pid/$pid"
    for link in "$root"/by-shell/*/"${dir##*/}"; do
      if [[ -L $link ]]; then rm -f -- "$link"; fi
    done
  done <<<"$1"
  return 0
}
stop_nested() {
  local pid leftovers environment="" signature="" hypr_dir="" shells="" notch_signature=""
  if [[ -r "$base/hyprland.pid" ]]; then
    pid=$(<"$base/hyprland.pid")
    # Captured, then searched (SIGPIPE under pipefail).
    if [[ $pid =~ ^[0-9]+$ ]]; then
      environment=$({ tr '\0' '\n' <"/proc/$pid/environ"; } 2>/dev/null) || environment=""
    fi
    if [[ $pid =~ ^[0-9]+$ ]] && grep -qx 'BUCHHWIN_NESTED=1' <<<"$environment"; then
      # Its directory under $XDG_RUNTIME_DIR/hypr stays behind too; only the one whose
      # lock file names this compositor is touched.
      [[ -r $base/instance ]] && signature=$(<"$base/instance")
      if [[ $signature =~ ^[A-Za-z0-9_]+$ && -n ${XDG_RUNTIME_DIR:-} ]] \
         && [[ $(sed -n 1p "$XDG_RUNTIME_DIR/hypr/$signature/hyprland.lock" 2>/dev/null) == "$pid" ]]; then
        hypr_dir="$XDG_RUNTIME_DIR/hypr/$signature"
        # The notch's drag files of its shell (NotchService rectsPath, dragSignalPath),
        # one pair per signature, which nothing else removes before the logout.
        notch_signature=$signature
      fi
      # shellcheck disable=SC2046 # one pid per word
      shells=$(quickshell_dirs $(sandbox_pids))
      kill "$pid" 2>/dev/null || true
      for _ in {1..60}; do process_running "$pid" || break; sleep 0.05; done
      # Gone with its lock file: its log is kept in the sandbox, the rest goes.
      if [[ -n $hypr_dir ]] && ! process_running "$pid" && [[ ! -e $hypr_dir/hyprland.lock ]]; then
        if [[ -f $hypr_dir/hyprland.log ]]; then cp -f -- "$hypr_dir/hyprland.log" "$base/hyprland-instance.log" 2>/dev/null || true; fi
        rm -f -- "$hypr_dir/hyprland.log" "$hypr_dir/.socket.sock" "$hypr_dir/.socket2.sock"
        rmdir -- "$hypr_dir" 2>/dev/null || true
      fi
    elif [[ $pid =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
      printf 'nested-session: pid %s is not a nested Hyprland; not killed\n' "$pid" >&2
    fi
    rm -f -- "$base/hyprland.pid"
  fi
  leftovers=$(sandbox_pids | grep -vx "$$" || true)
  if [[ -n $leftovers ]]; then
    # shellcheck disable=SC2086 # one pid per word
    shells+=${shells:+$'\n'}$(quickshell_dirs $leftovers)
    # shellcheck disable=SC2086 # one pid per word
    kill $leftovers 2>/dev/null || true
  fi
  # The shells go with their compositor or the kill above a moment later; their
  # directories once they have.
  if [[ -n $shells ]]; then
    for _ in {1..20}; do
      remove_quickshell_dirs "$shells"
      # shellcheck disable=SC2046 # one pid per word
      [[ -z $(quickshell_dirs $(cut -d' ' -f1 <<<"$shells")) ]] && break
      sleep 0.05
    done
  fi
  # Once its shell is gone, which writes them.
  if [[ -n $notch_signature ]]; then
    rm -f -- "$XDG_RUNTIME_DIR/buchhwin-shell/notch-rects-$notch_signature" \
      "$XDG_RUNTIME_DIR/buchhwin-shell/notch-drag-$notch_signature"
  fi
  rm -f -- "$base/instance" "$base/wayland-display"
}

case "${1:-start}" in
  stop)
    stop_nested
    exit 0
    ;;
  start) ;;
  *)
    printf 'Usage: %s start [WIDTHxHEIGHT] [SCALE] | stop\n' "$0" >&2
    exit 2
    ;;
esac

if [[ -z "${WAYLAND_DISPLAY:-}" ]]; then
  printf 'nested-session: a parent Wayland session is required\n' >&2
  exit 1
fi
runtime_dir=${XDG_RUNTIME_DIR:?nested-session: XDG_RUNTIME_DIR is not set}

resolution=${2:-1920x1200}
scale=${3:-1}
stop_nested
# shellcheck disable=SC2174 # only the leaf needs the mode; its owner is checked next
mkdir -p -m 700 -- "$base"
if [[ ! -O $base || -L $base ]]; then
  printf 'nested-session: %s is not a directory of this user; not using it\n' "$base" >&2
  exit 1
fi
# BUCHHWIN_NESTED_FRESH=1 starts from an empty sandbox: config, state and cache
# outlive the session and would carry one run's leftovers into the next. Only a
# sandbox this script built (its hyprland.log is there) and nothing of it runs;
# else it is kept, and said. settings.json is seeded before the start, so a run
# is no first start.
if [[ ${BUCHHWIN_NESTED_FRESH:-0} == 1 ]]; then
  fresh=1
  if [[ -f $base/hyprland.log ]]; then
    # stop_nested has just sent them TERM.
    running=""
    for _ in {1..10}; do
      running=$(sandbox_pids | grep -vx "$$" || true)
      [[ -z $running ]] && break
      sleep 0.2
    done
    if [[ -n $running ]]; then
      printf 'nested-session: processes of %s still run (%s); keeping its state\n' "$base" "$(tr '\n' ' ' <<<"$running")" >&2
      fresh=0
    else
      rm -rf -- "$base/config" "$base/state" "$base/cache"
    fi
  fi
  if (( fresh )) && [[ ! -e $base/config/buchhwin-shell/settings.json ]]; then
    mkdir -p -- "$base/config/buchhwin-shell"
    printf '{ "configVersion": 1 }\n' > "$base/config/buchhwin-shell/settings.json"
  fi
fi
mkdir -p -- "$base/config" "$base/state" "$base/cache"
# Never share the host's Akonadi configuration: a sandboxed akonadi_control
# corrupted the host's agentsrc. Nested sessions use the synthetic `calendar
# preview` data. Links left by older runs are removed.
if [[ -L "$base/config/akonadi" ]]; then
  rm -f -- "$base/config/akonadi"
fi

# hyprland.lua's nested branch places BUCHTEST in the config, so it survives
# `hyprctl reload`.
config_file="$project_dir/hypr/hyprland.lua"
BUCHHWIN_NESTED=1 BUCHHWIN_NESTED_MODE="$resolution" BUCHHWIN_NESTED_SCALE="$scale" BUCHHWIN_SHELL_PATH="$project_dir" \
XDG_CONFIG_HOME="$base/config" XDG_STATE_HOME="$base/state" XDG_CACHE_HOME="$base/cache" \
  Hyprland --config "$config_file" >"$base/hyprland.log" 2>&1 &
hyprland_pid=$!
printf '%s\n' "$hyprland_pid" > "$base/hyprland.pid"

# The instance is the one `hyprctl instances` lists with this pid; a wrong guess
# would send every later call to somebody else's compositor.
signature=""
for _ in {1..100}; do
  signature=$(hyprctl -j instances 2>/dev/null \
    | jq -r --argjson p "$hyprland_pid" '[.[] | select(.pid == $p) | .instance][0] // empty' 2>/dev/null || true)
  [[ -n "$signature" && -S "$runtime_dir/hypr/$signature/.socket.sock" ]] && break
  signature=""
  sleep 0.1
done
if [[ -z "$signature" ]]; then
  printf 'nested-session: Hyprland (pid %s) did not come up; see %s\n' "$hyprland_pid" "$base/hyprland.log" >&2
  stop_nested
  exit 1
fi

display=""
for _ in {1..50}; do
  display=$(HYPRLAND_INSTANCE_SIGNATURE=$signature hyprctl -j instances 2>/dev/null \
    | jq -r --arg s "$signature" '.[] | select(.instance == $s) | .wl_socket' 2>/dev/null || true)
  [[ -n "$display" ]] && break
  sleep 0.1
done
# An empty wayland-display file is worse than no session: every guarded tool
# would refuse while the compositor keeps running.
if [[ -z "$display" ]]; then
  printf 'nested-session: instance %s reports no Wayland socket; stopping it; see %s\n' "$signature" "$base/hyprland.log" >&2
  stop_nested
  exit 1
fi

# A headless output renders independently of the parent window, so
# screenshots work even when the nested window is hidden. It also gives the
# shell a second monitor to lay out.
output=""
if HYPRLAND_INSTANCE_SIGNATURE=$signature hyprctl output create headless BUCHTEST >/dev/null 2>&1; then
  output=BUCHTEST
  HYPRLAND_INSTANCE_SIGNATURE=$signature hyprctl eval "hl.monitor({ output = \"BUCHTEST\", mode = \"${resolution}@60\", position = \"4000x0\", scale = ${scale} })" >/dev/null
  HYPRLAND_INSTANCE_SIGNATURE=$signature hyprctl dispatch 'hl.dsp.focus({ monitor = "BUCHTEST" })' >/dev/null
  HYPRLAND_INSTANCE_SIGNATURE=$signature hyprctl dispatch 'hl.dsp.cursor.move({ x = 4960, y = 600 })' >/dev/null
fi

# Read by scripts/lib/nested-guard.sh to recognise this nested session.
printf '%s\n' "$signature" > "$base/instance"
printf '%s\n' "$display" > "$base/wayland-display"
printf 'HYPRLAND_INSTANCE_SIGNATURE=%s\n' "$signature"
printf 'NESTED_OUTPUT=%s\n' "$output"
printf 'NESTED_WAYLAND_DISPLAY=%s\n' "$display"
# The pair to export together: reload-shell.sh and stop-shell.sh refuse a
# nested signature with the session's display (or the other way round).
printf 'WAYLAND_DISPLAY=%s\n' "$display"
printf 'NESTED_DIR=%s\n' "$base"
# The rest of what a terminal needs to act on the nested session, all meant to be
# exported: a shell reloaded from there is nested, on the sandbox's XDG dirs and
# of this checkout, and reload/stop/deploy of the installed shell are refused.
# BUCHHWIN_NESTED_MODE is left out on purpose (it marks the compositor's children).
printf 'BUCHHWIN_NESTED=1\n'
printf 'BUCHHWIN_NESTED_DIR=%s\n' "$base"
printf 'XDG_CONFIG_HOME=%s\n' "$base/config"
printf 'XDG_STATE_HOME=%s\n' "$base/state"
printf 'XDG_CACHE_HOME=%s\n' "$base/cache"
printf 'BUCHHWIN_SHELL_PATH=%s\n' "$project_dir"
