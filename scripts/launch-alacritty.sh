#!/usr/bin/env bash
set -euo pipefail

# Alacritty in this session: the account's own configuration with the shell's
# terminal transparency on top (0.8), translucent here where Hyprland blurs and as
# the file says under Plasma. Only window.opacity and
# transparent_background_colors are overridden (without the latter apps that
# paint their cells black, like cmatrix, stay opaque blocks).
# One process for every window (terminal.alacrittyDaemon, on unless false): the
# first window starts `alacritty --daemon` through launch-app.sh in a session of
# its own, and every window is `alacritty msg create-window` to it (about half
# the start time). A window keeps the caller's directory, title, --hold and
# command. If the daemon ends, all its windows close. The socket is named after
# the display and Hyprland instance. A new process instead when the daemon cannot
# take the window: --unit, an option only a new process knows, no runtime
# directory or display, or a daemon that did not answer (a living one is never
# replaced; one that never came up is not retried this login).
# The path as called, resolved only when this file is a link.
self=${BASH_SOURCE[0]}
[[ $self == /* && ! -L $self ]] || self=$(readlink -f -- "$self")
project_dir=${self%/*/*}
# `--unit NAME` first: the window runs as a transient user service of that name
# outside the caller's tree (Settings > Updates' pacman must outlive a restart).
unit_args=()
if [[ ${1:-} == --unit ]]; then
  unit_args=(--unit "${2:?launch-alacritty: --unit needs a name}")
  shift 2
fi
settings="${XDG_CONFIG_HOME:-$HOME/.config}/buchhwin-shell/settings.json"
daemon=true
# Only `false` turns the daemon off; anything else in the file is the default.
if command -v jq >/dev/null 2>&1 && [[ -r $settings ]]; then
  if daemon_value=$(jq -r '.terminal.alacrittyDaemon | if . == null then "" else tostring end' "$settings" 2>/dev/null); then
    if [[ $daemon_value == false ]]; then daemon=false; fi
  fi
fi
options=(-o window.opacity=0.8 -o colors.transparent_background_colors=true)

plain() {
  exec "$project_dir/scripts/launch-app.sh" "${unit_args[@]}" Alacritty alacritty "${options[@]}" "$@"
}

# The window as `alacritty msg create-window` takes it, in `window`, or status 1
# for what only a new process understands. The caller's directory goes along.
window_options() {
  local cwd="" given=false
  window=()
  while (( $# )); do
    case $1 in
      --hold) window+=("$1"); shift ;;
      -T | --title | --class | -o | --option)
        (( $# >= 2 )) || return 1
        window+=("$1" "$2"); shift 2 ;;
      --title=* | --class=* | --option=*) window+=("$1"); shift ;;
      --working-directory)
        (( $# >= 2 )) || return 1
        cwd=$2 given=true; shift 2 ;;
      --working-directory=*) cwd=${1#*=} given=true; shift ;;
      -e | --command) break ;;
      *) return 1 ;;
    esac
  done
  if ! $given; then cwd=$PWD; fi
  if [[ $cwd != /* ]]; then cwd=$PWD/$cwd; fi
  if [[ ! -d $cwd ]]; then
    # One named that is not there: a new process says so itself.
    $given && return 1
    cwd=${HOME:-/}
  fi
  window=(--working-directory "$cwd" "${options[@]}" "${window[@]}" "$@")
}

# The daemon's socket, in `socket`; status 1 without a writable runtime directory
# or a display. A unix socket path has room for 107 bytes.
daemon_socket() {
  local display=${WAYLAND_DISPLAY:-${DISPLAY:-}} instance=${HYPRLAND_INSTANCE_SIGNATURE:-}
  [[ -n $display && -n ${XDG_RUNTIME_DIR:-} && -d $XDG_RUNTIME_DIR && -w $XDG_RUNTIME_DIR ]] || return 1
  # <commit>_<start time>_<random>: the last two tell the logins apart.
  instance=${instance#*_}
  socket="$XDG_RUNTIME_DIR/buchhwin-alacritty-${display//\//-}${instance:+-$instance}.sock"
  (( ${#socket} < 100 ))
}

open_window() {
  alacritty msg --socket "$socket" create-window "${window[@]}" </dev/null >/dev/null 2>&1
}

# Running: not gone and not an unreaped zombie (the daemon is nobody's child).
running() {
  local stat=""
  [[ $1 =~ ^[0-9]+$ ]] && read -r stat 2>/dev/null < "/proc/$1/stat" || return 1
  stat=${stat##*") "}
  [[ ${stat%% *} != [ZX] ]]
}

# Alive by its pid, as written when it came up.
daemon_alive() {
  local pid=""
  [[ -r $state.pid ]] && read -r pid 2>/dev/null < "$state.pid" || return 1
  running "$pid"
}

# Up to 3 s for its socket. The lock's descriptor stays here, not in the daemon.
start_daemon() {
  local pid i
  rm -f -- "$socket" "$state.pid"
  (
    cd -- "${HOME:-/}" || cd /
    exec setsid "$project_dir/scripts/launch-app.sh" Alacritty alacritty --daemon --socket "$socket" "${options[@]}" \
      </dev/null >/dev/null 2>&1 {lock_fd}>&-
  ) &
  pid=$!
  for (( i = 0; i < 60; i++ )); do
    if [[ -S $socket ]]; then
      printf '%s\n' "$pid" > "$state.pid"
      return 0
    fi
    running "$pid" || return 1
    sleep 0.05
  done
  kill "$pid" 2>/dev/null || true
  return 1
}

if $daemon && (( ${#unit_args[@]} == 0 )) && window_options "$@" && daemon_socket; then
  if [[ -S $socket ]] && open_window; then exit 0; fi
  state=${socket%.sock}
  # One start at a time. A lock file this cannot write ends no start under set -e:
  # the window is a process of its own then.
  if { exec {lock_fd}>>"$state.lock"; } 2>/dev/null; then
    if command -v flock >/dev/null 2>&1; then flock -w 5 "$lock_fd" || true; fi
    if [[ -S $socket ]] && open_window; then exit 0; fi
    if ! daemon_alive && [[ ! -e $state.failed ]]; then
      if start_daemon; then
        if open_window; then exit 0; fi
        # Just started and no window: nothing of anyone's goes with it.
        daemon_pid=""
        read -r daemon_pid 2>/dev/null < "$state.pid" || true
        if [[ $daemon_pid =~ ^[0-9]+$ ]]; then kill "$daemon_pid" 2>/dev/null || true; fi
        rm -f -- "$socket" "$state.pid" 2>/dev/null || true
      fi
      : 2>/dev/null > "$state.failed" || true
    fi
    exec {lock_fd}>&-
  fi
fi
plain "$@"
