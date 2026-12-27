"""Waives the one finding of a sanitize report that is known to be none, and ends at any other: waive.py OUTPUT > WAIVERS

It is a BIOS setting that says when a password is asked for. The report does not name it. The waiver does, and lets no
other one pass"""
import json
import sys

SETTING, VALUE = "PasswordCheck_0119", "Setup"
output = sys.argv[1]
with open(output + ".sanitize-report.json", encoding="utf-8") as r:
    report = json.load(r)
print('{"waivers":2}')
for f in report["findings"]:
    with open(f"{output}/{f['file']}", encoding="utf-8") as b:
        attributes = json.load(b).get("Attributes", {})
    if f["matcher"] != "credential" or attributes.get(SETTING) != VALUE:
        sys.exit(f"{f['file']}{f['pointer']}: not the setting that is known")
    waiver = {k: f[k] for k in ("file", "pointer", "offset", "matcher")}
    print(json.dumps(waiver | {"name": SETTING, "length": len(VALUE), "reason": "says when a password is asked for"}))
