"""Accès à l'API officielle de Blizzard pour World of Warcraft: Forever.

Le secret de la clé est demandé une fois au propriétaire, puis gardé chiffré par Windows (DPAPI) : seul son
compte Windows, sur ce PC, peut le relire. Il n'est jamais affiché ni écrit en clair. Ailleurs (GitHub Actions),
les variables d'environnement BLIZZARD_CLIENT_ID et BLIZZARD_CLIENT_SECRET.
"""
import base64
import ctypes
import getpass
import json
import os
import threading
import time
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import quote
from urllib.request import Request, urlopen

AGENT = "GrudgeLedger-data/0.1"
KEY = Path(os.environ.get("LOCALAPPDATA", ".")) / "GrudgeLedger" / "cle-api.bin"


class Blob(ctypes.Structure):
    _fields_ = [("size", ctypes.c_uint32), ("data", ctypes.POINTER(ctypes.c_char))]


def _dpapi(name, raw):
    source, target = Blob(len(raw), ctypes.create_string_buffer(raw, len(raw))), Blob()
    if not getattr(ctypes.windll.crypt32, name)(ctypes.byref(source), None, None, None, None, 1, ctypes.byref(target)):
        raise OSError(f"Windows refuse {name}")
    try:
        return ctypes.string_at(target.data, target.size)
    finally:
        free = ctypes.windll.kernel32.LocalFree
        free.argtypes = [ctypes.c_void_p]
        free(target.data)


def protect(raw):
    return _dpapi("CryptProtectData", raw)


def unprotect(raw):
    return _dpapi("CryptUnprotectData", raw)


def key(ask=True, path=KEY):
    client, secret = os.environ.get("BLIZZARD_CLIENT_ID"), os.environ.get("BLIZZARD_CLIENT_SECRET")
    if client and secret:
        return client, secret, False
    if path.is_file():
        return (*json.loads(unprotect(path.read_bytes())), False)
    if not ask:
        raise SystemExit("Pas de clé : BLIZZARD_CLIENT_ID et BLIZZARD_CLIENT_SECRET, ou une clé enregistrée sur ce PC (remember).")
    client = input("Identifiant de la clé (Client ID) : ").strip()
    secret = getpass.getpass("Secret de la clé (rien ne s'affiche quand tu le colles) : ").strip()
    return client, secret, True


def remember(client, secret, path=KEY):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(protect(json.dumps([client, secret]).encode()))


class Api:
    """One token, a steady pace under Blizzard's limit, a pause when it asks for one."""

    def __init__(self, client, secret, region="eu", locale="en_US", per_second=8):
        self.client, self.secret, self.region, self.locale = client, secret, region, locale
        self.gap, self.next, self.lock = 1 / per_second, 0, threading.Lock()
        self.token, self.until, self.calls = None, 0, 0

    def login(self, attempts=8):
        """A new token. Blizzard's door sometimes answers 502 or nothing for a moment: one such answer stopped
        a five-hour survey on 13/12 and 16/12, so it is asked again for about two minutes before giving up.
        A refused key (401, 403) gives up at once."""
        basic = base64.b64encode(f"{self.client}:{self.secret}".encode()).decode()
        for attempt in range(attempts):
            request = Request("https://oauth.battle.net/token", data=b"grant_type=client_credentials",
                              headers={"Authorization": "Basic " + basic, "User-Agent": AGENT})
            try:
                with urlopen(request, timeout=20) as response:
                    answer = json.loads(response.read())
                self.token, self.until = answer["access_token"], time.time() + answer.get("expires_in", 3600) - 120
                return
            except HTTPError as exc:
                if exc.code != 429 and exc.code < 500:
                    raise
                problem = exc
            except (URLError, OSError, ValueError) as exc:
                problem = exc
            if attempt < attempts - 1:
                time.sleep(2 ** attempt)
        raise problem

    def get(self, path, namespace="profile-forever"):
        """(status, data): 200 and the answer, or the refusal's number and None."""
        for attempt in range(4):
            with self.lock:
                if not self.token or time.time() > self.until:
                    self.login()
                wait = self.next - time.monotonic()
                if wait > 0:
                    time.sleep(wait)
                self.next = time.monotonic() + self.gap
                self.calls += 1
            request = Request(f"https://{self.region}.api.blizzard.com{path}?namespace={namespace}-{self.region}&locale={self.locale}",
                              headers={"Authorization": "Bearer " + self.token, "User-Agent": AGENT})
            try:
                with urlopen(request, timeout=20) as response:
                    return response.status, json.loads(response.read(16_000_000))
            except HTTPError as exc:
                if exc.code == 401 and attempt == 0:
                    self.until = 0
                elif exc.code == 429 or exc.code >= 500:
                    time.sleep(2 ** attempt)
                else:
                    return exc.code, None
                status = exc.code
            except (URLError, OSError, ValueError) as exc:
                status = type(exc).__name__
                time.sleep(2 ** attempt)
        return status, None


def slug(name):
    """A name as Blizzard writes it in an address."""
    return quote("-".join(name.replace("'", "").replace("’", "").lower().split()), safe="")
