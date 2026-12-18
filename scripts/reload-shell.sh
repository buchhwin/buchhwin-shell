#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=lib/nested-guard.sh
source "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/lib/nested-guard.sh"

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
installed_dir="$HOME/.local/share/buchhwin-shell"
# The session's own shell is never a nested test's to touch: run from a checkout
# with the nested environment exported, this would stop the shell on the user's
# screen and start one on the nested display. Asked again below of the shell
# this copy really acts on.
if [[ $(readlink -f "${BUCHHWIN_SHELL_PATH:-$installed_dir}") == "$(readlink -f "$installed_dir")" ]] \
   && nested_environment; then
  printf 'reload-shell: the environment points at a nested session; refusing to act on %s\n' "$installed_dir" >&2
  printf 'reload-shell: set BUCHHWIN_SHELL_PATH to say which shell you mean\n' >&2
  exit 1
fi
# Half of a nested session's environment is refused too: a signature and a
# display of two different sessions mean no shell at all.
if nested_mixed_environment; then
  printf 'reload-shell: HYPRLAND_INSTANCE_SIGNATURE and WAYLAND_DISPLAY belong to different sessions; refusing\n' >&2
  printf 'reload-shell: for the nested session export every line scripts/nested-session.sh start prints\n' >&2
  exit 1
fi
# No Hyprland session here (run from Plasma, or a gone signature): nothing to
# restart, and start-shell.sh would refuse anyway. Said, nothing stopped; before
# the redirect below. Tests with stand-in shells set
# BUCHHWIN_START_WITHOUT_HYPRLAND=1.
if [[ ${BUCHHWIN_START_WITHOUT_HYPRLAND:-0} != 1 ]] && ! hyprland_session >/dev/null; then
  printf 'reload-shell: no Hyprland session here (WAYLAND_DISPLAY %s); the shell is left alone and starts with the next Hyprland login\n' \
    "${WAYLAND_DISPLAY:-unset}" >&2
  exit 1
fi
# Called from another checkout (see scripts/deploy.sh): act on the session's own
# copy instead.
if [[ ${BUCHHWIN_SHELL_PATH:-$installed_dir} == "$installed_dir" && -x "$installed_dir/scripts/reload-shell.sh" \
      && $(readlink -f "$installed_dir") != "$(readlink -f "$project_dir")" ]]; then
  exec "$installed_dir/scripts/reload-shell.sh" "$@"
fi
if [[ -e "$installed_dir/shell.qml" && $(readlink -f "$installed_dir") == "$project_dir" ]]; then
  config_dir="$installed_dir"
else
  config_dir=${BUCHHWIN_SHELL_PATH:-$project_dir}
fi
# Absolute: the shell starts from the home directory below.
[[ $config_dir == /* ]] || config_dir="$PWD/$config_dir"
# The session's own copy acts on itself whatever BUCHHWIN_SHELL_PATH says, so the
# guard is asked again of the shell really acted on.
if [[ $(readlink -f "$config_dir") == "$(readlink -f "$installed_dir")" ]] && nested_environment; then
  printf 'reload-shell: the environment points at a nested session; refusing to act on %s\n' "$installed_dir" >&2
  printf 'reload-shell: run the reload from the checkout the nested session runs\n' >&2
  exit 1
fi
# A shell for the nested session is a nested shell: BUCHHWIN_NESTED=1 keeps it
# off the host's notifications, Bluetooth agent, autostart and idle, and only the
# sandbox's XDG dirs keep it off the user's real settings and log.
if nested_environment; then
  if ! nested_sandbox_dirs; then
    printf 'reload-shell: the nested shell would run on XDG dirs outside its sandbox (%s); refusing\n' \
      "${XDG_CONFIG_HOME:-$HOME/.config}" >&2
    printf 'reload-shell: export every line scripts/nested-session.sh start prints, the XDG dirs too\n' >&2
    exit 1
  fi
  export BUCHHWIN_NESTED=1
fi
# pgrep -f takes an ERE; the literal path is escaped first.
config_pattern=$(printf '%s' "$config_dir" | sed 's,[][\.*^$+?(){}|\\],\\&,g')
shell_pids() { pgrep -u "$(id -u)" -f "^quickshell .*--path ${config_pattern}$" 2>/dev/null || true; }

# Settings > Updates' terminals run as their own user services and survive a
# restart; it is said anyway. A pacman or dnf below the running shell (an older shell
# with the terminal as its child) would be killed mid-transaction: refused.
for unit in buchhwin-upgrade buchhwin-flatpak-update; do
  if systemctl --user -q is-active "$unit" 2>/dev/null; then
    printf 'reload-shell: %s.service is running; it is not part of the shell and keeps running\n' "$unit" >&2
  fi
done
upgrade_below_shell() {
  local shells pid parent
  shells=" $(shell_pids | tr '\n' ' ') "
  [[ $shells == *[0-9]* ]] || return 1
  for pid in $(pgrep -x 'pacman|paru|yay|dnf|dnf5|rpm' 2>/dev/null || true); do
    parent=$pid
    for _ in {1..40}; do
      parent=$(awk '/^PPid:/ { print $2 }' "/proc/$parent/status" 2>/dev/null) || break
      [[ $parent =~ ^[0-9]+$ ]] && (( parent > 1 )) || break
      if [[ $shells == *" $parent "* ]]; then
        printf '%s' "$pid"
        return 0
      fi
    done
  done
  return 1
}
if upgrading=$(upgrade_below_shell); then
  message="a package upgrade (pid $upgrading) runs in a terminal the shell started, and a restart would end it halfway; restart the shell once it has finished"
  printf 'reload-shell: %s\n' "$message" >&2
  if command -v notify-send >/dev/null 2>&1; then
    timeout 5 notify-send --app-name=buchhwin-shell --icon=dialog-warning -- "The shell was not restarted" "${message^}." 2>/dev/null || true
  fi
  exit 1
fi

quickshell kill --path "$config_dir" 2>/dev/null || true
# The IPC kill is acknowledged before the old process releases its instance lock,
# and a busy shell can take seconds: wait up to 10 s, or the replacement exits at
# once (--no-duplicate). Captured before matching (SIGPIPE under pipefail). A
# quickshell of the same path on another display (nested) is not this one.
instance_running() {
  local listed pid line display
  for pid in $(shell_pids); do
    display=""
    while IFS= read -r -d '' line; do
      if [[ $line == WAYLAND_DISPLAY=* ]]; then display=${line#*=}; fi
    done 2>/dev/null <"/proc/$pid/environ" || continue
    [[ $display == "${WAYLAND_DISPLAY:-}" ]] && return 0
  done
  listed=$(quickshell list --path "$config_dir" --json 2>/dev/null) || listed=""
  [[ $listed == *'"id"'* ]]
}
for _ in {1..200}; do
  instance_running || break
  sleep 0.05
done
# start-shell.sh rotates quickshell.log for the new instance.
# In a scope of its own, so it does not share the fate of a terminal's or
# editor's scope (without a user manager it starts as before).
# Without the caller's own environment: everything the shell is started with
# reaches every application it starts (an agent's token, ELECTRON_RUN_AS_NODE,
# VSCODE_*). Names that belong to the caller are left out, everything else stays;
# start-shell.sh undoes the shell's own settings. Working directory = $HOME, as
# from Hyprland.
caller_only=()
editor_only=()
vscode=0
vscode_git=0
for name in $(compgen -e); do
  case $name in
    VSCODE_GIT_*) vscode=1 vscode_git=1 ;;
    VSCODE_*) vscode=1 ;;
  esac
  case $name in
    CLAUDECODE | CLAUDE_* | AI_AGENT \
      | ELECTRON_RUN_AS_NODE | ELECTRON_NO_ATTACH_CONSOLE | CHROME_DESKTOP | VSCODE_* | USER_ZDOTDIR \
      | TERM_PROGRAM | TERM_PROGRAM_VERSION | KITTY_WINDOW_ID | KITTY_PID | KITTY_LISTEN_ON | KITTY_PUBLIC_KEY \
      | ALACRITTY_WINDOW_ID | ALACRITTY_SOCKET | WINDOWID | TMUX | TMUX_PANE \
      | INVOCATION_ID | JOURNAL_STREAM | SYSTEMD_EXEC_PID | MANAGERPID | NOTIFY_SOCKET)
      caller_only+=(-u "$name") ;;
    # What VS Code's extension host hands its agents and terminals, Chromium's own
    # EGL_PLATFORM and FC_FONTATIONS included (EGL_PLATFORM=wayland crashed Citrix's
    # X11 window).
    COPILOT_* | MCP_CONNECTION_NONBLOCKING | APPLICATION_INSIGHTS_NO_STATSBEAT | MXC_BIN_DIR \
      | NoDefaultCurrentDirectoryInExePath | NO_AT_BRIDGE | EGL_PLATFORM | FC_FONTATIONS)
      editor_only+=(-u "$name") ;;
    # Hyprland's own stay (its token places what it starts).
    HL_*) ;;
    # Whatever else a caller keeps for itself, by kind: tokens, keys, passwords, cloud
    # CLI settings, Python/Conda environments, preloaded libraries.
    *_TOKEN | *_API_KEY | *SECRET* | *PASSWORD* | AWS_* | VIRTUAL_ENV | VIRTUAL_ENV_PROMPT | CONDA_* \
      | PYTHONPATH | PYTHONHOME | NODE_OPTIONS | LD_PRELOAD)
      caller_only+=(-u "$name") ;;
  esac
done
# An activated environment's bin directory leaves PATH with it.
path_without() {   # path_without PATH DIR
  local kept="" entry
  local IFS=:
  for entry in $1; do
    [[ $entry == "$2" || $entry == "$2/" ]] && continue
    kept+=${kept:+:}$entry
  done
  printf '%s' "$kept"
}
shell_path=$PATH
for prefix in "${VIRTUAL_ENV:-}" "${CONDA_PREFIX:-}"; do
  [[ -n $prefix ]] && shell_path=$(path_without "$shell_path" "$prefix/bin")
done
# Those go only when VS Code is the caller; a session may set one itself.
if (( vscode )); then caller_only+=("${editor_only[@]}"); fi
# VS Code's askpass helper is gone once VS Code is; the session's own stays.
if (( vscode_git )) && [[ -n ${GIT_ASKPASS+set} ]]; then caller_only+=(-u GIT_ASKPASS); fi
# An agent's GIT_EDITOR=true (no session chooses it) made `git commit` abort in
# launched terminals. CLAUDECODE agents also turn corepack's pinning off.
if [[ ${GIT_EDITOR-} == true ]]; then caller_only+=(-u GIT_EDITOR); fi
if [[ -n ${CLAUDECODE+set} && -n ${COREPACK_ENABLE_AUTO_PIN+set} ]]; then caller_only+=(-u COREPACK_ENABLE_AUTO_PIN); fi
# The zsh profile VS Code's shell integration puts in front of the user's.
if [[ -n ${ZDOTDIR:-} && -n ${USER_ZDOTDIR:-} && $ZDOTDIR != "$USER_ZDOTDIR" ]]; then
  caller_only+=(-u ZDOTDIR)
fi
# After every -u: env takes the first assignment as the end of its options.
if [[ $shell_path != "$PATH" ]]; then caller_only+=("PATH=$shell_path"); fi
start_shell() {
  if systemd-run --user --scope --quiet --collect true >/dev/null 2>&1; then
    ( cd -- "$HOME" 2>/dev/null || cd /
      setsid -f env "${caller_only[@]}" systemd-run --user --scope --quiet --collect --unit "buchhwin-shell-$$-$RANDOM" \
        -- "$project_dir/scripts/start-shell.sh" "$config_dir" </dev/null >/dev/null 2>&1 )
  else
    ( cd -- "$HOME" 2>/dev/null || cd /
      nohup env "${caller_only[@]}" "$project_dir/scripts/start-shell.sh" "$config_dir" >/dev/null 2>&1 & )
  fi
}
start_shell
# If the old instance still held the lock, the new one exited; try once more.
for _ in {1..40}; do
  sleep 0.1
  instance_running && exit 0
done
start_shell
