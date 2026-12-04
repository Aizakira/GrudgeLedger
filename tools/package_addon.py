"""Build a checked ZIP from the selected repository's committed addon files.

Usage: python tools/package_addon.py [repository] [--data folder]
--data: where tools/pack_players.py wrote GrudgeLedgerData_<region>, added next to the addon. Without it, the
addon is complete but comes without public sheets.
"""
import argparse
from pathlib import Path
import re
import stat
import subprocess
import time
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
parser.add_argument("repository", nargs="?", default=".")
parser.add_argument("--data", type=Path)
args = parser.parse_args()
repo = Path(args.repository)
commit = subprocess.check_output(
    ["git", "-C", repo, "rev-parse", "--verify", "HEAD^{commit}"], text=True
).strip()
dist = Path("dist")
dist.mkdir(exist_ok=True)
with TemporaryDirectory(dir=dist) as temp:
    archive = Path(temp).resolve() / "addon.zip"
    subprocess.run(
        ["git", "-C", repo, "archive", "--format=zip", "-o", archive, commit, "GrudgeLedger/"],
        check=True,
    )
    with ZipFile(archive) as package:
        if bad := package.testzip():
            raise ValueError(f"ZIP integrity check failed for {bad}")
        files = set()
        for entry in package.infolist():
            name = entry.filename
            parts = name.rstrip("/").split("/")
            if parts[0] != "GrudgeLedger" or "\\" in name or ":" in name or stat.S_ISLNK(entry.external_attr >> 16):
                raise ValueError(f"Unsafe addon archive entry: {name}")
            if any(not part or part.startswith(".") or part.lower() in {"wtf", "savedvariables"} for part in parts):
                raise ValueError(f"Unexpected addon archive entry: {name}")
            if parts[-1].lower() == "grudgeledger.lua" or name.lower().endswith(".bak"):
                raise ValueError(f"Unexpected addon archive entry: {name}")
            if not entry.is_dir() and entry.file_size:
                files.add(name)
        toc = package.read("GrudgeLedger/GrudgeLedger.toc").decode("utf-8-sig")
        lines = [line.strip() for line in toc.splitlines()]
        versions = [line.removeprefix("## Version:").strip() for line in lines if line.startswith("## Version:")]
        if len(versions) != 1 or not re.fullmatch(r"(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}", versions[0]):
            raise ValueError("Expected one major.minor.patch addon version in GrudgeLedger.toc")
        entries = [line.replace("\\", "/") for line in lines if line and not line.startswith("#")]
        if not entries:
            raise ValueError("No files listed in GrudgeLedger.toc")
        for required in ["LICENSE", "CREDITS.txt", *entries]:
            if f"GrudgeLedger/{required}" not in files:
                raise ValueError(f"Missing or empty addon file: {required}")
    sheets = sorted(args.data.glob("GrudgeLedgerData_*")) if args.data else []
    if args.data and not sheets:
        raise ValueError(f"No GrudgeLedgerData_<region> folder in {args.data}")
    with ZipFile(archive, "a", ZIP_DEFLATED) as package:
        for folder in sheets:
            name = folder.name
            if not re.fullmatch(r"GrudgeLedgerData_(?:EU|US|KR|TW)", name) or {p.name for p in folder.iterdir()} != {"Data.lua", f"{name}.toc"}:
                raise ValueError(f"Unexpected data folder: {name}")
            if f"## Version: {versions[0]}" not in (folder / f"{name}.toc").read_text(encoding="utf-8").splitlines():
                raise ValueError(f"{name} was not packed for version {versions[0]}")
            body = (folder / "Data.lua").read_text(encoding="utf-8")
            made = int(re.search(r"^format = 1, .*?made = (\d+)", body, re.M)[1])
            # Sheets live thirty days after their reading: a version starts with fresh ones.
            if not 0 <= time.time() - made < 3 * 86400:
                raise ValueError(f"{name} was not packed in the last three days: run tools/pack_players.py again")
            for file in (f"{name}.toc", "Data.lua"):
                entry = ZipInfo(f"{name}/{file}", time.gmtime(made)[:6])
                entry.compress_type, entry.external_attr = ZIP_DEFLATED, 0o644 << 16
                package.writestr(entry, (folder / file).read_bytes())
                files.add(entry.filename)
    target = dist / f"GrudgeLedger-{versions[0]}.zip"
    archive.replace(target)
print(f"Verified {target} ({len(files)} files, commit {commit})")
