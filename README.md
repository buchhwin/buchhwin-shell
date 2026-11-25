<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/banner-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset=".github/assets/banner-light.svg">
    <img alt="buchhwin-shell" src=".github/assets/banner-dark.svg" width="820">
  </picture>
</p>

<p align="center">
  A complete desktop on Hyprland and Quickshell, built on the KDE services already on your machine.
</p>

<p align="center">
  <a href="https://github.com/buchhwin/buchhwin-shell/actions/workflows/test.yml"><img alt="tests" src="https://github.com/buchhwin/buchhwin-shell/actions/workflows/test.yml/badge.svg"></a>
  <img alt="Hyprland 0.57+" src="https://img.shields.io/badge/Hyprland-0.57%2B-58e1ff">
  <img alt="Quickshell 0.3" src="https://img.shields.io/badge/Quickshell-0.3-5fafff">
  <img alt="Arch, Fedora" src="https://img.shields.io/badge/Arch%20%C2%B7%20Fedora-supported-afd7ff">
  <a href="LICENSE"><img alt="MIT" src="https://img.shields.io/badge/license-MIT-lightgrey"></a>
</p>

<!-- SCREENSHOTS: add pictures here, e.g. <p align="center"><img src=".github/assets/NAME.png" width="820"></p> -->

## What it is

buchhwin-shell turns Hyprland into a full desktop session: a notch or a bar at the
top, panels for apps, settings and notifications, its own lock and login screens, and
one Settings window for all of it. It does not bring a second stack. Wi-Fi, sound,
Bluetooth, calendars and passwords come from NetworkManager, PipeWire, BlueZ, Akonadi
and KWallet, so Plasma keeps working next to it.

## Features

**Desktop**
- Three shapes: a notch that opens on hover, a bar on any edge, or no bar at all.
  Free-floating widgets on the desktop.
- A dock with pinned and running apps that hides when a window touches it, or a
  taskbar along the whole edge with a start menu.
- One layout editor for widgets, bar and notch, with snapping and a layout per monitor.
- Overview of workspaces and windows, Alt+Tab, minimized windows, a drop-down terminal,
  a hot corner.

**Panels**
- Launcher: apps, open windows, recent files, VS Code folders, file search, commands,
  settings, calculator, unit and currency conversion, emoji, web search, `$` to run a command.
- Control center, dashboard (weather, calendar, world clock, notes), notification center,
  clipboard history with pinned entries.

**Notifications and focus**
- Do Not Disturb, and no popups while you share your screen.
- Focus hides the desktop widgets and keeps notifications quiet, with an optional end
  ("Focus: 25 minutes" in the launcher, or `buchhwin focus start 25m`).

**Lock and login**
- Its own lock screen with fingerprint and security key (FIDO2) support.
- An SDDM login theme in the same style.

**System**
- Settings for network (Wi-Fi, hotspot, VPN, WireGuard), Bluetooth, displays, audio per app,
  input, power and battery, default apps and updates (system packages and Flatpaks; on Arch
  also the Arch news and `.pacnew` files).
- Calendar events from the KDE calendars and published ICS links, with a *Join* button
  for Teams, Meet, Zoom and Webex links.
- Screenshots, text from the screen (tesseract), a color picker, night light, zoom and
  color filters.

**Profiles**
- A profile keeps a whole setup. Three are built in: *Default*, *buchhwin* and *Nothing*
  (black and white, with dot-matrix digits).

## Requirements

- **Arch Linux** or **Fedora 44**. Derivatives such as EndeavourOS or CachyOS work with
  `--distro arch`.
- **Hyprland 0.57 or newer.** The session runs `hypr/hyprland.lua`.
- **Quickshell 0.3**, the version the shell is made on (Fedora's own package is a 0.2.1 snapshot).

The installer brings all packages, so a fresh system is fine - a minimal one needs only
`git` first (`sudo dnf install git`, `sudo pacman -S git`).

## Install

One line. It clones the shell and installs what it needs: packages, fonts, the session
and the lock screen. It runs as you and asks for `sudo` only where it has to.

```sh
git clone https://github.com/buchhwin/buchhwin-shell.git && cd buchhwin-shell && ./install/bootstrap.sh --apply
```

Then log out, pick **buchhwin-shell** on the login screen, and you're in. A system without
a login screen (a minimal install that boots to a console) gets SDDM with the shell's login
theme and boots to it from then on (`graphical.target`); the installer says so. A login screen
in use stays.

> [!TIP]
> On Arch, update the system first with `sudo pacman -Syu`. Run the line without
> `--apply` to see every command before anything changes.

| Distribution | Notes |
| --- | --- |
| **Arch Linux** | Everything from the official repositories, Brave from the AUR (`brave-bin`, through paru or yay). Bluetooth needs `sudo systemctl enable --now bluetooth` once. |
| **Fedora 44** | Hyprland from a Copr (`sachesi/hyprland`), Brave from its own RPM repository, Quickshell from Fedora. |

<details>
<summary><b>Options</b></summary>

<br>

| Flag | |
| --- | --- |
| `--minimal` | only what the shell needs: no fingerprint, phone, calendar writing or apps |
| `--skip-apps` | no browser, file manager or media apps |
| `--skip-fonts` | leave fonts alone: no font packages, no Nerd Fonts download |
| `--distro NAME` | `arch` or `fedora` instead of detecting it |

Re-running is safe. The default apps it sets (Brave, Dolphin, Alacritty, VLC, Okular,
Gwenview, Ark) apply to this session only, where you have not chosen one yourself; Plasma
keeps its own. The keyboard layout is the system's (`localectl`) until you pick one in
Settings › Input.

</details>

<details>
<summary><b>Step by step, login theme</b></summary>

<br>

Look first. None of these change anything:

```sh
./scripts/doctor.sh          # what this machine has and what it is missing
./install/install.sh         # dry run: every file the user step would link
```

Then install. The user step only creates symlinks into `~/.local` and `~/.config` and
backs up anything it replaces. The root step installs the session entry and the lock
screen's PAM files:

```sh
./install/install.sh --apply
sudo ./install/system-install.sh
```

Login screen theme (SDDM):

```sh
sudo ./install/system-install.sh --sddm-theme              # wallpaper from your settings
sudo ./install/system-install.sh --sddm-theme --use-sddm   # also make SDDM the display manager
sudo ./install/system-install.sh --sddm-theme-remove       # undo
```

</details>

## Update

Settings › Updates › *The shell*, or from the clone:

```sh
git pull --ff-only && ./install/install.sh --apply
```

When the update notice names new packages or changed system files, run the command it
gives (`./install/bootstrap.sh --apply` or `sudo ./install/system-install.sh`).

## Uninstall

Log out of the session first (pick Plasma at the login screen), then from the clone:

```sh
# the login theme, if you installed it (and --fingerprint-lid-remove / --logind-lid-remove if you used those)
sudo ./install/system-install.sh --sddm-theme-remove
# the session entry and the lock screen's PAM files
sudo rm -f /usr/local/bin/buchhwin-shell-session /usr/share/wayland-sessions/buchhwin-shell.desktop \
  /etc/pam.d/buchhwin-lock /etc/pam.d/buchhwin-lock-password /etc/pam.d/buchhwin-lock-key
# the links install.sh made
find ~/.config ~/.local -type l -lname '*buchhwin-shell*' -print -delete
# optional: settings, logs and cache
rm -rf ~/.config/buchhwin-shell ~/.local/state/buchhwin-shell ~/.cache/buchhwin-shell
```

Files `install.sh` replaced are still beside their place as `NAME.backup-<time>`. The
packages stay installed; remove them with your package manager if you no longer need them.

## Keys

| Key | |
| --- | --- |
| `Super` `D` | Launcher (`>` commands · `/` files · `@` settings · `=` calculator · `:` emoji · `?` web · `$` run) |
| `Super` `Enter` · `B` · `E` | Terminal · browser · file manager |
| `Super` `O` · `K` · `N` | Control center · dashboard · notifications |
| `Super` `I` | Settings |
| `Super` `W` · `Alt` `Tab` | Overview · window switcher |
| `Super` `V` · `.` | Clipboard history · emoji |
| `Super` `S` · `Shift` `S` · `Alt` `S` | Screenshot of a region · the screen · a window |
| `Super` `Space` | Start menu (with the taskbar) |
| `Super` `P` | Profiles |
| `Super` `Alt` `E` | Layout editor |
| `Super` `L` · `M` | Lock · session menu |
| `Super` `1`…`9` · `Shift` `1`…`9` | Go to workspace · move the window there |
| `Super` `Q` · `F` · `C` | Close · fullscreen · floating |
| `Super` `Esc` | Pass every key to the window (Citrix, a VM) until `Super` `Esc` again |
| `Super` `F1` | **All shortcuts, searchable** |

Every key can be changed in Settings › Shortcuts. Touchpad: three fingers sideways switch
workspaces, up opens the overview, down closes a panel; a pinch opens the launcher.

## Troubleshooting

- `./scripts/doctor.sh` lists what the machine is missing, with the command to install it.
- Inside the session, `~/.local/share/buchhwin-shell/scripts/session-check.sh` checks the
  session without changing anything. Settings › About › *Health* runs the same checks.
- `Super` `Ctrl` `R` restarts the shell.
- Locked out? Switch to a TTY (`Ctrl` `Alt` `F3`), log in and run
  `systemctl --user restart buchhwin-shell-lock`.
- Settings live in `~/.config/buchhwin-shell/`, the log in
  `~/.local/state/buchhwin-shell/quickshell.log`. Attach that log to an issue, not
  Quickshell's own debug logs: they hold window titles, network names and device addresses.

<details>
<summary><b>Development</b></summary>

<br>

```sh
./scripts/test.sh             # static checks and QML/JS/Python/shell tests
./scripts/test.sh --session   # plus smoke tests in a nested Hyprland (opens a window)
./scripts/nested-session.sh start   # a disposable nested session with a sandboxed config
```

Never commit coordinates, tokens, account data or copied user configuration. Keep local
values in `config/local/` or `config/private/`, which are both ignored. `scripts/test.sh`
checks for this.

</details>

## License

MIT. See [LICENSE](LICENSE).
