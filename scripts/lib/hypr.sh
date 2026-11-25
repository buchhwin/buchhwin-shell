# shellcheck shell=bash
# Helpers for scripts that must speak to a Hyprland in either dialect: the
# legacy one (dispatch/keyword) or the Lua one of hyprland.lua (Lua
# expressions). Source this file.

hypr_is_lua() {
  [[ $(hyprctl eval 'return 1' 2>/dev/null) == ok ]]
}

# hypr_dispatch LEGACY LUA
hypr_dispatch() {
  if hypr_is_lua; then hyprctl dispatch "$2"; else hyprctl dispatch "$1"; fi
}
