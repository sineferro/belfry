"""Mends two things in a machine that scaffold wrote: mend.py TREE MACHINE SYSTEM

The labels of slots and sockets. The sanitizer hides what a machine says of its place. It leaves the plain ones, such as SXM1, and
takes others for such a place, as P1-DIMMA1. This puts back the labels whose form it knows.

The writes. The dump has no headers, so nothing in it says what may be written. The system, which takes what the server
boots from, gets a style that allows it."""
import json
import os
import re
import sys

PLAIN = re.compile(r"Mellanox CX7 P1p1 \(OSFP1\)|RISER \d slot \d \(\d+\)|P[12]-DIMM[A-H][12]")
START = '  - path: "%s"\n'


def resource(path):
    """Where in the machine's text the resource begins and ends"""
    at = text.index(START % path)
    end = text.find("\n  - path: ", at)
    return at, len(text) if end < 0 else end + 1


tree, machine, system = sys.argv[1:]
with open(machine, encoding="ascii") as f:
    text = f.read()
words = {}
for at, _, files in sorted(os.walk(tree)):
    path = "/" + os.path.relpath(at, tree)
    if "index.json" not in files or "?" in path or path.startswith("/redfish/v1/JsonSchemas/"):
        continue
    with open(f"{at}/index.json", encoding="utf-8") as f:
        source = f.read()
    labels = re.findall(r'"ServiceLabel": ("[^"]*")', source)
    if not labels:
        continue
    start, end = resource(path)
    found = re.findall(r'ServiceLabel: (?!null$)"?([^"\n]+)', text[start:end], re.M)
    if len(found) != len(labels):
        sys.exit(f"{path}: other labels than were expected")
    for word, label in zip(found, map(json.loads, labels)):
        if word == label:
            continue
        if not PLAIN.fullmatch(label) or not word.startswith("host-") or words.setdefault(word, label) != label:
            sys.exit(f"{path}: other labels than were expected")
for word, label in words.items():
    text = text.replace(word, label)
style = text[text.index("  bmc:\n"):text.index("resources:\n")]
written = style.replace("  bmc:\n", "  written:\n").replace("    headers:\n", '    headers:\n      - [Allow, "GET, PATCH"]\n')
text = text.replace(style, style + written)
start, end = resource(system)
text = text[:start] + text[start:end].replace("    style: bmc\n", "    style: written\n", 1) + text[end:]
with open(machine, "w", encoding="ascii") as f:
    f.write(text)
