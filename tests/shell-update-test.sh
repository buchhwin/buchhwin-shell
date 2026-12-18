#!/usr/bin/env bash
# scripts/shell-update.sh against a bare "remote" and a following clone, in a
# fake HOME with everything that reaches the session stubbed: a check names
# the remote's commits, an apply fast-forwards, re-links and restarts the
# shell, and local changes or commits are refused (nothing is merged over). A
# checkout without a remote, a non-checkout and a nested session are refused.
set -uo pipefail
project_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)
work=$(mktemp -d)
cleanup() { rm -rf -- "$work" 2>/dev/null || { sleep 1; rm -rf -- "$work"; }; }
trap cleanup EXIT
fail=0
check() { if eval "$1"; then :; else printf 'FAIL shell-update: %s\n' "$2"; fail=1; fi; }

mkdir -p "$work/home"
# Every tool that would reach the host's session records its call instead
# (the clone's real start-shell.sh would use the real user manager, kded6 and
# helpers). systemd-run and setsid run in place; `quickshell list` names an
# instance from a start until a `kill`; systemctl knows no unit as running;
# pgrep finds nothing.
mkdir -p "$work/bin"
for tool in hyprctl busctl pkill notify-send; do
  printf '#!/bin/sh\necho "%s $*" >> "%s/calls.log"\n' "$tool" "$work" > "$work/bin/$tool"
done
cat > "$work/bin/systemctl" <<EOF
#!/bin/sh
echo "systemctl \$*" >> "$work/calls.log"
case "\$*" in
  *is-active*buchhwin-shell-update*) [ -n "\$UPDATING" ] && exit 0; exit 3 ;;
  *is-active*) exit 3 ;;
esac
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
export PATH="$work/bin:$PATH" HOME="$work/home" XDG_CONFIG_HOME="$work/home/.config" XDG_STATE_HOME="$work/home/.local/state"
# A Hyprland session of the test's own, socket and all, in a runtime directory
# of the sandbox: the shell is only restarted inside one.
export HYPRLAND_INSTANCE_SIGNATURE=shell-update-test XDG_RUNTIME_DIR="$work/run"
mkdir -p "$XDG_RUNTIME_DIR/hypr/shell-update-test"
chmod 700 "$XDG_RUNTIME_DIR/hypr/shell-update-test"
python3 -c "import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1])" "$XDG_RUNTIME_DIR/hypr/shell-update-test/.socket.sock"
unset BUCHHWIN_NESTED BUCHHWIN_NESTED_DIR WAYLAND_DISPLAY BUCHHWIN_START_WITHOUT_HYPRLAND
unset BUCHHWIN_SHELL_PATH
unset MALLOC_ARENA_MAX MALLOC_CONF mesa_glthread GALLIUM_THREAD QT_WAYLAND_DISABLE_WINDOWDECORATION \
  QSG_DISTANCEFIELD_ANTIALIASING QS_ICON_THEME BUCHHWIN_APP_ENV_UNSET BUCHHWIN_APP_QPA_THEME
for tool in systemctl hyprctl quickshell notify-send systemd-run setsid busctl pgrep pkill; do
  if [[ $(command -v "$tool") != "$work/bin/$tool" ]]; then
    printf 'shell-update test: the %s stub is not first in PATH, refusing to run\n' "$tool" >&2
    exit 1
  fi
done
gitc() { git -c user.email=test@example.invalid -c user.name=test "$@"; }

# the remote, and a clone the session runs from
gitc clone --quiet --bare --no-hardlinks "$project_dir" "$work/remote.git"
# The remote's main is the commit under test whichever branch is checked out;
# otherwise the clone starts behind its remote and every push is rejected.
gitc -C "$work/remote.git" update-ref refs/heads/main "$(git -C "$project_dir" rev-parse HEAD)"
gitc -C "$work/remote.git" symbolic-ref HEAD refs/heads/main
gitc clone --quiet "$work/remote.git" "$work/home/.local/share/buchhwin-shell-src"
src="$work/home/.local/share/buchhwin-shell-src"
gitc -C "$src" checkout --quiet -B main origin/HEAD 2>/dev/null || gitc -C "$src" checkout --quiet -B main
gitc -C "$src" branch --quiet --set-upstream-to=origin/main main 2>/dev/null \
  || { gitc -C "$src" push --quiet origin main:main && gitc -C "$src" branch --quiet --set-upstream-to=origin/main main; }
# the scripts under test are the working-tree ones
mkdir -p "$src/scripts/lib"
cp "$project_dir/scripts/shell-update.sh" "$project_dir/scripts/reload-shell.sh" "$project_dir/scripts/stop-shell.sh" \
  "$project_dir/scripts/start-shell.sh" "$src/scripts/"
cp "$project_dir/scripts/lib/reload.sh" "$project_dir/scripts/lib/nested-guard.sh" "$project_dir/scripts/lib/app-env.sh" "$src/scripts/lib/"
gitc -C "$src" add -A && gitc -C "$src" commit --quiet -m "test: current scripts" && gitc -C "$src" push --quiet origin main
mkdir -p "$HOME/.local/share" && ln -s "$src" "$HOME/.local/share/buchhwin-shell"
update() { "$src/scripts/shell-update.sh" "$@"; }
sec() { awk -v s="@$1 " 'index($0, s) == 1 {p=1; next} /^@/ {p=0} p' ; }

# up to date
report=$(update check)
check '[[ $(sed -n "/^@repo/{n;p;q}" <<<"$report") == ok ]]' 'a clone that follows a remote reports ok'
check '[[ $(sec behind <<<"$report") == 0 ]]' 'and is not behind'
check 'grep -q "^@fetch 0" <<<"$report"' 'the fetch succeeded'

# the fetch can never wait at a prompt: the shell runs the check on a timer
# with nobody at a terminal. ssh is a stub here that records what git hands it
# and refuses, standing in for a remote that would ask for a passphrase.
printf '#!/bin/sh\necho "ssh $* askpass=$SSH_ASKPASS require=$SSH_ASKPASS_REQUIRE" >> "%s/calls.log"\nexit 255\n' "$work" > "$work/bin/ssh"
printf '#!/bin/sh\necho "own-ssh $*" >> "%s/calls.log"\nexit 255\n' "$work" > "$work/bin/own-ssh"
chmod +x "$work/bin/ssh" "$work/bin/own-ssh"
gitc -C "$src" remote set-url origin ssh://example.invalid/shell.git
: > "$work/calls.log"
report=$(GIT_ASKPASS=/bin/false update check)
check 'grep -q "^@fetch [1-9]" <<<"$report"' 'an ssh remote that refuses is a failed fetch, not a hang'
check 'grep -q "^ssh .*-oBatchMode=yes" "$work/calls.log"' 'and ssh was told never to ask'
check 'grep -q "^ssh .*askpass= require=never$" "$work/calls.log"' 'nor to open an askpass dialog'
gitc -C "$src" config core.sshCommand own-ssh
: > "$work/calls.log"
report=$(update check)
check 'grep -q "^own-ssh .*-oBatchMode=yes" "$work/calls.log" && ! grep -q "^ssh " "$work/calls.log"' \
  "the checkout's core.sshCommand is kept, made non-interactive ($(head -c 200 "$work/calls.log"))"
gitc -C "$src" config --unset core.sshCommand
gitc -C "$src" remote set-url origin "$work/remote.git"
rm -f "$work/bin/ssh" "$work/bin/own-ssh"

# the remote moves on: a docs commit and a shell commit
other="$work/other"
gitc clone --quiet "$work/remote.git" "$other"
echo "docs" >> "$other/README.md"; gitc -C "$other" commit --quiet -am "docs: a line"
echo "// test" >> "$other/shell.qml"; gitc -C "$other" commit --quiet -am "feat: a shell change"
gitc -C "$other" push --quiet origin HEAD:main
report=$(update check)
check '[[ $(sec behind <<<"$report") == 2 ]]' "two commits behind (got $(sec behind <<<"$report"))"
check '[[ $(sec ahead <<<"$report") == 0 ]]' 'none ahead'
check '! grep -q "^@log" <<<"$report"' 'no commit list (the page counts, the About page lists)'
report=$(UPDATING=1 update check)
check '[[ $(sec fetch <<<"$report") == skipped && $(sec behind <<<"$report") == 2 ]]' 'a check during an apply skips the fetch'
report=$(update check --offline)
check 'grep -q "^@fetch 0" <<<"$report" && [[ $(sec fetch <<<"$report") == skipped ]]' 'offline skips the fetch'
check '[[ $(sec behind <<<"$report") == 2 ]]' 'and still counts against what was fetched'

# apply: fast-forward, relink, restart the shell
: > "$work/calls.log"
out=$(update apply 2>&1)
check '[[ $(git -C "$src" rev-parse HEAD) == $(git -C "$other" rev-parse HEAD) ]]' "apply fast-forwarded ($out)"
check 'grep -q "Updated " <<<"$out"' 'and said so'
check 'grep -q "quickshell kill" "$work/calls.log"' 'a shell change restarted the shell'
check 'grep -q "^setsid -f env .*systemd-run --user --scope " "$work/calls.log" && [[ $(grep -c "^quickshell --no-duplicate" "$work/calls.log") == 1 ]]' \
  'once, through the stand-in scope'
check '! grep -q "hyprctl reload" "$work/calls.log"' 'and did not reload Hyprland for it'
check 'grep -qE "^notify-send .*buchhwin-shell updated [0-9a-f]{7,} → [0-9a-f]{7,} \(2 commits\)$" "$work/calls.log"' \
  "the user was told the range ($(grep "^notify-send" "$work/calls.log"))"
check '! grep -q "update failed" "$work/calls.log"' 'and not that it failed'
check '[[ ! -e $HOME/.local/bin/buchhwin ]]' 'an update that links nothing new does not run install.sh'
check '[[ $(update apply 2>&1) == "Already up to date." ]]' 'a second apply has nothing to do'

# what the update cannot bring by itself is said: a package the new version
# lists and this system lacks (pacman -T is a stand-in that has one of the
# two new names), and system files that only their installers put in place
cat > "$work/bin/pacman" <<EOF
#!/bin/sh
echo "pacman \$*" >> "$work/calls.log"
[ "\$1" = "-T" ] || exit 1
shift
status=0
for name in "\$@"; do
  case "\$name" in testpkg-installed) ;; *) echo "\$name"; status=127 ;; esac
done
exit \$status
EOF
chmod +x "$work/bin/pacman"
sed -i 's/^packages=($/packages=(\n  testpkg-new testpkg-installed/' "$other/install/packages/arch.sh"
# an extra too: bootstrap.sh installs those unless --minimal
sed -i 's/^extras=($/extras=(\n  testpkg-extra/' "$other/install/packages/arch.sh"
echo "# test" >> "$other/session/buchhwin-shell-session-wrapper"
echo "# test" >> "$other/session/pam/buchhwin-lock.arch"
echo "# test" >> "$other/systemd/citrix-stop.conf"
echo "# test" >> "$other/session/xdg-desktop-portal/buchhwin-shell-portals.conf"
gitc -C "$other" commit --quiet -am "feat: a package and system files"
gitc -C "$other" push --quiet origin HEAD:main
: > "$work/calls.log"
out=$(BUCHHWIN_DISTRO=arch update apply 2>&1)
check '[[ $(git -C "$src" rev-parse HEAD) == $(git -C "$other" rev-parse HEAD) ]]' "the update itself goes through ($out)"
check 'grep -q "^pacman -T testpkg-new testpkg-installed testpkg-extra$" "$work/calls.log"' "only the names the update added are asked about, an extra among them ($(grep ^pacman "$work/calls.log"))"
check 'grep -qx "2 new packages (testpkg-new, testpkg-extra): install/bootstrap.sh --apply" "$work/calls.log"' \
  "the notification names the missing ones and the command ($(grep -A3 "^notify-send" "$work/calls.log" | tr '\n' '|'))"
check 'grep -qx "The session entry changed: sudo install/system-install.sh" "$work/calls.log"' "and the changed session entry"
check 'grep -q "^The lock screen.s PAM files changed" "$work/calls.log"' "and the changed PAM files (Arch's own)"
check 'grep -qx "2 new packages (testpkg-new, testpkg-extra): install/bootstrap.sh --apply" <<<"$out"' "and the run says it too"
check 'grep -qx "The portal routing changed: .*" "$work/calls.log"' "and the changed portal routing"
check '[[ $(readlink -f "$HOME/.local/bin/buchhwin") == "$src/scripts/buchhwin" ]] && grep -q "^Re-applied the session links" <<<"$out"' \
  "a changed unit re-runs install.sh (the links exist)"
check '[[ $(grep -c "daemon-reload" "$work/calls.log") == 1 ]]' "and the user manager is reloaded once ($(grep -c daemon-reload "$work/calls.log"))"
# another distribution's PAM file is not this system's
echo "# test" >> "$other/session/pam/buchhwin-lock-password"
gitc -C "$other" commit --quiet -am "feat: Fedora's PAM file"
gitc -C "$other" push --quiet origin HEAD:main
: > "$work/calls.log"
out=$(BUCHHWIN_DISTRO=arch update apply 2>&1)
check '! grep -q "PAM files changed" "$work/calls.log"' "on Arch, Fedora's PAM file is not named ($(grep -A2 "^notify-send" "$work/calls.log" | tr '\n' '|'))"
# an update that changes none of it says nothing more
echo "// more" >> "$other/shell.qml"; gitc -C "$other" commit --quiet -am "feat: only the shell"
gitc -C "$other" push --quiet origin HEAD:main
: > "$work/calls.log"
out=$(BUCHHWIN_DISTRO=arch update apply 2>&1)
check '! grep -q "^pacman\|new package\|changed:" "$work/calls.log"' "a shell-only update names nothing else ($(grep -A2 "^notify-send" "$work/calls.log" | tr '\n' '|'))"
rm -f "$work/bin/pacman"

# an apply with no Hyprland session (a timer firing while in Plasma, with a
# stale signature): updated, the shell neither stopped nor started, and said
echo "// later" >> "$other/shell.qml"; gitc -C "$other" commit --quiet -am "feat: a later shell change"
gitc -C "$other" push --quiet origin HEAD:main
: > "$work/calls.log"
out=$(HYPRLAND_INSTANCE_SIGNATURE=gone-signature WAYLAND_DISPLAY=wayland-0 update apply 2>&1)
check '[[ $(git -C "$src" rev-parse HEAD) == $(git -C "$other" rev-parse HEAD) ]]' "an apply without a session still updates ($out)"
check 'grep -q "No Hyprland session found" <<<"$out"' "and says the shell starts from it at the next login ($out)"
check '! grep -q "^quickshell \|^busctl" "$work/calls.log"' 'and touches neither the shell nor the bus'

# local changes and local commits are refused - and said so in a
# notification: apply runs detached (systemd-run without --wait), so its
# status reaches nobody
echo "mine" >> "$src/README.md"
: > "$work/calls.log"
check '! update apply >/dev/null 2>&1' 'local changes refuse the update'
check 'grep -q "^notify-send .*buchhwin-shell update failed.*exit 1" "$work/calls.log"' 'and a refusal is a notification'
gitc -C "$src" checkout --quiet -- README.md
gitc -C "$src" commit --quiet --allow-empty -m "local: mine"
echo "more" >> "$other/README.md"; gitc -C "$other" commit --quiet -am "docs: more"; gitc -C "$other" push --quiet origin HEAD:main
report=$(update check)
check '[[ $(sec ahead <<<"$report") == 1 && $(sec behind <<<"$report") == 1 ]]' 'diverged: one ahead, one behind'
check '! update apply >/dev/null 2>&1' 'a local commit refuses the update'
check '[[ $(git -C "$src" log -1 --format=%s) == "local: mine" ]]' 'and nothing was merged over it'

# a nested session never applies: refused for that, before anything else (the
# clone here would be refused for its local commit too, so the reason is read)
# shellcheck disable=SC2034 # read in check's eval
head_before=$(git -C "$src" rev-parse HEAD)
: > "$work/calls.log"
nested_status=0
# shellcheck disable=SC2034 # read in check's eval
out=$(BUCHHWIN_NESTED=1 update apply 2>&1) || nested_status=$?
check '[[ $nested_status -ne 0 ]] && grep -q "from a nested test session" <<<"$out"' "a nested session is refused ($out)"
check '[[ $(git -C "$src" rev-parse HEAD) == "$head_before" ]] && ! grep -q "^notify-send" "$work/calls.log"' 'and nothing is moved or notified'

# no remote, and no checkout
gitc -C "$src" branch --quiet --unset-upstream
report=$(update check)
check '[[ $(sed -n "/^@repo/{n;p;q}" <<<"$report") == local ]]' 'a checkout without a remote says local'
out=$(update apply 2>&1) && out="exit 0: $out"
check 'grep -q "follows no remote" <<<"$out"' "and cannot be updated ($out)"
rm "$HOME/.local/share/buchhwin-shell"; mkdir "$HOME/.local/share/buchhwin-shell"
report=$(update check)
check '[[ $(sed -n "/^@repo/{n;p;q}" <<<"$report") == none ]]' 'a directory that is no checkout says none'

(( fail )) && exit 1
echo "TESTS PASSED shell-update"
