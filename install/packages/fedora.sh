# Packages for Fedora, sourced by install/bootstrap.sh after the distribution
# was detected (install/lib/distro.sh). install/packages/arch.sh defines the
# same names for Arch Linux.

# `dnf copr` and `dnf config-manager` live here, and step 2 needs both - so
# this cannot wait until the package step or the installer fails on its own
# first command.
bootstrap_packages=(dnf5-plugins)

# Hyprland is not in Fedora's repositories; Quickshell is. Brave ships its own
# repository, because the native build is wanted rather than the Flatpak.
repos=(sachesi/hyprland)
brave_repofile="https://brave-browser-rpm-release.s3.brave.com/brave-browser.repo"

core=(hyprland quickshell)

packages=(
  # the terminal, the shell the completion is for (shell-completion/), and
  # fastfetch, whose logo the start menu and the lock screen show
  alacritty zsh fastfetch
  # the backends the shell drives
  brightnessctl wireplumber pipewire-utils playerctl NetworkManager
  # the alarm clock a timer rings with, and the notification sounds (pw-play)
  sound-theme-freedesktop
  plocate jq curl grim slurp swappy wl-clipboard cliphist gammastep
  # xclip: reads what an X11 program (Citrix) copied, for the clipboard
  # bridge (scripts/x11-clipboard-bridge.py)
  xclip
  swaylock swayidle kdialog udisks2 wireguard-tools
  # the Bluetooth daemon
  bluez
  # nm-applet is the session's only NetworkManager secret agent - without it
  # no VPN or saved-secret password is asked for - and plasma-nm the dialog
  # an enterprise (802.1X) network is set up in (kcm_networkmanagement)
  network-manager-applet plasma-nm
  # WebP wallpapers (the picker offers them; Qt reads them through this),
  # the Notification portal the session's portals.conf names (gtk), and the
  # user directories the wallpaper folder and the start menu's places use
  qt6-qtimageformats xdg-desktop-portal-gtk xdg-user-dirs
  # setpriv: the shell's long-running helpers die with it (--pdeathsig).
  # util-linux requires util-linux-core, so setpriv is there whichever of the
  # two carries it on this release.
  util-linux
  # the helper scripts in scripts/ are Python
  python3-dbus python3-gobject python3-pillow
  # KDE pieces the session reuses instead of carrying its own
  xdg-desktop-portal-kde polkit-kde kf6-kwallet
  # The calendar (services/calendar/CalendarBackend.qml) imports
  # org.kde.akonadi (akonadi-server ships it), org.kde.plasma.PimCalendars
  # (kdepim-addons) and org.kde.plasma.workspace.calendar (plasma-workspace):
  # nothing else here pulls them in. kdepim-runtime holds Akonadi's
  # resources - the local calendar it makes on its first start, Google,
  # CalDAV - and Fedora's merkuro does not require it: without it Akonadi ran
  # with no calendar at all (round 24's Fedora VM). merkuro is where the
  # shell sends you to set calendars up (Settings > Calendar, "Open in
  # Merkuro"). Until round 24 a missing module took the whole shell down;
  # now it costs the calendar alone, and they stay here because the
  # dashboard's calendar is part of the shell, not an extra.
  akonadi-server kdepim-addons plasma-workspace kdepim-runtime merkuro
  # lspci, which Settings > About reads the graphics card from (a minimal
  # Fedora has no pciutils), and the power profiles' D-Bus service
  # (net.hadess.PowerProfiles), which Fedora's tuned provides through
  # tuned-ppd: without it the profile controls are hidden
  pciutils tuned-ppd
  # what the font step itself needs: fc-cache/fc-list and an unpacker.
  # bsdtar is not on every Fedora, unzip is the fallback that must exist.
  fontconfig unzip
)

# Interface and monospace faces and the emoji the picker draws; the icon
# font is fetched (bootstrap.sh, step 4). --skip-fonts leaves these out.
font_packages=(rsms-inter-fonts jetbrains-mono-fonts google-noto-color-emoji-fonts)

# Features that fail quietly rather than loudly when they are missing: the
# fingerprint page has nothing to enrol, the phone page stays empty. Installed by default because "everything works" is
# the point; --minimal leaves them out.
extras=(
  fprintd                     # fingerprint on the lock screen
  kde-connect                 # the phone page
  hyprland-guiutils           # Hyprland's own dialogs
  sddm                        # the login screen theme (the display manager is
                              # NOT switched; system-install.sh --use-sddm does
                              # that, on purpose and separately)
  # writing calendar events (scripts/calendar-helper.py: AkonadiCore and
  # PySide6, which these two bring with the KF6 bindings they need)
  python3-akonadi-server python3-akonadi-calendar
  cmatrix cava                # terminal extras
)

# Without these, Super+B and Super+E point at nothing on a fresh system.
# Brave is native, from Brave's own repository, not a Flatpak.
app_packages=(brave-browser dolphin vlc okular gwenview ark)

# Fetched rather than installed: nothing on Fedora.
fetched_binaries=()
