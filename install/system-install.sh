#!/usr/bin/env bash
set -euo pipefail

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

#   --root DIR            install below DIR without root rights (tests)
# Optional, system-wide fingerprint rule (install/fingerprint-lid.sh), run on
# its own: sudo, polkit and logins skip pam_fprintd while the lid is closed.
# Fedora only: it is built on authselect, which Arch does not have.
#   --fingerprint-lid         adds the authselect profile custom/buchhwin-lid
#   --fingerprint-lid-remove  selects the previous profile again
#   (install/fingerprint-lid.sh status works without root)
# Optional, system-wide lid handling (install/logind-lid.sh), also on its own:
# logind stops acting on the lid so the shell is the only thing that decides.
#   --logind-lid              writes /etc/systemd/logind.conf.d/50-buchhwin.conf
#   --logind-lid-remove       puts back whatever was there before
#   (install/logind-lid.sh status works without root)
# Optional, system-wide Bluetooth policy (install/bluetooth-autoenable.sh), on
# its own: BlueZ stops powering the adapter on at every boot.
#   --bluetooth-manual        sets AutoEnable=false in /etc/bluetooth/main.conf
#   --bluetooth-auto          takes it out again, and BlueZ decides
#   (install/bluetooth-autoenable.sh status works without root)
lid_action=""
logind_action=""
bluetooth_action=""
root=""
while (( $# )); do
  case "$1" in
    --fingerprint-lid) lid_action=install; shift ;;
    --fingerprint-lid-remove) lid_action=remove; shift ;;
    --logind-lid) logind_action=install; shift ;;
    --logind-lid-remove) logind_action=remove; shift ;;
    --bluetooth-manual) bluetooth_action=off; shift ;;
    --bluetooth-auto) bluetooth_action=on; shift ;;
    --root) root=${2:?--root needs a directory}; shift 2 ;;
    *) printf 'Unknown option: %s\n' "$1" >&2; exit 2 ;;
  esac
done
if [[ -n $lid_action && -n $root ]]; then
  printf '%s\n' '--fingerprint-lid options run on their own' >&2
  exit 2
fi

if [[ -n $logind_action && -n $lid_action ]]; then
  printf '%s\n' '--logind-lid options run on their own' >&2
  exit 2
fi

if [[ -n $bluetooth_action && ( -n $lid_action || -n $logind_action ) ]]; then
  printf '%s\n' '--bluetooth options run on their own' >&2
  exit 2
fi

# The PAM files differ (Fedora: system-auth/password-auth, Arch: system-auth
# without a password-auth); BUCHHWIN_DISTRO
# decides for tests below --root. Anything unknown gets Fedora's, as before
# there was a choice.
# shellcheck source=install/lib/distro.sh
. "$project_dir/install/lib/distro.sh"
distro=$(distro_detect 2>/dev/null) || distro=fedora
if [[ -n $lid_action && $distro != fedora ]]; then
  printf '%s needs authselect, which %s does not have. Nothing changed.\n' "--fingerprint-lid" "$distro" >&2
  exit 1
fi

if [[ -n $root ]]; then
  root=$(realpath -m -- "$root")
elif (( EUID != 0 )); then
  printf 'Run this step as root: sudo %s\n' "$0" >&2
  exit 1
fi

if [[ -n $bluetooth_action ]]; then
  exec "$project_dir/install/bluetooth-autoenable.sh" "$bluetooth_action" ${root:+--root "$root"}
fi

if [[ -n $logind_action ]]; then
  exec "$project_dir/install/logind-lid.sh" "$logind_action" ${root:+--root "$root"}
fi

if [[ -n $lid_action ]]; then
  exec "$project_dir/install/fingerprint-lid.sh" "$lid_action"
fi

# The session command is a wrapper that runs the launcher from the user's
# ~/.local/share/buchhwin-shell, so launcher changes need no new sudo step.
install -Dm0755 \
  "$project_dir/session/buchhwin-shell-session-wrapper" \
  "$root/usr/local/bin/buchhwin-shell-session"
install -d "$root/usr/share/wayland-sessions"
sed 's|@SESSION_EXEC@|/usr/local/bin/buchhwin-shell-session|' \
  "$project_dir/session/buchhwin-shell.desktop.in" \
  > "$root/usr/share/wayland-sessions/buchhwin-shell.desktop"
chmod 0644 "$root/usr/share/wayland-sessions/buchhwin-shell.desktop"
# PAM services of the lock screen (with fingerprint and password only); existing
# files are left alone.
# By the file the PAM stack actually has, not only by the distribution's
# name. Arch has system-auth like Fedora but no password-auth: Fedora's password
# file would include a stack that is not there, and the lock would refuse
# every password once it switched to it. So Arch is decided by name first,
# and by that missing password-auth after it: `sudo` drops BUCHHWIN_DISTRO,
# and a derivative (ID=endeavouros, ID_LIKE=arch) is no distribution
# distro_detect names, so it arrives here as "fedora".
pam_present() { [[ -e $root/etc/pam.d/$1 || -e $root/usr/lib/pam.d/$1 ]]; }
pam_suffix=""
if [[ $distro == arch ]]; then
  pam_suffix=.arch
elif pam_present system-auth && ! pam_present password-auth; then
  pam_suffix=.arch
fi
for service in buchhwin-lock buchhwin-lock-password; do
  if [[ ! -e $root/etc/pam.d/$service ]]; then
    install -Dm0644 "$project_dir/session/pam/$service$pam_suffix" "$root/etc/pam.d/$service"
  fi
done

printf 'Installed the buchhwin-shell display-manager session.\n'
printf 'User code and settings remain under each user home directory.\n'
