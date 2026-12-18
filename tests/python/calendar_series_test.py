#!/usr/bin/env python3
"""scripts/calendar-helper.py and scripts/lib/ical.py on the occurrences of a series.

One occurrence changed without moving it stays on its own day; a deleted day
keeps the form it was written in; a series moved in time takes its deleted
days, its changed occurrences and its weekday along; deleting a series takes
its changed occurrences too; and a shown occurrence is found in the series'
own zone, at its own time. The helper is loaded with the bindings made
unimportable and answers come from a stand-in for the bridge in this process:
nothing here talks to Akonadi.
"""

import argparse
import contextlib
import importlib.util
import io
import json
import os
import pathlib
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parents[2]

failures = []


def check(condition, message):
    if not condition:
        failures.append(message)


os.environ["TZ"] = "Europe/Berlin"
time.tzset()

saved = {name: sys.modules.get(name) for name in ("PySide6", "PySide6.QtCore", "AkonadiCore")}
sys.modules.update({"PySide6": None, "PySide6.QtCore": None, "AkonadiCore": None})
try:
    spec = importlib.util.spec_from_file_location("calendar_helper_series", ROOT / "scripts" / "calendar-helper.py")
    helper = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(helper)
finally:
    for name, value in saved.items():
        if value is None:
            sys.modules.pop(name, None)
        else:
            sys.modules[name] = value
ical = helper.ical

STAMP = "20261218T090000Z"


def vevent(*lines):
    return "\r\n".join(["BEGIN:VCALENDAR", "VERSION:2.0", "BEGIN:VEVENT", *lines,
                        "END:VEVENT", "END:VCALENDAR", ""])


WEEKLY = vevent("UID:series-1", "SUMMARY:Invented standup", "DTSTART;TZID=Europe/Berlin:20260907T093000",
                "DTEND;TZID=Europe/Berlin:20260907T094500", "RRULE:FREQ=WEEKLY;BYDAY=MO",
                "EXDATE;TZID=Europe/Berlin:20261005T093000")
HOLIDAYS = vevent("UID:days-1", "SUMMARY:Invented day", "DTSTART;VALUE=DATE:20260907",
                  "DTEND;VALUE=DATE:20260908", "RRULE:FREQ=WEEKLY")

# ---- one occurrence, unmoved ------------------------------------------------
renamed = ical.events(ical.occurrence(WEEKLY, "20261214T093000", {"summary": "Renamed"}, STAMP))[0]
check(renamed["start"] == "20261214T093000" and renamed["end"] == "20261214T094500",
      f"an occurrence changed in its title stays on its day, as long as before: {renamed['start']} {renamed['end']}")
check(renamed["tzid"] == "Europe/Berlin" and renamed["recurrence_id"] == "20261214T093000",
      f"in the series' zone, named for itself: {renamed}")
day = ical.events(ical.occurrence(HOLIDAYS, "20261214", {"location": "Invented"}, STAMP))[0]
check(day["start"] == "20261214" and day["end"] == "20261215" and day["all_day"],
      f"an all-day one too: {day['start']} {day['end']}")
moved = ical.events(ical.occurrence(WEEKLY, "20261214T093000",
                                    {"start": "20261214T110000", "end": "20261214T111500",
                                     "all_day": True, "tzid": ""}, STAMP))[0]
check(moved["recurrence_tzid"] == "Europe/Berlin", f"a changed one is still named as the series names it: {moved}")

# ---- deleting a day keeps the days deleted before ------------------------------
foreign = WEEKLY.replace("EXDATE;TZID=Europe/Berlin:20261005T093000",
                         "EXDATE;VALUE=DATE:20260914\r\nEXDATE;TZID=America/New_York:20261012T033000")
excluded = ical.add_exdate(foreign, "20261214T093000", STAMP)
check("EXDATE;VALUE=DATE:20260914" in excluded and "EXDATE;TZID=America/New_York:20261012T033000" in excluded,
      f"the deleted days already there stay as they were written: {excluded!r}")
check("EXDATE;TZID=Europe/Berlin:20261214T093000" in excluded, "the new one in the series' form")
check(ical.add_exdate(excluded, "20261214T093000", STAMP).count("20261214T093000") == 1, "and only once")


# ---- the bridge, in this process ---------------------------------------------
class Bridge:
    def __init__(self, items, fail=()):
        self.items, self.fail, self.seen = items, fail, []

    def ask(self, op, **fields):
        self.seen.append(dict(fields, op=op))
        if (op, fields.get("id")) in self.fail:
            raise helper.Failed("Invented failure.")
        if op == "item":
            return {"ok": True, "item": self.items.get(fields["id"])}
        if op == "items":
            return {"ok": True, "items": [item for item in self.items.values()
                                          if item["collection"] == fields["collection"]]}
        return {"ok": True}

    def close(self):
        pass


def run(command, request, items, fail=(), dry_run=False):
    helper.BRIDGE = Bridge(items, fail)
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        try:
            helper.drive(helper.COMMANDS[command][0](request, argparse.Namespace(dry_run=dry_run)))
        except helper.Failed as failure:
            helper.result(ok=False, error=str(failure))
    return json.loads(out.getvalue()), helper.BRIDGE.seen


def written(seen, item_id):
    return next((entry["text"] for entry in seen if entry["op"] == "modify" and entry["id"] == item_id), "")


EXCEPTION = vevent("UID:series-1", "SUMMARY:Invented standup", "RECURRENCE-ID;TZID=Europe/Berlin:20261019T093000",
                   "DTSTART;TZID=Europe/Berlin:20261019T140000", "DTEND;TZID=Europe/Berlin:20261019T141500")
ITEMS = {10: {"id": 10, "revision": 1, "collection": 7, "text": WEEKLY},
         11: {"id": 11, "revision": 1, "collection": 7, "text": EXCEPTION},
         12: {"id": 12, "revision": 1, "collection": 7, "text": WEEKLY.replace("series-1", "other-1")}}

# ---- moving a series ---------------------------------------------------------------
later = {"item": 10, "anchor": "2026-12-14", "day": "2026-12-14", "zone": "Europe/Berlin",
         "changes": {"allDay": False, "day": "2026-12-14", "endDay": "2026-12-14", "start": "10:00", "end": "10:15"}}
answer, seen = run("modify", later, ITEMS)
series = ical.events(written(seen, 10))[0]
check(answer == {"ok": True} and series["start"] == "20260907T100000", f"the series moves to 10:00: {answer} {series}")
check(series["exdates"] == ["20261005T100000"], f"its deleted day goes along: {series['exdates']}")
exception = ical.events(written(seen, 11))[0]
check(exception["recurrence_id"] == "20261019T100000" and exception["start"] == "20261019T140000",
      f"its changed occurrence is named for the new time and stays where it was moved: {exception}")
check(not written(seen, 12), "another series is left alone")
check([entry["op"] for entry in seen if entry["op"] != "items"] == ["item", "modify", "modify"],
      f"the series is written first: {seen}")

tuesday = dict(later, day="2026-12-15", changes=dict(later["changes"], day="2026-12-15", endDay="2026-12-15"))
answer, seen = run("modify", tuesday, ITEMS)
series = ical.events(written(seen, 10))[0]
check(series["start"] == "20260908T100000" and series["rrule"] == "FREQ=WEEKLY;BYDAY=TU",
      f"a weekly series moved a day on follows on its new weekday: {series}")
check(series["exdates"] == ["20261006T100000"], f"and so do its deleted days: {series['exdates']}")
check(ical.events(written(seen, 11))[0]["recurrence_id"] == "20261020T100000", "and its changed ones")
sent = dict(tuesday, changes=dict(tuesday["changes"], repeat="weekly", weekday="WE"))
answer, seen = run("modify", sent, ITEMS)
check(ical.events(written(seen, 10))[0]["rrule"] == "FREQ=WEEKLY;BYDAY=WE", "a rule the editor sent is taken as it is")

retitled, seen = run("modify", {"item": 10, "changes": {"title": "Invented"}}, ITEMS)
check(retitled == {"ok": True} and [entry["op"] for entry in seen] == ["item", "modify"],
      f"a series not moved in time reads and writes nothing else: {seen}")

# "All" from a changed occurrence, its date moved but not its times: the series keeps its own.
untimed = {"item": 10, "anchor": "2026-10-19", "day": "2026-10-20", "zone": "Europe/Berlin",
           "changes": {"allDay": False, "day": "2026-10-20", "endDay": "2026-10-20"}}
answer, seen = run("modify", untimed, ITEMS, dry_run=True)
series = ical.events(answer.get("ical", ""))[0]
check(series["start"] == "20260908T093000" and series["end"] == "20260908T094500",
      f"a series moved from a changed occurrence keeps its times: {answer}")

# ---- deleting a series ------------------------------------------------------------
answer, seen = run("delete", {"item": 10}, ITEMS)
check(answer == {"ok": True} and [(entry["op"], entry.get("id")) for entry in seen if entry["op"] == "delete"]
      == [("delete", 10), ("delete", 11)], f"a series goes with its changed occurrences, the series first: {seen}")
answer, seen = run("delete", {"item": 10}, ITEMS, fail=(("delete", 11),))
check(answer == {"ok": True}, f"one the calendar already took with its series is no failure: {answer}")
answer, seen = run("delete", {"item": 10}, ITEMS, fail=(("delete", 10),))
check(answer.get("ok") is False and not [entry for entry in seen if entry["op"] == "delete" and entry["id"] == 11],
      f"a series that could not be deleted keeps its changed occurrences: {seen}")
answer, seen = run("delete", {"item": 11}, ITEMS)
check([entry["op"] for entry in seen] == ["item", "delete"], f"a changed occurrence alone is only itself: {seen}")

# ---- finding a shown occurrence --------------------------------------------------
def row(text):
    return {"event": ical.events(text)[0], "item": {"id": 1}, "collection": 7, "writable": True}


utc = row(vevent("UID:utc-1", "SUMMARY:Invented sync", "DTSTART:20260907T073000Z", "DTEND:20260907T080000Z",
                 "RRULE:FREQ=WEEKLY;BYDAY=MO"))
shown = {"title": "Invented sync", "allDay": False}
check(helper.matches(utc, dict(shown, day="2026-12-14", start="08:30")),
      "a series kept in UTC is found in winter at the time it is shown then")
check(helper.matches(utc, dict(shown, day="2026-09-14", start="09:30")), "and in summer at its summer time")
check(not helper.matches(utc, dict(shown, day="2026-12-14", start="09:30")), "but not an hour off")
abroad = row(vevent("UID:ny-1", "SUMMARY:Invented sync", "DTSTART;TZID=America/New_York:20260907T090000",
                    "DTEND;TZID=America/New_York:20260907T100000", "RRULE:FREQ=DAILY"))
check(helper.matches(abroad, dict(shown, day="2026-10-26", start="14:00")),
      "a series in a zone that changes its clocks on another day is found in the weeks between")

daily = row(vevent("UID:d-1", "SUMMARY:Invented", "DTSTART:20261207T090000", "DTEND:20261207T091500",
                   "RRULE:FREQ=DAILY"))
moved_away = row(vevent("UID:d-1", "SUMMARY:Invented", "RECURRENCE-ID:20261214T090000",
                        "DTSTART:20261215T150000", "DTEND:20261215T151500"))
tuesday_nine = {"title": "Invented", "allDay": False, "day": "2026-12-15", "start": "09:00"}
check(helper.matches(daily, tuesday_nine) and not helper.matches(moved_away, tuesday_nine),
      "the series' own occurrence is not taken for a changed one moved to that day at another time")
check(helper.matches(moved_away, dict(tuesday_nine, start="15:00")), "the changed one is found where it was moved to")

if failures:
    for failure in failures:
        print("FAIL", failure)
    print("TESTS FAILED calendar_series_test")
    sys.exit(1)
print("TESTS PASSED calendar_series_test")
