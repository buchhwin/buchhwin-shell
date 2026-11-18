# shellcheck shell=bash
# Helpers for scripts that must work with both Hyprland configuration formats:
# legacy hyprland.conf (dispatch/keyword) and hyprland.lua (Lua expressions,
# required from Hyprland 0.57). Source this file.

hypr_is_lua() {
  [[ $(hyprctl eval 'return 1' 2>/dev/null) == ok ]]
}

# hypr_dispatch LEGACY LUA
hypr_dispatch() {
  if hypr_is_lua; then hyprctl dispatch "$2"; else hyprctl dispatch "$1"; fi
}

# Whether the installed Hyprland still reads hyprland.conf: up to 0.56.
# 0.57 reads every config file as Lua, and hyprland.conf fails on its first
# comment there (scripts/test.sh, and the session launcher's fallback since
# round 22). An unreadable version counts as an older one. awk reads all of
# the output, so pipefail sees no SIGPIPE (testing.md pitfall 15).
hypr_reads_conf() {
  local version
  version=$(Hyprland --version 2>/dev/null | awk 'NR == 1 { print $2 }') || version=""
  [[ $version =~ ^([0-9]+)\.([0-9]+) ]] || return 0
  (( BASH_REMATCH[1] == 0 && BASH_REMATCH[2] < 57 ))
}
