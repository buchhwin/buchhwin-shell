#!/usr/bin/env bash
set -euo pipefail

# Install the macOS-style cursor theme (ful1e5/apple_cursor, GPL-3.0) into
# ~/.local/share/icons for the current user. Nothing system-wide is changed.
# One release and its sha256, as bootstrap.sh pins the Nerd Fonts; never
# "latest" (CI's downloads job checks the pin).
cursor_url=https://github.com/ful1e5/apple_cursor/releases/download/v2.0.1/macOS.tar.xz
cursor_sum=9c6e5e13b068ce51a9e90a9abd6ce232ec7d25d4ceb05aa8ac76efbb99c76762
target="${XDG_DATA_HOME:-$HOME/.local/share}/icons"
# A theme replaced by a re-run is kept outside the icons directory, where the
# cursor scan in Settings > Theme would list it as a theme of its own.
backups="${XDG_STATE_HOME:-$HOME/.local/state}/buchhwin-shell"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT

printf 'Downloading %s\n' "$cursor_url"
curl -fL --progress-bar --connect-timeout 15 --max-time 300 -o "$work/macOS.tar.xz" "$cursor_url" || {
  printf 'The download failed (offline?); try again later.\n' >&2
  exit 1
}
if [[ $(sha256sum "$work/macOS.tar.xz" | cut -d' ' -f1) != "$cursor_sum" ]]; then
  printf 'The download does not match its checksum; nothing was installed.\n' >&2
  exit 1
fi
mkdir -p -- "$work/themes"
tar -xJf "$work/macOS.tar.xz" -C "$work/themes"
mkdir -p -- "$target"
for theme in "$work"/themes/macOS*; do
  [[ -d $theme && -f $theme/index.theme && -d $theme/cursors ]] || continue
  name=$(basename -- "$theme")
  if [[ -e $target/$name ]]; then
    mkdir -p -- "$backups"
    mv -- "$target/$name" "$backups/$name.backup-$(date +%Y%m%d-%H%M%S)"
  fi
  cp -r -- "$theme" "$target/$name"
  printf 'Installed %s\n' "$target/$name"
done
printf 'Done. Choose the cursor in buchhwin-shell Settings > Theme.\n'
