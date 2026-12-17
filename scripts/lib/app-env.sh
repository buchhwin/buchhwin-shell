# shellcheck shell=bash
# The shell's own environment, and the one an application started from it gets.
# start-shell.sh runs quickshell with settings for the shell alone (malloc
# arenas, no Mesa threads, no client decorations, greyscale text, QS_ICON_THEME,
# no crash handler, no KDE platform theme); applications must not inherit them.
# So start-shell.sh writes down what it changed:
#   BUCHHWIN_APP_ENV_UNSET  the settings it set that the session did not have
#   BUCHHWIN_APP_QPA_THEME  the session's QT_QPA_PLATFORMTHEME, which the shell
#                           runs without
# and app_env_restore undoes both right before the application runs
# (scripts/launch-app.sh). Only the shell's own names are ever unset.
# A process from a shell without that record still has QS_ICON_THEME (only
# start-shell.sh sets it): the user manager's environment then says which values
# are the session's. Source this file.
app_env_shell_names=(MALLOC_ARENA_MAX MALLOC_CONF mesa_glthread GALLIUM_THREAD QT_WAYLAND_DISABLE_WINDOWDECORATION
  QSG_DISTANCEFIELD_ANTIALIASING QS_ICON_THEME QS_DISABLE_CRASH_HANDLER)

app_env_restore() {
  local name known line session
  if [[ -n ${BUCHHWIN_APP_ENV_UNSET+set} || -n ${BUCHHWIN_APP_QPA_THEME+set} ]]; then
    for name in ${BUCHHWIN_APP_ENV_UNSET:-}; do
      for known in "${app_env_shell_names[@]}"; do
        if [[ $name == "$known" ]]; then unset "$name"; fi
      done
    done
    if [[ -n ${BUCHHWIN_APP_QPA_THEME:-} ]]; then
      export QT_QPA_PLATFORMTHEME=$BUCHHWIN_APP_QPA_THEME
    fi
    unset BUCHHWIN_APP_ENV_UNSET BUCHHWIN_APP_QPA_THEME
  elif [[ -n ${QS_ICON_THEME:-} ]]; then
    session=$(systemctl --user show-environment 2>/dev/null) || session=""
    for name in "${app_env_shell_names[@]}"; do
      [[ -n ${!name+set} ]] || continue
      if ! grep -qxF -- "$name=${!name}" <<<"$session"; then unset "$name"; fi
    done
    if [[ -z ${QT_QPA_PLATFORMTHEME:-} ]]; then
      while IFS= read -r line; do
        if [[ $line == QT_QPA_PLATFORMTHEME=?* ]]; then
          export QT_QPA_PLATFORMTHEME=${line#*=}
          break
        fi
      done <<<"$session"
    fi
  fi
  return 0
}
