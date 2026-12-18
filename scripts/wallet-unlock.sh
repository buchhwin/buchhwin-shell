#!/usr/bin/env bash
# The KDE wallet as the Secret Service sees it: is the collection open, and if
# it is not, ask ksecretd to open it.
#
#   wallet-unlock.sh status
#       One line, exit 0 open, 1 locked, 2 no secret service on the bus,
#       3 lock state unreadable. Starts nothing.
#   wallet-unlock.sh ensure [--prompt] [--wait S] [--timeout S]
#       Waits up to --wait seconds (default 0) for the wallet's service (below)
#       to have an owner. If the collection is locked, calls Secret.Service.Unlock:
#       a ksecretd that holds the login password (pam_kwallet5) answers with
#       the wallet open, one that does not answers with a prompt path. With
#       --prompt that prompt is followed (Secret.Prompt.Prompt), ksecretd shows
#       its password dialog, and the lock state is polled for up to --timeout
#       seconds (default 60) or until the prompt is gone. Exit codes as for
#       status; the line says what happened:
#         open (already) | open (after unlock) | open (after prompt, N s)
#         locked (no prompt offered) | locked (prompt not followed)
#         locked (prompt dismissed) | locked (timed out) | no service | unreadable
#
# Why one script: session-init.sh, launch-chromium.sh and session-check.sh ask the
# same question, and Chromium treats a wallet it cannot open as gone and encrypts
# with a fallback key (a logout from everything). Nothing that stores secrets may
# start before this says "open".
# Every call is `--auto-start=no`: a plain call to an activatable name would start
# a second ksecretd without the password. Name owners are asked of the bus itself.
# Which name: on Fedora ksecretd owns org.freedesktop.secrets; on Arch
# gnome-keyring usually does (no kdewallet collection). ksecretd's own name,
# org.kde.ksecretd, serves the same objects everywhere; the generic name only
# counts when the KDE daemon holds it.
set -uo pipefail

collection=/org/freedesktop/secrets/collection/kdewallet
busctl_q() { busctl --user --auto-start=no --no-pager --timeout=3 "$@" 2>/dev/null; }

# The bus driver's own questions: never activates anything, and far cheaper than
# `busctl list`.
driver() { busctl_q call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus "$@"; }
has_owner() { [[ $(driver NameHasOwner s "$1") == "b true" ]]; }
# The process name of a name's owner (what `busctl list` shows as PROCESS),
# nothing when it has none.
owner_process() {
  local unique pid
  unique=$(driver GetNameOwner s "$1") || return 1
  unique=${unique#s }
  unique=${unique//\"/}
  [[ $unique == :* ]] || return 1
  pid=$(driver GetConnectionUnixProcessID s "$unique") || return 1
  pid=${pid#u }
  [[ $pid =~ ^[0-9]+$ ]] || return 1
  cat "/proc/$pid/comm" 2>/dev/null
}

# The name to talk to, set by owned().
bus=""
owned() {
  bus=""
  if has_owner org.kde.ksecretd; then
    bus=org.kde.ksecretd
  elif [[ $(owner_process org.freedesktop.secrets) =~ ^(ksecretd|kwalletd) ]]; then
    bus=org.freedesktop.secrets
  fi
  [[ -n $bus ]]
}
# true, false, or nothing when the property cannot be read.
locked() {
  busctl_q get-property "$bus" "$collection" org.freedesktop.Secret.Collection Locked \
    | awk '{ print $2 }'
}
# Asks for the collection to be unlocked. Prints the prompt path from the
# reply ("/" when none was needed), nothing when the call failed or the reply
# ended in anything that is not an object path.
unlock() {
  local path
  path=$(busctl_q call "$bus" /org/freedesktop/secrets org.freedesktop.Secret.Service \
    Unlock ao 1 "$collection" | tail -n 1 | awk '{ print $NF }' | tr -d '"')
  [[ $path == /* ]] && printf '%s\n' "$path"
}
# Follows the prompt: ksecretd shows its dialog and replies at once; the
# outcome shows in the lock state, and the prompt object goes away when the
# dialog is answered or dismissed.
follow() {
  busctl_q call "$bus" "$1" org.freedesktop.Secret.Prompt Prompt s "" >/dev/null
}
prompt_alive() { busctl_q introspect "$bus" "$1" >/dev/null; }

report() { printf '%s\n' "$1"; exit "$2"; }

status() {
  owned || report "no service" 2
  case $(locked) in
    false) report "open" 0 ;;
    true) report "locked" 1 ;;
    *) report "unreadable" 3 ;;
  esac
}

ensure() {
  local prompt=0 wait=0 timeout=60
  while (( $# )); do
    case $1 in
      --prompt) prompt=1 ;;
      --wait) wait=${2:-0}; shift ;;
      --timeout) timeout=${2:-60}; shift ;;
      *) printf 'wallet-unlock: unknown option %s\n' "$1" >&2; exit 64 ;;
    esac
    shift
  done
  local deadline=$(( $(date +%s) + wait ))
  until owned; do
    (( $(date +%s) < deadline )) || report "no service" 2
    sleep 0.1
  done
  local state path started now
  state=$(locked)
  [[ $state == false ]] && report "open (already)" 0
  [[ $state == true ]] || report "unreadable" 3
  path=$(unlock)
  state=$(locked)
  [[ $state == false ]] && report "open (after unlock)" 0
  [[ -n $path && $path != / ]] || report "locked (no prompt offered)" 1
  (( prompt )) || report "locked (prompt not followed)" 1
  follow "$path"
  started=$(date +%s)
  while :; do
    state=$(locked)
    now=$(date +%s)
    [[ $state == false ]] && report "open (after prompt, $(( now - started )) s)" 0
    if ! prompt_alive "$path"; then
      # Answered between the two reads: the prompt is gone and the wallet open.
      [[ $(locked) == false ]] && report "open (after prompt, $(( $(date +%s) - started )) s)" 0
      report "locked (prompt dismissed)" 1
    fi
    (( now - started < timeout )) || report "locked (timed out)" 1
    sleep 0.5
  done
}

case ${1:-} in
  status) status ;;
  ensure) shift; ensure "$@" ;;
  *) printf 'usage: wallet-unlock.sh status | ensure [--prompt] [--wait S] [--timeout S]\n' >&2; exit 64 ;;
esac
