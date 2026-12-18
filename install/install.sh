#!/usr/bin/env bash
set -euo pipefail

# install/install.sh [--apply] [--relink]
project_dir=$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
apply=false
relink=false
[[ ${BUCHHWIN_RELINK:-0} == 1 ]] && relink=true
for arg in "$@"; do
  case $arg in
    --apply) apply=true ;;
    --relink) relink=true ;;
    *) printf 'Unknown option: %s\n' "$arg" >&2; exit 2 ;;
  esac
done

config_home=${XDG_CONFIG_HOME:-"$HOME/.config"}
data_home=${XDG_DATA_HOME:-"$HOME/.local/share"}
session_link="$HOME/.local/share/buchhwin-shell"

# The session may run from the stable worktree deploy.sh keeps, so edits reach
# the desktop only through a deploy. Run from the development checkout, the links
# stay where the session runs from, and the run says so; --relink (or
# BUCHHWIN_RELINK=1) moves the session to this checkout on purpose. deploy.sh
# --init runs the stable worktree's own copy of this script.
link_dir=$project_dir
if ! $relink && [[ -L $session_link ]] && command -v git >/dev/null 2>&1; then
  current=$(readlink -f -- "$session_link" 2>/dev/null) || current=""
  if [[ -n $current && $current != "$project_dir" && -d $current ]]; then
    here_common=$(git -C "$project_dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || here_common=""
    there_common=$(git -C "$current" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || there_common=""
    there_top=$(git -C "$current" rev-parse --show-toplevel 2>/dev/null) || there_top=""
    there_branch=$(git -C "$current" symbolic-ref --short -q HEAD 2>/dev/null) || there_branch=""
    if [[ -n $here_common && $here_common == "$there_common" && $there_top == "$current" && $there_branch == stable ]]; then
      link_dir=$current
      printf 'The session runs from the stable worktree %s; the links stay with it.\n' "$link_dir"
      printf 'Changes reach it through scripts/deploy.sh. To run the session from %s instead: %s --apply --relink\n' \
        "$project_dir" "$0"
    fi
  fi
fi

# What systemd, xdg-desktop-portal and the shell (services/Paths.qml) read lives
# under XDG_CONFIG_HOME, zsh's site-functions under XDG_DATA_HOME. Two paths stay
# literal: ~/.local/bin (the launchers on PATH) and ~/.local/share/buchhwin-shell
# (the name every part uses for the running copy).
links=(
  "$link_dir:$session_link"
  "$link_dir/session/buchhwin-shell-session:$HOME/.local/bin/buchhwin-shell-session"
  "$link_dir/scripts/buchhwin:$HOME/.local/bin/buchhwin"
  "$link_dir/shell-completion/_buchhwin:$data_home/zsh/site-functions/_buchhwin"
  "$link_dir/systemd/buchhwin-shell-session.target:$config_home/systemd/user/buchhwin-shell-session.target"
  "$link_dir/systemd/buchhwin-shell-autostart.target:$config_home/systemd/user/buchhwin-shell-autostart.target"
  "$link_dir/session/xdg-desktop-portal/buchhwin-shell-portals.conf:$config_home/xdg-desktop-portal/buchhwin-shell-portals.conf"
  "$link_dir/systemd/citrix-stop.conf:$config_home/systemd/user/app-buchhwin-citrix\\x2dworkspace-.scope.d/buchhwin-shell.conf"
)
# The XDG autostart entries the session keeps out get a drop-in each
# (systemd/autostart-skip.conf): skipped while XDG_CURRENT_DESKTOP names
# buchhwin-shell, run in Plasma. The login then needs no mask (which reloads
# the user manager).
if [[ -r $link_dir/scripts/lib/autostart-skip.sh ]] && command -v systemd-escape >/dev/null 2>&1; then
  # shellcheck source=../scripts/lib/autostart-skip.sh
  source "$link_dir/scripts/lib/autostart-skip.sh"
  while IFS= read -r unit; do
    [[ $unit == app-?*@autostart.service ]] || continue
    links+=("$link_dir/systemd/autostart-skip.conf:$config_home/systemd/user/$unit.d/buchhwin-shell.conf")
  done < <(autostart_skip_units)
fi

if ! $apply; then
  printf 'Dry run. The following links would be installed:\n'
  for entry in "${links[@]}"; do
    printf '  %s -> %s\n' "${entry#*:}" "${entry%%:*}"
  done
  printf 'Run %s --apply to continue.\n' "$0"
  exit 0
fi

timestamp=$(date +%Y%m%d-%H%M%S)
for entry in "${links[@]}"; do
  source_path=${entry%%:*}
  target_path=${entry#*:}
  mkdir -p -- "$(dirname -- "$target_path")"
  # Both sides resolved, so a link already pointing here is recognised.
  if [[ -L "$target_path" && $(readlink -f -- "$target_path") == "$source_path" ]]; then
    printf 'Already installed %s\n' "$target_path"
    continue
  fi
  # A link to itself is never meant: the working link would be backed up and the
  # session left without a shell.
  if [[ "$target_path" == "$source_path" ]]; then
    printf 'Refusing to link %s onto itself.\n' "$target_path" >&2
    exit 1
  fi
  # A link (the only kind this script writes) holds nothing of the user's: it is
  # replaced, and where it pointed is said. A backup of it beside the target
  # would stay on PATH, in zsh's fpath or among the units.
  if [[ -L "$target_path" ]]; then
    old_target=$(readlink -- "$target_path") || old_target=""
    ln -sfn -- "$source_path" "$target_path"
    printf 'Installed %s (was a link to %s)\n' "$target_path" "$old_target"
    continue
  fi
  if [[ -e "$target_path" ]]; then
    backup_path="$target_path.backup-$timestamp"
    printf 'Backing up %s to %s\n' "$target_path" "$backup_path"
    mv -- "$target_path" "$backup_path"
  fi
  ln -s -- "$source_path" "$target_path"
  printf 'Installed %s\n' "$target_path"
done

# An entry taken off the autostart skip list loses its drop-in (a link to a
# checkout's autostart-skip.conf); otherwise it would stay skipped for good.
if declare -F autostart_skip_units >/dev/null; then
  for dropin in "$config_home"/systemd/user/app-*@autostart.service.d/buchhwin-shell.conf; do
    [[ -L $dropin && $(readlink -- "$dropin") == */systemd/autostart-skip.conf ]] || continue
    wanted=false
    for entry in "${links[@]}"; do
      [[ ${entry#*:} == "$dropin" ]] && wanted=true && break
    done
    $wanted && continue
    rm -f -- "$dropin"
    rmdir -- "${dropin%/*}" 2>/dev/null || true
    printf 'Removed %s (no longer kept out)\n' "$dropin"
  done
fi

# Without a user manager (su, sudo -iu, a container) the links are all there is:
# systemd reads the targets at the next login. A failing reload must not end the run.
systemctl --user daemon-reload 2>/dev/null \
  || printf 'Note: no user manager reachable; the targets load at the next login.\n'

# The completion only loads when zsh looks in the user's site-functions. Say so
# instead of editing the user's .zshrc. A non-interactive zsh reads only
# .zshenv, so a .zshrc naming the directory (as the hint says, with ~ or $HOME
# or spelled out) counts too.
completion_dir="$data_home/zsh/site-functions"
zsh_fpath=$(zsh -c "print -l \$fpath" 2>/dev/null) || zsh_fpath=""
zshrc="${ZDOTDIR:-$HOME}/.zshrc"
completion_in_zshrc() {
  [[ -r $zshrc ]] || return 1
  local -a forms=(-e "$completion_dir")
  if [[ $completion_dir == "$HOME"/* ]]; then
    # shellcheck disable=SC2088,SC2016 # the literal spellings a .zshrc uses
    forms+=(-e "~${completion_dir#"$HOME"}" -e "\$HOME${completion_dir#"$HOME"}" -e "\${HOME}${completion_dir#"$HOME"}")
  fi
  grep -qF "${forms[@]}" -- "$zshrc" 2>/dev/null
}
if ! grep -qx -- "$completion_dir" <<<"$zsh_fpath" && ! completion_in_zshrc; then
  printf 'For "buchhwin" completion, add this line to ~/.zshrc before compinit:\n  fpath=(%s $fpath)\n' \
    "$completion_dir"
fi

# No layout.json: a missing file is a first start with the shipped setup
# (LayoutService.freshLayout).
mkdir -p -- "$config_home/buchhwin-shell"

printf 'The terminal is Alacritty with your own configuration; nothing of it was changed.\n'
# bootstrap.sh runs that step itself next (step 6) and says so.
if [[ ${BUCHHWIN_BOOTSTRAP:-0} != 1 ]]; then
  printf 'Install the session entry separately with: sudo %s/install/system-install.sh\n' "$project_dir"
fi
