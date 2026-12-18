#!/usr/bin/env bash
set -euo pipefail
here=$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")
# shellcheck source=lib/hypr.sh
source "$here/lib/hypr.sh"
# shellcheck source=lib/xrdb.sh
source "$here/lib/xrdb.sh"
# shellcheck source=lib/nested-guard.sh
source "$here/lib/nested-guard.sh"

# Make a cursor theme the default for applications started later in this session
# (Hyprland children, systemd and D-Bus activated services). It writes the host's
# user environment and X resources, so it guards itself against nested sessions
# (by their files, not only the flag).
if nested_environment; then
  printf 'apply-cursor-env: skipped in a nested test session\n' >&2
  exit 0
fi
theme=${1:?theme}
size=${2:?size}
# The X resource size: XWayland draws its own cursor from it, in real pixels when
# X11 is sharp, so the caller passes e.g. 36 on a 1.5 screen. Defaults to size.
x11size=${3:-$size}
# The compositor's dialect as the shell knows it ("lua" or "legacy"); else asked.
dialect=${4:-}
[[ $theme =~ ^[A-Za-z0-9_.-]+$ && $size =~ ^[0-9]+$ && $x11size =~ ^[0-9]+$ ]] || { printf 'invalid cursor theme or size\n' >&2; exit 2; }
case $dialect in
  lua | legacy) ;;
  *) if hypr_is_lua; then dialect=lua; else dialect=legacy; fi ;;
esac
# The compositor's environment every time: hyprland.lua names its own cursor
# theme, so a config reload puts that one back.
if [[ $dialect == lua ]]; then
  hyprctl eval "hl.env(\"XCURSOR_THEME\", \"$theme\")
hl.env(\"XCURSOR_SIZE\", \"$size\")" >/dev/null
else
  hyprctl --batch "keyword env XCURSOR_THEME,$theme ; keyword env XCURSOR_SIZE,$size" >/dev/null
fi

# X11 applications take XCURSOR_SIZE before Xcursor.size, so while X11 is sharp
# they need the X11 size: launch-app.sh hands it on from this file. Most Wayland
# clients never read the variable. Before the check below: it costs no process.
if [[ -n ${XDG_RUNTIME_DIR:-} ]]; then
  x11file=$XDG_RUNTIME_DIR/buchhwin-shell/x11-cursor-size
  if [[ $x11size != "$size" ]]; then
    # shellcheck disable=SC2174 # only the leaf under the runtime dir needs the mode
    mkdir -p -m 700 -- "${x11file%/*}" && printf '%s\n' "$x11size" >"$x11file"
  else
    rm -f -- "$x11file"
  fi
fi

# Everything below outlives a config reload, and the shell runs this often (start,
# reload, X11 scale change): ~20 processes and a settings change every GTK and
# Flatpak app hears. The last values are kept per compositor instance and X
# display, and a matching run stops here.
stamp=""
if [[ -n ${XDG_RUNTIME_DIR:-} ]]; then
  stamp=$XDG_RUNTIME_DIR/buchhwin-shell/cursor-applied
fi
applied="${HYPRLAND_INSTANCE_SIGNATURE:-} ${DISPLAY:-} $theme $size $x11size"
if [[ -n $stamp && -r $stamp && $(<"$stamp") == "$applied" ]]; then
  exit 0
fi

# --systemd updates the systemd user environment as well.
dbus-update-activation-environment --systemd "XCURSOR_THEME=$theme" "XCURSOR_SIZE=$size"

# XWayland clients draw their cursor from the X resource and GTK apps read their
# own setting; neither reads XCURSOR_THEME from the compositor.
if [[ -n ${DISPLAY:-} ]] && command -v xrdb >/dev/null 2>&1; then
  xrdb_merge "Xcursor.theme: $theme" "Xcursor.size: $x11size"
fi

# Flatpak apps ask the Settings portal, whose gtk backend answers from dconf; the
# portal announces changes, so running apps follow. Only a differing value is
# written: every write is announced to every application.
if command -v gsettings >/dev/null 2>&1; then
  if [[ $(gsettings get org.gnome.desktop.interface cursor-theme 2>/dev/null || true) != "'$theme'" ]]; then
    gsettings set org.gnome.desktop.interface cursor-theme "$theme" 2>/dev/null || true
  fi
  if [[ $(gsettings get org.gnome.desktop.interface cursor-size 2>/dev/null || true) != "$size" ]]; then
    gsettings set org.gnome.desktop.interface cursor-size "$size" 2>/dev/null || true
  fi
fi

# Rewrite only the two cursor keys and keep the rest. One backup
# (`settings.ini.buchhwin-backup`) holds the first version this script changed.
# Written beside the file with its mode and moved into place (removed on early exit).
tmp=""
trap '[[ -n $tmp ]] && rm -f -- "$tmp"' EXIT
for version in 3 4; do
  ini="${XDG_CONFIG_HOME:-$HOME/.config}/gtk-$version.0/settings.ini"
  [[ -f $ini ]] || continue
  grep -q "^gtk-cursor-theme-name=$theme\$" "$ini" && grep -q "^gtk-cursor-theme-size=$size\$" "$ini" && continue
  [[ -e "$ini.buchhwin-backup" ]] || cp -p -- "$ini" "$ini.buchhwin-backup"
  # A linked settings.ini (dotfiles kept with stow and the like) stays a link:
  # the file it points at is the one replaced.
  real=$(readlink -f -- "$ini")
  tmp=$(mktemp -- "$real.XXXXXX")
  sed -e "s/^gtk-cursor-theme-name=.*/gtk-cursor-theme-name=$theme/" \
      -e "s/^gtk-cursor-theme-size=.*/gtk-cursor-theme-size=$size/" "$real" >"$tmp"
  grep -q '^gtk-cursor-theme-name=' "$tmp" || printf 'gtk-cursor-theme-name=%s\n' "$theme" >>"$tmp"
  grep -q '^gtk-cursor-theme-size=' "$tmp" || printf 'gtk-cursor-theme-size=%s\n' "$size" >>"$tmp"
  chmod --reference="$real" -- "$tmp"
  mv -- "$tmp" "$real"
  tmp=""
done

# Written last, so a run that stopped half way is not taken for a done one.
# shellcheck disable=SC2174 # only the leaf (the stamp's folder) needs the mode
if [[ -n $stamp ]] && mkdir -p -m 700 -- "${stamp%/*}" 2>/dev/null; then
  tmp=$(mktemp -- "$stamp.XXXXXX") || exit 0
  printf '%s\n' "$applied" >"$tmp" && mv -- "$tmp" "$stamp"
  tmp=""
fi
