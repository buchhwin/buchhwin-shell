#!/usr/bin/env python3
"""scripts/calendar-helper.py through the native Akonadi bridge.

Where the Python bindings do not import (Arch), the helper sends its Akonadi
steps to scripts/akonadi-bridge.cpp, one JSON line each way. Here the helper
is loaded with the bindings made unimportable and BUCHHWIN_AKONADI_BRIDGE
names a stand-in bridge: a Python script that answers from invented calendars
and records every request it got. Nothing here talks to Akonadi, and the real
bridge (built and checked in scripts/test.sh) is never started.
"""

import contextlib
import importlib.util
import io
import json
import os
import pathlib
import sys
import subprocess
import tempfile
import textwrap
import time

ROOT = pathlib.Path(__file__).resolve().parents[2]
HELPER = ROOT / "scripts" / "calendar-helper.py"

failures = []


def check(condition, message):
    if not condition:
        failures.append(message)


SINGLE = "\r\n".join([
    "BEGIN:VCALENDAR", "VERSION:2.0", "BEGIN:VEVENT", "UID:single-1", "DTSTAMP:20260901T090000Z",
    "SUMMARY:Invented meeting", "DTSTART:20260915T100000", "DTEND:20260915T110000",
    "END:VEVENT", "END:VCALENDAR", ""])
SERIES = "\r\n".join([
    "BEGIN:VCALENDAR", "VERSION:2.0", "BEGIN:VEVENT", "UID:series-1", "DTSTAMP:20260901T090000Z",
    "SUMMARY:Invented standup", "DTSTART:20260907T093000", "DTEND:20260907T094500",
    "RRULE:FREQ=WEEKLY;BYDAY=MO", "END:VEVENT", "END:VCALENDAR", ""])
MOVED = SERIES.replace("RRULE:FREQ=WEEKLY;BYDAY=MO", "RECURRENCE-ID:20260914T093000")
# A series stored in UTC, as Google stores some: 07:00Z is 09:00 in Berlin in winter.
UTC_SERIES = "\r\n".join([
    "BEGIN:VCALENDAR", "VERSION:2.0", "BEGIN:VEVENT", "UID:series-utc", "DTSTAMP:20260901T090000Z",
    "SUMMARY:Invented sync", "DTSTART:20261102T080000Z", "DTEND:20261102T083000Z",
    "RRULE:FREQ=WEEKLY;BYDAY=MO", "END:VEVENT", "END:VCALENDAR", ""])
# A meeting organised in New York: 09:00 there is 15:00 here.
ABROAD = "\r\n".join([
    "BEGIN:VCALENDAR", "VERSION:2.0", "BEGIN:VEVENT", "UID:abroad-1", "DTSTAMP:20260901T090000Z",
    "SUMMARY:Invented call", "DTSTART;TZID=America/New_York:20261218T090000",
    "DTEND;TZID=America/New_York:20261218T100000", "END:VEVENT", "END:VCALENDAR", ""])

FIXTURE = {
    "calendars": [{"id": 7, "name": "Invented", "resource": "akonadi_ical_resource_0", "writable": True},
                  {"id": 9, "name": "Holidays", "resource": "akonadi_ical_resource_1", "writable": False}],
    "items": {"7": [{"id": 10, "revision": 3, "collection": 7, "text": SERIES},
                    {"id": 11, "revision": 1, "collection": 7, "text": MOVED},
                    {"id": 12, "revision": 5, "collection": 7, "text": SINGLE},
                    {"id": 13, "revision": 1, "collection": 7, "text": UTC_SERIES},
                    {"id": 14, "revision": 1, "collection": 7, "text": ABROAD}],
              "9": [{"id": 30, "revision": 1, "collection": 9, "text": SINGLE.replace("single-1", "single-copy")}]},
}

# The stand-in: answers like the bridge, logs each start and each request.
# FAKE_FAIL=OP answers that op with an error; FAKE_FAIL=die exits unanswered.
FAKE = textwrap.dedent("""\
    import json, os, sys
    fixture = json.load(open(os.environ["FAKE_FIXTURE"]))
    log = open(os.environ["FAKE_LOG"], "a")
    log.write(json.dumps({"start": sys.argv[1:]}) + "\\n"); log.flush()
    items = {item["id"]: item for listed in fixture["items"].values() for item in listed}
    for line in sys.stdin:
        request = json.loads(line)
        log.write(line); log.flush()
        op = request.get("op")
        if os.environ.get("FAKE_FAIL") == "die":
            sys.exit(3)
        if os.environ.get("FAKE_FAIL") == op:
            answer = {"ok": False, "error": "Invented conflict."}
        elif op == "collections":
            answer = {"ok": True, "calendars": fixture["calendars"]}
        elif op == "items":
            answer = {"ok": True, "items": fixture["items"].get(str(request["collection"]), [])}
        elif op == "item":
            answer = {"ok": True, "item": items.get(request["id"])}
        elif op == "create":
            answer = {"ok": True, "id": 99}
        elif op in ("modify", "delete"):
            answer = {"ok": True}
        else:
            answer = {"ok": False, "error": "Unknown request."}
        print(json.dumps(answer), flush=True)
    """)


def load_without_bindings():
    # None in sys.modules makes `import AkonadiCore` raise ImportError, whatever
    # this machine has installed.
    saved = {name: sys.modules.get(name) for name in ("PySide6", "PySide6.QtCore", "AkonadiCore")}
    sys.modules.update({"PySide6": None, "PySide6.QtCore": None, "AkonadiCore": None})
    try:
        spec = importlib.util.spec_from_file_location("calendar_helper_native", HELPER)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
    finally:
        for name, value in saved.items():
            if value is None:
                sys.modules.pop(name, None)
            else:
                sys.modules[name] = value
    return module


def run(helper, command, request, dry_run=False):
    """main() as the shell runs it: the answer, the status and what the bridge saw."""
    open(os.environ["FAKE_LOG"], "w").close()
    out = io.StringIO()
    saved = sys.argv, sys.stdin
    sys.argv = [str(HELPER), command] + (["--dry-run"] if dry_run else [])
    sys.stdin = io.StringIO(json.dumps(request))
    try:
        with contextlib.redirect_stdout(out):
            status = helper.main()
    finally:
        sys.argv, sys.stdin = saved
    seen = [json.loads(line) for line in open(os.environ["FAKE_LOG"]) if line.strip()]
    try:
        answer = json.loads(out.getvalue())
    except ValueError:
        answer = None
    return answer, status, seen


def ops(seen):
    return [(entry["op"], entry.get("id", entry.get("collection"))) for entry in seen if "op" in entry]


with tempfile.TemporaryDirectory() as scratch:
    scratch = pathlib.Path(scratch)
    fake = scratch / "bridge"
    fake.write_text(f"#!{sys.executable}\n" + FAKE)
    fake.chmod(0o755)
    (scratch / "fixture.json").write_text(json.dumps(FIXTURE))
    os.environ.update(FAKE_FIXTURE=str(scratch / "fixture.json"), FAKE_LOG=str(scratch / "log"),
                      BUCHHWIN_AKONADI_BRIDGE=str(fake), BUCHHWIN_NESTED="1")
    os.environ.pop("FAKE_FAIL", None)
    # The local zone the shown times are in.
    os.environ["TZ"] = "Europe/Berlin"
    time.tzset()

    helper = load_without_bindings()
    check(helper.BINDINGS is False and isinstance(helper.BRIDGE, helper.Bridge),
          "without the bindings the helper takes the bridge")
    # The helper's own guard stays: no write without --dry-run outside the real
    # session. The writes below go to the stand-in only, so the guard is lifted here.
    answer, status, seen = run(helper, "add", {"allDay": True, "day": "2026-09-20", "title": "x", "collection": 7})
    check(answer == {"ok": False, "error": "Calendar writes only run in the real session."} and status == 1 and not seen,
          f"a nested session writes nothing, and starts no bridge: {answer} {seen}")
    helper.real_session = lambda: True

    # backend: answered from the bridge's presence alone.
    answer, status, seen = run(helper, "backend", {})
    check(answer == {"ok": True, "backend": "native"} and status == 0, f"backend names the bridge: {answer}")
    check(not seen, "and does not start it")
    os.environ["BUCHHWIN_AKONADI_BRIDGE"] = str(scratch / "missing")
    answer, status, _ = run(helper, "backend", {})
    check(answer and answer.get("ok") is False and status == 1, f"no bridge to run is no backend: {answer}")
    answer, status, _ = run(helper, "collections", {})
    check(answer and answer.get("ok") is False and "Python bindings" in answer.get("error", ""),
          f"and a command says what is missing: {answer}")
    os.environ["BUCHHWIN_AKONADI_BRIDGE"] = str(fake)

    answer, status, seen = run(helper, "collections", {})
    check(answer == {"ok": True, "calendars": FIXTURE["calendars"]}, f"collections pass through: {answer}")

    # A dry run needs no Akonadi, so no bridge either.
    answer, status, seen = run(helper, "add", {"allDay": False, "day": "2026-09-20", "start": "09:00",
                                               "end": "10:00", "title": "x", "zone": "Europe/Berlin"}, dry_run=True)
    check(answer and answer.get("dryRun") is True and "TZID=Europe/Berlin" in answer.get("ical", ""),
          f"a dry run builds the event: {answer}")
    check(not seen, "without starting the bridge")

    # resolve reads every calendar through one bridge, one Akonadi session.
    answer, status, seen = run(helper, "resolve", {"title": "Invented standup", "day": "2026-09-21",
                                                   "allDay": False, "start": "09:30"})
    check(answer and answer.get("ok") is True and answer.get("item") == 10 and answer.get("collection") == 7,
          f"resolve finds the stored event: {answer}")
    check(len([entry for entry in seen if "start" in entry]) == 1, f"through one bridge process: {seen}")
    check(ops(seen) == [("collections", None), ("items", 7), ("items", 9)], f"reading each calendar once: {seen}")
    check(all(entry["start"] == [] for entry in seen if "start" in entry), "and nothing in its arguments")
    answer, status, seen = run(helper, "resolve", {"title": "Invented standup", "day": "2026-09-21",
                                                   "allDay": False, "start": "09:30"})
    check(answer and answer.get("isOccurrence") is True and answer.get("masterItem") == 10,
          f"an occurrence of a series names the series: {answer}")

    # The shown calendars only: a hidden calendar is not read, nor a second match.
    request = {"title": "Invented meeting", "day": "2026-09-15", "allDay": False, "start": "10:00"}
    answer, status, seen = run(helper, "resolve", request)
    check(answer == {"ok": False, "reason": "ambiguous"}, f"the same event in a hidden calendar is a second match: {answer}")
    answer, status, seen = run(helper, "resolve", dict(request, collections=[7]))
    check(answer and answer.get("ok") is True and answer.get("item") == 12, f"named calendars, one match: {answer}")
    check(ops(seen) == [("collections", None), ("items", 7)], f"and only those are read: {ops(seen)}")

    # A moved occurrence: its series' rule, not "Never".
    answer, status, seen = run(helper, "resolve", {"title": "Invented standup", "day": "2026-09-14",
                                                   "allDay": False, "start": "09:30", "collections": [7]})
    check(answer and answer.get("isException") is True and answer.get("item") == 11 and answer.get("masterItem") == 10
          and answer.get("repeat") == "weekly" and answer.get("weekday") == "MO",
          f"a moved occurrence shows how its series repeats: {answer}")

    # Zones: a meeting set in New York is found at the time shown here, and an
    # occurrence of a UTC series is named in UTC.
    answer, status, seen = run(helper, "resolve", {"title": "Invented call", "day": "2026-12-18",
                                                   "allDay": False, "start": "15:00", "collections": [7]})
    check(answer and answer.get("ok") is True and answer.get("item") == 14, f"a zoned start is read in the local zone: {answer}")
    answer, status, seen = run(helper, "resolve", {"title": "Invented sync", "day": "2026-12-14",
                                                   "allDay": False, "start": "09:00", "collections": [7]})
    check(answer and answer.get("recurrenceId") == "20261214T080000Z",
          f"an occurrence of a UTC series is named in UTC, as its start is: {answer}")
    answer, status, seen = run(helper, "exclude", {"item": 13, "recurrenceId": "20261214T080000Z"}, dry_run=True)
    check(answer and "EXDATE:20261214T080000Z" in answer.get("ical", ""), f"and excluded in UTC: {answer}")

    # add: into a writable calendar, the iCalendar goes on the bridge's stdin.
    answer, status, seen = run(helper, "add", {"allDay": True, "day": "2026-09-20", "title": "Invented trip",
                                               "collection": 7})
    created = [entry for entry in seen if entry.get("op") == "create"]
    check(answer and answer.get("ok") is True and status == 0, f"add answers ok: {answer}")
    check(len(created) == 1 and created[0]["collection"] == 7 and "SUMMARY:Invented trip" in created[0]["text"],
          f"and creates the event in its calendar: {created}")
    answer, status, seen = run(helper, "add", {"allDay": True, "day": "2026-09-20", "title": "x", "collection": 9})
    check(answer and answer.get("ok") is False and not [e for e in seen if e.get("op") == "create"],
          f"a read-only calendar is refused before anything is created: {answer}")

    # modify: the item as read, written back at its revision.
    answer, status, seen = run(helper, "modify", {"item": 12, "changes": {"title": "Invented review"}})
    modified = [entry for entry in seen if entry.get("op") == "modify"]
    check(answer == {"ok": True} and len(modified) == 1 and modified[0]["id"] == 12 and modified[0]["revision"] == 5
          and "SUMMARY:Invented review" in modified[0]["text"], f"modify writes at the read revision: {modified}")
    # "All" from an occurrence: the series keeps its own first day and moves by as much
    # as the occurrence was moved.
    retimed = {"day": "2026-09-21", "endDay": "2026-09-21", "start": "10:00", "end": "10:15", "allDay": False}
    answer, status, seen = run(helper, "modify", {"item": 10, "anchor": "2026-09-21", "day": "2026-09-21",
                                                  "changes": retimed, "zone": "Europe/Berlin"}, dry_run=True)
    check(answer and "DTSTART;TZID=Europe/Berlin:20260907T100000" in answer.get("ical", ""),
          f"a series retimed from an occurrence keeps its first day: {answer}")
    answer, status, seen = run(helper, "modify", {"item": 10, "anchor": "2026-09-21", "day": "2026-09-22",
                                                  "changes": dict(retimed, day="2026-09-22", endDay="2026-09-22"),
                                                  "zone": "Europe/Berlin"}, dry_run=True)
    check(answer and "DTSTART;TZID=Europe/Berlin:20260908T100000" in answer.get("ical", "")
          and "DTEND;TZID=Europe/Berlin:20260908T101500" in answer.get("ical", ""),
          f"and moved a day on, from its first day: {answer}")
    answer, status, seen = run(helper, "modify", {"item": 12, "day": "2026-09-16", "changes": dict(
        retimed, day="2026-09-16", endDay="2026-09-16"), "zone": "Europe/Berlin"}, dry_run=True)
    check(answer and "DTSTART;TZID=Europe/Berlin:20260916T100000" in answer.get("ical", ""),
          f"without an occurrence it goes where it is sent: {answer}")

    # The last day of a timed series ends at that day's local midnight, in UTC.
    answer, status, seen = run(helper, "modify", {"item": 10, "changes": {"repeat": "daily", "until": "2026-12-31"},
                                                  "zone": "Europe/Berlin"}, dry_run=True)
    check(answer and "RRULE:FREQ=DAILY;UNTIL=20261231T225959Z" in answer.get("ical", ""),
          f"UNTIL is the end of the last local day: {answer}")

    answer, status, seen = run(helper, "modify", {"item": 404, "changes": {"title": "x"}})
    check(answer and answer.get("ok") is False and "not there" in answer.get("error", ""),
          f"an item that is gone is said: {answer}")

    # occurrence: a second incidence in the series' calendar.
    answer, status, seen = run(helper, "occurrence", {"item": 10, "recurrenceId": "20260921T093000",
                                                      "changes": {"title": "Invented"}})
    created = [entry for entry in seen if entry.get("op") == "create"]
    check(answer == {"ok": True} and len(created) == 1 and created[0]["collection"] == 7
          and "RECURRENCE-ID" in created[0]["text"], f"an occurrence is created next to its series: {created}")

    # exclude: the series first, then the moved copy - and on a failed write of
    # the series the copy stays.
    request = {"item": 10, "recurrenceId": "20260914T093000", "exception": 11}
    answer, status, seen = run(helper, "exclude", request)
    check(ops(seen) == [("item", 10), ("item", 11), ("modify", 10), ("delete", 11)],
          f"exclude reads both, writes the series, then removes the copy: {ops(seen)}")
    os.environ["FAKE_FAIL"] = "modify"
    answer, status, seen = run(helper, "exclude", request)
    check(answer == {"ok": False, "error": "Invented conflict."} and status == 1,
          f"the bridge's error is the answer: {answer}")
    check(("delete", 11) not in ops(seen), f"and the moved copy is not removed: {ops(seen)}")

    # A bridge that stops without answering is a failure, not a hang.
    os.environ["FAKE_FAIL"] = "die"
    answer, status, seen = run(helper, "delete", {"item": 12})
    check(answer == {"ok": False, "error": "Akonadi did not answer."} and status == 1,
          f"a bridge that died is said: {answer}")
    os.environ.pop("FAKE_FAIL")

    answer, status, seen = run(helper, "delete", {"item": 12})
    check(answer == {"ok": True} and ops(seen) == [("item", 12), ("delete", 12)], f"delete: {ops(seen)}")

    # The system zone without Qt: TZ, then /etc/localtime's link, then /etc/timezone.
    zoneinfo = scratch / "usr" / "share" / "zoneinfo" / "Asia"
    zoneinfo.mkdir(parents=True)
    (zoneinfo / "Tokyo").write_text("")
    localtime = scratch / "localtime"
    localtime.symlink_to(zoneinfo / "Tokyo")
    timezone = scratch / "timezone"
    timezone.write_text("America/Lima\n")
    nowhere = scratch / "nowhere"
    check(helper.zone_from(":Europe/Berlin", str(localtime), str(timezone)) == "Europe/Berlin", "TZ wins")
    check(helper.zone_from("/usr/share/zoneinfo/Europe/Paris", str(nowhere), str(nowhere)) == "Europe/Paris",
          "a TZ path names its zone")
    check(helper.zone_from("", str(localtime), str(timezone)) == "Asia/Tokyo", "then /etc/localtime's link")
    check(helper.zone_from("", str(nowhere), str(timezone)) == "America/Lima", "then /etc/timezone")
    check(helper.zone_from("", str(nowhere), str(nowhere)) == "UTC", "else UTC")

# akonadi-bridge.sh: a build already there for these libraries is used without the
# compiler or pkg-config (removed since); without one, the missing tools are named; a
# build that failed is not tried again until a source, library or header changes.
with tempfile.TemporaryDirectory() as scratch:
    scratch = pathlib.Path(scratch)
    bin_dir = scratch / "bin"
    bin_dir.mkdir()
    for tool in ("bash", "cat", "cut", "dirname", "mkdir", "sha256sum", "env", "rm", "readlink", "flock", "mv", "chmod"):
        found = next((pathlib.Path(d) / tool for d in os.environ["PATH"].split(":") if (pathlib.Path(d) / tool).exists()), None)
        if found:
            (bin_dir / tool).symlink_to(found)
    include = scratch / "include"
    HEADERS = ("KPim6/AkonadiCore/akonadi_version.h", "KF6/KCoreAddons/kcoreaddons_version.h")
    for header in HEADERS:
        (include / header).parent.mkdir(parents=True, exist_ok=True)
        (include / header).write_text("// invented\n")
    libs = scratch / "lib"
    libs.mkdir()
    for library, version in (("libKPim6AkonadiCore.so.6", "6.9.1"), ("libKF6CoreAddons.so.6", "6.21.0"),
                             ("libQt6Core.so.6", "6.10.1")):
        (libs / (library[:-1] + version)).write_text("")
        (libs / library).symlink_to(library[:-1] + version)
    compiled = scratch / "compiled"
    tools = {
        "pkg-config": "#!/bin/sh\necho -I/invented\n",
        # Counts its runs; fails while the file "broken" is there, else writes the program.
        "g++": textwrap.dedent(f"""\
            #!/bin/sh
            echo run >>{compiled}
            [ -e {scratch}/broken ] && {{ echo invented error; exit 1; }}
            while [ $# -gt 0 ]; do [ "$1" = -o ] && {{ printf '#!/bin/sh\\n' >"$2"; chmod +x "$2"; }}; shift; done
            """),
    }
    env = dict(os.environ, PATH=str(bin_dir), XDG_CACHE_HOME=str(scratch / "cache"), BUCHHWIN_INCLUDE_DIR=str(include),
               BUCHHWIN_LIB_DIRS=str(libs))
    script = ROOT / "scripts" / "akonadi-bridge.sh"

    def bridge_path():
        return subprocess.run([str(bin_dir / "bash"), str(script), "path"], env=env, capture_output=True, text=True,
                              check=False)

    def runs():
        return len(compiled.read_text().splitlines()) if compiled.exists() else 0

    def install(*names):
        for name in names:
            (bin_dir / name).write_text(tools[name])
            (bin_dir / name).chmod(0o755)

    done = bridge_path()
    check(done.returncode != 0 and "g++" in done.stderr and "pkg-config" in done.stderr,
          f"no build and no compiler: the tools are named: {done.stderr!r}")
    install("g++", "pkg-config")
    (scratch / "broken").write_text("")
    first, again = bridge_path(), bridge_path()
    check(first.returncode != 0 and again.returncode != 0 and runs() == 1,
          f"a build that failed is not compiled again on the next ask: {runs()} {again.stderr!r}")
    (include / HEADERS[0]).write_text("// invented, newer\n")
    done = bridge_path()
    check(done.returncode != 0 and runs() == 2, f"new headers try again: {runs()}")
    (scratch / "broken").unlink()
    (include / HEADERS[0]).write_text("// invented, newest\n")
    done = bridge_path()
    built = pathlib.Path(done.stdout.strip())
    check(done.returncode == 0 and runs() == 3 and built.is_file() and built.parent.parent == scratch / "cache"
          / "buchhwin-shell" / "akonadi-bridge", f"then it builds: {done.returncode} {done.stdout!r} {done.stderr!r}")
    check(not (built.parent.parent / "build.failed").exists(), "and forgets the failure")
    for name in ("g++", "pkg-config"):
        (bin_dir / name).unlink()
    for header in HEADERS:
        (include / header).unlink()
    done = bridge_path()
    check(done.returncode == 0 and done.stdout.strip() == str(built),
          f"a cached build is used without g++, pkg-config or the headers: {done.returncode} {done.stdout!r} "
          f"{done.stderr!r}")
    (libs / "libQt6Core.so.6").unlink()
    (libs / "libQt6Core.so.6").symlink_to("libQt6Core.so.6.10.2")
    (libs / "libQt6Core.so.6.10.2").write_text("")
    done = bridge_path()
    check(done.returncode != 0 and "g++" in done.stderr, f"a new Qt is a new build: {done.stdout!r} {done.stderr!r}")

if failures:
    for failure in failures:
        print("FAIL", failure)
    print("TESTS FAILED calendar_bridge_test")
    sys.exit(1)
print("TESTS PASSED calendar_bridge_test")
