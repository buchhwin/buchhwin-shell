# shellcheck shell=bash
# Packages for Arch Linux, sourced by install/bootstrap.sh after the
# distribution was detected (install/lib/distro.sh). Same names as
# install/packages/fedora.sh; every package below was looked up with
# `pacman -Si` in core and extra, except aur_packages.

# Each list below carries its own shellcheck directive; one above the first
# command would cover the whole file, hence this no-op first.
:

# pacman needs nothing extra to install from its own repositories.
# shellcheck disable=SC2034 # read by install/bootstrap.sh
bootstrap_packages=()

# Everything is in extra - Hyprland, its portal and Quickshell included - so
# there is no repository to add. Brave is only in the AUR (below).
# shellcheck disable=SC2034 # read by install/bootstrap.sh
repos=()
# shellcheck disable=SC2034 # read by install/bootstrap.sh
brave_repofile=""

# shellcheck disable=SC2034 # read by install/bootstrap.sh
core=(hyprland quickshell xdg-desktop-portal-hyprland)

# shellcheck disable=SC2034 # read by install/bootstrap.sh
packages=(
  # the terminal and the shell the completion is for (shell-completion/)
  alacritty zsh
  # the backends the shell drives; pipewire-audio carries the ALSA devices
  # WirePlumber finds the sound cards through
  brightnessctl wireplumber pipewire pipewire-audio playerctl networkmanager
  # the alarm clock a timer rings with (pw-play)
  sound-theme-freedesktop
  # PulseAudio clients through PipeWire, asked for as what it provides
  # (arch_provided_by below), so a system running PulseAudio keeps it
  pipewire-pulse
  # realtime priority for PipeWire's audio threads (D-Bus activated)
  rtkit
  plocate jq curl grim slurp swappy wl-clipboard cliphist
  # xclip: reads what an X11 program (Citrix) copied, for the clipboard
  # bridge (scripts/x11-clipboard-bridge.py)
  xclip
  swaylock swayidle kdialog udisks2 wireguard-tools
  # notify-send: the battery warnings, a timer's end, VPN failures and update
  # notices (it only came in through other packages' dependencies)
  libnotify
  # the Bluetooth daemon (Arch does not enable it) and the power profiles
  # (tuned-ppd provides them as well; a system with it keeps it)
  bluez power-profiles-daemon
  # nm-applet: the session's only NetworkManager secret agent (VPN and saved
  # secrets); plasma-nm: the 802.1X setup dialog (kcm_networkmanagement)
  network-manager-applet plasma-nm
  # WebP wallpapers, the Notification portal portals.conf names (gtk), and the
  # user directories the wallpaper folder uses
  qt6-imageformats xdg-desktop-portal-gtk xdg-user-dirs
  # checkupdates for scripts/updates-check.sh; it needs fakeroot, which
  # pacman-contrib does not pull in
  pacman-contrib fakeroot
  # setpriv: the shell's long-running helpers die with it (--pdeathsig)
  util-linux
  # the helper scripts in scripts/ are Python
  python-dbus python-gobject python-pillow
  # KDE pieces the session reuses instead of carrying its own; kwallet-pam
  # opens the wallet at the SDDM login (scripts/session-init.sh hands it on)
  xdg-desktop-portal-kde polkit-kde-agent kwallet kwallet-pam
  # The calendar (services/calendar/CalendarBackend.qml) imports org.kde.akonadi
  # (akonadi via merkuro, with kdepim-runtime's resources),
  # org.kde.plasma.PimCalendars (kdepim-addons) and org.kde.plasma.workspace.calendar
  # (plasma-workspace); a missing one costs the calendar alone.
  merkuro kdepim-addons plasma-workspace
  # what the font step itself needs: fc-cache/fc-list and an unpacker
  fontconfig unzip
)

# Interface and monospace faces, both Nerd Fonts and the emoji the picker
# draws: Arch packages them all, so the font step finds the Nerd Fonts and
# fetches nothing. --skip-fonts leaves these out.
# shellcheck disable=SC2034 # read by install/bootstrap.sh
font_packages=(inter-font ttf-jetbrains-mono ttf-firacode-nerd ttf-jetbrains-mono-nerd noto-fonts-emoji)

# Asked for as the name after the bar: installed only when no installed
# package provides that already (install/lib/distro.sh, arch_needed).
# NAME|DEPENDENCY
# shellcheck disable=SC2034 # read by install/lib/distro.sh (arch_needed)
arch_provided_by=("pipewire-pulse|pulse-native-provider")

# shellcheck disable=SC2034 # read by install/bootstrap.sh
extras=(
  fprintd                     # fingerprint on the lock screen
  hyprland-guiutils           # Hyprland's own dialogs
  # writing calendar events: Arch packages no Akonadi Python bindings, so
  # scripts/calendar-helper.py builds scripts/akonadi-bridge.cpp with g++ (the
  # headers come with akonadi, merkuro's); g++ and pkg-config also build the
  # X11 pointer plugin at login while Sharp X11 is on (scripts/hypr-plugin.sh,
  # the headers come with hyprland)
  gcc pkgconf
  cmatrix cava                # terminal extras
)

# shellcheck disable=SC2034 # read by install/bootstrap.sh
app_packages=(dolphin vlc okular gwenview ark)

# Not in Arch's repositories: installed with an AUR helper (paru or yay) when
# one is there, else named with the command. Kept out of --list-packages,
# which is what CI resolves against the repositories.
# shellcheck disable=SC2034 # read by install/bootstrap.sh
aur_packages=(brave-bin)
