#!/usr/bin/env bash
# One command from a fresh Fedora or Arch Linux to a working buchhwin-shell
# session. The distribution is detected (install/lib/distro.sh)
# and decides the package manager and the list (install/packages/).
#
# The other two installers assume the packages the shell talks to are already
# there; this one puts them there first and then calls them. It is the one
# that reaches the network for packages, fonts and tools, and it is
# deliberately the loudest: a dry run prints every command it would run, in
# order, before anything happens.
#
#   install/bootstrap.sh                 dry run (default)
#   install/bootstrap.sh --apply         do it
#   install/bootstrap.sh --apply --minimal      only what the shell needs
#   install/bootstrap.sh --apply --skip-fonts   leave fonts alone (no font
#                                               packages, no Nerd Fonts)
#   install/bootstrap.sh --apply --skip-apps    no browser, no file manager
#   install/bootstrap.sh --list-packages        every package name, one per line
#   install/bootstrap.sh --distro NAME ...      fedora | arch instead of the
#                                               detected one (tests, CI)
#
# It is run as **you**, not as root. The user step installs into $HOME, and a
# $HOME owned by root is a worse problem than the one this solves; `sudo` is
# called for the steps that need it, so expect a password prompt.
#
# Re-running it is safe: dnf and pacman skip what is installed, the
# repositories are only added when missing, a default application is only
# set when nobody chose one, and a session that runs from the stable
# worktree scripts/deploy.sh keeps stays there. On Arch the package step
# first lets pacman resolve every name, then pacman asks itself.
set -euo pipefail

project_dir=$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
apply=false
minimal=false
fonts=true
apps=true
list_packages=false

while (( $# )); do
  case "$1" in
    --apply) apply=true; shift ;;
    --minimal) minimal=true; shift ;;
    --skip-fonts) fonts=false; shift ;;
    --skip-apps) apps=false; shift ;;
    --list-packages) list_packages=true; shift ;;
    --distro) export BUCHHWIN_DISTRO=${2:?--distro needs a name}; shift 2 ;;
    -h|--help) sed -n '2,30p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) printf 'Unknown option: %s\n' "$1" >&2; exit 2 ;;
  esac
done

# `--list-packages` prints and exits, so it is the one thing here that is safe
# as root - and a CI container is root. The check belongs to the run, not to
# the reading of the list.
if (( EUID == 0 )) && ! $list_packages; then
  printf 'Run this as yourself, not as root: the user step installs into $HOME.\n' >&2
  printf 'It calls sudo for the parts that need it.\n' >&2
  exit 2
fi

# shellcheck source=install/lib/distro.sh
. "$project_dir/install/lib/distro.sh"
distro=$(distro_detect) || exit 2
# bootstrap_packages, repos, brave_repofile, core, packages, font_packages,
# extras, app_packages, fetched_binaries; aur_packages and arch_provided_by
# only on Arch
aur_packages=()
font_packages=()
# shellcheck disable=SC1090
. "$project_dir/install/packages/$distro.sh"

# category:desktop-id, read off a working installation rather than guessed.
# Set through scripts/default-apps.py, which writes a session-local
# buchhwin-shell-mimeapps.list - Plasma's own defaults are untouched.
# The file manager first: it is the one a session without a choice gets
# wrong (step 7).
app_defaults=(
  "files:org.kde.dolphin.desktop"
  "browser:brave-browser.desktop"
  "terminal:Alacritty.desktop"
  "video:vlc.desktop"
  "music:vlc.desktop"
  "pdf:org.kde.okular.desktop"
  "images:org.kde.gwenview.desktop"
  "archives:org.kde.ark.desktop"
)

# Nerd Fonts Fedora does not package (Arch does; its list installs
# them, and the font step below then finds them).
# family|archive|faces|directory|sha256:
# - "FiraCode Nerd Font Propo" is what the shell asks for by name
#   (theme/Typography.qml); without it every glyph in the interface is an
#   empty box, so this is not an extra.
# - "JetBrainsMono Nerd Font" is the terminal face (Alacritty's, from the
#   account's own configuration: prompt and Fastfetch glyphs).
# Only the faces named are extracted: each archive holds a few hundred files.
# One release, pinned and checked like the fetched binaries: every program
# parses these files, and "latest" changes under the list - a release that
# renamed the faces would stop the run halfway. The sums are the ones GitHub
# publishes for the release's assets.
nerd_fonts_release="v3.5.1"
nerd_fonts_url="https://github.com/ryanoasis/nerd-fonts/releases/download/$nerd_fonts_release"
fonts_dir="${XDG_DATA_HOME:-$HOME/.local/share}/fonts"
nerd_fonts=(
  "FiraCode Nerd Font Propo|FiraCode.zip|*Propo*.ttf|FiraCode|239395baf60c89b2eaf4862b6b09db0ef95605cd3e8eef51c00345822a81a665"
  "JetBrainsMono Nerd Font|JetBrainsMono.zip|JetBrainsMonoNerdFont-*.ttf|JetBrainsMono|fab782a66f7d3019da64f6572db9fc5d3a4bcb19f9fa13e2d8a62e3693d6396e"
)

# Not a pipeline: `grep -q` exits at the first match, `fc-list` then dies of
# SIGPIPE, and with `set -o pipefail` the whole thing reports failure even
# though the font was found. The dry run claimed it had to download a font that
# was already installed.
font_present() {
  local list
  list=$(fc-list 2>/dev/null) || return 1
  grep -qi -- "$1" <<<"$list"
}

to_install=("${core[@]}" "${packages[@]}")
$fonts && to_install+=("${font_packages[@]}")
$minimal || to_install+=("${extras[@]}")
if $apps && ! $minimal; then to_install+=("${app_packages[@]}"); fi

# The list, for whoever wants to check it against the repositories without
# reading the script. Everything, regardless of --minimal, --skip-fonts and
# --skip-apps: the question "does this name exist" is about the name, not
# about this run.
if $list_packages; then
  printf '%s\n' "${bootstrap_packages[@]}" "${core[@]}" "${packages[@]}" \
    "${font_packages[@]}" "${extras[@]}" "${app_packages[@]}"
  exit 0
fi

say() { printf '\n%s\n' "$1"; }

# Step 7 for one category: the default it should have, unless it has one.
# One that is not installed is skipped and said so: Brave comes from the AUR
# on Arch (step 3b goes on without a helper or after a failed build), and
# default-apps.py refuses an id it cannot find - under set -e that ended the
# run at the browser, before the file manager was ever set (Super+E opened a
# terminal, the bug this step is for).
app_default() {
  local category=$1 desktop_id=$2 current
  # Only a choice counts (a mimeapps.list of the user's, the session's
  # terminal list): what the system's mimeinfo.cache lists first is whatever
  # registered the type - Brave for PDF documents and images on a fresh
  # Fedora - and was kept as if someone had chosen it.
  current=$("$defaults_tool" chosen "$category" 2>/dev/null || true)
  # kitty's package registers kitty-open.desktop for inode/directory, and
  # without a choice of anyone's that system default won over Dolphin
  # (mimeinfo.cache order): Super+E opened a terminal.
  # It is kitty's "open here" helper, not a file manager. default-apps.py
  # passes over it in the system's cache now; named in a mimeapps.list
  # (Plasma's), it is still no file manager for this session.
  [[ $category == files && $current == kitty-open.desktop ]] && current=""
  if [[ -n $current ]]; then
    printf '  %-9s keeps %s\n' "$category" "$current"
  elif "$defaults_tool" set "$category" "$desktop_id" >/dev/null 2>&1; then
    printf '  + %-9s %s\n' "$category" "$desktop_id"
  else
    printf '  %-9s %s is not installed; skipped\n' "$category" "$desktop_id"
  fi
}

run() {
  if $apply; then
    printf '  + %s\n' "$*"
    "$@"
  else
    printf '  %s\n' "$*"
  fi
}

$apply || printf 'Dry run. These are the steps, in order:\n'

printf 'Distribution: %s\n' "$distro"

say '1. What the package manager needs for the next step'
if (( ${#bootstrap_packages[@]} )); then
  pkg_install "$distro" "${bootstrap_packages[@]}"
else
  printf '  nothing\n'
fi

say '2. Repositories'
for repo in "${repos[@]}"; do
  repo_add "$distro" "$repo"
done
if $apps && ! $minimal; then
  case $distro in
    fedora)
      if [[ -f /etc/yum.repos.d/brave-browser.repo ]]; then
        printf '  Brave: already configured\n'
      else
        run sudo dnf config-manager addrepo --from-repofile="$brave_repofile"
      fi ;;
    arch) printf '  Brave: from the AUR, no repository (step 3b)\n' ;;
  esac
fi

say "3. Packages (${#to_install[@]} of them; already-installed ones are skipped)"
# pacman installs against the database it has; one that is days old asks for
# versions the mirrors no longer carry, and a refresh alone (-Sy) would be a
# partial upgrade. The system is brought up to date first, by you.
[[ $distro == arch ]] && printf '  (run sudo pacman -Syu first if the system was not updated today)\n'
pkg_install_safe "$distro" "${to_install[@]}"
$minimal && printf '  (--minimal: fingerprint, phone, calendar writing and the apps are left out)\n'
$fonts || printf '  (--skip-fonts: the font packages are left out)\n'
# Arch installs BlueZ without starting it: the adapter stays invisible until
# the service is enabled, which is yours to do (Fedora enables it).
if [[ $distro == arch ]] && [[ $(systemctl is-enabled bluetooth.service 2>/dev/null) != enabled ]]; then
  printf '  Bluetooth needs its service: sudo systemctl enable --now bluetooth\n'
fi

if (( ${#aur_packages[@]} )) && $apps && ! $minimal; then
  say '3b. From the AUR'
  aur_helper=""
  for candidate in paru yay; do
    command -v "$candidate" >/dev/null 2>&1 && { aur_helper=$candidate; break; }
  done
  for package in "${aur_packages[@]}"; do
    if pacman -Q "$package" >/dev/null 2>&1; then
      printf '  %s is already installed\n' "$package"
    elif [[ -n $aur_helper ]]; then
      # As you, not through sudo: an AUR helper builds as the user and asks
      # for sudo itself when it installs. A declined or failed build costs
      # that one package, not the steps after it (fonts, the shell, the
      # session entry), which set -e would otherwise skip.
      aur_status=0
      run "$aur_helper" -S --needed "$package" || aur_status=$?
      if (( aur_status )); then
        printf '  %s was not installed (%s exited %d); continuing\n' "$package" "$aur_helper" "$aur_status"
      fi
    else
      printf '  %s: no AUR helper (paru or yay) here; install it with one\n' "$package"
    fi
  done
fi

say '4. The fonts and the tools the distribution does not package'
for entry in "${nerd_fonts[@]}"; do
  IFS='|' read -r font_name archive faces font_subdir font_sum <<<"$entry"
  font_dir="$fonts_dir/$font_subdir"
  if ! $fonts; then
    printf '  %s: skipped (--skip-fonts)\n' "$font_name"
  elif font_present "$font_name"; then
    printf '  "%s" is already installed\n' "$font_name"
  elif $apply; then
    tmp=$(mktemp -d)
    trap 'rm -rf -- "$tmp"' EXIT
    printf '  + downloading %s/%s\n' "$nerd_fonts_url" "$archive"
    curl -fsSL --retry 3 --connect-timeout 15 --max-time 300 -o "$tmp/$archive" "$nerd_fonts_url/$archive"
    if [[ $(sha256sum "$tmp/$archive" | cut -d' ' -f1) != "$font_sum" ]]; then
      printf '  %s of Nerd Fonts %s does not match its checksum; not installed\n' "$archive" "$nerd_fonts_release" >&2
      exit 1
    fi
    mkdir -p -- "$font_dir"
    # The faces are not an extra (above), so a release without them stops
    # here - saying which, rather than with unzip's bare status.
    if ! unzip -o -j "$tmp/$archive" "$faces" -d "$font_dir" >/dev/null; then
      printf '  %s of Nerd Fonts %s has no %s faces; "%s" was not installed\n' \
        "$archive" "$nerd_fonts_release" "$faces" "$font_name" >&2
      exit 1
    fi
    fc-cache -f "$font_dir" >/dev/null
    font_present "$font_name" || { printf '  "%s" did not register; look in %s\n' "$font_name" "$font_dir" >&2; exit 1; }
    printf '  + installed "%s" into %s\n' "$font_name" "$font_dir"
    rm -rf -- "$tmp"
  else
    printf '  "%s": download %s/%s (Nerd Fonts %s, sha256 %s...)\n' \
      "$font_name" "$nerd_fonts_url" "$archive" "$nerd_fonts_release" "${font_sum:0:12}"
    printf '  extract the %s faces into %s and run fc-cache -f\n' "$faces" "$font_dir"
  fi
done

bin_dir="$HOME/.local/bin"
for entry in "${fetched_binaries[@]}"; do
  IFS='|' read -r binary url sum <<<"$entry"
  if command -v "$binary" >/dev/null 2>&1; then
    printf '  %s is already installed\n' "$binary"
  elif $apply; then
    tmp_bin=$(mktemp)
    printf '  + downloading %s\n' "$url"
    curl -fsSL --retry 3 --connect-timeout 15 --max-time 300 -o "$tmp_bin" "$url"
    if [[ $(sha256sum "$tmp_bin" | cut -d' ' -f1) != "$sum" ]]; then
      rm -f -- "$tmp_bin"
      printf '  %s does not match its checksum; not installed\n' "$binary" >&2
      exit 1
    fi
    install -Dm0755 "$tmp_bin" "$bin_dir/$binary"
    rm -f -- "$tmp_bin"
    printf '  + installed %s\n' "$bin_dir/$binary"
  else
    printf '  download %s into %s (sha256 %s)\n' "$binary" "$bin_dir" "${sum:0:12}..."
  fi
done

say '5. The shell itself, into your home directory'
# BUCHHWIN_BOOTSTRAP: install.sh run alone names step 6 as a step still to
# do; here it is the next one.
run env BUCHHWIN_BOOTSTRAP=1 "$project_dir/install/install.sh" --apply

say '6. The session entry, the launcher wrapper and the lock PAM services'
# The distribution this run settled on, handed through: sudo starts with a
# clean environment, and system-install.sh would detect again without a
# --distro or BUCHHWIN_DISTRO given here (an Arch derivative then reads as
# nothing it knows).
#
# A system that boots to a console (a minimal Fedora, an Arch base) had no
# login screen to choose the session in. Fedora's sddm package even enables
# itself in step 3 (its preset), while the system still boots to
# multi-user.target and SDDM's default theme (01-breeze-fedora) is not
# installed. So unless a display manager is in use - enabled, and the system
# boots to graphical.target - SDDM (an extra, so not with --minimal) becomes
# the display manager with the shell's own login theme, and the system boots
# to it (install/sddm-theme.sh --use-sddm). Another display manager is left
# alone.
system_args=()
dm_link=${BUCHHWIN_DISPLAY_MANAGER_LINK:-/etc/systemd/system/display-manager.service}
dm=""
[[ -L $dm_link || -e $dm_link ]] && dm=$(basename -- "$(readlink -- "$dm_link" 2>/dev/null || printf '%s' "$dm_link")")
boot_target=${BUCHHWIN_DEFAULT_TARGET:-$(systemctl get-default 2>/dev/null || true)}
if [[ -n $dm && $boot_target == graphical.target ]]; then
  printf '  the display manager stays %s (the login theme: sudo %s/install/system-install.sh --sddm-theme)\n' \
    "$dm" "$project_dir"
elif [[ -n $dm && $dm != sddm.service ]]; then
  printf '  the display manager stays %s; the system boots to %s (sudo systemctl set-default graphical.target)\n' \
    "$dm" "${boot_target:-?}"
elif $minimal; then
  printf '  no login screen is set up: install sddm, or start buchhwin-shell-session from a console\n'
else
  system_args=(--sddm-theme --use-sddm)
  printf '  no login screen in use: SDDM with the shell'"'"'s login theme, and the system boots to it (graphical.target)\n'
fi
run sudo env BUCHHWIN_DISTRO="$distro" "$project_dir/install/system-install.sh" "${system_args[@]}"

say '7. Default applications for this session'
if ! $apps || $minimal; then
  printf '  skipped\n'
else
  defaults_tool="$project_dir/scripts/default-apps.py"
  for entry in "${app_defaults[@]}"; do
    category=${entry%%:*}
    desktop_id=${entry#*:}
    if $apply; then
      app_default "$category" "$desktop_id"
    else
      printf '  %-9s %s (unless one was chosen)\n' "$category" "$desktop_id"
    fi
  done
fi

if $apply; then
  if (( ${#system_args[@]} )); then
    # From a console there is nothing to log out to: the login screen comes
    # with the next boot.
    printf '\nDone. Reboot, and choose **buchhwin-shell** on the login screen.\n'
  else
    printf '\nDone. Log out and choose **buchhwin-shell** from the session list.\n'
  fi
  printf 'Then, inside the session:  %s/scripts/session-check.sh\n' "$project_dir"
else
  printf '\nNothing was changed. Run %s --apply to continue.\n' "$0"
fi
