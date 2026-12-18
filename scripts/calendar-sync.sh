#!/usr/bin/env bash
set -uo pipefail
# Asks Akonadi's remote calendars (Google, CalDAV, EteSync, Exchange) to fetch
# now, so the dashboard shows what a phone changed since Akonadi's own interval
# check. Started by CalendarService when the dashboard opens, at most once a
# minute; writes from here reach the server on their own and need nothing.
# Never starts Akonadi: with nobody on its name the call fails and this ends.

agents() {
  busctl --user --auto-start=no --timeout=3 call org.freedesktop.Akonadi.Control \
    /AgentManager org.freedesktop.Akonadi.AgentManager "$@"
}

instances=$(agents agentInstances 2>/dev/null) || exit 0
for word in $instances; do
  name=${word//\"/}
  case $name in
    akonadi_google_resource_*|akonadi_davgroupware_resource_*|akonadi_etesync_resource_*|akonadi_ews_resource_*)
      agents agentInstanceSynchronize s "$name" >/dev/null 2>&1 || true ;;
  esac
done
exit 0
