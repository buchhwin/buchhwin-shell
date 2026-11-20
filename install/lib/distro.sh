# Which distribution the installers are running on, and the package-manager
# commands that differ. Sourced, not run:
#
#   . "$project_dir/install/lib/distro.sh"
#   distro=$(distro_detect) || exit 2        # fedora | arch
#
# Supported are exactly the systems the package lists in install/packages/
# were checked against: Fedora and Arch Linux. Arch's derivatives
# (ID_LIKE=arch) are refused on purpose: they share the package names but not
# always the repositories; BUCHHWIN_DISTRO=arch is the way in.
# BUCHHWIN_DISTRO overrides the detection (CI, tests, --list-packages for the
# other system); BUCHHWIN_OS_RELEASE points at another os-release (tests). The
# running shell has the same knowledge in services/distro/DistroLogic.js.

DISTROS=(fedora arch)

# Prints the distribution, or explains on stderr and returns 1.
distro_detect() {
  if [[ -n ${BUCHHWIN_DISTRO:-} ]]; then
    distro_known "$BUCHHWIN_DISTRO" || {
      printf 'Unknown distribution %s (known: %s)\n' "$BUCHHWIN_DISTRO" "${DISTROS[*]}" >&2
      return 1
    }
    printf '%s\n' "$BUCHHWIN_DISTRO"
    return 0
  fi
  local file=${BUCHHWIN_OS_RELEASE:-/etc/os-release} ID="" VERSION_ID="" PRETTY_NAME=""
  if [[ ! -r $file ]]; then
    printf 'Cannot read %s, so the distribution is unknown.\n' "$file" >&2
    return 1
  fi
  # In a subshell: os-release is shell syntax, but it is not ours to let it
  # set anything else in the caller.
  IFS='|' read -r ID VERSION_ID PRETTY_NAME < <(
    # shellcheck disable=SC1090
    . "$file" 2>/dev/null
    printf '%s|%s|%s\n' "${ID:-}" "${VERSION_ID:-}" "${PRETTY_NAME:-}")
  case $ID in
    fedora) printf 'fedora\n' ;;
    arch) printf 'arch\n' ;;
    *)
      printf '%s is not supported (Fedora and Arch Linux are).\n' "${PRETTY_NAME:-${ID:-This system}}" >&2
      printf 'Set BUCHHWIN_DISTRO to one of: %s, if you know what you are doing.\n' "${DISTROS[*]}" >&2
      return 1 ;;
  esac
}

distro_known() {
  local known
  for known in "${DISTROS[@]}"; do [[ $1 == "$known" ]] && return 0; done
  return 1
}

# The commands below print what they would run when the caller's `run` is a
# dry run; they never call the package manager themselves. `run` comes from
# the caller (install/bootstrap.sh).

# pkg_install DISTRO PACKAGE...
pkg_install() {
  local distro=$1; shift
  case $distro in
    fedora) run sudo dnf -y install "$@" ;;
    # --needed: what is installed already is left alone, so a second run
    # reinstalls nothing. No --noconfirm: pacman lists the transaction and
    # asks, and it asks again before it removes a conflicting package.
    arch) run sudo pacman -S --needed "$@" ;;
  esac
}

# pkg_install_preview DISTRO PACKAGE...: what the install would change,
# without changing it. On Fedora dnf prints its transaction and asks anyway.
# pacman's --print resolves the list against the local database without
# root, which catches a name the repositories do not have before sudo is
# asked for anything.
pkg_install_preview() {
  local distro=$1; shift
  case $distro in
    arch) LC_ALL=C pacman -S --needed --print --print-format '%n %v' "$@" ;;
    *) return 0 ;;
  esac
}

# Arch: listed packages asked for by what they provide instead of by their
# own name, NAME|DEPENDENCY (install/packages/arch.sh fills it in).
arch_provided_by=()

# arch_needed PACKAGE...: the names no installed package satisfies yet, one
# per line. --needed compares names only, so a quickshell-git from the AUR
# did not count as quickshell: pacman then asked "Remove quickshell-git?",
# and the default answer ended the bootstrap before the shell was installed.
# `pacman -T` counts what installed packages provide. A name another
# package satisfies is said on stderr and left alone. Without a pacman that
# can answer (a dry run on another system), every name.
arch_needed() {
  local -A dependency_of=()
  local entry name
  for entry in "${arch_provided_by[@]}"; do dependency_of[${entry%%|*}]=${entry#*|}; done
  local dependencies=()
  for name in "$@"; do dependencies+=("${dependency_of[$name]:-$name}"); done
  # No pacman at all exits 127 too, the status that means "some missing",
  # but names none - which read as every name installed.
  if ! command -v pacman >/dev/null 2>&1; then
    printf '%s\n' "$@"
    return 0
  fi
  local missing status=0
  missing=$(LC_ALL=C pacman -T "${dependencies[@]}" 2>/dev/null) || status=$?
  if (( status != 0 && status != 127 )); then
    printf '%s\n' "$@"
    return 0
  fi
  local dependency owner
  for name in "$@"; do
    dependency=${dependency_of[$name]:-$name}
    if grep -qxF -- "$dependency" <<<"$missing"; then
      printf '%s\n' "$name"
      continue
    fi
    # Captured, then cut: `| head -n1` could SIGPIPE pacman (pitfall 15).
    owner=$(LC_ALL=C pacman -Qq "$dependency" 2>/dev/null) || owner=""
    owner=${owner%%$'\n'*}
    if [[ -n $owner && $owner != "$name" ]]; then
      printf '  %s: %s is installed and provides it; left alone\n' "$name" "$owner" >&2
    fi
  done
}

# pkg_install_safe DISTRO PACKAGE...: pkg_install, but on Arch - this runs
# next to a working desktop - only the names nothing installed satisfies yet
# (arch_needed), and only after pacman resolved them, downgrades nothing,
# and the system is not behind its own package database. Exits on refusal;
# nothing is installed. Needs the caller's `apply` (true/false) besides `run`.
pkg_install_safe() {
  local distro=$1; shift
  if [[ $distro == arch ]]; then
    local needed_list needed=()
    needed_list=$(arch_needed "$@")
    if [[ -z $needed_list ]]; then
      printf '  every package on the list is installed already\n'
      return 0
    fi
    mapfile -t needed <<<"$needed_list"
    set -- "${needed[@]}"
  fi
  if $apply && [[ $distro == arch ]]; then
    # Upgrades the local database already knows about: a new package built
    # against those newer libraries, installed beside the old ones, is the
    # partial upgrade Arch does not support. -Qu reads the database as it is
    # (no -Sy here, ever); held-back packages (IgnorePkg) say "[ignored]" and
    # stay held. Captured, then searched (pitfall 15).
    local upgrades pending
    upgrades=$(LC_ALL=C pacman -Qu 2>/dev/null) || upgrades=""
    pending=$(grep -v -e '\[ignored\]$' -e '^$' <<<"$upgrades") || pending=""
    if [[ -n $pending ]]; then
      head -n 30 <<<"$pending" >&2
      printf '  The system is behind its package database (above). Nothing was installed.\n' >&2
      printf '  Run sudo pacman -Syu first, then this again.\n' >&2
      exit 1
    fi
    local preview
    preview=$(pkg_install_preview "$distro" "$@" 2>&1) || {
      printf '%s\n' "$preview" | tail -n 30 >&2
      printf '  pacman cannot resolve the list as it is (above). Nothing was installed.\n' >&2
      printf '  An old package database is the usual cause: sudo pacman -Syu first.\n' >&2
      exit 1
    }
    # --needed still installs a package the repositories have older than the
    # installed one (a build from the AUR or testing): pacman warns
    # "downgrading package X (new => old)" and goes ahead.
    if grep -q 'downgrading package' <<<"$preview"; then
      grep 'downgrading package' <<<"$preview" >&2
      printf '  That would downgrade installed packages. Nothing was installed.\n' >&2
      exit 1
    fi
  fi
  pkg_install "$distro" "$@"
}

# repo_add DISTRO SPEC: a Copr name on Fedora ("owner/project"). Arch needs
# no repository of its own (everything is in extra, Brave comes from the
# AUR), so it has none.
repo_add() {
  local distro=$1 spec=$2
  case $distro in
    fedora) run sudo dnf -y copr enable "$spec" ;;
  esac
}

# distro_install_hint DISTRO PACKAGE: the command a check prints next to a
# missing package.
distro_install_hint() {
  local distro=$1 package=$2
  case $distro:$package in
    arch:brave-bin) printf 'paru -S brave-bin (from the AUR)' ;;
    arch:*) printf 'sudo pacman -S %s' "$package" ;;
    # No known distribution (distro_family found none): the package alone.
    :*) printf 'package %s' "$package" ;;
    *) printf 'sudo dnf install %s' "$package" ;;
  esac
}

# distro_family: the distribution whose package names and commands a runtime
# check should name - BUCHHWIN_DISTRO, then ID, then the first known word of
# ID_LIKE. An Arch derivative is arch here.
# Prints nothing and returns 1 when none is known, and the checks then name
# only the package (scripts/doctor.sh, scripts/session-check.sh).
# distro_detect stays strict for the installers.
distro_family() {
  if [[ -n ${BUCHHWIN_DISTRO:-} ]]; then
    distro_known "$BUCHHWIN_DISTRO" || return 1
    printf '%s\n' "$BUCHHWIN_DISTRO"
    return 0
  fi
  local file=${BUCHHWIN_OS_RELEASE:-/etc/os-release} ID="" ID_LIKE="" word
  [[ -r $file ]] || return 1
  # In a subshell, as in distro_detect.
  IFS='|' read -r ID ID_LIKE < <(
    # shellcheck disable=SC1090
    . "$file" 2>/dev/null
    printf '%s|%s\n' "${ID:-}" "${ID_LIKE:-}")
  for word in $ID $ID_LIKE; do
    case $word in
      fedora | arch) printf '%s\n' "$word"; return 0 ;;
    esac
  done
  return 1
}
