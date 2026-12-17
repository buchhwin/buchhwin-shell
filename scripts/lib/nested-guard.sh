# shellcheck shell=bash
# Refuse to act unless the environment points at a nested Hyprland started by
# scripts/nested-session.sh (same BUCHHWIN_NESTED_DIR). Tools that inject input
# source this file and call nested_guard first, so they can never click or type
# in the user's real session. Source this file.

# True when the caller's environment points at a nested session started by
# scripts/nested-session.sh. Quiet and without hyprctl or jq: for scripts that
# must refuse to touch the real session (nested_guard is the strict check for
# tools that drive the nested one). The testing recipe's exports make this easy
# to be in by accident.
nested_environment() {
  local base=${BUCHHWIN_NESTED_DIR:-"${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/buchhwin-nested"}
  local pid
  if [[ ${BUCHHWIN_NESTED:-0} == 1 ]]; then
    return 0
  fi
  # Files of a nested Hyprland that is gone are stale: a later real session can get
  # the same wayland-N.
  if [[ -r $base/hyprland.pid ]]; then
    pid=$(<"$base/hyprland.pid")
    # /proc rather than kill -0, which fails for another user's process (EPERM).
    if [[ ! $pid =~ ^[0-9]+$ || ! -d /proc/$pid ]]; then
      return 1
    fi
  fi
  if [[ -r $base/wayland-display && -n ${WAYLAND_DISPLAY:-} ]] \
     && [[ ${WAYLAND_DISPLAY} == "$(<"$base/wayland-display")" ]]; then
    return 0
  fi
  if [[ -r $base/instance && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] \
     && [[ ${HYPRLAND_INSTANCE_SIGNATURE} == "$(<"$base/instance")" ]]; then
    return 0
  fi
  return 1
}

# True when the environment is half a nested session's: the nested signature
# with another display or the reverse. reload-shell.sh and stop-shell.sh refuse
# it (quickshell finds instances by display, so a reload would start a second
# shell on the user's screen). Stale files say nothing.
nested_mixed_environment() {
  local base=${BUCHHWIN_NESTED_DIR:-"${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/buchhwin-nested"} pid
  local nested_signature=0 nested_display=0
  [[ -r $base/instance && -r $base/wayland-display ]] || return 1
  if [[ -r $base/hyprland.pid ]]; then
    pid=$(<"$base/hyprland.pid")
    [[ $pid =~ ^[0-9]+$ && -d /proc/$pid ]] || return 1
  fi
  if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} && $HYPRLAND_INSTANCE_SIGNATURE == "$(<"$base/instance")" ]]; then
    nested_signature=1
  fi
  if [[ -n ${WAYLAND_DISPLAY:-} && $WAYLAND_DISPLAY == "$(<"$base/wayland-display")" ]]; then
    nested_display=1
  fi
  (( nested_signature != nested_display ))
}

# True when the caller's XDG config, state and cache dirs are the sandbox's; a
# nested shell with any others would use the user's own settings and log.
nested_sandbox_dirs() {
  local base=${BUCHHWIN_NESTED_DIR:-"${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/buchhwin-nested"}
  [[ ${XDG_CONFIG_HOME:-} == "$base/config" && ${XDG_STATE_HOME:-} == "$base/state" \
     && ${XDG_CACHE_HOME:-} == "$base/cache" ]]
}

# Prints the signature of the Hyprland session a shell started from here would
# belong to, or fails: the caller's own if its socket exists, else the one
# instance hyprctl lists if it runs on the caller's display. Two instances are a
# nested session beside the real one: no guess. The same rule start-shell.sh
# applies; reload-shell.sh and reload.sh ask first, so a run from Plasma restarts
# nothing. A live socket is not enough: Hyprland's lock file must name the
# caller's display (a Hyprland on another VT hands its signature to Plasma
# terminals). No lock file or no second line says nothing.
hyprland_session() {
  local runtime=${XDG_RUNTIME_DIR:-/run/user/$(id -u)} signature=${HYPRLAND_INSTANCE_SIGNATURE:-} listed socket
  if [[ -z $signature ]]; then
    command -v hyprctl >/dev/null 2>&1 || return 1
    listed=$(hyprctl instances 2>/dev/null) || listed=""
    [[ $(grep -c '^instance ' <<<"$listed") == 1 ]] || return 1
    socket=$(sed -n 's/^[[:space:]]*wl socket: *//p' <<<"$listed" | head -n1) || socket=""
    [[ -z ${WAYLAND_DISPLAY:-} || -z $socket || $socket == "$WAYLAND_DISPLAY" ]] || return 1
    signature=$(sed -n 's/^instance \(.*\):$/\1/p' <<<"$listed" | head -n1) || signature=""
  fi
  [[ -n $signature && -S $runtime/hypr/$signature/.socket.sock ]] || return 1
  socket=$(sed -n 2p "$runtime/hypr/$signature/hyprland.lock" 2>/dev/null) || socket=""
  [[ -z ${WAYLAND_DISPLAY:-} || -z $socket || $socket == "$WAYLAND_DISPLAY" ]] || return 1
  printf '%s\n' "$signature"
}

nested_guard_fail() {
  printf 'nested-guard: %s; refusing (start scripts/nested-session.sh and export its values)\n' "$1" >&2
  return 1
}

# nested_guard [OUTPUT]  (default BUCHTEST)
nested_guard() {
  local base=${BUCHHWIN_NESTED_DIR:-"${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/buchhwin-nested"}
  local output=${1:-BUCHTEST} signature display pid environment
  [[ -r $base/instance && -r $base/wayland-display && -r $base/hyprland.pid ]] \
    || { nested_guard_fail "no nested session files in $base"; return 1; }
  signature=$(<"$base/instance") display=$(<"$base/wayland-display") pid=$(<"$base/hyprland.pid")
  [[ -n $signature && ${HYPRLAND_INSTANCE_SIGNATURE:-} == "$signature" ]] \
    || { nested_guard_fail "HYPRLAND_INSTANCE_SIGNATURE is not the nested one"; return 1; }
  [[ -n $display && ${WAYLAND_DISPLAY:-} == "$display" ]] \
    || { nested_guard_fail "WAYLAND_DISPLAY is not the nested one"; return 1; }
  [[ $pid =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null \
    || { nested_guard_fail "nested Hyprland (pid $pid) is not running"; return 1; }
  # The process must really be the nested compositor, not a reused pid. Captured,
  # then searched (SIGPIPE under the caller's pipefail).
  environment=$({ tr '\0' '\n' <"/proc/$pid/environ"; } 2>/dev/null) || environment=""
  grep -qx 'BUCHHWIN_NESTED=1' <<<"$environment" \
    || { nested_guard_fail "pid $pid is not a nested buchhwin Hyprland"; return 1; }
  hyprctl -j instances 2>/dev/null | jq -e --arg s "$signature" --arg d "$display" --argjson p "$pid" \
    'any(.[]; .instance == $s and .wl_socket == $d and .pid == $p)' >/dev/null \
    || { nested_guard_fail "hyprctl does not list the nested instance with pid $pid and socket $display"; return 1; }
  hyprctl -j monitors 2>/dev/null | jq -e --arg o "$output" 'any(.[]; .name == $o)' >/dev/null \
    || { nested_guard_fail "output $output is missing in the nested session"; return 1; }
}
