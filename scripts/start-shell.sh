#!/usr/bin/env bash
set -euo pipefail

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
installed_dir="$HOME/.local/share/buchhwin-shell"
# `--reap [DIR]` only ends the helpers a dead shell of DIR left behind and
# starts nothing (the session launcher, on the way out).
reap_only=0
if [[ ${1:-} == --reap ]]; then
  reap_only=1
  shift
fi
# The Hyprland config passes the exact path so IPC calls with the same --path
# reach this instance.
if [[ -n ${1:-} ]]; then
  config_dir=$1
elif [[ -e "$installed_dir/shell.qml" && $(readlink -f "$installed_dir") == "$project_dir" ]]; then
  config_dir="$installed_dir"
else
  config_dir=${BUCHHWIN_SHELL_PATH:-$project_dir}
fi
# Started outside the session (deploy.sh from a terminal) the shell would have no
# HYPRLAND_INSTANCE_SIGNATURE and come up blind. Resolve it only when exactly one
# instance runs (a second one is a nested test session) and only if it is on
# this script's WAYLAND_DISPLAY (not a Hyprland on another VT).
if (( ! reap_only )) && [[ -z ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && command -v hyprctl >/dev/null 2>&1; then
  listed=$(hyprctl instances 2>/dev/null) || listed=""
  if [[ $(grep -c '^instance ' <<<"$listed") == 1 ]]; then
    listed_socket=$(sed -n 's/^[[:space:]]*wl socket: *//p' <<<"$listed" | head -n1) || listed_socket=""
    if [[ -n ${WAYLAND_DISPLAY:-} && -n $listed_socket && $listed_socket != "$WAYLAND_DISPLAY" ]]; then
      printf 'start-shell: the Hyprland instance runs on %s, this is %s; not adopting it\n' "$listed_socket" "$WAYLAND_DISPLAY" >&2
    else
      HYPRLAND_INSTANCE_SIGNATURE=$(sed -n 's/^instance \(.*\):$/\1/p' <<<"$listed" | head -n1) || HYPRLAND_INSTANCE_SIGNATURE=""
      if [[ -n $HYPRLAND_INSTANCE_SIGNATURE ]]; then export HYPRLAND_INSTANCE_SIGNATURE; fi
    fi
  else
    printf 'start-shell: no single Hyprland instance\n' >&2
  fi
fi

# ---- a nested session's shell is a nested session's ------------------------
# A shell restarted into a nested session from a terminal would take the real
# ~/.config, state, notification name and Bluetooth agent. The compositor's lock
# file names its pid; that process's environment says whether it is nested, and
# its sandbox variables are taken over.
nested_note=""
if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
  compositor_pid=$(sed -n 1p "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr/$HYPRLAND_INSTANCE_SIGNATURE/hyprland.lock" 2>/dev/null) || compositor_pid=""
  compositor_env=""
  if [[ $compositor_pid =~ ^[0-9]+$ ]]; then
    # Captured, then searched (no grep -q on a pipe under pipefail).
    compositor_env=$({ tr '\0' '\n' <"/proc/$compositor_pid/environ"; } 2>/dev/null) || compositor_env=""
  fi
  if grep -qx 'BUCHHWIN_NESTED=1' <<<"$compositor_env"; then
    for name in BUCHHWIN_NESTED BUCHHWIN_NESTED_DIR BUCHHWIN_NESTED_MODE BUCHHWIN_NESTED_SCALE \
                XDG_CONFIG_HOME XDG_STATE_HOME XDG_CACHE_HOME; do
      value=""; found=0
      while IFS= read -r line; do
        if [[ $line == "$name="* ]]; then value=${line#*=}; found=1; break; fi
      done <<<"$compositor_env"
      (( found )) || continue
      if [[ ${!name-} != "$value" ]]; then
        nested_note+="${nested_note:+, }$name=$value (was ${!name-unset})"
        export "$name=$value"
      fi
    done
  fi
fi

state_dir=${XDG_STATE_HOME:-"$HOME/.local/state"}/buchhwin-shell
log_file="$state_dir/quickshell.log"
mkdir -p -- "$state_dir"

# ---- no Hyprland, no shell ---------------------------------------------------
# Only start with a signature whose compositor socket exists (waited for
# briefly) and whose lock file names this display: otherwise the shell would come
# up inside Plasma/KWin (deploy or reload from a Plasma terminal) or for a session
# that is gone. BUCHHWIN_START_WITHOUT_HYPRLAND=1 lets the tests' stand-ins past.
hyprland_socket() {
  printf '%s/hypr/%s/.socket.sock' "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}" "${HYPRLAND_INSTANCE_SIGNATURE:-}"
}
if (( ! reap_only )) && [[ ${BUCHHWIN_START_WITHOUT_HYPRLAND:-0} != 1 ]]; then
  session_found=0
  why=""
  if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
    for _ in {1..20}; do
      if [[ -S $(hyprland_socket) ]]; then session_found=1; break; fi
      sleep 0.1
    done
  fi
  if (( session_found )) && [[ -n ${WAYLAND_DISPLAY:-} ]]; then
    lock_display=$(sed -n 2p "$(dirname -- "$(hyprland_socket)")/hyprland.lock" 2>/dev/null) || lock_display=""
    if [[ -n $lock_display && $lock_display != "$WAYLAND_DISPLAY" ]]; then
      session_found=0
      why="Hyprland $HYPRLAND_INSTANCE_SIGNATURE runs on $lock_display, this is $WAYLAND_DISPLAY"
    fi
  fi
  if (( ! session_found )); then
    if [[ -n $why ]]; then
      :
    elif [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
      why="Hyprland $HYPRLAND_INSTANCE_SIGNATURE has no socket any more"
    else
      why="no Hyprland session found"
    fi
    printf 'start-shell: %s; not starting the shell (it starts with the next Hyprland login)\n' "$why" >&2
    printf '%s start-shell: %s (WAYLAND_DISPLAY %s, XDG_CURRENT_DESKTOP %s); not starting the shell\n' \
      "$(date -Is)" "$why" "${WAYLAND_DISPLAY:-unset}" "${XDG_CURRENT_DESKTOP:-unset}" >>"$log_file"
    exit 1
  fi
fi

# Is an instance of this configuration listed? Captured and then searched, never
# piped into `grep -q`: SIGPIPE under pipefail would read as "no instance".
instance_running() {
  local list
  list=$(quickshell list --path "$config_dir" --json 2>/dev/null) || return 1
  [[ $list == *'"id"'* ]]
}
# `quickshell list --path` only lists its own display, and --reap runs without
# WAYLAND_DISPLAY: `--all` lists every display's, matched by the config path
# (symlinks resolved on both sides).
instance_listed_anywhere() {
  local list paths path want
  list=$(quickshell list --all --json 2>/dev/null) || return 1
  if ! command -v jq >/dev/null 2>&1; then
    [[ $list == *"\"$config_dir/shell.qml\""* || $list == *"\"$real_dir/shell.qml\""* ]]
    return
  fi
  want=$(readlink -f -- "$config_dir/shell.qml" 2>/dev/null) || want="$config_dir/shell.qml"
  paths=$(jq -r '.[]?.config_path // empty' <<<"$list" 2>/dev/null) || paths=""
  while IFS= read -r path; do
    [[ -n $path ]] || continue
    if [[ $path == "$config_dir/shell.qml" || $(readlink -f -- "$path" 2>/dev/null) == "$want" ]]; then
      return 0
    fi
  done <<<"$paths"
  return 1
}
note() { printf '%s start-shell: %s\n' "$(date -Is)" "$1" >>"$log_file"; }

# ---- the helpers a dead shell leaves behind ---------------------------------
# A shell that dies on a signal runs no destructors, so its Process children
# (nmcli/udevadm monitors, lid inhibitor, cliphist watchers, Bluetooth agent)
# live on under PID 1, and a restart would start a second set. They are ended
# before a replacement starts and at session end (`--reap`).
# Only this user's processes, whole command lines, and real orphans (parent PID 1
# or the user manager): a living quickshell's helpers (a nested session) and the
# user's own `nmcli monitor` in a terminal stay. Paths are ERE-escaped, and both
# the symlinked and the resolved path are accepted.
escape_ere() { printf '%s' "$1" | sed 's,[][\.*^$+?(){}|\\],\\&,g'; }
config_pattern=$(escape_ere "$config_dir")
real_dir=$(readlink -f -- "$config_dir" 2>/dev/null || printf '%s' "$config_dir")
if [[ $real_dir != "$config_dir" ]]; then
  config_pattern="($config_pattern|$(escape_ere "$real_dir"))"
fi
helper_patterns=(
  "^(\\S+ )?${config_pattern}/scripts/bluetooth-agent\\.py\$"
  '^(\S*/)?wl-paste --type (text|image) --watch cliphist -db-path \S*/buchhwin-shell/cliphist\.db -max-items [0-9]+ store$'
  '^(\S*/)?nmcli monitor$'
  '^(\S*/)?udevadm monitor --udev --subsystem-match=backlight$'
  '^(\S*/)?systemd-inhibit --what=handle-lid-switch --who=buchhwin-shell .* sleep infinity$'
)
orphan_parent() {
  [[ $1 == 1 ]] && return 0
  [[ $(cat "/proc/$1/comm" 2>/dev/null || true) == systemd ]]
}
reap_helpers() {
  local uid pattern pid parent parents reaped=0
  uid=$(id -u)
  for pattern in "${helper_patterns[@]}"; do
    parents=
    for pid in $(pgrep -u "$uid" -f "$pattern" 2>/dev/null || true); do
      parent=$(awk '/^PPid:/ { print $2 }' "/proc/$pid/status" 2>/dev/null || true)
      [[ -n $parent ]] || continue
      orphan_parent "$parent" || continue
      [[ ,$parents, == *,"$parent",* ]] || parents+=${parents:+,}$parent
      reaped=$(( reaped + 1 ))
    done
    [[ -n $parents ]] || continue
    # By parent: the parent was just checked, and the pattern keeps it to the helpers.
    pkill -u "$uid" -P "$parents" -f "$pattern" 2>/dev/null || true
  done
  if (( reaped )); then note "ended $reaped helper(s) left behind by a shell that is gone"; fi
}

if (( reap_only )); then
  # Called as the compositor ends, with the shell on its way out: wait up to 5 s
  # for its instance to go rather than end helpers it still owns.
  reap_steps=${BUCHHWIN_REAP_STEPS:-100}
  for (( step = 0; step < reap_steps; step++ )); do
    instance_listed_anywhere || break
    sleep 0.05
  done
  if instance_listed_anywhere; then
    note "asked to reap, but an instance of this configuration is still listed - leaving its helpers alone"
  else
    reap_helpers
  fi
  exit 0
fi

# Every other way out ends the leftovers too, once the instance is no longer
# listed (helpers carry --pdeathsig; this is the net), and waits for the sweep.
trap 'instance_running || reap_helpers; if [[ -n ${sweep_pid:-} ]]; then wait "$sweep_pid" 2>/dev/null || true; fi' EXIT

# One log per shell start, the previous one kept as .old - unless an instance
# still runs (--no-duplicate exits at once) and writes to it.
if ! instance_running; then
  [[ -e $log_file ]] && mv -f -- "$log_file" "$log_file.old"
fi
# In the log of the shell it concerns, so after the move.
if [[ -n $nested_note ]]; then note "the compositor is a nested session; taken from it: $nested_note"; fi

# Quickshell leaves an instance directory in the runtime dir for every run and
# nothing removes them; the gone ones are swept (scripts/lib/quickshell-dirs.sh)
# in the background once the new shell is listed: the sweep can take seconds,
# and must not take the by-shell directory this shell is about to link.
# shellcheck source=lib/quickshell-dirs.sh
if [[ -r "$project_dir/scripts/lib/quickshell-dirs.sh" ]]; then
  source "$project_dir/scripts/lib/quickshell-dirs.sh"
fi
sweep_pid=
start_sweep() {
  [[ -z $sweep_pid ]] && declare -F quickshell_sweep_dirs >/dev/null || return 0
  (
    for _ in {1..100}; do
      if ! kill -0 "$1" 2>/dev/null || instance_running; then break; fi
      sleep 0.1
    done
    quickshell_sweep_dirs 60
  ) </dev/null >/dev/null 2>&1 &
  sweep_pid=$!
}

# ---- when it gives up ---------------------------------------------------------
# After a crash loop, or a shell that cannot start, the compositor shows a notice
# itself (`hyprctl notify`, no shell needed) naming the key that restarts it.
# A fallback swayidle takes over the lock before sleep and the idle lock, screen
# off and suspend with the shell's settings until a shell is back (not nested:
# the host locks). Screen off and suspend go by the power source: each timeout
# acts only while its source is the current one (session-action.sh).
runtime_dir="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/buchhwin-shell"
fallback_file="$runtime_dir/fallback-idle.${HYPRLAND_INSTANCE_SIGNATURE:-none}"
gave_up_file="$runtime_dir/gave-up.${HYPRLAND_INSTANCE_SIGNATURE:-none}"
fallback_idle() {
  [[ ${BUCHHWIN_NESTED:-0} == 1 ]] && return 0
  command -v swayidle >/dev/null 2>&1 || return 0
  # A display that is there: swayidle without one exits at once.
  [[ -n ${WAYLAND_DISPLAY:-} && -S ${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/$WAYLAND_DISPLAY ]] || return 0
  local action="$config_dir/scripts/session-action.sh" settings before=true minutes=0 quoted args=() program source values
  [[ -x $action ]] || action="$project_dir/scripts/session-action.sh"
  [[ -x $action ]] || return 0
  # Screen off and suspend per source, the shell's defaults (SettingsService) where
  # nothing is set.
  local -A off=([battery]=5 [ac]=10) suspend=([battery]=15 [ac]=0)
  settings="${XDG_CONFIG_HOME:-$HOME/.config}/buchhwin-shell/settings.json"
  if command -v jq >/dev/null 2>&1 && [[ -s $settings ]]; then
    [[ $(jq -r '.power.lockBeforeSleep' "$settings" 2>/dev/null) == false ]] && before=false
    minutes=$(jq -r '[.power.battery.lockMinutes, .power.ac.lockMinutes] | map(select(type == "number" and . > 0)) | min // 0' \
      "$settings" 2>/dev/null) || minutes=0
    values=$(jq -r '[.power.battery.screenOffMinutes // 5, .power.ac.screenOffMinutes // 10,
        .power.battery.suspendMinutes // 15, .power.ac.suspendMinutes // 0]
        | map(if type == "number" and . > 0 then floor else 0 end) | map(tostring) | join(" ")' "$settings" 2>/dev/null) || values=""
    if [[ $values =~ ^[0-9]+\ [0-9]+\ [0-9]+\ [0-9]+$ ]]; then
      read -r 'off[battery]' 'off[ac]' 'suspend[battery]' 'suspend[ac]' <<<"$values"
    fi
  fi
  # swayidle runs its commands through sh, hence the quoted path (as IdleService does).
  program="'${action//\'/\'\\\'\'}'"
  quoted="$program lock"
  [[ $before == true ]] && args+=(before-sleep "$quoted")
  if [[ $minutes =~ ^[0-9]+$ ]] && (( minutes > 0 )); then args+=(timeout "$(( minutes * 60 ))" "$quoted"); fi
  for source in battery ac; do
    if (( off[$source] > 0 )); then
      args+=(timeout "$(( off[$source] * 60 ))" "$program idle-screen-off $source" resume "$program screen-on")
    fi
    if (( suspend[$source] > 0 )); then
      args+=(timeout "$(( suspend[$source] * 60 ))" "$program idle-suspend $source")
    fi
  done
  (( ${#args[@]} )) || return 0
  # shellcheck disable=SC2174 # only the leaf under the runtime dir needs the mode
  mkdir -p -m 700 -- "$runtime_dir" 2>/dev/null || return 0
  swayidle -w "${args[@]}" </dev/null >/dev/null 2>&1 &
  printf '%s\n' "$!" 2>/dev/null >"$fallback_file" || true
  note "started a fallback lock (swayidle, pid $!) until a shell is back"
}
# The notice says why: the crashes, or a shell that could not start (`failed`).
gave_up() {
  local key=Super+Ctrl+R message
  message="buchhwin-shell stopped after $restart_limit crashes in a minute - $key starts it again"
  if [[ ${1:-} == failed ]]; then
    message="buchhwin-shell could not start - see ${log_file/#"$HOME"/"~"} - $key starts it again"
  fi
  if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && command -v hyprctl >/dev/null 2>&1; then
    # Icon 0 is the warning sign, colour 0 its own; half an hour on screen.
    if hyprctl notify 0 1800000 0 "$message" >/dev/null 2>&1; then
      # shellcheck disable=SC2174 # only the leaf under the runtime dir needs the mode
      { mkdir -p -m 700 -- "$runtime_dir" && : >"$gave_up_file"; } 2>/dev/null || true
    fi
  fi
  fallback_idle
}
# The next start takes the fallback back (the shell brings its own swayidle);
# the pid is checked to be that swayidle before it is ended.
end_fallback() {
  local pid cmdline
  if [[ -e $gave_up_file ]]; then
    rm -f -- "$gave_up_file"
    hyprctl dismissnotify >/dev/null 2>&1 || true
  fi
  [[ -r $fallback_file ]] || return 0
  pid=$(<"$fallback_file") || pid=""
  rm -f -- "$fallback_file"
  [[ $pid =~ ^[0-9]+$ && -r /proc/$pid/cmdline ]] || return 0
  cmdline=$({ tr '\0' ' ' <"/proc/$pid/cmdline"; } 2>/dev/null) || return 0
  # A swayidle by its first word, holding this configuration's lock command.
  [[ ${cmdline%% *} == swayidle || ${cmdline%% *} == */swayidle ]] || return 0
  [[ $cmdline == *"session-action.sh' lock"* ]] || return 0
  kill "$pid" 2>/dev/null || true
  note "ended the fallback lock (swayidle, pid $pid) of the shell that gave up before"
}

# ---- and it is watched while it runs ---------------------------------------
# Quickshell can crash (SIGSEGV in Qt's HTTP/2 parser, nothing this project can
# fix), so crashes are restarted:
# - Only a crash (128 + a fault signal) or SIGKILL (the kernel's OOM killer; the
#   project's own stops are `quickshell kill` and SIGTERM): a clean exit or
#   SIGTERM is a request, and restarting would race the caller (stop-shell.sh,
#   deploy.sh).
# - At most five times a minute; past that it gives up and says so.
# - Never into a session that is ending: SIGTERM here is forwarded and ends the
#   watching, and a restart needs the compositor's socket (a shell started against
#   a gone compositor blocked logout for 90 s).
# - Quickshell's own crash handler is off (QS_DISABLE_CRASH_HANDLER): it turns the
#   crash into its reporter and hides the crash from this script. Quickshell < 0.3
#   knows no such variable.
restart_window=60
restart_limit=5
# The pause before a restart; the tests shorten it (BUCHHWIN_RESTART_PAUSE).
restart_pause=${BUCHHWIN_RESTART_PAUSE:-1}
restarts=0
window_started=$SECONDS
stopping=0
child=

# Without a signature (only tests, BUCHHWIN_START_WITHOUT_HYPRLAND) there is
# nothing to check against.
compositor_alive() {
  [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] || return 0
  [[ -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket.sock" ]]
}
on_stop() {
  stopping=1
  [[ -n $child ]] && kill -TERM "$child" 2>/dev/null || true
}
trap on_stop TERM INT HUP

# A caller started by the shell (terminal, editor) carries the shell's own
# settings below: undo them first (scripts/lib/app-env.sh). A broken file must
# not stop the session's start.
app_env="$project_dir/scripts/lib/app-env.sh"
# shellcheck source=lib/app-env.sh
if [[ -r $app_env ]] && source "$app_env" && declare -F app_env_restore >/dev/null; then
  app_env_restore || true
fi

# The session exports QT_QPA_PLATFORMTHEME=kde for applications; the shell runs
# without it (~35 MB less). The one thing it took from the plugin, the icon
# theme, is passed as QS_ICON_THEME: kdeglobals' theme, else by the panels' look.
# Read as KConfig cascades it: the user's kdeglobals, then a global theme's
# (kdedefaults, which the session puts first in XDG_CONFIG_DIRS), then the
# system's.
icon_theme=""
kdeglobals_files=("${XDG_CONFIG_HOME:-$HOME/.config}/kdeglobals" "${XDG_CONFIG_HOME:-$HOME/.config}/kdedefaults/kdeglobals")
IFS=: read -r -a kde_config_dirs <<<"${XDG_CONFIG_DIRS:-/etc/xdg}"
for kde_dir in "${kde_config_dirs[@]}"; do [[ -n $kde_dir ]] && kdeglobals_files+=("$kde_dir/kdeglobals"); done
for kdeglobals in "${kdeglobals_files[@]}"; do
  # Guarded: under `set -e` + pipefail a missing file would end the script here.
  [[ -r $kdeglobals ]] || continue
  icon_theme=$(sed -n '/^\[Icons\]/,/^\[/{s/^Theme=//p}' "$kdeglobals" 2>/dev/null | head -n1) || icon_theme=""
  [[ -n $icon_theme ]] && break
done
# The panels decide, as theme/Colors.qml's surfaceDark does: a chosen panel
# colour by its luminance (PanelStyleLogic.isLight, 0.179), else the theme
# ("auto" is dark from 19:00 to 07:00). Light panels get the dark icons.
panels_light='
  def channel: if . <= 0.04045 then . / 12.92 else pow((. + 0.055) / 1.055; 2.4) end;
  def digit: if . >= 97 then . - 87 else . - 48 end;
  def byte: explode | map(digit) | .[0] * 16 + .[1];
  (.appearance.panelColor // "auto") as $stored
  | (if ($stored | type) == "string" then $stored | gsub("^\\s+|\\s+$"; "") | ltrimstr("#") | ascii_downcase else "" end) as $hex
  | (if ($hex | test("^[0-9a-f]{3}$")) then ($hex | split("") | map(. + .) | join("")) else $hex end) as $hex
  | if ($hex | test("^[0-9a-f]{6}$")) then
      [$hex[0:2], $hex[2:4], $hex[4:6]] | map(byte / 255 | channel)
      | (0.2126 * .[0] + 0.7152 * .[1] + 0.0722 * .[2]) > 0.179
    else
      (.appearance.theme // "dark") as $theme
      | ($theme == "dark" or ($theme == "auto" and ($hour >= 19 or $hour < 7))) | not
    end'
if [[ -z $icon_theme ]]; then
  icon_theme=breeze-dark
  settings="${XDG_CONFIG_HOME:-$HOME/.config}/buchhwin-shell/settings.json"
  if command -v jq >/dev/null 2>&1 && [[ -s $settings ]] \
     && [[ $(jq -r --argjson hour "$(( 10#$(date +%H) ))" "$panels_light" "$settings" 2>/dev/null) == true ]]; then
    icon_theme=breeze
  fi
fi

# Two malloc arenas: the shell runs dozens of threads but works on the GUI
# thread, and the per-thread arenas held hundreds of MB, mostly free space.
# glibc reads MALLOC_ARENA_MAX, jemalloc (Arch's quickshell) MALLOC_CONF; each
# ignores the other's, so both are set. An exported value wins.
malloc_arenas=${MALLOC_ARENA_MAX:-2}
malloc_conf=${MALLOC_CONF:-narenas:2,background_thread:true,dirty_decay_ms:1000}
# Mesa's glthread and Gallium's threaded context cost two threads and MB per GL
# context and drew no frame faster for the shell's light scenes. Shell only.
mesa_glthread_value=${mesa_glthread:-false}
gallium_thread=${GALLIUM_THREAD:-0}
# No client-side decorations: the shell's windows are layer surfaces, and each
# decoration context cost ~1.3 MB and a thread per window. Shell only.
disable_decorations=${QT_WAYLAND_DISABLE_WINDOWDECORATION:-1}
# Greyscale text antialiasing: subpixel fringes on light text on black, wrong on
# rotated screens and translucent pills.
text_antialiasing=${QSG_DISTANCEFIELD_ANTIALIASING:-gray}
# Quickshell's crash handler off: a crash is this script's to restart and count.
crash_handler_off=${QS_DISABLE_CRASH_HANDLER:-1}
# Quickshell's detailed log off: a thread writing every internal debug line woke
# the system several times per line all session. Warnings stay in the log.
# BUCHHWIN_QS_DETAILED_LOGS=1 keeps it; an older Quickshell starts without it.
detailed_logs=()
if [[ ${BUCHHWIN_QS_DETAILED_LOGS:-0} != 1 ]] \
  && grep -qaF -- --no-detailed-logs "$(command -v quickshell)" 2>/dev/null; then
  detailed_logs=(--no-detailed-logs)
fi
# Everything above is the shell's alone, and every process it starts inherits
# it: what it changes is written down for scripts/launch-app.sh, which undoes it
# for applications. An exported value is the session's and stays.
app_unset=()
for name in MALLOC_ARENA_MAX MALLOC_CONF mesa_glthread GALLIUM_THREAD QT_WAYLAND_DISABLE_WINDOWDECORATION \
            QSG_DISTANCEFIELD_ANTIALIASING QS_ICON_THEME QS_DISABLE_CRASH_HANDLER; do
  [[ -n ${!name:-} ]] || app_unset+=("$name")
done
app_qpa_theme=${QT_QPA_PLATFORMTHEME:-}

# The tray is the shell's org.kde.StatusNotifierWatcher. A D-Bus-activated kded6
# takes the name the moment a restarting shell lets go; unloading its module keeps
# the name and SIGTERM makes KCrash restart it, so it is ended with SIGKILL - only
# that process, only in a live Hyprland session (never nested or in Plasma).
release_tray() {
  [[ ${BUCHHWIN_NESTED:-0} == 1 ]] && return 0
  [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} && -S $(hyprland_socket) ]] || return 0
  command -v busctl >/dev/null 2>&1 || return 0
  local listed pid
  listed=$(busctl --user --auto-start=no list --no-pager 2>/dev/null) || return 0
  pid=$(awk '$1 == "org.kde.StatusNotifierWatcher" && $3 == "kded6" { print $2 }' <<<"$listed")
  [[ $pid =~ ^[0-9]+$ ]] || return 0
  [[ $(cat "/proc/$pid/comm" 2>/dev/null) == kded6 ]] || return 0
  kill -KILL "$pid" 2>/dev/null || return 0
  note "ended kded6 (pid $pid): it held the tray's StatusNotifierWatcher name"
}

# Quickshell before 0.3 ignores QS_ICON_THEME and finds no icons without the KDE
# platform theme, so it keeps the plugin. An unreadable version counts as current.
qpa_env=(-u QT_QPA_PLATFORMTHEME)
quickshell_version=$(quickshell --version 2>/dev/null | head -n1) || quickshell_version=""
if [[ $quickshell_version =~ ([0-9]+)\.([0-9]+)\.[0-9]+ ]] && (( BASH_REMATCH[1] == 0 && BASH_REMATCH[2] < 3 )); then
  qpa_env=(QT_QPA_PLATFORMTHEME=kde)
fi

end_fallback
while true; do
  status=0
  release_tray
  env "${qpa_env[@]}" QS_ICON_THEME="$icon_theme" \
    MALLOC_ARENA_MAX="$malloc_arenas" MALLOC_CONF="$malloc_conf" \
    mesa_glthread="$mesa_glthread_value" GALLIUM_THREAD="$gallium_thread" \
    QT_WAYLAND_DISABLE_WINDOWDECORATION="$disable_decorations" QSG_DISTANCEFIELD_ANTIALIASING="$text_antialiasing" \
    QS_DISABLE_CRASH_HANDLER="$crash_handler_off" \
    BUCHHWIN_APP_ENV_UNSET="${app_unset[*]}" BUCHHWIN_APP_QPA_THEME="$app_qpa_theme" \
    quickshell --no-duplicate "${detailed_logs[@]}" --path "$config_dir" >>"$log_file" 2>&1 &
  child=$!
  start_sweep "$child"
  # `wait` returns when a trapped signal arrives; wait again for the real status.
  wait "$child" || status=$?
  while kill -0 "$child" 2>/dev/null; do
    status=0
    wait "$child" || status=$?
  done
  child=
  if (( stopping )); then
    note "asked to stop; the shell ended with status $status"
    exit 0
  fi
  # An error status rather than a signal means it could not start (255: the config
  # did not load); restarting would fail the same way, so say it, with the fallback
  # lock. Status 0 (a kill, or --no-duplicate) stays quiet. Checked after the pause
  # because a compositor on its way out ends the shell with an error too.
  if (( status != 0 && (status < 128 || status == 255) )); then
    sleep "$restart_pause"
    if (( stopping )) || ! compositor_alive; then exit "$status"; fi
    note "the shell could not start (status $status) - not restarting it"
    gave_up failed
    exit "$status"
  fi
  (( status >= 128 )) || exit "$status"
  signal=$(( status - 128 ))
  # Fault signals and SIGKILL; anything else (SIGTERM above all) is a request.
  case $signal in
    11|6|7|4|8|9) ;;
    *) exit "$status" ;;
  esac
  if ! compositor_alive; then
    note "the shell died on signal $signal, but the compositor is gone - not restarting it"
    exit "$status"
  fi

  if (( SECONDS - window_started > restart_window )); then
    restarts=0
    window_started=$SECONDS
  fi
  restarts=$(( restarts + 1 ))
  if (( restarts > restart_limit )); then
    note "the shell died on signal $signal and has now done so $restart_limit times in ${restart_window}s - not restarting it again"
    gave_up
    exit "$status"
  fi
  note "the shell died on signal $signal, restarting ($restarts of $restart_limit)"
  sleep "$restart_pause"
  # The dead shell's instance can outlive it for a moment, and --no-duplicate would
  # make the replacement exit 0 against it: wait until it is no longer listed.
  for _ in {1..200}; do
    instance_running || break
    sleep 0.05
  done
  # A SIGTERM during the pause only set `stopping`: the session is ending.
  if (( stopping )); then
    note "asked to stop while waiting to restart the shell - not restarting it"
    exit 0
  fi
  if ! compositor_alive; then
    note "the compositor went away while waiting to restart the shell - not restarting it"
    exit "$status"
  fi
  # Its helpers outlived it: end them before the replacement starts its own.
  if ! instance_running; then reap_helpers; fi
done
