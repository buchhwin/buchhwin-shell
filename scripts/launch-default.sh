#!/usr/bin/env bash
set -euo pipefail

# Start the session's default application for a category (Settings > Default
# Apps): browser (Super+B), files (Super+E), terminal (Super+Enter). The
# Chromium browsers (Brave, Chrome, Chromium) and Alacritty keep their
# session launchers (KWallet, the terminal opacity), Dolphin
# starts by its program, anything else through gtk-launch. Without a
# default terminal, scripts/launch-terminal.sh decides, as it does for the
# shell's own terminals.
# The path as called, resolved only when this file is a link (every Super+Enter
# starts here).
self=${BASH_SOURCE[0]}
[[ $self == /* && ! -L $self ]] || self=$(readlink -f -- "$self")
project_dir=${self%/*/*}
category=${1:?usage: launch-default.sh browser|files|terminal}
shift

# Looked up in bash (scripts/lib/default-terminal.sh, the rule of
# default-apps.py, much faster); anything uncertain asks Python.
desktop_id=""
asked=false
if [[ -r $project_dir/scripts/lib/default-terminal.sh ]]; then
  # shellcheck source=lib/default-terminal.sh
  source "$project_dir/scripts/lib/default-terminal.sh"
  case $category in
    terminal) if desktop_id=$(default_terminal); then asked=true; fi ;;
    browser | files)
      mime=x-scheme-handler/http
      [[ $category == files ]] && mime=inode/directory
      if declare -F default_session_app >/dev/null && desktop_id=$(default_session_app "$mime"); then asked=true; fi ;;
  esac
fi
if ! $asked; then
  desktop_id=$(python3 "$project_dir/scripts/default-apps.py" get "$category" 2>/dev/null || true)
fi
case $desktop_id in
  brave-browser.desktop | com.brave.Browser.desktop) exec "$project_dir/scripts/launch-brave.sh" "$@" ;;
  google-chrome.desktop | com.google.Chrome.desktop) exec "$project_dir/scripts/launch-chrome.sh" "$@" ;;
  chromium-browser.desktop | chromium.desktop) exec "$project_dir/scripts/launch-chromium-browser.sh" "$@" ;;
  Alacritty.desktop) exec "$project_dir/scripts/launch-alacritty.sh" "$@" ;;
  # Dolphin by its program: gtk-launch would load GTK only to start it.
  org.kde.dolphin.desktop) exec "$project_dir/scripts/launch-app.sh" org.kde.dolphin dolphin "$@" ;;
  ?*) exec "$project_dir/scripts/launch-app.sh" "$desktop_id" gtk-launch "${desktop_id%.desktop}" "$@" ;;
esac

case $category in
  browser) exec "$project_dir/scripts/launch-brave.sh" "$@" ;;
  files) exec "$project_dir/scripts/launch-app.sh" org.kde.dolphin dolphin "$@" ;;
  terminal) exec "$project_dir/scripts/launch-terminal.sh" "$@" ;;
esac
exit 1
