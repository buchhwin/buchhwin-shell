#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=lib/hypr.sh
source "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/lib/hypr.sh"
# shellcheck source=lib/nested-guard.sh
source "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/lib/nested-guard.sh"

# A nested test session must never suspend, reboot or power off the host. The
# recipe's exports lack the flag, so `nested_environment` recognises the session
# by its files too; then the whole script behaves as nested (-nested lock unit and
# directory, the flag passed to lock.qml).
if nested_environment; then
  export BUCHHWIN_NESTED=1
fi
if [[ ${BUCHHWIN_NESTED:-0} == 1 && ${1:-} =~ ^(suspend|reboot|poweroff|idle-suspend)$ ]]; then
  printf 'session-action: %s skipped in a nested test session\n' "$1" >&2
  exit 0
fi

project_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)

# ActiveState of the lock unit (empty when systemctl cannot answer). Never fails:
# under `set -e` that would skip the fallback.
unit_state() {
  systemctl --user show -p ActiveState --value "$1" 2>/dev/null || true
}

# Waits up to 3 s for the lock screen's marker in $2. 0: there. 1: unit $1 failed,
# ended or is going away (state read every 250 ms; empty keeps waiting). 2: time
# up. At most 3 s: a before-sleep lock holds logind's suspend (swayidle -w), and
# logind waits 5 s at most (InhibitDelayMaxUSec), backdrop capture included.
await_lock() {
  local unit=$1 dir=$2 i
  for i in {1..60}; do
    [[ -e $dir/locked ]] && return 0
    if (( i % 5 == 1 )); then
      case "$(unit_state "$unit")" in
        failed | inactive | deactivating) return 1 ;;
      esac
    fi
    sleep 0.05
  done
  return 2
}

# The lock screen (lock.qml) runs as its own Quickshell in a transient systemd
# unit: a shell restart cannot kill it, a crash restarts it and the compositor
# keeps the session locked meanwhile. Backdrops are captured first. Returns once
# the session is locked (swayidle -w waits for that before sleeping).
lock_session() {
  local unit=buchhwin-shell-lock
  [[ ${BUCHHWIN_NESTED:-0} == 1 ]] && unit=buchhwin-shell-lock-nested
  local dir="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/buchhwin-shell/lock"
  [[ ${BUCHHWIN_NESTED:-0} == 1 ]] && dir="$dir-nested"
  # Idle, lid, before-sleep and the hotkey can all ask to lock: keep one locker.
  # `is-active` is not enough: systemd-run refuses the name of a unit still coming
  # up or going down too.
  local state waited
  state=$(unit_state "$unit")
  if [[ $state == active || $state == activating || $state == reloading ]]; then
    # Another caller's lock screen. A Type=simple unit is active ~1.2 s before the
    # session is locked, and returning lets logind suspend with the desktop open: so
    # wait for its marker. One that ends meanwhile is replaced below; one still coming
    # up is never stopped.
    waited=0
    await_lock "$unit" "$dir" || waited=$?
    (( waited == 1 )) || exit 0
    state=$(unit_state "$unit")
  fi
  if [[ $state == deactivating ]]; then
    # The previous locker is leaving; wait for its name to come free.
    for _ in {1..40}; do
      [[ $(unit_state "$unit") == deactivating ]] || break
      sleep 0.05
    done
  fi
  pgrep -u "$(id -u)" -x swaylock >/dev/null && exit 0
  # Without its PAM file the lock screen checks against `other` (pam_deny on most
  # systems), which fails without asking: it could never unlock. swaylock's own
  # file can, until install/system-install.sh installs ours. BUCHHWIN_PAM_DIR is
  # for tests/session-action-test.sh.
  if [[ ${BUCHHWIN_NESTED:-0} != 1 && ! -r ${BUCHHWIN_PAM_DIR:-/etc/pam.d}/buchhwin-lock ]]; then
    exec swaylock -f -c 111318
  fi

  install -d -m 700 -- "$dir"
  rm -f -- "$dir"/*.png "$dir/locked"
  # 1.5 s at most: a stalled grim must not use up logind's 5 s. A missed backdrop
  # is only the plain lock colour.
  python3 "$project_dir/scripts/lock-backdrop.py" capture "$dir" --timeout 1.5 >/dev/null 2>&1 || true

  # The lock's quickshell runs with the shell's own process settings (see
  # start-shell.sh), not the user manager's environment: no KDE platform theme, two
  # allocator arenas, no Mesa glthread/Gallium thread, no decoration contexts, grey
  # text antialiasing (no colour fringes on the light digits on black), no
  # crash handler of Quickshell's own (a crash is the unit's to restart), and no
  # detailed log, whose writer thread woke the system all night under a lock left
  # on. An exported value wins.
  local unset_args=(-u QT_QPA_PLATFORMTHEME)
  local settings=("MALLOC_ARENA_MAX=${MALLOC_ARENA_MAX:-2}"
    "MALLOC_CONF=${MALLOC_CONF:-narenas:2,background_thread:true,dirty_decay_ms:1000}"
    "mesa_glthread=${mesa_glthread:-false}" "GALLIUM_THREAD=${GALLIUM_THREAD:-0}"
    "QT_WAYLAND_DISABLE_WINDOWDECORATION=${QT_WAYLAND_DISABLE_WINDOWDECORATION:-1}"
    "QSG_DISTANCEFIELD_ANTIALIASING=${QSG_DISTANCEFIELD_ANTIALIASING:-gray}"
    "QS_DISABLE_CRASH_HANDLER=${QS_DISABLE_CRASH_HANDLER:-1}")
  local names=(WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CONFIG_HOME XDG_STATE_HOME XDG_CACHE_HOME
    BUCHHWIN_NESTED BUCHHWIN_SHELL_PATH)
  # The lock's test hooks (PAM fixtures, the lid override) reach it only from a
  # nested session its files confirm, never on BUCHHWIN_NESTED=1 alone: a lock on
  # test-permit takes any password. Otherwise they are removed from the unit's
  # environment. The preview is for a lock started by hand only.
  unset_args+=(-u BUCHHWIN_LOCK_PREVIEW)
  if (unset BUCHHWIN_NESTED; nested_environment); then
    names+=(BUCHHWIN_LOCK_PAM_SERVICE BUCHHWIN_LOCK_KEY_SERVICE BUCHHWIN_LOCK_LID_CLOSED)
  else
    unset_args+=(-u BUCHHWIN_LOCK_PAM_SERVICE -u BUCHHWIN_LOCK_KEY_SERVICE -u BUCHHWIN_LOCK_LID_CLOSED)
  fi
  local env_args=()
  local name
  for name in "${names[@]}"; do
    [[ -n ${!name:-} ]] && env_args+=("--setenv=$name=${!name}")
  done
  # Found here: env would look in the unit's PATH, the user manager's.
  local quickshell_bin
  quickshell_bin=$(command -v quickshell) || quickshell_bin=quickshell
  # As start-shell.sh asks it: an older Quickshell starts without the flag.
  local detailed_logs=()
  if [[ ${BUCHHWIN_QS_DETAILED_LOGS:-0} != 1 ]] && grep -qaF -- --no-detailed-logs "$quickshell_bin" 2>/dev/null; then
    detailed_logs=(--no-detailed-logs)
  fi
  systemctl --user reset-failed "$unit" 2>/dev/null || true
  # RestartSec is the black gap a crashed lock screen leaves: as short as useful.
  local owner=none
  if systemd-run --user --quiet --collect --unit="$unit" --description="buchhwin-shell lock screen" \
      -p Restart=on-failure -p RestartSec=100ms "${env_args[@]}" "--setenv=BUCHHWIN_LOCK_DIR=$dir" \
      env "${unset_args[@]}" "${settings[@]}" "$quickshell_bin" --no-duplicate "${detailed_logs[@]}" -p "$project_dir/lock.qml"; then
    owner=mine
  elif [[ $(unit_state "$unit") == active || $(unit_state "$unit") == activating ]]; then
    # Someone else took the name in the moment between the guard and this line.
    owner=theirs
  fi
  # Ours that failed on its way up writes no marker: fall back at once.
  if [[ $owner != none ]]; then
    await_lock "$unit" "$dir" && exit 0
  fi
  # Another locker's screen is never ours to stop, however long it takes.
  [[ $owner == theirs ]] && exit 0

  # The lock screen did not come up: never leave the session unlocked.
  systemctl --user stop "$unit" 2>/dev/null || true
  if [[ ${BUCHHWIN_NESTED:-0} == 1 ]]; then
    printf 'session-action: lock screen did not start\n' >&2
    exit 1
  fi
  exec swaylock -f -c 111318
}

# The power source as PowerService decides it: a discharging battery is on
# battery whatever else reads online (a UCSI USB-C port can stay "online" with
# nothing plugged in), else logind's OnExternalPower. BUCHHWIN_POWER_SUPPLY_DIR
# for tests.
power_source() {
  local status answer
  for status in "${BUCHHWIN_POWER_SUPPLY_DIR:-/sys/class/power_supply}"/BAT*/status; do
    if [[ -r $status && $(<"$status") == Discharging ]]; then printf 'battery\n'; return 0; fi
  done
  answer=$(busctl --system get-property org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager \
    OnExternalPower 2>/dev/null) || answer=""
  if [[ $answer == "b true" ]]; then printf 'ac\n'; else printf 'battery\n'; fi
}

# The lid's fallback for a shell that does not answer `ipc call power lidClosed`
# (gave up or could not start): with logind's lid handling off the bind would only
# lock. Suspends as the shell would (IdleService, DisplayLogic.lidClose) when the
# lid is still shut a moment later, no other screen is on and the power source's
# lid setting is "suspend". Without jq, logind or Hyprland's monitor list it only
# locks. Never nested.
lid_fallback_suspends() {
  [[ ${BUCHHWIN_NESTED:-0} == 1 ]] && return 1
  command -v jq >/dev/null 2>&1 || return 1
  local login1=(org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager)
  local answer monitors settings source action
  answer=$(busctl --system get-property "${login1[@]}" LidClosed 2>/dev/null) || return 1
  [[ $answer == "b true" ]] || return 1
  # Captured first, then read.
  monitors=$(hyprctl monitors 2>/dev/null) || return 1
  grep -q '^Monitor ' <<<"$monitors" || return 1
  if awk '$1 == "Monitor" && $2 !~ /^(eDP|LVDS|DSI)/ { found = 1 } END { exit !found }' <<<"$monitors"; then
    return 1
  fi
  source=$(power_source)
  settings="${XDG_CONFIG_HOME:-$HOME/.config}/buchhwin-shell/settings.json"
  action=suspend
  if [[ -s $settings ]]; then
    action=$(jq -r --arg source "$source" '.power[$source].lidAction // "suspend"' "$settings" 2>/dev/null) || return 1
  fi
  [[ $action == suspend ]]
}

case "${1:-}" in
  lid-closed)
    # lock_session ends its process once the session is locked.
    ( lock_session ) || true
    sleep "${BUCHHWIN_LID_FALLBACK_WAIT:-2}"
    if lid_fallback_suspends; then systemctl suspend; fi
    ;;
  logout)
    hypr_dispatch exit 'hl.dsp.exit()'
    ;;
  lock)
    lock_session
    ;;
  suspend)
    systemctl suspend
    ;;
  idle-suspend | idle-screen-off)
    # The fallback swayidle's timeouts (start-shell.sh, after the shell gave up):
    # each acts only while the power source it was set for is the current one.
    [[ $(power_source) == "${2:-}" ]] || exit 0
    if [[ $1 == idle-suspend ]]; then
      systemctl suspend
    else
      hypr_dispatch 'dpms off' 'hl.dsp.dpms({ action = "off" })' >/dev/null
    fi
    ;;
  screen-on)
    hypr_dispatch 'dpms on' 'hl.dsp.dpms({ action = "on" })' >/dev/null
    ;;
  reboot)
    systemctl reboot
    ;;
  poweroff)
    systemctl poweroff
    ;;
  *)
    printf 'Usage: %s {logout|lock|lid-closed|suspend|reboot|poweroff|idle-suspend SOURCE|idle-screen-off SOURCE|screen-on}\n' "$0" >&2
    exit 2
    ;;
esac
