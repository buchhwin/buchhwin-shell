# shellcheck shell=bash
# Packages for Fedora, sourced by install/bootstrap.sh after the distribution
# was detected (install/lib/distro.sh). install/packages/arch.sh defines the
# same names for Arch Linux.

# Each list below carries its own shellcheck directive; one above the first
# command would cover the whole file, hence this no-op first.
:

# `dnf copr` and `dnf config-manager` live here, and step 2 needs both.
# shellcheck disable=SC2034 # read by install/bootstrap.sh
bootstrap_packages=(dnf5-plugins)

# Hyprland is not in Fedora's repositories; Quickshell is. Brave ships its own
# repository (native build rather than the Flatpak).
# shellcheck disable=SC2034 # read by install/bootstrap.sh
repos=(sachesi/hyprland)
# shellcheck disable=SC2034 # read by install/bootstrap.sh
brave_repofile="https://brave-browser-rpm-release.s3.brave.com/brave-browser.repo"

# The portal the session routes screenshots, screen sharing and shortcuts to
# (session/xdg-desktop-portal/), as Arch's core has it: not left to a weak
# dependency of the Copr's Hyprland.
# shellcheck disable=SC2034 # read by install/bootstrap.sh
core=(hyprland quickshell xdg-desktop-portal-hyprland)

# shellcheck disable=SC2034 # read by install/bootstrap.sh
packages=(
  # the terminal and the shell the completion is for (shell-completion/)
  alacritty zsh
  # the backends the shell drives
  brightnessctl wireplumber pipewire-utils playerctl NetworkManager
  # the alarm clock a timer rings with (pw-play)
  sound-theme-freedesktop
  plocate jq curl grim slurp swappy wl-clipboard cliphist
  # xclip: reads what an X11 program (Citrix) copied, for the clipboard
  # bridge (scripts/x11-clipboard-bridge.py)
  xclip
  swaylock swayidle kdialog udisks2 wireguard-tools
  # notify-send: the battery warnings, a timer's end, VPN failures and update
  # notices
  libnotify
  # the Bluetooth daemon
  bluez
  # nm-applet is the session's only NetworkManager secret agent - without it
  # no VPN or saved-secret password is asked for - and plasma-nm the dialog
  # an enterprise (802.1X) network is set up in (kcm_networkmanagement)
  network-manager-applet plasma-nm
  # WebP wallpapers (the picker offers them; Qt reads them through this),
  # the Notification portal the session's portals.conf names (gtk), and the
  # user directories the wallpaper folder uses
  qt6-qtimageformats xdg-desktop-portal-gtk xdg-user-dirs
  # setpriv: the shell's long-running helpers die with it (--pdeathsig); util-linux
  # requires util-linux-core, so setpriv is there whichever carries it.
  util-linux
  # the helper scripts in scripts/ are Python
  python3-dbus python3-gobject python3-pillow
  # KDE pieces the session reuses instead of carrying its own; pam-kwallet
  # opens the wallet at the login (scripts/session-init.sh hands it on)
  xdg-desktop-portal-kde polkit-kde kf6-kwallet pam-kwallet
  # The calendar (services/calendar/CalendarBackend.qml) imports org.kde.akonadi
  # (akonadi-server), org.kde.plasma.PimCalendars (kdepim-addons) and
  # org.kde.plasma.workspace.calendar (plasma-workspace). kdepim-runtime holds
  # Akonadi's resources (Fedora's merkuro does not require it); merkuro is where
  # Settings > Calendar sends you to set calendars up. A missing one costs the
  # calendar alone.
  akonadi-server kdepim-addons plasma-workspace kdepim-runtime merkuro
  # the power profiles' D-Bus service (net.hadess.PowerProfiles) through tuned-ppd;
  # without it the profile controls are hidden
  tuned-ppd
  # what the font step itself needs: fc-cache/fc-list and an unpacker.
  # bsdtar is not on every Fedora, unzip is the fallback that must exist.
  fontconfig unzip
)

# Interface and monospace faces and the emoji the picker draws; the icon
# font is fetched (bootstrap.sh, step 4). --skip-fonts leaves these out.
# shellcheck disable=SC2034 # read by install/bootstrap.sh
font_packages=(rsms-inter-fonts jetbrains-mono-fonts google-noto-color-emoji-fonts)

# Features that fail quietly when missing. Installed by default because
# "everything works" is the point; --minimal leaves them out.
# shellcheck disable=SC2034 # read by install/bootstrap.sh
extras=(
  fprintd                     # fingerprint on the lock screen
  hyprland-guiutils           # Hyprland's own dialogs
  # writing calendar events (scripts/calendar-helper.py: AkonadiCore and
  # PySide6, which these two bring with the KF6 bindings they need)
  python3-akonadi-server python3-akonadi-calendar
  # the X11 pointer plugin built at login while Sharp X11 is on
  # (scripts/hypr-plugin.sh: g++ against Hyprland's headers)
  gcc-c++ hyprland-devel
  cmatrix cava                # terminal extras
)

# Without these, Super+B and Super+E point at nothing on a fresh system.
# Brave is native, from Brave's own repository, not a Flatpak.
# shellcheck disable=SC2034 # read by install/bootstrap.sh
app_packages=(brave-browser dolphin vlc okular gwenview ark)
