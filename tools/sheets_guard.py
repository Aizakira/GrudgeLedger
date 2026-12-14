"""Before an automatic publication: never fewer sheets by mistake, and the changelog CurseForge shows.

Usage: python tools/sheets_guard.py PACKED_FOLDER published.json [--write] [--notes FILE] [--out FILE]
Reads the count of each GrudgeLedgerData_<region>/Data.lua. Stops (code 1) when the whole falls by more than a tenth,
or a region by more than a quarter, against the last publication: a lost cache or a refused key would otherwise
replace good sheets with few. --write records this publication. --notes: the version's release notes
(docs/release-notes/<version>.en.txt), put before the line on the sheets, so players read what changed (owner,
14/12/2026). --out writes the whole changelog to a file. With GITHUB_OUTPUT, gives "changelog" (the sheets line).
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


def option(name):
    if name in sys.argv and sys.argv.index(name) + 1 < len(sys.argv):
        return Path(sys.argv[sys.argv.index(name) + 1])
    return None


def full_changelog(line, notes):
    """The version's notes first (when there are some), then the line on the sheets."""
    text = notes.read_text(encoding="utf-8").replace("\r\n", "\n").strip() if notes and notes.is_file() else ""
    return f"{text}\n\n{line}\n" if text else f"{line}\n"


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
    out = option("--out")
    if out:
        out.write_text(full_changelog(changelog, option("--notes")), encoding="utf-8")
    print(changelog)
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as out:
            out.write(f"changelog={changelog}\n")


if __name__ == "__main__":
    main()
