#!/usr/bin/env bash
set -euo pipefail

# scripts/deploy.sh against a throwaway clone and a fake HOME: --init creates
# the stable worktree and links, a deploy fast-forwards and restarts the shell
# only for shell files, --rollback returns to the previous commit, dirty or
# diverged states are refused. Everything that reaches the session is stubbed.
project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
# reload-shell.sh starts the (stub) shell detached; give it a moment to finish.
cleanup() { rm -rf -- "$work" 2>/dev/null || { sleep 1; rm -rf -- "$work"; }; }
trap cleanup EXIT

fail() { printf 'deploy-test: %s\n' "$*" >&2; exit 1; }

mkdir -p "$work/home"
# Every tool that would reach the host's session records its call instead
# (the clone's real start-shell.sh would use the real user manager, kded6 and
# helpers). systemd-run and setsid run in place; `quickshell list` names an
# instance from a start until a `kill`; systemctl knows no unit as running;
# pgrep finds nothing.
mkdir -p "$work/bin"
for tool in busctl pkill notify-send; do
  printf '#!/bin/sh\necho "%s $*" >> "%s/calls.log"\n' "$tool" "$work" > "$work/bin/$tool"
done
# hyprctl lists no instance (`-j instances` answers for the stand-in nested
# compositor below, once its pid file is there; the plain list names two
# instances while $work/two-instances exists, for the deploy's count).
cat > "$work/bin/hyprctl" <<EOF
#!/bin/sh
echo "hyprctl \$*" >> "$work/calls.log"
if [ "\$*" = "-j instances" ] && [ -s "$work/nested/hyprland.pid" ]; then
  printf '[{"instance":"nested-stub","pid":%s,"wl_socket":"wayland-nested-stub"}]\n' "\$(cat "$work/nested/hyprland.pid")"
fi
if [ "\$*" = "configerrors" ] && [ -e "$work/config-errors" ]; then
  cat "$work/config-errors"
fi
if [ "\$*" = "instances" ] && [ -e "$work/two-instances" ]; then
  printf 'instance deploy-test:\n\twl socket: wayland-0\n\ninstance nested-other:\n\twl socket: wayland-9\n'
fi
exit 0
EOF
# The stand-in nested compositor: it only lives, with the environment
# nested-session.sh gives it.
printf '#!/bin/sh\nexec sleep 30\n' > "$work/bin/Hyprland"
cat > "$work/bin/systemctl" <<EOF
#!/bin/sh
echo "systemctl \$*" >> "$work/calls.log"
case "\$*" in *is-active*) exit 3 ;; esac
exit 0
EOF
cat > "$work/bin/pgrep" <<EOF
#!/bin/sh
echo "pgrep \$*" >> "$work/calls.log"
exit 1
EOF
cat > "$work/bin/quickshell" <<EOF
#!/bin/sh
echo "quickshell \$*" >> "$work/calls.log"
case "\$1" in
  kill) rm -f "$work/up" ;;
  list) [ -e "$work/up" ] && echo '[{"id":"stand-in"}]' ;;
  *) touch "$work/up" ;;
esac
exit 0
EOF
cat > "$work/bin/systemd-run" <<EOF
#!/bin/sh
echo "systemd-run \$*" >> "$work/calls.log"
while [ \$# -gt 0 ] && [ "\$1" != "--" ] && [ "\$1" != "true" ]; do shift; done
[ "\$1" = "--" ] && shift
exec "\$@"
EOF
cat > "$work/bin/setsid" <<EOF
#!/bin/sh
echo "setsid \$*" >> "$work/calls.log"
[ "\$1" = "-f" ] && shift
exec "\$@"
EOF
chmod +x "$work/bin"/*
export PATH="$work/bin:$PATH" HOME="$work/home" XDG_CONFIG_HOME="$work/home/.config"
# A Hyprland session of the test's own: its signature and socket in a runtime
# directory of the sandbox (the shell is only restarted inside a session).
# The nested sandbox goes there too.
export HYPRLAND_INSTANCE_SIGNATURE=deploy-test BUCHHWIN_SHELL_PATH='' XDG_RUNTIME_DIR="$work/run"
mkdir -p "$XDG_RUNTIME_DIR/hypr/deploy-test" "$XDG_RUNTIME_DIR/hypr/nested-stub"
chmod 700 "$XDG_RUNTIME_DIR/hypr/deploy-test" "$XDG_RUNTIME_DIR/hypr/nested-stub"
for sig in deploy-test nested-stub; do
  python3 -c "import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1])" "$XDG_RUNTIME_DIR/hypr/$sig/.socket.sock"
done
unset XDG_STATE_HOME BUCHHWIN_NESTED BUCHHWIN_NESTED_DIR BUCHHWIN_START_WITHOUT_HYPRLAND BUCHHWIN_NESTED_FRESH
# The shell's own settings and its record of them, from a caller the shell
# started, would send start-shell.sh to the user manager (a stub here too).
unset MALLOC_ARENA_MAX MALLOC_CONF mesa_glthread GALLIUM_THREAD QT_WAYLAND_DISABLE_WINDOWDECORATION \
  QSG_DISTANCEFIELD_ANTIALIASING QS_ICON_THEME BUCHHWIN_APP_ENV_UNSET BUCHHWIN_APP_QPA_THEME
for tool in systemctl hyprctl quickshell systemd-run setsid busctl pgrep pkill Hyprland; do
  [[ $(command -v "$tool") == "$work/bin/$tool" ]] || fail "the $tool stub is not first in PATH"
done

dev="$work/dev"
git clone --quiet --no-hardlinks "$project_dir" "$dev"
git -C "$dev" checkout --quiet -B main HEAD
git -C "$dev" config user.email test@example.invalid
git -C "$dev" config user.name test
# The clone gets the working tree's script under test and what it sources
# (nested-guard.sh): with the committed one a new guard would be "command not
# found", which an `if` reads as false.
cp "$project_dir/scripts/deploy.sh" "$project_dir/scripts/reload-shell.sh" \
  "$project_dir/scripts/stop-shell.sh" "$project_dir/scripts/start-shell.sh" \
  "$project_dir/scripts/nested-session.sh" "$dev/scripts/"
mkdir -p "$dev/scripts/lib" && cp "$project_dir/scripts/lib/reload.sh" "$project_dir/scripts/lib/app-env.sh" \
  "$project_dir/scripts/lib/nested-guard.sh" "$project_dir/scripts/lib/quickshell-dirs.sh" "$dev/scripts/lib/"
# The suite a deploy runs first is a stand-in: it records its call and passes
# or fails as $STUB_TEST_STATUS says. The real suite never runs inside its own test.
cat > "$dev/scripts/test.sh" <<EOF
#!/bin/sh
echo "\$* FRESH=\${BUCHHWIN_NESTED_FRESH-} DIR=\${BUCHHWIN_NESTED_DIR-}" >> "$work/suite.log"
exit "\${STUB_TEST_STATUS:-1}"
EOF
chmod +x "$dev/scripts/test.sh"
# Nothing to commit is fine (the stub may already be the checkout's); any other
# failure would leave the cases below on an unknown tree.
git -C "$dev" add -A
if [[ -n $(git -C "$dev" status --porcelain) ]]; then
  git -C "$dev" commit --quiet -m "test: current scripts" || { printf 'FAIL deploy: the fixture commit failed\n'; exit 1; }
fi
export BUCHHWIN_STABLE_DIR="$work/home/.local/share/buchhwin-shell-stable"
deploy() { "$dev/scripts/deploy.sh" "$@"; }

grep -q 'No stable worktree' <<<"$(deploy --status)" || fail "status without worktree"
deploy --no-test --no-reload >/dev/null 2>&1 && fail "deploy without worktree must fail"

deploy --init --no-reload >/dev/null
[[ -e $BUCHHWIN_STABLE_DIR/.git ]] || fail "stable worktree missing"
[[ $(readlink -f "$HOME/.local/share/buchhwin-shell") == "$BUCHHWIN_STABLE_DIR" ]] || fail "session link not on stable"
[[ $(readlink -f "$HOME/.local/bin/buchhwin-shell-session") == "$BUCHHWIN_STABLE_DIR/session/buchhwin-shell-session" ]] \
  || fail "launcher link not on stable"
[[ $(git -C "$dev" rev-parse stable) == $(git -C "$dev" rev-parse main) ]] || fail "stable not at main"

# A docs-only change deploys without restarting the shell.
echo "docs" >> "$dev/README.md"
git -C "$dev" commit --quiet -am "docs: change"
: > "$work/calls.log"
deploy --no-test >/dev/null
[[ $(git -C "$BUCHHWIN_STABLE_DIR" rev-parse HEAD) == $(git -C "$dev" rev-parse main) ]] || fail "docs deploy not applied"
grep -q 'quickshell kill' "$work/calls.log" && fail "docs deploy restarted the shell"
grep -q 'hyprctl reload' "$work/calls.log" && fail "docs deploy reloaded Hyprland"

# A deploy that changed no file restarts nothing (an empty diff is one empty
# line to a here-string, which `grep -v` matches).
git -C "$dev" commit --quiet --allow-empty -m "chore: nothing at all"
: > "$work/calls.log"
deploy --no-test >/dev/null
[[ $(git -C "$BUCHHWIN_STABLE_DIR" rev-parse HEAD) == $(git -C "$dev" rev-parse main) ]] || fail "empty deploy not applied"
grep -q 'quickshell kill' "$work/calls.log" && fail "a deploy that changed nothing restarted the shell"
grep -q 'hyprctl reload' "$work/calls.log" && fail "a deploy that changed nothing reloaded Hyprland"

# A shell and Hyprland change restarts both.
echo "// test" >> "$dev/shell.qml"
echo "-- test" >> "$dev/hypr/hyprland.lua"
git -C "$dev" commit --quiet -am "fix: shell and hypr change"
: > "$work/calls.log"
deploy --no-test >/dev/null
grep -q 'quickshell kill --path' "$work/calls.log" || fail "shell deploy did not restart the shell"
grep -q 'hyprctl reload' "$work/calls.log" || fail "hypr deploy did not reload Hyprland"
# The restart went through the stand-ins, and only once.
grep -q "^setsid -f env .*systemd-run --user --scope .* -- $BUCHHWIN_STABLE_DIR/scripts/start-shell.sh\|^setsid -f env .*systemd-run --user --scope .*/buchhwin-shell/scripts/start-shell.sh" "$work/calls.log" \
  || fail "the shell was not started through the stand-in scope"
[[ $(grep -c '^quickshell --no-duplicate' "$work/calls.log") == 1 ]] || fail "the shell was started $(grep -c '^quickshell --no-duplicate' "$work/calls.log") times, wanted once"
grep -q '^busctl --user --auto-start=no list' "$work/calls.log" || fail "start-shell.sh did not ask the stand-in bus"
deployed=$(git -C "$BUCHHWIN_STABLE_DIR" rev-parse HEAD)
# Errors Hyprland still has after its second reload are shown, not a success.
printf 'error in hyprland.lua: line 3: bad\n' > "$work/config-errors"
echo "-- test" >> "$dev/hypr/hyprland.lua"
git -C "$dev" commit --quiet -am "fix: a hypr change with an error"
out=$(deploy --no-test 2>&1) || fail "a reload with errors failed the deploy ($out)"
grep -q 'which has errors:' <<<"$out" && grep -qx '  error in hyprland.lua: line 3: bad' <<<"$out" \
  || fail "the errors that remain are not shown ($out)"
grep -qx 'Reloaded the Hyprland configuration.' <<<"$out" && fail "and the reload is said to be clean ($out)"
rm -f "$work/config-errors"
deployed=$(git -C "$BUCHHWIN_STABLE_DIR" rev-parse HEAD)

# What the running shell never reads restarts nothing: the page's files, the
# zsh completion. A unit change reloads the user manager instead.
mkdir -p "$dev/.github" "$dev/shell-completion" "$dev/systemd"
echo "x" >> "$dev/.github/note.txt"; echo "# x" >> "$dev/shell-completion/_buchhwin"; echo "x" >> "$dev/LICENSE"
git -C "$dev" add -A && git -C "$dev" commit --quiet -m "chore: page and terminal files"
: > "$work/calls.log"
out=$(deploy --no-test)
grep -q 'quickshell kill' "$work/calls.log" && fail "a deploy of .github/, shell-completion/ and LICENSE restarted the shell"
grep -q 'No shell files changed' <<<"$out" || fail "and did not say so ($out)"
# Nor do the development tools under scripts/; a helper the shell starts does.
echo "# x" >> "$dev/scripts/smoke-session.sh"; echo "# x" >> "$dev/scripts/lib/checks.py"
git -C "$dev" commit --quiet -am "chore: development tools"
: > "$work/calls.log"
out=$(deploy --no-test)
grep -q 'quickshell kill' "$work/calls.log" && fail "a deploy of smoke-session.sh and checks.py restarted the shell"
grep -q 'No shell files changed' <<<"$out" || fail "and did not say so ($out)"
# Nor do the session's files: they run at login or per call.
echo "# x" >> "$dev/session/buchhwin-shell-session"; echo "# x" >> "$dev/session/bin/xdg-open"
git -C "$dev" commit --quiet -am "chore: session files"
: > "$work/calls.log"
out=$(deploy --no-test)
grep -q 'quickshell kill' "$work/calls.log" && fail "a deploy of session/ restarted the shell"
grep -q 'No shell files changed' <<<"$out" || fail "and did not say so ($out)"
echo "# x" >> "$dev/scripts/bluetooth-agent.py"
git -C "$dev" commit --quiet -am "fix: a helper"
: > "$work/calls.log"
deploy --no-test >/dev/null
grep -q 'quickshell kill --path' "$work/calls.log" || fail "a helper change did not restart the shell"
echo "# x" >> "$dev/systemd/buchhwin-shell-session.target"
git -C "$dev" commit --quiet -am "chore: a unit"
: > "$work/calls.log"
out=$(deploy --no-test)
grep -q '^systemctl --user daemon-reload' "$work/calls.log" || fail "a unit change did not reload the user manager"
grep -q 'quickshell kill' "$work/calls.log" && fail "a unit change restarted the shell"
grep -q 'Re-applied the session links' <<<"$out" || fail "a unit change did not re-apply the links ($out)"
[[ $(grep -c 'daemon-reload' "$work/calls.log") == 1 ]] || fail "the user manager was reloaded $(grep -c daemon-reload "$work/calls.log") times, wanted once (install.sh does it)"
# Scripts started anew for each use restart nothing; the next call runs the new file.
echo "# x" >> "$dev/scripts/screenshot.sh"; echo "# x" >> "$dev/scripts/launch-alacritty.sh"
echo "# x" >> "$dev/scripts/reload-shell.sh"; echo "# x" >> "$dev/scripts/lib/nested-guard.sh"; echo "// x" >> "$dev/lock.qml"
git -C "$dev" commit --quiet -am "fix: per-call scripts"
: > "$work/calls.log"
out=$(deploy --no-test)
grep -q 'quickshell kill' "$work/calls.log" && fail "a deploy of per-call scripts, the restart and the lock screen restarted the shell"
grep -q 'No shell files changed' <<<"$out" || fail "and did not say so ($out)"
grep -q 'Re-applied' <<<"$out" && fail "a script change re-applied the links ($out)"
# What install.sh links: a link gone from the session comes back with the deploy,
# and what only root can do is named.
rm -f "$HOME/.local/bin/buchhwin"
echo "# x" >> "$dev/scripts/lib/autostart-skip.sh"; echo "# x" >> "$dev/session/buchhwin-shell-session-wrapper"
echo "# x" >> "$dev/session/xdg-desktop-portal/buchhwin-shell-portals.conf"
git -C "$dev" commit --quiet -am "chore: autostart list and session entry"
out=$(deploy --no-test)
[[ $(readlink -f "$HOME/.local/bin/buchhwin") == "$BUCHHWIN_STABLE_DIR/scripts/buchhwin" ]] || fail "an autostart-skip change did not re-apply the links ($out)"
grep -qx 'The session entry changed: sudo install/system-install.sh' <<<"$out" || fail "a session entry change is not named ($out)"
grep -q '^The portal routing changed: ' <<<"$out" || fail "a portal routing change is not named ($out)"
# An install.sh that fails is said, with where to run it; the deploy goes on.
printf '#!/bin/sh\nexit 1\n' > "$dev/install/install.sh.new"
cp "$dev/install/install.sh" "$work/install.sh.kept"
mv "$dev/install/install.sh.new" "$dev/install/install.sh"; chmod +x "$dev/install/install.sh"
git -C "$dev" commit --quiet -am "test: an install.sh that fails"
out=$(deploy --no-test 2>&1) || fail "a failing install.sh failed the deploy ($out)"
grep -qx "install/install.sh --apply failed; run it from $BUCHHWIN_STABLE_DIR to see why." <<<"$out" || fail "a failing install.sh is not said ($out)"
cp "$work/install.sh.kept" "$dev/install/install.sh"
git -C "$dev" commit --quiet -am "test: install.sh back"
deploy --no-test >/dev/null 2>&1 || fail "the deploy with install.sh back failed"
# A session moved to another checkout on purpose stays there; the links are named.
ln -sfn "$dev" "$HOME/.local/share/buchhwin-shell"
echo "# x" >> "$dev/systemd/buchhwin-shell-session.target"
git -C "$dev" commit --quiet -am "chore: a unit while the session runs elsewhere"
out=$(deploy --no-test 2>&1)
grep -q "^The session does not run from $BUCHHWIN_STABLE_DIR; " <<<"$out" || fail "a session elsewhere is not said ($out)"
[[ $(readlink "$HOME/.local/share/buchhwin-shell") == "$dev" ]] || fail "the session link was moved back to stable"
ln -sfn "$BUCHHWIN_STABLE_DIR" "$HOME/.local/share/buchhwin-shell"
deployed=$(git -C "$BUCHHWIN_STABLE_DIR" rev-parse HEAD)

# Rollback returns to the previous deployment, a second rollback goes forward again.
deploy --rollback --no-reload >/dev/null
[[ $(git -C "$BUCHHWIN_STABLE_DIR" rev-parse HEAD) == $(git -C "$dev" rev-parse main~1) ]] || fail "rollback target"
deploy --rollback --no-reload >/dev/null
[[ $(git -C "$BUCHHWIN_STABLE_DIR" rev-parse HEAD) == "$deployed" ]] || fail "second rollback target"

# Refusals: uncommitted changes in the development checkout, local changes in
# stable, a non-fast-forward target, running from the stable worktree.
echo "dirty" >> "$dev/README.md"
git -C "$dev" commit --quiet --allow-empty -m "chore: empty"
out=$(deploy --no-test --no-reload 2>&1) && fail "dirty development checkout must be refused"
grep -q "has uncommitted changes" <<<"$out" || fail "a dirty development checkout is refused for that ($out)"
git -C "$dev" checkout --quiet -- README.md
echo "local" >> "$BUCHHWIN_STABLE_DIR/README.md"
out=$(deploy --no-test --no-reload 2>&1) && fail "dirty stable worktree must be refused"
grep -q "stable worktree has local changes" <<<"$out" || fail "a dirty stable worktree is refused for that ($out)"
git -C "$BUCHHWIN_STABLE_DIR" checkout --quiet -- README.md
git -C "$dev" checkout --quiet -b diverged "$(git -C "$dev" rev-parse main~3)"
echo "other" >> "$dev/README.md"
git -C "$dev" commit --quiet -am "diverged"
out=$(deploy --no-test --no-reload --ref diverged 2>&1) && fail "non-fast-forward deploy must be refused"
grep -q "(no fast-forward)" <<<"$out" || fail "a non-fast-forward deploy is refused for that ($out)"
git -C "$dev" checkout --quiet main
# Uncommitted changes refuse a tested deploy of another branch name too: the
# suite would test them, stable would not get them.
git -C "$dev" checkout --quiet -b same-commit
echo "dirty" >> "$dev/README.md"
: > "$work/suite.log"
out=$(STUB_TEST_STATUS=0 deploy --ref same-commit 2>&1) && fail "a tested --ref deploy with uncommitted changes must be refused"
grep -q 'uncommitted changes' <<<"$out" || fail "and say why ($out)"
[[ ! -s $work/suite.log ]] || fail "the suite ran over uncommitted changes"
git -C "$dev" checkout --quiet -- README.md
git -C "$dev" checkout --quiet main && git -C "$dev" branch --quiet -D same-commit
out=$("$BUCHHWIN_STABLE_DIR/scripts/deploy.sh" --status 2>&1) && fail "deploy from the stable worktree must be refused"
grep -q "not from the stable worktree" <<<"$out" || fail "a deploy from the stable worktree is refused for that ($out)"
# An untracked file the commit does not carry: the suite would test it, stable
# would not get it. Ignored files do not count.
git -C "$dev" commit --quiet --allow-empty -m "chore: before an untracked file"
echo "Item {}" > "$dev/shell/NotAdded.qml"
echo "x" > "$dev/scratch.log"
out=$(deploy --no-test --no-reload 2>&1) && fail "an untracked file must be refused"
grep -q 'shell/NotAdded.qml' <<<"$out" || fail "and named ($out)"
grep -q 'scratch.log' <<<"$out" && fail "an ignored file is not named ($out)"
rm -f "$dev/shell/NotAdded.qml"
deploy --no-test --no-reload >/dev/null || fail "an ignored file alone does not refuse the deploy"
rm -f "$dev/scratch.log"

# The suite before the deploy: it runs with --session in a fresh sandbox
# (BUCHHWIN_NESTED_FRESH, BUCHHWIN_NESTED_DIR); a failure keeps stable where it
# is, and a second Hyprland instance or a commit other than the checked-out one
# is refused before the suite starts.
echo "docs" >> "$dev/README.md"
git -C "$dev" commit --quiet -am "docs: a change the suite passes"
: > "$work/suite.log"
out=$(STUB_TEST_STATUS=0 deploy 2>&1) || fail "a deploy whose suite passes failed ($out)"
[[ $(git -C "$BUCHHWIN_STABLE_DIR" rev-parse HEAD) == $(git -C "$dev" rev-parse main) ]] || fail "a passing suite did not move stable"
grep -qxF -- "--session FRESH=1 DIR=$XDG_RUNTIME_DIR/buchhwin-nested-deploy" "$work/suite.log" \
  || fail "the suite did not run with --session from the deploy's fresh sandbox ($(cat "$work/suite.log"))"
deployed=$(git -C "$BUCHHWIN_STABLE_DIR" rev-parse HEAD)
echo "docs" >> "$dev/README.md"
git -C "$dev" commit --quiet -am "docs: a change the suite fails"
: > "$work/suite.log"
out=$(STUB_TEST_STATUS=1 deploy 2>&1) && fail "a deploy whose suite fails must fail"
[[ $(git -C "$BUCHHWIN_STABLE_DIR" rev-parse HEAD) == "$deployed" ]] || fail "a failing suite moved stable"
grep -q 'tests failed; stable stays' <<<"$out" || fail "a failing suite is not said ($out)"
[[ -s $work/suite.log ]] || fail "the failing suite was not run"
touch "$work/two-instances"
: > "$work/suite.log"
out=$(STUB_TEST_STATUS=0 deploy 2>&1) && fail "a second Hyprland instance must refuse a tested deploy"
rm -f "$work/two-instances"
grep -q 'another nested session is running (2 Hyprland instances)' <<<"$out" || fail "the second instance is not said ($out)"
[[ ! -s $work/suite.log ]] || fail "the suite ran beside a second instance"
[[ $(git -C "$BUCHHWIN_STABLE_DIR" rev-parse HEAD) == "$deployed" ]] || fail "a refused deploy moved stable"
git -C "$dev" commit --quiet --allow-empty -m "chore: one past the target"
out=$(STUB_TEST_STATUS=0 deploy --ref main~1 2>&1) && fail "a tested deploy of a commit that is not checked out must refuse"
grep -q 'tests run on the checked-out commit' <<<"$out" || fail "and say why ($out)"
[[ $(git -C "$BUCHHWIN_STABLE_DIR" rev-parse HEAD) == "$deployed" ]] || fail "the refused --ref deploy moved stable"
STUB_TEST_STATUS=0 deploy >/dev/null 2>&1 || fail "the passing deploy after the refusals failed"

# No Hyprland session here (a deploy run from Plasma, or with the signature
# of a Hyprland that has gone): stable moves, the shell is neither stopped
# nor started, and the output says when it will be.
echo "// test" >> "$dev/shell.qml"
git -C "$dev" commit --quiet -am "fix: a shell change without a session"
: > "$work/calls.log"
out=$(env -u HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY=wayland-0 XDG_CURRENT_DESKTOP=KDE "$dev/scripts/deploy.sh" --no-test 2>&1) \
  || fail "a deploy without a session failed ($out)"
[[ $(git -C "$BUCHHWIN_STABLE_DIR" rev-parse HEAD) == $(git -C "$dev" rev-parse main) ]] || fail "the deploy without a session did not move stable"
grep -q 'No Hyprland session found' <<<"$out" || fail "the deploy without a session did not say so ($out)"
grep -q '^quickshell \|start-shell\|^busctl' "$work/calls.log" && fail "a deploy without a session touched the shell or the bus"
echo "// test" >> "$dev/shell.qml"
git -C "$dev" commit --quiet -am "fix: a shell change with a gone signature"
: > "$work/calls.log"
out=$(HYPRLAND_INSTANCE_SIGNATURE=gone-signature deploy --no-test 2>&1) || fail "a deploy with a gone signature failed ($out)"
grep -q 'No Hyprland session found' <<<"$out" || fail "a gone signature is no session ($out)"
grep -q '^quickshell ' "$work/calls.log" && fail "a deploy with a gone signature touched the shell"
: > "$work/calls.log"
out=$(env -u HYPRLAND_INSTANCE_SIGNATURE "$dev/scripts/deploy.sh" --init 2>&1) || fail "--init without a session failed ($out)"
grep -q 'No Hyprland session found' <<<"$out" || fail "--init without a session did not say so ($out)"
grep -q '^quickshell ' "$work/calls.log" && fail "--init without a session touched the shell"
# reload-shell.sh itself refuses there, before it stops anything.
: > "$work/calls.log"
env -u HYPRLAND_INSTANCE_SIGNATURE "$BUCHHWIN_STABLE_DIR/scripts/reload-shell.sh" >/dev/null 2>"$work/err.log" \
  && fail "reload-shell.sh without a session must refuse"
grep -q 'no Hyprland session here' "$work/err.log" || fail "and say why ($(cat "$work/err.log"))"
grep -q '^quickshell ' "$work/calls.log" && fail "reload-shell.sh without a session touched the shell"

# The deploy's nested sandbox starts empty (BUCHHWIN_NESTED_FRESH): the last
# run's settings.json and layout.json go, a seeded settings.json avoids a first
# start, and without the flag the sandbox is kept. Driven against the stand-in
# compositor - nothing nested starts.
nested() { env BUCHHWIN_NESTED_DIR="$work/nested" WAYLAND_DISPLAY=wayland-parent-stub "$@"; }
seeded='{ "configVersion": 1 }'
lines=$(nested BUCHHWIN_NESTED_FRESH=1 "$dev/scripts/nested-session.sh" start) || fail "the stand-in nested session did not start"
[[ $(cat "$work/nested/config/buchhwin-shell/settings.json" 2>/dev/null) == "$seeded" ]] || fail "a first fresh start is not seeded"
# It prints a nested shell's whole environment: the flag, the sandbox and its
# XDG dirs, the checkout. Not the compositor's own marker.
for line in HYPRLAND_INSTANCE_SIGNATURE=nested-stub WAYLAND_DISPLAY=wayland-nested-stub BUCHHWIN_NESTED=1 \
    "BUCHHWIN_NESTED_DIR=$work/nested" "XDG_CONFIG_HOME=$work/nested/config" "XDG_STATE_HOME=$work/nested/state" \
    "XDG_CACHE_HOME=$work/nested/cache" "BUCHHWIN_SHELL_PATH=$dev"; do
  grep -qxF -- "$line" <<<"$lines" || fail "nested-session.sh start does not print $line ($lines)"
done
grep -q '^BUCHHWIN_NESTED_MODE=' <<<"$lines" && fail "nested-session.sh prints the compositor's own marker"
# A deploy from a terminal with those exports, or with only the nested
# signature and display (or the signature alone), is refused before stable
# moves; --status still answers.
deployed=$(git -C "$BUCHHWIN_STABLE_DIR" rev-parse HEAD)
echo "docs" >> "$dev/README.md"
git -C "$dev" commit --quiet -am "docs: a deploy from a nested terminal"
exports=$(grep -v '^NESTED_' <<<"$lines")
for action in --no-test --rollback; do
  # shellcheck disable=SC2086 # one KEY=VALUE per word
  out=$(env $exports "$dev/scripts/deploy.sh" "$action" 2>&1) && fail "deploy $action with the nested exports must refuse"
  grep -q 'points at a nested session' <<<"$out" || fail "deploy $action with the nested exports does not say why ($out)"
done
out=$(nested HYPRLAND_INSTANCE_SIGNATURE=nested-stub WAYLAND_DISPLAY=wayland-nested-stub "$dev/scripts/deploy.sh" --no-test 2>&1) \
  && fail "deploy with the nested signature and display must refuse"
grep -q 'points at a nested session' <<<"$out" || fail "deploy with the nested signature and display does not say why ($out)"
out=$(nested HYPRLAND_INSTANCE_SIGNATURE=nested-stub "$dev/scripts/deploy.sh" --no-test 2>&1) \
  && fail "deploy with the nested signature alone must refuse"
grep -q 'points at a nested session' <<<"$out" || fail "deploy with the nested signature alone does not say why ($out)"
[[ $(git -C "$BUCHHWIN_STABLE_DIR" rev-parse HEAD) == "$deployed" ]] || fail "a deploy from a nested terminal moved stable"
# shellcheck disable=SC2086
env $exports "$dev/scripts/deploy.sh" --status >/dev/null 2>&1 || fail "deploy --status with the nested exports failed"
# A sandbox process leaves its Quickshell instance directory in the runtime
# directory; the stop removes it and its link once the process is gone (the
# stand-in compositor plays that process).
stand_in=$(cat "$work/nested/hyprland.pid")
mkdir -p "$XDG_RUNTIME_DIR/quickshell/by-id/standin1nt" "$XDG_RUNTIME_DIR/quickshell/by-pid"
: > "$XDG_RUNTIME_DIR/quickshell/by-id/standin1nt/instance.lock"
ln -s "$XDG_RUNTIME_DIR/quickshell/by-id/standin1nt" "$XDG_RUNTIME_DIR/quickshell/by-pid/$stand_in"
nested "$dev/scripts/nested-session.sh" stop
[[ ! -e $XDG_RUNTIME_DIR/quickshell/by-id/standin1nt && ! -L $XDG_RUNTIME_DIR/quickshell/by-pid/$stand_in ]] \
  || fail "the stop left the sandbox's instance directory in the runtime directory"
echo '{ "stale": true }' > "$work/nested/config/buchhwin-shell/settings.json"
echo '{ "stale": true }' > "$work/nested/config/buchhwin-shell/layout.json"
mkdir -p "$work/nested/state/buchhwin-shell" && echo stale > "$work/nested/state/buchhwin-shell/launcher.json"
nested "$dev/scripts/nested-session.sh" start >/dev/null || fail "the stand-in nested session did not start again"
grep -q stale "$work/nested/config/buchhwin-shell/settings.json" || fail "without BUCHHWIN_NESTED_FRESH the sandbox is not kept"
nested BUCHHWIN_NESTED_FRESH=1 "$dev/scripts/nested-session.sh" start >/dev/null || fail "the stand-in nested session did not restart fresh"
[[ $(cat "$work/nested/config/buchhwin-shell/settings.json" 2>/dev/null) == "$seeded" ]] || fail "a fresh start keeps the last settings.json"
[[ ! -e $work/nested/config/buchhwin-shell/layout.json && ! -e $work/nested/state/buchhwin-shell/launcher.json ]] \
  || fail "a fresh start keeps the last layout or state"
nested "$dev/scripts/nested-session.sh" stop

# reload-shell.sh from the development checkout acts on the stable copy.
: > "$work/calls.log"
"$dev/scripts/reload-shell.sh" >/dev/null 2>&1 || true
grep -q "quickshell kill --path $HOME/.local/share/buchhwin-shell" "$work/calls.log" \
  || fail "reload from the development checkout did not target the session copy"

printf 'deploy test ok\n'
