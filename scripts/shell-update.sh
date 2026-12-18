#!/usr/bin/env bash
set -euo pipefail

# The shell's own update, for Settings > Updates: the checkout the session
# runs from - what ~/.local/share/buchhwin-shell points at - against the git
# remote it follows.
#
#   shell-update.sh check [--offline]   what the remote has that this has not
#   shell-update.sh apply               fast-forward, re-run install.sh, reload,
#                                       and say what else the new version needs
#
# `check` prints "@NAME EXIT" sections the way updates-check.sh does, parsed by
# services/updates/UpdatesLogic.js:
#   @repo     ok | none (not a git checkout) | local (follows no remote), then
#             one line each: directory, branch, upstream, short head
#   @fetch    git fetch; "skipped" with --offline, which nested sessions and
#             the look at start pass - local git only, no network
#   @behind   commits the upstream has that HEAD has not
#   @ahead    commits HEAD has that the upstream has not
#   @dirty    git status --porcelain
#   @end
# While an apply runs (the buchhwin-shell-update unit) the fetch is skipped and
# the status takes no lock: a check must not make its fetch or merge fail.
#
# `apply` does for a clone what scripts/deploy.sh does for the stable worktree:
# ff-only (local changes or commits are refused, and said), install.sh --apply
# when what it links changed, then reloads Hyprland if hypr/ changed and
# the shell if anything it loads changed (scripts/lib/reload.sh). Started through
# systemd-run, since the restart would otherwise kill it. Never nested.
here=$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")
# shellcheck source=lib/nested-guard.sh
source "$here/lib/nested-guard.sh"
# shellcheck source=lib/reload.sh
source "$here/lib/reload.sh"

installed=${BUCHHWIN_SHELL_PATH:-$HOME/.local/share/buchhwin-shell}
dir=$(readlink -f -- "$installed" 2>/dev/null || true)
action=${1:-check}
offline=0
[[ ${2:-} == --offline ]] && offline=1
section() { printf '@%s %s\n' "$1" "$2"; }
g() { git -C "$dir" "$@"; }
# `check` runs on a timer with nobody at a prompt: a remote wanting a password or
# passphrase must fail at once, not hang, and no askpass dialog may open. The
# user's ssh command (GIT_SSH_COMMAND, core.sshCommand, GIT_SSH) is kept, only
# made non-interactive: the variable set here outranks the other two.
fetch() {
  local ssh_command
  ssh_command=${GIT_SSH_COMMAND:-$(git -C "$dir" config --get core.sshCommand 2>/dev/null || printf '%s' "${GIT_SSH:-ssh}")}
  GIT_TERMINAL_PROMPT=0 GIT_ASKPASS="" SSH_ASKPASS="" SSH_ASKPASS_REQUIRE=never \
    GIT_SSH_COMMAND="$ssh_command -oBatchMode=yes" timeout 60 git -C "$dir" fetch --quiet "$@"
}
updating() { systemctl --user -q is-active buchhwin-shell-update 2>/dev/null; }

is_checkout() {
  [[ -n $dir && -d $dir ]] || return 1
  local top
  top=$(g rev-parse --show-toplevel 2>/dev/null) || return 1
  [[ $(readlink -f -- "$top") == "$dir" ]]
}
upstream_of() { g rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null || true; }
# `apply` runs in systemd-run without --wait, so nobody reads its status: a
# failure is told the way success is, by a notification naming where to look.
notify_failure() {
  local code=$1
  (( code != 0 )) || return 0
  command -v notify-send >/dev/null 2>&1 || return 0
  notify-send --app-name=Updates --icon=dialog-error -- "buchhwin-shell update failed" \
    "It stopped with exit $code; journalctl --user -u buchhwin-shell-update says why." 2>/dev/null || true
}

case "$action" in
  check)
    if ! is_checkout; then
      section repo 0; printf 'none\n%s\n' "$dir"; section end 0; exit 0
    fi
    branch=$(g rev-parse --abbrev-ref HEAD)
    upstream=$(upstream_of)
    head=$(g rev-parse --short HEAD)
    if [[ -z $upstream ]]; then
      section repo 0; printf 'local\n%s\n%s\n\n%s\n' "$dir" "$branch" "$head"; section end 0; exit 0
    fi
    section repo 0; printf 'ok\n%s\n%s\n%s\n%s\n' "$dir" "$branch" "$upstream" "$head"
    if (( offline )) || updating; then
      section fetch 0; printf 'skipped\n'
    else
      code=0
      out=$(fetch 2>&1) || code=$?
      section fetch "$code"; printf '%s\n' "$out"
    fi
    section behind 0; g rev-list --count 'HEAD..@{u}'
    section ahead 0; g rev-list --count '@{u}..HEAD'
    section dirty 0; git --no-optional-locks -C "$dir" status --porcelain
    section end 0
    ;;
  apply)
    if nested_environment; then
      printf 'shell-update: refusing to update the host from a nested test session\n' >&2; exit 1
    fi
    trap 'notify_failure $?' EXIT
    is_checkout || { printf 'shell-update: %s is not a git checkout\n' "$installed" >&2; exit 1; }
    upstream=$(upstream_of)
    [[ -n $upstream ]] || { printf 'shell-update: %s follows no remote\n' "$dir" >&2; exit 1; }
    [[ -z $(g status --porcelain) ]] || { printf 'shell-update: refusing, %s has local changes\n' "$dir" >&2; exit 1; }
    fetch
    ahead=$(g rev-list --count '@{u}..HEAD')
    (( ahead == 0 )) || { printf 'shell-update: refusing, %s has %s commit(s) the remote does not\n' "$dir" "$ahead" >&2; exit 1; }
    from=$(g rev-parse HEAD)
    to=$(g rev-parse '@{u}')
    if [[ $from == "$to" ]]; then printf 'Already up to date.\n'; exit 0; fi
    g merge --ff-only --quiet '@{u}'
    printf 'Updated %s: %s -> %s\n' "$dir" "$(g rev-parse --short "$from")" "$(g rev-parse --short "$to")"
    # The links again only when what install.sh links changed (as deploy.sh).
    reapply_links "$dir" "$from" "$to"
    # A question that fails costs the notes, never the update.
    notes=$(update_notes "$dir" "$from" "$to" 2>/dev/null) || notes=""
    if [[ -n $notes ]]; then printf '%s\n' "$notes"; fi
    reload_for_changes "$dir" "$from" "$to"
    if command -v notify-send >/dev/null 2>&1; then
      # The range, not the commit's subject (a whole paragraph here).
      count=$(g rev-list --count "$from..$to")
      body="$(g rev-parse --short "$from") → $(g rev-parse --short "$to")"
      (( count > 1 )) && body+=" ($count commits)"
      if [[ -n $notes ]]; then body+=$'\n'$notes; fi
      notify-send --app-name=Updates --icon=system-software-update -- \
        "buchhwin-shell updated" "$body" 2>/dev/null || true
    fi
    ;;
  *)
    printf 'Usage: %s check [--offline] | apply\n' "$0" >&2; exit 2 ;;
esac
