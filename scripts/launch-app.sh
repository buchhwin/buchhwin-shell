#!/usr/bin/env bash
# Start an application in a systemd scope of its own, named after its desktop
# entry - the way Plasma (app-<id>@<uuid>.service) and GNOME (app-glib-<id>-
# <pid>.scope) start everything.
#
#   launch-app.sh <desktop-id> <command> [args...]
#
# Why: xdg-desktop-portal takes an application's identity from its unit
# (app-[<launcher>-]<id>-<random>.scope, app-<id>@<random>.service), and the
# Secret portal keeps a key per identity: an unscoped Brave had a different key
# than in Plasma and was logged out on every switch. gtk-launch and xdg-open do
# not scope what they launch.
# The portal drops the launcher prefix "buchhwin"; the id is systemd-escaped.
# Without systemd-run or a user manager the command runs as it is.
#   launch-app.sh --unit NAME <desktop-id> <command> [args...]
# runs it as a transient user service NAME instead and returns once started: a
# scope stays in the caller's tree and dies with a shell that stops cleanly (a
# pacman mid-transaction in Settings > Updates' terminal). A service survives the
# caller and can be watched by name. It gets the user manager's environment plus
# the caller's display, locale, XDG directories and ZDOTDIR.
set -euo pipefail
# The application gets the session's environment back, not the shell's own
# settings (scripts/lib/app-env.sh). readlink only when this file is a link.
app_env=${BASH_SOURCE[0]}
if [[ $app_env != /* || -L $app_env ]]; then
  app_env=$(readlink -f -- "$app_env" 2>/dev/null) || app_env=${BASH_SOURCE[0]}
fi
script_dir=${app_env%/*}
app_env="$script_dir/lib/app-env.sh"
# shellcheck source=lib/app-env.sh
if [[ -r $app_env ]] && source "$app_env" && declare -F app_env_restore >/dev/null; then
  app_env_restore || true
fi
# While X11 is sharp: Steam's scale (from apply-x11-dpi.sh) and the X11 pointer
# size (from apply-cursor-env.sh). Reads, not processes.
if [[ -n ${XDG_RUNTIME_DIR:-} && -r $XDG_RUNTIME_DIR/buchhwin-shell/steam-scale ]]; then
  read -r steam_scale <"$XDG_RUNTIME_DIR/buchhwin-shell/steam-scale" || steam_scale=""
  if [[ $steam_scale =~ ^[0-9]+(\.[0-9]+)?$ ]]; then export STEAM_FORCE_DESKTOPUI_SCALING=$steam_scale; fi
fi
if [[ -n ${XDG_RUNTIME_DIR:-} && -r $XDG_RUNTIME_DIR/buchhwin-shell/x11-cursor-size ]]; then
  read -r x11_cursor <"$XDG_RUNTIME_DIR/buchhwin-shell/x11-cursor-size" || x11_cursor=""
  if [[ $x11_cursor =~ ^[0-9]+$ ]]; then export XCURSOR_SIZE=$x11_cursor; fi
fi
unit=""
if [[ ${1:-} == --unit ]]; then
  unit=${2:?usage: launch-app.sh --unit NAME <desktop-id> <command> [args...]}
  shift 2
fi
id=${1:?usage: launch-app.sh [--unit NAME] <desktop-id> <command> [args...]}
shift
(( $# )) || { printf 'launch-app: nothing to run for %s\n' "$id" >&2; exit 2; }
id=${id%.desktop}
# Citrix Workspace: daemons left from an earlier start hang the new one; while
# no session needs them, their scopes are stopped and locks moved aside first.
# Not from a nested session.
if [[ $id == citrix-workspace && -z ${BUCHHWIN_NESTED:-} ]]; then
  python3 "$script_dir/citrix-locks.py" --before-start || true
fi

# On the path of every start, so no extra processes. The user manager is there
# when its private socket is (none in a container or without a user manager).
manager_running() {
  [[ -n ${XDG_RUNTIME_DIR:-} && -S $XDG_RUNTIME_DIR/systemd/private ]]
}
# A unit name part as systemd-escape writes it: letters, digits, ':' and '_'
# stay, a '.' unless first, '/' becomes '-', every other byte \xNN.
unit_escape() {
  local LC_ALL=C text=$1 char code i
  escaped=""
  for (( i = 0; i < ${#text}; i++ )); do
    char=${text:i:1}
    if [[ $char == / ]]; then
      escaped+=-
    elif [[ $char == [A-Za-z0-9:_] || ( $char == . && i -gt 0 ) ]]; then
      escaped+=$char
    else
      printf -v code '%d' "'$char"
      printf -v char '\\x%02x' $(( code & 255 ))
      escaped+=$char
    fi
  done
}
# A unit name has at most 255 characters, or systemd-run refuses it: an id that
# escapes too long (Citrix app names) is cut at an escape's edge. Every backslash
# in an escaped name begins one.
unit_shorten() {
  local max=$1 tail
  (( ${#escaped} > max )) || return 0
  escaped=${escaped:0:max}
  tail=${escaped: -3}
  if [[ $tail == *\\* ]]; then
    tail=${tail%\\*}
    escaped=${escaped:0:max-3+${#tail}}
  fi
}

if command -v systemd-run >/dev/null 2>&1 && manager_running; then
  if [[ -n $unit ]]; then
    forward=()
    # A nested session's unit keeps the marks nested-session.sh stop finds the
    # sandbox's processes by; without them it would outlive the sandbox.
    for name in WAYLAND_DISPLAY DISPLAY XAUTHORITY HYPRLAND_INSTANCE_SIGNATURE XDG_CONFIG_HOME XDG_STATE_HOME \
        XDG_CACHE_HOME XDG_DATA_HOME ZDOTDIR BUCHHWIN_SHELL_PATH BUCHHWIN_CONFIG_HOME BUCHHWIN_NESTED BUCHHWIN_NESTED_MODE \
        QT_QPA_PLATFORMTHEME LANG LANGUAGE $(compgen -e LC_); do
      if [[ -n ${!name:-} ]]; then forward+=("--setenv=$name=${!name}"); fi
    done
    exec systemd-run --user --quiet --collect --slice=app.slice --unit="$unit" \
      --description="$id (buchhwin-shell)" "${forward[@]}" -- "$@"
  fi
  unit_escape "$id"
  # app-buchhwin- (13), -<pid> (8 at most: pid_max is 4194304) and .scope (6).
  unit_shorten $(( 255 - 13 - 8 - 6 ))
  # --collect: a scope whose stop timed out would stay listed as failed.
  exec systemd-run --user --scope --quiet --collect --slice=app.slice \
    --unit="app-buchhwin-$escaped-$$.scope" -- "$@"
fi
if [[ -n $unit ]]; then
  # No user manager to give it a unit: out of the caller's tree all the same.
  setsid -f "$@" </dev/null >/dev/null 2>&1
  exit 0
fi
exec "$@"
