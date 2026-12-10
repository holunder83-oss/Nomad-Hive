"""Raumstationen der Hive (User 2026-12-06: „Die Stationen sehen nach Schiffen aus, die zusammengesteckt wurden,
nicht nach echten Stationen. Die sollen ihr eigenes Ding sein“).

Eigene Bauformen statt Schiffsrümpfen, keine Triebwerke, spiegelgleich (wie alle Entwürfe):
  ring     Kern am Hub, vier Speichen, Ring mit Kapseln darauf
  stern    Kern, Arme in alle Richtungen, Kapsel am Ende jedes Arms
  spindel  lange Mittelachse mit breiten Scheiben, Kapseln an den Enden
  gitter   quadratische Blöcke im Raster, durch Gänge verbunden
Dazu Solarflügel (Reihen aus Solarpaneelen) an einigen Kapseln. Jede Kapsel hat eine Aufgabe: Geschütze (Leitwaffe
der Station), Hangar, Kraftwerk, Schild, Dock (Frachträume), Labor. Größen: klein (2–3 Kapseln), mittel (4–5),
groß (6–8). Die Mod setzt in jede Kapsel einen Ersatz-Hub (Feld pods: u, v, r, role) – im Kampf fällt jede Kapsel
einzeln, die Station mit der letzten (scripts/fleet.lua station_pods).
"""
import math
import random

import shipgen as sg

TIER = 4
SIZES = {"small": (2, 3), "medium": (4, 5), "large": (6, 8)}
SIZE_DE = {"small": "klein", "medium": "mittel", "large": "groß"}
SIZE_EN = {"small": "small", "medium": "medium", "large": "large"}
SHAPES_DE = {"ring": "Ringstation", "stern": "Sternstation", "spindel": "Spindelstation", "gitter": "Gitterstation"}
SHAPES_EN = {"ring": "Ring Station", "stern": "Star Station", "spindel": "Spindle Station", "gitter": "Grid Station"}
ROLE_DE = {"geschuetz": "Geschütz", "hangar": "Hangar", "kraftwerk": "Kraftwerk", "schild": "Schild", "dock": "Dock",
           "labor": "Labor"}
# Aufgaben der Kapseln: Geschütze überwiegen, Rest nach Größe
ROLE_POOL = ["geschuetz", "geschuetz", "geschuetz", "hangar", "kraftwerk", "schild", "dock", "labor"]


# ------------------------------------------------------------------------------------------------ Formen

def square(cu, cv, half):
    """Quadrat um (cu, cv) mit halber Kante `half` (Felder)."""
    return {(u, v) for u in range(int(cu - half), int(cu + half)) for v in range(int(cv - half), int(cv + half))}


def octagon(cu, cv, half, cut=None):
    cut = cut if cut is not None else half // 2
    out = set()
    for u in range(int(cu - half), int(cu + half)):
        for v in range(int(cv - half), int(cv + half)):
            du, dv = abs(u + 0.5 - cu), abs(v + 0.5 - cv)
            if du + dv <= 2 * half - cut:
                out.add((u, v))
    return out


def rect(u0, v0, u1, v1):
    return {(u, v) for u in range(int(u0), int(u1)) for v in range(int(v0), int(v1))}


def corridor(a, b, width):
    """Gang (Breite `width`) von a nach b."""
    out = set()
    steps = int(max(abs(b[0] - a[0]), abs(b[1] - a[1]))) + 1
    h = width / 2
    for i in range(steps + 1):
        x = a[0] + (b[0] - a[0]) * i / steps
        y = a[1] + (b[1] - a[1]) * i / steps
        for u in range(int(math.floor(x - h)), int(math.ceil(x + h))):
            for v in range(int(math.floor(y - h)), int(math.ceil(y + h))):
                out.add((u, v))
    return out


def mirror(cells):
    return cells | {(-u - 1, v) for (u, v) in cells}


def layout(rng, shape, n_pods, wings_on=True):
    """Kacheln + Kapseln [{cells (linke Hälfte bzw. mittig), c (Mitte), half, axis}] + Solarflügel (Rechtecke links)."""
    tiles = set()
    pods, wings = [], []

    def pod(cu, cv, half, kind="square"):
        cells = square(cu, cv, half) if kind == "square" else octagon(cu, cv, half)
        pods.append({"cells": cells, "c": (cu, cv), "half": half, "axis": abs(cu) < 1})
        return cells

    if shape == "ring":
        R = rng.randint(24, 30)
        width = rng.randint(5, 7)
        core = octagon(0, 0, rng.randint(8, 10))
        ring = {(u, v) for u in range(-R - width, R + width) for v in range(-R - width, R + width)
                if R - width / 2 <= math.hypot(u + 0.5, v + 0.5) <= R + width / 2}
        tiles |= core | ring
        for a in (0, 90, 180, 270):
            r = math.radians(a)
            tiles |= corridor((0, 0), (math.sin(r) * R, -math.cos(r) * R), 4)
        # Kapseln auf dem Ring: oben/unten mittig, Rest gespiegelt links
        angles = [0, 180] + [rng.choice([50, 60, 70]), rng.choice([110, 120, 130]), 90, 35, 145]
        placed = 0
        for a in angles:
            if placed >= n_pods:
                break
            r = math.radians(a)
            cu, cv = -math.sin(r) * R, -math.cos(r) * R
            half = rng.randint(6, 8)
            tiles |= pod(round(cu), round(cv), half, rng.choice(["square", "oct"]))
            placed += 1 if abs(cu) < 1 else 2
    elif shape == "stern":
        core = octagon(0, 0, rng.randint(9, 12))
        tiles |= core
        # zuerst ein seitliches Paar (sonst wäre eine kleine Station nur ein Strich)
        angles = rng.sample([55, 70, 90, 110, 125], 3)
        angles = [angles[0], 0, 180] + angles[1:]
        placed = 0
        for a in angles:
            if placed >= n_pods:
                break
            r = math.radians(a)
            L = rng.randint(20, 30)
            end = (-math.sin(r) * L, -math.cos(r) * L)
            tiles |= corridor((0, 0), end, rng.choice([4, 4, 6]))
            half = rng.randint(6, 9)
            tiles |= pod(round(end[0]), round(end[1]), half, rng.choice(["square", "oct", "oct"]))
            placed += 1 if abs(end[0]) < 1 else 2
    elif shape == "spindel":
        L = rng.randint(34, 46)
        tiles |= rect(-4, -L, 4, L)                      # Achse
        tiles |= octagon(0, 0, rng.randint(8, 10))        # Kern
        placed = 0
        # Kapseln an beiden Enden
        for cv in (-L, L):
            tiles |= pod(0, cv, rng.randint(7, 9), "oct")
            placed += 1
        # Scheiben quer über die Achse, mit Kapseln außen
        for cv in rng.sample([-22, -12, 12, 22], 2):
            hw = rng.randint(16, 22)
            tiles |= rect(-hw, cv - 3, hw, cv + 3)
            if placed < n_pods:
                tiles |= pod(-hw - 4, cv, rng.randint(5, 7), "square")
                placed += 2
    else:  # gitter
        step = rng.randint(22, 26)
        blocks = [(0, 0)]
        opts = [(0, -1), (0, 1), (-1, -1), (-1, 1), (0, -2), (0, 2), (-1, 2)]
        rng.shuffle(opts)
        opts = [(-1, 0)] + opts  # seitliches Paar zuerst
        count = 1
        for gu, gv in opts:
            if count >= n_pods + 1:
                break
            blocks.append((gu, gv))
            count += 1 if gu == 0 else 2
        cells_of = {}
        for gu, gv in blocks:
            half = 10 if (gu, gv) == (0, 0) else rng.randint(6, 8)
            cu, cv = gu * step, gv * step
            if (gu, gv) == (0, 0):
                tiles |= square(0, 0, half)
            else:
                tiles |= pod(cu, cv, half, "square")
            cells_of[(gu, gv)] = (cu, cv)
        for (gu, gv), c in cells_of.items():
            for d in ((0, 1), (1, 0), (0, -1), (-1, 0)):
                n = (gu + d[0], gv + d[1])
                m = (-n[0], n[1])
                if n in cells_of or (n[0] > 0 and m in cells_of):
                    tiles |= corridor(c, (n[0] * step, n[1] * step), 4)
        # Verbindung zur Mitte sicherstellen (Gitter ohne Nachbarn): Gang zum Kern
        for (gu, gv), c in cells_of.items():
            if (gu, gv) != (0, 0):
                tiles |= corridor(c, (0, c[1]), 4) if gu != 0 else set()
        for gu, gv in blocks:
            if gu == 0 and gv not in (0,):
                tiles |= corridor((0, 0), (0, gv * step), 4)
    # Solarflügel: an seitlichen Kapseln nach außen, an Achsen-Kapseln quer
    for p in list(pods):
        if wings_on and rng.random() < 0.45:
            cu, cv = p["c"]
            half = p["half"]
            # zwei Paneel-Reihen (6 Felder) mit Steg zur Kapsel
            ln = rng.randint(12, 21)
            x1 = (-half if p["axis"] else cu - half) - 2
            w = rect(x1 - ln, cv - 3, x1, cv + 3)
            tiles |= rect(x1, cv - 1, x1 + 3, cv + 1)
            wings.append(w)
            tiles |= w
    tiles = mirror(tiles)
    # Hub-Bereich sicher frei und belegt
    tiles |= square(0, 0, 5)
    return tiles, pods, wings


# ------------------------------------------------------------------------------------------------ Füllen

def place_in(ship, rng, name, n_pairs, cells, edge=True, gap=0.5):
    """Bis zu n Paare (bzw. mittig) innerhalb `cells` (linke Hälfte/mittig), lieber am Rand."""
    w, h, _ = sg.ENT[name]
    cands = []
    for (u, v) in cells:
        if u > 0 or (u + w > 0 and -u - w != u):
            continue
        foot = ship.foot(u, v, w, h)
        if any(c not in cells for c in foot) or not ship.free(u, v, w, h):
            continue
        md = ship.min_dist(u, v, w, h)
        cands.append(((md if edge else -md) + rng.random() * 1.5, u, v))
    cands.sort()
    placed, centers = 0, []
    for _, u, v in cands:
        if placed >= n_pairs:
            break
        cu, cv = u + w / 2, v + h / 2
        if any(abs(cu - a) < max(w, h) + gap and abs(cv - b) < max(w, h) + gap for a, b in centers):
            continue
        if ship.put(name, u, v):
            placed += 1
            centers.append((cu, cv))
    return placed


def left_cells(p):
    return {(u, v) for (u, v) in p["cells"] if u <= 0} if p["axis"] else p["cells"]


def turret_list(rng, arche):
    """Geschütze der Station (Leitwaffe = Charakter), etwa doppelte Kreuzer-Feuerkraft, nach Größe sortiert."""
    w = sg.archetype_loadout(sg.loadout("cruiser", "festung", rng), 5, rng, arche, "festung")
    out = []
    for n in sg.TURRETS:
        out += [n] * (2 * w.get(n, 0))
    return out


def generate(shape, size, seed):
    rng = random.Random(seed)
    lo, hi = SIZES[size]
    for attempt in range(20):
        n_pods = rng.randint(lo, hi)
        tiles, pods, wings = layout(rng, shape, n_pods)
        tiles = sg.keep_connected(tiles)
        ship = sg.Ship(tiles)
        pods = [p for p in pods if p["cells"] <= tiles]
        if len(pods) < 1:
            continue
        # Aufgaben: erste Kapsel immer Geschütze, dann gemischt
        roles = ["geschuetz"] + [rng.choice(ROLE_POOL) for _ in pods[1:]]
        for p, r in zip(pods, roles):
            p["role"] = r
        # Ersatz-Hub-Platz in jeder Kapsel freihalten (4×4 in der Mitte, belegt wie der Hub: keine Mauer, nichts drauf)
        for p in pods:
            cu, cv = p["c"]
            for c in square(cu, cv, 2):
                ship.occ[c] = -1
                ship.occ[(-c[0] - 1, c[1])] = -1
        # Mauern (User 2026-12-06: „Mauern fehlen ihnen“): rundum am Rand, Geschütz-Kapseln doppelt; Solarflügel frei
        wing_cells = mirror(set().union(*wings)) if wings else set()
        gun_cells = mirror(set().union(*[p["cells"] for p in pods if p["role"] == "geschuetz"]))
        for c, d in ship.dist.items():
            if c in wing_cells or ship.occ.get(c) == -1:
                continue
            if d == 1 or (d == 2 and c in gun_cells):
                ship.reserved.add(c)
        arche = sg.choose_arche("festung", 5, rng)
        # Kraftwerk
        for p in pods:
            if p["role"] == "kraftwerk":
                sg.place_power(ship, rng, "kern", 1, 0, target_v=p["c"][1])
        # Schilde über alles (Schild-Kapseln zuerst mit Batterien)
        if not sg.cover_shields(ship, rng, max_extra=60, first=sg.SHIELD_BY_TIER[TIER]):
            sg.FAILS["station-schild"] = sg.FAILS.get("station-schild", 0) + 1
            continue
        for p in pods:
            cells = left_cells(p)
            if p["role"] == "schild":
                place_in(ship, rng, "nh-shield-capacitor", 2, cells, edge=False)
                place_in(ship, rng, "nh-shield-battery", 3, cells, edge=False)
            elif p["role"] == "hangar":
                place_in(ship, rng, "nh-hangar", 2, cells, edge=False)
            elif p["role"] == "dock":
                place_in(ship, rng, "cargo-bay", 3, cells, edge=True)
        # genug Schild-Akkus für alle Generatoren (sg.SUPPLY), sonst neuer Grundriss
        if not sg.ensure_shield_supply(ship, rng, target=(0, 0)):
            sg.FAILS["station-akkus"] = sg.FAILS.get("station-akkus", 0) + 1
            continue
        # Geschütze: Geschütz-Kapseln zuerst und dicht, dann die anderen Kapseln am Rand, dann Kern/Ring
        guns = turret_list(rng, arche)
        gun_pods = [p for p in pods if p["role"] == "geschuetz"]
        other = [p for p in pods if p["role"] != "geschuetz"]
        i = 0
        for group, share in ((gun_pods, 0.75), (other, 0.25)):
            if not group:
                continue
            want = int(len(guns) * share)
            k = 0
            while k < want and i < len(guns):
                p = group[k % len(group)]
                if place_in(ship, rng, guns[i], 1, left_cells(p), edge=True):
                    k += 2 if not p["axis"] else 1
                i += 1
        rest = guns[i:]
        for n in rest[:12]:
            sg.place_turrets(ship, rng, n, 2, "festung", front_bias=0.0, max_md=2)
        if sum(1 for e in ship.ents if e["name"] in sg.TURRETS) < 6:
            sg.FAILS["station-waffen"] = sg.FAILS.get("station-waffen", 0) + 1
            continue
        # Labor-Kapsel: Kennzeichen-Gruppe; Solarflügel; Akkus, Reparatur
        if any(p["role"] == "labor" for p in pods):
            sg.place_cluster(ship, rng, rng.choice(["forschung", "werkstatt", "schaltraum"]))
        for wcells in wings:
            place_in(ship, rng, "solar-panel", 14, wcells, edge=False, gap=-0.5)
        sg.place_interior(ship, rng, "accumulator", 3, (0, 0), min_d=2)
        sg.place_turrets(ship, rng, "repair-turret", 2, "festung", front_bias=0.0, max_md=6)
        ship.character = sg.place_character(ship, rng, "festung", TIER, True)
        sg.place_deco(ship, rng, 0.04, ["storage-tank", "radar", "roboport", "beacon"], radar=True)  # ohne Kisten (2026-12-07)
        if not sg.place_poles(ship, rng, "substation"):
            sg.FAILS["station-strom"] = sg.FAILS.get("station-strom", 0) + 1
            continue
        sg.place_walls(ship)
        errs = sg.validate(ship)
        if errs:
            sg.FAILS["station-pruefung"] = sg.FAILS.get("station-pruefung", 0) + 1
            continue
        sg.tier_parts(ship, TIER)
        return ship, pods, arche, attempt
    return None, None, None, None


def pods_field(pods):
    """Kapseln für die Mod (beide Seiten): Mitte (Felder relativ zum Hub), Radius, Aufgabe."""
    out = []
    for p in pods:
        cu, cv = p["c"]
        r = p["half"] * 1.45
        out.append({"u": cu, "v": cv, "r": round(r, 1), "role": p["role"]})
        if not p["axis"]:
            out.append({"u": -cu, "v": cv, "r": round(r, 1), "role": p["role"]})
    return out


def build(seed):
    rng = random.Random(seed * 104729 + 3)
    designs, report = {}, []
    n, idx = 0, 0
    for size, count in (("small", 8), ("medium", 8), ("large", 8)):
        for k in range(count):
            shape = ["ring", "stern", "spindel", "gitter"][idx % 4]
            idx += 1
            for _ in range(4):  # mit Mauern ist weniger Platz: bei Fehlschlag neuer Zufall
                s = rng.randrange(1 << 30)
                ship, pods, arche, attempts = generate(shape, size, s)
                if ship:
                    break
            if not ship:
                report.append(f"FEHLER station {shape} {size} seed={s}")
                continue
            n += 1
            key = f"station-{size}-{shape}-{n:02d}"
            entry = {"_title_en": f"{SHAPES_EN[shape]} ({SIZE_EN[size]}, {sg.ARCHE_EN[arche]}) {n}", "_theme": arche,
                     "title": f"{SHAPES_DE[shape]} ({SIZE_DE[size]}, {sg.ARCHE_DE[arche]}) {n}",
                     "class": "station", "station": size, "tier": TIER, "role": "festung", "shape": shape,
                     "seed": s}
            entry.update(sg.combat_fields("station", "festung", ship))
            entry["pods"] = pods_field(pods)
            entry["tile_rows"] = sg.tile_rows(ship)
            entry["entities"] = sg.lua_entities(ship)
            entry["recipes"] = sg.lua_recipes(ship)
            entry["_groups"] = getattr(ship, "character", [])
            u0, v0, u1, v1 = sg.bounds(ship.tiles)
            entry["_stats"] = sg.ship_stats(ship)
            entry["_size"] = [u1 - u0 + 1, v1 - v0 + 1]
            entry["_blueprint"] = sg.blueprint_string(key, ship)
            designs[key] = entry
            report.append(f"ok {key:36s} {u1 - u0 + 1:3d}x{v1 - v0 + 1:<3d} Kacheln={len(ship.tiles):5d} "
                          f"Gebaeude={len(ship.ents):4d} Kapseln={len(entry['pods'])} Versuche={attempts + 1}")
    return designs, report


# ------------------------------------------------------------------------------------------------ ERM-Festungen
# User 2026-12-06: „Gibt es schon ERM-All-Festungen? Wenn nein, soll es die geben“. Dieselben Bauformen, aber aus echten
# Gebäuden der Rasse (factiongen.BOXES) und in ihrem Stil; kein Strom, keine Hive-Schilde – außer der Roten Armee
# (factiongen FACTIONS shields, User 2026-12-10): Schildgeneratoren über alles, Akkus, Umspannwerke.
FACTION_STYLE = {
    "zerg":    dict(shapes=["stern", "ring", "stern"], walls=0, wings=False, heart="hive", title="Zerg-Brutfestung",
                    title_en="Zerg Brood Fortress"),
    "toss":    dict(shapes=["ring", "spindel", "stern"], walls=1, wings=False, heart="nexus",
                    title="Protoss-Festung", title_en="Protoss Fortress"),
    "redarmy": dict(shapes=["gitter", "spindel", "ring"], walls=2, wings=True, heart="lab",
                    title="Festung der Roten Armee", title_en="Red Army Fortress"),
}
FACTION_ROLES = ["geschuetz", "geschuetz", "brut", "geschuetz", "brut", "herz"]


def generate_faction(race, shape, size, seed):
    import factiongen as fg
    f = fg.FACTIONS[race]
    style = FACTION_STYLE[race]
    rng = random.Random(seed)
    lo, hi = SIZES[size]
    guns = [(fg.pname(race, g), share) for g, share, _ in f["guns"]]
    guns_all = {n for n, _ in guns} | {fg.pname(race, g) for g, _ in f.get("extra", [])}
    for attempt in range(25):
        tiles, pods, wings = layout(rng, shape, rng.randint(lo, hi), wings_on=style["wings"])
        tiles = sg.keep_connected(tiles)
        ship = sg.Ship(tiles)
        pods = [p for p in pods if p["cells"] <= tiles]
        if not pods:
            continue
        for p, r in zip(pods, ["geschuetz"] + [rng.choice(FACTION_ROLES) for _ in pods[1:]]):
            p["role"] = r
        for p in pods:
            for c in square(p["c"][0], p["c"][1], 2):
                ship.occ[c] = -1
                ship.occ[(-c[0] - 1, c[1])] = -1
        wing_cells = mirror(set().union(*wings)) if wings else set()
        gun_cells = mirror(set().union(*[p["cells"] for p in pods if p["role"] == "geschuetz"]))
        if style["walls"]:
            for c, d in ship.dist.items():
                if c in wing_cells or ship.occ.get(c) == -1:
                    continue
                if (style["walls"] >= 2 and (d == 1 or (d == 2 and c in gun_cells))) or (d == 1 and c in gun_cells):
                    ship.reserved.add(c)
        # Herz am Kern
        heart = fg.pname(race, style["heart"])
        if not (fg.place_near(ship, rng, heart, (0, 9), min_d=1, centered=True)
                or sg.place_interior(ship, rng, heart, 1, (0, 9), min_d=1)):
            continue
        if f.get("shields"):
            if not sg.cover_shields(ship, rng, max_extra=60) or not sg.ensure_shield_supply(ship, rng, target=(0, 0)):
                continue
        # weitere Herz- und Nebengebäude rund um den Kern (dicht bebaut)
        core_b = [b for b in f["heart"][5] if b != style["heart"]] + rng.sample(f["support"], min(3, len(f["support"])))
        for k, b in enumerate(core_b):
            sg.place_interior(ship, rng, fg.pname(race, b), 1, (-6 - 3 * (k % 2), -8 + 8 * k), min_d=1)
        # Geschütz-Kapseln: Waffen der Rasse nach Anteil, dicht am Rand; andere Kapseln etwas Abwehr
        for p in pods:
            cells = left_cells(p)
            n = 14 if p["role"] == "geschuetz" else 3
            for _ in range(n):
                name = rng.choices([g for g, _ in guns], [w for _, w in guns])[0]
                place_in(ship, rng, name, 1, cells, edge=True)
            for g, _ in f.get("extra", []):
                if p["role"] == "geschuetz" and rng.random() < 0.5:
                    place_in(ship, rng, fg.pname(race, g), 1, cells, edge=False)
            if p["role"] in ("brut", "herz"):
                sup = list(f["support"])
                rng.shuffle(sup)
                for b in sup[:2]:
                    place_in(ship, rng, fg.pname(race, b), 1, cells, edge=False)
                if f.get("filler"):
                    place_in(ship, rng, fg.pname(race, f["filler"]), 2, cells, edge=False)
        # Ring/Gänge/Kern: weitere Geschütze am Rand
        for _ in range(12):
            name = rng.choices([g for g, _ in guns], [w for _, w in guns])[0]
            fg.place_guns(ship, rng, name, 1, guns_all, front_bias=0.0, max_md=2)
        # Rote Armee: Fabrik-Deko in freie Ecken
        if race == "redarmy":
            sg.place_deco(ship, rng, 0.05, ["assembling-machine-2", "steel-chest", "radar", "small-lamp",
                                            "storage-tank"], radar=False)
        if f.get("pylons"):
            for p in pods:
                sg.place_interior(ship, rng, fg.pname(race, "pylon"), 1, p["c"], min_d=1)
        if f.get("filler"):
            sg.place_interior(ship, rng, fg.pname(race, f["filler"]), 2, (0, 0), min_d=1)
        for wcells in wings:
            place_in(ship, rng, "solar-panel", 14, wcells, edge=False, gap=-0.5)
        nests = sum(1 for e in ship.ents if e["name"] in fg.NESTS)
        if nests < 2:
            continue
        if f.get("shields") and not sg.place_poles(ship, rng, "substation"):
            continue
        if style["walls"]:
            sg.place_walls(ship)
        if fg.validate(ship, guns_all, False):
            continue
        return ship, pods, attempt
    return None, None, None


def build_factions(seed):
    import factiongen as fg
    rng = random.Random(seed * 15485863 + 11)
    designs, report = {}, []
    for race, style in FACTION_STYLE.items():
        f = fg.FACTIONS[race]
        n = 0
        for size, count in (("small", 3), ("medium", 3), ("large", 3)):
            for k in range(count):
                shape = style["shapes"][k % len(style["shapes"])]
                ship = None
                for _ in range(4):
                    s = rng.randrange(1 << 30)
                    ship, pods, attempts = generate_faction(race, shape, size, s)
                    if ship:
                        break
                if not ship:
                    report.append(f"FEHLER faction-station {race} {shape} {size}")
                    continue
                n += 1
                key = f"faction-{race}-station-{size}-{n:02d}"
                entry = {"_title_en": f"{style['title_en']} ({SHAPES_EN[shape]}, {SIZE_EN[size]}) {n}",
                         "_theme": race, "title": f"{style['title']} ({SHAPES_DE[shape]}, {SIZE_DE[size]}) {n}",
                         "class": "station", "station": size, "tier": 5, "role": "faction", "faction": race,
                         "shape": shape, "seed": s}
                entry.update(fg.faction_fields(race, "cruiser", ship))
                entry["pods"] = pods_field(pods)
                entry["tile_rows"] = sg.tile_rows(ship)
                entry["entities"] = sg.lua_entities(ship)
                entry["_groups"] = []
                u0, v0, u1, v1 = sg.bounds(ship.tiles)
                entry["_stats"] = sg.ship_stats(ship)
                entry["_size"] = [u1 - u0 + 1, v1 - v0 + 1]
                entry["_blueprint"] = sg.blueprint_string(key, ship)
                designs[key] = entry
                report.append(f"ok {key:36s} {u1 - u0 + 1:3d}x{v1 - v0 + 1:<3d} Kacheln={len(ship.tiles):5d} "
                              f"Gebaeude={len(ship.ents):4d} Kapseln={len(entry['pods'])} Versuche={attempts + 1}")
    return designs, report


if __name__ == "__main__":
    d, r = build(1)
    print("\n".join(r))
