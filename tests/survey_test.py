"""The survey of the public sheets (tools/collecte.py), on invented databases: nothing is asked of Blizzard."""
import sqlite3
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "tools"))
import collecte  # noqa: E402

tmp = Path(tempfile.mkdtemp())
us = sqlite3.connect(tmp / "joueurs-us.sqlite")
us.executescript(collecte.SCHEMA)
us.executemany("insert into joueurs (id, slug, nom, niveau) values (?, ?, ?, ?)",
               [(1, "alma-vive", "Alma Vive", 60), (2, "bob-brun", "Bob Brun", 20), (3, "cid-roc", "Cid Roc", 30), (4, "dan-dur", "Dan Dur", 50)])
us.executemany("insert into guildes (slug, nom, etat) values (?, ?, ?)", [("les-essais", "Les Essais", 200), ("rien", None, 404)])
us.commit()
us.close()


class Invented:
    """Blizzard as the survey sees it: one name taken here, one too young, one hidden, the others unknown."""
    calls = 0

    def get(self, path):
        Invented.calls += 1
        answers = {"alma-vive": (200, {"id": 77, "name": "Alma", "surname": "Vive", "level": 60, "guild": {"name": "Hic Est Loot"}}),
                   "bob-brun": (200, {"id": 78, "name": "Bob", "surname": "Brun", "level": 5}),
                   "cid-roc": (403, None)}
        return answers.get(path.rsplit("/", 1)[-1], (404, None))


work = collecte.Collector(Invented(), tmp / "joueurs.sqlite", minutes=5)
work.db.execute("insert into joueurs (id, slug, nom, niveau) values (90, 'dan-dur', 'Dan Dur', 40)")
others = [tmp / "joueurs-us.sqlite"]
with ThreadPoolExecutor(4) as pool:
    work.snowball(pool, others)
    first = Invented.calls
    work.snowball(pool, others)
db = work.db
assert first == 3, f"a name known here is not asked: {first}"
assert Invented.calls == first, "a name is asked once a month, not at every survey"
assert db.execute("select nom, guilde from joueurs where id = 77").fetchone() == ("Alma Vive", "Hic Est Loot")
assert db.execute("select count(*) from joueurs where id = 78").fetchone()[0] == 0, "under level 10: Blizzard publishes nothing"
assert db.execute("select origine from guildes where slug = 'hic-est-loot'").fetchone() == ("noms",), "the guild it brings is read next"
db.execute("update essais set le = ?", (int(time.time()) - 31 * 86400,))
db.commit()
work.forget()
assert db.execute("select count(*) from essais").fetchone()[0] == 0, "a month later, the names are tried again"

# Honorable kills: every week for those who can be met in PvP, every four weeks for the others.
now = int(time.time())
fresh = collecte.Collector(Invented(), tmp / "kills.sqlite", minutes=5)
fresh.db.executemany("insert into joueurs (id, slug, nom, niveau, vh, releve) values (?, ?, ?, ?, ?, ?)", [
    (1, "low-ten-days", "Low Ten", 20, None, now - 10 * 86400),
    (2, "high-ten-days", "High Ten", 45, None, now - 10 * 86400),
    (3, "killer-ten-days", "Killer Ten", 15, 3, now - 10 * 86400),
    (4, "low-month", "Low Month", 20, 0, now - 26 * 86400),
    (5, "never-read", "Never Read", 12, None, 0),
    (6, "high-yesterday", "High Yesterday", 60, 50, now - 86400)])
asked = []
fresh.api.get = lambda path: (asked.append(path.split("/")[4]), (404, None))[1]
with ThreadPoolExecutor(4) as pool:
    fresh.fighters(pool)
assert sorted(asked) == ["high-ten-days", "killer-ten-days", "low-month", "never-read"], asked

# The owner's journal, as the game writes it, with or without indentation: only invented players.
for indent in ("\t", "    ", ""):
    lines = ['GrudgeLedgerDB = {', '["players"] = {', '["guid:Player-1-0000ABCD"] = {', '["name"] = "Alpha",', '["surname"] = "Lune",',
             '["notes"] = {', '["name"] = "pas un joueur",', '},', '},', '["guid:Player-1-00000EF0"] = {', '["guild"] = "X",', '},', '},', '}']
    found = collecte.journal_players("\n".join(indent * min(i, 3) + line for i, line in enumerate(lines)))
    assert found == {0xABCD: "Alpha Lune", 0xEF0: None}, (repr(indent), found)
print("PASS survey: names of other regions tried once a month, players and guilds kept, the journal read in any layout")

# Blizzard's token door: a 502 or a silence is asked again (it stopped the US survey on 13/12 and 16/12),
# a refused key is not.
import io  # noqa: E402
import json  # noqa: E402
from urllib.error import HTTPError, URLError  # noqa: E402

import api_forever  # noqa: E402


class Door:
    def __init__(self, answers):
        self.answers, self.asked = list(answers), 0

    def __call__(self, request, timeout=None):
        self.asked += 1
        answer = self.answers.pop(0)
        if isinstance(answer, Exception):
            raise answer
        return io.BytesIO(json.dumps({"access_token": answer, "expires_in": 86399}).encode())


def bad(code):
    return HTTPError("https://oauth.battle.net/token", code, "", {}, io.BytesIO())


real_urlopen, real_sleep, slept = api_forever.urlopen, api_forever.time.sleep, []
api_forever.time.sleep = slept.append
try:
    door = api_forever.urlopen = Door([bad(502), URLError("timed out"), "jeton"])
    api = api_forever.Api("id", "secret")
    api.login()
    assert api.token == "jeton" and door.asked == 3, "a 502 then a silence, then the token"
    assert slept == [1, 2], f"a short wait between tries: {slept}"

    door = api_forever.urlopen = Door([bad(401)])
    try:
        api_forever.Api("id", "secret").login()
        raise AssertionError("a refused key must stop the survey")
    except HTTPError as exc:
        assert exc.code == 401 and door.asked == 1

    door = api_forever.urlopen = Door([bad(503)] * 3)
    try:
        api_forever.Api("id", "secret").login(attempts=3)
        raise AssertionError("a door closed for good must stop the survey")
    except HTTPError as exc:
        assert exc.code == 503 and door.asked == 3
finally:
    api_forever.urlopen, api_forever.time.sleep = real_urlopen, real_sleep
print("token door: OK")
