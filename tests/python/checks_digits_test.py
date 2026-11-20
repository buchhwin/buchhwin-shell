#!/usr/bin/env python3
"""Unit test for `checks.py digits`: a reading shown outside DigitText (round 22)."""

import importlib.util
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("checks", ROOT / "scripts" / "lib" / "checks.py")
checks = importlib.util.module_from_spec(spec)
spec.loader.exec_module(checks)

failures = []


def expect(source, found, message):
    actual = checks.digit_problems(source)
    if actual != found:
        failures.append(f"{message}: expected {found}, got {actual}")


expect('ShellText {\n    text: PowerService.percent + "%"\n}\n', [(2, "ShellText")], "a percent in the font")
expect('Text {\n    text: rate.toFixed(1) + " W"\n}\n', [(2, "Text")], "a fixed value with a unit")
expect('Text {\n    text: Math.round(v) + " px"\n}\n', [(2, "Text")], "a rounded value with a unit")
expect('DigitText {\n    text: PowerService.percent + "%"\n}\n', [], "a DigitText is the rule")
expect('NotchDigits { text: v + "%" }\n', [], "the notch's digits, on one line")
expect('ShellText {\n    text: level + "%"  // digits: font - beside its own level\n}\n', [], "a reason on the line")
expect('ShellText {\n    text: "Battery"\n}\n', [], "words alone")
expect('ShellText {\n    text: count + " apps"\n}\n', [], "a count inside words is not looked for")
expect('Item {\n    DigitText {\n        text: v + "%"\n    }\n    ShellText {\n        text: v + "%"\n    }\n}\n',
       [(6, "ShellText")], "the nearest element decides")
# Round 23: a one-line element was not looked at.
expect('Row {\n    ShellText { text: Math.round(v * 100) + "%"; role: "small" }\n}\n', [(2, "ShellText")],
       "a reading in a one-line element")
expect('DigitText {\n    ShellText { text: v + "%" }\n}\n', [(2, "ShellText")],
       "the element opened on the line decides, not the one above it")
expect('ShellText { role: "small"; text: v + "%" }\n', [(1, "ShellText")], "after a `;`")
expect('ShellText { text: v + "%"; role: "small" }  // digits: font - beside its own level\n', [],
       "a one-line element with its reason")
expect('Item {\n    subtitle: v + "%"\n}\n', [], "only `text:` is looked at (a WidgetBase label is drawn by DigitText)")

real = checks.check_digits()
if real:
    failures.append(f"the repository has {real} number(s) outside DigitText without a reason")

if failures:
    print("\n".join(failures))
    print("TESTS FAILED checks_digits_test")
    sys.exit(1)
print("TESTS PASSED checks_digits_test")
