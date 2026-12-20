#!/usr/bin/env python3
"""Sets the app version in pubspec.yaml, so the APK you build reports it.

  python tools/set_version.py 1.0.4        # next build number is picked for you
  python tools/set_version.py 1.0.4 20     # or choose the build number yourself

The version a phone shows comes from this file at build time, not from the admin
page. The admin's Version field must match what you set here.
"""
import pathlib, re, sys

if len(sys.argv) < 2 or not re.fullmatch(r"\d+\.\d+\.\d+", sys.argv[1]):
    sys.exit("usage: python tools/set_version.py 1.0.4 [build-number]")
p = pathlib.Path(__file__).resolve().parent.parent / "pubspec.yaml"
s = p.read_text(encoding="utf-8")
m = re.search(r"^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$", s, re.M)
if not m:
    sys.exit("could not find a 'version: x.y.z+n' line in pubspec.yaml")
build = int(sys.argv[2]) if len(sys.argv) > 2 else int(m.group(2)) + 1
if build <= int(m.group(2)) and sys.argv[1] == m.group(1):
    sys.exit(f"build number must be higher than {m.group(2)}")
p.write_text(s[:m.start()] + f"version: {sys.argv[1]}+{build}" + s[m.end():], encoding="utf-8")
print(f"pubspec.yaml is now {sys.argv[1]}+{build}")
print("Build the APK again, then type", sys.argv[1], "in the admin Version field.")
