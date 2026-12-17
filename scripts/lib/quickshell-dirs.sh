# shellcheck shell=bash
# Quickshell keeps a directory per instance in $XDG_RUNTIME_DIR/quickshell/by-id
# (detailed log, lock, IPC socket) with by-pid and by-shell links, plus by-shell
# directories, by-path links and vfs folders per config path, and removes none of
# them: hundreds pile up in the tmpfs (memory). Source this file.

# The inodes of the locks held right now, as " 1 2 3 ": /proc/locks names
# each lock's device and inode (MAJ:MIN in hex, the inode in decimal):
# `1: POSIX ADVISORY WRITE 52233 00:3f:3939 0 EOF`. Fails without /proc/locks.
quickshell_held_inodes() {
  local locks
  locks=$(cat /proc/locks 2>/dev/null) || return 1
  printf ' %s ' "$(awk '{ for (i = 1; i <= NF; i++) if ($i ~ /^[0-9a-f]+:[0-9a-f]+:[0-9]+$/) { split($i, f, ":"); printf "%s ", f[3]; break } }' <<<"$locks")"
}

# quickshell_sweep_dirs [MINUTES]: removes the directories of gone instances and
# their links. A running instance holds a POSIX lock on its instance.lock, and a
# held directory stays. So do the newest gone one (by its log's last write: the
# last crash's log is read after the restart) and any made in the last minute
# (not locked yet). Without /proc/locks nothing is removed.
# A by-shell directory goes once empty and unchanged for MINUTES, with its path
# link and vfs folder, unless a running shell holds the folder's tooling lock.
# A shell of that config starting at that moment could lose its fresh directory,
# so callers that start a shell sweep once it is listed (start-shell.sh).
quickshell_sweep_dirs() {
  local minutes=${1:-60} root=${XDG_RUNTIME_DIR:-}/quickshell held dir inode link id ended newest="" newest_ended=-1
  local gone=()
  [[ -n ${XDG_RUNTIME_DIR:-} && -d $root/by-id && $minutes =~ ^[0-9]+$ ]] || return 0
  held=$(quickshell_held_inodes) || return 0
  while IFS= read -r dir; do
    [[ ${dir##*/} =~ ^[a-z0-9]+$ && -f $dir/instance.lock ]] || continue
    inode=$(stat -c %i -- "$dir/instance.lock" 2>/dev/null) || continue
    [[ $held == *" $inode "* ]] && continue
    gone+=("$dir")
    ended=$(stat -c %Y -- "$dir/log.qslog" 2>/dev/null || stat -c %Y -- "$dir" 2>/dev/null) || ended=0
    if (( ended > newest_ended )); then newest=$dir; newest_ended=$ended; fi
  done < <(find "$root/by-id" -mindepth 1 -maxdepth 1 -type d -not -newermt "1 minute ago" 2>/dev/null)
  for dir in "${gone[@]}"; do
    [[ $dir == "$newest" ]] || rm -rf -- "$dir"
  done
  # Dangling links: those of the directories just removed and any a stopped sweep
  # left - every time, or those stay for good.
  for link in "$root"/by-pid/* "$root"/by-shell/*/*; do
    if [[ -L $link && ! -e $link ]]; then rm -f -- "$link"; fi
  done
  # -delete removes a directory only while empty, so one that got a link stays.
  if [[ -d $root/by-shell ]]; then
    find "$root/by-shell" -mindepth 1 -maxdepth 1 -type d -regex '.*/[a-z0-9]+' -empty \
      -not -newermt "$minutes minutes ago" -delete 2>/dev/null || true
  fi
  if [[ -d $root/vfs ]]; then
    while IFS= read -r dir; do
      id=${dir##*/}
      [[ $id =~ ^[a-z0-9]+$ && ! -e $root/by-shell/$id ]] || continue
      if [[ -e $dir/tooling.lock ]]; then
        inode=$(stat -c %i -- "$dir/tooling.lock" 2>/dev/null) || continue
        [[ $held == *" $inode "* ]] && continue
      fi
      rm -rf -- "$dir"
    done < <(find "$root/vfs" -mindepth 1 -maxdepth 1 -type d -not -newermt "$minutes minutes ago" 2>/dev/null)
  fi
  for link in "$root"/by-path/*; do
    if [[ -L $link && ! -e $link ]]; then rm -f -- "$link"; fi
  done
  return 0
}

# quickshell_remove_instance ID: removes instance ID's directory and links at
# once, for a caller that just stopped its own shell - only once its lock is
# released. The by-shell directory stays for the sweep.
quickshell_remove_instance() {
  local id=${1:-} root=${XDG_RUNTIME_DIR:-}/quickshell held inode link
  [[ -n ${XDG_RUNTIME_DIR:-} && $id =~ ^[a-z0-9]+$ && -f $root/by-id/$id/instance.lock ]] || return 0
  held=$(quickshell_held_inodes) || return 0
  inode=$(stat -c %i -- "$root/by-id/$id/instance.lock" 2>/dev/null) || return 0
  [[ $held == *" $inode "* ]] && return 0
  rm -rf -- "$root/by-id/$id"
  for link in "$root"/by-pid/* "$root"/by-shell/*/"$id"; do
    if [[ -L $link && ! -e $link ]]; then rm -f -- "$link"; fi
  done
  return 0
}
