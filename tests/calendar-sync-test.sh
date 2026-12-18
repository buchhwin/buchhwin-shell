#!/usr/bin/env bash
set -euo pipefail
# scripts/calendar-sync.sh: of Akonadi's agents only the remote calendars are
# asked to fetch, each calendar on its own (not the account's address books),
# the whole resource only where the helper cannot name the calendars, and
# without Akonadi on the bus it ends quietly.
project_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/buchhwin-calsynctest.XXXXXX")
trap 'rm -rf -- "$sandbox"' EXIT
failures=0
check() { if eval "$1"; then :; else printf 'FAIL calendar-sync: %s\n' "$2"; failures=$((failures + 1)); fi; }

# busctl writes down its call and answers agentInstances as Akonadi does.
bin="$sandbox/bin"; calls="$sandbox/calls.log"; mkdir -p "$bin"
cat > "$bin/busctl" <<STUB
#!/bin/sh
printf '%s\n' "\$*" >> "$calls"
[ -n "\${NO_AKONADI:-}" ] && exit 1
case "\$*" in
  *agentInstances*) echo 'as 5 "akonadi_contacts_resource_0" "akonadi_google_resource_0" "akonadi_ical_resource_0" "akonadi_davgroupware_resource_2" "akonadi_maildir_resource_0"' ;;
esac
exit 0
STUB
chmod +x "$bin/busctl"

# The helper's `collections`: calendars of a remote, a local and a second remote
# resource. A stand-in, so nothing here reaches Akonadi.
helper="$sandbox/helper"
cat > "$helper" <<'STUB'
import os, sys
if os.environ.get("HELPER_FAILS"):
    print('{"ok": false, "error": "no way to Akonadi"}'); sys.exit(1)
print('{"ok": true, "calendars": [{"id": 12, "resource": "akonadi_google_resource_0"},'
      ' {"id": 4, "resource": "akonadi_ical_resource_0"}, {"id": 31, "resource": "akonadi_davgroupware_resource_2"},'
      ' {"id": 13, "resource": "akonadi_google_resource_0"}]}')
STUB
export BUCHHWIN_CALENDAR_HELPER=$helper

PATH="$bin:$PATH" "$project_dir/scripts/calendar-sync.sh"
synced=$(grep -o 'agentInstanceSynchronizeCollection sx [a-z_0-9]* [0-9]*' "$calls" | awk '{print $3 ":" $4}' | tr '\n' ' ')
check '[[ $synced == "akonadi_google_resource_0:12 akonadi_davgroupware_resource_2:31 akonadi_google_resource_0:13 " ]]' "only the remote calendars fetch, one by one (got: $synced)"
check '! grep -q "agentInstanceSynchronize s " "$calls"' "and no whole account with its address books"
check '! grep -q -- "--auto-start=yes" "$calls" && [[ $(grep -c -- "--auto-start=no" "$calls") == $(wc -l < "$calls") ]]' "it never starts Akonadi"

: > "$calls"
HELPER_FAILS=1 PATH="$bin:$PATH" "$project_dir/scripts/calendar-sync.sh"
synced=$(grep -o 'agentInstanceSynchronize s [a-z_0-9]*' "$calls" | awk '{print $3}' | tr '\n' ' ')
check '[[ $synced == "akonadi_google_resource_0 akonadi_davgroupware_resource_2 " ]]' "a helper that cannot name the calendars: the remote resources fetch whole (got: $synced)"

: > "$calls"
status=0
# shellcheck disable=SC2034 # read in check's eval
NO_AKONADI=1 PATH="$bin:$PATH" "$project_dir/scripts/calendar-sync.sh" || status=$?
check '[[ $status == 0 && $(wc -l < "$calls") == 1 ]]' "without Akonadi one question and a quiet end"

if (( failures )); then
  printf 'TESTS FAILED calendar-sync (%d failed)\n' "$failures"
  exit 1
fi
printf 'TESTS PASSED calendar-sync\n'
