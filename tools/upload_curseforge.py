"""Send a checked ZIP to CurseForge, through its Upload API (the way most addons publish).

Usage: python tools/upload_curseforge.py ZIP --project ID --game-version NAME --name "Grudge Ledger ..." [--changelog TEXT | --changelog-file FILE]
The token is read from CURSEFORGE_TOKEN (a repository secret), never written. --game-version is the name CurseForge
shows for the client (as chosen by hand when uploading); the script finds its number. Prints nothing secret.
"""
import argparse
import json
import os
import sys
import uuid
from pathlib import Path
from urllib.error import HTTPError
from urllib.request import Request, urlopen

API = "https://wow.curseforge.com/api"
AGENT = "GrudgeLedger-publisher/1.0"


def call(path, token, body=None, kind=None):
    headers = {"X-Api-Token": token, "User-Agent": AGENT}
    if kind:
        headers["Content-Type"] = kind
    try:
        with urlopen(Request(API + path, data=body, headers=headers), timeout=600) as answer:
            return json.loads(answer.read() or b"null")
    except HTTPError as error:
        sys.exit(f"CurseForge refused {path}: {error.code} {error.read()[:500].decode('utf-8', 'replace')}")


def game_version(token, wanted):
    versions = call("/game/versions", token)
    found = [v["id"] for v in versions if wanted in (v.get("name"), v.get("slug"))]
    if not found:
        names = sorted({v.get("name") for v in versions if v.get("name")}, key=str)
        sys.exit(f"No CurseForge game version named {wanted!r}. Some names: {names[-40:]}")
    return found[:1]


def multipart(fields, file):
    boundary = uuid.uuid4().hex
    parts = []
    for name, value in fields.items():
        parts.append(f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode())
    parts.append(f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="{file.name}"\r\n'
                 'Content-Type: application/zip\r\n\r\n'.encode() + file.read_bytes() + b"\r\n")
    parts.append(f"--{boundary}--\r\n".encode())
    return b"".join(parts), f"multipart/form-data; boundary={boundary}"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("zip", type=Path)
    parser.add_argument("--project", required=True)
    parser.add_argument("--game-version", required=True)
    parser.add_argument("--name", required=True)
    parser.add_argument("--changelog", default="")
    parser.add_argument("--changelog-file", type=Path, help="read the changelog from a file (several lines)")
    args = parser.parse_args()
    token = os.environ.get("CURSEFORGE_TOKEN")
    if not token:
        sys.exit("CURSEFORGE_TOKEN is missing.")
    if not args.project.isdigit():
        sys.exit("--project is the number CurseForge shows on the project page (About this project, Project ID).")
    changelog = args.changelog_file.read_text(encoding="utf-8") if args.changelog_file else args.changelog
    metadata = {"changelog": changelog, "changelogType": "text", "displayName": args.name,
                "gameVersions": game_version(token, args.game_version), "releaseType": "release"}
    body, kind = multipart({"metadata": json.dumps(metadata)}, args.zip)
    answer = call(f"/projects/{args.project}/upload-file", token, body, kind)
    print(f"Sent to CurseForge: {args.name} (file {answer.get('id') if isinstance(answer, dict) else answer}).")


if __name__ == "__main__":
    main()
