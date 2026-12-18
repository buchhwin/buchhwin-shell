#!/usr/bin/env bash
set -euo pipefail

# Reproducible checks that do not need a running desktop session.
#   scripts/test.sh            static checks and QML/JS unit tests
#   scripts/test.sh --session  additionally load the shell in a nested Hyprland
project_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)
strict_style=${BUCHHWIN_STRICT_STYLE:-1}

# A section that needs a binary this machine lacks is named, here and at the end:
# a run that skipped something must not read like one that did not. The
# private-data check never skips.
skipped=()
note_skip() {
  skipped+=("$1")
  printf 'skipped: %s\n' "$1"
}

printf '== JSON\n'
python3 "$project_dir/scripts/lib/checks.py" json

printf '== Shell scripts\n'
# bash -n only parses its first file argument, so check each file. Files without
# a .sh name are listed by hand (`buchhwin`, the nested key tool, the session's
# xdg-open), and the installers' sourced parts.
for script in "$project_dir"/scripts/*.sh "$project_dir"/install/*.sh \
  "$project_dir"/install/lib/*.sh "$project_dir"/install/packages/*.sh \
  "$project_dir"/tests/*.sh "$project_dir/session/buchhwin-shell-session" \
  "$project_dir"/scripts/lib/*.sh "$project_dir/scripts/nested-pointer" \
  "$project_dir/scripts/nested-keys" "$project_dir/scripts/buchhwin" "$project_dir/session/bin/xdg-open"; do
  bash -n "$script"
done
sh -n "$project_dir/session/buchhwin-shell-session-wrapper"
# The zsh completion of `buchhwin` (install.sh links it into site-functions).
zsh -n "$project_dir/shell-completion/_buchhwin"
sh -n "$project_dir/session/pam/buchhwin-lid-closed"

printf '== Hyprland configuration\n'
# The bindings and the shell's runtime copies of the config's numbers
# (HyprAnimations.js, Metrics.windowGap): pure Python, runs without Hyprland.
python3 "$project_dir/scripts/lib/checks.py" binds
python3 "$project_dir/scripts/lib/checks.py" hypr
if command -v Hyprland >/dev/null; then
  lua_output=$(Hyprland --verify-config --config "$project_dir/hypr/hyprland.lua" 2>&1)
  grep -q 'config ok' <<<"$lua_output" || { printf '%s\n' "$lua_output"; exit 1; }
  printf 'lua config ok\n'
else
  note_skip 'Hyprland configuration parses (Hyprland not installed; package hyprland on Fedora and Arch)'
fi

printf '== Hyprland plugin\n'
# The plugin compiles against the installed Hyprland's headers, so a renamed hook
# shows here, not as a big pointer at login. Built into a cache of its own.
if command -v g++ >/dev/null && pkg-config --exists hyprland 2>/dev/null; then
  plugin_cache=$(mktemp -d "${TMPDIR:-/tmp}/buchhwin-plugin.XXXXXX")
  plugin_status=0
  XDG_CACHE_HOME=$plugin_cache "$project_dir/scripts/hypr-plugin.sh" build || plugin_status=$?
  rm -rf -- "$plugin_cache"
  (( plugin_status == 0 )) || exit "$plugin_status"
else
  note_skip 'Hyprland plugin builds (needs g++ and the hyprland headers, pkg-config hyprland)'
fi

printf '== Akonadi bridge\n'
# The native bridge calendar-helper.py writes through on Arch compiles against the
# installed Akonadi, in a cache of its own. It is then asked only what it refuses
# before any Akonadi job, so nothing here reaches Akonadi.
if command -v g++ >/dev/null && pkg-config --exists Qt6Core 2>/dev/null \
    && [[ -r /usr/include/KPim6/AkonadiCore/akonadi_version.h ]]; then
  bridge_cache=$(mktemp -d "${TMPDIR:-/tmp}/buchhwin-bridge.XXXXXX")
  bridge_status=0
  bridge=$(XDG_CACHE_HOME=$bridge_cache "$project_dir/scripts/akonadi-bridge.sh" path) || bridge_status=$?
  if (( bridge_status == 0 )); then
    bridge_answers=$(printf '%s\n' 'not json' '{"op":"nope"}' '{"op":"items"}' '{"op":"item","id":0}' \
      '{"op":"create","collection":1,"text":""}' | BUCHHWIN_NESTED=1 "$bridge") || bridge_status=$?
    bridge_expected='{"error":"The request could not be read.","ok":false}
{"error":"Unknown request.","ok":false}
{"error":"No calendar was named.","ok":false}
{"error":"No event was named.","ok":false}
{"error":"Calendar writes only run in the real session.","ok":false}'
    if [[ $bridge_answers != "$bridge_expected" ]]; then
      printf 'the Akonadi bridge answered:\n%s\n' "$bridge_answers" >&2
      bridge_status=1
    fi
  fi
  rm -rf -- "$bridge_cache"
  (( bridge_status == 0 )) || exit "$bridge_status"
  printf 'akonadi bridge ok\n'
else
  note_skip 'Akonadi bridge builds (needs g++, Qt6Core and the Akonadi headers; package gcc and akonadi on Arch)'
fi

printf '== Style tokens\n'
if [[ $strict_style == 1 ]]; then
  python3 "$project_dir/scripts/lib/checks.py" style --strict
else
  python3 "$project_dir/scripts/lib/checks.py" style
fi

printf '== Signal handler parameters\n'
python3 "$project_dir/scripts/lib/checks.py" handlers
python3 "$project_dir/scripts/lib/checks.py" icons
python3 "$project_dir/scripts/lib/checks.py" ipc
python3 "$project_dir/scripts/lib/checks.py" reserved
python3 "$project_dir/scripts/lib/checks.py" plaintext
python3 "$project_dir/scripts/lib/checks.py" digits

printf '== QML lint\n'
# The Qt 6 one by name first: Qt 5's qmllint rejects --max-warnings.
qmllint_bin=""
for candidate in qmllint6 qmllint-qt6 /usr/lib64/qt6/bin/qmllint /usr/lib/qt6/bin/qmllint qmllint; do
  path=$(command -v "$candidate" 2>/dev/null) || continue
  version=$("$path" --version 2>/dev/null) || version=""
  if [[ $version == *" 6."* ]]; then qmllint_bin=$path; break; fi
done
if [[ -n $qmllint_bin ]]; then
  # Without Quickshell's qmltypes every `qs.*` name is unresolved, so the full
  # report goes to a file and only meaningful kinds are shown. Warnings do not fail
  # the run, a syntax error does (Quickshell compiles a file only when used).
  lint_log=${XDG_CACHE_HOME:-$HOME/.cache}/buchhwin-shell/qmllint.log
  mkdir -p "${lint_log%/*}"
  "$qmllint_bin" --max-warnings -1 $(find "$project_dir/shell" "$project_dir/services" "$project_dir/theme" -name '*.qml' 2>/dev/null) >"$lint_log" 2>&1 || true
  lint_shown=$(grep -E '\[(duplicate-property-binding|syntax|read-only-property)\]' "$lint_log" || true)
  [[ -n $lint_shown ]] && printf '%s\n' "$lint_shown"
  printf '%s: %s warnings in all, full report in %s\n' "${qmllint_bin##*/}" "$(grep -c '^Warning' "$lint_log" || true)" "$lint_log"
  if grep -q '\[syntax\]' "$lint_log"; then
    printf 'qmllint found syntax errors (the [syntax] lines above). Refusing success.\n' >&2
    exit 1
  fi
else
  note_skip 'QML lint (qmllint not installed; package qt6-qtdeclarative-devel, qt6-declarative on Arch)'
fi

printf '== QML/JS unit tests\n'
if command -v quickshell >/dev/null; then
  # The runner first: one that lets a binding loop pass would pass every test.
  "$project_dir/tests/qml-runner-test.sh"
  # Side by side (each in its own sandbox) on half the cores, four at most, so
  # timer-bound tests keep the time they expect. Output kept and printed in order;
  # the first failure in that order ends the suite.
  qml_jobs=$(( $(nproc 2>/dev/null || echo 2) / 2 ))
  (( qml_jobs < 1 )) && qml_jobs=1
  (( qml_jobs > 4 )) && qml_jobs=4
  qml_out=$(mktemp -d "${TMPDIR:-/tmp}/buchhwin-qmlout.XXXXXX")
  printf '%s\0' "$project_dir"/tests/qml/*Test.qml | xargs -0 -P "$qml_jobs" -n 1 sh -c \
    'name=${3##*/}; "$1" "$3" >"$2/$name.log" 2>&1; echo $? >"$2/$name.status"' sh "$project_dir/tests/run-qml-test.sh" "$qml_out" || true
  for test_file in "$project_dir"/tests/qml/*Test.qml; do
    test_name=${test_file##*/}
    cat -- "$qml_out/$test_name.log" 2>/dev/null || true
    test_status=$(cat -- "$qml_out/$test_name.status" 2>/dev/null || echo 1)
    if [[ $test_status != 0 ]]; then
      rm -rf -- "$qml_out"
      exit "$test_status"
    fi
  done
  rm -rf -- "$qml_out"
else
  note_skip 'QML/JS unit tests (quickshell not installed; package quickshell)'
fi

printf '== Python helpers\n'
python3 -m py_compile "$project_dir"/scripts/*.py
# A test exits 77 when this machine cannot run it, with the reason on its last
# line; that goes into the summary as a skip.
for test_file in "$project_dir"/tests/python/*_test.py; do
  test_status=0; test_output=$(python3 "$test_file" 2>&1) || test_status=$?
  printf '%s\n' "$test_output"
  if [[ $test_status -eq 77 ]]; then
    note_skip "${test_file##*/} ($(tail -n 1 <<<"$test_output"))"
  elif [[ $test_status -ne 0 ]]; then
    exit "$test_status"
  fi
done

printf '== Installers and session launcher\n'
"$project_dir/tests/install-test.sh"
"$project_dir/tests/bootstrap-test.sh"
"$project_dir/tests/session-launcher-test.sh"
"$project_dir/tests/deploy-test.sh"
"$project_dir/tests/doctor-test.sh"

printf '== Session actions\n'
"$project_dir/tests/start-shell-test.sh"
"$project_dir/tests/quickshell-dirs-test.sh"
"$project_dir/tests/session-action-test.sh"
"$project_dir/tests/shell-control-test.sh"
"$project_dir/tests/launch-app-test.sh"
"$project_dir/tests/launch-terminal-test.sh"
"$project_dir/tests/launch-default-test.sh"
"$project_dir/tests/app-env-test.sh"
"$project_dir/tests/wallet-unlock-test.sh"
"$project_dir/tests/x11-dpi-test.sh"
"$project_dir/tests/shell-update-test.sh"
"$project_dir/tests/updates-check-test.sh"
"$project_dir/tests/calendar-sync-test.sh"
"$project_dir/tests/screenshot-test.sh"

printf '== Lid installers\n'
"$project_dir/tests/fingerprint-lid-install-test.sh"
"$project_dir/tests/logind-lid-install-test.sh"
"$project_dir/tests/bluetooth-autoenable-test.sh"

printf '== Environment\n'
# doctor.sh asks whether this machine can run the session: a fact about the
# machine, not the code, so a build container skips it and says so
# (tests/doctor-test.sh tests doctor.sh itself on any machine).
if [[ ${BUCHHWIN_SKIP_ENVIRONMENT:-0} == 1 ]]; then
  note_skip 'Environment (doctor.sh checks a session host: Hyprland, Quickshell, Alacritty; BUCHHWIN_SKIP_ENVIRONMENT=1)'
else
  "$project_dir/scripts/doctor.sh" >/dev/null || { "$project_dir/scripts/doctor.sh"; exit 1; }
  printf 'doctor ok\n'
fi

printf '== Private data\n'
# Places, private keys, tokens, e-mail addresses and this user's home in every
# file Git would commit (rules in checks.py). Findings name file and line, never
# the text.
if ! python3 "$project_dir/scripts/lib/checks.py" private; then
  printf 'Possible private data found. Refusing success.\n' >&2
  exit 1
fi
printf 'none found\n'

# The smoke test exits 77 when it skipped its pointer steps and all else passed.
smoke() {
  local label=$1 smoke_status=0
  "$project_dir/scripts/smoke-session.sh" --nested || smoke_status=$?
  if [[ $smoke_status -eq 77 ]]; then
    note_skip "$label: pointer steps (scripts/nested-pointer cannot build)"
  elif [[ $smoke_status -ne 0 ]]; then
    exit "$smoke_status"
  fi
}
if [[ ${1:-} == --session ]]; then
  printf '== Nested session smoke test\n'
  smoke 'Nested session smoke test'
fi

if (( ${#skipped[@]} )); then
  printf 'All checks passed, with %d section(s) skipped:\n' "${#skipped[@]}"
  printf '  %s\n' "${skipped[@]}"
else
  printf 'All checks passed.\n'
fi
