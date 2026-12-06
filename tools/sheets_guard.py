"""Before an automatic publication: never fewer sheets by mistake, and the changelog CurseForge shows.

Usage: python tools/sheets_guard.py PACKED_FOLDER published.json [--write]
Reads the count of each GrudgeLedgerData_<region>/Data.lua. Stops (code 1) when the whole falls by more than a tenth,
or a region by more than a quarter, against the last publication: a lost cache or a refused key would otherwise
replace good sheets with few. --write records this publication. With GITHUB_OUTPUT, gives "changelog".
"""
import json
import os
import re
import sys
from pathlib import Path

NAMES = {"eu": ("Europe", "Europe"), "us": ("Amériques", "Americas"), "kr": ("Corée", "Korea"), "tw": ("Taïwan", "Taiwan")}


def counts(folder):
    found = {}
    for data in sorted(Path(folder).glob("GrudgeLedgerData_*/Data.lua")):
        head = data.read_text(encoding="utf-8")[:2000]
        match = re.search(r'region = "([a-z]{2})", made = \d+, epoch = \d+, count = (\d+)', head)
        if match:
            found[match[1]] = int(match[2])
    return found


def spaced(n):
    return f"{n:,}".replace(",", " ")


def main():
    folder, record = Path(sys.argv[1]), Path(sys.argv[2])
    new = counts(folder)
    if not new:
        sys.exit(f"No packed sheets in {folder}.")
    old = json.loads(record.read_text(encoding="utf-8")) if record.is_file() else {}
    if "--write" in sys.argv:
        record.write_text(json.dumps(new), encoding="utf-8")
        return
    if old and sum(new.values()) < 0.9 * sum(old.values()):
        sys.exit(f"Not published: {sum(new.values())} sheets against {sum(old.values())} last time.")
    for region, before in old.items():
        if new.get(region, 0) < 0.75 * before:
            sys.exit(f"Not published: {region} has {new.get(region, 0)} sheets against {before} last time.")
    order = [r for r in NAMES if r in new]
    french = ", ".join(f"{NAMES[r][0]} {spaced(new[r])}" for r in order)
    english = ", ".join(f"{NAMES[r][1]} {spaced(new[r])}" for r in order)
    changelog = f"Fiches de l’Armurerie mises à jour ({french}). Armory sheets updated ({english})."
    print(changelog)
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as out:
            out.write(f"changelog={changelog}\n")


if __name__ == "__main__":
    main()
