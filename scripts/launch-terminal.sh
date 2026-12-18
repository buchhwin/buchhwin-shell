#!/usr/bin/env bash
set -euo pipefail

# A command in the session's terminal (Settings > Default apps):
#
#   launch-terminal.sh [--hold | --hold-on-error] [--unit NAME] [--title TITLE] [--] [COMMAND [ARGS...]]
#
# The shell's own terminals (Settings > Updates, the cursor install) and the
# launcher's Terminal=true entries open in the session's terminal. Each terminal
# has its own words for the command, a title and --hold; one without a hold word
# gets a wrapper that waits for Enter. --hold-on-error keeps the window only when
# the command failed (always the wrapper). Without a command it opens a shell.
# The terminal stays in the foreground (Konsole --nofork, GNOME Terminal --wait,
# WezTerm --always-new-process): otherwise the --unit Settings > Updates watches
# would end with pacman still running. Alacritty uses its daemon except for
# --unit (scripts/launch-alacritty.sh). Everything goes through launch-app.sh for
# the session's environment and a scope (or with --unit a service of that name).
# Nothing set, or the chosen terminal not installed: Alacritty.
# The path as called, resolved only when this file is a link.
self=${BASH_SOURCE[0]}
[[ $self == /* && ! -L $self ]] || self=$(readlink -f -- "$self")
project_dir=${self%/*/*}
usage='usage: launch-terminal.sh [--hold | --hold-on-error] [--unit NAME] [--title TITLE] [--] [COMMAND [ARGS...]]'

hold=false
hold_on_error=false
unit=""
title=""
while (( $# )); do
  case $1 in
    --hold) hold=true; shift ;;
    --hold-on-error) hold_on_error=true; shift ;;
    --unit | --title)
      if (( $# < 2 )) || [[ -z $2 ]]; then
        printf 'launch-terminal: %s needs a value\n%s\n' "$1" "$usage" >&2
        exit 2
      fi
      if [[ $1 == --unit ]]; then unit=$2; else title=$2; fi
      shift 2 ;;
    --) shift; break ;;
    -*) printf 'launch-terminal: unknown option %s\n%s\n' "$1" "$usage" >&2; exit 2 ;;
    *) break ;;
  esac
done
if (( $# == 0 )); then hold=false; hold_on_error=false; fi

# The hold for terminals without one: run, print the exit status, wait for
# Enter. POSIX sh; the arguments are the command's, never part of the script.
hold_script='"$@"; status=$?; printf "\n[exit status %s] Press Enter to close this window." "$status"; read -r answer || :; exit "$status"'
# The same, only when the command failed; it becomes the command itself.
if $hold_on_error; then
  set -- sh -c '"$@"; status=$?; if [ "$status" -ne 0 ]; then printf "\n[exit status %s] Press Enter to close this window." "$status"; read -r answer || :; fi; exit "$status"' sh "$@"
  hold=false
fi

# The program behind a desktop entry: the first word of its Exec= line in the
# first data directory that has it (XDG order), past `env` and VAR=value words.
desktop_program() {
  local id=$1 dir line word in_entry
  local -a dirs words
  IFS=: read -r -a dirs <<<"${XDG_DATA_HOME:-$HOME/.local/share}:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
  for dir in "${dirs[@]}"; do
    if [[ -z $dir || ! -r $dir/applications/$id ]]; then continue; fi
    in_entry=false
    while IFS= read -r line || [[ -n $line ]]; do
      line=${line%$'\r'}
      if [[ $line == '['*']' ]]; then
        if [[ $line == '[Desktop Entry]' ]]; then in_entry=true; else in_entry=false; fi
      elif $in_entry && [[ $line =~ ^Exec[[:space:]]*= ]]; then
        read -r -a words <<<"${line#*=}"
        for word in "${words[@]}"; do
          word=${word#\"}
          word=${word%\"}
          if [[ $word == env || $word == *=* ]]; then continue; fi
          printf '%s\n' "$word"
          return 0
        done
        return 0
      fi
    done <"$dir/applications/$id"
    return 0
  done
  return 0
}

# One word in single quotes for sh.
sh_quote() {
  local text=${1//\'/\'\\\'\'}
  printf "'%s'" "$text"
}

# The command as a one-shot script, for terminals whose -e takes one word or a
# shell line: the script's path is one word for all. In the runtime directory;
# it removes itself as it starts.
command_script() {
  local dir=${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}} file word quoted=""
  if [[ ! -d $dir || ! -w $dir || $dir == *[[:space:]]* ]]; then dir=/tmp; fi
  file=$(mktemp "$dir/buchhwin-terminal.XXXXXX")
  for word in "$@"; do quoted+=" $(sh_quote "$word")"; done
  {
    printf '#!/bin/sh\n# One window'"'"'s command, from launch-terminal.sh.\nrm -f -- "$0"\n'
    printf 'set --%s\n' "$quoted"
    if $hold; then printf '%s\n' "$hold_script"; else printf 'exec "$@"\n'; fi
  } >"$file"
  chmod 700 "$file"
  printf '%s\n' "$file"
}

# The terminal is looked up in bash (scripts/lib/default-terminal.sh, the rule of
# default-apps.py, which is slow to start); Python only when bash cannot be sure
# (status 2) or without the library.
desktop_id=""
asked=false
if [[ -r $project_dir/scripts/lib/default-terminal.sh ]]; then
  # shellcheck source=lib/default-terminal.sh
  source "$project_dir/scripts/lib/default-terminal.sh"
  if declare -F default_terminal >/dev/null && desktop_id=$(default_terminal); then asked=true; fi
fi
if ! $asked; then
  desktop_id=$(python3 "$project_dir/scripts/default-apps.py" get terminal 2>/dev/null) || desktop_id=""
fi
case $desktop_id in
  "") program="" ;;
  Alacritty.desktop) program=alacritty ;;
  org.kde.konsole.desktop) program=konsole ;;
  foot.desktop | footclient.desktop | org.codeberg.dnkl.foot.desktop | org.codeberg.dnkl.footclient.desktop) program=foot ;;
  org.wezfurlong.wezterm.desktop) program=wezterm ;;
  com.mitchellh.ghostty.desktop) program=ghostty ;;
  org.gnome.Terminal.desktop) program=gnome-terminal ;;
  xterm.desktop) program=xterm ;;
  uxterm.desktop) program=uxterm ;;
  *) program=$(desktop_program "$desktop_id") || program="" ;;
esac
case ${program##*/} in
  # A Flatpak terminal sees neither the one-shot script nor the host's programs.
  "" | flatpak) kind=alacritty ;;
  alacritty | konsole | ghostty | gnome-terminal) kind=${program##*/} ;;
  # footclient needs a server and returns early: foot is the same in its own process.
  foot | footclient) kind=foot; program=${program%client} ;;
  wezterm | wezterm-gui) kind=wezterm; program=${program%-gui} ;;
  xterm | uxterm) kind=xterm ;;
  *) kind=other ;;
esac
# Alacritty starts through its launcher; any other missing terminal gives way to it.
if [[ $kind != alacritty ]] && ! command -v "$program" >/dev/null 2>&1; then
  kind=alacritty
fi
if [[ $kind == alacritty ]]; then program=alacritty; fi
app_id=${desktop_id%.desktop}
unit_args=()
if [[ -n $unit ]]; then unit_args=(--unit "$unit"); fi
app=("$project_dir/scripts/launch-app.sh" "${unit_args[@]}" "$app_id")

case $kind in
  alacritty)
    run=("$project_dir/scripts/launch-alacritty.sh" "${unit_args[@]}")
    if $hold; then run+=(--hold); fi
    if [[ -n $title ]]; then run+=(--title "$title"); fi
    if (( $# )); then run+=(-e "$@"); fi ;;
  konsole)
    run=("${app[@]}" "$program" --nofork)
    if $hold; then run+=(--hold); fi
    # Konsole's window title is its tab's.
    if [[ -n $title ]]; then run+=(-p "tabtitle=$title"); fi
    if (( $# )); then run+=(-e "$@"); fi ;;
  foot)
    run=("${app[@]}" "$program")
    if $hold; then run+=(--hold); fi
    if [[ -n $title ]]; then run+=("--title=$title"); fi
    if (( $# )); then run+=(-- "$@"); fi ;;
  wezterm)
    # No title of its own on the command line.
    run=("${app[@]}" "$program" start --always-new-process)
    if $hold; then run+=(-- sh -c "$hold_script" sh "$@")
    elif (( $# )); then run+=(-- "$@"); fi ;;
  ghostty)
    # Through the one-shot script, so its -e gets a single word.
    run=("${app[@]}" "$program")
    if [[ -n $title ]]; then run+=("--title=$title"); fi
    if (( $# )); then run+=(-e "$(command_script "$@")"); fi ;;
  gnome-terminal)
    run=("${app[@]}" "$program" --wait)
    if [[ -n $title ]]; then run+=("--title=$title"); fi
    if $hold; then run+=(-- sh -c "$hold_script" sh "$@")
    elif (( $# )); then run+=(-- "$@"); fi ;;
  xterm)
    run=("${app[@]}" "$program")
    if $hold; then run+=(-hold); fi
    if [[ -n $title ]]; then run+=(-T "$title"); fi
    if (( $# )); then run+=(-e "$@"); fi ;;
  *)
    run=("${app[@]}" "$program")
    if (( $# )); then run+=(-e "$(command_script "$@")"); fi ;;
esac
exec "${run[@]}"
