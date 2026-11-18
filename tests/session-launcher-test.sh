#!/usr/bin/env bash
set -euo pipefail

# Session launcher, /usr/local/bin wrapper, system installer (--root), autostart
# skip list and session-init.sh order, all against stub commands in a sandbox.
# systemctl, start-hyprland, hyprctl, dbus-update-activation-environment and
# setsid are stubs that only record their arguments; the test refuses to run if
# PATH would reach the real systemctl.
project_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/buchhwin-sessiontest.XXXXXX")
trap 'rm -rf -- "$sandbox"' EXIT
failures=0

check() {
  if eval "$1"; then :; else printf 'FAIL session-launcher: %s\n' "$2"; failures=$((failures + 1)); fi
}

bin="$sandbox/bin"
calls="$sandbox/calls.log"
mkdir -p "$bin"
stub() {
  printf '#!/bin/sh\nprintf "%%s %%s\\n" "%s" "$*" >> "%s"\n%s\n' "$1" "$calls" "${2:-exit 0}" > "$bin/$1"
  chmod +x "$bin/$1"
}
stub systemctl
stub hyprctl
stub dbus-update-activation-environment
stub setsid
# The installed Hyprland's version decides the conf fallback (hypr_reads_conf):
# the machine's own must not.
stub Hyprland 'printf "Hyprland %s built from branch test\\n" "${STUB_HYPR_VERSION:-0.56.2}"'
# start-hyprland fails for configs named in $STUB_FAIL_CONFIG.
stub start-hyprland 'case "$*" in *"${STUB_FAIL_CONFIG:-none}"*) exit 3 ;; esac; exit 0'
export PATH="$bin:$PATH"
if [[ $(command -v systemctl) != "$bin/systemctl" || $(command -v start-hyprland) != "$bin/start-hyprland" ]]; then
  printf 'session-launcher test: stubs are not first in PATH, refusing to run\n' >&2
  exit 1
fi

# A fake installed project: the real scripts with stub config files.
home="$sandbox/home"
project="$home/.local/share/buchhwin-shell"
mkdir -p "$project/hypr" "$project/scripts/lib" "$project/session" "$home/.config/buchhwin-shell"
cp "$project_dir/session/buchhwin-shell-session" "$project/session/"
cp "$project_dir/scripts/session-init.sh" "$project/scripts/"
cp "$project_dir/scripts/wallet-unlock.sh" "$project/scripts/"
cp "$project_dir/scripts/lib/autostart-skip.sh" "$project/scripts/lib/"
cp "$project_dir/scripts/lib/hypr.sh" "$project/scripts/lib/"
printf '#!/bin/sh\nexit 0\n' > "$project/scripts/start-shell.sh"
chmod +x "$project/scripts/start-shell.sh"
touch "$project/hypr/hyprland.conf" "$project/hypr/hyprland.lua"

# The sandbox has to be the whole environment, not most of it. A stray
# XDG_STATE_HOME from whoever ran the suite sent the startup timeline somewhere
# else and failed the check that reads it back - a test that depends on its
# caller's environment is a test that can lie about the thing under test.
# The runtime directory too: the logout's unmask reads the masks there.
runtime="$sandbox/run"
mkdir -p "$runtime"
launch() {
  : > "$calls"
  env -u BUCHHWIN_SHELL_PATH -u BUCHHWIN_HYPR_CONFIG -u XDG_CONFIG_HOME -u BUCHHWIN_NESTED \
    HOME="$home" XDG_STATE_HOME="$home/.local/state" XDG_CACHE_HOME="$home/.cache" XDG_RUNTIME_DIR="$runtime" \
    "$@" bash "$project/session/buchhwin-shell-session" 2>"$sandbox/stderr.log"
}
configs() { sed -n 's/^start-hyprland -- --config //p' "$calls" | xargs -rn1 basename | paste -sd' '; }

# Configuration format choice.
launch; check '[[ $(configs) == hyprland.lua ]]' "Lua is the default when hyprland.lua exists"
launch BUCHHWIN_HYPR_CONFIG=conf; check '[[ $(configs) == hyprland.conf ]]' "BUCHHWIN_HYPR_CONFIG=conf"
printf 'conf\n' > "$home/.config/buchhwin-shell/hypr-config"
launch; check '[[ $(configs) == hyprland.conf ]]' "hypr-config file selects conf"
launch BUCHHWIN_HYPR_CONFIG=lua; check '[[ $(configs) == hyprland.lua ]]' "environment wins over the file"
printf 'nonsense' > "$home/.config/buchhwin-shell/hypr-config"
launch; check '[[ $(configs) == hyprland.lua ]] && grep -q "ignoring unknown" "$sandbox/stderr.log"' "unknown file value falls back to the default"
rm "$home/.config/buchhwin-shell/hypr-config"
mv "$project/hypr/hyprland.lua" "$sandbox/hyprland.lua"
launch; check '[[ $(configs) == hyprland.conf ]]' "conf without hyprland.lua"
launch BUCHHWIN_HYPR_CONFIG=lua; check '[[ $(configs) == hyprland.conf ]]' "requested Lua without the file uses conf"
mv "$sandbox/hyprland.lua" "$project/hypr/hyprland.lua"

# Hyprland built into the home directory (openSUSE Leap) comes first on PATH;
# without it the packaged one is used and PATH is left alone.
prefix="$home/.local/opt/buchhwin-hyprland"
mkdir -p "$prefix/bin"
printf '#!/bin/sh\nprintf "%%s %%s\\n" "built-start-hyprland" "$*" >> "%s"\n' "$calls" > "$prefix/bin/start-hyprland"
chmod +x "$prefix/bin/start-hyprland"
launch; check 'grep -q "^built-start-hyprland -- --config .*hyprland.lua" "$calls" && ! grep -q "^start-hyprland " "$calls"' \
  "the home-built Hyprland is used when it is there"
rm -rf "$home/.local/opt"
launch; check 'grep -q "^start-hyprland " "$calls"' "the packaged Hyprland otherwise"

# Safety net: a fast Lua failure retries once with conf.
status=0; launch STUB_FAIL_CONFIG=hyprland.lua || status=$?
check '[[ $(configs) == "hyprland.lua hyprland.conf" && $status -eq 0 ]]' "failing Lua start retries with conf"
status=0; launch STUB_FAIL_CONFIG=hyprland STUB=1 || status=$?
check '[[ $(configs) == "hyprland.lua hyprland.conf" && $status -eq 3 ]]' "one retry only, its status is returned"
status=0; launch STUB_FAIL_CONFIG=hyprland.lua BUCHHWIN_LUA_FALLBACK_SECONDS=0 || status=$?
check '[[ $(configs) == hyprland.lua && $status -eq 3 ]]' "no retry after the fallback window"
status=0; launch STUB_FAIL_CONFIG=hyprland.conf BUCHHWIN_HYPR_CONFIG=conf || status=$?
check '[[ $(configs) == hyprland.conf && $status -eq 3 ]]' "conf failures are not retried"
# Hyprland 0.57+ reads no hyprland.conf: no retry into a session of config
# errors, the failure goes back to the greeter (round 22).
for version in 0.57.2 1.0.0; do
  status=0; launch STUB_FAIL_CONFIG=hyprland.lua STUB_HYPR_VERSION=$version || status=$?
  check '[[ $(configs) == hyprland.lua && $status -eq 3 ]] && grep -q "reads no hyprland.conf" "$sandbox/stderr.log"' \
    "Hyprland $version: no conf retry"
done
status=0; launch STUB_FAIL_CONFIG=hyprland.lua STUB_HYPR_VERSION=unknown || status=$?
check '[[ $(configs) == "hyprland.lua hyprland.conf" && $status -eq 0 ]]' "an unreadable version retries, as before"
launch; check '! grep -q "^Hyprland " "$calls"' "a good start never asks for the version"

# After the session: the autostart units session-init.sh masked are
# unmasked - only those, by the links `mask --runtime` left, since an unmask
# makes the user manager reload too - and the session target stopped.
mkdir -p "$runtime/systemd/user"
ln -sf /dev/null "$runtime/systemd/user/app-print\x2dapplet@autostart.service"
ln -sf /dev/null "$runtime/systemd/user/app-sealertauto@autostart.service"
launch
check 'grep -q "^systemctl --user unmask --runtime app-sealertauto@autostart.service app-print\\\\x2dapplet@autostart.service$" "$calls"' \
  "the masked autostart units are unmasked at logout ($(grep unmask "$calls"))"
check '[[ $(tail -n1 "$calls") == "systemctl --user stop buchhwin-shell-session.target" ]]' "session target stopped last"
rm -f "$runtime/systemd/user/"*
launch
check '! grep -q "unmask" "$calls"' "nothing masked, nothing unmasked (no reload at logout)"

# Autostart skip list.
source "$project_dir/scripts/lib/autostart-skip.sh"
check '[[ $(autostart_skip_units | paste -sd" ") == "app-geoclue\\x2ddemo\\x2dagent@autostart.service app-sealertauto@autostart.service app-org.freedesktop.problems.applet@autostart.service app-print\\x2dapplet@autostart.service" ]]' "generated unit names"

# session-init.sh: environment and portal before the shell, masks before autostart.
# The runtime directory is the sandbox's too: the real one has a kwallet socket
# on a machine that ran a KDE login, and the real bus has a secret service.
# And the autostart entries are the sandbox's: the machine running this has
# some of the skipped ones in /etc/xdg/autostart, or none.
stub busctl 'exit 0'
xdg_dirs="$sandbox/xdg"
mkdir -p "$xdg_dirs/autostart"
for entry in geoclue-demo-agent sealertauto org.freedesktop.problems.applet print-applet; do
  printf '[Desktop Entry]\nType=Application\nExec=true\n' > "$xdg_dirs/autostart/$entry.desktop"
done
init() {
  : > "$calls"
  env -u BUCHHWIN_NESTED HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_CONFIG_DIRS="$xdg_dirs" \
    XDG_STATE_HOME="$home/.local/state" XDG_CACHE_HOME="$home/.cache" XDG_RUNTIME_DIR="$runtime" "$@" \
    bash "$project/scripts/session-init.sh" "$project" 2>"$sandbox/stderr.log"
}
line_of() { grep -nF -- "$1" "$calls" | head -n1 | cut -d: -f1; }
init
import=$(line_of "systemctl --user import-environment")
portal=$(line_of "systemctl --user restart xdg-desktop-portal.service")
shell=$(line_of "setsid -f $project/scripts/start-shell.sh $project")
mask=$(line_of "systemctl --user mask --runtime app-geoclue")
autostart=$(line_of "systemctl --user start buchhwin-shell-autostart.target")
check '[[ -n $import && -n $portal && -n $shell && $import -lt $shell && $shell -lt $portal ]]' "shell starts after the environment import and before the portal work"
check '[[ -n $mask && -n $autostart && $shell -lt $mask && $mask -lt $autostart ]]' "skipped units masked before the autostart target"
check '[[ $(grep -c "start-shell.sh" "$calls") -eq 1 ]]' "shell started once"
plugin=$(line_of "setsid -f $project/scripts/hypr-plugin.sh load")
check '[[ -n $plugin && $plugin -lt $shell ]]' "the Hyprland plugin is built and loaded in the background, not waited for"
timeline="$home/.local/state/buchhwin-shell/startup.log"
check '[[ -s $timeline ]] && grep -q "shell started" "$timeline"' "startup timeline written"
# The cursor step has a mark of its own, ahead of the import: without it the
# gap between "started" and "imported" is jq, hyprctl and systemctl in one
# number, and the import gets blamed for all three.
check '[[ $(grep -n "cursor set" "$timeline" | cut -d: -f1) -lt $(grep -n "environment imported" "$timeline" | cut -d: -f1) ]]' "cursor step marked before the import"
check 'grep -q "XDG_SESSION_TYPE" "$calls" && grep -q "QT_QPA_PLATFORM " "$calls"' \
  "the session type and the Qt platform reach the user manager (ksecretd reads them)"
check '! grep -q "plasma-kwallet-pam" "$calls"' "no kwallet socket, no kwallet step"
check 'grep -q "^hyprctl setcursor breeze_cursors 24$" "$calls"' "the cursor is still sent to Hyprland"
# But not waited for: at login Hyprland answers it from a main loop that is
# still modesetting, and the shell used to start behind that answer. A
# stand-in Hyprland that takes two seconds to answer holds nothing up.
stub hyprctl 'if [ "$1" = setcursor ] && [ -n "${STUB_SLOW_CURSOR:-}" ]; then sleep 2; fi; exit 0'
init STUB_SLOW_CURSOR=1
shell_ms=$(sed -n 's/^[0-9:]* +\( *\)\([0-9]*\)ms shell started$/\2/p' "$timeline")
check '[[ -n $shell_ms && $shell_ms -lt 1000 ]]' "a slow cursor call does not hold up the shell (started at ${shell_ms:-?} ms)"
stub hyprctl
# The first mark names the compositor by its signature, and its pid from the
# lock file beside its socket.
mkdir -p "$runtime/hypr/sig-test"
printf '4242\nwayland-test\n' > "$runtime/hypr/sig-test/hyprland.lock"
init HYPRLAND_INSTANCE_SIGNATURE=sig-test
check 'head -n1 "$timeline" | grep -q "session-init started (Hyprland sig-test, pid 4242)$"' "the first mark names Hyprland and its pid ($(head -n1 "$timeline"))"
check 'grep -qE "^[0-9]{2}:[0-9]{2}:[0-9]{2} \+ *[0-9]+ms " "$timeline" && ! grep -qvE "^[0-9]{2}:[0-9]{2}:[0-9]{2} \+ *[0-9]+ms " "$timeline"' \
  "every mark has its time and its milliseconds"
rm -rf "$runtime/hypr"
# Only the entries this system has are masked: a mask makes the user manager
# reload before anything autostarts.
rm "$xdg_dirs/autostart/geoclue-demo-agent.desktop" "$xdg_dirs/autostart/sealertauto.desktop" \
  "$xdg_dirs/autostart/org.freedesktop.problems.applet.desktop"
init
check 'grep -q "^systemctl --user mask --runtime app-print\\\\x2dapplet@autostart.service$" "$calls"' \
  "only the entry this system has is masked ($(grep "mask --runtime" "$calls"))"
# An entry of the user's own autostart directory counts too.
mkdir -p "$home/.config/autostart"
printf '[Desktop Entry]\nType=Application\nExec=true\n' > "$home/.config/autostart/sealertauto.desktop"
init
check 'grep -q "^systemctl --user mask --runtime app-sealertauto@autostart.service app-print\\\\x2dapplet@autostart.service$" "$calls"' \
  "and one in ~/.config/autostart ($(grep "mask --runtime" "$calls"))"
rm -rf "$home/.config/autostart"
# With the drop-in install.sh links (systemd/autostart-skip.conf) an entry
# needs no mask; with none left, there is no mask step and no reload.
dropin="$home/.config/systemd/user/app-print\x2dapplet@autostart.service.d"
mkdir -p "$dropin"
ln -s "$project_dir/systemd/autostart-skip.conf" "$dropin/buchhwin-shell.conf"
init
check '! grep -q "mask" "$calls" && grep -q "systemctl --user start buchhwin-shell-autostart.target" "$calls"' \
  "an entry with the drop-in is not masked, and autostart still starts ($(grep mask "$calls"))"
rm -rf "$home/.config/systemd"
rm "$xdg_dirs/autostart/print-applet.desktop"
init
check '! grep -q "mask" "$calls" && ! grep -q "autostart entries masked" "$timeline"' "no entry to skip: no mask step at all"
for entry in geoclue-demo-agent sealertauto org.freedesktop.problems.applet print-applet; do
  printf '[Desktop Entry]\nType=Application\nExec=true\n' > "$xdg_dirs/autostart/$entry.desktop"
done

# KWallet: with the PAM socket the unit runs, and the mark says what the bus
# says - not merely that socat ran.
python3 -c 'import socket,sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$runtime/kwallet5.socket"
# The bus driver says who owns the names (ksecretd's own name and the Secret
# portal backend, both ksecretd's; NameHasOwner), `list` shows the same;
# `get-property` says whether the wallet is open.
owned='case "$*" in *" NameHasOwner s org.kde.ksecretd"|*" NameHasOwner s org.freedesktop.impl.portal.desktop.kwallet") echo "b true" ;; *" NameHasOwner s "*) echo "b false" ;; *) printf "NAME PID PROCESS\norg.kde.ksecretd 42 ksecretd\norg.freedesktop.impl.portal.desktop.kwallet 42 ksecretd\n" ;; esac'
stub busctl "case \"\$*\" in *get-property*) echo 'b false' ;; *) $owned ;; esac"
init
kwallet=$(line_of "systemctl --user start plasma-kwallet-pam.service")
check '[[ -n $kwallet && $kwallet -lt $(line_of "systemctl --user restart xdg-desktop-portal.service") ]]' \
  "the wallet is handed the login before the portal restart"
check '[[ -n $(line_of "NameHasOwner s org.freedesktop.impl.portal.desktop.kwallet") && $(line_of "NameHasOwner s org.freedesktop.impl.portal.desktop.kwallet") -lt $(line_of "systemctl --user restart xdg-desktop-portal.service") ]]' \
  "the portal is only restarted once the bus has been asked for the Secret backend"
check '! grep -qE "^busctl (--[a-z0-9=-]+ )*list( |$)" "$calls"' "the bus driver is asked, not the whole list of names"
check '[[ $(grep -c "^systemctl --user cat plasma-kwallet-pam.service" "$calls") -eq 1 ]]' "the wallet unit is looked up once"
check 'grep -q "secret service and its portal backend on the bus" "$timeline"' "the backend's arrival is marked"
check 'grep -q "kwallet unlocked: open (already)" "$timeline"' "unlocked only when the bus has the secret service and the wallet is open"
check '! grep -qE -- "--auto-start=yes|status org.freedesktop.secrets" "$calls"' "the check never activates a second ksecretd"
check 'grep -q -- "--auto-start=no .*get-property org.kde.ksecretd" "$calls"' "the lock state is read without activating anything"
check '[[ $(line_of "get-property org.kde.ksecretd") -gt $(line_of "systemctl --user restart xdg-desktop-portal.service") ]]' \
  "the wallet is asked after the portal work, before autostart"
check '[[ $(line_of "get-property org.kde.ksecretd") -lt $(line_of "systemctl --user start buchhwin-shell-autostart.target") ]]' \
  "nothing autostarts before the wallet step has run"
# The owner is there but the wallet stayed shut (what session-check found on
# 2026-10-09): the step asks the service to unlock, once, without auto-start.
# Answered (the service held the login password): the mark says so.
stub busctl "case \"\$*\" in *Unlock*) touch \"\$STUB_UNLOCKED\"; printf 'ao 1 \"/org/freedesktop/secrets/collection/kdewallet\" o \"/\"\n' ;; *get-property*) if [ -e \"\$STUB_UNLOCKED\" ]; then echo 'b false'; else echo 'b true'; fi ;; *) $owned ;; esac"
rm -f "$sandbox/unlocked"
STUB_UNLOCKED="$sandbox/unlocked" init
check 'grep -q "kwallet unlocked: open (after unlock)" "$timeline"' "a wallet the hand-over left shut is asked open"
check '[[ $(grep -c -- "--auto-start=no .*Unlock ao 1 /org/freedesktop/secrets/collection/kdewallet" "$calls") -eq 1 ]]' "asked once, without activating anything"
# The service needs a password: the prompt is followed, once, so the dialog
# appears at login and not under the first application that asks.
stub busctl "case \"\$*\" in *Unlock*) printf 'ao 0 o \"/org/freedesktop/secrets/prompt/p1\"\n' ;; *\"Secret.Prompt Prompt\"*) touch \"\$STUB_PROMPTED\" ;; *get-property*) if [ -e \"\$STUB_PROMPTED\" ]; then echo 'b false'; else echo 'b true'; fi ;; *) $owned ;; esac"
rm -f "$sandbox/prompted"
STUB_PROMPTED="$sandbox/prompted" init
check 'grep -q "kwallet unlocked: open (after prompt" "$timeline"' "a prompt the login needs is followed"
check '[[ $(grep -c -- "--auto-start=no .*/org/freedesktop/secrets/prompt/p1 org.freedesktop.Secret.Prompt Prompt s " "$calls") -eq 1 ]]' "the prompt is followed once, without activating anything"
# Not answered (no prompt offered, no password): LOCKED, and no second attempt.
stub busctl "case \"\$*\" in *get-property*) echo 'b true' ;; *) $owned ;; esac"
init
check 'grep -q "kwallet LOCKED: locked (no prompt offered)" "$timeline"' "an owner with a locked wallet is not called unlocked"
check '[[ $(grep -c "Unlock ao" "$calls") -eq 1 ]]' "one ask, then the truth"
# The wallet step does not depend on the autostart setting: Brave started by
# hand needs the wallet as much as an autostarted one.
printf '{ "autostart": { "system": false } }\n' > "$home/.config/buchhwin-shell/settings.json"
stub busctl "case \"\$*\" in *get-property*) echo 'b false' ;; *) $owned ;; esac"
init
check 'grep -q "kwallet unlocked: open (already)" "$timeline"' "autostart off: the wallet is still checked"
check '! grep -q "mask\|buchhwin-shell-autostart.target" "$calls"' "autostart off: no masks, no autostart target"
rm "$home/.config/buchhwin-shell/settings.json"
stub busctl 'case "$*" in *" NameHasOwner s "*) echo "b false" ;; *) printf "NAME PID PROCESS\norg.freedesktop.secrets - -\n" ;; esac'
# No ksecretd running (the host's real one must not stretch the wait).
stub pgrep 'exit 1'
init
check 'grep -q "secret service NOT on the bus after 3 s" "$timeline" && grep -q "kwallet NOT available: no service" "$timeline"' \
  "an activatable but unowned name is not an unlocked wallet"
check 'grep -q "^pgrep -u [0-9]* -x ksecretd" "$calls"' "a ksecretd still registering is looked for before giving up"
rm -f "$bin/pgrep"
rm -f "$runtime/kwallet5.socket"
stub busctl 'exit 0'

printf '{ "autostart": { "system": false } }\n' > "$home/.config/buchhwin-shell/settings.json"
init
check '! grep -q "mask\|buchhwin-shell-autostart.target" "$calls"' "autostart off: no masks, no autostart target"
rm "$home/.config/buchhwin-shell/settings.json"
stub systemctl 'case "$*" in *xdg-desktop-portal.service*) exit 1 ;; esac; exit 0'
init
check 'grep -q "start-shell.sh" "$calls" && grep -q "step failed" "$sandbox/stderr.log"' "failed portal restart still starts the shell"
stub systemctl
init BUCHHWIN_NESTED=1
check '[[ $(cat "$calls") == "setsid -f $project/scripts/start-shell.sh $project" ]]' "nested: only the shell starts"

# /usr/local/bin wrapper and the system installer below a scratch root.
root="$sandbox/root"
BUCHHWIN_DISTRO=fedora "$project_dir/install/system-install.sh" --root "$root" >/dev/null
wrapper="$root/usr/local/bin/buchhwin-shell-session"
check '[[ -x $wrapper ]] && cmp -s "$wrapper" "$project_dir/session/buchhwin-shell-session-wrapper"' "wrapper installed executable"
check 'grep -qx "Exec=/usr/local/bin/buchhwin-shell-session" "$root/usr/share/wayland-sessions/buchhwin-shell.desktop"' "session entry runs the wrapper"
check '[[ -f $root/etc/pam.d/buchhwin-lock && -f $root/etc/pam.d/buchhwin-lock-password ]]' "PAM services installed"
printf 'keep' > "$root/etc/pam.d/buchhwin-lock"
"$project_dir/install/system-install.sh" --root "$root" >/dev/null
check '[[ $(cat "$root/etc/pam.d/buchhwin-lock") == keep ]]' "existing PAM files kept"
check 'grep -q "include *password-auth" "$root/etc/pam.d/buchhwin-lock-password"' "Fedora: password-auth"
suse_root="$sandbox/suse-root"
BUCHHWIN_DISTRO=opensuse-leap "$project_dir/install/system-install.sh" --root "$suse_root" >/dev/null
check 'grep -q "include *common-auth" "$suse_root/etc/pam.d/buchhwin-lock"' "openSUSE: the lock includes common-auth"
check '! grep -v "^#" "$suse_root/etc/pam.d/buchhwin-lock-password" | grep -q "pam_fprintd\|system-auth\|password-auth"' \
  "openSUSE: password only, nothing from Fedora"
status=0; BUCHHWIN_DISTRO=opensuse-leap "$project_dir/install/system-install.sh" --fingerprint-lid >/dev/null 2>"$sandbox/stderr.log" || status=$?
check '[[ $status -eq 1 ]] && grep -q "needs authselect" "$sandbox/stderr.log"' "openSUSE: --fingerprint-lid refuses"
# Arch has system-auth like Fedora but no password-auth: by the stack alone it
# would get Fedora's files, and the password service would include nothing.
arch_root="$sandbox/arch-root"
mkdir -p "$arch_root/etc/pam.d" && : > "$arch_root/etc/pam.d/system-auth"
BUCHHWIN_DISTRO=arch "$project_dir/install/system-install.sh" --root "$arch_root" >/dev/null
check 'grep -q "include *system-auth" "$arch_root/etc/pam.d/buchhwin-lock"' "Arch: the lock includes system-auth"
# The reader goes into this file, but only on the user's word (Settings >
# Lock Screen offers the command); the shipped file has no active line.
check '! grep -v "^#" "$arch_root/etc/pam.d/buchhwin-lock" | grep -q pam_fprintd' "Arch: no reader in the shipped lock service"
check '! grep -v "^#" "$arch_root/etc/pam.d/buchhwin-lock-password" | grep -q "include\|pam_fprintd"' \
  "Arch: password only, no password-auth and no other stack"
check 'grep -q "pam_unix.so *try_first_pass" "$arch_root/etc/pam.d/buchhwin-lock-password"' "Arch: the password is pam_unix's"
# And it counts wrong passwords like system-auth: the faillock bracket around
# pam_unix, in system-auth's order. Without it the lid-shut lock (password
# only) took guesses without limit and unlocked an account faillock had locked.
auth_lines() {
  sed -nE 's/^auth[[:space:]]+(\[[^]]*\]|[a-z]+)[[:space:]]+([^[:space:]]+)[[:space:]]*([^[:space:]]*).*/\1 \2 \3/p' "$1" | sed 's/ *$//'
}
faillock_bracket=$'required pam_faillock.so preauth\n[success=1 default=bad] pam_unix.so try_first_pass\n[default=die] pam_faillock.so authfail\nrequired pam_env.so\nrequired pam_faillock.so authsucc'
check '[[ $(auth_lines "$arch_root/etc/pam.d/buchhwin-lock-password") == "$faillock_bracket" ]]' \
  "Arch: the password-only service has system-auth's faillock bracket (preauth, pam_unix, authfail, pam_env, authsucc)"

# session-check.sh names an installed password-only file that lacks it
# (system-install.sh never replaces one). Its decision, `faillock_gap`, is
# taken out of the script and run against PAM files in the sandbox.
eval "$(sed -n '/^faillock_gap() {$/,/^}$/p' "$project_dir/scripts/session-check.sh")"
check 'declare -F faillock_gap >/dev/null' "session-check: faillock_gap found"
if declare -F faillock_gap >/dev/null; then
  pam_etc="$sandbox/faillock/etc/pam.d"
  pam_lib="$sandbox/faillock/usr/lib/pam.d"
  mkdir -p "$pam_etc" "$pam_lib"
  # Arch's system-auth auth lines (pambase), and a stack without faillock.
  printf '%s\n' 'auth required pam_faillock.so preauth' '-auth [success=2 default=ignore] pam_systemd_home.so' \
    'auth [success=1 default=bad] pam_unix.so try_first_pass nullok' 'auth [default=die] pam_faillock.so authfail' \
    'auth optional pam_permit.so' 'auth required pam_env.so' 'auth required pam_faillock.so authsucc' > "$sandbox/faillock/counting"
  printf '%s\n' 'auth required pam_env.so' 'auth required pam_unix.so try_first_pass' > "$sandbox/faillock/plain"
  # The password-only file every Arch install had before 16.10.
  printf '%s\n' '#%PAM-1.0' 'auth required pam_env.so' 'auth required pam_unix.so try_first_pass' 'account required pam_permit.so' \
    > "$sandbox/faillock/password-old"
  gap() { faillock_gap "$pam_etc/buchhwin-lock-password" "$pam_etc/buchhwin-lock" "$pam_etc" "$pam_lib"; }
  cp "$project_dir/session/pam/buchhwin-lock.arch" "$pam_etc/buchhwin-lock"
  cp "$sandbox/faillock/counting" "$pam_etc/system-auth"
  cp "$sandbox/faillock/password-old" "$pam_etc/buchhwin-lock-password"
  check '[[ $(gap) == system-auth ]]' "session-check: Arch with the old password-only file is a gap, named after system-auth"
  cp "$project_dir/session/pam/buchhwin-lock-password.arch" "$pam_etc/buchhwin-lock-password"
  check '! gap >/dev/null' "session-check: Arch with the shipped password-only file is none"
  cp "$sandbox/faillock/password-old" "$pam_etc/buchhwin-lock-password"
  mv "$pam_etc/system-auth" "$pam_lib/system-auth"
  check '[[ $(gap) == system-auth ]]' "session-check: the stack is found under /usr/lib/pam.d too"
  rm "$pam_lib/system-auth"
  check '! gap >/dev/null' "session-check: a missing stack is not a gap (the include check reports it)"
  cp "$sandbox/faillock/plain" "$pam_etc/system-auth"
  check '! gap >/dev/null' "session-check: a stack without pam_faillock leaves nothing to miss"
  cp "$sandbox/faillock/counting" "$pam_etc/system-auth"
  rm "$pam_etc/buchhwin-lock-password"
  check '! gap >/dev/null' "session-check: no password-only file is not a gap (it has a warning of its own)"
  cp "$project_dir/session/pam/buchhwin-lock" "$pam_etc/buchhwin-lock"
  cp "$project_dir/session/pam/buchhwin-lock-password" "$pam_etc/buchhwin-lock-password"
  check '! gap >/dev/null' "session-check: Fedora's password-auth counts like system-auth"
  cp "$project_dir/session/pam/buchhwin-lock.suse" "$pam_etc/buchhwin-lock"
  cp "$project_dir/session/pam/buchhwin-lock-password.suse" "$pam_etc/buchhwin-lock-password"
  cp "$sandbox/faillock/plain" "$pam_etc/common-auth"
  check '! gap >/dev/null' "session-check: openSUSE as shipped has no pam_faillock anywhere"
  cp "$sandbox/faillock/counting" "$pam_etc/common-auth"
  check '[[ $(gap) == common-auth ]]' "session-check: openSUSE with pam_faillock added to common-auth is a gap"
fi
# session-check.sh's lid line, `lid_report`, taken out the same way: the
# shell holds logind's lid inhibitor for every lid setting and suspends after
# 2 s itself, so a missing inhibitor is an error for "sleep" too.
eval "$(sed -n '/^lid_report() {$/,/^}$/p' "$project_dir/scripts/session-check.sh")"
check 'declare -F lid_report >/dev/null' "session-check: lid_report found"
if declare -F lid_report >/dev/null; then
  ok() { printf 'ok %s\n' "$*"; }
  fail() { printf 'error %s\n' "$*"; }
  held=$'WHO UID USER PID COMM WHAT WHY MODE\nbuchhwin-shell 1000 u 52272 systemd-inhibit handle-lid-switch The shell handles the lid block'
  check '[[ $(lid_report suspend "on battery" "$held" "$sandbox/none") == "ok lid (on battery): sleep after 2 s shut (the shell) (logind inhibited)" ]]' \
    "session-check: sleep is the shell's, after 2 s, with the inhibitor ($(lid_report suspend "on battery" "$held" "$sandbox/none"))"
  check '[[ $(lid_report suspend "on battery" "" "$sandbox/none") == "error lid (on battery): '"'"'suspend'"'"' without the shell"* ]]' \
    "session-check: sleep without the inhibitor is an error ($(lid_report suspend "on battery" "" "$sandbox/none"))"
  check '[[ $(lid_report lock "plugged in" "$held" "$sandbox/none") == "ok lid (plugged in): lock (logind inhibited)" ]]' "session-check: another action names itself"
  check '[[ $(lid_report nothing "plugged in" "" "$sandbox/none") == error*"--logind-lid keeps logind off the lid even then" ]]' \
    "session-check: without logind's drop-in the error names the backstop"
  : > "$sandbox/50-buchhwin.conf"
  check '[[ $(lid_report nothing "plugged in" "" "$sandbox/50-buchhwin.conf") == error* && $(lid_report nothing "plugged in" "" "$sandbox/50-buchhwin.conf") != *logind-lid* ]]' \
    "session-check: with it, the error does not offer it again"
  unset -f ok fail
fi
# A derivative under sudo: no BUCHHWIN_DISTRO (sudo drops it), an os-release
# distro_detect refuses, so the name says "fedora" - the stack has to decide.
derivative_root="$sandbox/derivative-root"
mkdir -p "$derivative_root/etc/pam.d" && : > "$derivative_root/etc/pam.d/system-auth"
printf 'ID=endeavouros\nID_LIKE=arch\n' > "$sandbox/os-release-derivative"
env -u BUCHHWIN_DISTRO BUCHHWIN_OS_RELEASE="$sandbox/os-release-derivative" \
  "$project_dir/install/system-install.sh" --root "$derivative_root" >/dev/null
check 'cmp -s "$derivative_root/etc/pam.d/buchhwin-lock-password" "$project_dir/session/pam/buchhwin-lock-password.arch"' \
  "Arch derivative: system-auth without password-auth gets the .arch password service"
check 'cmp -s "$derivative_root/etc/pam.d/buchhwin-lock" "$project_dir/session/pam/buchhwin-lock.arch"' \
  "Arch derivative: and the .arch lock service"
status=0; BUCHHWIN_DISTRO=arch "$project_dir/install/system-install.sh" --fingerprint-lid >/dev/null 2>"$sandbox/stderr.log" || status=$?
check '[[ $status -eq 1 ]] && grep -q "needs authselect" "$sandbox/stderr.log"' "Arch: --fingerprint-lid refuses"
: > "$calls"
status=0; env -u BUCHHWIN_SHELL_PATH -u BUCHHWIN_HYPR_CONFIG -u XDG_CONFIG_HOME HOME="$home" "$wrapper" 2>/dev/null || status=$?
check '[[ $status -eq 0 && $(configs) == hyprland.lua ]]' "wrapper runs the launcher from the home directory"
status=0; env -u BUCHHWIN_SHELL_PATH HOME="$sandbox/nobody" "$wrapper" 2>"$sandbox/stderr.log" || status=$?
check '[[ $status -eq 1 ]] && grep -q "is missing" "$sandbox/stderr.log"' "wrapper explains a missing launcher"

# Plasma's kdedefaults (icon theme, colour scheme name) ahead of the config
# dirs, once, and only when the directory exists.
stub start-hyprland 'printf "dirs %s\n" "${XDG_CONFIG_DIRS:-unset}" >> "'"$calls"'"'
dirs() { sed -n 's/^dirs //p' "$calls" | tail -n1; }
launch env -u XDG_CONFIG_DIRS
check '[[ $(dirs) == unset ]]' "no kdedefaults directory: XDG_CONFIG_DIRS untouched"
mkdir -p "$home/.config/kdedefaults"
launch env -u XDG_CONFIG_DIRS
check '[[ $(dirs) == "$home/.config/kdedefaults:/etc/xdg" ]]' "kdedefaults in front of the default config dirs"
launch XDG_CONFIG_DIRS="/etc/xdg/custom:/etc/xdg"
check '[[ $(dirs) == "$home/.config/kdedefaults:/etc/xdg/custom:/etc/xdg" ]]' "kdedefaults in front of existing config dirs"
launch XDG_CONFIG_DIRS="$home/.config/kdedefaults:/etc/xdg"
check '[[ $(dirs) == "$home/.config/kdedefaults:/etc/xdg" ]]' "kdedefaults not added twice"
check 'grep -q "XDG_CONFIG_DIRS" "$project_dir/scripts/session-init.sh"' "the config dirs reach the user manager"

if (( failures )); then
  printf 'TESTS FAILED session-launcher (%d failed)\n' "$failures"
  exit 1
fi
printf 'TESTS PASSED session-launcher\n'
