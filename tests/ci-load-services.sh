#!/usr/bin/env bash
set -euo pipefail

# For CI: every service and theme singleton, loaded offscreen from a copy of
# the repository as the shell loads them, so a missing import or a type error
# in a service fails a job (in the session it takes the whole shell down). The
# unit tests load only what each test touches.
#
# Not the components under shell/: their PanelWindows need a Wayland
# compositor, and one failure makes its whole module "not installed".
#
# Not for a developer's machine: the services start helpers and talk to the
# system bus as the real shell does. Refuses outside GitHub Actions unless
# BUCHHWIN_LOAD_ISOLATED=1 says this is a sandbox of its own (a bwrap, say).
#
#   tests/ci-load-services.sh [SECONDS]     how long the services run (15)
#
# BUCHHWIN_LOAD_CALENDAR=1 (where the package list is installed) also compiles
# services/calendar/CalendarBackend.qml, which the service loads on demand and
# is otherwise checked nowhere before a session.
if [[ ${GITHUB_ACTIONS:-} != true && ${BUCHHWIN_LOAD_ISOLATED:-0} != 1 ]]; then
  printf 'ci-load-services: refusing outside CI - the services would reach this machine'"'"'s system bus.\n' >&2
  printf 'Set BUCHHWIN_LOAD_ISOLATED=1 only inside a sandbox of its own.\n' >&2
  exit 2
fi
seconds=${1:-15}
project_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/buchhwin-load.XXXXXX")
trap 'rm -rf -- "$sandbox"' EXIT
root="$sandbox/root"
mkdir -p "$root" "$sandbox/config" "$sandbox/state" "$sandbox/cache"
mkdir -m 700 "$sandbox/run"
# What Git would commit, as tests/run-qml-test.sh copies it.
if [[ $(git -C "$project_dir" rev-parse --show-toplevel 2>/dev/null) == "$project_dir" ]]; then
  git -C "$project_dir" ls-files -z -co --exclude-standard \
    | (cd -- "$project_dir" && while IFS= read -r -d '' file; do
        [[ -e $file || -L $file ]] && printf '%s\0' "$file"; done) \
    | tar -C "$project_dir" --null -T - -cf - | tar -C "$root" -xf -
else
  tar -C "$project_dir" --exclude=.git --exclude=.claude --exclude=.cache --exclude=docs \
    --exclude=__pycache__ -cf - . | tar -C "$root" -xf -
fi

# One property per singleton: reading it makes the singleton, as the first
# use in the shell would.
singletons=()
for file in "$project_dir"/services/*.qml "$project_dir"/theme/*.qml; do
  grep -q '^pragma Singleton' "$file" || continue
  singletons+=("$(basename -- "$file" .qml)")
done
(( ${#singletons[@]} > 40 )) || { printf 'ci-load-services: only %d singletons found\n' "${#singletons[@]}" >&2; exit 1; }
{
  printf 'import QtQuick\nimport Quickshell\nimport qs.services\nimport qs.theme\n\nScope {\n'
  for name in "${singletons[@]}"; do printf '    readonly property var load%s: %s\n' "$name" "$name"; done
  printf '    Component.onCompleted: {\n'
  printf '        console.info("SERVICES LOADED: %d")\n' "${#singletons[@]}"
  if [[ ${BUCHHWIN_LOAD_CALENDAR:-0} == 1 ]]; then
    printf '        const calendar = Qt.createComponent(Qt.resolvedUrl("services/calendar/CalendarBackend.qml"))\n'
    printf '        console.info("CALENDAR BACKEND: " + (calendar.status === Component.Ready ? "compiled" : calendar.errorString()))\n'
  fi
  printf '    }\n}\n'
} > "$root/__load__.qml"

# A private session bus; no compositor, display or Hyprland. The helpers the
# services start fail here, so their stderr ("... stderr:") is left out of the
# verdict. The display goes before the bus starts: what the bus activates (the
# portals) has the bus daemon's environment.
output="$sandbox/output.log"
status=0
env -u WAYLAND_DISPLAY -u DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u BUCHHWIN_SHELL_PATH dbus-run-session -- env \
  QT_QPA_PLATFORM=offscreen XDG_CONFIG_HOME="$sandbox/config" XDG_STATE_HOME="$sandbox/state" \
  XDG_CACHE_HOME="$sandbox/cache" XDG_RUNTIME_DIR="$sandbox/run" \
  timeout --kill-after=5 "$seconds" quickshell -p "$root/__load__.qml" >"$output" 2>&1 || status=$?

failures='TypeError|ReferenceError|SyntaxError|is not a type|is not installed|[Ff]ailed to load|Unable to assign|Cannot assign|Binding loop|recursive rearrange'
problems=$(grep -v 'stderr: ' "$output" | grep -E "$failures") || problems=""
if ! grep -q "SERVICES LOADED: ${#singletons[@]}" "$output"; then
  cat "$output"
  printf 'ci-load-services: the services did not load (quickshell exited %d)\n' "$status" >&2
  exit 1
fi
if [[ ${BUCHHWIN_LOAD_CALENDAR:-0} == 1 ]] && ! grep -q 'CALENDAR BACKEND: compiled' "$output"; then
  grep -A3 'CALENDAR BACKEND' "$output" || true
  printf 'ci-load-services: the calendar backend did not compile\n' >&2
  exit 1
fi
if [[ -n $problems ]]; then
  printf '%s\n' "$problems"
  printf 'ci-load-services: %d service problem line(s) above\n' "$(grep -c . <<<"$problems")" >&2
  exit 1
fi
printf 'ci-load-services: %d services and theme singletons loaded\n' "${#singletons[@]}"
