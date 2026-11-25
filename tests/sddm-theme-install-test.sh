#!/usr/bin/env bash
set -euo pipefail

# Installs and removes the SDDM theme below a scratch root (install/sddm-theme.sh
# --root): wallpaper from a synthetic settings.json, avatar, backup of other
# [Theme] Current= settings, display manager switch and full restore.
project_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/buchhwin-sddmtest.XXXXXX")
trap 'rm -rf -- "$sandbox"' EXIT
root="$sandbox/root"
home="$sandbox/home/tester"
failures=0

check() {
  if eval "$1"; then :; else printf 'FAIL sddm-theme: %s\n' "$2"; failures=$((failures + 1)); fi
}

mkdir -p "$root/etc/sddm.conf.d" "$root/etc/systemd/system" "$home/.config/buchhwin-shell" "$home/Pictures"

# The script reads the wallpaper with the user's rights (runuser), which only
# root may use. The stand-in records the user and reads as this one; a file
# under $private stands for one only root can read.
private="$sandbox/private"
mkdir -p "$sandbox/bin" "$private"
cat > "$sandbox/bin/runuser" <<'STUB'
#!/bin/sh
printf '%s\n' "$2" >> "$SDDM_TEST_RUNUSER_LOG"
shift 3
for last; do :; done
case $(readlink -f -- "$last") in "$SDDM_TEST_PRIVATE"/*) echo "cat: Permission denied" >&2; exit 1 ;; esac
exec "$@"
STUB
chmod +x "$sandbox/bin/runuser"
export PATH="$sandbox/bin:$PATH" SDDM_TEST_RUNUSER_LOG="$sandbox/runuser.log" SDDM_TEST_PRIVATE="$private"
printf '[General]\nNumlock=on\n\n[Theme]\nCurrent=breeze\nCursorTheme=Breeze\n\n[Users]\nMaximumUid=60000\n' > "$root/etc/sddm.conf"
printf '[Theme]\n  Current = maya\n' > "$root/etc/sddm.conf.d/10-other.conf"
printf '[Wayland]\nCurrent=not-a-theme\n' > "$root/etc/sddm.conf.d/20-unrelated.conf"
ln -s /usr/lib/systemd/system/plasmalogin.service "$root/etc/systemd/system/display-manager.service"
# A minimal install boots to a console: no display manager starts there.
ln -s /usr/lib/systemd/system/multi-user.target "$root/etc/systemd/system/default.target"
# Synthetic files that start like the formats they are named after.
printf 'RIFF\044\000\000\000WEBPVP8 synthetic' > "$home/Pictures/Wall.WEBP"
printf '\211PNG\r\n\032\nsynthetic face' > "$sandbox/face.png"
printf '{ "wallpaper": { "path": "~/Pictures/Wall.WEBP" } }\n' > "$home/.config/buchhwin-shell/settings.json"
cp -p "$root/etc/sddm.conf" "$sandbox/sddm.conf.orig"
cp -p "$root/etc/sddm.conf.d/10-other.conf" "$sandbox/10-other.conf.orig"
cp -p "$root/etc/sddm.conf.d/20-unrelated.conf" "$sandbox/20-unrelated.conf.orig"

output=$("$project_dir/install/sddm-theme.sh" install --root "$root" \
  --settings "$home/.config/buchhwin-shell/settings.json" --avatar "$sandbox/face.png" --user tester --use-sddm)
theme="$root/usr/share/sddm/themes/buchhwin"
check '[[ -f $theme/Main.qml && -f $theme/metadata.desktop && -f $theme/assets/background.svg ]]' "theme copied"
check 'cmp -s "$home/Pictures/Wall.WEBP" "$theme/background.webp"' "wallpaper copied with a lower-case extension"
check 'grep -qx tester "$sandbox/runuser.log"' "the wallpaper is read as the user it is for"
check 'grep -qx "background=background.webp" "$theme/theme.conf.user"' "theme.conf.user selects the wallpaper"
check 'grep -qx "Current=buchhwin" "$root/etc/sddm.conf.d/buchhwin-theme.conf"' "theme selected"
check '! grep -qE "^[[:space:]]*Current" "$root/etc/sddm.conf" && grep -qx "CursorTheme=Breeze" "$root/etc/sddm.conf"' "sddm.conf theme selection commented out, rest kept"
check '! grep -qE "^[[:space:]]*Current" "$root/etc/sddm.conf.d/10-other.conf"' "conf.d theme selection commented out"
check 'cmp -s "$sandbox/20-unrelated.conf.orig" "$root/etc/sddm.conf.d/20-unrelated.conf"' "Current= outside [Theme] untouched"
check 'cmp -s "$sandbox/face.png" "$root/usr/share/sddm/faces/tester.face.icon"' "avatar installed"
check '[[ $(stat -c %a "$root/usr/share/sddm/faces/tester.face.icon") == 644 ]]' "the avatar is readable by the greeter"
check 'grep -q "Would run: systemctl disable plasmalogin.service" <<<"$output" && grep -q "Would run: systemctl enable sddm.service" <<<"$output"' "display manager switch planned"
check 'grep -q "Would run: systemctl set-default graphical.target" <<<"$output" && grep -q "starts to the login screen (graphical.target, was multi-user.target)" <<<"$output"' \
  "a system that boots to a console is set to boot to the login screen, and the run says so"
output=$("$project_dir/install/sddm-theme.sh" install --root "$root" --settings "$sandbox/missing.json")
check '! grep -q "set-default" <<<"$output"' "without --use-sddm the boot target is left alone"

# Unsupported files are refused; a second install keeps the first backups.
printf 'text' > "$sandbox/notes.txt"
check '! "$project_dir/install/sddm-theme.sh" install --root "$root" --wallpaper "$sandbox/notes.txt" >/dev/null 2>&1' "unsupported wallpaper refused"
check '! "$project_dir/install/sddm-theme.sh" install --root "$root" --wallpaper "$sandbox/missing.jpg" >/dev/null 2>&1' "missing wallpaper refused"
printf '\377\330\377\340second' > "$sandbox/second.jpg"
"$project_dir/install/sddm-theme.sh" install --root "$root" --wallpaper "$sandbox/second.jpg" >/dev/null
check '[[ ! -e $theme/background.webp && -f $theme/background.jpg ]]' "reinstall replaces the wallpaper"
"$project_dir/install/sddm-theme.sh" install --root "$root" --settings "$sandbox/missing.json" >/dev/null
check '[[ -f $theme/theme.conf.user ]] && ! grep -q "^background=" "$theme/theme.conf.user"' "no wallpaper falls back to the bundled gradient"

# settings.json is the user's to write, and this runs as root: a wallpaper path
# that is a symlink to a file only root can read is not followed, and one to
# a file the user can read but that is no picture is not copied.
printf 'root only' > "$private/shadow"
ln -s "$private/shadow" "$home/Pictures/link.png"
user_settings="$home/.config/buchhwin-shell/settings.json"
printf '{ "wallpaper": { "path": "~/Pictures/link.png" } }\n' > "$user_settings"
output=$("$project_dir/install/sddm-theme.sh" install --root "$root" --settings "$user_settings" --user tester)
check '! compgen -G "$theme/background.*" >/dev/null && ! grep -rqs "root only" "$theme"' "a symlink to a root-only file is not copied"
check 'grep -q "not readable by tester, using the bundled gradient" <<<"$output"' "and the run says why: $output"
printf 'not a picture' > "$home/Pictures/notes.png"
printf '{ "wallpaper": { "path": "~/Pictures/notes.png" } }\n' > "$user_settings"
output=$("$project_dir/install/sddm-theme.sh" install --root "$root" --settings "$user_settings" --user tester)
check '! compgen -G "$theme/background.*" >/dev/null && grep -q "not an image, using the bundled gradient" <<<"$output"' \
  "a readable file that is no picture falls back to the gradient"
check '! "$project_dir/install/sddm-theme.sh" install --root "$root" --wallpaper "$home/Pictures/notes.png" >/dev/null 2>&1' \
  "and one named on the command line is refused"
# The avatar takes the same way: read as the user, and only a picture. A
# symlink to a root-only file is refused, and so is a readable file that is no
# picture (a mistyped path to a key); the face already there stays.
face="$root/usr/share/sddm/faces/tester.face.icon"
cp "$face" "$sandbox/face.before"
ln -s "$private/shadow" "$home/me.png"
: > "$sandbox/runuser.log"
status=0; output=$("$project_dir/install/sddm-theme.sh" install --root "$root" --avatar "$home/me.png" --user tester 2>&1) || status=$?
check '[[ $status -ne 0 ]] && cmp -s "$face" "$sandbox/face.before" && ! grep -rqs "root only" "$root/usr/share/sddm"' \
  "an avatar that is a symlink to a root-only file is not copied (status $status)"
check 'grep -q "Avatar not readable by tester" <<<"$output" && grep -qx tester "$sandbox/runuser.log"' "it is read as the user, and the run says why: $output"
printf 'ssh-ed25519 not a picture' > "$home/id_key"
status=0; output=$("$project_dir/install/sddm-theme.sh" install --root "$root" --avatar "$home/id_key" --user tester 2>&1) || status=$?
check '[[ $status -ne 0 ]] && cmp -s "$face" "$sandbox/face.before" && grep -q "Avatar is not an image" <<<"$output"' \
  "an avatar that is no picture is refused (status $status: $output)"
status=0; "$project_dir/install/sddm-theme.sh" install --root "$root" --avatar "$sandbox/face.png" >/dev/null 2>&1 || status=$?
check '[[ $status -ne 0 ]]' "an avatar without a user is refused"

# Every format the theme accepts, recognised by its first bytes.
for sample in 'png:\211PNG\r\n\032\n' 'jpeg:\377\330\377' 'webp:RIFF\0\0\0\0WEBP' 'avif:\0\0\0\034ftypavif' \
  'jxl:\377\012' 'bmp:BM' 'svg:<?xml version="1.0"?>\n<svg xmlns="http://www.w3.org/2000/svg"/>'; do
  kind=${sample%%:*}
  printf "${sample#*:}" > "$sandbox/sample.$kind"
  "$project_dir/install/sddm-theme.sh" install --root "$root" --wallpaper "$sandbox/sample.$kind" >/dev/null 2>&1 || true
  check 'cmp -s "$sandbox/sample.$kind" "$theme/background.$kind"' "a $kind wallpaper is copied"
done

# The look of the login screen comes from the user's own settings, because the
# greeter runs as another user and cannot read them itself.
cat > "$sandbox/login-settings.json" <<'JSON'
{ "appearance": { "accent": "#62d394", "fontFamily": "Inter Variable" },
  "login": { "blur": false, "accent": "shell", "font": "shell", "dateFormat": "dd.MM.yyyy" } }
JSON
"$project_dir/install/sddm-theme.sh" install --root "$root" --settings "$sandbox/login-settings.json" >/dev/null
check 'grep -qx "blur=false" "$theme/theme.conf.user"' "login blur written"
check 'grep -qx "accent=\"#62d394\"" "$theme/theme.conf.user"' "\"shell\" accent resolves to the shell accent"
check 'grep -qx "font=Inter Variable" "$theme/theme.conf.user"' "\"shell\" font resolves to the shell font"
# The login date lost its row in round 23: a stored one is not carried over,
# and the theme's own default (theme.conf) holds.
check '! grep -q "^dateFormat=" "$theme/theme.conf.user"' "no date format written"

# With the look's ink as the accent (the Nothing look) the shell draws no
# stored swatch: "shell" is the look's ink as the lock screen draws it.
cat > "$sandbox/ink-settings.json" <<'JSON'
{ "appearance": { "accent": "#4f8ff7", "accentInk": true, "look": "nothing" },
  "login": { "accent": "shell" } }
JSON
"$project_dir/install/sddm-theme.sh" install --root "$root" --settings "$sandbox/ink-settings.json" >/dev/null
check 'grep -qx "accent=\"#ffffff\"" "$theme/theme.conf.user"' "\"shell\" accent with the ink as accent is the look's ink"
cat > "$sandbox/ink-settings.json" <<'JSON'
{ "appearance": { "accent": "#4f8ff7", "accentInk": true, "look": "bogus" },
  "login": { "accent": "shell" } }
JSON
"$project_dir/install/sddm-theme.sh" install --root "$root" --settings "$sandbox/ink-settings.json" >/dev/null
check 'grep -qx "accent=\"#eceef2\"" "$theme/theme.conf.user"' "a look it does not know takes the default look's ink"

# As much of the lock screen's arrangement as the login screen can draw: the
# order and the presence, as a comma-string beside layout.json.
cat > "$sandbox/layout.json" <<'JSON'
{ "configVersion": 2, "lock": { "lock": [
  { "id": "lock-1", "items": [{ "type": "date", "w": 2, "h": 1 }] },
  { "id": "lock-2", "items": [{ "type": "clock", "w": 2, "h": 2 }] },
  { "id": "lock-3", "items": [{ "type": "media", "w": 2, "h": 2 }] }] } }
JSON
cp "$sandbox/login-settings.json" "$sandbox/settings.json"
"$project_dir/install/sddm-theme.sh" install --root "$root" --settings "$sandbox/settings.json" >/dev/null
check 'grep -qx "lockItems=\"date,clock,media\"" "$theme/theme.conf.user"' "the lock arrangement is carried over"

cat > "$sandbox/layout.json" <<'JSON'
{ "lock": { "lock": [{ "id": "x", "items": [{ "type": "clock\nInput=evil" }] }] } }
JSON
"$project_dir/install/sddm-theme.sh" install --root "$root" --settings "$sandbox/settings.json" >/dev/null
check '! grep -q "Input=evil" "$theme/theme.conf.user"' "a type that is not a plain word is dropped"

cat > "$sandbox/bad-login.json" <<'JSON'
{ "login": { "blur": "maybe", "accent": "red; rm -rf /", "font": "", "dateFormat": "" } }
JSON
"$project_dir/install/sddm-theme.sh" install --root "$root" --settings "$sandbox/bad-login.json" >/dev/null
check '! grep -qE "^(blur|accent|font|dateFormat|lockItems)=" "$theme/theme.conf.user"' "invalid login values are dropped"

# A change made after the install survives the remove - System Settings
# rewrites these files for autologin, the cursor or another theme, and the
# install-time backup copied over them took that back. Only the lines the
# install commented out come back; a file that is gone comes from its backup.
printf '\n[Autologin]\nUser=tester\n' >> "$root/etc/sddm.conf"
{ cat "$sandbox/sddm.conf.orig"; printf '\n[Autologin]\nUser=tester\n'; } > "$sandbox/sddm.conf.expected"
rm -f -- "$root/etc/sddm.conf.d/10-other.conf"
output=$("$project_dir/install/sddm-theme.sh" remove --root "$root")
check '[[ ! -e $theme && ! -e $root/etc/sddm.conf.d/buchhwin-theme.conf ]]' "theme and selection removed"
check 'cmp -s "$sandbox/sddm.conf.expected" "$root/etc/sddm.conf"' "sddm.conf's theme selection restored, and the later change kept"
check 'cmp -s "$sandbox/10-other.conf.orig" "$root/etc/sddm.conf.d/10-other.conf"' "a conf.d file that was gone restored from its backup"
check '[[ ! -e $root/usr/share/sddm/faces/tester.face.icon ]]' "avatar removed"
check 'grep -q "Would run: systemctl enable plasmalogin.service" <<<"$output"' "previous display manager restored"
check 'grep -q "Would run: systemctl set-default multi-user.target" <<<"$output"' "and the boot target it had"
check '[[ ! -e $root/var/lib/buchhwin-shell/sddm-theme ]]' "state removed"

if (( failures )); then
  printf 'TESTS FAILED sddm-theme (%d failed)\n' "$failures"
  exit 1
fi
printf 'TESTS PASSED sddm-theme\n'
