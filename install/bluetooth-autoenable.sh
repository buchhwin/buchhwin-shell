#!/usr/bin/env bash
set -euo pipefail

# Optional, system-wide: stop BlueZ powering the adapter on at every boot, so
# Bluetooth is where you left it. Called by install/system-install.sh
# --bluetooth-manual / --bluetooth-auto.
#
#   bluetooth-autoenable.sh off|on|status [--root DIR]
#
# BlueZ's own `[Policy] AutoEnable` defaults to true (commented out in the shipped
# main.conf), so every boot powers the adapter up whatever the session did.
# In main.conf itself: bluetoothd reads no main.conf.d/ (an old drop-in is
# removed here), and package managers keep an edited main.conf over upgrades.
# `off` keeps a copy (main.conf.before-buchhwin), comments out any AutoEnable in
# [Policy] and adds `AutoEnable=false` under a marker line; `on` takes exactly
# that back.
#
# --root DIR works below DIR without root rights (tests).

conf=/etc/bluetooth/main.conf
old_drop=/etc/bluetooth/main.conf.d/50-buchhwin-autoenable.conf
marker='# Managed by buchhwin-shell (install/bluetooth-autoenable.sh): Bluetooth stays where you leave it'
# Above a [Policy] header this script added to a main.conf without one, so
# `on` takes the header back too.
added='# Added by buchhwin-shell (install/bluetooth-autoenable.sh): the section below'
# What an AutoEnable line this script commented out starts with.
tag='#buchhwin-shell: '

action=${1:-}
shift || true
root=""
while (( $# )); do
  case "$1" in
    --root) root=${2:?--root needs a directory}; shift 2 ;;
    *) printf 'Unknown option: %s\n' "$1" >&2; exit 2 ;;
  esac
done
[[ -n $root ]] && root=$(realpath -m -- "$root")
target="$root$conf"
backup="$target.before-buchhwin"
stale="$root$old_drop"

# The drop-in of the earlier version, when it is that version's.
remove_stale_drop() {
  if [[ -e $stale ]] && grep -qF '# Managed by buchhwin-shell (install/bluetooth-autoenable.sh)' "$stale"; then
    rm -f -- "$stale"
    rmdir -- "$(dirname -- "$stale")" 2>/dev/null || true
    printf 'Removed %s, which BlueZ never read.\n' "$stale"
  fi
}

# rewrite AWK-PROGRAM: main.conf through awk, written back in place so the
# file keeps its owner, mode and SELinux label.
rewrite() {
  local tmp
  tmp=$(mktemp)
  if ! awk -v marker="$marker" -v added="$added" -v tag="$tag" "$1" "$target" > "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
  cat -- "$tmp" > "$target"
  rm -f -- "$tmp"
}

managed() { [[ -e $target ]] && grep -qxF -- "$marker" "$target"; }

case "$action" in
  off)
    remove_stale_drop
    if [[ ! -e $target ]]; then
      # Writing one would conflict with the file the package installs later.
      printf 'No %s: BlueZ is not installed. Nothing changed.\n' "$target" >&2
      exit 1
    fi
    [[ -e $backup ]] || cp -a -- "$target" "$backup"
    # Our own lines from an earlier run go first, then an active AutoEnable in
    # [Policy] is commented out and ours goes under the header (or a section is added).
    rewrite '
      skip { skip = 0; next }
      $0 == marker || $0 == added { skip = 1; next }
      /^[[:space:]]*\[/ {
        policy = ($0 ~ /^[[:space:]]*\[Policy\][[:space:]]*$/)
        print
        if (policy && !done) { print marker; print "AutoEnable=false"; done = 1 }
        next
      }
      policy && /^[[:space:]]*AutoEnable[[:space:]]*=/ { print tag $0; next }
      { print }
      END { if (!done) { print added; print "[Policy]"; print marker; print "AutoEnable=false" } }'
    printf 'Set AutoEnable=false in %s - Bluetooth stays where you leave it.\n' "$target"
    printf 'It takes effect on the next boot (the file as it was: %s).\n' "$backup"
    ;;
  on)
    remove_stale_drop
    if managed || { [[ -e $target ]] && grep -q "^$tag" "$target"; }; then
      rewrite '
        skip { skip = 0; next }
        $0 == marker || $0 == added { skip = 1; next }
        index($0, tag) == 1 { print substr($0, length(tag) + 1); next }
        { print }'
      printf 'Took AutoEnable=false out of %s - BlueZ powers the adapter on at boot again.\n' "$target"
      # The copy has done its job once the file is the same again.
      if [[ -e $backup ]] && cmp -s -- "$backup" "$target"; then
        rm -f -- "$backup"
      fi
    else
      printf 'Nothing of this project in %s\n' "$target"
    fi
    ;;
  status)
    if managed; then
      printf 'installed: %s\n' "$target"
      grep -hE '^\s*AutoEnable' "$target" 2>/dev/null || true
    else
      printf 'absent: %s (BlueZ decides, and its default is on)\n' "$target"
    fi
    [[ -e $stale ]] && printf 'stale: %s (BlueZ does not read it; off or on removes it)\n' "$stale"
    true
    ;;
  *)
    printf 'Usage: %s off|on|status [--root DIR]\n' "$0" >&2
    exit 2
    ;;
esac
