# shellcheck shell=bash
# Reload the running session after the checkout it runs from moved: Hyprland
# only when its configuration changed, the shell when anything it loads
# changed, and name what only root can do. Shared by scripts/deploy.sh (the
# stable worktree on the development machine) and scripts/shell-update.sh (a
# clone that follows its remote, on any other). Source this file.

# hyprland_session: is there a Hyprland session whose shell a restart would
# replace? (scripts/lib/nested-guard.sh, shared with reload-shell.sh.)
# shellcheck source=nested-guard.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/nested-guard.sh"

# Hyprland reloads its config by itself, and a checkout replaces files by
# removing and writing them, so it may read while the file is gone and show
# "cannot open hyprland.lua". An explicit reload afterwards clears that; the
# result is checked.
reload_hyprland() {
  command -v hyprctl >/dev/null 2>&1 || return 0
  local signature
  # The caller's session if its socket exists, else the one instance (more than one
  # means a nested session; a signature without its socket is gone).
  signature=$(hyprland_session) || { printf 'Hyprland was not reloaded (no session found).\n'; return 0; }
  HYPRLAND_INSTANCE_SIGNATURE=$signature hyprctl reload >/dev/null 2>&1 || return 0
  if [[ -n $(HYPRLAND_INSTANCE_SIGNATURE=$signature hyprctl configerrors 2>/dev/null | tr -d '[:space:]') ]]; then
    HYPRLAND_INSTANCE_SIGNATURE=$signature hyprctl reload >/dev/null 2>&1 || true
  fi
  printf 'Reloaded the Hyprland configuration.\n'
}

# reapply_links DIR FROM TO - install/install.sh --apply again when the move
# touched what it links: a new or renamed link (a unit drop-in, an autostart
# entry kept out, the portal configuration) otherwise waits for a manual run.
# Idempotent and quiet; only for the checkout the session runs from, so a
# session moved to another checkout on purpose (--relink) stays there.
reapply_links() {
  local dir=$1 from=$2 to=$3 changed session
  changed=$(git -C "$dir" diff --name-only "$from" "$to" 2>/dev/null) || return 0
  grep -qE '^(install/install\.sh|scripts/lib/autostart-skip\.sh|systemd/|session/xdg-desktop-portal/)' <<<"$changed" || return 0
  session=$(readlink -f -- "$HOME/.local/share/buchhwin-shell" 2>/dev/null) || session=""
  if [[ $session != "$(readlink -f -- "$dir")" ]]; then
    printf 'The session does not run from %s; run its install/install.sh --apply for the new links.\n' "$dir"
    return 0
  fi
  if "$dir/install/install.sh" --apply >/dev/null 2>&1; then
    printf 'Re-applied the session links (install/install.sh --apply).\n'
  else
    printf 'install/install.sh --apply failed; run it from %s to see why.\n' "$dir"
  fi
}

# update_notes DIR FROM TO - what a move of the checkout cannot do by itself,
# one line each (shell-update.sh's notification, deploy.sh's output): new
# packages need bootstrap.sh, the session entry and the lock's PAM files their
# root installers. Only what the move changed is named.
update_notes() {
  local dir=$1 from=$2 to=$3 changed distro name joined count=0
  local -a missing=() names_from=() names_to=()
  changed=$(git -C "$dir" diff --name-only "$from" "$to" 2>/dev/null) || return 0
  # shellcheck source=../../install/lib/distro.sh
  distro=$(source "$dir/install/lib/distro.sh" && distro_detect 2>/dev/null) || distro=""
  if [[ -n $distro ]] && grep -q "^install/packages/$distro\.sh$" <<<"$changed"; then
    mapfile -t names_from < <(package_names "$dir" "$from" "$distro")
    mapfile -t names_to < <(package_names "$dir" "$to" "$distro")
    local -A had=()
    for name in "${names_from[@]}"; do [[ -n $name ]] && had[$name]=1; done
    local -a added=()
    for name in "${names_to[@]}"; do
      [[ -n $name && -z ${had[$name]:-} ]] && added+=("$name")
    done
    if (( ${#added[@]} )); then mapfile -t missing < <(not_installed "$distro" "${added[@]}"); fi
    count=${#missing[@]}
    if (( count )); then
      printf -v joined '%s, ' "${missing[@]}"
      if (( count == 1 )); then
        printf '1 new package (%s): install/bootstrap.sh --apply\n' "${joined%, }"
      else
        printf '%d new packages (%s): install/bootstrap.sh --apply\n' "$count" "${joined%, }"
      fi
    fi
  fi
  if grep -qE '^session/(buchhwin-shell-session-wrapper|buchhwin-shell\.desktop\.in)$' <<<"$changed"; then
    printf 'The session entry changed: sudo install/system-install.sh\n'
  fi
  if pam_changed "$changed" "$distro"; then
    printf "The lock screen's PAM files changed: compare /etc/pam.d/buchhwin-lock* with session/pam/\n"
  fi
}
# Whether the update changed a PAM file this system has, chosen by the same rule
# system-install.sh installs with (distribution name, then the stack's files).
# The fingerprint lid helper counts wherever it is; with no known distribution
# every file does.
pam_present() { [[ -e /etc/pam.d/$1 || -e /usr/lib/pam.d/$1 ]]; }
pam_changed() {
  local changed=$1 distro=$2 suffix="" name
  grep -q '^session/pam/' <<<"$changed" || return 1
  [[ -n $distro ]] || return 0
  grep -qx 'session/pam/buchhwin-lid-closed' <<<"$changed" && return 0
  if [[ $distro == arch ]]; then
    suffix=.arch
  elif pam_present system-auth && ! pam_present password-auth; then
    suffix=.arch
  fi
  for name in buchhwin-lock buchhwin-lock-password; do
    grep -qx "session/pam/$name$suffix" <<<"$changed" && return 0
  done
  return 1
}
# package_names DIR COMMIT DISTRO - the names a version of the distribution's
# list installs on every bootstrap.sh run: bootstrap, core, package and font
# lists. Read in a subshell.
package_names() {
  (
    bootstrap_packages=() core=() packages=() font_packages=()
    # shellcheck disable=SC1090
    source <(git -C "$1" show "$2:install/packages/$3.sh" 2>/dev/null) >/dev/null 2>&1 || exit 0
    printf '%s\n' "${bootstrap_packages[@]}" "${core[@]}" "${packages[@]}" "${font_packages[@]}"
  )
}
# Of the names given, those this system has nothing installed for.
not_installed() {
  local distro=$1
  shift
  case $distro in
    arch)
      # `pacman -T` prints every dependency nothing installed satisfies.
      command -v pacman >/dev/null 2>&1 || return 0
      pacman -T "$@" 2>/dev/null || true ;;
    *)
      command -v rpm >/dev/null 2>&1 || return 0
      rpm -q --whatprovides "$@" 2>/dev/null | sed -n 's/^no package provides //p' || true ;;
  esac
}

# reload_for_changes DIR FROM TO - DIR is the checkout the session runs from,
# FROM and TO the commits it moved between.
reload_for_changes() {
  local dir=$1 from=$2 to=$3 changed
  changed=$(git -C "$dir" diff --name-only "$from" "$to")
  # An empty diff is one empty line to a here-string, and `grep -v` succeeds on it:
  # check for no change first, or a no-op deploy restarts the shell.
  if [[ -z $changed ]]; then
    printf 'No files changed; the shell keeps running.\n'
    return 0
  fi
  if grep -q '^hypr/' <<<"$changed"; then
    reload_hyprland
  fi
  # The session's units are links into the checkout; the user manager rereads them
  # only when told.
  if grep -q '^systemd/' <<<"$changed"; then
    if systemctl --user daemon-reload >/dev/null 2>&1; then
      printf 'Reloaded the user units.\n'
    fi
  fi
  # What the running shell never reads restarts nothing: .github/, LICENSE,
  # Markdown, tests, installers, session/ (login-time or per-call), the zsh
  # completion, the units above, the development tools (smoke test, suite,
  # deploy, update, doctor, session check, nested session, checks), and the
  # scripts started anew for each use, whose next call runs the new file (login
  # steps, launchers, screenshot, lock/suspend, update check, wallet, calendar
  # and network helpers, the files only they source). What the running shell
  # keeps stays: start-shell.sh and what it sources (app-env.sh,
  # quickshell-dirs.sh), the long-running helpers (bluetooth agent, X11
  # clipboard bridge, colour picker). A new script restarts it by default.
  local per_call='scripts/(buchhwin|(screenshot|session-(action|init)|calendar-sync|updates-check|wallet-unlock|hypr-plugin|apply-(cursor-env|x11-dpi)|install-cursor-macos|akonadi-bridge|launch-(alacritty|app|brave|chrome|chromium|chromium-browser|default|terminal))\.sh|(pacman-updates|citrix-locks|calendar-helper|network-helper|wireguard-helper|security-key|default-apps|wallpaper-(thumbs|accent)|lock-backdrop|build-emoji-data)\.py|akonadi-bridge\.cpp|lib/(default-terminal|hypr|xrdb)\.sh|lib/ical\.py)'
  if ! grep -qvE "^(hypr/|[^/]+\\.md\$|docs/|tests/|install/|session/|\\.gitignore\$|\\.github/|LICENSE\$|shell-completion/|systemd/|scripts/(smoke-session|test|deploy|shell-update|doctor|session-check|nested-session|stop-shell)\\.sh\$|scripts/nested-(keys|pointer)\$|scripts/lib/(checks\\.py|reload\\.sh)\$|$per_call\$)" <<<"$changed"; then
    printf 'No shell files changed; the shell keeps running.\n'
  elif ! hyprland_session >/dev/null; then
    # No Hyprland session (Plasma, or a gone one): nothing to replace; the next login
    # starts the new files.
    printf 'No Hyprland session found; the shell was not restarted and starts from the new files at the next login.\n'
  else
    "$dir/scripts/reload-shell.sh"
    printf 'Restarted the shell.\n'
  fi
}
