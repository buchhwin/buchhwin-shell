#!/usr/bin/env python3
"""Unit test for `checks.py private`: what counts as private data in a file.

The samples are put together from pieces, so this file itself holds none of
what it looks for and passes the check it tests."""

import importlib.util
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("checks", ROOT / "scripts" / "lib" / "checks.py")
checks = importlib.util.module_from_spec(spec)
spec.loader.exec_module(checks)

failures = []


def kinds(text, homes=()):
    return [kind for _line, kind in checks.private_findings(text, homes)]


def expect(text, found, message, homes=()):
    actual = kinds(text, homes)
    if actual != found:
        failures.append(f"{message}: expected {found}, got {actual}")


def j(*parts):
    return "".join(parts)


# Places: the shapes the shell itself writes (settings.json, Open-Meteo).
expect(j('{ "weather": { "lat": 48.', '5734, "lon": 13.', '4597 } }'), ["a coordinate", "a coordinate"],
       "lat/lon keys in a settings.json")
expect(j('"latitude": 48.', '573,\n"longitude": 13.', '459'), ["a coordinate", "a coordinate"],
       "three decimals under latitude/longitude, over two lines")
expect(j("lat=48.", "573&lon=13.", "459"), ["a coordinate", "a coordinate"], "in a URL")
expect(j('{ "lat": 48.', '57, "lon": 13.', '46 }'), [], "two decimals, as invented fixtures keep them")
expect(j("48.", "1234, 13.", "1234"), ["coordinates"], "a pair written side by side")
expect(j("Qt.rgba(0.", "075, 0.", "086, 0.114)"), [], "short decimal pairs in code")
expect("readonly property real notchEpsilon: 0.25", [], "a name that ends in -lon is no longitude")
expect(j("latitude: 52.", "52437, longitude: 13.", "41053"), [], "a public place listed as one")
expect(j('"lat": 48.', '5734  // private-data: invented'), [], "a line marked as invented")
# Keys and tokens.
expect(j("-----BEGIN OPENSSH ", "PRIVATE KEY-----"), ["a private key"], "a PEM private key")
expect(j("-----BEGIN ", "PRIVATE KEY-----"), ["a private key"], "a PKCS#8 one")
expect(j("-----BEGIN PUBLIC", " KEY-----"), [], "a public key is fine")
expect(j("token=gh", "p_", "a1B2" * 9), ["a GitHub token"], "a GitHub token")
# WireGuard keys by their shape (32 bytes of base64), whatever names them.
key = j("Ab+/" * 10, "Ab", "w", "=")
expect(j("Private", "Key = ", "A" * 43, "="), ["a WireGuard key"], "a WireGuard private key")
expect(j("Public", "Key = ", "A" * 43, "="), [], "a WireGuard public key is fine")
expect(j("Preshared", "Key = ", key), ["a WireGuard key"], "a preshared key")
expect(j("private", "key = ", key), ["a WireGuard key"], "in lower case, as the helper reads it")
expect(j("private-", "key=", key), ["a WireGuard key"], "a NetworkManager keyfile's private-key=")
expect(j('{"private', '": "', key, '"}'), ["a WireGuard key"], "the helper's JSON answer")
expect(j('"private', 'Key": "', key, '"'), ["a WireGuard key"], "the Settings form's state")
expect(j('{"public": "', key, '", "private": "', key, '"}'), ["a WireGuard key"], "the public half of a pair is fine, the private one is not")
expect(j('"public', 'Key": "', key, '"'), [], "a public key in JSON is fine")
expect(j('integrity="sha', '256-', key, '"'), [], "a SHA-256 digest has the same shape")
expect(j("x = ", "A" * 42, "B="), [], "a last character that leaves bits set is no key")
expect(j("x = ", "A" * 50, "="), [], "part of a longer base64 run is no key")
expect(j("Private", "Key = ", key, "  # private-data: invented"), [], "an invented key marked as one")
# Addresses.
expect(j("mail me: jane.doe", "@", "uni-somewhere.de"), ["an e-mail address"], "an e-mail address")
expect(j("someone", "@", "example.org and ci", "@", "example.invalid"), [], "reserved domains name no one")
expect(j("app-x", "@", "autostart.service"), [], "a systemd unit is no address")
expect(j("git", "@", "github.com:owner/repo.git"), [], "an SSH remote is no address")
expect(j("sudo.x86_64", "@", "1.9.17-3.p2.fc"), [], "a package version is no address")
# This user's home.
home = "/home/" + "jane"
expect(f"cp {home}/x.png .", ["this user's home directory"], "this user's home", homes=[home])
expect(f"cp {home}doe/x.png .", [], "another directory that starts the same", homes=[home])
expect("cp /home/u/x.png .", [], "a fixture's home", homes=[home])
# Where.
found = checks.private_findings(j("one\ntwo\n", '"lon": 13.', "4597\n"))
if found != [(3, "a coordinate")]:
    failures.append(f"the line is named: {found}")
if not isinstance(checks.own_homes(), list):
    failures.append("own_homes is a list")

# Unpushed commit messages: a clone with an upstream, one commit pushed and two
# not; only the two are read, each by its short hash.
import subprocess
import tempfile

with tempfile.TemporaryDirectory() as tmp:
    remote, clone = pathlib.Path(tmp) / "remote.git", pathlib.Path(tmp) / "clone"
    git = ["git", "-c", "user.name=test", "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false"]
    subprocess.run(["git", "init", "-q", "--bare", str(remote)], check=True)
    subprocess.run(["git", "clone", "-q", str(remote), str(clone)], check=True, capture_output=True)
    subprocess.run(git + ["-C", str(clone), "commit", "-q", "--allow-empty", "-m", j("pushed: jane.doe", "@", "uni-somewhere.de")], check=True)
    if checks.unpushed_messages(clone) != []:
        failures.append("without an upstream no message is read")
    subprocess.run(git + ["-C", str(clone), "push", "-q", "-u", "origin", "HEAD:main"], check=True, capture_output=True)
    subprocess.run(git + ["-C", str(clone), "commit", "-q", "--allow-empty", "-m", "first\n\nplain prose"], check=True)
    subprocess.run(git + ["-C", str(clone), "commit", "-q", "--allow-empty", "-m", j("second\n\nmail me: jane.doe", "@", "uni-somewhere.de")], check=True)
    messages = checks.unpushed_messages(clone)
    shorts = subprocess.run(["git", "-C", str(clone), "log", "--format=%h", "-2"], capture_output=True, text=True, check=True).stdout.split()
    if [short for short, _message in messages] != shorts:
        failures.append(f"the two unpushed commits, newest first, by short hash: {messages}")
    elif [kinds(message) for _short, message in messages] != [["an e-mail address"], []]:
        failures.append(f"the address in the newer message is found: {messages}")

if failures:
    for failure in failures:
        print("FAIL checks private:", failure)
    print(f"TESTS FAILED checks_private ({len(failures)})")
    sys.exit(1)
print("TESTS PASSED checks_private")
