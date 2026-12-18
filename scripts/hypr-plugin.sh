#!/usr/bin/env bash
set -euo pipefail

# The project's Hyprland plugin (hypr/plugins/xcursor-scale: X11 pointers at
# the right size while X11 is sharp), built against the Hyprland that is
# installed and loaded into the one that runs.
#
#   hypr-plugin.sh load     build when needed, then load (scripts/session-init.sh
#                           while Sharp X11 is on, the shell when it is switched on)
#   hypr-plugin.sh build    only build
#   hypr-plugin.sh status   what is built, for which Hyprland, and whether it is loaded
#
# Built here because a patched Hyprland was undone by every package upgrade: a
# plugin compiles against the installed headers (`pkg-config hyprland`) in
# seconds, so the login after an upgrade rebuilds it. One build per Hyprland and
# source, cached. Hyprland refuses a build for another version (API hash), which
# only leaves the pointer big; a failed build logs why and the session goes on.

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
name=xcursor-scale
source_file=$project_dir/hypr/plugins/$name/main.cpp
cache_dir=${XDG_CACHE_HOME:-$HOME/.cache}/buchhwin-shell/plugins
# BUCHHWIN_HYPR_HEADERS (another version.h) or BUCHHWIN_INCLUDE_DIR (as for doctor.sh)
# point elsewhere (tests).
headers=${BUCHHWIN_HYPR_HEADERS:-${BUCHHWIN_INCLUDE_DIR:-/usr/include}/hyprland/src/version.h}
pkg_modules=(hyprland pixman-1 libdrm libinput wayland-server xkbcommon)

log() { printf 'hypr-plugin: %s\n' "$*" >&2; }

# One build per installed Hyprland (its version line and its headers) and
# per source.
build_key() {
  { Hyprland --version 2>/dev/null | head -n 1; cat -- "$headers" "$source_file"; } | sha256sum | cut -c1-16
}

plugin_path() {
  printf '%s/%s/%s.so\n' "$cache_dir" "$(build_key)" "$name"
}

# One build and load at a time (login and the Settings switch can both ask): the
# second waits for the first, then finds its build and its plugin loaded. Held
# until the script ends.
lock_fd=""
hold_lock() {
  [[ -n $lock_fd ]] && return 0
  mkdir -p -- "$cache_dir"
  exec {lock_fd}>"$cache_dir/.lock"
  flock "$lock_fd"
}

build() {
  local missing=()
  command -v g++ >/dev/null || missing+=(g++)
  command -v pkg-config >/dev/null || missing+=(pkg-config)
  [[ -r $headers ]] || missing+=("$headers")
  if (( ${#missing[@]} )); then
    log "cannot build without: ${missing[*]}"
    return 1
  fi
  local target flags
  target=$(plugin_path)
  [[ -s $target ]] && return 0
  hold_lock
  [[ -s $target ]] && return 0
  flags=$(pkg-config --cflags "${pkg_modules[@]}") || { log "pkg-config does not know ${pkg_modules[*]}"; return 1; }
  mkdir -p -- "$(dirname -- "$target")"
  # A file of its own, moved into place only when whole.
  local partial
  partial=$(mktemp -- "$target.partial.XXXXXX")
  # shellcheck disable=SC2086 # pkg-config's flags are words on purpose
  if ! g++ -shared -fPIC --no-gnu-unique -std=c++26 -O2 -o "$partial" "$source_file" $flags; then
    rm -f -- "$partial"
    log "build failed for $(Hyprland --version 2>/dev/null | head -n 1)"
    return 1
  fi
  chmod 644 -- "$partial"
  mv -f -- "$partial" "$target"
  # Older builds are for a Hyprland that is gone.
  local dir
  for dir in "$cache_dir"/*/; do
    [[ $dir == "$(dirname -- "$target")/" ]] || rm -rf -- "$dir"
  done
  log "built $target"
}

# Captured first, then read: `| grep -q` under pipefail could see SIGPIPE.
loaded() {
  local list
  list=$(hyprctl plugin list 2>/dev/null) || return 1
  grep -qF "Plugin $name by" <<<"$list"
}

load() {
  # The host's plugin is the session's (session-init.sh, the shell's Sharp X11
  # switch); a nested session leaves its compositor alone.
  if [[ ${BUCHHWIN_NESTED:-0} == 1 ]]; then log "nested session: not loaded"; return 0; fi
  # Loaded already: nothing to build. After an upgrade without a new login the
  # build would be for the installed Hyprland, which the running one refuses.
  loaded && return 0
  hold_lock
  # Another load may have finished while this one waited.
  loaded && return 0
  build || return 1
  local target answer
  target=$(plugin_path)
  answer=$(hyprctl plugin load "$target" 2>&1) || true
  if [[ $answer != ok* ]]; then
    log "Hyprland did not load $target: $answer"
    return 1
  fi
  log "loaded $target"
}

status() {
  local target
  target=$(plugin_path)
  printf 'hyprland: %s\n' "$(Hyprland --version 2>/dev/null | head -n 1)"
  printf 'built:    %s\n' "$([[ -s $target ]] && printf '%s' "$target" || printf 'no')"
  printf 'loaded:   %s\n' "$(loaded && printf yes || printf no)"
}

case ${1:-load} in
  load) load ;;
  build) build ;;
  status) status ;;
  *) printf 'usage: hypr-plugin.sh load|build|status\n' >&2; exit 2 ;;
esac
