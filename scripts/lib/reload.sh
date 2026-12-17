# shellcheck shell=bash
# Reload the running session after the checkout it runs from moved: Hyprland
# only when its configuration changed, the shell when anything it loads
# changed. Shared by scripts/deploy.sh (the stable worktree on the development
# machine) and scripts/shell-update.sh (a clone that follows its remote, on
# any other). Source this file.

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
  # completion, the units above, and the development tools (smoke test, suite,
  # deploy, update, doctor, session check, nested session, checks). Other scripts/
  # stay: the running shell starts helpers from them. A new helper restarts it by
  # default.
  if ! grep -qvE '^(hypr/|[^/]+\.md$|docs/|Promt$|tests/|install/|session/|\.gitignore$|\.github/|LICENSE$|shell-completion/|systemd/|scripts/(smoke-session|test|deploy|shell-update|doctor|session-check|nested-session|stop-shell)\.sh$|scripts/nested-(keys|pointer)$|scripts/lib/(checks\.py|reload\.sh)$)' <<<"$changed"; then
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
