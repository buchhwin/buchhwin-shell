#!/usr/bin/env bash
set -euo pipefail

# A Chromium-based browser with the keys Plasma's copy of it uses, so the profile
# stays readable across sessions. Brave, Chrome and Chromium keep the same items
# in the wallet, so one guard serves all three; launch-brave.sh, launch-chrome.sh
# and launch-chromium-browser.sh are links that pick the id and command by name
# (LauncherService.appOverrides and the binds run them without arguments).
#
#   launch-chromium.sh <desktop-id> <command> [args...]
#   launch-brave.sh | launch-chrome.sh | launch-chromium-browser.sh [args...]
#
# How Chromium encrypts on Linux:
#   - The Secret portal provider only decrypts; FreedesktopSecretKeyProvider
#     encrypts, with its backend from --password-store, else the desktop: KDE ->
#     kwalletd6, anything else (this session) -> the Secret Service item. Two
#     backends are two keys, so --password-store=kwallet6, as Plasma's browser
#     gets by itself (kwalletd6 is a shim over the same ksecretd wallet).
#   - A backend that cannot be opened makes Chromium encrypt with a fallback key:
#     so the browser starts only once wallet-unlock.sh says the wallet is open;
#     a dismissed prompt means no browser, with a notification saying why.
#   - Chromium moves itself into its own app scope in every session; the scope
#     launch-app.sh makes is harmless.
# The path as called, resolved only when this file is a link.
self=${BASH_SOURCE[0]}
called=${self##*/}
[[ $self == /* && ! -L $self ]] || self=$(readlink -f -- "$self")
project_dir=${self%/*/*}
case $called in
  # Brave's own package (Fedora) installs brave-browser; Arch's brave-bin (AUR)
  # installs brave, with the same brave-browser.desktop.
  launch-brave.sh)
    id=com.brave.Browser exe=brave-browser
    if ! command -v brave-browser >/dev/null 2>&1 && command -v brave >/dev/null 2>&1; then exe=brave; fi ;;
  # com.google.Chrome; google-chrome.desktop is the older name of the same entry.
  launch-chrome.sh) id=com.google.Chrome exe=google-chrome-stable ;;
  # Fedora's chromium-browser.desktop runs chromium-browser; Arch's chromium
  # installs chromium and chromium.desktop.
  launch-chromium-browser.sh)
    id=chromium-browser exe=chromium-browser
    if ! command -v chromium-browser >/dev/null 2>&1 && command -v chromium >/dev/null 2>&1; then id=chromium exe=chromium; fi ;;
  *)
    id=${1:?usage: launch-chromium.sh <desktop-id> <command> [args...]}
    exe=${2:?usage: launch-chromium.sh <desktop-id> <command> [args...]}
    shift 2 ;;
esac
# The browser's name comes from the command, not its desktop entry, so the guard
# reads nothing and behaves the same in a test sandbox.
case ${exe##*/} in
  brave*) name=Brave ;;
  google-chrome*) name="Google Chrome" ;;
  chromium*) name=Chromium ;;
  *) name=${exe##*/} ;;
esac
wallet="$project_dir/scripts/wallet-unlock.sh"
if [[ -x $wallet ]]; then
  if ! state=$("$wallet" ensure --prompt --wait 2 --timeout 60); then
    message="The KDE wallet is $state. $name encrypts its cookies and sign-ins with a key kept there; started now it would make a new key and log you out everywhere. Unlock the wallet and try again."
    printf 'launch-chromium: not starting %s: %s\n' "$name" "$message" >&2
    command -v notify-send >/dev/null 2>&1 && notify-send -a buchhwin-shell -u critical "$name not started" "$message" || true
    exit 1
  fi
fi
exec "$project_dir/scripts/launch-app.sh" "$id" "$exe" --password-store=kwallet6 "$@"
