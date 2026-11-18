#!/usr/bin/env bash
set -euo pipefail

# Start Kitty with this session's appearance and a dedicated Zsh profile, so
# Fastfetch and history stay independent from other desktop sessions. The
# palette follows the shell theme (dark, light or automatic).
# The path as it was called, and no process for it unless this file itself
# is a link: this is on the path of every terminal (as in launch-default.sh).
self=${BASH_SOURCE[0]}
[[ $self == /* && ! -L $self ]] || self=$(readlink -f -- "$self")
project_dir=${self%/*/*}
# `--unit NAME` first: the window runs as a transient user service of that
# name, outside the caller's process tree (scripts/launch-app.sh) - for the
# terminals of Settings > Updates (through scripts/launch-terminal.sh when
# kitty is the terminal), whose pacman must outlive a shell restart.
unit_args=()
if [[ ${1:-} == --unit ]]; then
  unit_args=(--unit "${2:?launch-kitty: --unit needs a name}")
  shift 2
fi
settings="${XDG_CONFIG_HOME:-$HOME/.config}/buchhwin-shell/settings.json"
theme=dark
if command -v jq >/dev/null 2>&1 && [[ -r $settings ]]; then
  theme=$(jq -r '.appearance.theme // "dark"' "$settings" 2>/dev/null) || theme=dark
  [[ -n $theme ]] || theme=dark
fi
# "auto" is what the shell shows now (by the clock or by the sun), which it
# writes down as it changes; by the clock only when the shell has not.
if [[ $theme == auto ]]; then
  now="${XDG_STATE_HOME:-$HOME/.local/state}/buchhwin-shell/theme"
  theme=""
  [[ -r $now ]] && read -r theme <"$now"
  if [[ $theme != light && $theme != dark ]]; then
    hour=$((10#$(date +%H)))
    theme=light
    (( hour >= 19 || hour < 7 )) && theme=dark
  fi
fi

configs=(--config "$project_dir/kitty/kitty.conf")
# A kitty.conf of one's own in the config directory adds to the shipped one.
overrides="${XDG_CONFIG_HOME:-$HOME/.config}/buchhwin-shell/kitty.conf"
[[ -r $overrides ]] && configs+=(--config "$overrides")
[[ $theme == light ]] && configs+=(--config "$project_dir/terminal/colors-light.conf")

# The session's own zsh configuration.
export ZDOTDIR="$project_dir/zsh"
# In a scope of its own, named after the entry (scripts/launch-app.sh).
exec "$project_dir/scripts/launch-app.sh" "${unit_args[@]}" kitty kitty "${configs[@]}" -o shell=zsh "$@"
