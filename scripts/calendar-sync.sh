#!/usr/bin/env bash
set -uo pipefail
# Asks Akonadi's remote calendars (Google, CalDAV, EteSync, Exchange) to fetch
# now, so the dashboard shows what a phone changed since Akonadi's own interval
# check. Started by CalendarService when the dashboard opens, at most once a
# minute; writes from here reach the server on their own and need nothing.
# Only the calendars fetch, not the accounts' address books and task lists:
# calendar-helper.py names each calendar's resource. Where it cannot (no way to
# Akonadi from Python here) the whole remote resources fetch, as before.
# Never starts Akonadi: with nobody on its name the call fails and this ends.

project_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)
helper=${BUCHHWIN_CALENDAR_HELPER:-$project_dir/scripts/calendar-helper.py}

agents() {
  busctl --user --auto-start=no --timeout=3 call org.freedesktop.Akonadi.Control \
    /AgentManager org.freedesktop.Akonadi.AgentManager "$@"
}

instances=$(agents agentInstances 2>/dev/null) || exit 0
remote=()
for word in $instances; do
  name=${word//\"/}
  case $name in
    akonadi_google_resource_*|akonadi_davgroupware_resource_*|akonadi_etesync_resource_*|akonadi_ews_resource_*)
      remote+=("$name") ;;
  esac
done
(( ${#remote[@]} )) || exit 0

# "resource id" per calendar of a remote resource, from the helper's answer.
if pairs=$(python3 "$helper" collections </dev/null 2>/dev/null | python3 -c '
import json, sys
answer = json.load(sys.stdin)
if not answer.get("ok"):
    sys.exit(1)
remote = set(sys.argv[1:])
for calendar in answer.get("calendars") or []:
    if calendar.get("resource") in remote:
        print(calendar["resource"], int(calendar["id"]))
' "${remote[@]}"); then
  while read -r name id; do
    [[ -n $name ]] && agents agentInstanceSynchronizeCollection sx "$name" "$id" >/dev/null 2>&1
  done <<<"$pairs"
  exit 0
fi

for name in "${remote[@]}"; do
  agents agentInstanceSynchronize s "$name" >/dev/null 2>&1 || true
done
exit 0
