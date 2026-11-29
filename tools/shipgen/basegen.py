#!/usr/bin/env python3
"""Hive-Basen und Wachstums-Bauteile fuer Nomad Hive (wird von shipgen.py aufgerufen).

Basen (class = "base") stehen am Boden, ohne Hub: Die Mitte (8 x 8) bleibt frei, dort setzt die Mod Hive-Roboport
und Lager hin. Kasernen-Ring, Fahrzeug-Wachen und Sperrzone kommen ebenfalls von der Mod (BASEN-SCHNITTSTELLE.md).
  colony   klein (Startkeim, waechst mit Drohnen), je Planet nauvis/vulcanus/fulgora/aquilo
  mission  mittel (Hive-Signale), je Gelaende nauvis/vulcanus/gleba/fulgora/aquilo
  mother   Gleba-Hive (Mini-Boss, gross) und Haupt-Hive (planet vulcanus, groesste Basis)
Aufbau: organischer Grundriss (Kreis + Ausbuchtungen, gespiegelt), Mauerring, Kraftwerks-Module je Planet,
Geschuetze rundum innen an der Mauer, Schildgeneratoren, Hangars, Fabrik-Deko, Strommasten.

Wachstums-Bauteile (class = "module"): 12 x 12 mit Mauerring (Luecke im Sueden), bauen die roten Drohnen am Rand.
Nur Gebaeude mit Item (Drohnen brauchen eins), kein Hangar.
"""

import math
import random

import shipgen as sg
from shipgen import ENT, NORTH, Ship, POLES

PLANET_DE = {"nauvis": "Nauvis", "vulcanus": "Vulkanus", "gleba": "Gleba", "fulgora": "Fulgora", "aquilo": "Aquilo"}
PLANET_EN = {"nauvis": "Nauvis", "vulcanus": "Vulcanus", "gleba": "Gleba", "fulgora": "Fulgora", "aquilo": "Aquilo"}

# Groesse und Bewaffnung je Rolle (Anzahlen = Gebaeude, werden paarweise gespiegelt)
SPEC = {
    "colony":  dict(depots=(1, 1), repair=2, R=(10, 12), lobes=(0, 1), gun=(4, 6), rocket=(0, 2), laser=(0, 0), mortar=(0, 2), rail=0,
                    tesla=0, shields=0, hangars=1, walls=1, deco=0.15, tier=1, pole="medium-electric-pole"),
    "mission": dict(depots=(1, 1), repair=4, R=(17, 20), lobes=(1, 2), gun=(8, 12), rocket=(2, 4), laser=(2, 4), mortar=(2, 4), rail=0,
                    tesla=0, shields=1, hangars=4, walls=1, deco=0.18, tier=3, pole="medium-electric-pole"),
    "gleba":   dict(depots=(2, 3), repair=8, R=(28, 31), lobes=(2, 3), gun=(16, 22), rocket=(6, 8), laser=(6, 10), mortar=(4, 8), rail=2,
                    tesla=2, shields=2, hangars=4, walls=2, deco=0.2, tier=4, pole="substation"),
    "prime":   dict(depots=(4, 4), repair=12, R=(38, 42), lobes=(3, 4), gun=(24, 30), rocket=(10, 14), laser=(12, 16), mortar=(8, 10), rail=4,
                    tesla=4, shields=4, hangars=6, walls=2, deco=0.22, tier=5, pole="substation"),
}

# Strom je Rolle und Planet: Liste (Modul-Art, Paare); leer = Solar + Akkus
POWER = {
    ("colony", "nauvis"): [("dampf", 1)], ("colony", "vulcanus"): [("dampf", 1)], ("colony", "fulgora"): [("dampf", 1)],
    ("colony", "aquilo"): [("kern", 1)],
    ("mission", "nauvis"): [("dampf", 1)], ("mission", "vulcanus"): [("kern", 1)], ("mission", "gleba"): [("dampf", 1)],
    ("mission", "fulgora"): [("kern", 1)], ("mission", "aquilo"): [("fusion", 1)],
    ("gleba", "gleba"): [("kern", 2)], ("prime", "vulcanus"): [("kern", 2), ("fusion", 1)],
}

# Was gebaut wird: (Art, Rolle fuer die Mod, Planet, Anzahl Entwuerfe)
PLAN = ([("colony", "colony", p, 3) for p in ("nauvis", "vulcanus", "fulgora", "aquilo")] +
        [("mission", "mission", p, 3) for p in ("nauvis", "vulcanus", "gleba", "fulgora", "aquilo")] +
        [("gleba", "mother", "gleba", 3), ("prime", "mother", "vulcanus", 3)])

# Grundrisse: Kreis mit Ausbuchtungen, Zellen-Cluster, Sternfestung
LAYOUTS = ("blob", "zellen", "stern")
LAYOUTS_DE = {"blob": "Kuppel", "zellen": "Zellen", "stern": "Stern"}
LAYOUTS_EN = {"blob": "Dome", "zellen": "Cells", "stern": "Star"}


def make_blob(rng, R, n_lobes):
    """Organischer Grundriss: Kreis mit welligem Rand (nur cos-Anteile = spiegelgleich) + Ausbuchtungen."""
    harm = [(k, rng.uniform(-0.1, 0.1)) for k in (2, 3, 4, 5)]
    lobes = []
    for _ in range(n_lobes):
        a = rng.uniform(0.4, 2.7)
        d = R * rng.uniform(0.8, 1.0)
        lobes.append((math.sin(a) * d, -math.cos(a) * d, R * rng.uniform(0.3, 0.42)))
    lim = int(R * 1.6) + 2
    tiles = set()
    for u in range(-lim, lim):
        for v in range(-lim, lim):
            x, y = u + 0.5, v + 0.5
            th = math.atan2(x, -y)
            rr = R * (1 + sum(a * math.cos(k * th) for k, a in harm))
            if math.hypot(x, y) <= rr or any(math.hypot(abs(x) - lx, y - ly) <= lr for lx, ly, lr in lobes):
                tiles.add((u, v))
    return sg.fill_holes(sg.keep_connected(tiles))


def make_cells(rng, R):
    """Zellen-Cluster: Hauptzelle in der Mitte, gespiegelte Nebenzellen, mit Gaengen verbunden."""
    cells = [(0.0, 0.0, R * 0.55)]
    for _ in range(rng.randint(2, 3)):
        a = rng.uniform(0.5, 2.6)
        d = R * rng.uniform(0.7, 0.95)
        cells.append((math.sin(a) * d, -math.cos(a) * d, R * rng.uniform(0.3, 0.42)))
    if rng.random() < 0.6:
        cells.append((0.0, rng.choice((-1, 1)) * R * rng.uniform(0.75, 0.95), R * rng.uniform(0.3, 0.4)))
    lim = int(R * 1.6) + 2
    tiles = set()
    for u in range(-lim, lim):
        for v in range(-lim, lim):
            x, y = u + 0.5, v + 0.5
            for cx, cy, r in cells:
                if math.hypot(abs(x) - abs(cx), y - cy) <= r:
                    tiles.add((u, v))
                    break
                # Gang (Breite 5) von der Mitte zur Zelle
                L = math.hypot(cx, cy)
                if L > 0:
                    t = (abs(x) * abs(cx) + y * cy) / (L * L)
                    if 0 <= t <= 1 and math.hypot(abs(x) - t * abs(cx), y - t * cy) <= 2.5:
                        tiles.add((u, v))
                        break
    return sg.fill_holes(sg.keep_connected(tiles))


def make_star(rng, R):
    """Sternfestung: Bastionen (Spitzen) rundum, n gerade oder ungerade, immer spiegelgleich."""
    n = rng.randint(4, 7)
    sharp = rng.uniform(2.0, 4.0)
    rot = rng.choice((0.0, math.pi / n))
    lim = int(R * 1.3) + 2
    tiles = set()
    for u in range(-lim, lim):
        for v in range(-lim, lim):
            x, y = u + 0.5, v + 0.5
            th = math.atan2(x, -y)
            rr = R * (0.68 + 0.32 * abs(math.cos(n * (th + rot) / 2)) ** sharp)
            if math.hypot(x, y) <= rr:
                tiles.add((u, v))
    return sg.fill_holes(sg.keep_connected(tiles))


def place_depots(ship, rng, n):
    """Fahrzeugdepots (6x6) mit freier Ausfahrt nach Sueden bis zur Kante (dort keine Mauer).
    n ungerade: eins mittig; der Rest paarweise gespiegelt. Gibt die Anzahl gesetzter Depots zurueck."""
    def corridor(u, v):
        """Felder unter dem Depot bis aus dem Grundriss heraus; None, wenn blockiert oder zu lang."""
        out = []
        for row in range(v + 6, v + 6 + 16):
            cols = [(u + i, row) for i in range(6)]
            if not any(c in ship.tiles for c in cols):
                return out
            for c in cols:
                if c in ship.tiles:
                    if c in ship.occ:
                        return None
                    out.append(c)
        return None

    def spots(single):
        res = []
        for u in ([-3] if single else range(ship.u0, -5)):
            for v in range(ship.v0, ship.v1 - 5):
                if not ship.free(u, v, 6, 6, allow_reserved=False) or ship.min_dist(u, v, 6, 6) < 3:
                    continue
                if not single and not ship.free(-u - 6, v, 6, 6):
                    continue
                cor = corridor(u, v)
                if cor is None or (not single and corridor(-u - 6, v) is None):
                    continue
                res.append((len(cor) + rng.random() * 3, u, v, cor))
        return sorted(res)

    def take(u, v):
        ship._place("nh-vehicle-depot", u, v, 6, 6, NORTH)
        for c in corridor(u, v):
            ship.occ[c] = -2
            ship.reserved.discard(c)

    placed = 0
    if n % 2:
        c = spots(True)
        if c:
            take(c[0][1], c[0][2])
            placed += 1
    for _ in range(n // 2):
        c = spots(False)
        if not c:
            break
        _, u, v, _ = c[0]
        take(u, v)
        take(-u - 6, v)
        placed += 2
    return placed


SECTORS = 8


def sector(cu, cv):
    a = math.atan2(cu, -cv)
    return int((a + math.pi) / (2 * math.pi) * SECTORS) % SECTORS


def weapon_sectors(ship):
    sec = [0] * SECTORS
    for e in ship.ents:
        if e["name"] in sg.TURRETS:
            sec[sector(*sg.center(e))] += 1
    return sec


def place_ring_turrets(ship, rng, name, n, max_md):
    """Geschuetze paarweise an der Mauer verteilen, immer zuerst in die Himmelsrichtung mit den wenigsten."""
    w, h, _ = ENT[name]
    gap = max(w, h) + 1.0
    cands = []
    for u in range(ship.u0, 1):
        for v in range(ship.v0, ship.v1 + 1):
            if (u + w > 0 and -u - w != u) or not ship.free(u, v, w, h):
                continue
            md = ship.min_dist(u, v, w, h)
            if md <= max_md:
                cands.append((u, v, md))
    placed = 0
    for _ in range((n + 1) // 2):
        sec = weapon_sectors(ship)
        centers = [sg.center(e) for e in ship.ents if e["name"] in sg.TURRETS]
        best = None
        for u, v, md in cands:
            cu, cv = u + w / 2, v + h / 2
            if not ship.free(u, v, w, h) or any(abs(cu - a) < gap and abs(cv - b) < gap for a, b in centers):
                continue
            score = sec[sector(cu, cv)] * 3 + md * 0.3 + rng.random()
            if best is None or score < best[0]:
                best = (score, u, v)
        if not best or not ship.put(name, best[1], best[2]):
            break
        placed += 1
    return placed


def reserve_ring(ship, depth):
    for c, d in ship.dist.items():
        if d <= depth:
            ship.reserved.add(c)


def generate_base(kind, planet, seed, layout="blob", theme="vanilla"):
    s = SPEC[kind]
    rng = random.Random(seed)
    for attempt in range(30):
        R = rng.randint(*s["R"])
        if layout == "zellen":
            tiles = make_cells(rng, R + 2)
        elif layout == "stern":
            tiles = make_star(rng, int(R * 1.18) + 1)
        else:
            tiles = make_blob(rng, R, rng.randint(*s["lobes"]))
        ship = Ship(tiles)
        reserve_ring(ship, s["walls"])
        plants = POWER.get((kind, planet), [])
        want_depots = rng.randint(*s["depots"])
        early = kind == "colony" and want_depots
        if early and place_depots(ship, rng, want_depots) < 1 and attempt < 20:
            continue
        ok = True
        for pk, pairs in plants:
            if not sg.place_power(ship, rng, pk, pairs, pairs):
                ok = False
        if not ok:
            continue
        if want_depots and not early and place_depots(ship, rng, want_depots) < min(want_depots, 1) and attempt < 20:
            continue  # erst neue Grundrisse versuchen, zuletzt notfalls ohne Depot
        r = rng.randint
        depth = s["walls"] + 3
        want = {"railgun-turret": s["rail"], "tesla-turret": s["tesla"], "rocket-turret": r(*s["rocket"]),
                "nh-breaker-mortar": r(*s["mortar"]), "laser-turret": r(*s["laser"]), "gun-turret": r(*s["gun"])}
        want = sg.archetype_loadout(want, s["tier"], rng, theme, "festung")
        for name in sg.TURRETS:
            if want.get(name):
                place_ring_turrets(ship, rng, name, want[name], depth)
        if min(weapon_sectors(ship)) == 0:
            continue  # eine Himmelsrichtung ohne Geschuetz: neuer Grundriss
        # Reparaturtuerme (Repair Turret) zwischen den Geschuetzen an der Mauer
        sg.place_turrets(ship, rng, "repair-turret", s["repair"], "festung", front_bias=0.0, max_md=depth + 2)
        R0 = max(abs(ship.v0), abs(ship.v1))
        targets = [(0, -R0 * 0.45), (0, R0 * 0.45), (-R0 * 0.45, 0), (-R0 * 0.35, -R0 * 0.35)]
        for i in range((s["shields"] + 1) // 2):
            shield = sg.SHIELD_BY_TIER[s["tier"]] if rng.random() < 0.6 else "nh-shield-generator"
            sg.place_interior(ship, rng, shield, 1, targets[i % len(targets)], min_d=depth)
            sg.place_interior(ship, rng, "nh-shield-capacitor" if kind in ("gleba", "prime") else "nh-shield-battery",
                              1, targets[i % len(targets)], min_d=depth)
        # Hangars verteilt (je Paar ein anderes Ziel), notfalls naeher an der Mauer
        for i in range((s["hangars"] + 1) // 2):
            tgt = targets[(i + 1) % len(targets)]
            if not sg.place_interior(ship, rng, "nh-hangar", 1, tgt, min_d=depth):
                sg.place_interior(ship, rng, "nh-hangar", 1, tgt, min_d=max(2, depth - 2))
        sg.place_deco(ship, rng, s["deco"])
        demand = sum(sg.DRAIN.get(e["name"], 0) for e in ship.ents) + 100 * sum(
            1 for e in ship.ents if "shield-generator" in e["name"])
        if not plants:
            n = max(1, math.ceil(demand * 1.4 / sg.SOLAR_KW / 2))
            if sg.place_interior(ship, rng, "solar-panel", n, (0, 10), min_d=depth) < n:
                continue
        sg.place_interior(ship, rng, "accumulator", max(1, s["tier"]), (0, -8), min_d=depth)
        if not sg.place_poles(ship, rng, s["pole"]):
            continue
        sg.place_walls(ship)
        errs = sg.validate(ship)
        if errs:
            continue
        return ship, attempt
    return None, None


# ---------------------------------------------------------------------------------------------------------------
# Wachstums-Bauteile: Mitte (0, 0), Innenraum Kacheln -4..3, Mauerring auf -5 und 4 (Luecke im Sueden)

MODULES = {
    "nest": dict(weight=30, title=("Geschütznest", "Gun Nest"),
                 parts=[("gun-turret", -2, -2), ("gun-turret", 2, -2), ("gun-turret", -2, 2), ("gun-turret", 2, 2)]),
    "moerser": dict(weight=15, title=("Mörser-Stellung", "Mortar Pit"),
                    parts=[("nh-breaker-mortar", -2, -2), ("nh-breaker-mortar", 2, -2), ("gun-turret", -2, 2),
                           ("gun-turret", 2, 2)]),
    "raketen": dict(weight=15, title=("Raketen-Batterie", "Rocket Battery"),
                    parts=[("rocket-turret", -1.5, -1.5), ("rocket-turret", 1.5, -1.5), ("gun-turret", -2, 2),
                           ("gun-turret", 2, 2)]),
    "laser": dict(weight=15, title=("Laser-Nest", "Laser Nest"),
                  parts=[("laser-turret", -3, -3), ("laser-turret", 3, -3), ("accumulator", 0, -3),
                         ("medium-electric-pole", 0.5, -0.5), ("solar-panel", -2.5, 1.5), ("solar-panel", 2.5, 1.5)]),
    "tesla": dict(weight=10, title=("Tesla-Stellung", "Tesla Post"),
                  parts=[("tesla-turret", 0, -2), ("accumulator", -3, 2), ("accumulator", 3, 2),
                         ("medium-electric-pole", -0.5, 0.5), ("solar-panel", -0.5, 2.5), ("gun-turret", -3, -2)]),
    "fabrik": dict(weight=15, title=("Hive-Fabrik", "Hive Factory"),
                   parts=[("assembling-machine-3", -2.5, -2.5), ("assembling-machine-3", 2.5, -2.5),
                          ("storage-tank", -2.5, 1.5), ("solar-panel", 2.5, 1.5), ("medium-electric-pole", -0.5, -0.5)]),
    "kaserne": dict(weight=15, title=("Kasernen-Posten", "Barracks Post"), extra="nh-barracks",
                    parts=[("gun-turret", -3, -3), ("gun-turret", 3, -3)]),
    "bunker": dict(weight=15, title=("Mörser-Bunker", "Mortar Bunker"),
                   parts=[("nh-breaker-mortar", -3, -3), ("nh-breaker-mortar", 3, -3), ("rocket-turret", -1.5, 1.5),
                          ("gun-turret", 3, 2)]),
    "werkstatt": dict(weight=10, title=("Reparatur-Werkstatt", "Repair Shop"),
                      parts=[("repair-turret", -3, -3), ("repair-turret", 3, -3), ("gun-turret", -2, 2),
                             ("gun-turret", 2, 2), ("medium-electric-pole", -0.5, -0.5), ("solar-panel", 0.5, -2.5)]),
    # Mod-Bauteile (Heavy Gun Turret / Scattergun Turret)
    "schwer-mg": dict(weight=20, title=("Schwere MG-Stellung", "Heavy MG Post"),
                      parts=[("heavy-gun-turret", -2.5, -2.5), ("heavy-gun-turret", 2.5, -2.5), ("gun-turret", -2, 2),
                             ("gun-turret", 2, 2)]),
    "schrot": dict(weight=15, title=("Schrot-Nest", "Scattergun Nest"),
                   parts=[("w93-scattergun-turret", -2, -2), ("w93-scattergun-turret", 2, -2),
                          ("w93-scattergun-turret", -2, 2), ("w93-scattergun-turret", 2, 2)]),
    "kanonen": dict(weight=15, title=("Kanonen-Batterie", "Cannon Battery"),
                    parts=[("w93-lcannon-turret", -2.5, -2.5), ("w93-hcannon-turret", 2.5, -2.5),
                           ("w93-hmg-turret", -2.5, 1.5), ("w93-gatling-turret", 2.5, 1.5)]),
    "w93-raketen": dict(weight=10, title=("Raketenwerfer-Stand", "Rocket Launcher Post"),
                        parts=[("w93-rocket-turret", -2.5, -2.5), ("w93-rocket-turret", 2.5, -2.5),
                               ("w93-scattergun-turret", -2, 2), ("w93-scattergun-turret", 2, 2)]),
    "plasma": dict(weight=10, title=("Plasma-Nest", "Plasma Nest"),
                   parts=[("w93-plaser-turret", -2.5, -2.5), ("w93-plaser-turret", 2.5, -2.5),
                          ("medium-electric-pole", -0.5, -0.5), ("accumulator", 0, 2), ("solar-panel", -2.5, 1.5),
                          ("solar-panel", 2.5, 1.5)]),
}


def module_entities(parts, gap=(-1, 0)):
    """Teile + Mauerring (Luecke `gap` im Sueden); prueft Ueberlappung, Innenraum und Stromversorgung."""
    ents = []
    for name, cu, cv in parts:
        w, h, _ = ENT[name]
        ents.append({"name": name, "u": cu - w / 2, "v": cv - h / 2, "w": w, "h": h, "dir": NORTH})
    for x in range(-5, 5):
        for y in range(-5, 5):
            if (x in (-5, 4) or y in (-5, 4)) and not (y == 4 and x in gap):
                ents.append({"name": "stone-wall", "u": x, "v": y, "w": 1, "h": 1, "dir": NORTH})
    seen = {}
    for e in ents:
        for i in range(e["w"]):
            for j in range(e["h"]):
                c = (e["u"] + i, e["v"] + j)
                assert -5 <= c[0] <= 4 and -5 <= c[1] <= 4, (e["name"], c)
                assert c not in seen, (e["name"], seen.get(c), c)
                seen[c] = e["name"]
    poles = [e for e in ents if e["name"] in POLES]
    for e in ents:
        if ENT[e["name"]][2] and e["name"] not in POLES:
            assert any(sg.covers(p, e) for p in poles), ("ohne Strom", e["name"])
    return ents


def build(master):
    designs, report = {}, []
    idx = 0
    for kind, role, planet, count in PLAN:
        for n in range(1, count + 1):
            seed = master.randrange(1 << 30)
            layout = LAYOUTS[(idx + n) % len(LAYOUTS)]
            theme = "gemischt" if kind in ("gleba", "prime") else sg.choose_arche("festung", SPEC[kind]["tier"], master)
            idx += 1
            ship, attempts = generate_base(kind, planet, seed, layout, theme)
            for _ in range(10):
                if ship:
                    break
                seed = master.randrange(1 << 30)
                ship, attempts = generate_base(kind, planet, seed, layout, theme)
            if not ship:
                report.append(f"FEHLER Basis {kind} {planet} seed={seed}")
                continue
            if kind == "prime":
                key, de, en = f"base-prime-{n:02d}", f"Haupt-Hive {n}", f"Prime Hive {n}"
            elif kind == "gleba":
                key, de, en = f"base-gleba-mother-{n:02d}", f"Gleba-Hive {n}", f"Gleba Hive {n}"
            elif kind == "mission":
                key = f"base-{planet}-mission-{n:02d}"
                de, en = f"Hive-Vorposten {PLANET_DE[planet]} {n}", f"Hive Outpost {PLANET_EN[planet]} {n}"
            else:
                key = f"base-{planet}-colony-{n:02d}"
                de, en = f"Hive-Kolonie {PLANET_DE[planet]} {n}", f"Hive Colony {PLANET_EN[planet]} {n}"
            u0, v0, u1, v1 = sg.bounds(ship.tiles)
            de = f"{de} ({LAYOUTS_DE[layout]}, {sg.ARCHE_DE[theme]})"
            en = f"{en} ({LAYOUTS_EN[layout]}, {sg.ARCHE_EN[theme]})"
            designs[key] = {"_title_en": en, "_theme": theme, "_layout": layout, "title": de, "class": "base", "role": role, "planet": planet,
                            "tier": SPEC[kind]["tier"], "seed": seed, "tile_rows": sg.tile_rows(ship),
                            "entities": sg.lua_entities(ship), "_stats": sg.ship_stats(ship),
                            "_size": [u1 - u0 + 1, v1 - v0 + 1], "_blueprint": sg.blueprint_string(key, ship)}
            report.append(f"ok {key:36s} {u1 - u0 + 1:3d}x{v1 - v0 + 1:<3d} Kacheln={len(ship.tiles):5d} "
                          f"Gebaeude={len(ship.ents):4d} Versuche={attempts + 1}")
    for name, m in MODULES.items():
        ents = module_entities(m["parts"], m.get("gap", (-1, 0)))
        fake = Ship({(u, v) for u in range(-6, 6) for v in range(-6, 6)})
        fake.ents = ents
        key = f"module-{name}"
        entry = {"_title_en": m["title"][1], "title": m["title"][0], "class": "module", "weight": m["weight"],
                 "size": 6, "entities": sg.lua_entities(fake), "_stats": sg.ship_stats(fake), "_size": [12, 12],
                 "_blueprint": sg.blueprint_string(key, fake)}
        if m.get("extra"):
            entry["extra"] = m["extra"]
        designs[key] = entry
        report.append(f"ok {key:36s} Bauteil Gebaeude={len(ents)}")
    return designs, report
