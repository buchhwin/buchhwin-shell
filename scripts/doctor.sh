#!/usr/bin/env bash
set -u

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
# --json: one JSON object per finding for Settings > About's Health
# (services/HealthService.qml) - {"level": "missing"|"note"|"warn", "id", "section",
# "text", "command"} per miss or note with a step, and {"kind": "result", "status"} last.
# An optional tool's miss is a note there: it never stands between a normal
# install and "Everything is set up".
json=0
if [[ ${1:-} == --json ]]; then
  json=1
  exec 3>&1 1>/dev/null
fi
json_string() {
  local text=$1
  text=${text//\\/\\\\}
  text=${text//\"/\\\"}
  text=${text//$'\n'/\\n}
  text=${text//$'\r'/}
  text=${text//$'\t'/ }
  printf '"%s"' "$text"
}
# The step a miss's hint names, as a line to copy: a sudo command, an AUR
# helper's, or one of this checkout's installers (named relative in the text).
step_of() {
  local text=$1 step
  if [[ $text =~ (sudo [^\)\;]*[^\)\;[:space:]]) ]]; then
    # "sudo pacman -S bluez, then sudo systemctl enable --now bluetooth"
    step=${BASH_REMATCH[1]}
    # Quoted: since bash 5.2 an unquoted & in the replacement is the match.
    local joiner=' && '
    printf '%s' "${step//, then /"$joiner"}"
  elif [[ $text =~ (paru -S [^[:space:]\)]+) ]]; then printf '%s' "${BASH_REMATCH[1]}"
  elif [[ $text =~ (install/[a-z-]+\.sh --apply) ]]; then printf '%s/%s' "$project_dir" "${BASH_REMATCH[1]}"
  fi
}
# The heading a finding stands under: printed in the report, and its section in
# Health (without "(optional)"), as session-check.sh's are. The commands come first.
current_section="Packages"
heading() {
  current_section=${1% (optional)}
  printf '\n%s\n' "$1"
}
finding() {
  (( json )) || return 0
  printf '{"level":%s,"id":%s,"section":%s,"text":%s,"command":%s}\n' "$(json_string "$1")" "$(json_string "$2")" \
    "$(json_string "$current_section")" "$(json_string "$3")" "$(json_string "$4")" >&3
}
# shellcheck source=install/lib/distro.sh
. "$project_dir/install/lib/distro.sh"
# The family, not the installers' strict answer: an Arch derivative is Arch here,
# and an unknown system gets only package names.
distro=$(distro_family 2>/dev/null) || distro=""
package_tool=""
case $distro in
  fedora) package_tool=dnf5 ;;
  # Arch: the update check is checkupdates (pacman-contrib), not pacman itself.
  arch) package_tool=checkupdates ;;
esac
# /usr/lib64 on Fedora, /usr/lib on Arch. BUCHHWIN_QT6_DIR points elsewhere (tests).
qt6_dir=/usr/lib64/qt6
[[ -d $qt6_dir ]] || qt6_dir=/usr/lib/qt6
[[ $distro == arch ]] && qt6_dir=/usr/lib/qt6
qt6_dir=${BUCHHWIN_QT6_DIR:-$qt6_dir}
status=0
# What fails the run: what the session cannot start without; the rest is said.
# BUCHHWIN_DOCTOR_STRICT=1 (CI, full package list) fails on any miss whose id is
# not in BUCHHWIN_DOCTOR_ALLOW.
strict=${BUCHHWIN_DOCTOR_STRICT:-0}
allowed=" ${BUCHHWIN_DOCTOR_ALLOW:-} "
# missing ID TEXT [required|optional]
missing() {
  local level=missing
  [[ ${3:-} == optional ]] && level=note
  finding "$level" "$1" "$2" "$(step_of "$2")"
  printf 'missing  %s\n' "$2"
  if [[ ${3:-} == required ]] || [[ $strict == 1 && $allowed != *" $1 "* ]]; then status=1; fi
}
# The package a command comes in, where named differently; Arch's names for an
# unknown system.
package_of() {
  case ${distro:-arch}:$1 in
    *:wpctl) printf 'wireplumber' ;;
    arch:nmcli) printf 'networkmanager' ;;
    *:nmcli) printf 'NetworkManager' ;;
    arch:udevadm) printf 'systemd' ;;
    fedora:udevadm) printf 'systemd-udev' ;;
    *:checkupdates) printf 'pacman-contrib' ;;
    *:notify-send) printf 'libnotify' ;;
    *) printf '%s' "$1" ;;
  esac
}
# The package per distribution: Arch's (and upstream's) name, Fedora's.
package_for() {
  case $distro in
    fedora) printf '%s' "$2" ;;
    *) printf '%s' "$1" ;;
  esac
}
for command_name in Hyprland hyprctl quickshell setpriv alacritty zsh; do
  if command -v "$command_name" >/dev/null 2>&1; then
    printf 'ok       %s: %s\n' "$command_name" "$(command -v "$command_name")"
  else
    missing "$command_name" "$command_name" required
  fi
done

# The browser and file manager the keys start by default: optional (--minimal,
# --skip-apps or other default apps).
heading "Applications (optional)"
# Brave is brave-browser from Brave's own packages, brave from Arch's AUR.
for command_name in brave-browser dolphin; do
  if [[ $command_name == brave-browser ]] && ! command -v brave-browser >/dev/null 2>&1 \
      && command -v brave >/dev/null 2>&1; then
    command_name=brave
  fi
  if command -v "$command_name" >/dev/null 2>&1; then
    printf 'ok       %s: %s\n' "$command_name" "$(command -v "$command_name")"
  else
    package=$command_name
    [[ $distro == arch && $command_name == brave-browser ]] && package=brave-bin
    missing "$command_name" "$command_name (optional; $(distro_install_hint "$distro" "$package"))" optional
  fi
done
# The versions only for the report: --json has no use for them.
qs_line=$(quickshell --version 2>/dev/null) || qs_line=""
if (( ! json )); then
  heading "Versions"
  Hyprland --version 2>/dev/null | sed -n '1p' || true
  [[ -n $qs_line ]] && printf '%s\n' "$qs_line"
fi
# A note, not a miss: the shell is made on Quickshell 0.3; Fedora's 0.2.1 works
# with differences.
if [[ $qs_line =~ ([0-9]+)\.([0-9]+)\.[0-9]+ ]] && (( BASH_REMATCH[1] == 0 && BASH_REMATCH[2] < 3 )); then
  finding note quickshell-version "Quickshell ${BASH_REMATCH[0]} is older than 0.3.0, the version the shell is made on; expect differences" ""
  printf 'note     Quickshell %s is older than 0.3.0, the version the shell is made on; expect differences\n' "${BASH_REMATCH[0]}"
fi
# Quickshell uses Qt's private API, so it must be built against the installed Qt
# (else "likely to cause crashes" at every start). Built-on version from its
# binary (QT_VERSION_STR), installed from libQt6Core's file name. A warning only.
# BUCHHWIN_QT6_CORE names another library (tests).
qs_bin=""
command -v quickshell >/dev/null 2>&1 && qs_bin=$(readlink -f "$(command -v quickshell)" 2>/dev/null)
if [[ -f $qs_bin ]]; then
  # One version string or none: several leave it unsaid rather than guessed.
  qs_built=""
  while IFS= read -r found; do
    [[ -z $qs_built || $qs_built == "$found" ]] && qs_built=$found || { qs_built=many; break; }
  done < <(LC_ALL=C grep -aoP '\x00\K6\.[0-9]{1,2}\.[0-9]{1,2}(?=\x00)' "$qs_bin" 2>/dev/null)
  qt_core=${BUCHHWIN_QT6_CORE:-$(ldd "$qs_bin" 2>/dev/null | grep -o '/[^ ]*libQt6Core\.so[^ ]*' | head -n 1)}
  qt_now=""
  [[ -n $qt_core ]] && [[ $(readlink -f "$qt_core" 2>/dev/null) =~ libQt6Core\.so\.(6\.[0-9]+\.[0-9]+)$ ]] && qt_now=${BASH_REMATCH[1]}
  if [[ $qs_built =~ ^6\.[0-9]+\.[0-9]+$ && -n $qt_now && $qs_built != "$qt_now" ]]; then
    case $distro in
      arch) qs_fix="pkgctl repo clone --protocol=https quickshell && cd quickshell && makepkg -si" ;;
      *) qs_fix="" ;;
    esac
    finding warn quickshell-qt "Quickshell is built for Qt $qs_built, but Qt $qt_now is installed: rebuild it before the shell restarts, or it may crash" "$qs_fix"
    printf 'warn     Quickshell is built for Qt %s, but Qt %s is installed: rebuild it before the shell restarts, or it may crash%s\n' \
      "$qs_built" "$qt_now" "${qs_fix:+ ($qs_fix)}"
  fi
fi
# Citrix still running from before its update talks to replaced daemons and
# stays white: a replaced binary reads "(deleted)" in its exe link. This user's
# processes only; BUCHHWIN_PROC_DIR for tests. A warning only. One find, a dot
# per such process, rather than a readlink per process.
proc_dir=${BUCHHWIN_PROC_DIR:-/proc}
citrix_dots=$(find "$proc_dir"/[0-9]*/exe -maxdepth 0 -lname '/opt/Citrix/ICAClient/* (deleted)' -printf . 2>/dev/null) || true
citrix_stale=${#citrix_dots}
if (( citrix_stale > 0 )); then
  citrix_fix="pkill -u \"\$USER\" -f '^/opt/Citrix/ICAClient/' && $project_dir/scripts/citrix-locks.py"
  finding warn citrix-updated "Citrix Workspace runs from before its update ($citrix_stale processes): end it and start it again, or its window stays white" "$citrix_fix"
  printf 'warn     Citrix Workspace runs from before its update (%s processes): end it and start it again, or its window stays white (%s)\n' \
    "$citrix_stale" "$citrix_fix"
fi
# Which allocator quickshell links, so which of start-shell.sh's arena settings it
# reads. Captured first, then searched. The report's alone, as are the versions.
qs_path=$(command -v quickshell 2>/dev/null) || qs_path=""
if (( ! json )) && [[ -n $qs_path ]] && command -v readelf >/dev/null 2>&1; then
  qs_needed=$(readelf -d "$qs_path" 2>/dev/null) || qs_needed=""
  if [[ $qs_needed == *"NEEDED"*"libjemalloc"* ]]; then
    printf 'ok       quickshell allocates with jemalloc (start-shell.sh sets MALLOC_CONF)\n'
  elif [[ $qs_needed == *"NEEDED"* ]]; then
    printf 'ok       quickshell allocates with glibc malloc (start-shell.sh sets MALLOC_ARENA_MAX)\n'
  fi
fi
if (( ! json )); then
  alacritty --version 2>/dev/null || true
  zsh --version 2>/dev/null || true
fi

heading "Protected user configuration"
for config_path in \
  "$HOME/.config/hypr" \
  "$HOME/.config/quickshell" \
  "$HOME/.config/alacritty" \
  "$HOME/.zshrc"; do
  if [[ -e "$config_path" ]]; then
    printf 'present  %s\n' "$config_path"
  else
    printf 'absent   %s\n' "$config_path"
  fi
done

heading "Shell backends"
# notify-send: the battery warnings, a timer's end, VPN failures and update notices.
backends=(brightnessctl wpctl playerctl nmcli udevadm plocate jq swaylock curl notify-send)
[[ -n $package_tool ]] && backends+=("$package_tool")
backends+=(flatpak)
for command_name in "${backends[@]}"; do
  if command -v "$command_name" >/dev/null 2>&1; then
    printf 'ok       %s\n' "$command_name"
  else
    # No package list installs Flatpak: the Flatpak updates are an extra.
    level=""
    [[ $command_name == flatpak ]] && level=optional
    missing "$command_name" "$command_name (some shell features stay unavailable; $(distro_install_hint "$distro" "$(package_of "$command_name")"))" ${level:+"$level"}
  fi
done
# checkupdates stops at once without fakeroot, which pacman-contrib only
# suggests (install/packages/arch.sh installs it on its own).
if [[ $package_tool == checkupdates ]] && command -v checkupdates >/dev/null 2>&1; then
  if command -v fakeroot >/dev/null 2>&1; then
    printf 'ok       fakeroot (checkupdates)\n'
  else
    missing fakeroot "fakeroot (the update check does not run without it; $(distro_install_hint "$distro" fakeroot))"
  fi
fi
# Hyprland shows its dialogs (and a startup notice when missing) with these.
if command -v hyprland-dialog >/dev/null 2>&1; then
  printf 'ok       hyprland-guiutils\n'
else
  missing hyprland-guiutils "hyprland-guiutils (Hyprland dialogs and startup notice; $(distro_install_hint "$distro" hyprland-guiutils))"
fi
# A default app without a launcher of its own starts through gtk-launch
# (scripts/launch-default.sh); without it the key silently does nothing.
if command -v gtk-launch >/dev/null 2>&1; then
  printf 'ok       gtk-launch\n'
else
  missing gtk-launch "gtk-launch (default apps without a launcher of their own do nothing; $(distro_install_hint "$distro" "$(package_for gtk3 gtk3)"))"
fi
# The QML modules the calendar backend imports (services/calendar/
# CalendarBackend.qml): PIM calendars (kdepim-addons), the Plasma calendar
# (plasma-workspace), KItemModels and Akonadi. Loaded on demand, so a missing one
# costs the calendar alone. A module may go by two names, the newer first.
while IFS='|' read -r modules label package; do
  module=${modules%%,*}
  found=""
  IFS=',' read -ra names <<<"$modules"
  for name in "${names[@]}"; do [[ -d $qt6_dir/qml/$name ]] && { found=$name; break; }; done
  if [[ -n $found ]]; then
    printf 'ok       %s QML module (%s)\n' "$label" "${found//\//.}"
  else
    missing "qml:${module//\//.}" "$label QML module ${module//\//.} (no calendar events without it; $(distro_install_hint "$distro" "$package"))"
  fi
done <<MODULES
org/kde/CalendarEventsPlugin,org/kde/plasma/PimCalendars|KDE PIM calendar|kdepim-addons
org/kde/plasma/workspace/calendar|Plasma calendar|$(package_for plasma-workspace plasma-workspace)
org/kde/kitemmodels|KItemModels|$(package_for kitemmodels kf6-kitemmodels)
org/kde/akonadi|Akonadi|$(package_for merkuro akonadi-server)
MODULES
# The events come from a plugin of the same package; without it they stay empty.
if [[ -r $qt6_dir/plugins/plasmacalendarplugins/pimevents.so ]]; then
  printf 'ok       KDE calendar plugin (pimevents)\n'
else
  missing calendar-plugin "KDE calendar plugin pimevents (dashboard events stay empty; $(distro_install_hint "$distro" kdepim-addons))"
fi
# Akonadi's resources (the local calendar, Google, CalDAV, iCal): Fedora's merkuro
# does not pull them in, and Akonadi then runs with no calendar at all.
share_dir=${BUCHHWIN_SHARE_DIR:-/usr/share}
if [[ -r $share_dir/akonadi/agents/icalresource.desktop ]]; then
  printf 'ok       Akonadi calendar resources (kdepim-runtime)\n'
else
  missing akonadi-resources "Akonadi calendar resources (no calendar to show or set up; $(distro_install_hint "$distro" kdepim-runtime))"
fi
# Writing events (scripts/calendar-helper.py) goes through the Akonadi Python
# bindings (Fedora: python3-akonadi-server and python3-akonadi-calendar) or,
# where they are not packaged (Arch), the native bridge it builds when first
# needed (scripts/akonadi-bridge.sh: g++ and the Akonadi headers). Not built here.
include_dir=${BUCHHWIN_INCLUDE_DIR:-/usr/include}
if python3 -c 'import AkonadiCore' >/dev/null 2>&1; then
  printf 'ok       Akonadi Python bindings (writing calendar events)\n'
elif [[ $distro == fedora ]]; then
  missing akonadi-python "Akonadi Python bindings (writing events unavailable; $(distro_install_hint fedora "python3-akonadi-server python3-akonadi-calendar"))"
elif command -v g++ >/dev/null 2>&1 && [[ -r $include_dir/KPim6/AkonadiCore/akonadi_version.h ]]; then
  printf 'ok       Akonadi bridge (writing calendar events; built when first needed)\n'
else
  missing akonadi-bridge "Akonadi bridge (writing events unavailable: it is built with g++ against the Akonadi headers; $(distro_install_hint "$distro" "gcc akonadi"))"
fi
# The X11 pointer plugin (scripts/hypr-plugin.sh, hypr/plugins/xcursor-scale):
# built at login against the installed Hyprland while Sharp X11 is on. Without
# a compiler, pkg-config or Hyprland's headers X11 pointers (Citrix) stay
# oversized on a scaled screen. Not built here.
if command -v g++ >/dev/null 2>&1 && command -v pkg-config >/dev/null 2>&1 \
   && [[ -r $include_dir/hyprland/src/version.h ]]; then
  printf 'ok       X11 pointer plugin (built at login while Sharp X11 is on)\n'
else
  missing hypr-plugin "X11 pointer plugin (with Sharp X11 the X11 pointers stay oversized: it is built with g++ against the Hyprland headers; $(distro_install_hint "$distro" "$(package_for "gcc pkgconf" "gcc-c++ hyprland-devel")"))"
fi
# From the bus's list: `busctl status` would start the daemon. A bus that does not
# answer (a container) says nothing.
system_bus=$(busctl --system --auto-start=no --no-pager list 2>/dev/null) || system_bus=""
if [[ -z $system_bus ]]; then
  printf 'skip     the system bus did not answer: power profiles, NetworkManager and BlueZ not checked\n'
else
  # An activatable name counts: the shell's first call starts the daemon (tuned's
  # on Fedora).
  if awk '$1 == "net.hadess.PowerProfiles" { found = 1 } END { exit !found }' <<<"$system_bus"; then
    printf 'ok       power profiles D-Bus service\n'
  else
    missing power-profiles "power profiles D-Bus service (profile controls hidden; $(distro_install_hint "$distro" "$(package_for power-profiles-daemon tuned-ppd)"))"
  fi
  # NetworkManager and BlueZ must run: nothing enables them, and their panels stay
  # empty without a word.
  running_on_bus() { awk -v name="$1" '$1 == name && $2 ~ /^[0-9]+$/ { found = 1 } END { exit !found }' <<<"$system_bus"; }
  if running_on_bus org.freedesktop.NetworkManager; then
    printf 'ok       NetworkManager\n'
  else
    missing networkmanager "NetworkManager is not running (the network panels stay empty; sudo systemctl enable --now NetworkManager)"
  fi
  if running_on_bus org.bluez; then
    printf 'ok       BlueZ\n'
  else
    missing bluez "BlueZ is not running (no Bluetooth; $(distro_install_hint "$distro" bluez), then sudo systemctl enable --now bluetooth)"
  fi
fi

heading "Session integration"
portal_conf="${XDG_CONFIG_HOME:-$HOME/.config}/xdg-desktop-portal/buchhwin-shell-portals.conf"
if [[ -r "$portal_conf" ]] && grep -q 'Secret=kwallet' "$portal_conf"; then
  printf 'ok       portal routing (KWallet secrets): %s\n' "$portal_conf"
else
  missing portal-routing "portal routing: $portal_conf (run install/install.sh --apply)"
fi
# Fedora activates it through a D-Bus service file; a kwalletd6 that registers
# the name itself ships only the portal file.
if [[ -r /usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.kwallet.service \
      || -r /usr/share/xdg-desktop-portal/portals/kwallet.portal ]]; then
  printf 'ok       KWallet secret portal backend\n'
else
  missing kwallet-portal "KWallet secret portal backend ($(distro_install_hint "$distro" "$(package_for kwallet kf6-kwallet)"))"
fi
# Screenshots, screen sharing and global shortcuts go to Hyprland's portal
# (buchhwin-shell-portals.conf); session-init.sh starts it.
if [[ -r $share_dir/xdg-desktop-portal/portals/hyprland.portal ]]; then
  printf 'ok       Hyprland portal backend\n'
else
  missing hyprland-portal "Hyprland portal backend (no screen sharing or portal screenshots; $(distro_install_hint "$distro" xdg-desktop-portal-hyprland))"
fi

heading "Session terminal"
# Terminal extras, and xclip, which the clipboard bridge needs to read X11 copies.
for extra in cmatrix cava xclip; do
  if command -v "$extra" >/dev/null 2>&1; then
    printf 'ok       %s: %s\n' "$extra" "$(command -v "$extra")"
  else
    # The terminal extras are left out by --minimal; xclip is part of every install.
    level=optional
    [[ $extra == xclip ]] && level=""
    missing "$extra" "$extra (optional; $(distro_install_hint "$distro" "$extra"))" ${level:+"$level"}
  fi
done
# A timer's alarm plays the freedesktop theme through pw-play: a note, not a miss.
if [[ ! -r /usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga ]]; then
  printf 'note     no freedesktop sound theme, so a timer'"'"'s alarm stays silent (%s)\n' \
    "$(distro_install_hint "$distro" sound-theme-freedesktop)"
fi

# The launcher's conversions use qalc, the screenshots' text mode tesseract with
# English or German data (Arch brings only "osd"). Optional.
heading "Launcher and screenshots (optional)"
if command -v qalc >/dev/null 2>&1; then
  printf 'ok       qalc: %s\n' "$(command -v qalc)"
else
  missing qalc "qalc (conversions in the launcher; $(distro_install_hint "$distro" "$(package_for libqalculate libqalculate)"))" optional
fi
ocr_data=$(package_for "tesseract-data-eng tesseract-data-deu" "tesseract-langpack-eng tesseract-langpack-deu")
if ! command -v tesseract >/dev/null 2>&1; then
  missing tesseract "tesseract (text from the screen; $(distro_install_hint "$distro" "$(package_for tesseract tesseract) $ocr_data"))" optional
elif tesseract_langs=$(tesseract --list-langs 2>/dev/null) && grep -qxE 'eng|deu' <<<"$tesseract_langs"; then
  printf 'ok       tesseract: %s\n' "$(command -v tesseract)"
else
  missing tesseract-data "tesseract's English or German data (text from the screen; $(distro_install_hint "$distro" "$ocr_data"))" optional
fi

# The launcher's file search asks plocate's index. On btrfs /home is usually its
# own subvolume, which updatedb takes for a bind mount: with PRUNE_BIND_MOUNTS
# "yes" (Arch) $HOME is never indexed. Said, not changed; .snapshots belongs in
# PRUNENAMES too, or updatedb walks every snapshot.
if command -v plocate >/dev/null 2>&1; then
  # -c prints the count and exits 1 when it is 0; -l 1 stops at the first match
  # (counting all of $HOME took a second).
  home_entries=$(plocate -c -l 1 -- "$HOME/" 2>/dev/null) || true
  if [[ $home_entries == 0 ]]; then
    heading "Launcher file search"
    printf 'note     plocate has nothing under %s, so the launcher finds no files\n' "$HOME"
    updatedb_conf=/etc/updatedb.conf
    home_fs=$(findmnt -no FSTYPE --target "$HOME" 2>/dev/null) || home_fs=""
    if [[ -r $updatedb_conf ]] && grep -qE '^[[:space:]]*PRUNE_BIND_MOUNTS[[:space:]]*=[[:space:]]*"?(yes|1)"?' "$updatedb_conf" \
        && [[ $home_fs == btrfs ]]; then
      finding note plocate-home "plocate has nothing under $HOME, so the launcher finds no files: $HOME is a btrfs subvolume, which updatedb skips as a bind mount" \
        "sudo sed -i -e 's/^PRUNE_BIND_MOUNTS *= *.*/PRUNE_BIND_MOUNTS = \"no\"/' -e '/^PRUNENAMES/{/\\.snapshots/!s/\"\$/ .snapshots\"/}' $updatedb_conf && sudo systemctl start plocate-updatedb.service"
      printf '         (%s is a btrfs subvolume, which updatedb skips as a bind mount):\n' "$HOME"
      printf "         sudo sed -i -e 's/^PRUNE_BIND_MOUNTS *= *.*/PRUNE_BIND_MOUNTS = \"no\"/' -e '/^PRUNENAMES/{/\\.snapshots/!s/\"\$/ .snapshots\"/}' %s\n" "$updatedb_conf"
      printf '         sudo systemctl start plocate-updatedb.service\n'
    else
      finding note plocate-home "plocate has nothing under $HOME, so the launcher finds no files (the index may be new or empty)" \
        "sudo systemctl start plocate-updatedb.service"
      printf '         (the index may be new or empty): sudo systemctl start plocate-updatedb.service\n'
    fi
  fi
fi

# A user icon folder (Brave's web apps) without a current icon-theme.cache makes
# Qt probe every theme directory per icon (tens of thousands of failed checks on
# the first launcher open). The cache is the user's file: said, not written.
# Bash only: the test runs this with a PATH of stand-ins.
icon_dirs=()
for theme_dir in "${XDG_DATA_HOME:-$HOME/.local/share}"/icons/*/; do
  theme_dir=${theme_dir%/}
  compgen -G "$theme_dir/*/*/*.png" >/dev/null || compgen -G "$theme_dir/*/*/*.svg" >/dev/null || continue
  cache=$theme_dir/icon-theme.cache
  for sub in "$theme_dir"/*/ "$theme_dir"/*/*/; do
    [[ -d $sub ]] || continue
    if [[ ! -e $cache || $sub -nt $cache ]]; then icon_dirs+=("$theme_dir"); break; fi
  done
done
if (( ${#icon_dirs[@]} )); then
  heading "Icons"
  for theme_dir in "${icon_dirs[@]}"; do
    finding note icon-cache "$theme_dir has icons but no current icon-theme.cache, so the first lookup of each icon checks every folder of the theme" \
      "gtk-update-icon-cache -f -t $theme_dir"
    printf 'note     %s has icons but no current icon-theme.cache, so the first lookup of each icon checks every folder of the theme:\n' "$theme_dir"
    printf '         gtk-update-icon-cache -f -t %s\n' "$theme_dir"
  done
fi

# A machine setting, said rather than changed: with transparent huge pages
# `always` the shell holds about twice its memory; `madvise` is the usual setting.
thp=/sys/kernel/mm/transparent_hugepage/enabled
if [[ -r $thp ]] && grep -q '\[always\]' "$thp"; then
  heading "Memory"
  finding note thp 'transparent huge pages are "always"; "madvise" halves the shell'"'"'s memory' "echo madvise | sudo tee $thp"
  printf 'note     transparent huge pages are "always"; "madvise" halves the shell'"'"'s memory:\n'
  printf '         echo madvise | sudo tee %s\n' "$thp"
fi

if (( json )); then printf '{"kind":"result","status":%d}\n' "$status" >&3; fi
exit "$status"
