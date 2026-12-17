# shellcheck shell=bash
# One writer at a time for the X resource database: `xrdb -merge` rewrites the
# whole property, so two merges at once (cursor and DPI) lose each other's keys.
# Source this file and call xrdb_merge with the lines to merge.
# `-nocpp`: plain resources, and cpp costs three processes and expands macros
# inside values ("linux" became "1"). After `-merge`, where the tests' stand-in
# xrdb finds the mode as its first argument.
xrdb_merge() {
  local lock=${XDG_RUNTIME_DIR:-/tmp}/buchhwin-shell-xrdb.lock
  if command -v flock >/dev/null 2>&1; then
    printf '%s\n' "$@" | flock -w 5 "$lock" xrdb -merge -nocpp - 2>/dev/null || true
  else
    printf '%s\n' "$@" | xrdb -merge -nocpp - 2>/dev/null || true
  fi
}
