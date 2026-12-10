"""Fraktions-Schiffe fuer Nomad Hive (Enemy Race Manager: Zerg, Protoss, Rote Armee).

User, 2026-12-05: „Schiffe von Fraktionen, Basen von Fraktionen und Missionen fuer Fraktionen“ – Schiffe aus echten
Fraktions-Gebaeuden (Entscheidung des Users), eingesetzt in der Orbit-Phase der Fraktions-Missionen und spaeter in
eigenen Angriffen.

Aufbau wie bei den Hive-Schiffen (Rumpf + Spiegelung aus shipgen.py), aber:
  Zerg      organische Rumpfformen, keine Triebwerke/Mauern; Sunken Colony (Hauptwaffe), Spore Colony (Abwehr),
            Herz = Brutstaette bzw. Spawning Pool/Hydraden …, Nyduskanaele als Fuellung.
  Protoss   elegante Formen, keine Triebwerke/Mauern; Photonenkanone, Abfangkanone, Saeurekanone, Schildbatterie,
            Pylone ueber das Schiff verteilt, Herz = Gateway/Stargate/Nexus.
  Rote Armee kantige Formen, Triebwerke hinten, Mauern am Bug; MG, Raketen, Laser, Tesla, Artillerie,
            Fabriken (Montage, Ofen, Labor) als Herz.

Alle Fraktions-Gebaeude in Stufe 1 (hoehere ERM-Stufen haben vielfaches Leben: Sunken Colony 3 = 2400 statt 400).
Im Kampf landen Einheiten der Rasse je lebendem Nest auf dem gegnerischen Schiff (combat.brood).
Die Mod kennt die Geschuetze im Schiffskampf (scripts/faction-ships.lua).
"""

import math
import random

import shipgen as sg
from shipgen import NORTH, Ship, bounds, center, make_hull, place_thrusters, reserve_walls, place_walls

# Kollisionsboxen (x1, y1, x2, y2) aus dem Spiel (Factorio 2.1, ERM 2.1, Prototypen-Dump 2026-12-05).
BOXES = {
    "zerg": {
        "sunken_colony": (-2, -2, 2, 2), "spore_colony": (-2, -2, 2, 2),
        "hatchery": (-3, -3.5, 3.2, 3), "lair": (-3, -3.5, 3.2, 3), "hive": (-3.5, -4.25, 3.25, 3),
        "spawning_pool": (-3, -3.5, 3.2, 3), "hydraden": (-3, -3.5, 3.2, 3), "chamber": (-3, -3.5, 3.25, 2.75),
        "spire": (-3, -3.75, 3.25, 2.75), "greater_spire": (-3, -3, 3, 3.5), "queen_nest": (-3, -3.25, 3.25, 2.75),
        "defiler_mound": (-3.25, -3.5, 3.25, 2.75), "ultralisk_cavern": (-4, -4, 3.5, 3),
        "nyduspit": (-2.25, -2.25, 2.25, 2.25), "infested_cmd": (-3, -3.5, 3.2, 3),
    },
    "toss": {
        "cannon": (-1.5, -1.5, 1.5, 1.5), "acid-cannon": (-1.5, -1.5, 1.5, 1.5),
        "interceptor-cannon": (-1.5, -1.5, 1.5, 1.5), "shield_battery": (-2.5, -1.5, 2.5, 1.5),
        "pylon": (-2, -2, 2, 2), "nexus": (-4, -4, 4, 4), "gateway": (-3.5, -3.5, 4, 3.5),
        "forge": (-3, -3.5, 3.25, 2.75), "cybernetics_core": (-3, -3.5, 3.25, 2.75),
        "citadel_adun": (-3, -3.5, 3.25, 2.75), "arbiter_tribunal": (-3, -3.5, 3.25, 2.75),
        "templar_archive": (-4, -4, 3.5, 3), "stargate": (-4, -4, 3.5, 3), "fleet_beacon": (-4, -3.5, 4, 3.5),
        "robotics_facility": (-4, -4, 3.5, 3), "robotics_support_bay": (-4, -4, 3.5, 3),
    },
    "redarmy": {
        "gun-turret": (-1, -1, 1, 1), "rocket-turret": (-1, -1, 1, 1), "laser-turret": (-1, -1, 1, 1),
        "tesla-turret": (-2, -2, 2, 2), "artillery-turret": (-1.2, -1.2, 1.2, 1.2),
        "lab": (-2, -1.875, 2, 1.875), "electric-furnace": (-2, -2, 2, 2), "assemble-machine": (-1.875, -1.875, 1.875, 1.875),
    },
}
FORCE = {"zerg": "enemy_erm_zerg", "toss": "enemy_erm_toss", "redarmy": "enemy_erm_redarmy"}
LEVEL = 1


def footprint(box):
    """Felder (Breite, Hoehe), in denen die Kollisionsbox sicher liegt, wenn das Gebaeude in der Mitte steht."""
    x1, y1, x2, y2 = box

    def side(a, b):
        if abs(a + b) < 1e-6:  # symmetrisch: aufrunden (2,4 → 3, Mitte auf ,5)
            return max(1, math.ceil(b - a - 1e-6))
        return 2 * math.ceil(max(-a, b) - 1e-6)  # versetzt: um die Mitte spiegeln
    return side(x1, x2), side(y1, y2)


def pname(race, base):
    return f"{FORCE[race]}--{base}--{LEVEL}"


# Fraktions-Gebaeude in die Groessentabelle des Hive-Generators (Platzierung, Vorschau). Kein Strom noetig.
for _race, _boxes in BOXES.items():
    for _base, _box in _boxes.items():
        _w, _h = footprint(_box)
        sg.ENT[pname(_race, _base)] = (_w, _h, False)

# Klassen: gleiche Stufen wie die Hive-Schiffe, etwas breiter (Fraktions-Gebaeude sind gross).
CLASSES = {
    #            Laenge/Halbbreite in 2er-Bloecken, Stufe, Feuerrate, Verweildauer (min), Entwuerfe je Fraktion
    # (verdoppelt 2026-12-05, User: „ERM-Außenposten und -Schiffe“ – mehr Vielfalt, auch für Verbände)
    "scout":     dict(L=(9, 11), HW=(5, 6), tier=1, fire=0.4, minutes=6, count=6),
    "corvette":  dict(L=(11, 13), HW=(6, 7), tier=2, fire=0.55, minutes=7, count=8),
    "frigate":   dict(L=(13, 16), HW=(7, 9), tier=3, fire=0.7, minutes=8, count=8),
    "destroyer": dict(L=(16, 19), HW=(9, 10), tier=4, fire=0.85, minutes=9, count=8),
    "cruiser":   dict(L=(21, 25), HW=(11, 13), tier=5, fire=1.0, minutes=10, count=6),
    # Late Game (2026-12-07, Kampftest: Fraktionen fehlten über dem Kreuzer, Verbände blieben klein)
    "battleship":  dict(L=(25, 29), HW=(13, 15), tier=6, fire=1.0, minutes=11, count=4),
    "dreadnought": dict(L=(30, 35), HW=(15, 17), tier=7, fire=1.0, minutes=12, count=3),
}

# Je Fraktion: Rumpfformen, Triebwerke/Mauern, Waffen (Name, Anteil, ab Stufe), Herz je Stufe, Nebengebaeude.
FACTIONS = {
    "zerg": dict(
        title="Zerg", title_en="Zerg", ship="Brutschiff", ship_en="Brood Ship",
        shapes=["schwarm", "rochen", "sichel", "kreuz", "gabel"], thrusters=False,
        walls=lambda t: 1 if t >= 3 else 0,  # Mauerstufe (shipgen.reserve_walls): Panzerplatten am Bug ab Fregatte
        guns=[("sunken_colony", 0.65, 1), ("spore_colony", 0.35, 1)],
        heart={1: [], 2: ["spawning_pool"], 3: ["hatchery"], 4: ["lair"], 5: ["hive"], 6: ["hive", "lair"],
               7: ["hive", "hive", "lair"]},
        support=["spawning_pool", "hydraden", "spire", "chamber", "queen_nest", "defiler_mound", "greater_spire",
                 "ultralisk_cavern"],
        filler="nyduspit",
        loot=[],  # gesperrte Gebäude (nh-faction-building) nur aus Zerg-Missionen/-Überfällen
    ),
    "toss": dict(
        title="Protoss", title_en="Protoss", ship="Träger", ship_en="Carrier",
        shapes=["keil", "pfeil", "nadel", "rochen", "sichel"], thrusters=False,
        walls=lambda t: 1 if t >= 2 else 0,
        guns=[("cannon", 0.5, 1), ("interceptor-cannon", 0.25, 2), ("acid-cannon", 0.25, 3)],
        extra=[("shield_battery", 2)],  # (Name, ab Stufe): ein Paar
        heart={1: [], 2: ["gateway"], 3: ["stargate"], 4: ["stargate", "fleet_beacon"], 5: ["nexus", "fleet_beacon"],
               6: ["nexus", "stargate", "fleet_beacon"], 7: ["nexus", "stargate", "stargate", "fleet_beacon"]},
        support=["forge", "cybernetics_core", "citadel_adun", "robotics_facility", "templar_archive",
                 "arbiter_tribunal", "robotics_support_bay"],
        pylons=True,
        loot=[("enemy_erm_toss--crystal", 15)],
    ),
    "redarmy": dict(
        title="Rote Armee", title_en="Red Army", ship="Kanonenboot", ship_en="Gunboat",
        shapes=["hammer", "keil", "turm", "katamaran", "pfeil"], thrusters=True,
        walls=lambda t: 1 if t < 3 else 2,
        guns=[("gun-turret", 0.4, 1), ("rocket-turret", 0.3, 1), ("laser-turret", 0.3, 2), ("tesla-turret", 0.15, 3)],
        extra=[("artillery-turret", 4)],
        heart={1: ["assemble-machine"], 2: ["assemble-machine", "electric-furnace"], 3: ["lab", "assemble-machine"],
               4: ["lab", "electric-furnace", "assemble-machine"], 5: ["lab", "lab", "electric-furnace"],
               6: ["lab", "lab", "electric-furnace", "assemble-machine"],
               7: ["lab", "lab", "lab", "electric-furnace", "assemble-machine"]},
        support=["assemble-machine", "electric-furnace", "lab"],
        loot=[("enemy_erm_redarmy--organ", 15)],
        # Schilde wie die Hive (User 2026-12-10): Generatoren decken das Schiff ab, Akkus nach sg.SUPPLY, Umspannwerke
        # (Strom liefert die Mod über hive-power FALLBACK_POLE, die Rote Armee hat kein eigenes Kraftwerk)
        shields=True,
    ),
}
# Nester/Fabriken (unit-spawner): Quellen der Brut im Kampf (combat.brood)
NESTS = {pname(r, b) for r, boxes in BOXES.items() for b in boxes
         if not any(w in b for w in ("colony", "cannon", "battery", "turret"))}
CLASSES_DE = {"scout": "Späher", "corvette": "Korvette", "frigate": "Fregatte", "destroyer": "Zerstörer",
              "cruiser": "Kreuzer", "battleship": "Schlachtschiff", "dreadnought": "Dreadnought"}


# Geschuetz-Paare je Stufe (2026-12-07, Kampftest gegen dieselbe Referenzflotte: Fregatten und Kreuzer der Fraktionen
# verloren alle, die Hive-Schiffe gleicher Klasse gewannen) → etwa die Hälfte der Hive-Geschütze der Klasse als Paare.
GUN_PAIRS = {1: 3, 2: 5, 3: 7, 4: 8, 5: 11, 6: 14, 7: 17}


def gun_pairs(t, rng):
    """Geschuetz-Paare je Stufe (Hive-Schiffe: Späher ~6, Fregatte ~14, Kreuzer ~22, Dreadnought ~35 Geschütze)."""
    return GUN_PAIRS[t] + rng.randint(0, 1)


def place_guns(ship, rng, name, pairs, guns, front_bias=1.0, max_md=3):
    """Wie shipgen.place_turrets, aber mit eigenem Abstand zu allen Fraktions-Geschuetzen (`guns`)."""
    w, h, _ = sg.ENT[name]
    if pairs <= 0:
        return 0
    length = ship.v1 - ship.v0 + 1
    cands = []
    for u in range(ship.u0, 1):
        for v in range(ship.v0, ship.v1 + 1):
            if u + w > 0 and -u - w != u:
                continue
            if not ship.free(u, v, w, h):
                continue
            md = ship.min_dist(u, v, w, h)
            if md > max_md:
                continue
            t = (v - ship.v0) / max(1, length - 1)
            cands.append((-md * 0.6 - t * front_bias + rng.random() * 0.8, u, v))
    cands.sort(reverse=True)
    placed = 0
    centers = [center(e) for e in ship.ents if e["name"] in guns]
    gap = max(w, h) + 1
    for _, u, v in cands:
        if placed >= pairs:
            break
        cu, cv = u + w / 2, v + h / 2
        if any(abs(cu - a) < gap and abs(cv - b) < gap for a, b in centers):
            continue
        if ship.put(name, u, v):
            placed += 1
            centers += [(cu, cv), (-cu, cv)]
    return placed


def place_near(ship, rng, name, target, min_d=2, centered=False):
    """Ein Gebaeude (mittig) bzw. ein Paar nah an `target`."""
    w, h, _ = sg.ENT[name]
    cands = []
    for u in range(ship.u0, 1 if not centered else ship.u1):
        for v in range(ship.v0, ship.v1 + 1):
            if centered and u != -w // 2 - (w % 2) * 0 and -u - w != u:
                continue
            if not centered and u + w > 0 and -u - w != u:
                continue
            if not ship.free(u, v, w, h) or ship.min_dist(u, v, w, h) < min_d:
                continue
            cu, cv = u + w / 2, v + h / 2
            cands.append(((cu - target[0]) ** 2 + (cv - target[1]) ** 2 + rng.random() * 3, u, v))
    cands.sort()
    for _, u, v in cands:
        if ship.put(name, u, v):
            return True
    return False


def validate(ship, guns, thrusters):
    errs = []
    seen = {}
    for i, e in enumerate(ship.ents):
        for c in ship.foot(e["u"], e["v"], e["w"], e["h"]):
            if c not in ship.tiles:
                errs.append(f"{e['name']} ausserhalb Fundament bei {c}")
            if -4 <= c[0] < 4 and -4 <= c[1] < 4:
                errs.append(f"{e['name']} auf dem Hub")
            if c in seen:
                errs.append(f"{e['name']} ueberlappt {ship.ents[seen[c]]['name']}")
            seen[c] = i
        if thrusters and e["name"] == "thruster":
            if any((e["u"] + k, e["v"] + e["h"]) in ship.tiles for k in range(e["w"])):
                errs.append("Triebwerk nicht frei nach hinten")
    if sum(1 for e in ship.ents if e["name"] in guns) < 4:
        errs.append("zu wenig Geschuetze")
    key = sorted((e["name"], center(e)) for e in ship.ents)
    mkey = sorted((e["name"], (-center(e)[0], center(e)[1])) for e in ship.ents)
    if key != mkey:
        errs.append("nicht spiegelgleich")
    return errs


def generate(race, cls, shape, seed):
    f = FACTIONS[race]
    c = CLASSES[cls]
    t = c["tier"]
    rng = random.Random(seed)
    guns_all = {pname(race, g) for g, _, _ in f["guns"]} | {pname(race, g) for g, _ in f.get("extra", [])}
    for attempt in range(30):
        L = rng.randint(*c["L"])
        HW = rng.randint(*c["HW"])
        if shape == "katamaran" and HW < 6:
            HW = 6
        ship = Ship(make_hull(rng, shape, L, HW))
        if f["thrusters"]:
            if place_thrusters(ship, rng, 1 if t < 4 else (2 if t < 6 else 3)) < 1:
                continue
        walls = f["walls"](t)
        if walls:
            reserve_walls(ship, walls)
        # Herz: grosse Gebaeude hinter dem Hub, das erste moeglichst mittig
        heart_ok = True
        for k, b in enumerate(f["heart"][t]):
            n = pname(race, b)
            target = (0, 8 + 9 * k)
            if not (place_near(ship, rng, n, target, min_d=2, centered=True)
                    or sg.place_interior(ship, rng, n, 1, target, min_d=2)):
                heart_ok = k > 0  # das erste Herz-Gebaeude muss passen
                break
        if not heart_ok:
            continue
        # Schilde (Rote Armee): zuerst, solange der Rumpf frei ist, dann genug Akkus
        if f.get("shields"):
            if not sg.cover_shields(ship, rng) or not sg.ensure_shield_supply(ship, rng):
                continue
        # Geschuetze: Anteile nach Stufe, vorne mehr
        avail = [(g, share) for g, share, min_t in f["guns"] if t >= min_t]
        total = sum(s for _, s in avail)
        want = gun_pairs(t, rng)
        for g, share in avail:
            n = max(1, round(want * share / total))
            place_guns(ship, rng, pname(race, g), n, guns_all, front_bias=1.2)
        for g, min_t in f.get("extra", []):
            if t >= min_t:
                place_guns(ship, rng, pname(race, g), 1, guns_all, front_bias=-0.5, max_md=6)
        # Pylone (Protoss): ueber die Laenge verteilt, innen
        if f.get("pylons"):
            length = ship.v1 - ship.v0
            for frac in ([0.3, 0.75] if t < 3 else [0.2, 0.5, 0.8]):
                sg.place_interior(ship, rng, pname(race, "pylon"), 1, (-6, ship.v0 + frac * length), min_d=2)
        # Nebengebaeude: je Stufe mehr, zufaellige Auswahl
        sup = list(f["support"])
        rng.shuffle(sup)
        for b in sup[:max(0, t - 1)]:
            sg.place_interior(ship, rng, pname(race, b), 1, (rng.uniform(-8, 0), rng.uniform(-4, ship.v1 - 4)),
                              min_d=2)
        if f.get("filler"):
            # Zerg: Nyduskanaele schon ab dem Spaeher (mehr Nester = mehr Brut, combat.brood); mehrere Wunschstellen
            fill = pname(race, f["filler"])
            want_pairs = 1 + t // 3
            for target in ((-6, ship.v1 - 6), (-7, 0), (-6, ship.v0 + 6), (-3, ship.v1 - 3)):
                have = ship.count(fill) // 2
                if have >= want_pairs:
                    break
                sg.place_interior(ship, rng, fill, want_pairs - have, target, min_d=1)
            nests = sum(1 for e in ship.ents if e["name"] in NESTS)
            if nests < 2 + t // 2:
                continue  # zu wenig Brut-Quellen: neuer Grundriss
        if f.get("shields") and not sg.place_poles(ship, rng, "substation"):
            continue
        if walls:
            place_walls(ship)
        errs = validate(ship, guns_all, f["thrusters"])
        if errs:
            continue
        return ship, attempt
    return None, None


def faction_fields(race, cls, ship):
    f = FACTIONS[race]
    c = CLASSES[cls]
    t = c["tier"]
    loot = [{"name": "steel-plate", "count": 30 * t}, {"name": "advanced-circuit", "count": 10 * t}]
    for item, n in f["loot"]:
        loot.append({"name": item, "count": n * t if n > 1 else 1 + t // 2})
    # Bergungsgut (User, 2026-12-05: „nicht den random Gebäude-Loot, aber ein bisschen mehr random Zeug, das man
    # vielleicht gebrauchen kann“): je Stück eine zufällige Ware aus freigeschalteten Rezepten (lootfly.expanders)
    loot.append({"name": "nh-ship-salvage", "count": 2 + t})
    return {"attacker": True, "duration": c["minutes"] * 3600, "fire_rate": c["fire"], "loot": loot}


def build(seed):
    """Alle Fraktions-Schiffe: {name: Entwurf}, Bericht (Zeilen)."""
    master = random.Random(seed * 7919 + 17)
    designs, report = {}, []
    for race, f in FACTIONS.items():
        for cls, c in CLASSES.items():
            n, idx, fails = 0, 0, 0
            while n < c["count"] and fails < 40:
                shape = f["shapes"][(idx * 3 + n) % len(f["shapes"])]
                idx += 1
                s = master.randrange(1 << 30)
                ship, attempts = generate(race, cls, shape, s)
                if not ship:
                    fails += 1
                    report.append(f"FEHLER faction {race} {cls} {shape} seed={s}")
                    continue
                n += 1
                key = f"faction-{race}-{cls}-{n:02d}"
                title = f"{f['title']}-{f['ship']} ({CLASSES_DE[cls]}, {sg.SHAPES[shape]}) {n}"
                title_en = f"{f['title_en']} {f['ship_en']} ({sg.CLASSES_EN[cls]}, {sg.SHAPES_EN[shape]}) {n}"
                entry = {"_title_en": title_en, "_theme": race, "title": title, "class": cls, "tier": c["tier"],
                         "role": "faction", "faction": race, "shape": shape, "seed": s}
                entry.update(faction_fields(race, cls, ship))
                entry["tile_rows"] = sg.tile_rows(ship)
                entry["entities"] = sg.lua_entities(ship)
                entry["_groups"] = []
                u0, v0, u1, v1 = bounds(ship.tiles)
                entry["_stats"] = sg.ship_stats(ship)
                entry["_size"] = [u1 - u0 + 1, v1 - v0 + 1]
                entry["_blueprint"] = sg.blueprint_string(key, ship)
                designs[key] = entry
                report.append(f"ok {key:36s} {u1 - u0 + 1:3d}x{v1 - v0 + 1:<3d} Kacheln={len(ship.tiles):5d} "
                              f"Gebaeude={len(ship.ents):4d} Versuche={attempts + 1}")
    return designs, report


if __name__ == "__main__":
    d, r = build(1)
    print("\n".join(r))
    print(len(d), "Fraktions-Schiffe")
