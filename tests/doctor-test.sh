#!/usr/bin/env bash
set -euo pipefail

# scripts/doctor.sh on a PATH of stand-ins: which commands it looks for per
# distribution, its hints, what fails the run and what only says so, and that
# it never names another system's commands. busctl is a stand-in; the QML
# modules are a sandbox tree (BUCHHWIN_QT6_DIR).
project_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/buchhwin-doctortest.XXXXXX")
trap 'rm -rf -- "$sandbox"' EXIT
failures=0

check() {
  if eval "$2"; then :; else printf 'FAIL doctor: %s\n' "$1"; failures=$((failures + 1)); fi
}

# Only what the script itself needs from the system, linked in by name, and
# the commands under test as stand-ins: nothing of this machine's own
# installation decides a case.
bin="$sandbox/bin"
mkdir -p "$bin"
for tool in bash sed awk grep dirname cat tr head readlink find; do
  real=$(command -v "$tool") || { printf 'doctor test: %s is missing\n' "$tool" >&2; exit 1; }
  ln -s "$real" "$bin/$tool"
done
stub() { for name in "$@"; do printf '#!/bin/sh\nexit 0\n' > "$bin/$name"; chmod +x "$bin/$name"; done; }
# python3 is only asked for the Akonadi bindings, and the real one would
# answer for this machine (a Fedora with them installed): none here.
printf '#!/bin/sh\nexit 1\n' > "$bin/python3"; chmod +x "$bin/python3"
stub Hyprland hyprctl quickshell setpriv alacritty zsh brightnessctl wpctl playerctl udevadm \
  jq swaylock curl checkupdates dnf5 flatpak plasma-discover hyprland-dialog gtk-launch \
  cmatrix cava xclip qalc fakeroot
# tesseract with the data $TESS_LANGS names (English by default): the
# screenshots' text mode is there.
tesseract_stub() {
  cat > "$bin/tesseract" <<'EOF'
#!/bin/sh
[ "$1" = --list-langs ] || exit 0
echo 'List of available languages in "/usr/share/tessdata/" (2):'
for lang in ${TESS_LANGS-eng osd}; do echo "$lang"; done
EOF
  chmod +x "$bin/tesseract"
}
tesseract_stub
# plocate finds files under $HOME: the launcher's note stays out.
printf '#!/bin/sh\necho 5\n' > "$bin/plocate"; chmod +x "$bin/plocate"
# The system bus: what $BUS says, or no answer at all.
cat > "$bin/busctl" <<'EOF'
#!/bin/sh
[ -n "${BUS:-}" ] || exit 1
printf '%b' "$BUS"
EOF
chmod +x "$bin/busctl"
header='NAME PID PROCESS USER CONNECTION UNIT SESSION DESCRIPTION\n'
bus_all="${header}net.hadess.PowerProfiles 765 ppd root :1.13 ppd.service - -\norg.freedesktop.NetworkManager 682 NetworkManager root :1.3 NetworkManager.service - -\norg.bluez 683 bluetoothd root :1.4 bluetooth.service - -\n"
# NetworkManager installed but never enabled, BlueZ only activatable.
bus_off="${header}net.hadess.PowerProfiles - - - (activatable) - - -\norg.bluez - - - (activatable) - - -\n"

qt6="$sandbox/qt6"
for module in org/kde/plasma/PimCalendars org/kde/plasma/workspace/calendar org/kde/kitemmodels org/kde/akonadi; do
  mkdir -p "$qt6/qml/$module"
done
mkdir -p "$qt6/plugins/plasmacalendarplugins" && : > "$qt6/plugins/plasmacalendarplugins/pimevents.so"
# Akonadi's calendar resources (kdepim-runtime), under BUCHHWIN_SHARE_DIR.
share="$sandbox/share"
mkdir -p "$share/akonadi/agents" && : > "$share/akonadi/agents/icalresource.desktop"
# Hyprland's portal backend, under the same directory.
mkdir -p "$share/xdg-desktop-portal/portals" && : > "$share/xdg-desktop-portal/portals/hyprland.portal"
home="$sandbox/home"
mkdir -p "$home/.config/xdg-desktop-portal"
printf '[preferred]\norg.freedesktop.impl.portal.Secret=kwallet\n' > "$home/.config/xdg-desktop-portal/buchhwin-shell-portals.conf"
os="$sandbox/os"
mkdir -p "$os"
printf 'ID=arch\n' > "$os/arch"
printf 'ID=cachyos\nID_LIKE=arch\n' > "$os/cachyos"
printf 'ID=fedora\nVERSION_ID=44\n' > "$os/fedora"
printf 'ID=gentoo\n' > "$os/gentoo"

# doctor RELEASE [ENV...]: its output in $out, its status in $rc.
doctor() {
  local release=$1; shift
  rc=0
  # shellcheck disable=SC2034 # rc is read in check's eval
  out=$(env -i PATH="$bin" HOME="$home" XDG_CONFIG_HOME="$home/.config" BUCHHWIN_QT6_DIR="$qt6" \
          BUCHHWIN_SHARE_DIR="$share" BUCHHWIN_OS_RELEASE="$os/$release" BUS="$bus_all" "$@" bash "$project_dir/scripts/doctor.sh" 2>&1) || rc=$?
}
has() { grep -qF -- "$1" <<<"$out"; }

# Arch, everything there but nmcli, notify-send, Brave and Dolphin: the run
# passes, the backends name their packages, and the applications are optional.
doctor arch
check 'Arch without nmcli, Brave and Dolphin passes' '[[ $rc -eq 0 ]]'
check 'and names nmcli'"'"'s package' 'has "missing  nmcli (some shell features stay unavailable; sudo pacman -S networkmanager)"'
check 'and notify-send'"'"'s' 'has "missing  notify-send (some shell features stay unavailable; sudo pacman -S libnotify)"'
check 'Brave and Dolphin are optional applications' 'has "Applications (optional)" && has "missing  brave-browser (optional; paru -S brave-bin (from the AUR))" && has "missing  dolphin (optional; sudo pacman -S dolphin)"'
check 'Arch looks for checkupdates, not dnf5' 'has "ok       checkupdates" && ! has dnf5'
check 'the services on the bus are found' 'has "ok       power profiles D-Bus service" && has "ok       NetworkManager" && has "ok       BlueZ"'
check 'Arch without g++ misses the Akonadi bridge, not the Python bindings' \
  'has "missing  Akonadi bridge (writing events unavailable: it is built with g++ against the Akonadi headers; sudo pacman -S gcc akonadi)" && ! has "Akonadi Python bindings" && [[ $rc -eq 0 ]]'
# g++ and the Akonadi headers: the bridge can be built, and nothing is missed.
stub g++
mkdir -p "$sandbox/include/KPim6/AkonadiCore" && : > "$sandbox/include/KPim6/AkonadiCore/akonadi_version.h"
doctor arch BUCHHWIN_INCLUDE_DIR="$sandbox/include"
check 'with g++ and the headers the bridge is ready' 'has "ok       Akonadi bridge (writing calendar events; built when first needed)" && ! has "missing  Akonadi"'
# The X11 pointer plugin: g++, pkg-config and Hyprland's headers, else its
# packages are named (a miss that does not fail the run).
check 'without pkg-config and the Hyprland headers the X11 pointer plugin is missed' \
  'has "missing  X11 pointer plugin (with Sharp X11 the X11 pointers stay oversized: it is built with g++ against the Hyprland headers; sudo pacman -S gcc pkgconf)" && [[ $rc -eq 0 ]]'
stub pkg-config
mkdir -p "$sandbox/include/hyprland/src" && : > "$sandbox/include/hyprland/src/version.h"
doctor arch BUCHHWIN_INCLUDE_DIR="$sandbox/include"
check 'with g++, pkg-config and the headers the X11 pointer plugin is ready' \
  'has "ok       X11 pointer plugin (built at login while Sharp X11 is on)" && ! has "missing  X11 pointer"'
rm "$bin/g++" "$bin/pkg-config"

# Quickshell built for another Qt than the installed one: a warning with the
# rebuild, and the run passes. The stand-in carries the version string as the
# binary does; the installed Qt is the core library's file name.
printf '#!/bin/sh\nexit 0\n\0006.12.0\000' > "$bin/quickshell"; chmod +x "$bin/quickshell"
mkdir -p "$sandbox/qtlib"
: > "$sandbox/qtlib/libQt6Core.so.6.12.1"; : > "$sandbox/qtlib/libQt6Core.so.6.12.0"
doctor arch BUCHHWIN_QT6_CORE="$sandbox/qtlib/libQt6Core.so.6.12.1"
check 'a Quickshell built for another Qt is a warning with the rebuild' \
  'has "warn     Quickshell is built for Qt 6.12.0, but Qt 6.12.1 is installed" && has "makepkg -si" && [[ $rc -eq 0 ]]'
doctor arch BUCHHWIN_QT6_CORE="$sandbox/qtlib/libQt6Core.so.6.12.0"
check 'and nothing is said when they match' '! has "is built for Qt"'
stub quickshell
doctor arch BUCHHWIN_QT6_CORE="$sandbox/qtlib/libQt6Core.so.6.12.1"
check 'nor when the binary names no Qt' '! has "is built for Qt"'

# Citrix running from before its update: its processes' binaries are gone
# ("(deleted)" in the exe link) - a warning with the restart; current ones
# and other programs say nothing.
procs="$sandbox/proc"
mkdir -p "$procs/101" "$procs/102" "$procs/103"
ln -s "/opt/Citrix/ICAClient/AuthManagerDaemon (deleted)" "$procs/101/exe"
ln -s "/opt/Citrix/ICAClient/wfica (deleted)" "$procs/102/exe"
ln -s "/usr/bin/bash (deleted)" "$procs/103/exe"
doctor arch BUCHHWIN_PROC_DIR="$procs"
check 'Citrix from before its update is a warning with the restart' \
  'has "warn     Citrix Workspace runs from before its update (2 processes)" && has "citrix-locks.py" && [[ $rc -eq 0 ]]'
rm "$procs/101/exe" "$procs/102/exe"
ln -s "/opt/Citrix/ICAClient/AuthManagerDaemon" "$procs/101/exe"
doctor arch BUCHHWIN_PROC_DIR="$procs"
check 'and nothing is said while it runs its current binaries' '! has "Citrix Workspace runs from before"'
doctor arch BUCHHWIN_PROC_DIR="$sandbox/no-proc"
check 'nor without any process' '! has "Citrix Workspace runs from before"'

# The launcher's conversions and the screenshots' text are optional: said,
# with this system's packages, and the run still passes.
check 'qalc and tesseract'"'"'s data are there' 'has "ok       qalc" && has "ok       tesseract"'
doctor arch TESS_LANGS="afr osd"
check 'tesseract without English or German data is said' \
  'has "missing  tesseract'"'"'s English or German data (text from the screen; sudo pacman -S tesseract-data-eng tesseract-data-deu)" && [[ $rc -eq 0 ]]'
rm "$bin/qalc" "$bin/tesseract"
doctor fedora
check 'without qalc and tesseract, in Fedora'"'"'s words' \
  'has "missing  qalc (conversions in the launcher; sudo dnf install libqalculate)" && has "sudo dnf install tesseract tesseract-langpack-eng tesseract-langpack-deu" && [[ $rc -eq 0 ]]'
stub qalc
tesseract_stub

# Optional tools are notes for Health, so a normal install can read "Everything
# is set up"; the rest stay misses. The report says "missing" for both.
rm "$bin/qalc" "$bin/flatpak" "$bin/cmatrix" "$bin/xclip"
json_out=$(env -i PATH="$bin" HOME="$home" XDG_CONFIG_HOME="$home/.config" BUCHHWIN_QT6_DIR="$qt6" \
             BUCHHWIN_SHARE_DIR="$share" BUCHHWIN_OS_RELEASE="$os/arch" BUS="$bus_all" bash "$project_dir/scripts/doctor.sh" --json 2>&1) || true
for id in qalc flatpak cmatrix brave-browser dolphin; do
  check "$id is a note for Health" 'grep -qF "{\"level\":\"note\",\"id\":\"$id\"" <<<"$json_out"'
done
check 'xclip and nmcli stay misses' 'grep -qF "{\"level\":\"missing\",\"id\":\"xclip\"" <<<"$json_out" && grep -qF "{\"level\":\"missing\",\"id\":\"nmcli\"" <<<"$json_out"'
check 'and --json runs no version probe' '! grep -q "Versions" <<<"$json_out"'
stub qalc flatpak cmatrix xclip

# checkupdates without fakeroot stops at once: named, on Arch only.
rm "$bin/fakeroot"
doctor arch
check 'Arch without fakeroot names it' 'has "missing  fakeroot (the update check does not run without it; sudo pacman -S fakeroot)" && [[ $rc -eq 0 ]]'
doctor fedora
check 'Fedora does not ask for it' '! has fakeroot'
stub fakeroot
# Hyprland's portal backend: Fedora's list names it too.
rm "$share/xdg-desktop-portal/portals/hyprland.portal"
doctor fedora
check 'a missing Hyprland portal backend is named' 'has "missing  Hyprland portal backend (no screen sharing or portal screenshots; sudo dnf install xdg-desktop-portal-hyprland)" && [[ $rc -eq 0 ]]'
: > "$share/xdg-desktop-portal/portals/hyprland.portal"
doctor arch
check 'and found where it is' 'has "ok       Hyprland portal backend"'

# An Arch derivative is Arch here (the installers still refuse it).
doctor cachyos
check 'CachyOS gets Arch'"'"'s checks and hints' 'has "ok       checkupdates" && has "sudo pacman -S networkmanager"'
check 'and nothing of Fedora'"'"'s' '! grep -qiE "dnf|python3-akonadi" <<<"$out"'

# Fedora: its own update tools and package names.
doctor fedora
check 'Fedora looks for dnf5, not Discover (Updates upgrades in a terminal)' 'has "ok       dnf5" && ! has plasma-discover'
check 'and names its NetworkManager package' 'has "sudo dnf install NetworkManager"'
check 'and notify-send'"'"'s' 'has "missing  notify-send (some shell features stay unavailable; sudo dnf install libnotify)"'
check 'and the Akonadi Python bindings it packages' \
  'has "missing  Akonadi Python bindings (writing events unavailable; sudo dnf install python3-akonadi-server python3-akonadi-calendar)"'
check 'and the X11 pointer plugin'"'"'s compiler and Hyprland headers' 'has "sudo dnf install gcc-c++ hyprland-devel"'
check 'and finds the calendar resources' 'has "ok       Akonadi calendar resources (kdepim-runtime)"'
rm "$share/akonadi/agents/icalresource.desktop"
doctor fedora
check 'Akonadi without its resources is said, with kdepim-runtime' \
  'has "missing  Akonadi calendar resources (no calendar to show or set up; sudo dnf install kdepim-runtime)" && [[ $rc -eq 0 ]]'
: > "$share/akonadi/agents/icalresource.desktop"

# A system nobody knows: no other system's commands, only package names.
doctor gentoo
check 'an unknown system passes' '[[ $rc -eq 0 ]]'
check 'and is told no dnf or pacman' '! grep -qE "dnf|pacman" <<<"$out" && has "package networkmanager"'

# NetworkManager installed but never enabled, BlueZ not running: said, with
# the command that starts them; a power profiles daemon that can be started
# counts. No system bus at all checks none of them.
doctor arch BUS="$bus_off"
check 'a stopped NetworkManager is said' 'has "missing  NetworkManager is not running" && has "sudo systemctl enable --now NetworkManager"'
check 'a stopped BlueZ is said' 'has "missing  BlueZ is not running" && has "sudo systemctl enable --now bluetooth"'
# Its line to copy joins the two steps with && (bash 5.2 read an unquoted
# & in the replacement as the match: "bluez , then , then  sudo systemctl").
# shellcheck disable=SC2034 # read in check's eval
json_out=$(env -i PATH="$bin" HOME="$home" XDG_CONFIG_HOME="$home/.config" BUCHHWIN_QT6_DIR="$qt6" \
             BUCHHWIN_SHARE_DIR="$share" BUCHHWIN_OS_RELEASE="$os/arch" BUS="$bus_off" bash "$project_dir/scripts/doctor.sh" --json 2>&1) || true
check 'BlueZ'"'"'s command joins its steps with &&' 'grep -qF "\"command\":\"sudo pacman -S bluez && sudo systemctl enable --now bluetooth\"" <<<"$json_out"'
check 'an activatable power profiles daemon counts' 'has "ok       power profiles D-Bus service"'
check 'and none of it fails the run' '[[ $rc -eq 0 ]]'
doctor arch BUS=
check 'without a system bus nothing on it is called missing' 'has "skip     the system bus did not answer" && ! has "missing  power profiles" && ! has "missing  NetworkManager"'

# What the session cannot start without fails the run.
rm "$bin/alacritty"
doctor arch
check 'a missing alacritty fails the run' '[[ $rc -ne 0 ]] && has "missing  alacritty"'
stub alacritty
rm -r "$qt6/qml/org/kde/akonadi"
doctor arch
# The calendar's modules cost only the calendar (its backend loads on demand):
# said, and the run passes.
check 'a missing calendar QML module is said and does not fail the run' \
  '[[ $rc -eq 0 ]] && has "missing  Akonadi QML module org.kde.akonadi (no calendar events without it; sudo pacman -S merkuro)"'
mkdir -p "$qt6/qml/org/kde/akonadi"

# Strict (a machine the whole list was installed on): every missing line
# fails, unless its id is allowed.
doctor arch BUCHHWIN_DOCTOR_STRICT=1
check 'strict fails on a missing backend' '[[ $rc -ne 0 ]]'
doctor arch BUCHHWIN_DOCTOR_STRICT=1 BUCHHWIN_DOCTOR_ALLOW="brave-browser dolphin"
check 'and still with the applications allowed' '[[ $rc -ne 0 ]]'
doctor arch BUCHHWIN_DOCTOR_STRICT=1 BUCHHWIN_DOCTOR_ALLOW="brave-browser dolphin nmcli notify-send kwallet-portal akonadi-bridge hypr-plugin"
check 'and passes once every miss is allowed' '[[ $rc -eq 0 ]] || { printf "%s\n" "$out" | grep "^missing"; false; }'

# A user icon folder without a current icon-theme.cache: said, with the command.
icons="$home/.local/share/icons/hicolor"
mkdir -p "$icons/128x128/apps" && : > "$icons/128x128/apps/sample-app.png"
doctor arch
check 'an icon folder without a cache is named, with the command' 'has "gtk-update-icon-cache -f -t $icons"'
: > "$icons/icon-theme.cache"
touch -d '+1 minute' "$icons/icon-theme.cache"
doctor arch
check 'and not once its cache is newer than its folders' '! has "icon-theme.cache"'
rm -rf "$home/.local/share/icons"

if (( failures )); then
  printf 'TESTS FAILED doctor (%d failed)\n' "$failures"
  exit 1
fi
printf 'TESTS PASSED doctor\n'
