#!/usr/bin/env bash
set -euo pipefail

# Tell X11 clients the scale the screen really runs at, or stop telling them.
#
# With Settings > Displays > "Sharp X11 applications" on, XWayland draws in real
# pixels and reports 96 DPI, so X11 windows come up too small on a scaled screen.
# `Xft.dpi` reaches X11 clients only (GTK, Qt, Java on X11); GDK_SCALE or
# QT_SCALE_FACTOR would reach Wayland clients too and double their scale.
#   apply-x11-dpi.sh 144     Xft.dpi: 144 (a screen at 1.5)
#   apply-x11-dpi.sh reset   Xft.dpi: 96, which is what X11 assumes anyway
# Only applications started afterwards read it. It writes the host's resource
# database, so it refuses nested sessions (scripts/lib/nested-guard.sh).
# A reset writes 96 rather than removing the key: every writer merges, taking
# turns through the lock in lib/xrdb.sh (a snapshot reload undid the cursor's keys).
here=$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")
# shellcheck source=lib/nested-guard.sh
source "$here/lib/nested-guard.sh"
if nested_environment; then
  printf 'apply-x11-dpi: skipped in a nested test session\n' >&2
  exit 0
fi
want=${1:?dpi or reset}
[[ $want == reset || $want =~ ^[0-9]{2,3}$ ]] || { printf 'invalid dpi: %s\n' "$want" >&2; exit 2; }
[[ $want == reset ]] && want=96

# Steam reads neither Xft.dpi nor a toolkit scale and draws at 1x with X11 sharp.
# STEAM_FORCE_DESKTOPUI_SCALING is read by Steam alone; launch-app.sh hands it on
# from this file (removed again by a reset). Needs neither DISPLAY nor xrdb.
if [[ -n ${XDG_RUNTIME_DIR:-} ]]; then
  steam_file=$XDG_RUNTIME_DIR/buchhwin-shell/steam-scale
  if (( want > 96 )); then
    # shellcheck disable=SC2174 # only the leaf under the runtime dir needs the mode
    mkdir -p -m 700 -- "${steam_file%/*}" && awk -v d="$want" 'BEGIN { printf "%.3g\n", d / 96 }' > "$steam_file"
  else
    rm -f -- "$steam_file"
  fi
fi

if [[ -z ${DISPLAY:-} ]] || ! command -v xrdb >/dev/null 2>&1; then
  exit 0
fi
# shellcheck source=lib/xrdb.sh
source "$here/lib/xrdb.sh"
xrdb_merge "Xft.dpi: $want"
