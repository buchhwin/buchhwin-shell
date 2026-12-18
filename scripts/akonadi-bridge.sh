#!/usr/bin/env bash
set -euo pipefail

# The native Akonadi bridge (scripts/akonadi-bridge.cpp) calendar-helper.py
# writes through where KDE's Akonadi Python bindings are not packaged (Arch).
#
#   akonadi-bridge.sh path     build when needed, then print the program's path
#   akonadi-bridge.sh build    only build
#   akonadi-bridge.sh status   what is built, and for which libraries
#
# Built on demand, never at login: calendar-helper.py asks for the path when the
# dashboard first opens (and again on an open while no way to write was found)
# and before a save. One
# build per source and installed Akonadi, KCoreAddons and Qt, cached, so the
# first ask after an upgrade rebuilds (a few seconds). A failed build leaves its
# compiler output in the cache's build.log and the calendar read-only.

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
name=akonadi-bridge
source_file=$project_dir/scripts/$name.cpp
cache_dir=${XDG_CACHE_HOME:-$HOME/.cache}/buchhwin-shell/$name
include_dir=${BUCHHWIN_INCLUDE_DIR:-/usr/include}
headers=("$include_dir/KPim6/AkonadiCore/akonadi_version.h" "$include_dir/KF6/KCoreAddons/kcoreaddons_version.h")

log() { printf 'akonadi-bridge: %s\n' "$*" >&2; }

# One build per source and per installed version of what it links.
build_key() {
  { pkg-config --modversion Qt6Core 2>/dev/null || true; cat -- "${headers[@]}" "$source_file" 2>/dev/null || true; } | sha256sum | cut -c1-16
}

program_path() {
  printf '%s/%s/%s\n' "$cache_dir" "$(build_key)" "$name"
}

build() {
  local target
  target=$(program_path)
  # A build for these libraries is there: nothing to build, so no tools needed either.
  [[ -x $target ]] && return 0
  local missing=() header
  command -v g++ >/dev/null || missing+=(g++)
  command -v pkg-config >/dev/null || missing+=(pkg-config)
  for header in "${headers[@]}"; do
    [[ -r $header ]] || missing+=("$header")
  done
  if (( ${#missing[@]} )); then
    log "cannot build without: ${missing[*]}"
    return 1
  fi
  mkdir -p -- "$cache_dir"
  # The shell's check and a save can ask at the same moment: one compiles, the
  # other waits for it and finds the program.
  exec {lock}>"$cache_dir/.lock"
  flock "$lock"
  [[ -x $target ]] && return 0
  local flags
  flags=$(pkg-config --cflags Qt6Core) || { log "pkg-config does not know Qt6Core"; return 1; }
  mkdir -p -- "$(dirname -- "$target")"
  local partial=$target.partial
  # shellcheck disable=SC2086 # pkg-config's flags are words on purpose
  if ! g++ -std=c++20 -O2 -fPIC -s -o "$partial" "$source_file" $flags \
      -I"$include_dir/KPim6/AkonadiCore" -I"$include_dir/KF6/KCoreAddons" \
      -lKPim6AkonadiCore -lKF6CoreAddons -lQt6Core >"$cache_dir/build.log" 2>&1; then
    rm -f -- "$partial"
    log "build failed, see $cache_dir/build.log"
    return 1
  fi
  mv -f -- "$partial" "$target"
  rm -f -- "$cache_dir/build.log"
  # Older builds are for libraries that are gone.
  local dir
  for dir in "$cache_dir"/*/; do
    [[ $dir == "$(dirname -- "$target")/" ]] || rm -rf -- "$dir"
  done
  log "built $target"
}

case ${1:-path} in
  path) build && program_path ;;
  build) build ;;
  status)
    target=$(program_path)
    printf 'built: %s\n' "$([[ -x $target ]] && printf '%s' "$target" || printf 'no')"
    [[ -r $cache_dir/build.log ]] && printf 'last failed build: %s\n' "$cache_dir/build.log"
    exit 0
    ;;
  *) printf 'usage: akonadi-bridge.sh path|build|status\n' >&2; exit 2 ;;
esac
