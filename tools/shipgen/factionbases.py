"""Fraktions-Basen fuer Nomad Hive (Enemy Race Manager: Zerg, Protoss, Rote Armee).

User, 2026-12-05: „die Basen der Fraktionen brauchen noch sehr viel mehr Liebe“, „vergiss Mauern nicht“,
„gib dir Muehe mit den Basen“. Statt des Rings zur Laufzeit (erm.build) entwirft der Generator echte Anlagen:

  Zerg       organisch: Brutstaette/Lair/Hive in der Mitte, Gebaeude-Trauben drumherum, Nyduskanaele verstreut,
             Kolonie-Nester (Sunken + Spore) am Rand, jedes mit einem Mauerbogen davor.
  Protoss    geordnet: Pylonen-Raster, Gebaeude an den Pylonen, Nexus in der Mitte, Kanonen-Batterien (Photonen-,
             Abfang-, Saeurekanonen + Schildbatterie) an den Zugaengen, Achteck-Mauer mit Durchgaengen.
  Rote Armee Stuetzpunkt: Mauerrechteck mit Toroeffnungen, Ecktuerme, Tuerme entlang der Mauer, Fabrikreihen innen,
             Artillerie ab mittlerer Groesse, grosse Basen mit zweitem Mauerring.

Mauern haben Tore der Rasse (nh-faction-gate-<rasse>): deren Einheiten laufen durch, alle anderen nicht. Zerg haben keinen
geschlossenen Ring, nur Mauerboegen vor den Nestern.
Groessen: s (Stufe 0–2), m (3–5), l (6–8); dazu kleine Lager (Missions-Ziel „camps“). Gebaeude in ERM-Stufe 1 –
die Mod setzt beim Bau die Stufe der Mission ein und wuerfelt manchmal Qualitaet (scripts/faction-ships.lua).

Ausgabe: Eintraege in scripts/base-designs.lua (class = "base", role = "faction" | "faction-camp",
faction = Rasse, size = s/m/l).
"""

import math
import random

import shipgen as sg
from factiongen import pname, FACTIONS
from shipgen import NORTH, EAST

WALL = "stone-wall"
# Tore (User, 2026-12-05: „Öffnungen durch Vanilla-Tore der Fraktion ersetzen“, dann „Kollision raus für die Fraktion,
# meine Truppen können nicht durch“): nh-faction-gate-<rasse> (prototypes/faction-gates.lua) – die Einheiten der Rasse
# laufen durch, alle anderen nicht. Ersatz ohne ERM/in Blaupausen: Vanilla-Tor. Richtung im Spiel geprüft (Tor über
# einer Nord-Süd-Schiene geht nur mit Osten): waagerechte Mauer → EAST, senkrechte → NORTH.
def gate_name(race):
    return f"nh-faction-gate-{race}"


for _r in ("zerg", "toss", "redarmy"):
    sg.ENT[gate_name(_r)] = (1, 1, False)
    sg.ALT[gate_name(_r)] = "gate"


class Grid:
    """Bauflaeche einer Basis: Felder (u, v) um die Mitte (0, 0), Gebaeude ohne Spiegelung."""

    def __init__(self, tiles, race=None):
        self.tiles = tiles
        self.gate = gate_name(race) if race else "gate"
        self.occ = {}
        self.ents = []
        self.recipes = []

    def foot(self, u, v, w, h):
        return [(u + i, v + j) for i in range(w) for j in range(h)]

    def free(self, u, v, w, h, margin=0):
        for i in range(-margin, w + margin):
            for j in range(-margin, h + margin):
                c = (u + i, v + j)
                inner = 0 <= i < w and 0 <= j < h
                if inner and c not in self.tiles:
                    return False
                if c in self.occ:
                    return False
        return True

    def put(self, name, u, v, direction=NORTH, margin=0):
        w, h, _ = sg.ENT[name]
        if not self.free(u, v, w, h, margin):
            return False
        idx = len(self.ents)
        self.ents.append({"name": name, "u": u, "v": v, "w": w, "h": h, "dir": direction})
        for c in self.foot(u, v, w, h):
            self.occ[c] = idx
        return True

    def put_center(self, name, cx, cy, margin=0):
        """Gebaeude mit Mitte moeglichst bei (cx, cy)."""
        w, h, _ = sg.ENT[name]
        return self.put(name, round(cx - w / 2), round(cy - h / 2), margin=margin)

    def near(self, name, cx, cy, reach=8, margin=1, rng=None):
        """Naechster freier Platz um (cx, cy) im Umkreis `reach` (Spirale), True wenn gesetzt."""
        w, h, _ = sg.ENT[name]
        cands = []
        for du in range(-reach, reach + 1):
            for dv in range(-reach, reach + 1):
                d = du * du + dv * dv
                if d <= reach * reach:
                    cands.append((d + (rng.random() * 2 if rng else 0), du, dv))
        cands.sort()
        for _, du, dv in cands:
            u, v = round(cx - w / 2) + du, round(cy - h / 2) + dv
            if self.put(name, u, v, margin=margin):
                return True
        return False

    def wall_at(self, u, v, gate=None):
        """Mauer, oder Tor in Richtung `gate` (EAST = in waagerechter Mauer, NORTH = in senkrechter)."""
        c = (u, v)
        if c in self.tiles and c not in self.occ:
            self.put(self.gate if gate is not None else WALL, u, v, direction=gate if gate is not None else NORTH)

    def count(self, name):
        return sum(1 for e in self.ents if e["name"] == name)


def blob(rng, R, wobble=0.18, lobes=3):
    """Unregelmaessige Scheibe (Gelaende der Basis)."""
    ph = [rng.uniform(0, 2 * math.pi) for _ in range(lobes)]
    fr = [rng.randint(2, 5) for _ in range(lobes)]
    tiles = set()
    for u in range(-R - 8, R + 9):
        for v in range(-R - 8, R + 9):
            a = math.atan2(v + 0.5, u + 0.5)
            r = R * (1 + sum(wobble / lobes * math.sin(f * a + p) for f, p in zip(fr, ph)))
            if (u + 0.5) ** 2 + (v + 0.5) ** 2 <= r * r:
                tiles.add((u, v))
    return tiles


def square(H):
    return {(u, v) for u in range(-H, H) for v in range(-H, H)}


def arc_walls(g, cx, cy, radius, a_mid, span, thick=1):
    """Mauerbogen um (cx, cy) bei Winkel a_mid ± span/2."""
    steps = max(8, int(radius * span * 3))
    for k in range(steps + 1):
        a = a_mid - span / 2 + span * k / steps
        for t in range(thick):
            u = math.floor(cx + math.cos(a) * (radius + t))
            v = math.floor(cy + math.sin(a) * (radius + t))
            g.wall_at(u, v)


def ring_walls(g, radius, openings, gap, sides=8, thick=1, rot=-math.pi / 8):
    """Vieleck-Mauer (Achteck) mit Toren bei den Winkeln `openings` (Breite `gap` Felder). Standard-Drehung: die
    Seiten bei 0°, 90°, 180°, 270° liegen gerade – Tore nur dort (Vielfache von 90°), schraeg saehen sie kaputt aus."""
    pts = [(math.cos(rot + 2 * math.pi * i / sides), math.sin(rot + 2 * math.pi * i / sides)) for i in range(sides)]
    for t in range(thick):
        r = radius + t
        for i in range(sides):
            (x1, y1), (x2, y2) = pts[i], pts[(i + 1) % sides]
            n = int(r * 2 * math.pi / sides * 2) + 2
            for k in range(n + 1):
                x = (x1 + (x2 - x1) * k / n) * r
                y = (y1 + (y2 - y1) * k / n) * r
                a = math.atan2(y, x)
                hit = [o for o in openings if abs(math.remainder(a - o, 2 * math.pi)) * r < gap / 2 + 0.5]
                if hit:
                    # Tor: Seite bei 0°/180° ist senkrecht (NORTH), bei 90°/270° waagerecht (EAST)
                    vertical = abs(math.cos(hit[0])) > abs(math.sin(hit[0]))
                    g.wall_at(math.floor(x), math.floor(y), gate=NORTH if vertical else EAST)
                    continue
                g.wall_at(math.floor(x), math.floor(y))


SIZES = {"s": 0, "m": 1, "l": 2}


# ---------------------------------------------------------------------------------------------------------------
# Zerg

def zerg_base(rng, size):
    k = SIZES[size]
    R = (19, 27, 37)[k]
    g = Grid(blob(rng, R + 4, wobble=0.25), "zerg")
    Z = lambda b: pname("zerg", b)
    center = ("hatchery", "lair", "hive")[k]
    g.put_center(Z(center), 0, 0, margin=1)
    sup = list(FACTIONS["zerg"]["support"])
    rng.shuffle(sup)
    # Gebaeude-Trauben: 2–3 Gebaeude dicht beieinander, Trauben im Kreis um die Mitte
    n_sup = (2, 5, 8)[k]
    clusters = (1, 2, 3)[k]
    a0 = rng.uniform(0, 2 * math.pi)
    placed = 0
    for c in range(clusters):
        a = a0 + 2 * math.pi * c / clusters + rng.uniform(-0.3, 0.3)
        d = rng.uniform(11, R * 0.5)
        cx, cy = math.cos(a) * d, math.sin(a) * d
        for _ in range(math.ceil(n_sup / clusters)):
            if placed >= n_sup:
                break
            if g.near(Z(sup[placed % len(sup)]), cx, cy, reach=9, margin=0, rng=rng):
                placed += 1
    # Nyduskanaele: Wellen-Quellen weiter draussen
    for i in range((1, 3, 5)[k]):
        a = rng.uniform(0, 2 * math.pi)
        d = rng.uniform(R * 0.45, R * 0.7)
        g.near(Z("nyduspit"), math.cos(a) * d, math.sin(a) * d, reach=6, margin=1, rng=rng)
    # Kolonie-Nester am Rand, je Nest ein Mauerbogen nach aussen
    nests = (4, 6, 9)[k]
    per = (2, 3, 3)[k]
    a0 = rng.uniform(0, 2 * math.pi)
    for i in range(nests):
        a = a0 + 2 * math.pi * i / nests + rng.uniform(-0.15, 0.15)
        d = R * rng.uniform(0.72, 0.85)
        cx, cy = math.cos(a) * d, math.sin(a) * d
        for j in range(per + (1 if size == "l" and rng.random() < 0.5 else 0)):
            name = Z("spore_colony") if (j == per - 1 and rng.random() < 0.6) else Z("sunken_colony")
            g.near(name, cx, cy, reach=6, margin=0, rng=rng)
        arc_walls(g, 0, 0, d + 4, a, span=(7 + 2 * per) / (d + 4), thick=1 if k < 2 else 2)
    return g


# ---------------------------------------------------------------------------------------------------------------
# Protoss

def toss_base(rng, size):
    k = SIZES[size]
    R = (21, 29, 39)[k]
    g = Grid(blob(rng, R + 5, wobble=0.08), "toss")
    T = lambda b: pname("toss", b)
    # immer ein Nexus: die Mission hat die Phase „Nexus zerstören“ (kleine Basen hatten nur ein Tor → Phase sofort erledigt)
    g.put_center(T("nexus"), 0, 0, margin=1)
    # Pylonen-Raster (Abstand 12), die naechsten am Zentrum
    pts = []
    rot = rng.choice([0, math.pi / 4])
    for i in range(-4, 5):
        for j in range(-4, 5):
            if i == 0 and j == 0:
                continue
            x, y = i * 12, j * 12
            x, y = x * math.cos(rot) - y * math.sin(rot), x * math.sin(rot) + y * math.cos(rot)
            if math.hypot(x, y) < R * 0.68:
                pts.append((math.hypot(x, y) + rng.random(), x, y))
    pts.sort()
    pylons = []
    for _, x, y in pts[:(4, 8, 14)[k]]:
        if g.put_center(T("pylon"), x, y, margin=1):
            pylons.append((x, y))
    # Gebaeude an den Pylonen
    sup = list(FACTIONS["toss"]["support"]) + ["gateway", "stargate", "fleet_beacon"]
    rng.shuffle(sup)
    n_sup = (2, 5, 9)[k]
    placed = 0
    order = pylons[:]
    rng.shuffle(order)
    for x, y in order * 2:
        if placed >= n_sup:
            break
        a = math.atan2(y, x) + rng.uniform(-0.8, 0.8)
        if g.near(T(sup[placed % len(sup)]), x + math.cos(a) * 7, y + math.sin(a) * 7, reach=5, margin=0, rng=rng):
            placed += 1
    # Tore auf den geraden Seiten (klein: zwei gegenueber), Kanonen-Batterien links und rechts davon,
    # gross zusaetzlich an den Schraegen
    q = rng.randint(0, 3)
    gates = [((q + i) % 4) * math.pi / 2 for i in ((0, 2) if k == 0 else (0, 1, 2, 3))]
    angles = [o + s * 0.32 for o in gates for s in (-1, 1)]
    if k == 2:
        angles += [math.pi / 4 + i * math.pi / 2 for i in range(4)]
    for a in angles:
        d = R * 0.82
        cx, cy = math.cos(a) * d, math.sin(a) * d
        guns = ["cannon", "cannon"] + (["interceptor-cannon"] if k >= 1 else []) + (["acid-cannon"] if k >= 2 else [])
        for gname in guns:
            g.near(T(gname), cx, cy, reach=5, margin=0, rng=rng)
        g.near(T("shield_battery"), cx * 0.9, cy * 0.9, reach=5, margin=0, rng=rng)
    ring_walls(g, R * 0.82 + 5, gates, gap=5, sides=8, thick=(1, 1, 2)[k])
    return g


# ---------------------------------------------------------------------------------------------------------------
# Rote Armee

def redarmy_base(rng, size):
    k = SIZES[size]
    H = (17, 23, 31)[k] + rng.randint(-2, 2)
    g = Grid(square(H + 4), "redarmy")
    A = lambda b: pname("redarmy", b)
    gap = rng.choice([2, 3, 4])  # halbe Toroeffnung
    sides = [(0, -1), (0, 1), (-1, 0), (1, 0)]
    open_sides = sides if k >= 1 else rng.sample(sides, 2)
    # Mitte: Labor(e)
    g.put_center(A("lab"), -3 if k == 2 else 0, 0, margin=1)
    if k == 2:
        g.put_center(A("lab"), 3, 0, margin=1)
    # Ecktuerme
    for sx in (-1, 1):
        for sy in (-1, 1):
            cx, cy = sx * (H - 4), sy * (H - 4)
            g.near(A("tesla-turret" if k >= 1 else "rocket-turret"), cx, cy, reach=3, margin=0, rng=rng)
            g.near(A("gun-turret"), cx - sx * 4, cy, reach=2, rng=rng, margin=0)
            g.near(A("gun-turret"), cx, cy - sy * 4, reach=2, rng=rng, margin=0)
    # Tore flankieren
    for dx, dy in open_sides:
        for s in (-1, 1):
            cx = dx * (H - 3) + (s * (gap + 2) if dx == 0 else 0)
            cy = dy * (H - 3) + (s * (gap + 2) if dy == 0 else 0)
            g.near(A("rocket-turret" if k == 0 else rng.choice(["rocket-turret", "laser-turret"])), cx, cy, reach=2,
                   rng=rng, margin=0)
    # Tuerme entlang der Mauer
    pool = ["gun-turret", "rocket-turret"] + (["laser-turret"] if k >= 1 else [])
    step = (9, 8, 7)[k] + rng.randint(-1, 2)
    for t in range(-H + 8, H - 7, step):
        for dx, dy in sides:
            cx = dx * (H - 3) if dx else t
            cy = dy * (H - 3) if dy else t
            g.near(A(rng.choice(pool)), cx, cy, reach=1, rng=rng, margin=0)
    # Artillerie
    for i in range((0, 1, 3)[k]):
        a = 2 * math.pi * i / max(1, (0, 1, 3)[k]) + rng.uniform(0, 1)
        g.near(A("artillery-turret"), math.cos(a) * H * 0.35, math.sin(a) * H * 0.35, reach=6, rng=rng, margin=1)
    # Fabrikreihen
    facts = ["assemble-machine", "assemble-machine", "electric-furnace", "lab"]
    inner = H - 9
    n_f = (4, 9, 16)[k]
    px, py = rng.choice([(6, 7), (7, 6), (6, 6), (8, 7)])
    spots = [(x, y) for x in range(-inner, inner + 1, px) for y in range(-inner, inner + 1, py)]
    rng.shuffle(spots)
    spots.sort(key=lambda p: abs(p[0]) + abs(p[1]) + rng.random() * 6)
    made = 0
    for x, y in spots:
        if made >= n_f:
            break
        if g.put_center(A(rng.choice(facts)), x, y, margin=1):
            made += 1
    # Mauer: Rechteck mit Toroeffnungen (gross: doppelt)
    for t in range((1, 1, 2)[k]):
        h = H - t
        for i in range(-h, h):
            for (u, v), (dx, dy) in (((i, -h), (0, -1)), ((i, h - 1), (0, 1)), ((-h, i), (-1, 0)), ((h - 1, i), (1, 0))):
                along = u if dy else v
                if (dx, dy) in open_sides and abs(along + 0.5) < gap:
                    g.wall_at(u, v, gate=EAST if dy else NORTH)  # Tor (oben/unten waagerecht)
                    continue
                g.wall_at(u, v)
    return g


# ---------------------------------------------------------------------------------------------------------------
# Kleine Lager (Missions-Ziel „camps“)

def camp(rng, race):
    if race == "zerg":
        g = Grid(blob(rng, 15, wobble=0.15), "zerg")
        Z = lambda b: pname("zerg", b)
        g.put_center(Z(rng.choice(FACTIONS["zerg"]["support"])), 0, 0, margin=1)
        g.near(Z("nyduspit"), rng.uniform(-6, 6), rng.uniform(-6, 6), reach=8, margin=1, rng=rng)
        a0 = rng.uniform(0, 2 * math.pi)
        for i in range(3):
            a = a0 + 2 * math.pi * i / 3
            g.near(Z("sunken_colony" if i else "spore_colony"), math.cos(a) * 8, math.sin(a) * 8, reach=5, rng=rng)
            arc_walls(g, 0, 0, 12, a, span=0.8)
    elif race == "toss":
        g = Grid(blob(rng, 12, wobble=0.08), "toss")
        T = lambda b: pname("toss", b)
        g.put_center(T("pylon"), 0, 0, margin=1)
        a0 = rng.uniform(0, 2 * math.pi)
        for i, gname in enumerate(["cannon", "cannon", "shield_battery", "cannon"]):
            a = a0 + 2 * math.pi * i / 4
            g.near(T(gname), math.cos(a) * 8, math.sin(a) * 8, reach=4, rng=rng)
        g.near(T(rng.choice(FACTIONS["toss"]["support"])), math.cos(a0 + 0.8) * 6, math.sin(a0 + 0.8) * 6,
               reach=6, rng=rng)
        ring_walls(g, 12, [rng.randint(0, 3) * math.pi / 2], gap=4, sides=8)
    else:
        g = Grid(square(12), "redarmy")
        A = lambda b: pname("redarmy", b)
        g.put_center(A(rng.choice(["assemble-machine", "electric-furnace", "lab"])), 0, 0, margin=1)
        for cx, cy in ((-6, -6), (6, -6), (-6, 6), (6, 6)):
            g.near(A(rng.choice(["gun-turret", "gun-turret", "rocket-turret"])), cx, cy, reach=2, rng=rng)
        side = rng.choice([(0, -1), (0, 1), (-1, 0), (1, 0)])
        h = 10
        for i in range(-h, h):
            for (u, v), d in (((i, -h), (0, -1)), ((i, h - 1), (0, 1)), ((-h, i), (-1, 0)), ((h - 1, i), (1, 0))):
                along = u if d[1] else v
                if d == side and abs(along + 0.5) < 2:
                    g.wall_at(u, v, gate=EAST if d[1] else NORTH)
                    continue
                g.wall_at(u, v)
    return g


BUILDERS = {"zerg": zerg_base, "toss": toss_base, "redarmy": redarmy_base}
SIZE_DE = {"s": "klein", "m": "mittel", "l": "groß"}
SIZE_EN = {"s": "small", "m": "medium", "l": "large"}
NAMES = {"zerg": ("Zerg-Brut", "Zerg Brood"), "toss": ("Protoss-Außenposten", "Protoss Outpost"),
         "redarmy": ("Stützpunkt der Roten Armee", "Red Army Base")}
CAMP = {"zerg": ("Zerg-Nest", "Zerg Nest"), "toss": ("Protoss-Lager", "Protoss Camp"),
        "redarmy": ("Feldlager der Roten Armee", "Red Army Field Camp")}
MIN_GUNS = {"camp": 3, "s": 6, "m": 10, "l": 16}


GUN_WORDS = ("colony", "cannon", "battery", "turret")


def guns(g, race):
    """Geschuetze der Basis (Kolonien, Kanonen, Schildbatterien, Tuerme)."""
    return sum(1 for e in g.ents if e["name"].startswith("enemy_erm_") and any(w in e["name"] for w in GUN_WORDS))


def entry(g, key, race, size, title, title_en, seed):
    u0, v0, u1, v1 = sg.bounds(g.tiles)
    e = {"_title_en": title_en, "_theme": race, "title": title, "class": "base",
         "role": "faction-camp" if size == "camp" else "faction", "faction": race, "size": size, "seed": seed,
         "tile_rows": sg.tile_rows(g), "entities": sg.lua_entities(g), "_groups": [],
         "_stats": sg.ship_stats(g), "_size": [u1 - u0 + 1, v1 - v0 + 1]}
    e["_blueprint"] = sg.blueprint_string(key, g)
    return e


def build(seed, per_size=7):  # 7 je Größe (2026-12-05, vorher 4: mehr Vielfalt bei den Außenposten)
    """Alle Fraktions-Basen und -Lager: {name: Entwurf}, Bericht."""
    master = random.Random(seed * 104729 + 31)
    out, report = {}, []
    for race in BUILDERS:
        for size in ("s", "m", "l", "camp"):
            n = 0
            for attempt in range(per_size * 6):
                if n >= per_size:
                    break
                s = master.randrange(1 << 30)
                rng = random.Random(s)
                g = camp(rng, race) if size == "camp" else BUILDERS[race](rng, size)
                ng = guns(g, race)
                if ng < MIN_GUNS[size]:
                    report.append(f"verworfen faction-base {race} {size} seed={s} Geschuetze={ng}")
                    continue
                n += 1
                if size == "camp":
                    key = f"faction-camp-{race}-{n:02d}"
                    title, title_en = f"{CAMP[race][0]} {n}", f"{CAMP[race][1]} {n}"
                else:
                    key = f"faction-base-{race}-{size}-{n:02d}"
                    title = f"{NAMES[race][0]} ({SIZE_DE[size]}) {n}"
                    title_en = f"{NAMES[race][1]} ({SIZE_EN[size]}) {n}"
                out[key] = entry(g, key, race, size, title, title_en, s)
                walls = g.count(WALL)
                report.append(f"ok {key:34s} {out[key]['_size'][0]:3d}x{out[key]['_size'][1]:<3d} "
                              f"Gebaeude={len(g.ents) - walls:3d} Geschuetze={ng:3d} Mauern={walls:4d}")
    return out, report


if __name__ == "__main__":
    d, r = build(1)
    print("\n".join(r))
    print(len(d), "Fraktions-Basen")
