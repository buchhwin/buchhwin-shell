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

# A Python or shell test that hangs (a stub waiting on stdin, a build lock left
# behind) ends after five minutes with its name, not a silent wait.
test_timeout=${BUCHHWIN_TEST_TIMEOUT:-300}
run_test() {
  local rc=0
  timeout --kill-after=10 "$test_timeout" "$@" || rc=$?
  if (( rc == 124 || rc == 137 )); then
    printf 'timed out after %s s: %s\n' "$test_timeout" "${1##*/}" >&2
  fi
  return "$rc"
}

# The plugin and the Akonadi bridge build into a cache of the suite's own that
# stays: both key their builds on source, headers and versions, so a changed
# source is built and tested, an unchanged one is not compiled again on every
# run and deploy. CI starts from nothing anyway.
if [[ ${GITHUB_ACTIONS:-} == true ]]; then
  build_cache=$(mktemp -d "${TMPDIR:-/tmp}/buchhwin-builds.XXXXXX")
  trap 'rm -rf -- "$build_cache"' EXIT
else
  build_cache=${XDG_CACHE_HOME:-$HOME/.cache}/buchhwin-shell/test-builds
  mkdir -p -- "$build_cache"
fi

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
# shows here, not as a big pointer at login. Built into the suite's own cache.
if command -v g++ >/dev/null && pkg-config --exists hyprland 2>/dev/null; then
  plugin_status=0
  XDG_CACHE_HOME=$build_cache "$project_dir/scripts/hypr-plugin.sh" build || plugin_status=$?
  (( plugin_status == 0 )) || exit "$plugin_status"
else
  note_skip 'Hyprland plugin builds (needs g++ and the hyprland headers, pkg-config hyprland)'
fi

printf '== Nested input tools\n'
# The smoke's virtual pointer and keyboard (tests/tools/*.c) are built wherever
# they can be, so a source that no longer compiles fails here, not as a skipped
# step of the nested smoke. Exit 3: a compiler or headers missing.
for tool in nested-pointer nested-keys; do
  tool_status=0
  tool_why=$("$project_dir/scripts/$tool" --build 2>&1 >/dev/null) || tool_status=$?
  if (( tool_status == 3 )); then
    note_skip "$tool builds (${tool_why##*$'\n'})"
  elif (( tool_status != 0 )); then
    printf '%s\n' "$tool_why" >&2
    exit "$tool_status"
  else
    printf '%s builds\n' "$tool"
  fi
done

printf '== Akonadi bridge\n'
# The native bridge calendar-helper.py writes through on Arch compiles against the
# installed Akonadi, in the suite's own cache. It is then asked only what it refuses
# before any Akonadi job, so nothing here reaches Akonadi.
if command -v g++ >/dev/null && pkg-config --exists Qt6Core 2>/dev/null \
    && [[ -r /usr/include/KPim6/AkonadiCore/akonadi_version.h ]]; then
  bridge_status=0
  bridge=$(XDG_CACHE_HOME=$build_cache timeout 300 "$project_dir/scripts/akonadi-bridge.sh" path) || bridge_status=$?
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
  # The two entry points at the root too: no offscreen test loads them.
  mapfile -t qml_files < <(find "$project_dir/shell" "$project_dir/services" "$project_dir/theme" -name '*.qml' 2>/dev/null)
  "$qmllint_bin" --max-warnings -1 "$project_dir/shell.qml" "$project_dir/lock.qml" \
    "${qml_files[@]}" >"$lint_log" 2>&1 || true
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
  # every failing test is named, then the first one's status ends the suite. A
  # part a test could not run here ("SKIPPED name: reason") is named as a skip.
  qml_jobs=$(( $(nproc 2>/dev/null || echo 2) / 2 ))
  (( qml_jobs < 1 )) && qml_jobs=1
  (( qml_jobs > 4 )) && qml_jobs=4
  qml_out=$(mktemp -d "${TMPDIR:-/tmp}/buchhwin-qmlout.XXXXXX")
  printf '%s\0' "$project_dir"/tests/qml/*Test.qml | xargs -0 -P "$qml_jobs" -n 1 sh -c \
    'name=${3##*/}; "$1" "$3" >"$2/$name.log" 2>&1; echo $? >"$2/$name.status"' sh "$project_dir/tests/run-qml-test.sh" "$qml_out" || true
  qml_status=0 qml_failed=()
  for test_file in "$project_dir"/tests/qml/*Test.qml; do
    test_name=${test_file##*/}
    cat -- "$qml_out/$test_name.log" 2>/dev/null || true
    test_status=$(cat -- "$qml_out/$test_name.status" 2>/dev/null || echo 1)
    if [[ $test_status != 0 ]]; then
      qml_failed+=("$test_name")
      (( qml_status )) || qml_status=$test_status
    fi
    while IFS= read -r part; do
      note_skip "${test_name%.qml}: ${part#*SKIPPED }"
    done < <(grep -h 'SKIPPED ' -- "$qml_out/$test_name.log" 2>/dev/null || true)
  done
  rm -rf -- "$qml_out"
  if (( qml_status )); then
    printf 'failed QML tests: %s\n' "${qml_failed[*]}" >&2
    exit "$qml_status"
  fi
else
  note_skip 'QML/JS unit tests (quickshell not installed; package quickshell)'
fi

printf '== Python helpers\n'
python3 -m py_compile "$project_dir"/scripts/*.py
# A test exits 77 when this machine cannot run it, with the reason on its last
# line; that goes into the summary as a skip, as does a part it could not run
# ("skipped part: reason").
for test_file in "$project_dir"/tests/python/*_test.py; do
  test_status=0; test_output=$(run_test python3 "$test_file" 2>&1) || test_status=$?
  printf '%s\n' "$test_output"
  while IFS= read -r part; do
    note_skip "${test_file##*/}: ${part#skipped part: }"
  done < <(grep '^skipped part: ' <<<"$test_output" || true)
  if [[ $test_status -eq 77 ]]; then
    note_skip "${test_file##*/} ($(tail -n 1 <<<"$test_output"))"
  elif [[ $test_status -ne 0 ]]; then
    exit "$test_status"
  fi
done

printf '== Installers and session launcher\n'
run_test "$project_dir/tests/install-test.sh"
run_test "$project_dir/tests/bootstrap-test.sh"
run_test "$project_dir/tests/session-launcher-test.sh"
run_test "$project_dir/tests/deploy-test.sh"
run_test "$project_dir/tests/doctor-test.sh"
run_test "$project_dir/tests/hypr-plugin-build-test.sh"

printf '== Session actions\n'
run_test "$project_dir/tests/start-shell-test.sh"
run_test "$project_dir/tests/quickshell-dirs-test.sh"
run_test "$project_dir/tests/session-action-test.sh"
run_test "$project_dir/tests/shell-control-test.sh"
run_test "$project_dir/tests/nested-guard-test.sh"
run_test "$project_dir/tests/launch-app-test.sh"
run_test "$project_dir/tests/launch-terminal-test.sh"
run_test "$project_dir/tests/launch-default-test.sh"
run_test "$project_dir/tests/app-env-test.sh"
run_test "$project_dir/tests/wallet-unlock-test.sh"
run_test "$project_dir/tests/x11-dpi-test.sh"
run_test "$project_dir/tests/hypr-plugin-test.sh"
run_test "$project_dir/tests/shell-update-test.sh"
run_test "$project_dir/tests/updates-check-test.sh"
run_test "$project_dir/tests/calendar-sync-test.sh"
run_test "$project_dir/tests/screenshot-test.sh"

printf '== Lid installers\n'
run_test "$project_dir/tests/fingerprint-lid-install-test.sh"
run_test "$project_dir/tests/logind-lid-install-test.sh"
run_test "$project_dir/tests/bluetooth-autoenable-test.sh"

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

# The smoke test exits 77 when it skipped steps and all else passed; its
# "skip" lines say which and why.
smoke() {
  local label=$1 smoke_status=0 smoke_log
  smoke_log=$(mktemp "${TMPDIR:-/tmp}/buchhwin-smoke.XXXXXX")
  # pipefail: the smoke's status, not tee's.
  "$project_dir/scripts/smoke-session.sh" --nested | tee "$smoke_log" || smoke_status=$?
  if [[ $smoke_status -eq 77 ]]; then
    while IFS= read -r line; do
      note_skip "$label: $line"
    done < <(sed -n 's/^skip  *//p' "$smoke_log")
  fi
  rm -f -- "$smoke_log"
  [[ $smoke_status -eq 0 || $smoke_status -eq 77 ]] || exit "$smoke_status"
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
