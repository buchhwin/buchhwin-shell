#!/usr/bin/env bash
set -euo pipefail
# scripts/hypr-plugin.sh against stub Hyprland, g++, pkg-config and hyprctl:
# one build per Hyprland, kept and loaded once; a new Hyprland builds anew and
# the old build goes; a failed build leaves nothing half-written; a nested
# session and a missing compiler load nothing.
project_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)
script="$project_dir/scripts/hypr-plugin.sh"
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/buchhwin-plugintest.XXXXXX")
trap 'rm -rf -- "$sandbox"' EXIT
failures=0
check() { if eval "$1"; then :; else printf 'FAIL hypr-plugin: %s\n' "$2"; failures=$((failures + 1)); fi; }

bin="$sandbox/bin"; calls="$sandbox/calls.log"; state="$sandbox/state"
mkdir -p "$bin" "$sandbox/include/hyprland/src" "$sandbox/cache" "$state"
printf '#define GIT_COMMIT_HASH "abc"\n' > "$sandbox/include/hyprland/src/version.h"
# The real tools the script itself needs, and nothing else from this machine.
for tool in bash sha256sum cut head cat mkdir mv rm dirname grep flock mktemp; do
  real=$(command -v "$tool" 2>/dev/null) || continue
  ln -s "$real" "$bin/$tool"
done
stub() {
  printf '#!/bin/sh\nprintf "%%s %%s\\n" "%s" "$*" >> "%s"\n%s\n' "$1" "$calls" "${2:-exit 0}" > "$bin/$1"
  chmod +x "$bin/$1"
}
# Hyprland: the version STUB_VERSION names.
stub Hyprland 'printf "Hyprland %s built from branch\n" "${STUB_VERSION:-0.57.2}"'
stub pkg-config 'printf -- "-I/stub/include\n"'
# g++: writes its -o file, or fails with STUB_GPP_FAIL.
stub g++ '[ -z "$STUB_GPP_FAIL" ] || exit 1
out=""; prev=""; for arg in "$@"; do [ "$prev" = "-o" ] && out=$arg; prev=$arg; done
printf "built\n" > "$out"'
# hyprctl: `plugin list` names the plugin once `plugin load` was called.
stub hyprctl 'case "$1 $2" in
  "plugin list") if [ -e "$STATE/loaded" ]; then printf "Plugin xcursor-scale by buchhwin\n"; else printf "no plugins loaded\n"; fi ;;
  "plugin load") : > "$STATE/loaded"; printf "ok\n" ;;
esac'
export STATE="$state"
if [[ $(PATH="$bin" command -v hyprctl) != "$bin/hyprctl" || $(PATH="$bin" command -v g++) != "$bin/g++" ]]; then
  printf 'hypr-plugin test: the stubs are not what PATH finds, refusing to run\n' >&2
  exit 1
fi

# run [ARGS...]: the script in the sandbox; $out, $status, $err.
run() {
  : > "$calls"
  # shellcheck disable=SC2034 # status is read in check's eval
  out=$(env -u HYPRLAND_INSTANCE_SIGNATURE PATH="$bin" HOME="$sandbox/home" XDG_CACHE_HOME="$sandbox/cache" \
    BUCHHWIN_INCLUDE_DIR="$sandbox/include" "$bin/bash" "$script" "$@" 2>"$sandbox/stderr.log") && status=0 || status=$?
  err=$(cat "$sandbox/stderr.log")
}
builds() { find "$sandbox/cache/buchhwin-shell/plugins" -name 'xcursor-scale.so' 2>/dev/null | sort; }

# ---- the first load: built, then loaded -------------------------------------------
run load
first=$(builds)
check '[[ $status -eq 0 && $(wc -l <<<"$first") -eq 1 && -s $first ]]' "one build for this Hyprland ($first; $err)"
check 'grep -q "^g++ " "$calls" && grep -qx "hyprctl plugin load $first" "$calls"' "built and loaded from its place ($(cat "$calls"))"

# ---- again: the cached build, nothing loaded twice --------------------------------
run load
check '[[ $status -eq 0 ]] && ! grep -q "^g++ " "$calls" && ! grep -q "^hyprctl plugin load" "$calls"' \
  "a loaded plugin is neither built nor loaded again ($(cat "$calls"))"
rm -f "$state/loaded"
run load
check '! grep -q "^g++ " "$calls" && grep -q "^hyprctl plugin load" "$calls"' "a cached build is loaded without a compile"

# ---- a new Hyprland: a new build, the old one gone ---------------------------------
rm -f "$state/loaded"
STUB_VERSION=0.58.0 run load
second=$(builds)
check '[[ $status -eq 0 && $(wc -l <<<"$second") -eq 1 && $second != "$first" && ! -e $first ]]' \
  "another Hyprland builds anew and the old build goes ($second)"
STUB_VERSION=0.58.0 run status
check 'grep -qx "built:    $second" <<<"$out" && grep -qx "loaded:   yes" <<<"$out"' "status names the build and that it is loaded ($out)"

# ---- a failed build ------------------------------------------------------------------
rm -f "$state/loaded"
STUB_VERSION=0.59.0 STUB_GPP_FAIL=1 run load
check '[[ $status -ne 0 ]] && ! grep -q "^hyprctl plugin load" "$calls"' "a failed build loads nothing"
check '[[ -z $(find "$sandbox/cache" -name "*.partial") && $(builds) == "$second" ]]' \
  "and leaves no half-written file, the last good build kept ($(builds))"
check 'grep -q "build failed for Hyprland 0.59.0" <<<"$err"' "and says why ($err)"

# ---- a nested session: the host's compositor is left alone ---------------------------
BUCHHWIN_NESTED=1 run load
check '[[ $status -eq 0 ]] && ! grep -q "^g++ \|^hyprctl " "$calls"' "a nested session builds and loads nothing ($(cat "$calls"))"

# ---- no compiler -----------------------------------------------------------------------
mv "$bin/g++" "$sandbox/g++.away"
STUB_VERSION=0.60.0 run load
check '[[ $status -ne 0 ]] && grep -q "cannot build without: g++" <<<"$err" && ! grep -q "^hyprctl plugin load" "$calls"' \
  "without g++ it says so and loads nothing ($err)"
mv "$sandbox/g++.away" "$bin/g++"

if (( failures )); then printf 'TESTS FAILED hypr-plugin (%d failed)\n' "$failures"; exit 1; fi
printf 'TESTS PASSED hypr-plugin\n'
