"""Pack invented players with tools/pack_players.py, then read them back with the addon's own Lua (public_sheets.lua)."""
from pathlib import Path
import json
import sqlite3
import subprocess
import sys
import tempfile
import time

work = Path(__file__).resolve().parent.parent
sys.path[:0] = [str(work / "test-runtime"), str(work / "tools")]
from lupa.lua51 import LuaRuntime
import pack_players as packer

NOW = int(time.time())
talents = packer.catalog()
assert all(len(v) == len(set(v)) > 40 for v in talents.values())
# Every digit the packer writes is a character Lua reads as itself.
assert len(packer.DIGITS) == 91 and "\\" not in packer.DIGITS and '"' not in packer.DIGITS

full = [{"HEAD": [226935, 2544, 11], "NECK": [22403, 0, 0], "WRIST": [11764, 0, 1, 12975, 13899], "FINGER_1": [17045, 0, 11],
         "MAIN_HAND": [276632, 8217, 0], "AMMO": [2512, 0, 0]},
        [[1, 9, [[talents["MAGE"][0], 5, 1], [talents["MAGE"][1], 3, 1]]], [2, 1, [[talents["MAGE"][-1], 1, 1]]]],
        {"health": 3535, "power": 5838, "power_type": 0, "armor": 929, "bonus_armor": 40, "attack_power": 20, "spell_power": 311,
         "main_hand_dps": 30.1, "strength": 30, "agility": 35, "intellect": 327, "stamina": 163, "spirit": 178,
         "melee_crit": 6.4, "spell_crit": 8.68, "dodge": 5.0, "defense": 300},
        {"HEAD": 134110, "MAIN_HAND": 19019}]
rows = [(320517, 60, 8, 1, 3, "ALLIANCE", "Les Corbeaux d’Été", 3623, 9, NOW - 2 * 86400, json.dumps(full)),
        (181292039, 12, 1, 95, 2, "HORDE", None, 0, None, NOW - 3600, json.dumps([{}, [], {"health": 10 ** 9}, {}]))]
rows += [(1000000 + 7 * i, 60, 4, 2, 2, "HORDE", f"Guilde {i % 40}", i, 1, NOW - 86400,
          json.dumps([{"CHEST": [1000 + i, 0, 0]}, [], {"health": i, "power": 100, "power_type": 3}, {}])) for i in range(2500)]
old = (5, 60, 8, 1, 2, "HORDE", None, 1, 1, NOW - 31 * 86400, json.dumps(full))
left_out = (6, 60, 8, 1, 2, "HORDE", None, 10 ** 9, 1, NOW, json.dumps(full))
strange = (7, 60, 6, 1, 2, "HORDE", None, 10 ** 9, 1, NOW, json.dumps(full))

with tempfile.TemporaryDirectory() as folder:
    folder = Path(folder)
    db = sqlite3.connect(folder / "survey.sqlite")
    db.execute("""create table joueurs (id integer, niveau integer, classe integer, race integer, sexe integer, faction text,
                  guilde text, vh integer, rang integer, fiche_le integer, fiche text)""")
    db.executemany("insert into joueurs values (?,?,?,?,?,?,?,?,?,?,?)", [*rows, old, left_out, strange])
    db.commit()
    db.close()
    (folder / "ids.txt").write_text("6\n")
    subprocess.run([sys.executable, "-X", "utf8", str(work / "tools" / "pack_players.py"), str(folder / "survey.sqlite"), str(folder),
                    "--region", "eu", "--without", str(folder / "ids.txt")], check=True)
    made = folder / "GrudgeLedgerData_EU"
    assert sorted(p.name for p in made.iterdir()) == ["Data.lua", "GrudgeLedgerData_EU.toc"]
    toc = (made / "GrudgeLedgerData_EU.toc").read_text(encoding="utf-8")
    main = (work / "GrudgeLedger" / "GrudgeLedger.toc").read_text(encoding="utf-8-sig")
    for line in ("Interface", "Version"):
        assert next(l for l in main.splitlines() if l.startswith(f"## {line}:")) in toc.splitlines()
    assert "## LoadOnDemand: 1" in toc and "Blizzard" in toc
    text = (made / "Data.lua").read_text(encoding="utf-8")
    runtime = LuaRuntime(unpack_returned_tuples=True)
    runtime.globals().TEST_ROOT = (work / "GrudgeLedger").as_posix()
    runtime.globals().TEST_WORK = work.as_posix()
    runtime.globals().TEST_DATA = (made / "Data.lua").as_posix()
    runtime.globals().TEST_NOW = NOW
    runtime.globals().print = lambda *args: print(*args, flush=True)
    runtime.execute((work / "tests" / "public_sheets.lua").read_text(encoding="utf-8"), name="public_sheets.lua")
