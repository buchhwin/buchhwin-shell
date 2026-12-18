#!/usr/bin/env bash
# scripts/hypr-plugin.sh against stand-ins (its build lock and load; hypr-plugin-test.sh
# has the cache and the headers): one build per Hyprland and source,
# none while the plugin is loaded, an old Hyprland's build removed, nothing in
# a nested session, and a load Hyprland refuses is a failure. Hyprland, hyprctl,
# g++ and pkg-config are stand-ins that record their calls; the cache is the
# sandbox's. Nothing reaches the running compositor.
set -uo pipefail
cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." || exit 1
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/buchhwin-plugintest.XXXXXX")
trap 'rm -rf -- "$sandbox"' EXIT
failures=0
check() { if eval "$1"; then :; else printf 'FAIL hypr-plugin-build: %s\n' "$2"; failures=$((failures + 1)); fi; }

bin="$sandbox/bin"
calls="$sandbox/calls.log"
mkdir -p "$bin"
# The installed Hyprland's version line is $HYPR_VERSION.
printf '#!/bin/sh\necho "Hyprland ${HYPR_VERSION:-0.57.0} built from branch"\n' > "$bin/Hyprland"
# `plugin list` names the plugin while $LOADED exists; `plugin load` answers
# $LOAD_ANSWER (ok by default) and marks it loaded.
cat > "$bin/hyprctl" <<'EOF'
#!/bin/sh
printf 'hyprctl %s\n' "$*" >> "$CALLS"
case "$1 $2" in
  "plugin list") [ -e "$LOADED" ] && printf 'Plugin xcursor-scale by test:\n\tHandle: 0x1\n' || echo 'no plugins loaded'; exit 0 ;;
  "plugin load") answer=${LOAD_ANSWER:-ok}; [ "$answer" = ok ] && : > "$LOADED"; echo "$answer"; exit 0 ;;
esac
exit 0
EOF
# g++ writes its -o file after $GXX_DELAY seconds, so two runs can overlap.
cat > "$bin/g++" <<'EOF'
#!/bin/sh
printf 'g++ %s\n' "$*" >> "$CALLS"
out=""
while [ $# -gt 0 ]; do [ "$1" = -o ] && out=$2; shift; done
sleep "${GXX_DELAY:-0}"
printf 'built\n' > "$out"
EOF
printf '#!/bin/sh\necho "-I/usr/include/hyprland"\n' > "$bin/pkg-config"
chmod +x "$bin"/*
headers="$sandbox/version.h"
printf '#define HYPRLAND_VERSION "0.57.0"\n' > "$headers"
cache="$sandbox/cache/buchhwin-shell/plugins"

plugin() {
  env -u BUCHHWIN_NESTED PATH="$bin:$PATH" CALLS="$calls" LOADED="$sandbox/loaded" XDG_CACHE_HOME="$sandbox/cache" \
    BUCHHWIN_HYPR_HEADERS="$headers" "$@" bash ./scripts/hypr-plugin.sh load 2>>"$sandbox/stderr.log"
}
builds() { grep -c '^g++ ' "$calls" 2>/dev/null || true; }
built() { find "$cache" -name 'xcursor-scale.so' 2>/dev/null | wc -l; }

# A first load builds once and loads it.
: > "$calls"; rm -f "$sandbox/loaded"
plugin; status=$?
check '[[ $status == 0 && $(builds) == 1 && $(built) == 1 ]]' "a first load builds once (status $status, $(builds) builds, $(built) files)"
check 'grep -q "^hyprctl plugin load $cache/.*/xcursor-scale.so" "$calls"' "and loads the build"
check '[[ -z $(find "$cache" -name "*.partial*") ]]' 'and leaves no partial file'
# shellcheck disable=SC2034 # read in check's eval
first=$(find "$cache" -name 'xcursor-scale.so')

# Loaded already: nothing is built, even for another installed Hyprland (an
# upgrade without a new login), and nothing loaded twice.
: > "$calls"
plugin HYPR_VERSION=0.58.0
check '[[ $(builds) == 0 ]] && ! grep -q "plugin load" "$calls"' "a loaded plugin builds and loads nothing ($(tr '\n' ' ' < "$calls"))"
check '[[ -s $first ]]' "and the running Hyprland's build stays"

# Not loaded, same Hyprland: the cached build is loaded without a compile.
: > "$calls"; rm -f "$sandbox/loaded"
plugin
check '[[ $(builds) == 0 ]] && grep -q "plugin load" "$calls"' "a cached build is loaded without a compile"

# A new Hyprland: one new build, and the old one goes.
: > "$calls"; rm -f "$sandbox/loaded"
plugin HYPR_VERSION=0.58.0
check '[[ $(builds) == 1 && $(built) == 1 && ! -e $first ]]' "a new Hyprland gets one build and the old one goes ($(built) files)"

# Two loads at once (login and the Settings switch): one compile, one load.
rm -rf -- "$cache"; : > "$calls"; rm -f "$sandbox/loaded"
plugin HYPR_VERSION=0.59.0 GXX_DELAY=0.5 & first_run=$!
sleep 0.1
plugin HYPR_VERSION=0.59.0 GXX_DELAY=0.5
wait "$first_run"
check '[[ $(builds) == 1 && $(built) == 1 ]]' "two loads at once compile once ($(builds) builds)"
check '[[ $(grep -c "plugin load" "$calls") == 1 ]]' "and load once ($(grep -c "plugin load" "$calls") loads)"

# Hyprland refuses the build (another API): a failure, said.
: > "$calls"; rm -f "$sandbox/loaded"; : > "$sandbox/stderr.log"
plugin LOAD_ANSWER="error: version mismatch"; status=$?
check '[[ $status == 1 ]] && grep -q "did not load" "$sandbox/stderr.log"' "a refused load fails and says so (status $status)"

# A nested session leaves its compositor alone.
: > "$calls"; rm -rf -- "$cache"
plugin BUCHHWIN_NESTED=1; status=$?
check '[[ $status == 0 && ! -s $calls && $(built) == 0 ]]' "a nested session builds and loads nothing ($(tr '\n' ' ' < "$calls"))"

# Without the headers nothing is compiled, and the reason is named.
: > "$calls"; : > "$sandbox/stderr.log"
plugin BUCHHWIN_HYPR_HEADERS="$sandbox/missing.h"; status=$?
check '[[ $status == 1 && $(builds) == 0 ]] && grep -q "cannot build without: .*missing.h" "$sandbox/stderr.log"' \
  "missing headers stop the build with a reason (status $status)"

if (( failures )); then
  printf 'TESTS FAILED hypr-plugin-build (%d)\n' "$failures"
  exit 1
fi
printf 'TESTS PASSED hypr-plugin-build\n'
