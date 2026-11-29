#!/usr/bin/env python3
"""Generate the offline MAC registry from IEEE public assignments, atomically."""
import csv
import io
import pathlib
import re
import time
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[1]
TARGET = ROOT / "Switchyard/Resources/oui.txt"
REGISTRIES = {
    6: "https://standards-oui.ieee.org/oui/oui.csv",
    7: "https://standards-oui.ieee.org/oui28/mam.csv",
    9: "https://standards-oui.ieee.org/oui36/oui36.csv",
}
def refresh():
    result = {}
    for size, url in REGISTRIES.items():
        for attempt in range(3):
            try:
                req = urllib.request.Request(url, headers={"User-Agent": "Switchyard registry updater"})
                with urllib.request.urlopen(req, timeout=30) as response:
                    content = response.read().decode("utf-8-sig")
                rows = {}
                for row in csv.DictReader(io.StringIO(content)):
                    prefix = row["Assignment"].strip().upper()
                    vendor = " ".join(row["Organization Name"].split())
                    if re.fullmatch(r"[0-9A-F]{%d}" % size, prefix) and vendor:
                        rows[prefix] = vendor
                if len(rows) < (10000 if size == 6 else 1000):
                    raise ValueError("Unexpectedly small IEEE registry")
                result.update(rows)
                break
            except (OSError, UnicodeError, ValueError, KeyError):
                if attempt == 2:
                    raise
                time.sleep(2 ** attempt)
    tmp = TARGET.with_suffix(".tmp")
    tmp.write_text("".join(f"{prefix}\t{vendor}\n" for prefix, vendor in sorted(result.items())), encoding="utf-8")
    tmp.replace(TARGET)
    print(f"Bundled {len(result)} IEEE MAC assignments")

if __name__ == "__main__":
    refresh()
