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
from shipgen import ENT, NORTH, EAST, Ship, POLES

PLANET_DE = {"nauvis": "Nauvis", "vulcanus": "Vulkanus", "gleba": "Gleba", "fulgora": "Fulgora", "aquilo": "Aquilo"}
PLANET_EN = {"nauvis": "Nauvis", "vulcanus": "Vulcanus", "gleba": "Gleba", "fulgora": "Fulgora", "aquilo": "Aquilo"}

# Groesse und Bewaffnung je Rolle (Anzahlen = Gebaeude, werden paarweise gespiegelt)
SPEC = {
    "colony":  dict(depots=(1, 1), repair=2, R=(10, 12), lobes=(0, 1), gun=(4, 6), rocket=(0, 2), laser=(0, 0), mortar=(0, 2), rail=0,
                    tesla=0, shields=0, hangars=1, walls=1, deco=0.15, tier=1, pole="medium-electric-pole"),
    "mission": dict(depots=(1, 1), repair=4, R=(17, 20), lobes=(1, 2), gun=(8, 12), rocket=(2, 4), laser=(2, 4), mortar=(2, 4), rail=0,
                    tesla=0, shields=1, hangars=4, walls=1, deco=0.18, tier=3, pole="medium-electric-pole"),
    # Mütter (User 2026-12-11: „Basen sollen groß sein, Gleba nicht riesig, Aquilo schon“; Panzer mit Reichweite 32
    # räumten die alten Mütter aus sicherer Entfernung ab): Bewaffnung über MOTHER_GUNS statt gun/rocket/laser
    "gleba":   dict(depots=(3, 4), repair=12, R=(40, 44), lobes=(2, 3), gun=(0, 0), rocket=(0, 0), laser=(0, 0), mortar=(6, 8), rail=4,
                    tesla=4, shields=4, hangars=8, walls=2, deco=0.2, tier=4, pole="substation"),
    "prime":   dict(depots=(6, 6), repair=20, R=(62, 68), lobes=(3, 5), gun=(0, 0), rocket=(0, 0), laser=(0, 0), mortar=(12, 14), rail=10,
                    tesla=8, shields=8, hangars=12, walls=3, deco=0.22, tier=5, pole="substation"),
    # Außenposten (User 2026-12-07: „alles bauen“): eigene Basen je Schwierigkeit statt geliehener Kolonie-/Missions-Basen
    "op-leicht": dict(depots=(1, 1), repair=2, R=(11, 13), lobes=(0, 1), gun=(5, 7), rocket=(0, 2), laser=(0, 0), mortar=(0, 2),
                      rail=0, tesla=0, shields=0, hangars=1, walls=1, deco=0.15, tier=1, pole="medium-electric-pole"),
    "op-mittel": dict(depots=(1, 1), repair=3, R=(13, 16), lobes=(0, 1), gun=(6, 9), rocket=(1, 3), laser=(0, 2), mortar=(1, 2),
                      rail=0, tesla=0, shields=1, hangars=2, walls=1, deco=0.16, tier=2, pole="medium-electric-pole"),
    "op-schwer": dict(depots=(1, 1), repair=4, R=(17, 20), lobes=(1, 2), gun=(9, 12), rocket=(2, 4), laser=(2, 4), mortar=(2, 4),
                      rail=1, tesla=0, shields=2, hangars=3, walls=1, deco=0.16, tier=3, pole="medium-electric-pole"),
    "op-boss":   dict(depots=(1, 2), repair=6, R=(22, 25), lobes=(1, 2), gun=(14, 18), rocket=(4, 6), laser=(4, 6), mortar=(3, 5),
                      rail=2, tesla=1, shields=2, hangars=4, walls=2, deco=0.18, tier=4, pole="substation"),
}

# Strom je Rolle und Planet: Liste (Modul-Art, Paare); leer = Solar + Akkus
POWER = {
    ("colony", "nauvis"): [("dampf", 1)], ("colony", "vulcanus"): [("dampf", 1)], ("colony", "fulgora"): [("dampf", 1)],
    ("colony", "aquilo"): [("kern", 1)], ("colony", "gleba"): [("dampf", 1)],
    ("mission", "nauvis"): [("dampf", 1)], ("mission", "vulcanus"): [("kern", 1)], ("mission", "gleba"): [("dampf", 1)],
    ("mission", "fulgora"): [("kern", 1)], ("mission", "aquilo"): [("fusion", 1)],
    # Mütter mit Fusion (User 2026-12-11): heiße Kernreaktoren explodierten beim Zerstören als Atombombe und rissen per
    # Kettenreaktion die ganze Basis weg (headless gemessen: 400–600 Gebäude in 3 s)
    ("gleba", "gleba"): [("fusion", 1)], ("prime", "vulcanus"): [("fusion", 2)],
}
# Ziele „zerstören“ je Missions-Art (wie missions.TYPES in der Mod): jede Liste braucht mindestens ein Gebäude in der
# Basis, sonst wäre die Phase sofort erledigt (2026-12-07, nach dem Nexus-Fehler der kleinen Protoss-Basen).
SHIELDS = ["nh-shield-generator", "shield-generators-generator", "shield-generators-generator-advanced",
           "shield-generators-generator-elite", "shield-generators-generator-ultimate"]
KILL_TARGETS = {
    "werft": [["assembling-machine-3", "chemical-plant"]], "artillerie": [["nh-breaker-mortar", "railgun-turret"]],
    "labor": [["lab"]], "depot": [["nh-vehicle-depot"]], "brut": [["nh-barracks", "nh-hangar"]],
    "schild": [["steam-turbine", "steam-engine", "fusion-generator"], SHIELDS],
    "kraftwerk": [["nuclear-reactor", "fusion-reactor", "boiler"]], "schmelze": [["electric-furnace"]],
    "horchposten": [["radar"]], "startrampe": [["rocket-silo"]], "gefaengnis": [["nh-barracks", "radar"]],
}


def kill_ok(ship, key):
    """Alle Zerstör-Ziele der Missions-Art `key` haben Gebäude in der Basis (Mod-Ersatz `alt` zählt mit)."""
    names = {e["name"] for e in ship.ents} | {e.get("alt") for e in ship.ents if e.get("alt")}
    return all(any(n in names for n in group) for group in KILL_TARGETS.get(key, []))


# Planeten-Gebäude je Gelände (User 2026-12-07: „alles thematisiert?“): (Name, Paare)
PLANET_BUILDINGS = {
    "aquilo": [("heating-tower", 2)],
    "fulgora": [("lightning-collector", 1), ("lightning-rod", 2)],
    "gleba": [("agricultural-tower", 2)],
    "vulcanus": [("big-mining-drill", 1)],
}
# Außenposten: leicht/mittel wie Kolonien, schwer wie Missionen, Boss mit Kernkraft (Aquilo Fusion)
for _p in ("nauvis", "vulcanus", "gleba", "fulgora", "aquilo"):
    POWER[("op-leicht", _p)] = POWER[("colony", _p)]
    POWER[("op-mittel", _p)] = POWER[("colony", _p)]
    POWER[("op-schwer", _p)] = POWER[("mission", _p)]
    POWER[("op-boss", _p)] = [("fusion", 1)] if _p == "aquilo" else [("kern", 1)]

PLANETS = ("nauvis", "vulcanus", "gleba", "fulgora", "aquilo")

# Was gebaut wird (ohne Missionen und Mütter): (Art, Rolle fuer die Mod, Planet, Anzahl Entwuerfe)
PLAN = [("colony", "colony", p, 24) for p in PLANETS]

# Mütter (User 2026-12-11): je genau ein fester Entwurf, eigener Zufall (unabhängig vom Haupt-Zufall), gewählt aus
# Vorschlägen (mothergen.py). Eintrag: Grundriss, Charakter, Seed; None = noch nicht gewählt (dann Vorschlag 1).
MOTHER_PLANET = {"gleba": "gleba", "prime": "vulcanus"}
MOTHER_FIXED = {"gleba": {"layout": "stern", "char": "schmiede", "seed": 862404537}, "prime": {"layout": "blob", "char": "bollwerk", "seed": 696807089}}
# Bewaffnung der Mütter: (Anzahl lo, hi, Namen). „fern“ reicht weiter als Panzer (Bob-Panzer 32/34), Nahabwehr gegen
# Truppen an der Mauer. Fehlt eine Mod, setzt die Mod den Ersatz (ALT, bei Kanonen/Raketen rocket-turret, Reichweite 36).
MOTHER_GUNS = {
    "gleba": [((36, 42), ["rocket-turret", "w93-lcannon-turret2", "w93-hcannon-turret", "w93-rocket-turret",
                          "w93-plaser-turret2", "w93-tlaser-turret", "bob-sniper-turret-2", "bob-sniper-turret-3",
                          "bob-plasma-turret-2", "w93-gatling-turret2"]),
              ((12, 16), ["nh-hive-gatling", "bob-gun-turret-4", "w93-scattergun-turret", "heavy-gun-turret"])],
    "prime": [((84, 96), ["railgun-turret", "w93-hcannon-turret2", "w93-dcannon-turret2", "w93-rocket-turret2",
                          "w93-tlaser-turret2", "w93-beam-turret2", "bob-plasma-turret-3", "bob-plasma-turret-4",
                          "bob-sniper-turret-3", "w93-gatling-turret2"]),
              ((24, 30), ["nh-hive-gatling", "bob-gun-turret-5", "w93-scattergun-turret", "heavy-gun-turret"])],
}
# Geschütze der Mütter dürfen in zwei Reihen hinter der Mauer stehen (sonst passt die Zahl nicht an den Rand)
MOTHER_RING_EXTRA = 5
# Reihe weitreichender Geschütze direkt am inneren Wall (Reichweite 60–95, Außenring endet 24/26 Felder davor)
MOTHER_INNER_LONG = {"gleba": [("w93-hcannon-turret2", 4), ("w93-dcannon-turret2", 4)],
                     "prime": [("w93-hcannon-turret2", 16), ("w93-rocket-turret2", 12), ("w93-dcannon-turret2", 12),
                               ("bob-plasma-turret-4", 8)]}


# Zweiter Verteidigungsring (User 2026-12-11: „können wir ihnen 2 Ringe geben?“): freie Todeszone `gap` Felder breit
# um die Basis, dann ein Gürtel `band` breit: Außenmauer doppelt, Innenmauer einfach, dazwischen Munitionsgeschütze
# (kein Strom nötig, die Mod füllt Munition nach). Anzahl = Paare.
OUTER_RING = {
    # User 2026-12-11 („Hives noch viel zu schwach“ → dichter Außenring): 2,5 × Geschütze, dazu Strom-Geschütze
    # (Railgun, Plasma, Tesla-Laser) mit eigenen Umspannwerken (Kette im Ring + Speichen über die Todeszone).
    "gleba": dict(gap=14, band=10, pairs=24, spokes=3,
                  guns=["rocket-turret", "w93-lcannon-turret2", "w93-lcannon-turret", "w93-rocket-turret",
                        "bob-sniper-turret-3", "nh-breaker-mortar"],
                  power=["railgun-turret", "bob-plasma-turret-3", "w93-tlaser-turret2"], power_share=0.3),
    "prime": dict(gap=16, band=10, pairs=65, spokes=5,
                  guns=["w93-hcannon-turret2", "w93-dcannon-turret2", "w93-rocket-turret2", "bob-sniper-turret-3",
                        "rocket-turret", "nh-breaker-mortar"],
                  power=["railgun-turret", "bob-plasma-turret-4", "w93-tlaser-turret2"], power_share=0.5),
}
RING_POLE = "substation"


def ring_distance(tiles, limit):
    """Abstand (Achtel-Näherung eines Kreises) jedes Felds außerhalb von `tiles` bis `limit`."""
    import heapq
    dist = {}
    heap = []
    for (u, v) in tiles:
        for du, dv in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            c = (u + du, v + dv)
            if c not in tiles:
                heap.append((0.5, c))
    heapq.heapify(heap)
    steps = [(1, 0, 1.0), (-1, 0, 1.0), (0, 1, 1.0), (0, -1, 1.0), (1, 1, 1.414), (1, -1, 1.414), (-1, 1, 1.414),
             (-1, -1, 1.414)]
    while heap:
        d, c = heapq.heappop(heap)
        if c in dist or d > limit:
            continue
        dist[c] = d
        for du, dv, w in steps:
            n = (c[0] + du, c[1] + dv)
            if n not in dist and n not in tiles:
                heapq.heappush(heap, (d + w, n))
    return dist




def _ring_angle(u, v):
    """Winkel auf der linken Hälfte von oben (−π/2) nach unten (π/2), stetig."""
    return math.atan2(v, -u)


def add_outer_ring(ship, rng, kind):
    cfg = OUTER_RING[kind]
    gap, band = cfg["gap"], cfg["band"]
    base_tiles = set(ship.tiles)
    dist = ring_distance(base_tiles, gap + band)
    belt = {c for c, d in dist.items() if d > gap}
    # Todeszone gehört zum Boden der Basis (Fundament im Wasser, sonst kommt im Sumpf niemand an den inneren Wall)
    ship.tiles = base_tiles | set(dist)
    # Wälle über 8er-Nachbarn (über den Abstand allein blieben schräge Stücke löchrig): innen eine Lage an der
    # Todeszone, außen zwei Lagen am freien Feld
    n8 = [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)]
    inner_wall = {c for c in belt if any((c[0] + a, c[1] + b) not in belt and (c[0] + a, c[1] + b) in dist
                                         or (c[0] + a, c[1] + b) in base_tiles for a, b in n8)}
    outer1 = {c for c in belt if any((c[0] + a, c[1] + b) not in belt and (c[0] + a, c[1] + b) not in dist
                                     and (c[0] + a, c[1] + b) not in base_tiles for a, b in n8)}
    outer2 = {c for c in belt - outer1 if any((c[0] + a, c[1] + b) in outer1 for a, b in n8)}
    walls = inner_wall | outer1 | outer2
    inner = {c for c in belt if c not in walls}
    pw, ph, _ = ENT[RING_POLE]
    reach = POLES[RING_POLE][1]

    def fits(u, v, w, h):
        return all((u + i, v + j) in inner for i in range(w) for j in range(h)) and ship.free(u, v, w, h)

    # 1) Umspannwerke als Kette auf der Mittellinie des Bands (oben/unten mittig, dazwischen alle ≤ reach−2)
    mid = gap + band // 2
    line = sorted(((_ring_angle(u + 1, v + 1), u, v) for (u, v) in inner
                   if u <= -1 and abs(dist[(u, v)] - mid) < 0.75 and fits(u, v, pw, ph)))
    ring_poles = []
    for want in (-math.pi / 2, math.pi / 2):  # mittig oben und unten
        cands = [(u, v) for (u, v) in inner if u == -1 and fits(-1, v, pw, ph)]
        cands = [c for c in cands if (c[1] < 0) == (want < 0)]
        if cands:
            u, v = min(cands, key=lambda c: abs(dist[c] - mid))
            if ship.put(RING_POLE, -1, v):
                ring_poles.append((-1, v))
    last = min(ring_poles, key=lambda c: c[1]) if ring_poles else None
    for a, u, v in line:
        if last is None or math.hypot(u - last[0], v - last[1]) >= reach - 3:
            if ship.put(RING_POLE, u, v):
                ring_poles.append((u, v))
                last = (u, v)
    # 2) Speichen über die Todeszone zur Basis (gleichmäßig nach Winkel, gespiegelt)
    base_poles = [(e["u"], e["v"]) for e in ship.ents if e["name"] == RING_POLE and (e["u"], e["v"]) in base_tiles]
    left = sorted((p for p in ring_poles if p[0] < -1), key=lambda p: _ring_angle(p[0] + 1, p[1] + 1))
    spokes = 0
    for k in range(cfg["spokes"]):
        if not left or not base_poles:
            break
        want = -math.pi / 2 + math.pi * (k + 0.5) / cfg["spokes"]
        start = min(left, key=lambda p: abs(_ring_angle(p[0] + 1, p[1] + 1) - want))
        target = min(base_poles, key=lambda p: math.hypot(p[0] - start[0], p[1] - start[1]))
        cur = start
        for _ in range(8):
            d = math.hypot(target[0] - cur[0], target[1] - cur[1])
            if d <= reach - 1:
                spokes += 1
                break
            step = reach - 3
            nu = cur[0] + (target[0] - cur[0]) * step / d
            nv = cur[1] + (target[1] - cur[1]) * step / d
            best = None
            for du in range(-3, 4):
                for dv in range(-3, 4):
                    u, v = int(round(nu)) + du, int(round(nv)) + dv
                    if u + pw > -1 or math.hypot(u - cur[0], v - cur[1]) > reach - 1:
                        continue
                    if any((u + i, v + j) in walls or (u + i, v + j) in ship.occ for i in range(pw) for j in range(ph)):
                        continue
                    sc = math.hypot(u - target[0], v - target[1])
                    if best is None or sc < best[0]:
                        best = (sc, u, v)
            if not best:
                break
            u, v = best[1], best[2]
            cells = {(u + i, v + j) for i in range(pw) for j in range(ph)}
            ship.tiles |= cells | {(-x - 1, y) for (x, y) in cells}
            if not ship.put(RING_POLE, u, v):
                break
            cur = (u, v)

    # 3) Geschütze: je Zielwinkel das freie Feld mit dem kleinsten Winkelabstand, Strom-Geschütze nur unter
    #    einem Ring-Umspannwerk
    def powered(u, v, w, h):
        e = {"u": u, "v": v, "w": w, "h": h}
        return any(sg.covers({"name": RING_POLE, "u": pu, "v": pv, "w": pw, "h": ph}, e) for pu, pv in ring_poles)

    cells = sorted((_ring_angle(u + 1.5, v + 1.5), u, v) for (u, v) in inner if u <= -4)
    pairs = cfg["pairs"]
    placed = 0
    for k in range(pairs):
        want = -math.pi / 2 + math.pi * (k + 0.5) / pairs
        name = rng.choice(cfg["power"]) if rng.random() < cfg["power_share"] else rng.choice(cfg["guns"])
        best = None
        for a, u, v in cells:
            if abs(a - want) > math.pi / pairs:
                continue
            for direction in (NORTH, EAST):
                w, h = ship.size(name, direction)
                if u + w > -1 or not fits(u, v, w, h):
                    continue
                if ENT[name][2] and not powered(u, v, w, h):
                    continue
                sc = abs(a - want) + rng.random() * 0.02
                if best is None or sc < best[0]:
                    best = (sc, u, v, direction)
        if best and ship.put(name, best[1], best[2], best[3]):
            placed += 1
    for c in sorted(walls):
        if c not in ship.occ:
            ship._place("stone-wall", c[0], c[1], 1, 1, NORTH)
    ship.u0, ship.v0, ship.u1, ship.v1 = sg.bounds(ship.tiles)
    print(f"  Außenring {kind}: {placed} Geschütz-Paare, {len(ring_poles)} Umspannwerke, {spokes} Speichen")
    return placed


# Schildring der Mütter (User 2026-12-11: „Schilde installieren in den inneren Ringen“): Generatoren der Mod Shield
# Generators (wirken am Boden; unsere nh-Schilde nur auf Plattformen) gleichmäßig innen am inneren Wall, Paare.
MOTHER_SHIELD_RING = {"gleba": 4, "prime": 8}


def place_shield_ring(ship, rng, kind, depth):
    name = sg.SHIELD_BY_TIER[SPEC[kind]["tier"]]
    w, h, _ = ENT[name]
    lo, hi = depth + 1, depth + MOTHER_RING_EXTRA + 6
    cands = []
    for u in range(ship.u0, -w + 1):
        for v in range(ship.v0, ship.v1 + 1):
            if not ship.free(u, v, w, h):
                continue
            md = ship.min_dist(u, v, w, h)
            if lo <= md <= hi:
                cands.append((math.atan2(v + h / 2, u + w / 2), md, u, v))
    cands.sort()
    pairs = MOTHER_SHIELD_RING[kind]
    step = math.pi / pairs
    placed = 0
    for k in range(pairs):
        want = math.atan2(math.sin(-math.pi / 2 - step * (k + 0.5)), math.cos(-math.pi / 2 - step * (k + 0.5)))
        best = None
        for a, md, u, v in cands:
            da = abs(math.atan2(math.sin(a - want), math.cos(a - want)))
            if da < step / 2 and ship.free(u, v, w, h):
                score = da + md * 0.02 + rng.random() * 0.05
                if best is None or score < best[0]:
                    best = (score, u, v)
        if best and ship.put(name, best[1], best[2]):
            placed += 1
    return placed


def mother_loadout(kind, rng):
    want = {}
    for (lo, hi), names in MOTHER_GUNS[kind]:
        picks = rng.sample(names, min(len(names), rng.randint(4, 6)))
        for _ in range(rng.randint(lo, hi)):
            n = rng.choice(picks)
            want[n] = want.get(n, 0) + 1
    return want

# ---------------------------------------------------------------------------------------------------------------
# Charakter je Basis: veraendert Bewaffnung, Mauern, Hangars, Depots, Deko und die Fahrzeug-Truppe.
#   mul:  Faktoren fuer Anzahlen (gun, rocket, laser, mortar, hangars, deco, R)
#   add:  Zuschlaege (walls, rail, tesla, shields, depots, hangars, barracks, radars, power)
#   arche: bevorzugte Waffenfamilie (ab Stufe), deco: Deko-Gebaeude, vehicles: Fahrzeug-Stil fuer die Mod
#   (scripts/hive-vehicles.lua: leicht, panzer, flammen, droiden, spinnen, gemischt)
CHARS = {
    "bollwerk":   dict(de="Bollwerk", en="Bulwark", mul=dict(gun=1.3, rocket=1.2, hangars=0.5, deco=0.6),
                       add=dict(walls=1), vehicles="panzer"),
    "brut":       dict(de="Brutstätte", en="Brood Nest", mul=dict(gun=0.75, hangars=2.0),
                       add=dict(hangars=2, barracks=1), arche=("sturm", 1), vehicles="droiden"),
    "artillerie": dict(de="Artilleriestellung", en="Artillery Post", mul=dict(mortar=2.0, gun=0.8),
                       add=dict(mortar=2, rail=1), arche=("artillerie", 3), vehicles="leicht"),
    "schmiede":   dict(de="Schmiede", en="Forge", mul=dict(deco=2.2, gun=0.85),
                       deco=["electric-furnace", "electric-furnace", "assembling-machine-3", "chemical-plant"],
                       vehicles="flammen"),
    "schildburg": dict(de="Schildburg", en="Shield Keep", mul=dict(laser=1.5), add=dict(shields=2),
                       arche=("laser", 3), vehicles="spinnen"),
    "garnison":   dict(de="Garnison", en="Garrison", mul=dict(gun=0.9), add=dict(depots=2), vehicles="panzer"),
    "igel":       dict(de="Igel", en="Hedgehog", mul=dict(R=0.88, gun=1.4, deco=0.5, hangars=0.5),
                       add=dict(walls=1), vehicles="leicht"),
}

# ---------------------------------------------------------------------------------------------------------------
# Missionen: 10 Arten x 5 Gelaende = 50, jede mit eigenem Decknamen, eigener Wachstation (shipgen, Klasse
# "mission") und Lagebericht (Locale). Beute macht die Mod selbst (config.MISSION_TYPE_LOOT); `loot` hier nur als Notiz.
#   ship = (Rolle, Waffenfamilie) der Wachstation; sonst wie CHARS.
MISSION_TYPES = {
    "werft": dict(de="Werft", en="Shipyard", mul=dict(deco=2.0, hangars=1.5),
                  deco=["assembling-machine-3", "assembling-machine-3", "chemical-plant", "storage-tank"],
                  add=dict(hangars=2), ship=("traeger", "sturm"), vehicles="leicht",
                  loot=[("low-density-structure", 50), ("processing-unit", 30)],
                  text=("Hier schweißt die Hive neue Schiffsrümpfe zusammen. In den Hallen lagert Leichtbau-Material.",
                        "The Hive welds new hulls here. Its halls are full of low density structures.")),
    "artillerie": dict(de="Artilleriestellung", en="Artillery Battery", mul=dict(mortar=2.5, gun=0.8),
                       add=dict(mortar=4, rail=2), arche=("artillerie", 3), ship=("belagerer", "artillerie"),
                       vehicles="panzer", loot=[("explosives", 150), ("artillery-shell", 10)],
                       text=("Schwere Mörser und Railguns – Mauern helfen hier wenig. Im Munitionslager liegt Sprengstoff.",
                             "Heavy mortars and railguns – walls won't help much here. The magazine holds explosives.")),
    "labor": dict(de="Forschungslabor", en="Research Lab", mul=dict(laser=1.5, deco=1.5), add=dict(shields=2),
                  deco=["lab", "lab", "assembling-machine-3", "chemical-plant"], arche=("laser", 3),
                  ship=("laser", "laser"), vehicles="droiden", loot=[("nh-hive-data", 40), ("processing-unit", 20)],
                  text=("Die Hive erforscht hier etwas. Die Labore sind von Schilden und Lasern geschützt – viele Hive-Daten.",
                        "The Hive researches something here. Shields and lasers guard the labs – lots of Hive data.")),
    "depot": dict(de="Panzerdepot", en="Tank Depot", mul=dict(gun=0.9), add=dict(depots=3), arche=("kanonen", 2),
                  ship=("jaeger", "kanonen"), vehicles="panzer", loot=[("engine-unit", 60), ("steel-plate", 300)],
                  text=("Ein Depot voller roter Panzer. Die Hallen spucken laufend neue Fahrzeuge aus.",
                        "A depot full of red tanks. Its halls keep spitting out new vehicles.")),
    "brut": dict(de="Brutkammer", en="Brood Chamber", mul=dict(hangars=2.5, gun=0.8), add=dict(hangars=4, barracks=2),
                 ship=("traeger", "sturm"), vehicles="droiden", loot=[("nh-hive-core", 30)],
                 text=("Hier schlüpfen Hive-Soldaten und Drohnen. Erst die Kasernen und Hangars, sonst hört es nie auf.",
                       "Hive soldiers and drones hatch here. Take out barracks and hangars first or it never stops.")),
    "schild": dict(de="Schildfestung", en="Shield Fortress", mul=dict(laser=1.5), add=dict(shields=4, walls=1),
                   arche=("laser", 3), ship=("festung", "laser"), vehicles="spinnen",
                   loot=[("battery", 150), ("accumulator", 20)],
                   text=("Mehrere Schildgeneratoren decken sich gegenseitig. Erst das Kraftwerk, dann die Schilde.",
                         "Several shield generators cover each other. Power plant first, then the shields.")),
    "kraftwerk": dict(de="Hive-Kraftwerk", en="Hive Power Plant", add=dict(power=1), mul=dict(deco=0.6),
                      arche=("raketen", 2), ship=("festung", "raketen"), vehicles="flammen",
                      loot=[("uranium-fuel-cell", 20), ("steel-plate", 200)],
                      text=("Die Hive versorgt von hier ihre Vorposten mit Strom. Die Reaktoren sind gut bewacht.",
                            "The Hive powers its outposts from here. The reactors are well guarded.")),
    "schmelze": dict(de="Schmelzwerk", en="Smelter", mul=dict(deco=2.4),
                     deco=["electric-furnace", "electric-furnace", "electric-furnace", "storage-tank"],
                     ship=("jaeger", "sturm"), vehicles="flammen", loot=[("steel-plate", 400), ("copper-plate", 400)],
                     text=("Reihen von Elektroöfen. Die Hive schmilzt hier Metall für ihre Schiffe – viel Beute.",
                           "Rows of electric furnaces. The Hive smelts metal for its ships here – plenty of loot.")),
    "horchposten": dict(de="Horchposten", en="Listening Post", mul=dict(R=0.9, gun=0.9), add=dict(radars=3),
                        arche=("scharf", 2), ship=("jaeger", "scharf"), vehicles="leicht",
                        loot=[("nh-hive-data", 30), ("radar", 10)],
                        text=("Radaranlagen, die deine Schiffe verfolgen. Klein, aber mit Scharfschützen-Geschützen.",
                              "Radar arrays that track your ships. Small, but guarded by sniper turrets.")),
    # Neu 2026-12-07 (User: „Missionen sollen spannend sein“): eigene Ziele in scripts/missions.lua
    "startrampe": dict(de="Startrampe", en="Launch Site", mul=dict(deco=1.2, gun=1.1), add=dict(rail=1),
                       must=[("rocket-silo", 1)], deco=["assembling-machine-3", "chemical-plant", "storage-tank"],
                       arche=("raketen", 2), ship=("belagerer", "raketen"), vehicles="leicht",
                       loot=[("low-density-structure", 40), ("rocket-fuel", 40)],
                       text=("Die Hive betankt hier ein neues Schiff in Raketensilos. Zerstöre die Silos, bevor der Countdown abläuft – sonst startet es und greift dich im Orbit an.",
                             "The Hive is fuelling a new ship in rocket silos. Destroy the silos before the countdown ends – or it launches and attacks you in orbit.")),
    "gefaengnis": dict(de="Gefangenenlager", en="Prison Camp", mul=dict(gun=1.1, hangars=0.6), add=dict(barracks=2, radars=2, walls=1),
                       arche=("scharf", 2), ship=("festung", "kanonen"), vehicles="panzer",
                       loot=[("nh-ally-soldier", 10), ("nh-hive-data", 20)],
                       text=("Hinter doppelten Mauern hält die Hive Gefangene fest. Schalte die Wachen aus, öffne die Zellen und halte die Stellung, bis alle draußen sind.",
                             "The Hive holds prisoners behind double walls. Take out the guards, open the cells and hold the position until everyone is out.")),
    "bunker": dict(de="Kommandobunker", en="Command Bunker", mul=dict(R=0.85, gun=1.5, deco=0.4), add=dict(walls=2),
                   arche=("kanonen", 2), ship=("festung", "kanonen"), vehicles="panzer",
                   loot=[("nh-hive-core", 20), ("low-density-structure", 20)],
                   text=("Dicke Mauern, dicht an dicht Geschütze. Mauerbrecher-Mörser oder Railgun mitbringen.",
                         "Thick walls, turrets packed tight. Bring breaker mortars or a railgun.")),
}
CODENAMES = ["Ashkar", "Brakk", "Corvex", "Draal", "Eskar", "Fenrik", "Gorrath", "Hesk", "Ithra", "Jorn",
             "Kael", "Lurak", "Morva", "Nyxar", "Orrin", "Pyrr", "Quelk", "Rask", "Sorn", "Thrax",
             "Ulmar", "Vexa", "Wyrak", "Xalt", "Yrrin", "Zarn", "Ankor", "Belgrav", "Cindra", "Duskar",
             "Embrak", "Fangor", "Grimm", "Huskar", "Irrak", "Jinxa", "Knell", "Lashar", "Mirk", "Nullar",
             "Omenra", "Pikor", "Riftan", "Skorn", "Talonar", "Umbrak", "Vilmar", "Wrathe", "Zelka", "Glomar",
             "Brimgar", "Crosk", "Drevak", "Fyrnis", "Halvek", "Kordra", "Morrak", "Sablin", "Tervok", "Varnis"]


# Ein Satz zum Gelaende, damit sich die 50 Lageberichte unterscheiden
PLANET_FLAVOR = {
    "nauvis": ("Das Gelände ist grün und offen – gut zum Landen, aber die Beißer der Gegend mischen mit.",
               "Green, open terrain – easy to land, but local biters join the fight."),
    "vulcanus": ("Lavafelder und Klippen engen die Landezone ein.",
                 "Lava fields and cliffs narrow the landing zone."),
    "gleba": ("Sumpf und Wasser: Die Hive hat Fundament gelegt, dein Landeplatz ist knapp.",
              "Swamp and water: the Hive laid foundation, landing space is tight."),
    "fulgora": ("Zwischen den Schrott-Inseln liegt Ölsee – die Basis steht auf Fundament.",
                "Oil seas between the scrap islands – the base stands on foundation."),
    "aquilo": ("Eisiger Ammoniak-Ozean, fast nur Fundament der Hive. Landungen sind heikel.",
               "Icy ammonia ocean, almost only Hive foundation. Landings are tricky."),
}


def mission_plan():
    """Die Missionen in fester Reihenfolge (Art x Gelaende, je erste Variante): Art, Gelaende, Deckname."""
    out = []
    for i, (t, p) in enumerate((t, p) for t in MISSION_TYPES for p in PLANETS):
        out.append({"type": t, "planet": p, "code": CODENAMES[i]})
    return out


# Weitere Varianten (User 2026-12-07: „alles bauen“): je Mission (Art x Gelaende) MISSION_VARIANTS Basen statt
# einer, die weiteren mit eigenem Zufall (die erste bleibt gleich), eigenem Decknamen und einem Neben-Charakter.
MISSION_VARIANTS = 3
# Außenposten je Gelaende: Schwierigkeit → Anzahl Entwuerfe
OUTPOST_PLAN = {"leicht": 3, "mittel": 3, "schwer": 3, "boss": 2}
OUTPOST_DE = {"leicht": "leicht", "mittel": "mittel", "schwer": "schwer", "boss": "Boss"}
OUTPOST_EN = {"leicht": "light", "mittel": "medium", "schwer": "heavy", "boss": "boss"}
_SYL_A = ["Ar", "Bel", "Cor", "Dra", "Esk", "Fen", "Gor", "Hal", "Ix", "Jor", "Kal", "Lor", "Mor", "Nyx", "Or", "Pyr",
          "Quor", "Rak", "Sar", "Thr", "Ul", "Vor", "Wyr", "Xan", "Yr", "Zor"]
_SYL_B = ["ak", "eth", "ion", "orn", "ul", "ax", "ira", "esh", "oth", "ugg", "en", "ar", "ix", "oon", "isk", "ath"]


def codename(n):
    """Deckname n (0, 1, ...) fuer die weiteren Missions-Varianten, eindeutig, nicht aus CODENAMES."""
    used = set(CODENAMES)
    i = 0
    seen = []
    while len(seen) <= n:
        a, b = _SYL_A[(i * 7) % len(_SYL_A)], _SYL_B[(i * 5 + i // len(_SYL_A)) % len(_SYL_B)]
        name = a + b
        if name not in used and name not in seen:
            seen.append(name)
        i += 1
    return seen[n]


def mission_plan_extra():
    """Weitere Varianten: Art, Gelaende, Nummer (2..MISSION_VARIANTS), Deckname, Neben-Charakter."""
    out, n = [], 0
    chars = list(CHARS)
    for v in range(2, MISSION_VARIANTS + 1):
        for t in MISSION_TYPES:
            for p in PLANETS:
                out.append({"type": t, "planet": p, "variant": v, "code": codename(n),
                            "char": chars[(n * 3 + v) % len(chars)]})
                n += 1
    return out


def mix_char(main, side):
    """Missions-Art + Neben-Charakter: Faktoren multipliziert, Zuschlaege addiert, Deko/Familie/Fahrzeuge der Art."""
    out = dict(main)
    out["mul"] = dict(side.get("mul", {}))
    for k, v in main.get("mul", {}).items():
        out["mul"][k] = out["mul"].get(k, 1.0) * v
    out["add"] = dict(side.get("add", {}))
    for k, v in main.get("add", {}).items():
        out["add"][k] = out["add"].get(k, 0) + v
    if not main.get("arche") and side.get("arche"):
        out["arche"] = side["arche"]
    return out


def apply_char(spec, ch):
    """Spezifikation + Charakter → neue Spezifikation (Bereiche als (lo, hi))."""
    s = dict(spec)
    mul, add = ch.get("mul", {}), ch.get("add", {})

    def scale(key, f, plus=0):
        v = s[key]
        if isinstance(v, tuple):
            s[key] = (max(0, round(v[0] * f) + plus), max(0, round(v[1] * f) + plus))
        else:
            s[key] = max(0, round(v * f) + plus)

    for key in ("gun", "rocket", "laser", "mortar"):
        scale(key, mul.get(key, 1.0), add.get(key, 0))
    scale("hangars", mul.get("hangars", 1.0), add.get("hangars", 0))
    s["deco"] = s["deco"] * mul.get("deco", 1.0)
    if "R" in mul:
        s["R"] = (round(s["R"][0] * mul["R"]), round(s["R"][1] * mul["R"]))
    s["walls"] = s["walls"] + add.get("walls", 0)
    s["rail"] = s["rail"] + (add.get("rail", 0) if s["tier"] >= 3 else 0)
    s["tesla"] = s["tesla"] + add.get("tesla", 0)
    s["shields"] = s["shields"] + add.get("shields", 0)
    s["depots"] = (s["depots"][0] + add.get("depots", 0), s["depots"][1] + add.get("depots", 0))
    s["barracks"] = add.get("barracks", 0)
    s["radars"] = add.get("radars", 0)
    s["power_extra"] = add.get("power", 0)
    s["deco_names"] = ch.get("deco")
    s["must"] = ch.get("must", [])  # Pflicht-Gebäude der Missions-Art (Ziel „zerstören“), Paare/Mitte
    return s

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


def generate_base(kind, planet, seed, layout="blob", theme="vanilla", char=None):
    s = apply_char(SPEC[kind], char or {})
    rng = random.Random(seed)
    for attempt in range(30):
        # mehr Mauern brauchen mehr Platz; misslingt es oft, waechst der Grundriss langsam mit
        R = rng.randint(*s["R"]) + 2 * (s["walls"] - SPEC[kind]["walls"]) + attempt // 6
        if layout == "zellen":
            tiles = make_cells(rng, R + 2)
        elif layout == "stern":
            tiles = make_star(rng, int(R * 1.18) + 1)
        else:
            tiles = make_blob(rng, R, rng.randint(*s["lobes"]))
        ship = Ship(tiles)
        reserve_ring(ship, s["walls"])
        plants = POWER.get((kind, planet), [])
        if s["power_extra"]:
            plants = plants or [("dampf", 0)]
            plants = [(plants[0][0], plants[0][1] + s["power_extra"])] + plants[1:]
        want_depots = rng.randint(*s["depots"])
        early = kind in ("colony", "op-leicht", "op-mittel") and want_depots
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
        mother = kind in MOTHER_GUNS
        if mother:
            want.update(mother_loadout(kind, rng))
        else:
            want = sg.archetype_loadout(want, s["tier"], rng, theme, "festung")
        if mother:
            # Fernkampf am inneren Wall (User 2026-12-11): schießt über Todeszone und Außenring hinaus
            for name, n in MOTHER_INNER_LONG[kind]:
                place_ring_turrets(ship, rng, name, n, depth)
        for name in sg.TURRETS:
            if want.get(name):
                place_ring_turrets(ship, rng, name, want[name], depth + (MOTHER_RING_EXTRA if mother else 0))
        if min(weapon_sectors(ship)) == 0:
            continue  # eine Himmelsrichtung ohne Geschuetz: neuer Grundriss
        if mother:
            place_shield_ring(ship, rng, kind, depth)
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
        # Zusaetzliche Kasernen (Brut) und Radaranlagen (Horchposten), paarweise
        if s["barracks"] and sg.place_interior(ship, rng, "nh-barracks", s["barracks"], (0, R0 * 0.3),
                                               min_d=depth) < 1:
            continue
        if s["radars"]:
            sg.place_interior(ship, rng, "radar", s["radars"], (0, -R0 * 0.3), min_d=depth)
        # Pflicht-Gebäude (Startrampe: Raketensilos) – ohne sie gibt es das Missionsziel nicht
        must_ok = True
        for name, n in s["must"]:
            if sg.place_interior(ship, rng, name, n, (0, R0 * 0.15), min_d=max(2, depth - 1)) < n:
                must_ok = False
        if not must_ok:
            continue
        # Planeten-Gebäude (Heiztürme auf Aquilo, Blitzableiter auf Fulgora …): je Paar, wenn Platz ist
        for name, n in PLANET_BUILDINGS.get(planet, []):
            sg.place_interior(ship, rng, name, n, (rng.uniform(-R0 * 0.4, 0), rng.uniform(-R0 * 0.4, R0 * 0.4)),
                              min_d=depth)
        sg.place_deco(ship, rng, s["deco"], s["deco_names"])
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
        if kind == "mission" and char and not kill_ok(ship, char.get("key")):
            continue  # Missions-Ziel ohne Gebäude: neuer Grundriss
        if kind in OUTER_RING:
            add_outer_ring(ship, rng, kind)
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


def pick_theme(kind, ch, master):
    """Waffenfamilie: Muetter gemischt, sonst die des Charakters (wenn die Stufe reicht) oder zufaellig."""
    if kind in ("gleba", "prime"):
        return "gemischt"
    tier = SPEC[kind]["tier"]
    want = ch.get("arche")
    if want and tier >= want[1]:
        return want[0]
    return sg.choose_arche("festung", tier, master)


def make_one(kind, planet, layout, theme, ch, master, report, label):
    seed = master.randrange(1 << 30)
    ship, attempts = generate_base(kind, planet, seed, layout, theme, ch)
    for _ in range(30):
        if ship:
            break
        seed = master.randrange(1 << 30)
        ship, attempts = generate_base(kind, planet, seed, layout, theme, ch)
    if not ship:
        report.append(f"FEHLER Basis {label} seed={seed}")
    return ship, attempts, seed


def base_entry(key, kind, role, planet, ship, seed, layout, theme, ch, de, en):
    u0, v0, u1, v1 = sg.bounds(ship.tiles)
    return {"_title_en": en, "_theme": theme, "_layout": layout, "title": de, "class": "base", "role": role,
            "planet": planet, "tier": SPEC[kind]["tier"], "character": ch.get("key"), "vehicles": ch["vehicles"],
            "seed": seed, "tile_rows": sg.tile_rows(ship), "entities": sg.lua_entities(ship),
            "_stats": sg.ship_stats(ship), "_size": [u1 - u0 + 1, v1 - v0 + 1],
            "_blueprint": sg.blueprint_string(key, ship)}


def mother_candidates(kind, n, base_seed=0):
    """n Vorschläge (Grundriss, Charakter, Seed) aus eigenem Zufall je Mutter."""
    rng = random.Random(f"mother-{kind}-{base_seed}")
    out = []
    for i in range(n):
        out.append({"layout": LAYOUTS[i % len(LAYOUTS)], "char": list(CHARS)[rng.randrange(len(CHARS))],
                    "seed": rng.randrange(1 << 30)})
    return out


# Deko der Mütter statt der des Charakters (User 2026-12-11: „warum überall Elektroöfen?“ → Gleba-Biotechnik)
MOTHER_DECO = {"gleba": dict(de="Biowerk", en="Bioworks",
                             deco=["biochamber", "biochamber", "agricultural-tower", "chemical-plant", "lab"])}


def mother_design(kind, pick):
    """Entwurf einer Mutter aus einem Vorschlag; (Schlüssel, Eintrag oder None, Bericht-Zeile)."""
    planet = MOTHER_PLANET[kind]
    ch = dict(CHARS[pick["char"]], key=pick["char"])
    ch.update(MOTHER_DECO.get(kind, {}))
    ship, attempts = generate_base(kind, planet, pick["seed"], pick["layout"], "gemischt", ch)
    if kind == "prime":
        key, de, en = "base-prime-01", "Haupt-Hive", "Prime Hive"
    else:
        key, de, en = "base-gleba-mother-01", "Gleba-Hive", "Gleba Hive"
    if not ship:
        return key, None, f"FEHLER Mutter {kind} seed={pick['seed']}"
    de = f"{de}: {ch['de']} ({LAYOUTS_DE[pick['layout']]}, {sg.ARCHE_DE['gemischt']})"
    en = f"{en}: {ch['en']} ({LAYOUTS_EN[pick['layout']]}, {sg.ARCHE_EN['gemischt']})"
    e = base_entry(key, kind, "mother", planet, ship, pick["seed"], pick["layout"], "gemischt", ch, de, en)
    u0, v0, u1, v1 = sg.bounds(ship.tiles)
    return key, e, (f"ok {key:36s} {u1 - u0 + 1:3d}x{v1 - v0 + 1:<3d} Kacheln={len(ship.tiles):5d} "
                    f"Gebaeude={len(ship.ents):4d} Versuche={attempts + 1} {pick['char']}")


def build(master, ship_keys=()):
    designs, report = {}, []
    idx = 0
    char_keys = list(CHARS)
    for kind, role, planet, count in PLAN:
        for n in range(1, count + 1):
            layout = LAYOUTS[(idx + n) % len(LAYOUTS)]
            ck = char_keys[(n - 1 + idx // 3) % len(char_keys)]
            ch = dict(CHARS[ck], key=ck)
            theme = pick_theme(kind, ch, master)
            idx += 1
            ship, attempts, seed = make_one(kind, planet, layout, theme, ch, master, report, f"{kind} {planet} {n}")
            if not ship:
                continue
            if kind == "prime":
                key, de, en = f"base-prime-{n:02d}", f"Haupt-Hive {n}", f"Prime Hive {n}"
            elif kind == "gleba":
                key, de, en = f"base-gleba-mother-{n:02d}", f"Gleba-Hive {n}", f"Gleba Hive {n}"
            else:
                key = f"base-{planet}-colony-{n:02d}"
                de, en = f"Hive-Kolonie {PLANET_DE[planet]} {n}", f"Hive Colony {PLANET_EN[planet]} {n}"
            de = f"{de}: {ch['de']} ({LAYOUTS_DE[layout]}, {sg.ARCHE_DE[theme]})"
            en = f"{en}: {ch['en']} ({LAYOUTS_EN[layout]}, {sg.ARCHE_EN[theme]})"
            designs[key] = base_entry(key, kind, role, planet, ship, seed, layout, theme, ch, de, en)
            u0, v0, u1, v1 = sg.bounds(ship.tiles)
            report.append(f"ok {key:36s} {u1 - u0 + 1:3d}x{v1 - v0 + 1:<3d} Kacheln={len(ship.tiles):5d} "
                          f"Gebaeude={len(ship.ents):4d} Versuche={attempts + 1} {ck}")
    # Mütter: je ein fester Entwurf mit eigenem Zufall (MOTHER_FIXED, gewählt per mothergen.py)
    for kind in MOTHER_PLANET:
        key, e, line = mother_design(kind, MOTHER_FIXED[kind] or mother_candidates(kind, 1)[0])
        if e:
            designs[key] = e
        report.append(line)
    # Missionen: 10 Arten x 5 Gelaende, je mit eigener Wachstation und Beute
    for i, m in enumerate(mission_plan()):
        t = MISSION_TYPES[m["type"]]
        ch = dict(t, key=m["type"])
        layout = LAYOUTS[i % len(LAYOUTS)]
        theme = pick_theme("mission", ch, master)
        ship, attempts, seed = make_one("mission", m["planet"], layout, theme, ch, master, report,
                                        f"Mission {m['type']} {m['planet']}")
        if not ship:
            continue
        key = f"base-mission-{m['type']}-{m['planet']}"
        de = f"{t['de']} {m['code']} ({PLANET_DE[m['planet']]}, {LAYOUTS_DE[layout]}, {sg.ARCHE_DE[theme]})"
        en = f"{t['en']} {m['code']} ({PLANET_EN[m['planet']]}, {LAYOUTS_EN[layout]}, {sg.ARCHE_EN[theme]})"
        e = base_entry(key, "mission", "mission", m["planet"], ship, seed, layout, theme, ch, de, en)
        e["mission"] = m["type"]
        station = f"mission-{m['type']}-{m['planet']}"
        if station in ship_keys:
            e["station"] = station
        fde, fen = PLANET_FLAVOR[m["planet"]]
        e["_mission"] = {"de": (f"{t['de']} {m['code']}", f"{t['text'][0]} {fde}"),
                         "en": (f"{t['en']} {m['code']}", f"{t['text'][1]} {fen}")}
        designs[key] = e
        u0, v0, u1, v1 = sg.bounds(ship.tiles)
        report.append(f"ok {key:36s} {u1 - u0 + 1:3d}x{v1 - v0 + 1:<3d} Kacheln={len(ship.tiles):5d} "
                      f"Gebaeude={len(ship.ents):4d} Versuche={attempts + 1}")
    # Weitere Missions-Varianten und Außenposten: eigener Zufall, die bisherigen Entwuerfe bleiben gleich
    extra = random.Random(7_202_612)
    for i, m in enumerate(mission_plan_extra()):
        t = MISSION_TYPES[m["type"]]
        side = CHARS[m["char"]]
        ch = dict(mix_char(t, side), key=m["type"])
        layout = LAYOUTS[(i + m["variant"]) % len(LAYOUTS)]
        theme = pick_theme("mission", ch, extra)
        ship, attempts, seed = make_one("mission", m["planet"], layout, theme, ch, extra, report,
                                        f"Mission {m['type']} {m['planet']} {m['variant']}")
        if not ship:
            continue
        key = f"base-mission-{m['type']}-{m['planet']}-{m['variant']}"
        de = (f"{t['de']} {m['code']} ({PLANET_DE[m['planet']]}, {side['de']}, {LAYOUTS_DE[layout]}, "
              f"{sg.ARCHE_DE[theme]})")
        en = (f"{t['en']} {m['code']} ({PLANET_EN[m['planet']]}, {side['en']}, {LAYOUTS_EN[layout]}, "
              f"{sg.ARCHE_EN[theme]})")
        e = base_entry(key, "mission", "mission", m["planet"], ship, seed, layout, theme, ch, de, en)
        e["mission"] = m["type"]
        e["character"] = m["char"]
        station = f"mission-{m['type']}-{m['planet']}-{m['variant']}"
        if station in ship_keys:
            e["station"] = station
        fde, fen = PLANET_FLAVOR[m["planet"]]
        e["_mission"] = {"de": (f"{t['de']} {m['code']}", f"{t['text'][0]} {fde}"),
                         "en": (f"{t['en']} {m['code']}", f"{t['text'][1]} {fen}")}
        designs[key] = e
        u0, v0, u1, v1 = sg.bounds(ship.tiles)
        report.append(f"ok {key:36s} {u1 - u0 + 1:3d}x{v1 - v0 + 1:<3d} Kacheln={len(ship.tiles):5d} "
                      f"Gebaeude={len(ship.ents):4d} Versuche={attempts + 1} {m['char']}")
    char_keys = list(CHARS)
    idx = 0
    for planet in PLANETS:
        for diff, count in OUTPOST_PLAN.items():
            kind = "op-" + diff
            for n in range(1, count + 1):
                ck = char_keys[(idx * 3 + n) % len(char_keys)]
                ch = dict(CHARS[ck], key=ck)
                layout = LAYOUTS[(idx + n) % len(LAYOUTS)]
                theme = pick_theme(kind, ch, extra)
                idx += 1
                ship, attempts, seed = make_one(kind, planet, layout, theme, ch, extra, report,
                                                f"Außenposten {diff} {planet} {n}")
                if not ship:
                    continue
                key = f"base-outpost-{diff}-{planet}-{n}"
                de = (f"Außenposten {OUTPOST_DE[diff]} {PLANET_DE[planet]} {n}: {ch['de']} ({LAYOUTS_DE[layout]}, "
                      f"{sg.ARCHE_DE[theme]})")
                en = (f"Outpost {OUTPOST_EN[diff]} {PLANET_EN[planet]} {n}: {ch['en']} ({LAYOUTS_EN[layout]}, "
                      f"{sg.ARCHE_EN[theme]})")
                e = base_entry(key, kind, "outpost", planet, ship, seed, layout, theme, ch, de, en)
                e["outpost"] = diff
                designs[key] = e
                u0, v0, u1, v1 = sg.bounds(ship.tiles)
                report.append(f"ok {key:36s} {u1 - u0 + 1:3d}x{v1 - v0 + 1:<3d} Kacheln={len(ship.tiles):5d} "
                              f"Gebaeude={len(ship.ents):4d} Versuche={attempts + 1} {ck}")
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
