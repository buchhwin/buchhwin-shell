#!/usr/bin/env bash
set -euo pipefail

# Installs or removes the buchhwin SDDM login theme (session/sddm/buchhwin).
# Called by install/system-install.sh --sddm-theme / --sddm-theme-remove.
#
#   sddm-theme.sh install [--wallpaper PATH] [--settings FILE] [--avatar PATH]
#                         [--user NAME] [--use-sddm] [--root DIR]
#   sddm-theme.sh remove [--root DIR]
#
# install copies the theme to /usr/share/sddm/themes/buchhwin, copies the
# wallpaper into it (SDDM runs as its own user and cannot read home
# directories), writes /etc/sddm.conf.d/buchhwin-theme.conf and comments out
# other [Theme] Current= lines after backing their files up. Without
# --wallpaper it uses wallpaper.path from the user's buchhwin-shell
# settings.json (the sudo user), else the bundled gradient. --use-sddm makes
# SDDM the display manager at the next boot (Fedora 44 ships Plasma Login
# Manager). remove un-comments those lines again (a backup only stands in for
# a file that is gone) and restores the previous display manager.
# --root DIR works below DIR without systemctl (tests); otherwise root is needed.

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
theme_source="$project_dir/session/sddm/buchhwin"

action=${1:-}
[[ $action == install || $action == remove ]] || {
  printf 'Usage: %s install|remove [options]\n' "$0" >&2
  exit 2
}
shift

root=""
wallpaper=""
wallpaper_given=""
settings=""
avatar=""
user=${SUDO_USER:-}
use_sddm=false
while (( $# )); do
  case "$1" in
    --wallpaper) wallpaper=${2:?--wallpaper needs a path}; wallpaper_given=$wallpaper; shift 2 ;;
    --settings) settings=${2:?--settings needs a file}; shift 2 ;;
    --avatar) avatar=${2:?--avatar needs a path}; shift 2 ;;
    --user) user=${2:?--user needs a name}; shift 2 ;;
    --use-sddm) use_sddm=true; shift ;;
    --root) root=${2:?--root needs a directory}; shift 2 ;;
    *) printf 'Unknown option: %s\n' "$1" >&2; exit 2 ;;
  esac
done

if [[ -z $root ]] && (( EUID != 0 )); then
  printf 'Run this step as root: sudo %s/install/system-install.sh --sddm-theme\n' "$project_dir" >&2
  exit 1
fi

theme_dir="$root/usr/share/sddm/themes/buchhwin"
conf_dir="$root/etc/sddm.conf.d"
conf_file="$conf_dir/buchhwin-theme.conf"
state_dir="$root/var/lib/buchhwin-shell/sddm-theme"
faces_dir="$root/usr/share/sddm/faces"
marker='# buchhwin-shell theme:'

# Files that may set [Theme] Current= besides ours (later files win in SDDM).
other_configs() {
  local file
  for file in "$root/etc/sddm.conf" "$conf_dir"/*.conf; do
    [[ -f $file && $file != "$conf_file" ]] && printf '%s\n' "$file"
  done
  return 0
}

# Prints an active Current= line inside a [Theme] section, if any.
theme_current() {
  awk '/^[[:space:]]*\[/ { section = $0; gsub(/[[:space:]]/, "", section) }
       section == "[Theme]" && /^[[:space:]]*Current[[:space:]]*=/ { print; found = 1 }
       END { exit !found }' "$1"
}

active_display_manager() {
  local link="$root/etc/systemd/system/display-manager.service"
  [[ -L $link ]] && basename -- "$(readlink -- "$link")" || true
}

# The target the system boots into: graphical.target starts the display
# manager, multi-user.target (a minimal Fedora, an Arch base) stops at a
# console. Under --root, the link systemctl set-default makes.
default_target() {
  if [[ -n $root ]]; then
    local link="$root/etc/systemd/system/default.target"
    [[ -L $link ]] && basename -- "$(readlink -- "$link")" || true
  else
    systemctl get-default 2>/dev/null || true
  fi
}

run_systemctl() {
  if [[ -n $root ]]; then
    printf 'Would run: systemctl %s\n' "$*"
  else
    systemctl "$@"
  fi
}

# Prints FILE with the rights of the user the login screen is set up for. The
# wallpaper's path comes from that user's settings.json, which any program
# running as them can write, and this runs as root: a symlink there to
# /etc/shadow was copied, world-readable, into the theme. Read as the user, a
# path is only as good as what they could open themselves.
read_as_user() {
  if [[ -n $user && $user != "$(id -un)" ]]; then
    runuser -u "$user" -- cat -- "$1"
  else
    cat -- "$1"
  fi
}

# Root's copies of what was read as the user, removed when the run ends.
staged_files=()
trap 'rm -f -- "${staged_files[@]}"' EXIT

# What a file is by its first bytes - png, jpg, webp, avif, jxl, bmp or svg -
# or nothing. A path the user can read can still name their own secrets (a
# key, a password store) under an image's name; only an image goes into a
# world-readable theme.
# The look's ink on dark (`textDark`) in theme/Looks.js, where every look's
# palette is written down once: the entry indented as a look of TABLE is, so
# a name further in (its `template`) is none.
look_ink_of() {
  awk -v look="$1" '
    $0 ~ "^    \"?" look "\"?:[[:space:]]*[{]" { inside = 1 }
    inside && match($0, /textDark: "#[0-9a-fA-F]{6}"/) { print substr($0, RSTART + 11, 7); exit }
  ' "$project_dir/theme/Looks.js" 2>/dev/null || true
}

# That ink for the look named, the default look's for a name it does not
# know, as Looks.of answers.
look_ink() {
  local ink=""
  [[ $1 =~ ^[a-z]+$ ]] && ink=$(look_ink_of "$1")
  [[ -n $ink ]] || ink=$(look_ink_of default)
  printf '%s\n' "$ink"
}

image_kind() {
  local magic text
  magic=$(head -c 16 -- "$1" | od -An -v -tx1 | tr -d ' \n') || magic=""
  case $magic in
    89504e470d0a1a0a*) printf 'png\n'; return 0 ;;
    ffd8ff*) printf 'jpg\n'; return 0 ;;
    52494646????????57454250*) printf 'webp\n'; return 0 ;;
    ????????6674797061766966*|????????6674797061766973*) printf 'avif\n'; return 0 ;;
    ff0a*|0000000c4a584c200d0a870a*) printf 'jxl\n'; return 0 ;;
    424d*) printf 'bmp\n'; return 0 ;;
  esac
  text=$(head -c 4096 -- "$1" | tr -d '\000') || text=""
  [[ ${text,,} == *"<svg"* ]] && printf 'svg\n'
  return 0
}

install_theme() {
  [[ -r $theme_source/Main.qml ]] || { printf 'Theme sources missing: %s\n' "$theme_source" >&2; exit 1; }

  # Default wallpaper: the user's buchhwin-shell choice.
  if [[ -z $wallpaper ]]; then
    local home=""
    if [[ -z $settings && -n $user ]]; then
      home=$(getent passwd "$user" | cut -d: -f6 || true)
      [[ -n $home ]] && settings="$home/.config/buchhwin-shell/settings.json"
    fi
    if [[ -n $settings && -r $settings ]]; then
      [[ -z $home ]] && home=$(dirname -- "$(dirname -- "$(dirname -- "$settings")")")
      wallpaper=$(jq -r '.wallpaper.path // empty' "$settings" 2>/dev/null || true)
      [[ $wallpaper == "~/"* ]] && wallpaper="$home/${wallpaper#\~/}"
    fi
    if [[ -n $wallpaper && ! -r $wallpaper ]]; then
      printf 'Configured wallpaper not readable, using the bundled gradient: %s\n' "$wallpaper"
      wallpaper=""
    fi
  elif [[ ! -r $wallpaper ]]; then
    printf 'Wallpaper not readable: %s\n' "$wallpaper" >&2
    exit 1
  fi

  local extension=""
  if [[ -n $wallpaper ]]; then
    extension=${wallpaper##*.}
    extension=${extension,,}
    case "$extension" in
      jpg|jpeg|png|webp|avif|jxl|bmp|svg) ;;
      *) printf 'Unsupported wallpaper format: %s\n' "$wallpaper" >&2; exit 1 ;;
    esac
  fi

  # The wallpaper as the user can read it, into a file of root's own. A
  # configured one that fails falls back to the gradient, as an unreadable
  # one always did; one named on the command line stops the run.
  local staged=""
  if [[ -n $wallpaper ]]; then
    staged=$(mktemp)
    staged_files+=("$staged")
    local problem=""
    if ! read_as_user "$wallpaper" > "$staged" 2>/dev/null; then
      problem="not readable${user:+ by $user}"
    elif [[ -z $(image_kind "$staged") ]]; then
      problem="not an image"
    fi
    if [[ -n $problem ]]; then
      if [[ -n $wallpaper_given ]]; then
        printf 'Wallpaper %s: %s\n' "$problem" "$wallpaper" >&2
        exit 1
      fi
      printf 'Configured wallpaper %s, using the bundled gradient: %s\n' "$problem" "$wallpaper"
      wallpaper=""
    fi
  fi

  # The avatar the same way, before anything changes: named on the command
  # line by whoever runs this as root, it is still a path in someone's home
  # (a symlink there to a root-only file was copied world-readable into
  # faces/), and only a picture goes there - a mistyped path to a key would
  # have landed beside the others.
  local staged_face=""
  if [[ -n $avatar ]]; then
    [[ -n $user ]] || { printf 'Avatar needs a user (--user NAME, or run it through sudo)\n' >&2; exit 1; }
    staged_face=$(mktemp)
    staged_files+=("$staged_face")
    if ! read_as_user "$avatar" > "$staged_face" 2>/dev/null; then
      printf 'Avatar not readable by %s: %s\n' "$user" "$avatar" >&2
      exit 1
    fi
    if [[ -z $(image_kind "$staged_face") ]]; then
      printf 'Avatar is not an image: %s\n' "$avatar" >&2
      exit 1
    fi
  fi

  mkdir -p -- "$theme_dir"
  # Replace the theme files but keep nothing stale from older versions.
  find "$theme_dir" -mindepth 1 -delete
  cp -r -- "$theme_source"/. "$theme_dir"/
  chmod -R u=rwX,go=rX -- "$theme_dir"

  # theme.conf.user carries everything the login screen may differ in. The
  # values come from the user's own settings (Settings > Login Screen), which
  # this script already reads for the wallpaper - the greeter runs as another
  # user and cannot read them itself.
  local user_conf="$theme_dir/theme.conf.user"
  printf '[General]\n' > "$user_conf"
  if [[ -n $wallpaper ]]; then
    install -m0644 -- "$staged" "$theme_dir/background.$extension"
    printf 'background=background.%s\n' "$extension" >> "$user_conf"
    printf 'Copied wallpaper %s\n' "$wallpaper"
  else
    printf 'Using the bundled gradient as background.\n'
  fi
  if [[ -n $settings && -r $settings ]]; then
    local blur accent font shell_accent shell_font
    # `// empty` would swallow a real `false`, because jq's alternative
    # operator treats false like null.
    blur=$(jq -r 'if .login.blur == null then "" else (.login.blur | tostring) end' "$settings" 2>/dev/null || true)
    accent=$(jq -r '.login.accent // empty' "$settings" 2>/dev/null || true)
    font=$(jq -r '.login.font // empty' "$settings" 2>/dev/null || true)
    shell_accent=$(jq -r '.appearance.accent // empty' "$settings" 2>/dev/null || true)
    shell_font=$(jq -r '.appearance.fontFamily // empty' "$settings" 2>/dev/null || true)
    # The shell's accent as its lock screen draws it (Colors.lockAccent):
    # with the look's ink as the accent (appearance.accentInk, the Nothing
    # look) that is the look's ink, not the stored swatch, which nothing draws
    # then. "From wallpaper" needs nothing here: the shell stores the
    # wallpaper's accent as appearance.accent itself (AdaptiveService).
    if [[ $accent == "shell" && $(jq -r '.appearance.accentInk == true' "$settings" 2>/dev/null || true) == true ]]; then
      shell_accent=$(look_ink "$(jq -r '.appearance.look // "default"' "$settings" 2>/dev/null || true)")
    fi
    [[ $accent == "shell" ]] && accent=$shell_accent
    [[ $font == "shell" ]] && font=$shell_font
    [[ $blur == "true" || $blur == "false" ]] && printf 'blur=%s\n' "$blur" >> "$user_conf"
    [[ $accent =~ ^#[0-9a-fA-F]{6}$ ]] && printf 'accent="%s"\n' "$accent" >> "$user_conf"
    [[ -n $font && $font != *$'\n'* ]] && printf 'font=%s\n' "$font" >> "$user_conf"
    printf 'Applied the login screen settings from %s\n' "$settings"
  fi
  # What the lock screen was arranged to show, so the login screen can follow
  # it as far as it honestly can. The arrangement lives in layout.json beside
  # the settings; the greeter runs as another user and cannot read either.
  #
  # Only the order and the presence carry over, as a comma-string - the theme
  # is a separate QML application that cannot import the shell's components,
  # so it has the blocks it has and no grid at all. `Logic.configString` in the
  # theme splits the string back up.
  local layout_file="${settings%/settings.json}/layout.json"
  if [[ -n $settings && -r $layout_file ]]; then
    local lock_items
    lock_items=$(jq -r '[.lock.lock[]?.items[0].type] | map(select(test("^[a-z]+$"))) | join(",")' \
                   "$layout_file" 2>/dev/null || true)
    [[ -n $lock_items && $lock_items != *$'\n'* ]] && printf 'lockItems="%s"\n' "$lock_items" >> "$user_conf"
  fi
  chmod 0644 -- "$user_conf"

  mkdir -p -- "$state_dir"
  if [[ -n $staged_face ]]; then
    mkdir -p -- "$faces_dir"
    if [[ -e $faces_dir/$user.face.icon && ! -e $state_dir/face-installed ]]; then
      cp -p -- "$faces_dir/$user.face.icon" "$state_dir/$user.face.icon.backup"
    fi
    install -m0644 -- "$staged_face" "$faces_dir/$user.face.icon"
    printf '%s\n' "$user" > "$state_dir/face-installed"
    printf 'Installed avatar for %s\n' "$user"
  fi

  # Back up and disable other theme selections so ours applies.
  local file
  while IFS= read -r file; do
    theme_current "$file" >/dev/null || continue
    local backup
    backup="$state_dir/$(printf '%s' "${file#"$root"}" | tr '/' '_').backup"
    [[ -e $backup ]] || cp -p -- "$file" "$backup"
    printf '%s\n' "${file#"$root"}" >> "$state_dir/restore-list"
    sed -i "/^[[:space:]]*\[Theme\]/,/^[[:space:]]*\[/ s|^\([[:space:]]*Current[[:space:]]*=.*\)|$marker \1|" "$file"
    printf 'Disabled the theme selection in %s (backup %s)\n' "${file#"$root"}" "$backup"
  done < <(other_configs)
  [[ -f $state_dir/restore-list ]] && sort -u -o "$state_dir/restore-list" "$state_dir/restore-list"

  mkdir -p -- "$conf_dir"
  printf '# Installed by buchhwin-shell (install/system-install.sh --sddm-theme).\n[Theme]\nCurrent=buchhwin\n' > "$conf_file"
  chmod 0644 -- "$conf_file"
  printf 'Installed the SDDM theme to %s\n' "${theme_dir#"$root"}"

  local manager
  manager=$(active_display_manager)
  if $use_sddm && [[ $manager != sddm.service ]]; then
    [[ -e $state_dir/display-manager ]] || printf '%s\n' "$manager" > "$state_dir/display-manager"
    [[ -n $manager ]] && run_systemctl disable "$manager"
    run_systemctl enable sddm.service
    printf 'SDDM becomes the display manager at the next boot (was %s).\n' "${manager:-none}"
  fi
  # A display manager is only started by graphical.target: a system that
  # boots to a console (a minimal install) would never show it. Set once,
  # the target it had kept for the remove.
  local target
  target=$(default_target)
  if $use_sddm && [[ -n $target && $target != graphical.target ]]; then
    [[ -e $state_dir/default-target ]] || printf '%s\n' "$target" > "$state_dir/default-target"
    run_systemctl set-default graphical.target
    printf 'The system now starts to the login screen (graphical.target, was %s).\n' "$target"
  fi
  if ! $use_sddm && [[ $manager != sddm.service ]]; then
    printf 'Note: the active display manager is %s; the theme is only used by SDDM.\n' "${manager:-unknown}"
    printf 'Switch at the next boot with: sudo %s/install/system-install.sh --sddm-theme --use-sddm\n' "$project_dir"
  fi
}

remove_theme() {
  rm -f -- "$conf_file"
  # Only the lines install_theme commented out come back, by their marker: the
  # files may have changed since (System Settings rewrites kde_settings.conf
  # for autologin, the cursor or another theme), and copying the install-time
  # backup over them took those changes back. The backup is for a file that
  # is gone.
  if [[ -f $state_dir/restore-list ]]; then
    local file backup
    while IFS= read -r file; do
      backup="$state_dir/$(printf '%s' "$file" | tr '/' '_').backup"
      if [[ -f $root$file ]]; then
        if grep -qF -- "$marker " "$root$file"; then
          sed -i "s|^$marker ||" "$root$file"
          printf 'Restored the theme selection in %s\n' "$file"
        fi
      elif [[ -f $backup ]]; then
        cp -p -- "$backup" "$root$file"
        printf 'Restored %s from its backup\n' "$file"
      fi
    done < "$state_dir/restore-list"
  fi
  if [[ -f $state_dir/face-installed ]]; then
    local face_user
    face_user=$(<"$state_dir/face-installed")
    if [[ -f $state_dir/$face_user.face.icon.backup ]]; then
      cp -p -- "$state_dir/$face_user.face.icon.backup" "$faces_dir/$face_user.face.icon"
    else
      rm -f -- "$faces_dir/$face_user.face.icon"
    fi
    printf 'Removed the avatar of %s\n' "$face_user"
  fi
  if [[ -f $state_dir/default-target ]]; then
    local target
    target=$(<"$state_dir/default-target")
    if [[ $target =~ ^[a-z.-]+\.target$ ]]; then
      run_systemctl set-default "$target"
      printf 'The system starts to %s again from the next boot.\n' "$target"
    fi
  fi
  if [[ -f $state_dir/display-manager ]]; then
    local previous
    previous=$(<"$state_dir/display-manager")
    if [[ -n $previous ]]; then
      run_systemctl disable sddm.service
      run_systemctl enable "$previous"
      printf '%s is the display manager again from the next boot.\n' "$previous"
    fi
  fi
  rm -rf -- "$theme_dir" "$state_dir"
  printf 'Removed the buchhwin SDDM theme.\n'
}

if [[ $action == install ]]; then install_theme; else remove_theme; fi
