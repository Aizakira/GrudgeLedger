"""Write the data addon of a region: the public sheets of the players who fight the most, packed for the game.

Usage: python tools/pack_players.py survey.sqlite output-folder [--region eu] [--most 45000] [--without ids.txt]

The survey is made with Blizzard's official API (its table "joueurs": number, level, class, race, sex, side,
guild, honorable kills, rank, and the sheet as JSON [gear, trees, stats, looks]). The game cannot reach the
internet, so the sheets travel with the addon, like Raider.IO's.

Everything is text in base 91, read only when a player is looked at (PublicSheets.lua): no table per player,
about 200 bytes each. No player name is written, only Blizzard's number of the character, which the game gives
to every addon. Blizzard's terms allow thirty days: older sheets are not packed, and the addon stops showing a
sheet on its thirtieth day. --without: numbers of the players who asked to be left out, one per line.
"""
import argparse
import json
import re
import sqlite3
import time
from pathlib import Path

ADDON = Path(__file__).resolve().parent.parent / "GrudgeLedger"
DIGITS = "".join(chr(c) for c in range(35, 127) if c != 92)
EPOCH = 1767225600  # 1 January 2026
KEEP_DAYS = 30
PER_CHUNK = 1000
CLASSES = {1: "WARRIOR", 2: "PALADIN", 3: "HUNTER", 4: "ROGUE", 5: "PRIEST", 7: "SHAMAN", 8: "MAGE", 9: "WARLOCK", 11: "DRUID"}
# The order of the journal's slots; the projectiles have none.
SLOTS = ("HEAD", "NECK", "SHOULDER", "SHIRT", "CHEST", "WAIST", "LEGS", "FEET", "WRIST", "HANDS", "FINGER_1", "FINGER_2",
         "TRINKET_1", "TRINKET_2", "BACK", "MAIN_HAND", "OFF_HAND", "RANGED", "TABARD")
# Name in the survey, characters, multiplier. The addon has the same list (PublicSheets.lua).
STATS = (("health", 3, 1), ("power", 3, 1), ("armor", 3, 1), ("bonus_armor", 2, 1), ("strength", 2, 1), ("agility", 2, 1),
         ("stamina", 2, 1), ("intellect", 2, 1), ("spirit", 2, 1), ("attack_power", 2, 1), ("spell_power", 2, 1),
         ("main_hand_dps", 2, 10), ("crit", 2, 50), ("dodge", 2, 50), ("parry", 2, 50), ("block", 2, 50))
CRIT = {"HUNTER": ("ranged_crit",), "PRIEST": ("spell_crit",), "MAGE": ("spell_crit",), "WARLOCK": ("spell_crit",),
        "WARRIOR": ("melee_crit",), "ROGUE": ("melee_crit",)}


def digits(value, width):
    """Base 91, most significant first; a value too large for its width is capped."""
    value = min(max(int(value), 0), 91 ** width - 1)
    text = ""
    for _ in range(width):
        value, rest = divmod(value, 91)
        text = DIGITS[rest] + text
    return text


def quoted(text):
    return '"' + re.sub(r'[\x00-\x1f\x7f"\\]', lambda m: "\\%03d" % ord(m[0]), text) + '"'


def catalog():
    """Talent numbers per class, in the order of the addon's own catalogue."""
    result, current = {}, None
    for line in (ADDON / "DossierTalentData.lua").read_text(encoding="utf-8").splitlines():
        if name := re.match(r"\s*([A-Z]+) = \{", line):
            current = result[name[1]] = []
        elif node := re.match(r"\s*\{(\d+),\d+,\d+,\d+,(\d+),", line):
            current.append(int(node[1]))
    assert set(result) == set(CLASSES.values()), sorted(result)
    return result


class Numbered:
    """Each different value once; number 0 says none."""
    def __init__(self):
        self.seen = {}

    def __call__(self, value):
        return self.seen.setdefault(value, len(self.seen) + 1) if value else 0


def pack(rows, region, now):
    """rows: (id, level, class, race, sex, side, guild, kills, rank, read at, sheet)."""
    talents, pieces, bonuses, guilds = catalog(), Numbered(), Numbered(), Numbered()
    chunks, keys, unknown = [], [], 0
    for start in range(0, len(rows), PER_CHUNK):
        body, index = "", ""
        for player, level, class_id, race, sex, side, guild, kills, rank, read, sheet in rows[start:start + PER_CHUNK]:
            gear, trees, stats, looks = (json.loads(sheet) + [{}])[:4]
            token = CLASSES[class_id]
            stats["crit"] = max((stats.get(k, 0) for k in CRIT.get(token, ("melee_crit", "spell_crit"))), default=0)
            ranks = {t[0]: t[1] for tree in trees for t in tree[2]}
            unknown += len(set(ranks) - set(talents[token]))
            index += digits(player, 5) + digits(len(body), 3)
            body += (digits((read - EPOCH) // 3600, 3) + digits(level, 1) + digits(class_id, 1) + digits(race or 0, 2)
                     + digits(sex or 0, 1) + digits({"ALLIANCE": 1, "HORDE": 2}.get(side, 0), 1) + digits(guilds(guild), 3)
                     + digits(kills or 0, 3) + digits(rank or 0, 1) + digits(stats.get("power_type", -1) + 1, 1))
            body += "".join(digits(round(stats[k] * by) + 1 if k in stats else 0, width) for k, width, by in STATS)
            order = [min(ranks.get(t, 0), 5) for t in talents[token]]
            order += [0] * (len(order) % 2)
            body += "".join(digits(a * 6 + b, 1) for a, b in zip(order[::2], order[1::2]))
            for slot in SLOTS:
                piece = gear.get(slot)
                body += digits(pieces((*piece[:3], bonuses(tuple(piece[3:])))) if piece else 0, 3)
            body += "".join(digits(i, 1) + digits(looks[slot], 3) for i, slot in enumerate(SLOTS) if looks.get(slot))
        assert len(body) < 91 ** 3
        chunks.append(body)
        keys.append(index)
    assert all(piece[0] < 91 ** 3 and piece[1] < 91 ** 3 and piece[2] < 91 ** 2 for piece in pieces.seen)
    assert len(pieces.seen) < 91 ** 3 and len(bonuses.seen) < 91 ** 2 and len(guilds.seen) < 91 ** 3
    names, at = "", ""
    for name in guilds.seen:
        at += digits(len(names.encode()), 4)
        names += name + "\n"
    lines = ["-- Public character sheets. Source: Blizzard's official Armory API. Made by tools/pack_players.py.",
             "GrudgeLedgerPublicData = {", f"format = 1, region = {quoted(region)}, made = {now}, epoch = {EPOCH}, count = {len(rows)},",
             "talents = {" + ", ".join(f"{k} = {quoted(' '.join(map(str, v)))}" for k, v in sorted(talents.items())) + "},",
             "pieces = " + quoted("".join(digits(i, 3) + digits(e, 3) + digits(c, 2) + digits(b, 2) for i, e, c, b in pieces.seen)) + ",",
             "bonuses = {" + ", ".join(quoted(":".join(map(str, b))) for b in bonuses.seen) + "},",
             "guilds = " + quoted(names) + ",", "guildAt = " + quoted(at) + ",",
             "keys = {", *(quoted(k) + "," for k in keys), "},", "sheets = {", *(quoted(c) + "," for c in chunks), "},", "}", ""]
    return "\n".join(lines), unknown


def toc(region):
    main = (ADDON / "GrudgeLedger.toc").read_text(encoding="utf-8-sig")
    value = lambda name: re.search(rf"^## {name}:\s*(.+?)\s*$", main, re.M)[1]
    return f"""## Interface: {value("Interface")}
## Title: Grudge Ledger: Armory ({region.upper()})
## Title-frFR: Grudge Ledger : Armurerie ({region.upper()})
## Title-esES: Grudge Ledger: Armería ({region.upper()})
## Title-esMX: Grudge Ledger: Armería ({region.upper()})
## Title-deDE: Grudge Ledger: Arsenal ({region.upper()})
## Title-ptBR: Grudge Ledger: Arsenal ({region.upper()})
## Notes: Public sheets of players (gear, talents, statistics), from Blizzard's official Armory.
## Notes-frFR: Fiches publiques de joueurs (équipement, talents, statistiques), venues de l'Armurerie officielle de Blizzard.
## Notes-esES: Fichas públicas de jugadores (equipo, talentos, estadísticas), de la Armería oficial de Blizzard.
## Notes-esMX: Fichas públicas de jugadores (equipo, talentos, estadísticas), de la Armería oficial de Blizzard.
## Notes-deDE: Öffentliche Spielerbögen (Ausrüstung, Talente, Werte) aus Blizzards offiziellem Arsenal.
## Notes-ptBR: Fichas públicas de jogadores (equipamento, talentos, atributos), do Arsenal oficial da Blizzard.
## Author: {value("Author")}
## Version: {value("Version")}
## Dependencies: GrudgeLedger
## LoadOnDemand: 1
## IconTexture: {value("IconTexture")}

Data.lua
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("survey", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--region", choices=("eu", "us", "kr", "tw"), default="eu")
    parser.add_argument("--most", type=int, default=45000)
    parser.add_argument("--without", type=Path)
    args = parser.parse_args()
    now = int(time.time())
    left_out = set(map(int, args.without.read_text().split())) if args.without and args.without.exists() else set()
    with sqlite3.connect(f"{args.survey.resolve().as_uri()}?mode=ro", uri=True) as db:
        rows = db.execute("""select id, niveau, classe, race, sexe, faction, guilde, vh, rang, fiche_le, fiche from joueurs
                             where fiche is not null and fiche_le > ? order by vh desc, id""", (now - KEEP_DAYS * 86400,)).fetchall()
    rows = sorted([r for r in rows if r[0] not in left_out and r[2] in CLASSES][:args.most])
    if not rows:
        raise SystemExit("No sheet to pack.")
    text, unknown = pack(rows, args.region, now)
    folder = args.output / f"GrudgeLedgerData_{args.region.upper()}"
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "Data.lua").write_text(text, encoding="utf-8", newline="\n")
    (folder / f"{folder.name}.toc").write_text(toc(args.region), encoding="utf-8", newline="\n")
    size = len(text.encode())
    print(f"{folder}: {len(rows)} sheets, {size} bytes, {size / len(rows):.0f} each, {unknown} talents unknown to the addon")


if __name__ == "__main__":
    main()
