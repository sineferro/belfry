"""Mends what sanitizing and scaffold leave in the card's machine: mend.py TREE MACHINE

From the published tree come back the card's part number, which names the product and not the unit, and the three answers that are
errors. Two GUIDs, which hold a MAC address that the sanitizer does not see, are made up from an address that it made up.

The rest is ours: what may be written, as the tree has no headers, and three things that the published answers lack. They are the
protocols that an image comes over, the host's rshim switch and the entries of the event log."""
import json
import re
import sys

SYSTEM, MANAGER = "/redfish/v1/Systems/Bluefield", "/redfish/v1/Managers/Bluefield_BMC"
CARD, UPDATE = "/redfish/v1/Chassis/Card1", "/redfish/v1/UpdateService"
LOG = SYSTEM + "/LogServices/EventLog"
WRITTEN = (SYSTEM + "/Bios/Settings", SYSTEM + "/Settings", SYSTEM + "/SecureBoot", MANAGER + "/NetworkProtocol",
           MANAGER + "/Oem/Nvidia")
FAILED = ("/redfish/v1/Chassis/Bluefield_ERoT/Certificates/CertChain", "/redfish/v1/ComponentIntegrity",
          UPDATE + "/SoftwareInventory")
SWITCH = f"""\
        "#HostRshim.Set":
          Parameters:
            - AllowableValues: [Enabled, Disabled]
              DataType: String
              Name: HostRshim
              Required: true
          target: "{SYSTEM}/Oem/Nvidia/Actions/HostRshim.Set"
"""
ENTRIES = f"""\
  - path: "{LOG}/Entries"
    style: bmc
    body:
      "@odata.id": "{LOG}/Entries"
      "@odata.type": "#LogEntryCollection.LogEntryCollection"
      Members: []
      "Members@odata.count": 0
      Name: "System Event Log Entries"
"""


def source(path):
    with open(f"{tree}{path}/index.json", encoding="utf-8") as f:
        return f.read()


def change(path, pattern, new):
    """Changes the one place in the resource at path that the pattern finds"""
    global text
    at = text.index(f'  - path: "{path}"\n')
    end = text.find("\n  - path: ", at) + 1 or len(text)
    body, n = re.subn(pattern, lambda m: new, text[at:end], flags=re.M)
    if n != 1:
        sys.exit(f"{path}: another answer than was expected")
    text = text[:at] + body + text[end:]


tree, machine = sys.argv[1:]
with open(machine, encoding="ascii") as f:
    text = f.read()

part = json.loads(source(CARD))["PartNumber"].strip()
if not re.fullmatch(r"900-9D3B6-00CV-[A-Z0-9]{2,3}", part):
    sys.exit("another part number than was expected")
for member in "PartNumber", "SKU":
    change(CARD, rf"(?<=^      {member}: ).*", part)

mac = re.search(r"MACAddress: \"?([0-9A-Fa-f:]{17})", text[text.index(f'  - path: "{CARD}/NetworkAdapters'):])[1]
digits = mac.replace(":", "").lower()
guid = ":".join(re.findall("....", digits[:6] + "0300" + digits[6:]))
for name in "DPU_NODE", "DPU_SYS_IMAGE":
    change(f"{UPDATE}/FirmwareInventory/{name}", r"(?<=^      Version: ).*", f'"{guid}"')

for path in WRITTEN:
    change(path, "^    style: bmc$", "    style: written")
change(UPDATE, r"^ *- \[SCP\]$", "            - SCP\n            - HTTP\n            - HTTPS")
change(SYSTEM + "/Oem/Nvidia", "^      Actions:\n", "      Actions:\n" + SWITCH)
change(SYSTEM + "/Oem/Nvidia", '^      Mode: ""$', '      HostRshim: Disabled\n      Mode: ""')
change(LOG, r"\Z", ENTRIES)

style = text[text.index("  bmc:\n"):text.index("resources:\n")]
written = style.replace("  bmc:\n", "  written:\n").replace("    headers:\n", '    headers:\n      - [Allow, "GET, PATCH"]\n')
failures = "errors:\n  error:\n    contentType: application/json\nfailures:\n" + "".join(
    f'  - path: "{path}"\n    status: 500\n    form: error\n    body: {json.dumps(source(path))}\n' for path in FAILED)
text = text.replace(style, style + written + failures)
with open(machine, "w", encoding="ascii") as f:
    f.write(text)
