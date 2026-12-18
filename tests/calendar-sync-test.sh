#!/usr/bin/env bash
set -euo pipefail
# scripts/calendar-sync.sh: of Akonadi's agents only the remote calendars are
# asked to fetch, and without Akonadi on the bus it ends quietly.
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

PATH="$bin:$PATH" "$project_dir/scripts/calendar-sync.sh"
synced=$(grep -o 'agentInstanceSynchronize s [a-z_0-9]*' "$calls" | awk '{print $3}' | tr '\n' ' ')
check '[[ $synced == "akonadi_google_resource_0 akonadi_davgroupware_resource_2 " ]]' "only the remote calendars fetch (got: $synced)"
check 'grep -q -- "--auto-start=no" "$calls"' "it never starts Akonadi"

: > "$calls"
status=0; NO_AKONADI=1 PATH="$bin:$PATH" "$project_dir/scripts/calendar-sync.sh" || status=$?
check '[[ $status == 0 && $(wc -l < "$calls") == 1 ]]' "without Akonadi one question and a quiet end"

if (( failures )); then
  printf 'TESTS FAILED calendar-sync (%d failed)\n' "$failures"
  exit 1
fi
printf 'TESTS PASSED calendar-sync\n'
