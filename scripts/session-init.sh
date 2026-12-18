#!/usr/bin/env bash
set -uo pipefail

# Login session setup, started once by the Hyprland config:
#   session-init.sh SHELL_PATH
# Exports the compositor environment to systemd/D-Bus activated services, starts
# the shell as soon as that is done (a slow portal must not keep the screen
# black), then hands the wallet the login, waits for the secret service,
# restarts the portal, opens the wallet and starts the autostart apps. Failed steps are reported and skipped.
# Nested sessions never run this (they start start-shell.sh directly).
project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
shell_path=${1:-}
shell_started=0

# Login timeline for a slow start (scripts/session-check.sh prints it); the
# previous login stays as .old.
startup_log="${XDG_STATE_HOME:-$HOME/.local/state}/buchhwin-shell/startup.log"
mkdir -p -- "$(dirname -- "$startup_log")" 2>/dev/null || true
[[ -e $startup_log ]] && mv -f -- "$startup_log" "$startup_log.old" 2>/dev/null
# The clock from bash itself (no `date` forks); EPOCHREALTIME's digits only.
start_us=${EPOCHREALTIME//[!0-9]/}
mark() {
  local now=${EPOCHREALTIME//[!0-9]/}
  printf '%(%H:%M:%S)T +%5sms %s\n' -1 "$(( (${now:-0} - ${start_us:-0}) / 1000 ))" "$*" >> "$startup_log" 2>/dev/null || true
}
# The compositor's pid from the lock file beside its socket (pid, then display).
hyprland_pid=""
read -r hyprland_pid 2>/dev/null <"${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr/${HYPRLAND_INSTANCE_SIGNATURE:-}/hyprland.lock" || true
mark "session-init started (Hyprland ${HYPRLAND_INSTANCE_SIGNATURE:-unknown}${hyprland_pid:+, pid $hyprland_pid})"

start_shell() {
  (( shell_started )) && return 0
  shell_started=1
  [[ -n $shell_path ]] || return 0
  setsid -f "$project_dir/scripts/start-shell.sh" "$shell_path" </dev/null >/dev/null 2>&1
  mark "shell started"
}
trap 'start_shell; mark "session-init finished"' EXIT

step() {
  local label=$1
  shift
  "$@" || printf 'session-init: step failed (%s): %s\n' "$?" "$*" >&2
  mark "$label"
}

if [[ ${BUCHHWIN_NESTED:-0} == 1 ]]; then
  printf 'session-init: nested session, only starting the shell\n' >&2
  exit 0
fi

# Cursor theme from the shell settings, before the environment is exported.
settings="${XDG_CONFIG_HOME:-$HOME/.config}/buchhwin-shell/settings.json"
# A broken settings file must not stop the setup, and "broken" includes empty:
# jq exits 0 on a zero-byte file, so the values are checked, not the status.
XCURSOR_THEME=""
XCURSOR_SIZE=""
if command -v jq >/dev/null 2>&1 && [[ -s $settings ]]; then
  XCURSOR_THEME=$(jq -r '.appearance.cursorTheme // "breeze_cursors"' "$settings" 2>/dev/null) || XCURSOR_THEME=""
  XCURSOR_SIZE=$(jq -r '.appearance.cursorSize // 24' "$settings" 2>/dev/null) || XCURSOR_SIZE=""
fi
[[ -n $XCURSOR_THEME && $XCURSOR_THEME != null ]] || XCURSOR_THEME=breeze_cursors
[[ $XCURSOR_SIZE =~ ^[0-9]+$ ]] || XCURSOR_SIZE=24
export XCURSOR_THEME XCURSOR_SIZE
# Not waited for: Hyprland is still modesetting and answers late; the shell sends
# the same call itself once its settings are loaded.
hyprctl setcursor "$XCURSOR_THEME" "$XCURSOR_SIZE" >/dev/null 2>&1 &
mark "cursor set"

# X11 pointers at the right size while X11 is sharp: the project's Hyprland
# plugin (scripts/hypr-plugin.sh), rebuilt after an upgrade and loaded. Only with
# Sharp X11 on (display.xwaylandSharp, off by default): otherwise no compile
# after an upgrade and no hooks in the compositor; the shell loads it when the
# switch goes on. Not waited for; it logs to a file of its own.
x11_sharp=false
if command -v jq >/dev/null 2>&1 && [[ -s $settings ]]; then
  [[ $(jq -r '.display.xwaylandSharp' "$settings" 2>/dev/null) == true ]] && x11_sharp=true
fi
if $x11_sharp; then
  setsid -f "$project_dir/scripts/hypr-plugin.sh" load </dev/null \
    >"$(dirname -- "$startup_log")/hypr-plugin.log" 2>&1
  mark "plugin started"
fi

# PAM_KWALLET5_LOGIN is what pam_kwallet_init (plasma-kwallet-pam.service) needs
# to hand the session to the ksecretd pam_kwallet5 started. It passes *this*
# environment on, and ksecretd is a Qt program: without XDG_SESSION_TYPE and
# QT_QPA_PLATFORM it never reaches the bus.
export XDG_SESSION_TYPE=${XDG_SESSION_TYPE:-wayland}
session_variables=(
  DISPLAY WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE
  XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP DESKTOP_SESSION XDG_SESSION_TYPE
  QT_QPA_PLATFORM QT_QPA_PLATFORMTHEME XCURSOR_THEME XCURSOR_SIZE
  XDG_CONFIG_DIRS PAM_KWALLET5_LOGIN
)
# The prompt's accent copy (set by hyprland.lua while it exists), for terminals
# the user manager starts.
if [[ -n ${STARSHIP_CONFIG:-} ]]; then session_variables+=(STARSHIP_CONFIG); fi
step "environment imported" systemctl --user import-environment "${session_variables[@]}"
step "D-Bus activation environment" dbus-update-activation-environment --systemd "${session_variables[@]}"

# Queued, not waited for: the shell needs nothing the target pulls in, and
# what is ordered after it (autostart) waits for it all the same.
step "session target" systemctl --user start --no-block buchhwin-shell-session.target

# The shell starts before the wallet, Citrix and portal work, which can take
# long on a cold boot; it needs none of them for its first frame.
start_shell

# KWallet: pam_kwallet5 started `ksecretd --pam-login` with the login password;
# pam_kwallet_init (plasma-kwallet-pam.service, static, only pulled in by Plasma)
# hands it the session environment. Started right after the shell, because
# ksecretd is both the secret service and the Secret portal's backend. Skipped
# without the unit or the socket. On Arch gnome-keyring may own
# org.freedesktop.secrets; the wallet is reached through ksecretd's own name.
# Asked once here for the steps below (each `systemctl cat` costs ~20 ms).
pam_wallet=0
if [[ -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/kwallet5.socket" ]] \
   && systemctl --user cat plasma-kwallet-pam.service >/dev/null 2>&1; then
  pam_wallet=1
fi
if (( pam_wallet )); then
  step "kwallet handed the login" systemctl --user start plasma-kwallet-pam.service
fi
# Citrix's daemons leave stale pid locks when killed, and Citrix Workspace then
# stays white; cleared before autostart. A start from the shell clears them
# itself first (launch-app.sh, citrix-locks.py --before-start).
if [[ -d $HOME/.ICAClient/.tmp ]]; then
  moved_locks=$(python3 "$project_dir/scripts/citrix-locks.py" 2>&1)
  mark "citrix locks checked${moved_locks:+: ${moved_locks//$'\n'/, }}"
fi

# The portal restart below must find the Secret backend on the bus: on Fedora its
# name has no service file (an early portal has no Secret portal all session), on
# Arch an early restart could activate a second ksecretd without the password.
# Up to 3 s, 10 s while the PAM-started ksecretd runs. NameHasOwner starts
# nothing, unlike `status` or a call to an activatable name.
name_owned() {
  [[ $(busctl --user --auto-start=no --no-pager --timeout=3 call org.freedesktop.DBus /org/freedesktop/DBus \
         org.freedesktop.DBus NameHasOwner s "$1" 2>/dev/null) == "b true" ]]
}
wait_for_secrets() {
  (( pam_wallet )) || return 0
  local waited=0 limit=3000
  while (( waited < limit )); do
    { name_owned org.kde.ksecretd || name_owned org.freedesktop.secrets; } \
      && name_owned org.freedesktop.impl.portal.desktop.kwallet && break
    sleep 0.1
    waited=$(( waited + 100 ))
    if (( waited == 3000 )) && pgrep -u "$(id -u)" -x ksecretd >/dev/null 2>&1; then
      limit=10000
    fi
  done
  if name_owned org.freedesktop.impl.portal.desktop.kwallet; then
    mark "secret service and its portal backend on the bus (${waited} ms)"
  else
    # pgrep -c prints 0 itself when it finds none (and exits 1).
    mark "secret service NOT on the bus after $(( waited / 1000 )) s ($(pgrep -c -u "$(id -u)" -x ksecretd 2>/dev/null || true) ksecretd running)"
  fi
}
wait_for_secrets
step "portal (Hyprland)" timeout 20 systemctl --user start xdg-desktop-portal-hyprland.service
# A portal left from an earlier session keeps its old routing; restart it so
# Secret requests reach KWallet.
step "portal restarted" timeout 20 systemctl --user restart xdg-desktop-portal.service
# The polkit agent needs neither the wallet nor autostart; queued, not waited for,
# so an early admin prompt finds it.
step "polkit agent" systemctl --user start --no-block plasma-polkit-agent.service

# The wallet, after the shell is up and before anything storing secrets starts
# (autostart, Brave via launch-brave.sh). ksecretd opens it with the login
# password; else wallet-unlock.sh asks and follows the prompt now, on a desktop.
# Chromium treats a wallet it cannot open as gone and re-encrypts with a fallback
# key (a logout from everything), hence this wait.
wallet_step() {
  (( pam_wallet )) || return 0
  local tool="$project_dir/scripts/wallet-unlock.sh" result status
  [[ -x $tool ]] || { mark "kwallet: scripts/wallet-unlock.sh missing, wallet state unknown"; return 0; }
  result=$("$tool" ensure --prompt --wait 3 --timeout 90 2>/dev/null)
  status=$?
  case $status in
    0) mark "kwallet unlocked: $result" ;;
    1) mark "kwallet LOCKED: $result - applications that store secrets will ask for the password; Brave refuses to start" ;;
    2) mark "kwallet NOT available: $result" ;;
    *) mark "kwallet: $result" ;;
  esac
}
wallet_step

# Standard XDG autostart. Entries useless here (scripts/lib/autostart-skip.sh) are
# kept out: by install.sh's drop-in (a condition on XDG_CURRENT_DESKTOP), else by
# a runtime mask the session launcher undoes at logout. A mask reloads the user
# manager, so only entries this system has are masked.
# shellcheck source=lib/autostart-skip.sh
source "$project_dir/scripts/lib/autostart-skip.sh"
mapfile -t listed_units < <(autostart_skip_units)
autostart_dirs=("${XDG_CONFIG_HOME:-$HOME/.config}")
IFS=: read -r -a config_dirs <<<"${XDG_CONFIG_DIRS:-/etc/xdg}"
autostart_dirs+=("${config_dirs[@]}")
skipped_units=()
for index in "${!BUCHHWIN_AUTOSTART_SKIP[@]}"; do
  unit=${listed_units[index]:-}
  [[ -n $unit ]] || continue
  [[ -e ${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/$unit.d/buchhwin-shell.conf ]] && continue
  for dir in "${autostart_dirs[@]}"; do
    if [[ -n $dir && -e $dir/autostart/${BUCHHWIN_AUTOSTART_SKIP[index]}.desktop ]]; then
      skipped_units+=("$unit")
      break
    fi
  done
done
if (( ${#skipped_units[@]} )); then
  step "autostart entries masked" systemctl --user mask --runtime "${skipped_units[@]}"
  systemctl --user stop "${skipped_units[@]}" 2>/dev/null || true
fi
# xdg-desktop-autostart.target refuses manual starts; this target wants it.
step "XDG autostart" systemctl --user start buchhwin-shell-autostart.target

# A legacy generic Hyprland service from an older setup: stop it for this session
# only, never disable or delete it.
systemctl --user stop buchhwin-shell.service 2>/dev/null || true
