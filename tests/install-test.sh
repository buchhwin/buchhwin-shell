#!/usr/bin/env bash
set -euo pipefail

# install/install.sh --apply in a sandbox with a fake HOME and stub commands.
# The case that matters is the second run: started through the link it
# installed, it must not back the link up and replace it with a link to itself.
project_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/buchhwin-installtest.XXXXXX")
trap 'rm -rf -- "$sandbox"' EXIT
failures=0

check() {
  if eval "$1"; then :; else printf 'FAIL install: %s\n' "$2"; failures=$((failures + 1)); fi
}

bin="$sandbox/bin"
mkdir -p "$bin"
for name in systemctl zsh; do
  printf '#!/bin/sh\nexit 0\n' > "$bin/$name"
  chmod +x "$bin/$name"
done
export PATH="$bin:$PATH"
if [[ $(command -v systemctl) != "$bin/systemctl" ]]; then
  printf 'install test: stubs are not first in PATH, refusing to run\n' >&2
  exit 1
fi

# A checkout under its deployed name, so the link target and the checkout are
# two different paths exactly as they are in the real session.
home="$sandbox/home"
checkout="$home/.local/share/buchhwin-shell-stable"
link="$home/.local/share/buchhwin-shell"
mkdir -p "$checkout"
for part in install session scripts scripts/lib shell-completion systemd config session/xdg-desktop-portal; do
  mkdir -p "$checkout/$part"
done
cp "$project_dir/install/install.sh" "$checkout/install/"
# The real list of skipped autostart entries: install.sh links a drop-in for each.
cp "$project_dir/scripts/lib/autostart-skip.sh" "$checkout/scripts/lib/"
for file in session/buchhwin-shell-session scripts/buchhwin shell-completion/_buchhwin \
  systemd/buchhwin-shell-session.target \
  systemd/buchhwin-shell-autostart.target systemd/autostart-skip.conf \
  session/xdg-desktop-portal/buchhwin-shell-portals.conf; do
  : > "$checkout/$file"
done

export HOME="$home"
export XDG_CONFIG_HOME="$home/.config"
# The completion hint reads ${ZDOTDIR:-$HOME}/.zshrc: the sandbox's, never the account's.
unset ZDOTDIR

# ---- first run: from the checkout by its real path ------------------------
# A real file where a link goes is the user's: it is backed up, not replaced.
mkdir -p "$home/.local/bin" && echo "mine" > "$home/.local/bin/buchhwin"
"$checkout/install/install.sh" --apply > "$sandbox/first.log" 2>&1 \
  || { printf 'FAIL install: first --apply exited non-zero\n'; cat "$sandbox/first.log"; exit 1; }

check '[[ -L "$link" ]]' 'the session link is a symlink'
check '[[ $(cat "$home"/.local/bin/buchhwin.backup-* 2>/dev/null) == mine && -L "$home/.local/bin/buchhwin" ]]' 'a real file in the way is backed up'
rm -f "$home"/.local/bin/buchhwin.backup-*
# Each skipped autostart entry gets the drop-in that keeps it out of this
# session (systemd/autostart-skip.conf), and the dry run lists them.
if command -v systemd-escape >/dev/null 2>&1; then
  # shellcheck disable=SC2034 # read in check's eval
  dropin="$XDG_CONFIG_HOME/systemd/user/app-print\x2dapplet@autostart.service.d/buchhwin-shell.conf"
  check '[[ -L $dropin && $(readlink -f -- "$dropin") == "$checkout/systemd/autostart-skip.conf" ]]' 'each skipped autostart entry gets the drop-in'
  "$checkout/install/install.sh" > "$sandbox/dropin-dry.log" 2>&1 || true
  check 'grep -qF "@autostart.service.d/buchhwin-shell.conf" "$sandbox/dropin-dry.log"' 'and the dry run lists the drop-ins'
  # An entry taken off the list loses its drop-in and the emptied directory;
  # a drop-in of the user's own by the same name stays.
  units="$XDG_CONFIG_HOME/systemd/user"
  mkdir -p "$units/app-gone@autostart.service.d" "$units/app-own@autostart.service.d"
  ln -s "/elsewhere/buchhwin-shell/systemd/autostart-skip.conf" "$units/app-gone@autostart.service.d/buchhwin-shell.conf"
  echo "[Unit]" > "$units/app-own@autostart.service.d/buchhwin-shell.conf"
  "$checkout/install/install.sh" --apply > "$sandbox/stale.log" 2>&1 || true
  check '[[ ! -e $units/app-gone@autostart.service.d ]]' "a drop-in whose entry left the list is removed ($(cat "$sandbox/stale.log"))"
  check '[[ -f $units/app-own@autostart.service.d/buchhwin-shell.conf ]]' 'a file of the user'"'"'s own stays'
  check '[[ -L $dropin ]]' 'and the listed ones stay'
else
  printf 'install test: systemd-escape missing, the autostart drop-ins are not checked\n'
fi
check '[[ $(readlink -f -- "$link") == "$checkout" ]]' 'the session link points at the checkout'

# ---- second run: through the link it just installed -----------------------
"$link/install/install.sh" --apply > "$sandbox/second.log" 2>&1 \
  || { printf 'FAIL install: second --apply exited non-zero\n'; cat "$sandbox/second.log"; exit 1; }

check '[[ -L "$link" ]]' 'the session link is still a symlink after a second run'
check '[[ $(readlink -f -- "$link") == "$checkout" ]]' 'the session link still points at the checkout'
check '[[ $(readlink -- "$link") != "$link" ]]' 'the session link does not point at itself'
check '[[ -d "$link/install" ]]' 'the link is still usable'
check '! compgen -G "$link.backup-*" > /dev/null' 'a second run takes no backup'
check 'grep -q "Already installed" "$sandbox/second.log"' 'the second run reports the links as installed'

# ---- the completion hint ------------------------------------------------------
# The zsh stub names no fpath: the hint shows until ~/.zshrc names the directory
# the way the hint says (a non-interactive zsh never reads ~/.zshrc).
check 'grep -q "completion, add this line" "$sandbox/second.log"' 'without fpath or ~/.zshrc the completion hint shows'
printf 'fpath=(~/.local/share/zsh/site-functions $fpath)\nautoload -U compinit && compinit\n' > "$home/.zshrc"
"$link/install/install.sh" --apply > "$sandbox/zshrc.log" 2>&1 || true
check '! grep -q "completion, add this line" "$sandbox/zshrc.log"' 'a ~/.zshrc that follows the hint ends it'
rm -f "$home/.zshrc"

# ---- a link that would point at itself is refused -------------------------
selfhome="$sandbox/selfhome"
selfdir="$selfhome/.local/share/buchhwin-shell"
mkdir -p "$selfdir/install"
cp "$project_dir/install/install.sh" "$selfdir/install/"
if HOME="$selfhome" XDG_CONFIG_HOME="$selfhome/.config" \
   "$selfdir/install/install.sh" --apply > "$sandbox/self.log" 2>&1; then
  printf 'FAIL install: a self-referential link was not refused\n'
  failures=$((failures + 1))
else
  check 'grep -q "onto itself" "$sandbox/self.log"' 'the refusal says what it refused'
  check '[[ -d "$selfdir" && ! -L "$selfdir" ]]' 'the checkout is left alone'
fi

# ---- XDG_CONFIG_HOME and XDG_DATA_HOME elsewhere ---------------------------
# systemd, the portal, zsh and the shell read the XDG directories, so links go
# there; the session link stays at ~/.local/share, the name every script uses.
xdghome="$sandbox/xdghome"
xdgcheckout="$xdghome/.local/share/buchhwin-shell-stable"
mkdir -p "$xdgcheckout"
cp -R "$checkout/." "$xdgcheckout/"
HOME="$xdghome" XDG_CONFIG_HOME="$sandbox/xdg/config" XDG_DATA_HOME="$sandbox/xdg/data" \
  "$xdgcheckout/install/install.sh" --apply > "$sandbox/xdg.log" 2>&1 \
  || { printf 'FAIL install: --apply with XDG dirs elsewhere exited non-zero\n'; cat "$sandbox/xdg.log"; exit 1; }
check '[[ -L "$sandbox/xdg/config/systemd/user/buchhwin-shell-session.target" ]]' 'the systemd target goes under XDG_CONFIG_HOME'
check '[[ -L "$sandbox/xdg/config/xdg-desktop-portal/buchhwin-shell-portals.conf" ]]' 'the portal configuration too'
check '[[ ! -e "$sandbox/xdg/config/buchhwin-shell/shell.zsh" ]]' 'and no zsh fragment (the terminal is the account'"'"'s own)'
# No layout.json: the shell's first start writes the shipped Default, and an
# empty file would be taken for the user's own layout.
check '[[ -d "$sandbox/xdg/config/buchhwin-shell" && ! -e "$sandbox/xdg/config/buchhwin-shell/layout.json" ]]' \
  'no layout.json is written: the shell'"'"'s first start makes the shipped Default'
check 'grep -q "install/system-install.sh" "$sandbox/xdg.log"' 'run alone, it names the session entry'"'"'s step'
check '[[ ! -e "$xdghome/.config" ]]' 'nothing is written to ~/.config when XDG_CONFIG_HOME is elsewhere'
check '[[ -L "$sandbox/xdg/data/zsh/site-functions/_buchhwin" ]]' 'the completion goes under XDG_DATA_HOME'
check '[[ $(readlink -f -- "$xdghome/.local/share/buchhwin-shell") == "$xdgcheckout" ]]' 'the session link stays at ~/.local/share/buchhwin-shell'
check '[[ -L "$xdghome/.local/bin/buchhwin" ]]' 'and the launchers at ~/.local/bin'

# ---- the session stays on the stable worktree --------------------------------
# scripts/deploy.sh points the session at a worktree on branch `stable`; an
# install or bootstrap re-run from the checkout must not relink it to main.
repohome="$sandbox/repohome"
dev="$repohome/git/buchhwin-shell"
stable="$repohome/.local/share/buchhwin-shell-stable"
mkdir -p "$dev"
cp -R "$checkout/." "$dev/"
git -C "$dev" init -q -b main
git -C "$dev" add -A
git -C "$dev" -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false commit -q -m fixture
git -C "$dev" worktree add -q -b stable "$stable"
in_repohome() { HOME="$repohome" XDG_CONFIG_HOME="$repohome/.config" XDG_DATA_HOME="$repohome/.local/share" "$@"; }
# shellcheck disable=SC2034 # read in check's eval
session="$repohome/.local/share/buchhwin-shell"

# What deploy.sh --init does: the stable worktree's own copy links to itself.
in_repohome "$stable/install/install.sh" --apply > "$sandbox/stable.log" 2>&1 \
  || { printf 'FAIL install: --apply from the stable worktree exited non-zero\n'; cat "$sandbox/stable.log"; exit 1; }
check '[[ $(readlink -f -- "$session") == "$stable" ]]' 'the stable worktree links the session to itself'

in_repohome "$dev/install/install.sh" --apply > "$sandbox/dev.log" 2>&1 \
  || { printf 'FAIL install: --apply from the development checkout exited non-zero\n'; cat "$sandbox/dev.log"; exit 1; }
check '[[ $(readlink -f -- "$session") == "$stable" ]]' 'a run from the development checkout keeps the session on the stable worktree'
check '[[ $(readlink -f -- "$repohome/.local/bin/buchhwin") == "$stable/scripts/buchhwin" ]]' 'and the other links with it'
check '! compgen -G "$session.backup-*" > /dev/null' 'and takes no backup'
check 'grep -q "stable worktree" "$sandbox/dev.log" && grep -q -- "--relink" "$sandbox/dev.log"' 'and says so, with the way out'
in_repohome "$dev/install/install.sh" > "$sandbox/dev-dry.log" 2>&1 \
  || { printf 'FAIL install: the dry run from the development checkout exited non-zero\n'; cat "$sandbox/dev-dry.log"; exit 1; }
check 'grep -q -- "-> $stable" "$sandbox/dev-dry.log" && ! grep -q -- "-> $dev" "$sandbox/dev-dry.log"' 'the dry run shows the same'

in_repohome "$dev/install/install.sh" --apply --relink > "$sandbox/relink.log" 2>&1 \
  || { printf 'FAIL install: --relink exited non-zero\n'; cat "$sandbox/relink.log"; exit 1; }
check '[[ $(readlink -f -- "$session") == "$dev" ]]' '--relink moves the session to the development checkout'
check '! compgen -G "$session.backup-*" > /dev/null' 'replacing the stable link, without a backup link beside it'
check 'grep -qF "was a link to $stable" "$sandbox/relink.log"' 'and naming where it pointed'

# Back the other way, as deploy.sh --init does from a session on main.
in_repohome "$stable/install/install.sh" --apply > "$sandbox/init.log" 2>&1 \
  || { printf 'FAIL install: --apply from the stable worktree (second time) exited non-zero\n'; cat "$sandbox/init.log"; exit 1; }
check '[[ $(readlink -f -- "$session") == "$stable" ]]' 'the stable worktree takes over a session that ran from main'

BUCHHWIN_RELINK=1 in_repohome "$dev/install/install.sh" --apply > "$sandbox/relink-env.log" 2>&1 \
  || { printf 'FAIL install: --apply with BUCHHWIN_RELINK=1 exited non-zero\n'; cat "$sandbox/relink-env.log"; exit 1; }
check '[[ $(readlink -f -- "$session") == "$dev" ]]' 'BUCHHWIN_RELINK=1 is the same as --relink'

# Another branch is not the deploy's: a second checkout of main is relinked as before.
in_repohome "$stable/install/install.sh" --apply > /dev/null 2>&1
git -C "$stable" checkout -q -b elsewhere
in_repohome "$dev/install/install.sh" --apply > /dev/null 2>&1
check '[[ $(readlink -f -- "$session") == "$dev" ]]' 'a worktree on another branch than stable is not kept'

unknown=0
# shellcheck disable=SC2034 # read in check's eval
in_repohome "$dev/install/install.sh" --aply > /dev/null 2>&1 || unknown=$?
check '[[ $unknown -eq 2 ]]' 'an unknown option is refused before anything happens'

# ---- no user manager to reload ----------------------------------------------
# su, sudo -iu or a container: `systemctl --user` reaches no manager. The links
# are all there is to do, and the run goes on to the session entry.
nomanager_bin="$sandbox/nomanager-bin"
mkdir -p "$nomanager_bin"
printf '#!/bin/sh\necho "Failed to connect to user scope bus via local transport" >&2\nexit 1\n' > "$nomanager_bin/systemctl"
chmod +x "$nomanager_bin/systemctl"
nmhome="$sandbox/nmhome"
nmcheckout="$nmhome/.local/share/buchhwin-shell-stable"
mkdir -p "$nmcheckout"
cp -R "$checkout/." "$nmcheckout/"
nm_status=0
PATH="$nomanager_bin:$PATH" HOME="$nmhome" XDG_CONFIG_HOME="$nmhome/.config" \
  "$nmcheckout/install/install.sh" --apply > "$sandbox/nomanager.log" 2>&1 || nm_status=$?
check '[[ $nm_status -eq 0 ]]' "without a user manager the run still succeeds (status $nm_status)"
check '[[ -d $nmhome/.config/buchhwin-shell ]]' \
  'and still makes the configuration directory'
check 'grep -q "no user manager reachable" "$sandbox/nomanager.log"' 'and says why the targets wait for the next login'

# ---- scripts/install-cursor-macos.sh ------------------------------------------
# Run in a held terminal, so its output is all the user learns. A stand-in curl
# writes $CURL_FILE where -o says instead of downloading; a copy of the script
# pins the stand-in archive's sum, the real one keeps the release's.
cursor_bin="$sandbox/cursor-bin"
mkdir -p "$cursor_bin" "$sandbox/cursor-src/macOS/cursors" "$sandbox/cursor-script"
cat > "$cursor_bin/curl" <<'STUB'
#!/bin/sh
[ -n "${CURL_FAIL:-}" ] && exit 22
while [ $# -gt 0 ]; do
  [ "$1" = "-o" ] && cp -- "$CURL_FILE" "$2"
  shift
done
STUB
chmod +x "$cursor_bin/curl"
echo "[Icon Theme]" > "$sandbox/cursor-src/macOS/index.theme"
: > "$sandbox/cursor-src/macOS/cursors/left_ptr"
tar -cJf "$sandbox/macOS.tar.xz" -C "$sandbox/cursor-src" macOS
cp "$project_dir/scripts/install-cursor-macos.sh" "$sandbox/cursor-script/"
sed -i "s/^cursor_sum=.*/cursor_sum=$(sha256sum "$sandbox/macOS.tar.xz" | cut -d' ' -f1)/" "$sandbox/cursor-script/install-cursor-macos.sh"
cursor_home="$sandbox/cursor-home"
cursor() {
  local script=$1; shift
  env PATH="$cursor_bin:$PATH" HOME="$cursor_home" XDG_DATA_HOME="$cursor_home/data" \
    XDG_STATE_HOME="$cursor_home/state" CURL_FILE="$sandbox/macOS.tar.xz" "$@" "$script" 2>&1
}
check 'grep -q "^cursor_url=https://github.com/ful1e5/apple_cursor/releases/download/v[0-9.]*/macOS.tar.xz$" "$project_dir/scripts/install-cursor-macos.sh"' \
  "the download is a pinned release, never latest"
status=0; out=$(cursor "$project_dir/scripts/install-cursor-macos.sh" CURL_FAIL=1) || status=$?
check '[[ $status -eq 1 && $out == *"The download failed"* ]]' "a failed download says so (status $status: $out)"
status=0; out=$(cursor "$project_dir/scripts/install-cursor-macos.sh") || status=$?
check '[[ $status -eq 1 && $out == *"does not match its checksum"* ]]' "an archive that is not the pinned one is refused (status $status: $out)"
check '[[ ! -e $cursor_home/data/icons ]]' "and nothing was installed"
status=0; out=$(cursor "$sandbox/cursor-script/install-cursor-macos.sh") || status=$?
check '[[ $status -eq 0 && -f $cursor_home/data/icons/macOS/index.theme ]]' "the pinned archive installs its theme (status $status: $out)"
status=0; out=$(cursor "$sandbox/cursor-script/install-cursor-macos.sh") || status=$?
check '[[ $status -eq 0 && $(ls "$cursor_home/data/icons") == macOS ]]' "a re-run leaves no second theme in the icons directory ($(ls "$cursor_home/data/icons"))"
check 'compgen -G "$cursor_home/state/buchhwin-shell/macOS.backup-*" >/dev/null' "the theme it replaced is kept in the state directory"

if [[ $failures -gt 0 ]]; then
  printf 'install test: %d failure(s)\n' "$failures" >&2
  exit 1
fi
printf 'install test: ok\n'
