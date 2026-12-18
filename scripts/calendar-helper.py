#!/usr/bin/env python3
"""Calendar writes for buchhwin-shell, straight against Akonadi.

konsolekalendar cannot do recurrence at all - its handbook never mentions
RRULE - and it reports success even when a read-only calendar ignored the
change. This helper talks to Akonadi's item API instead, so a plain event, a
series and a single occurrence of one all go the same way, and a failed job is
a failure. It does so through KDE's Akonadi Python bindings where they are
installed (Fedora), and else through scripts/akonadi-bridge.cpp, a small
native program built on demand by scripts/akonadi-bridge.sh (Arch packages no
bindings); on that path only Python's standard library is needed here.

Every command reads one JSON object from stdin and prints exactly one JSON
object on stdout. Event titles, locations and notes never appear in the
arguments and are never logged: they are private data in a public repository.

  calendar-helper.py backend              which way to Akonadi is there (no Akonadi call)
  calendar-helper.py check                bindings, Akonadi, the system zone
  calendar-helper.py collections          the calendars and who may write
  calendar-helper.py resolve      < json  a shown event -> its stored incidence
  calendar-helper.py add          < json  a new event, with or without a rule
  calendar-helper.py modify       < json  a whole event or a whole series
  calendar-helper.py occurrence   < json  change one occurrence of a series
  calendar-helper.py exclude      < json  drop one occurrence from a series
  calendar-helper.py delete       < json  an event or a whole series

`--dry-run` prints the iCalendar that would be written and touches nothing.

Two things about the Python bindings, each of which cost a crash before it was
understood:

  * an Akonadi job deletes itself once it emitted result(), and so do the
    collections and items it handed out, so everything is copied into plain
    values inside the slot;
  * QCoreApplication.exec() cannot be entered a second time here - the second
    call segfaults. Every command is therefore a generator that yields one job
    at a time, and drive() runs the whole chain in a single event loop.

The iCalendar itself is built and read in scripts/lib/ical.py, which has no
Akonadi in it and is unit tested on its own (tests/python/ical_test.py).
"""

import argparse
import datetime
import json
import os
import pathlib
import re
import select
import subprocess
import sys
import uuid

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / "lib"))
import ical  # noqa: E402

EVENT_MIME = "application/x-vnd.akonadi.calendar.event"
# The editor's days are YYYY-MM-DD; anything else would go into DTSTART as
# is. The `changes` of a modify carry the same fields.
DAY = re.compile(r"^\d{4}-\d{2}-\d{2}$")
TIME = re.compile(r"^\d{2}:\d{2}$")
# Akonadi answers in milliseconds; nothing here should ever take this long.
TIMEOUT_MS = 30000


def result(**values):
    print(json.dumps(values, ensure_ascii=False))
    return 0 if values.get("ok") else 1


def read_request():
    try:
        text = sys.stdin.read()
    except (OSError, ValueError):
        return {}
    if not text.strip():
        return {}
    try:
        value = json.loads(text)
    except ValueError:
        return None
    return value if isinstance(value, dict) else None


def malformed_day(request):
    """The name of the first day field that is present and not YYYY-MM-DD."""
    changes = request.get("changes")
    for holder in (request, changes if isinstance(changes, dict) else {}):
        for field in ("day", "endDay", "anchor"):
            value = holder.get(field)
            if value not in (None, "") and not (isinstance(value, str) and DAY.match(value)):
                return field
    return None


def real_session():
    """The same rule the shell uses: never touch the host's Akonadi from a test.

    A nested session has its own configuration directory and sets
    BUCHHWIN_NESTED, and either one alone is enough to stay out.
    """
    if os.environ.get("BUCHHWIN_NESTED") == "1":
        return False
    config = os.environ.get("XDG_CONFIG_HOME", "")
    default = str(pathlib.Path.home() / ".config")
    return not config or os.path.realpath(config) == os.path.realpath(default)


try:
    from PySide6.QtCore import QByteArray, QCoreApplication, QTimeZone, QTimer
    from AkonadiCore import Akonadi
    BINDINGS = True
except ImportError:
    BINDINGS = False


class Failed(Exception):
    """An Akonadi job reported an error; the command stops and says so."""


MISSING = ("Akonadi cannot be reached from here: neither its Python bindings (Fedora: python3-akonadi-server "
           "and python3-akonadi-calendar) nor a build of scripts/akonadi-bridge.cpp (g++ and the "
           "Akonadi headers) are there.")


class Bridge:
    """scripts/akonadi-bridge.cpp: one request per line, one answer per line.

    Started at its first request and kept for the rest of the command, so a
    resolve that reads every calendar opens one Akonadi session, not one per
    calendar. BUCHHWIN_AKONADI_BRIDGE names a program to use as it is (tests).
    """

    def __init__(self):
        self.process = None

    @staticmethod
    def locate():
        given = os.environ.get("BUCHHWIN_AKONADI_BRIDGE", "")
        if given:
            return given if os.access(given, os.X_OK) else None
        script = pathlib.Path(__file__).resolve().parent / "akonadi-bridge.sh"
        try:
            # Builds first when this source or the installed libraries are new.
            done = subprocess.run([str(script), "path"], stdin=subprocess.DEVNULL, capture_output=True,
                                  text=True, timeout=300, check=False)
        except (OSError, subprocess.TimeoutExpired):
            return None
        path = done.stdout.strip()
        return path if done.returncode == 0 and path and os.access(path, os.X_OK) else None

    def ask(self, op, **fields):
        if self.process is None:
            path = self.locate()
            if path is None:
                raise Failed(MISSING)
            self.process = subprocess.Popen([path], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        line = json.dumps(dict(fields, op=op)).encode("utf-8") + b"\n"
        try:
            self.process.stdin.write(line)
            self.process.stdin.flush()
            # The bridge gives up on a job after TIMEOUT_MS and says so; this only
            # catches a bridge that stopped answering altogether.
            ready, _, _ = select.select([self.process.stdout], [], [], TIMEOUT_MS / 1000 + 5)
            answer = json.loads(self.process.stdout.readline()) if ready else None
        except (OSError, ValueError):
            answer = None
        if not isinstance(answer, dict):
            self.close()
            raise Failed("Akonadi did not answer.")
        if not answer.get("ok"):
            raise Failed(str(answer.get("error") or "Akonadi refused the change."))
        return answer

    def close(self):
        if self.process is None:
            return
        process, self.process = self.process, None
        try:
            process.stdin.close()
            process.wait(timeout=5)
        except (OSError, subprocess.TimeoutExpired):
            process.kill()
            process.wait()


BRIDGE = None if BINDINGS else Bridge()


def drive(steps):
    """Run a generator of Akonadi jobs to its end in one event loop.

    The generator yields (job, collect). `collect` reads what is needed while
    the job is still alive, and its value is sent back into the generator.
    Through the bridge every step has its answer at once and nothing is
    yielded, so the generator simply runs to its end.
    """
    if not BINDINGS:
        try:
            steps.send(None)
        except StopIteration as done:
            return done.value
        raise Failed("A step waited for the Python bindings.")
    app = QCoreApplication.instance() or QCoreApplication(sys.argv)
    state = {"value": None, "raised": None}
    running = []
    guard = QTimer()
    guard.setSingleShot(True)
    guard.timeout.connect(lambda: give_up(state, app))

    def advance(sent=None, error=None):
        try:
            job, collect = steps.throw(error) if error else steps.send(sent)
        except StopIteration as done:
            state["value"] = done.value
        except Failed as failure:
            state["raised"] = failure
        except Exception as error:  # noqa: BLE001
            # Raised inside a Qt slot it would only be printed and the loop would hang;
            # main() is where it becomes an answer.
            state["raised"] = error
        else:
            def finished(ready):
                problem = Failed(ready.errorString()) if ready.error() else None
                value = None if problem else (collect(ready) if collect else None)
                QTimer.singleShot(0, lambda: advance(value, problem))

            # The list keeps the job alive: a collected wrapper takes its job with it and
            # exec() returns having done nothing. Kept to the end on purpose: dropping one
            # while its job runs crashes.
            running.append(job)
            job.result.connect(finished)
            guard.start(TIMEOUT_MS)
            return
        guard.stop()
        app.quit()

    QTimer.singleShot(0, advance)
    app.exec()
    if state["raised"]:
        raise state["raised"]
    return state["value"]


def give_up(state, app):
    state["raised"] = state["raised"] or Failed("Akonadi did not answer.")
    app.quit()


# ---- reading Akonadi -----------------------------------------------------

def copy_item(item):
    """Everything this helper needs from an item, as plain values."""
    return {"id": item.id(), "revision": item.revision(),
            "collection": item.parentCollection().id(),
            "text": bytes(item.payloadData()).decode("utf-8", "replace")}


def fetch_calendars():
    """Every calendar as {id, name, resource, writable}."""
    if BRIDGE:
        return BRIDGE.ask("collections").get("calendars") or []
    can_create = int(Akonadi.Collection.CanCreateItem)

    def collect(job):
        return [{"id": collection.id(), "name": collection.name(),
                 "resource": collection.resource(),
                 "writable": bool(int(collection.rights()) & can_create)}
                for collection in job.collections()
                if EVENT_MIME in list(collection.contentMimeTypes())]

    job = Akonadi.CollectionFetchJob(Akonadi.Collection.root(),
                                     Akonadi.CollectionFetchJob.Recursive)
    calendars = yield (job, collect)
    return calendars or []


def fetch_items(collection_id):
    if BRIDGE:
        return BRIDGE.ask("items", collection=int(collection_id)).get("items") or []
    job = Akonadi.ItemFetchJob(Akonadi.Collection(int(collection_id)))
    job.fetchScope().fetchFullPayload(True)
    items = yield (job, lambda ready: [copy_item(item) for item in ready.items()])
    return items or []


def fetch_item(item_id):
    try:
        wanted = int(item_id)
    except (TypeError, ValueError):
        return None
    if BRIDGE:
        return BRIDGE.ask("item", id=wanted).get("item")
    wanted = Akonadi.Item(wanted)
    job = Akonadi.ItemFetchJob(wanted)
    job.fetchScope().fetchFullPayload(True)
    # Fetched by id, an item knows no parent unless it is asked for - and an
    # exception has to be created in the same calendar as its series.
    job.fetchScope().setAncestorRetrieval(Akonadi.ItemFetchScope.AncestorRetrieval.Parent)
    items = yield (job, lambda ready: [copy_item(item) for item in ready.items()])
    return items[0] if items else None


def fetch_stored(only=None):
    """Every stored event, with the item and calendar it came from.

    `only`: the ids of the calendars to read (the ones the shell shows); every
    calendar when it is empty.
    """
    wanted = {int(value) for value in only or [] if str(value).lstrip("-").isdigit()}
    rows = []
    for calendar in (yield from fetch_calendars()):
        if wanted and int(calendar["id"]) not in wanted:
            continue
        for item in (yield from fetch_items(calendar["id"])):
            for event in ical.events(item["text"]):
                rows.append({"event": event, "item": item, "collection": calendar["id"],
                             "writable": calendar["writable"]})
    return rows


# ---- writing Akonadi -----------------------------------------------------

def payload_item(row, text):
    """An item that writes `text` back over the one `row` was copied from."""
    item = Akonadi.Item(int(row["id"]))
    item.setRevision(int(row["revision"]))
    item.setMimeType(EVENT_MIME)
    item.setPayloadFromData(QByteArray(text.encode("utf-8")))
    return item


def new_item(text):
    item = Akonadi.Item(EVENT_MIME)
    item.setPayloadFromData(QByteArray(text.encode("utf-8")))
    return item


def create(text, collection_id):
    if BRIDGE:
        return BRIDGE.ask("create", collection=int(collection_id), text=text)
    yield (Akonadi.ItemCreateJob(new_item(text), Akonadi.Collection(int(collection_id))), None)


def modify(row, text):
    if BRIDGE:
        return BRIDGE.ask("modify", id=int(row["id"]), revision=int(row["revision"]), text=text)
    yield (Akonadi.ItemModifyJob(payload_item(row, text)), None)


def remove(row):
    if BRIDGE:
        return BRIDGE.ask("delete", id=int(row["id"]))
    yield (Akonadi.ItemDeleteJob(Akonadi.Item(int(row["id"]))), None)


# ---- matching a shown event to a stored one ------------------------------

def now_stamp():
    return ical.stamp(datetime.datetime.now(datetime.timezone.utc))


def system_zone():
    if BINDINGS:
        return bytes(QTimeZone.systemTimeZoneId()).decode("utf-8", "replace")
    return zone_from(os.environ.get("TZ", ""), "/etc/localtime", "/etc/timezone")


def zone_from(tz, localtime, timezone):
    """The system's zone name the way Qt finds it: TZ, /etc/localtime's link, /etc/timezone."""
    tz = tz.lstrip(":")
    if "zoneinfo/" in tz:
        tz = tz.split("zoneinfo/", 1)[1]
    if tz and not tz.startswith("/"):
        return tz
    try:
        target = os.path.realpath(localtime)
        if "zoneinfo/" in target:
            return target.split("zoneinfo/", 1)[1]
    except OSError:
        pass
    try:
        with open(timezone, encoding="utf-8") as file:
            name = file.read().strip()
        if name:
            return name
    except OSError:
        pass
    return "UTC"


def matches(row, request):
    """Does this stored incidence explain the occurrence the shell is showing?"""
    event = row["event"]
    if not ical.same_title(event["summary"], request.get("title", "")):
        return False
    if bool(event["all_day"]) != bool(request.get("allDay")):
        return False
    day = request.get("day", "")
    shown = str(request.get("start") or "")[:5]
    # Local, not raw: a value stored in UTC or another zone names another day and time
    # than shown.
    start_day, start_time = ical.local_parts(event["start"], event["tzid"])
    if event["recurrence_id"]:
        # A changed occurrence is shown where it was moved to; at its time too, or the
        # series' own occurrence at another time that day would be taken for it.
        recurrence_zone = event.get("recurrence_tzid", event["tzid"])
        at = [ical.local_parts(event["recurrence_id"], recurrence_zone), (start_day, start_time)]
        return any(found_day == day and (event["all_day"] or found_time[:5] == shown)
                   for found_day, found_time in at)
    if not event["rrule"]:
        return start_day == day
    # A series: the dashboard already knows the occurrence falls on that day, so only
    # the time of day and the series having started must match.
    if start_day > day:
        return False
    if event["all_day"]:
        return True
    if not TIME.match(shown):
        return False
    # In the series' own zone: a series in UTC or another zone keeps its time there all
    # year, so across a change to or from summer time it is shown an hour off the time
    # its first day is shown at.
    occurrence = ical.stored_like(day, shown, event["start"], event["tzid"])
    return ical.parse_value(occurrence)[1][:5] == ical.parse_value(event["start"])[1][:5]


def describe(row, request, rows):
    """The answer for one matched incidence.

    A changed occurrence is its own incidence, so the answer names both: the
    exception to edit and the series it belongs to, because "all events in the
    series" has to reach the series even when an exception was clicked - and
    the rule shown is the series' own, an exception having none.
    """
    event = row["event"]
    master_row = next((other for other in rows
                       if other["event"]["uid"] == event["uid"]
                       and other["collection"] == row["collection"]
                       and not other["event"]["recurrence_id"]), None)
    master = master_row["item"]["id"] if master_row else 0
    rrule = master_row["event"]["rrule"] if event["recurrence_id"] and master_row else event["rrule"]
    rule = ical.read_rrule(rrule)
    is_occurrence = bool(event["rrule"]) and not event["recurrence_id"]
    recurrence_id = event["recurrence_id"]
    if is_occurrence:
        # An occurrence's own start is its RECURRENCE-ID: the day shown at the
        # time shown, written as the series writes its start (UTC, its zone or
        # floating).
        if event["all_day"]:
            recurrence_id = ical.day_value(request.get("day", ""))
        else:
            shown = str(request.get("start") or "")[:5] or ical.local_parts(event["start"], event["tzid"])[1][:5]
            recurrence_id = ical.stored_like(request.get("day", ""), shown, event["start"], event["tzid"])
    return {
        "ok": True,
        "uid": event["uid"],
        "item": row["item"]["id"],
        "masterItem": master or (0 if event["recurrence_id"] else row["item"]["id"]),
        "exceptionItem": row["item"]["id"] if event["recurrence_id"] else 0,
        "collection": row["collection"],
        "writable": row["writable"],
        "allDay": event["all_day"],
        "location": event["location"],
        "description": event["description"],
        "recurs": bool(event["rrule"]),
        "isOccurrence": is_occurrence,
        "isException": bool(event["recurrence_id"]),
        "recurrenceId": recurrence_id,
        "rrule": rrule,
        "repeat": rule["repeat"],
        "weekday": rule["weekday"],
        "count": rule["count"],
        # The last day as the editor shows it: a UTC end is read in the local zone.
        "until": ical.local_until(rule["until"]),
        "ruleKnown": rule["known"],
    }


# ---- the draft the editor sends ------------------------------------------

def shift_day(value, days):
    """"20260920" one day on."""
    moment = datetime.datetime.strptime(value, "%Y%m%d") + datetime.timedelta(days=days)
    return moment.strftime("%Y%m%d")


def until_value(day, all_day, zone=""):
    """The editor's last day as an UNTIL value: a date, or the end of that day in the
    event's zone (the system's when it has none), in UTC."""
    if not day:
        return ""
    if all_day:
        return ical.day_value(day)
    return ical.end_of_day_utc(day, zone)


def rule_of(request, all_day, zone=""):
    """The rule from the editor's fields, or the raw one if it sent one.

    The grammar lives in scripts/lib/ical.py alone: the editor sends what it
    shows - repeat, weekday, how it ends - and never a rule string of its own.
    """
    if "rrule" in request:
        return str(request.get("rrule") or "")
    return ical.build_rrule(str(request.get("repeat") or ""),
                            str(request.get("weekday") or ""),
                            int(request.get("count") or 0),
                            until_value(str(request.get("until") or ""), all_day, zone))


def draft_fields(request, uid=""):
    """The editor's draft as the fields scripts/lib/ical.py writes."""
    all_day = bool(request.get("allDay"))
    zone = "" if all_day else request.get("zone") or system_zone()
    if all_day:
        start = ical.day_value(request.get("day", ""))
        # DTEND of an all-day event is exclusive; the editor's "until" is the
        # last day the event covers.
        end = shift_day(ical.day_value(request.get("endDay") or request.get("day", "")), 1)
        zone = ""
    else:
        start = ical.local_date_time(request.get("day", ""), request.get("start", ""))
        end_day = request.get("endDay") or request.get("day", "")
        end = ical.local_date_time(end_day, request.get("end", ""))
    return {
        "uid": uid or ("buchhwin-" + uuid.uuid4().hex),
        "summary": request.get("title", ""),
        "description": request.get("notes", ""),
        "location": request.get("location", ""),
        "rrule": rule_of(request, all_day, zone),
        "start": start, "end": end, "all_day": all_day, "tzid": zone,
    }


def change_fields(request):
    """Only the fields the editor actually changed reach the payload."""
    changes = {}
    given = request.get("changes") or {}
    for sent, field in (("title", "summary"), ("notes", "description"),
                        ("location", "location")):
        if sent in given:
            changes[field] = given[sent]
    if {"repeat", "rrule", "weekday", "count", "until"} & set(given):
        changes["rrule"] = rule_of(given, bool(given.get("allDay", request.get("allDay"))),
                                   given.get("zone", request.get("zone")) or system_zone())
    if {"day", "start", "end", "allDay", "endDay"} & set(given):
        times = draft_fields({
            "allDay": given.get("allDay", request.get("allDay")),
            "day": given.get("day", request.get("day")),
            "endDay": given.get("endDay", request.get("endDay")),
            "start": given.get("start", request.get("start")),
            "end": given.get("end", request.get("end")),
            "zone": given.get("zone", request.get("zone")),
        })
        changes.update(start=times["start"], end=times["end"],
                       all_day=times["all_day"], tzid=times["tzid"])
    return changes


# ---- commands ------------------------------------------------------------

def command_backend():
    """Whether writes can work here, answered without asking Akonadi anything."""
    if BINDINGS:
        return result(ok=True, backend="bindings")
    if Bridge.locate() is None:
        return result(ok=False, error=MISSING)
    return result(ok=True, backend="native")


def command_check(_request, _args):
    calendars = yield from fetch_calendars()
    return result(ok=True, calendars=len(calendars), zone=system_zone())


def command_collections(_request, _args):
    calendars = yield from fetch_calendars()
    return result(ok=True, calendars=calendars)


def command_resolve(request, _args):
    stored = yield from fetch_stored(request.get("collections"))
    rows = [row for row in stored if matches(row, request)]
    if not rows:
        return result(ok=False, reason="notFound")
    # An occurrence that was changed once is stored next to its series and
    # explains the shown day better than the series does.
    exceptions = [row for row in rows if row["event"]["recurrence_id"]]
    if exceptions:
        rows = exceptions
    if len({(row["event"]["uid"], row["collection"]) for row in rows}) > 1:
        return result(ok=False, reason="ambiguous")
    return result(**describe(rows[0], request, stored))


def command_add(request, args):
    collection_id = request.get("collection")
    fields = draft_fields(request)
    text = ical.build(fields, now_stamp())
    if args.dry_run:
        return result(ok=True, dryRun=True, ical=text, uid=fields["uid"])
    calendars = {calendar["id"]: calendar for calendar in (yield from fetch_calendars())}
    if collection_id not in calendars:
        return result(ok=False, error="That calendar is not there any more.")
    if not calendars[collection_id]["writable"]:
        return result(ok=False, error="This calendar cannot be written to.")
    yield from create(text, collection_id)
    return result(ok=True, uid=fields["uid"])


def on_series(request, text):
    """A series' new days: its own first day moved by as much as the occurrence was.

    "All" on an occurrence sends the occurrence's day (`anchor`) and the day it
    was moved to; written as they are they would make that occurrence the
    series' first and every earlier one would be gone.
    """
    given = request.get("changes") or {}
    anchor = request.get("anchor")
    stored = ical.events(text)
    if not anchor or "day" not in given or not stored:
        return request
    parse = lambda value: datetime.datetime.strptime(value, "%Y-%m-%d")
    series = stored[0]
    first, first_time = ical.local_parts(series["start"], series["tzid"])
    if not first:
        return request
    day = parse(given["day"])
    start = parse(first) + (day - parse(anchor))
    moved = dict(given, day=start.strftime("%Y-%m-%d"))
    if not given.get("allDay", request.get("allDay")) and "start" not in given:
        # Sent without its times (moved from a changed occurrence, whose own times are not
        # the series'): the series keeps its times and its length.
        last, last_time = ical.local_parts(series["end"], series["tzid"])
        if not first_time or not last_time:
            raise Failed("The times of this series cannot be changed here. Use Merkuro.")
        end = start + (parse(last) - parse(first))
        moved.update(start=first_time[:5], end=last_time[:5])
    else:
        end = start + (parse(given.get("endDay") or given["day"]) - day)
    moved["endDay"] = end.strftime("%Y-%m-%d")
    # A rule on one weekday, the series' first, follows the day it moved to; a rule the
    # editor sent is already the new one.
    shift = (start - parse(first)).days
    rule = ical.rule_parts(series["rrule"])
    days = [part for part in rule.get("BYDAY", "").split(",") if part]
    if shift % 7 and not {"repeat", "rrule", "weekday", "count", "until"} & set(given) and len(days) == 1 \
            and days[0] == ical.WEEKDAYS[parse(first).weekday()]:
        rule["BYDAY"] = ical.WEEKDAYS[(parse(first).weekday() + shift) % 7]
        moved["rrule"] = ";".join(key + "=" + value for key, value in rule.items())
    return dict(request, changes=moved, day=moved["day"])


def series_of(item):
    """The series an item holds, or None for a single event or a changed occurrence."""
    stored = ical.events(item["text"])
    if not stored or not stored[0]["rrule"] or stored[0]["recurrence_id"]:
        return None
    return stored[0]


def exceptions_of(item, series):
    """The changed occurrences of a series: items of their own, same UID, same calendar."""
    found = []
    for other in (yield from fetch_items(item["collection"])):
        if int(other["id"]) == int(item["id"]):
            continue
        for event in ical.events(other["text"]):
            if event["uid"] == series["uid"] and event["recurrence_id"]:
                found.append((other, event))
    return found


def command_modify(request, args):
    item = yield from fetch_item(request.get("item"))
    if item is None:
        return result(ok=False, error="The event is not there any more.")
    request = on_series(request, item["text"])
    changes = change_fields(request)
    series = series_of(item)
    # A series moved in time takes the occurrences it names along: a deleted day
    # (EXDATE) or a changed one (an exception's RECURRENCE-ID) at the old time names
    # nothing any more, and the day would come back or show twice.
    moved = series is not None and "start" in changes
    if moved and series["exdates"]:
        changes["exdates"] = [ical.moved_occurrence(value, tzid, series, changes["start"], changes["all_day"])
                              for value, tzid in zip(series["exdates"], series["exdate_tzids"])]
    text = ical.patch(item["text"], changes, now_stamp())
    if args.dry_run:
        return result(ok=True, dryRun=True, ical=text)
    renamed = []
    if moved:
        for other, event in (yield from exceptions_of(item, series)):
            value = ical.moved_occurrence(event["recurrence_id"], event.get("recurrence_tzid", ""), series,
                                          changes["start"], changes["all_day"])
            if value != event["recurrence_id"]:
                renamed.append((other, ical.with_recurrence_id(other["text"], value, changes["all_day"],
                                                               changes["tzid"], now_stamp())))
    yield from modify(item, text)
    for other, other_text in renamed:
        yield from modify(other, other_text)
    return result(ok=True)


def command_occurrence(request, args):
    """Change one occurrence: a second incidence with the same UID."""
    master = yield from fetch_item(request.get("item"))
    if master is None:
        return result(ok=False, error="The series is not there any more.")
    recurrence_id = request.get("recurrenceId", "")
    if not recurrence_id:
        return result(ok=False, error="This occurrence cannot be identified.")
    text = ical.occurrence(master["text"], recurrence_id, change_fields(request), now_stamp())
    if not text:
        return result(ok=False, error="This series could not be read.")
    if args.dry_run:
        return result(ok=True, dryRun=True, ical=text)
    yield from create(text, master["collection"])
    return result(ok=True)


def command_exclude(request, args):
    """Delete one occurrence: an EXDATE on the series.

    An occurrence that had been moved is its own incidence, so it is removed as
    well - excluding the day alone would leave the moved copy behind. The
    series is written first: if that fails (another client changed it), the
    moved copy is still there, rather than gone with the day back in its place.
    """
    master = yield from fetch_item(request.get("item"))
    if master is None:
        return result(ok=False, error="The series is not there any more.")
    recurrence_id = request.get("recurrenceId", "")
    if not recurrence_id:
        return result(ok=False, error="This occurrence cannot be identified.")
    text = ical.add_exdate(master["text"], recurrence_id, now_stamp())
    if args.dry_run:
        return result(ok=True, dryRun=True, ical=text)
    exception = request.get("exception") or 0
    stale = None
    if exception:
        stale = yield from fetch_item(exception)
    yield from modify(master, text)
    if stale is not None:
        yield from remove(stale)
    return result(ok=True)


def command_delete(request, args):
    """An event, or a whole series with its changed occurrences.

    A changed occurrence is an item of its own, and Akonadi does not delete it
    with its series: left behind, it would still be shown. The series goes
    first, so a failure leaves everything as it was.
    """
    item = yield from fetch_item(request.get("item"))
    if item is None:
        return result(ok=False, error="The event is not there any more.")
    if args.dry_run:
        return result(ok=True, dryRun=True)
    series = series_of(item)
    exceptions = (yield from exceptions_of(item, series)) if series is not None else []
    yield from remove(item)
    for other, _event in exceptions:
        try:
            yield from remove(other)
        except Failed:
            # Gone with its series already: a calendar that deletes them itself.
            pass
    return result(ok=True)


COMMANDS = {
    "check": (command_check, False),
    "collections": (command_collections, False),
    "resolve": (command_resolve, False),
    "add": (command_add, True),
    "modify": (command_modify, True),
    "occurrence": (command_occurrence, True),
    "exclude": (command_exclude, True),
    "delete": (command_delete, True),
}


def main():
    parser = argparse.ArgumentParser(description="Calendar writes through Akonadi.")
    parser.add_argument("command", choices=sorted([*COMMANDS, "backend"]))
    parser.add_argument("--dry-run", action="store_true",
                        help="print the iCalendar instead of writing it")
    args = parser.parse_args()
    if args.command == "backend":
        return command_backend()
    handler, writes = COMMANDS[args.command]
    if writes and not args.dry_run and not real_session():
        return result(ok=False, error="Calendar writes only run in the real session.")
    request = read_request()
    if request is None:
        return result(ok=False, error="The request could not be read.")
    field = malformed_day(request)
    if field is not None:
        return result(ok=False, error=f"'{field}' is not a date (YYYY-MM-DD).")
    try:
        return drive(handler(request, args))
    except Failed as failure:
        return result(ok=False, error=str(failure))
    except (ValueError, TypeError, KeyError) as error:
        # A field of the wrong shape is an answer the shell can show, not a traceback.
        return result(ok=False, error=f"The request could not be handled: {error}")
    finally:
        if BRIDGE:
            BRIDGE.close()


if __name__ == "__main__":
    sys.exit(main())
