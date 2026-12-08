"""Relevé des joueurs de Forever pour les fiches livrées avec l'addon, par l'API officielle de Blizzard.

Usage : python -X utf8 tools/collecte.py --bases DOSSIER [--region eu] [--minutes 15] [--fiches 150000] [--mots liste.txt]
                                         [--sans-guildes] [--carnet --jeu DOSSIER_FOREVER] [--bilan]
  --bases   le dossier des bases, une par région (joueurs.sqlite pour l'Europe, joueurs-us.sqlite...). Jamais dans
            le dépôt : ce sont de vrais joueurs (GitHub Actions les garde dans son cache).
  --carnet  ajoute les guildes citées dans le carnet du propriétaire (à lancer par lui, avec --jeu), puis dit combien
            de joueurs de son carnet sont couverts. Les joueurs du carnet qu'aucune guilde connue n'a donnés sont
            demandés à Blizzard par leur nom. Seuls des nombres sont affichés, rien du carnet n'est enregistré
            sauf les guildes et les joueurs que Blizzard publie (un joueur seulement si Blizzard confirme son numéro).
  --sans-guildes  ne cherche ni noms ni guildes nouvelles : lit seulement ce qui attend.
  --bilan   n'interroge rien, dit seulement où on en est.
La clé : BLIZZARD_CLIENT_ID et BLIZZARD_CLIENT_SECRET, ou celle que Windows garde sur le PC du propriétaire.
Reprend où il s'était arrêté.

Ordre de travail : les noms réels des autres régions essayés ici (boule de neige), les guildes connues et leurs
membres, les victoires honorables de chacun, puis la fiche complète de ceux qui se battent le plus. Il y a bien trop
de personnages pour les livrer tous : un ennemi utile à connaître est d'abord un joueur qui en tue d'autres.
"""
import argparse
import json
import re
import sqlite3
import time
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.parse import unquote

from api_forever import Api, key, slug

LEVEL = 10            # below it, Blizzard publishes nothing
REGIONS = ("eu", "us", "kr", "tw")
FIGHT_LEVEL = 40      # from it, a sheet even without any honorable kill
ROSTER_DAYS, SHEET_DAYS = 3, 3
BATCH = 64
# Names many guilds of every game take: a start without anyone's journal, and a measure of how many are found.
WORDS = """nightfall vengeance valhalla horde alliance legacy eternal phoenix exodus genesis apocalypse asylum ascension
redemption retribution invictus nemesis chaos order legion immortal immortals imperium dominion elysium olympus avalon
camelot ragnarok odyssey oblivion eclipse twilight dawn sunrise horizon aurora nova supernova stardust infinity zenith
apex vertex nexus vortex cataclysm havoc mayhem anarchy rebellion resistance revolution uprising outlaws renegades
mercenaries vanguard sentinels guardians crusaders templars inquisition brotherhood fellowship conclave covenant
coalition syndicate cartel mafia gang bandits pirates vikings spartans samurai ninjas assassins reapers ravens wolves
wolfpack bears dragons vipers scorpions sharks casual casuals noobs legends heroes champions elite method progress
hardcore softcore pve pvp onlyfans afk lol wtf gg ez homeless dads boomers veterans oldschool nostalgia vanilla classic
forever blackout blackrock stormwind orgrimmar ironforge undercity darnassus azeroth kalimdor lordaeron stormrage
defias scarlet argent dawn kirin tor bloodlust windfury frostbite fireball shadow darkness light lumiere sombre renaissance
heritage fureur vengeurs gardiens chevaliers loups corbeaux taverne alcool apero saucisson camembert fromage
bier kneipe feierabend schatten licht sturm drachen hermandad leyenda nocturna fenix imperio dragones""".split()

# Blizzard's terms (section 2, item 18): nothing kept longer than 30 days without being read again.
KEEP_DAYS = 30

SCHEMA = """
create table if not exists guildes (slug text primary key, nom text, faction text, regle text, membres integer,
  releve integer default 0, etat integer, origine text);
create table if not exists joueurs (id integer primary key, slug text, nom text, niveau integer, classe integer,
  race integer, sexe integer, faction text, guilde text, connexion integer, vh integer, rang integer,
  releve integer default 0, etat integer, fiche text, fiche_le integer default 0);
create index if not exists joueurs_vh on joueurs (vh);
-- Names of other regions already asked here, found or not: asked again a month later.
create table if not exists essais (slug text primary key, etat integer, le integer);
"""


def chunks(rows):
    for i in range(0, len(rows), BATCH):
        yield rows[i:i + BATCH]


def gear(answer):
    """Per slot: item, enchantment, context, bonuses. The client knows the name, the icon and the numbers."""
    result = {}
    for item in answer.get("equipped_items", []):
        enchant = next((e.get("enchantment_id") for e in item.get("enchantments", [])
                        if (e.get("enchantment_slot") or {}).get("id", 0) == 0), 0)
        result[item["slot"]["type"]] = [item["item"]["id"], enchant or 0, item.get("context") or 0, *item.get("bonus_list", [])]
    return result


def looks(answer):
    """What others see of it, slot by slot: the item whose appearance hides the real one."""
    return {i["slot"]["type"]: i["transmog"]["item"]["id"] for i in answer.get("equipped_items", [])
            if ((i.get("transmog") or {}).get("item") or {}).get("id")}


def trees(answer):
    """The active group: per tree its number, its points, then talent and rank."""
    groups = answer.get("specialization_groups", [])
    active = next((g for g in groups if g.get("is_active")), groups[0] if groups else {})
    return [[t["specialization"]["id"], t.get("spent_points", 0),
             [[v["talent"]["id"], v.get("talent_rank", 1), v["spell_tooltip"]["spell"]["id"]] for v in t.get("talents", [])
              if v.get("talent") and (v.get("spell_tooltip") or {}).get("spell")]]
            for t in active.get("specializations", [])]


NUMBERS = ("health", "power", "bonus_armor", "attack_power", "spell_power", "main_hand_dps")
PARTS = ("strength", "agility", "intellect", "stamina", "spirit", "armor", "defense")
RATES = ("melee_crit", "ranged_crit", "spell_crit", "dodge", "parry", "block")


def stats(answer):
    result = {k: round(answer[k], 1) for k in NUMBERS if isinstance(answer.get(k), (int, float))}
    if isinstance(answer.get("power_type"), dict):
        result["power_type"] = answer["power_type"].get("id")
    for k in PARTS:
        if isinstance(answer.get(k), dict) and "effective" in answer[k]:
            result[k] = round(answer[k]["effective"], 1)
    for k in RATES:
        if isinstance(answer.get(k), dict) and answer[k].get("value"):
            result[k] = round(answer[k]["value"], 2)
    return result


class Collector:
    def __init__(self, api, path, minutes=15):
        self.api, self.end = api, time.monotonic() + minutes * 60
        self.db = sqlite3.connect(path, timeout=120)
        self.db.executescript(SCHEMA)
        self.forget()

    def forget(self):
        old = int(time.time()) - KEEP_DAYS * 86400
        self.db.execute("update joueurs set fiche = null where fiche is not null and fiche_le < ?", (old,))
        self.db.execute("""delete from joueurs where releve < ? and fiche_le < ?
                           and (guilde is null or guilde not in (select nom from guildes where nom is not null and releve >= ?))""", (old, old, old))
        self.db.execute("delete from essais where le < ?", (old,))
        self.db.commit()

    def late(self):
        return time.monotonic() > self.end

    def add_guilds(self, names, origin):
        rows = {(unquote(slug(n)), origin) for n in names if n and len(n) <= 60}
        self.db.executemany("insert or ignore into guildes (slug, origine) values (?, ?)", rows)
        self.db.commit()

    def guilds(self, pool):
        now = int(time.time())
        # A guild Blizzard does not know is asked again a month later.
        rows = [r[0] for r in self.db.execute(
            "select slug from guildes where releve < ? and (etat is null or etat = 200 or releve < ?) order by releve, origine",
            (now - ROSTER_DAYS * 86400, now - 30 * 86400))]
        for part in chunks(rows):
            if self.late():
                return
            for name, (status, data) in zip(part, pool.map(lambda s: self.api.get(f"/data/wow/guild/{slug(s)}/roster"), part)):
                if status not in (200, 403, 404):
                    continue
                members = [m["character"] for m in (data or {}).get("members", []) if m.get("character", {}).get("id")]
                guild = (data or {}).get("guild", {})
                self.db.execute("update guildes set nom = ?, faction = ?, membres = ?, releve = ?, etat = ? where slug = ?",
                                (guild.get("name"), guild.get("faction", {}).get("type"), len(members), now, status, name))
                self.db.executemany(
                    """insert into joueurs (id, slug, nom, niveau, classe, race, faction, guilde) values (?, ?, ?, ?, ?, ?, ?, ?)
                       on conflict (id) do update set slug = excluded.slug, nom = excluded.nom, niveau = excluded.niveau,
                       faction = excluded.faction, guilde = excluded.guilde""",
                    [(c["id"], unquote(c.get("slug") or slug(f"{c.get('name', '')} {c.get('surname', '')}")),
                      f"{c.get('name', '')} {c.get('surname', '')}".strip(), c.get("level"),
                      c.get("playable_class", {}).get("id"), c.get("playable_race", {}).get("id"),
                      c.get("faction", {}).get("type"), guild.get("name"))
                     for c in members if (c.get("level") or 0) >= LEVEL])
            self.db.commit()

    def fighters(self, pool):
        """Honorable kills, the highest levels first. Those who can be met in PvP (level FIGHT_LEVEL or more, or a kill
        already) are read again every week; the others, far more numerous since the snowball (08/12: 448 070 players in
        Europe), every four weeks: a week for everyone no longer fits in the time of a survey."""
        now = int(time.time())
        rows = self.db.execute("""select id, slug from joueurs where releve < case when niveau >= ? or vh > 0 then ? else ? end
                                  order by releve, niveau desc, id""", (FIGHT_LEVEL, now - 7 * 86400, now - 25 * 86400)).fetchall()
        for part in chunks(rows):
            if self.late():
                return
            for (player, _), (status, data) in zip(part, pool.map(
                    lambda r: self.api.get(f"/profile/wow/character/{slug(r[1])}/pvp-summary"), part)):
                if status not in (200, 403, 404):
                    continue
                same = status == 200 and data.get("character", {}).get("id") == player
                self.db.execute("update joueurs set vh = ?, rang = ?, releve = ?, etat = ? where id = ?",
                                (data.get("honorable_kills") if same else None, data.get("pvp_rank") if same else None, now,
                                 200 if same else 409 if status == 200 else status, player))
            self.db.commit()

    def sheets(self, pool, most):
        """The whole sheet of those who kill most, and of everyone from level FIGHT_LEVEL: a player met in the world may
        never have killed anyone (05/12, owner's journal). Those found by name come first: no roster gives them again.
        Nothing is read again while they have not played since."""
        now = int(time.time())
        rows = self.db.execute("""select id, slug, connexion, fiche_le from joueurs where etat = 200 and fiche_le < ?
                                  and id in (select id from joueurs where vh > 0 or niveau >= ? order by vh desc, niveau desc limit ?)
                                  order by fiche_le, guilde is not null, vh desc""", (now - SHEET_DAYS * 86400, FIGHT_LEVEL, most)).fetchall()

        def sheet(row):
            player, name, played, read = row
            base = f"/profile/wow/character/{slug(name)}"
            status, data = self.api.get(base)
            if status != 200:
                return status, None, None
            if data.get("id") != player:
                return 409, None, None
            if read and data.get("last_login_timestamp") == played:
                return 200, data, None
            parts = [self.api.get(f"{base}/{p}") for p in ("equipment", "specializations", "statistics")]
            if any(s not in (200, 404) for s, _ in parts):
                return 0, None, None
            worn, talents, numbers = (d or {} for _, d in parts)
            body = [gear(worn), trees(talents), stats(numbers), looks(worn)]
            return 200, data, json.dumps(body, separators=(",", ":"))

        for part in chunks(rows):
            if self.late():
                return
            for (player, *_), (status, data, text) in zip(part, pool.map(sheet, part)):
                if status == 0 or status not in (200, 403, 404, 409):
                    continue
                if status != 200:
                    # Gone or hidden: Blizzard's terms ask for the sheet to go too.
                    self.db.execute("update joueurs set etat = ?, fiche = null, fiche_le = ? where id = ?", (status, now, player))
                    continue
                self.db.execute("""update joueurs set niveau = ?, classe = coalesce(?, classe), race = ?, sexe = ?, faction = coalesce(?, faction),
                                   guilde = ?, connexion = ?, fiche_le = ?, fiche = coalesce(?, fiche) where id = ?""",
                                (data.get("level"), data.get("character_class", {}).get("id"), data.get("race", {}).get("id"),
                                 {"MALE": 2, "FEMALE": 3}.get(data.get("gender", {}).get("type")), data.get("faction", {}).get("type"),
                                 data.get("guild", {}).get("name"), data.get("last_login_timestamp"), now, text, player))
            self.db.commit()

    def snowball(self, pool, others):
        """Real names of the other regions, asked here: one in twenty-four is taken here too, and the guild it brings is
        almost always unknown (06/12: 1 500 US names in Europe, 63 found, their 25 guilds all new). Guessing guild names
        had found about 3 % of the players; a name found brings its guild, and the guild all its members."""
        now = int(time.time())
        known = {s for s, in self.db.execute("select slug from joueurs")}
        known |= {s for s, in self.db.execute("select slug from essais where le >= ?", (now - KEEP_DAYS * 86400,))}
        names = {}
        for path in others:
            with sqlite3.connect(f"{path.resolve().as_uri()}?mode=ro", uri=True) as other:
                for name, in other.execute("select nom from joueurs where nom is not null order by niveau desc"):
                    key_ = unquote(slug(name))
                    if key_ not in known:
                        names.setdefault(key_, name)
        asked, found, guilds = list(names.items()), 0, set()
        for part in chunks(asked):
            if self.late():
                break
            for (key_, name), (status, data) in zip(part, pool.map(lambda r: self.api.get(f"/profile/wow/character/{slug(r[1])}"), part)):
                if status not in (200, 403, 404):
                    continue
                self.db.execute("insert or replace into essais (slug, etat, le) values (?, ?, ?)", (key_, status, now))
                if status == 200 and data.get("id") and (data.get("level") or 0) >= LEVEL:
                    guild = (data.get("guild") or {}).get("name")
                    self.db.execute("insert or ignore into joueurs (id, slug, nom, niveau, classe, race, faction, guilde) values (?, ?, ?, ?, ?, ?, ?, ?)",
                                    (data["id"], key_, f"{data.get('name', '')} {data.get('surname', '')}".strip(), data.get("level"),
                                     data.get("character_class", {}).get("id"), data.get("race", {}).get("id"),
                                     data.get("faction", {}).get("type"), guild))
                    found += 1
                    if guild:
                        guilds.add(guild)
            self.db.commit()
        self.add_guilds(guilds, "noms")
        print(f"Noms des autres régions : {len(asked)} à essayer, {found} trouvés ici, {len(guilds)} guildes qu'ils portent.", flush=True)

    def report(self):
        one = lambda sql, *a: self.db.execute(sql, a).fetchone()[0] or 0
        print(f"Guildes : {one('select count(*) from guildes where etat = 200')} publiées, "
              f"{one('select count(*) from guildes where etat <> 200')} inconnues, {one('select count(*) from guildes where etat is null')} à lire")
        for origin, n, found, members in self.db.execute(
                "select origine, count(*), sum(etat = 200), sum(membres) from guildes where etat is not null group by origine"):
            print(f"  {origin} : {found} trouvées sur {n}, {members or 0} membres")
        print(f"Joueurs de niveau {LEVEL} ou plus : {one('select count(*) from joueurs')}, "
              f"lus : {one('select count(*) from joueurs where etat is not null')}, publiés : {one('select count(*) from joueurs where etat = 200')}")
        for limit in (1, 10, 50, 200, 1000):
            print(f"  au moins {limit} victoires honorables : {one('select count(*) from joueurs where vh >= ?', limit)}")
        n, size = self.db.execute("select count(fiche), avg(length(fiche)) from joueurs").fetchone()
        print(f"Fiches complètes : {n}, {size or 0:.0f} octets en moyenne avant codage")

    def met(self, pool, players, names=()):
        """The players of the owner's journal that no guild gave (no guild, or one never guessed): Forever has one
        realm per region, so Blizzard is asked by name. Kept only when Blizzard confirms the number the game gave."""
        known = {i for i, in self.db.execute("select id from joueurs")}
        asked = [(i, n) for i, n in players.items() if n and i not in known]
        # The names /who gave have no number: any character Blizzard gives under that name is the one.
        slugs = {s for s, in self.db.execute("select slug from joueurs")} | {unquote(slug(n)) for _, n in asked}
        asked += [(None, n) for n in dict.fromkeys(names) if unquote(slug(n)) not in slugs]
        found, why = 0, Counter()
        for part in chunks(asked):
            if self.late():
                why["pas eu le temps"] += len(asked) - sum(why.values()) - found
                break
            for (player, name), (status, data) in zip(part, pool.map(lambda r: self.api.get(f"/profile/wow/character/{slug(r[1])}"), part)):
                if status != 200 or not data.get("id"):
                    why[{404: "inconnus de Blizzard sous ce nom", 403: "cachés"}.get(status, "erreurs")] += 1
                elif player is not None and data.get("id") != player:
                    why["un autre personnage porte ce nom"] += 1
                elif (data.get("level") or 0) < LEVEL:
                    why[f"sous le niveau {LEVEL}"] += 1
                else:
                    self.db.execute("insert or ignore into joueurs (id, slug, nom, niveau, classe, race, faction, guilde) values (?, ?, ?, ?, ?, ?, ?, ?)",
                                    (data["id"], unquote(slug(name)), f"{data.get('name', '')} {data.get('surname', '')}".strip(), data.get("level"),
                                     data.get("character_class", {}).get("id"), data.get("race", {}).get("id"),
                                     data.get("faction", {}).get("type"), data.get("guild", {}).get("name")))
                    found += 1
            self.db.commit()
        print(f"Ton carnet et ton recensement : {len(asked)} joueurs absents des guildes connues, {found} trouvés par leur nom.")
        if why:
            print("  Les autres : " + ", ".join(f"{n} {reason}" for reason, n in why.most_common()) + ".")


# A player of the journal: a key by number, then its own fields, then its closing brace. The game may write the
# file with or without indentation (05/12: read by indentation, no name was found): only the braces are followed.
PLAYER_KEY = re.compile(r'^\["guid:Player-[0-9]+-([0-9A-Fa-f]{1,16})"\] = \{$')
NAME_FIELD = re.compile(r'^\["(name|surname)"\] = "([^"\\]{1,40})",?$')


def journal(game):
    """The owner's save, as the companion reads it: guild names, and the number and name of the players met."""
    guilds, players = Counter(), {}
    for save in (game / "WTF" / "Account").glob("*/SavedVariables/GrudgeLedger.lua"):
        text = save.read_text(encoding="utf-8-sig")
        guilds.update(re.findall(r'^\s*\["guild"\]\s*=\s*"([^"\\]{2,60})",?\s*$', text, re.M))
        players.update(journal_players(text))
    return guilds, players


def saved_strings(text):
    """(path of tables, key, value) of every string of a saved file, as the game writes them."""
    path = []
    for line in text.splitlines():
        line = line.strip()
        if opened := re.match(r'^(?:\["(.+)"\]|([A-Za-z_]\w*)) = \{$', line):
            path.append(opened[1] or opened[2])
        elif re.match(r"^\},?$", line):
            path = path[:-1]
        elif pair := re.match(r'^\["(.+?)"\] = "((?:[^"\\]|\\.)*)",?$', line):
            value = re.sub(r"\\(.)", lambda m: {"t": "\t", "n": "\n"}.get(m[1], m[1]), pair[2])
            yield path, pair[1], value


def census(game, region):
    """What the developers' addon saw in game (GrudgeLedgerDev, Census.lua): guild names, number -> name, and the
    names /who gave, which have no number (name in lower case -> guild)."""
    guilds, players, names = Counter(), {}, {}
    for save in (game / "WTF" / "Account").glob("*/SavedVariables/GrudgeLedgerDev.lua"):
        for path, key, value in saved_strings(save.read_text(encoding="utf-8-sig")):
            if path[:2] != ["GrudgeLedgerDevCensus", region] or len(path) != 3:
                continue
            if path[2] == "players" and re.fullmatch(r"[0-9A-Fa-f]{1,16}", key):
                name, _, guild = value.partition("\t")
                players[int(key, 16)] = name or None
            elif path[2] == "names":
                name, guild = key, value
                names[name] = guild
            else:
                continue
            if guild:
                guilds[guild] += 1
    return guilds, players, names


def journal_players(text):
    """Number -> "name surname" (None when the journal has no name for it)."""
    players, depth, current, inside, parts = {}, 0, None, 0, {}
    for line in text.splitlines():
        line = line.strip()
        if line.endswith("{"):
            depth += 1
            if current is None and (key := PLAYER_KEY.match(line)):
                current, inside, parts = int(key[1], 16), depth, {}
        elif re.fullmatch(r"\},?", line):
            if current is not None and depth == inside:
                name = " ".join(filter(None, (parts.get("name"), parts.get("surname"))))
                if name or current not in players:
                    players[current] = name or players.get(current)
                current = None
            depth -= 1
        elif current is not None and depth == inside and (field := NAME_FIELD.match(line)):
            parts.setdefault(field[1], field[2])
    return players


def coverage(db, guilds, players):
    """How much of a real journal the survey covers. A guild the journal names only once may have been found
    thanks to that very player: the second figure leaves those out, closer to what another user would see."""
    found = honest = fighters = sheets = hidden = alone = 0
    often = {unquote(slug(g)) for g, n in guilds.items() if n > 1}
    for player in players:
        row = db.execute("""select j.vh, j.fiche is not null, g.slug, g.origine, j.etat, j.guilde from joueurs j
                            left join guildes g on g.nom = j.guilde where j.id = ?""", (player,)).fetchone()
        if row:
            found += 1
            honest += row[3] == "mots" or row[2] in often
            fighters += (row[0] or 0) > 0
            sheets += row[1]
            hidden += row[4] not in (None, 200)
            alone += row[5] is None
    print(f"Ton carnet : {len(players)} joueurs, {found} dans le relevé ({alone} sans guilde), {honest} sans compter ceux trouvés "
          f"grâce à toi, {fighters} avec des victoires honorables, {sheets} avec une fiche complète, {hidden} cachés par Blizzard.")
    nameless = sum(1 for n in players.values() if not n) if isinstance(players, dict) else 0
    print(f"  Absents du relevé : {len(players) - found}, dont {nameless} sans nom dans le carnet "
          f"(les autres : niveau inférieur à {LEVEL}, renommés ou effacés).")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--minutes", type=float, default=15)
    parser.add_argument("--carnet", action="store_true")
    parser.add_argument("--bilan", action="store_true")
    parser.add_argument("--mots", type=Path, action="append", default=[], help="un fichier de noms de guildes à essayer, un par ligne (plusieurs possibles)")
    parser.add_argument("--region", choices=("eu", "us", "kr", "tw"), default="eu", help="une base par région")
    parser.add_argument("--fiches", type=int, default=20000, help="nombre de joueurs à fiche complète")
    parser.add_argument("--sans-guildes", action="store_true", help="ne cherche pas de nouvelles guildes : lit seulement ce qui attend")
    parser.add_argument("--bases", type=Path, required=True, help="le dossier des bases, une par région (jamais dans le dépôt)")
    parser.add_argument("--jeu", type=Path, help="le dossier _forever_ du jeu, pour --carnet")
    args = parser.parse_args()
    if args.carnet and not args.jeu:
        parser.error("--carnet demande --jeu")
    api = None if args.bilan else Api(*key(ask=False)[:2], region=args.region, per_second=9)
    base = lambda region: args.bases / ("joueurs.sqlite" if region == "eu" else f"joueurs-{region}.sqlite")
    others = [base(r) for r in REGIONS if r != args.region and base(r).exists()]
    work = Collector(api, base(args.region), minutes=args.minutes)
    guilds, mine, players, names = Counter(), {}, {}, {}
    if args.carnet:
        guilds, mine = journal(args.jeu)
        # What the developers' addon saw in game: the journal's own records win over a mere sighting.
        seen_guilds, seen, names = census(args.jeu, args.region)
        players = {**seen, **{k: v for k, v in mine.items() if v or k not in seen}}
        print(f"Recensement du jeu : {len(seen)} joueurs vus, {len(names)} noms de /qui, {len(seen_guilds)} guildes nommées.")
    if not args.bilan:
        work.add_guilds(WORDS, "mots")
        for words in args.mots:
            work.add_guilds(words.read_text(encoding="utf-8").splitlines(), "mots")
        work.add_guilds(guilds, "carnet")
        # A guild name taken in one region is often taken in another (06/12: 852 of the 1 416 US names also in Europe).
        for path in others:
            with sqlite3.connect(f"{path.resolve().as_uri()}?mode=ro", uri=True) as other:
                work.add_guilds([n for n, in other.execute("select nom from guildes where etat = 200")], "autres régions")
        if args.carnet:
            work.add_guilds(seen_guilds, "vus")
        # A player read since has changed guild: the new one may be unknown to the words.
        work.add_guilds([g for g, in work.db.execute("select distinct guilde from joueurs where guilde is not null")], "joueurs")
        # GitHub's machines are far from Blizzard's: twelve requests in flight made five a second (08/12), not nine.
        with ThreadPoolExecutor(24) as pool:
            # An equal share of what time is left, so that a short run already says something about every step.
            end = work.end
            # The journal's players come after the guilds: only those no roster gave are asked by name.
            steps = [("noms des autres régions", lambda p: work.snowball(p, others)),
                     ("guildes", work.guilds), ("joueurs du carnet", lambda p: work.met(p, players, names)),
                     ("victoires honorables", work.fighters), ("fiches", lambda p: work.sheets(p, args.fiches))]
            if not players and not names:
                del steps[2]
            if args.sans_guildes or not others:
                del steps[0]
            if args.sans_guildes:
                del steps[0]
            for left, (title, step) in zip(range(len(steps), 0, -1), steps):
                work.end = time.monotonic() + (end - time.monotonic()) / left
                print(f"Relevé : {title}...", flush=True)
                step(pool)
        print(f"{api.calls} demandes à Blizzard.")
    work.report()
    if args.carnet:
        coverage(work.db, guilds, mine)
    print("Terminé.")


if __name__ == "__main__":
    main()
