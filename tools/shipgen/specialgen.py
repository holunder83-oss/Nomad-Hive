"""Sonder-Schiffe fuer Nomad Hive (User, 2026-12-05: „der Generator soll jetzt alle moeglichen Sachen generieren“).

Bisher nahm die Mod dafuer umgefaerbte Hive-Schiffe; jetzt eigene Entwuerfe aus demselben Rumpf-/Aufbau-Code wie
die Hive-Schiffe (shipgen.generate), aber mit eigenen Rollen und Decks:
  civil     Zivilschiffe (scripts/civil.lua): frachter, linie, forscher, berger – wenig Waffen, viel Laderaum/Decks
  trader    Haendler-Kreuzer (scripts/trader.lua): gross, Handelsdeck, gut verteidigt
  bounty-*  Kopfgeldjaeger (Fregatte/Zerstoerer/Kreuzer-Groesse): Jaeger-Bewaffnung, Scharfschuetzen/Raketen
  colony-*  Kolonieschiffe der Hive (Groesse 2–4, wachsen mit gegruendeten Kolonien): Koloniedeck, Kasernen
  landing-* Landungsschiffe der Invasionen (Groesse 2–4): Landedeck mit Hangars und Kasernen
Klassen sind eigene Namen (nicht scout … cruiser), damit config.resolve("class:frigate") sie nie als Angreifer nimmt.
Die Mod waehlt sie ueber "class:<klasse>" bzw. die Rolle (config.pick_design).
"""

import copy
import random

import shipgen as sg
from shipgen import NORTH, EAST, WEST, SOUTH

# --- Klassen (Groesse wie die Hive-Klassen, eigene Namen) ---
BASE = sg.CLASSES
SPECIAL_CLASSES = {
    "civil":           dict(BASE["corvette"], tier=2, title="Zivilschiff", count=0, power=("dampf", 1, 1)),
    "trader":          dict(BASE["cruiser"], tier=5, title="Handelskreuzer", count=0),
    "bounty-frigate":  dict(BASE["frigate"], title="Kopfgeldjäger", count=0),
    "bounty-destroyer": dict(BASE["destroyer"], title="Kopfgeldjäger", count=0),
    "bounty-cruiser":  dict(BASE["cruiser"], title="Kopfgeldjäger", count=0),
    "colony-2":        dict(BASE["corvette"], title="Kolonieschiff", count=0),
    "colony-3":        dict(BASE["frigate"], title="Kolonieschiff", count=0),
    "colony-4":        dict(BASE["destroyer"], title="Kolonieschiff", count=0),
    "landing-2":       dict(BASE["corvette"], title="Landungsschiff", count=0),
    "landing-3":       dict(BASE["frigate"], title="Landungsschiff", count=0),
    "landing-4":       dict(BASE["destroyer"], title="Landungsschiff", count=0),
    # Der Wanderer (User 2026-12-07: „der Generator soll ein riiiesiges Schiff bauen, Angriff auf eigene Gefahr“):
    # fremdes Gigaschiff, weit größer als der Dreadnought, bringt seltene Elite-Missionen
    "wanderer":        dict(L=(44, 50), HW=(23, 26), tier=7, fire=1.0, minutes=15, pole="substation", count=0,
                            title="Wanderer", power=("fusion", 6, 3)),
}
ENG_OF = {"civil": 1, "trader": 2, "bounty-frigate": 1, "bounty-destroyer": 2, "bounty-cruiser": 2,
          "colony-2": 1, "colony-3": 1, "colony-4": 2, "landing-2": 1, "landing-3": 1, "landing-4": 2,
          "wanderer": 4}
CLASS_EN = {"civil": "Civilian ship", "trader": "Trade cruiser", "bounty-frigate": "Bounty hunter",
            "bounty-destroyer": "Bounty hunter", "bounty-cruiser": "Bounty hunter", "colony-2": "Colony ship",
            "colony-3": "Colony ship", "colony-4": "Colony ship", "landing-2": "Landing ship",
            "landing-3": "Landing ship", "landing-4": "Landing ship", "wanderer": "Wanderer"}

# --- Rollen ---
ROLES = {"frachter": "Frachter", "linie": "Linienschiff", "forscher": "Forschungsschiff", "berger": "Bergungsschiff",
         "haendler": "Händler", "kopfgeld": "Kopfgeldjäger", "kolonie": "Kolonieschiff", "landung": "Landungsschiff",
         "wanderer": "Wanderer"}
ROLES_EN = {"frachter": "Freighter", "linie": "Liner", "forscher": "Research vessel", "berger": "Salvager",
            "haendler": "Trader", "kopfgeld": "Bounty hunter", "kolonie": "Colony ship", "landung": "Landing ship",
            "wanderer": "Wanderer"}
ARMOR = {"frachter": 0, "linie": 0, "forscher": 0, "berger": 1, "haendler": 2, "kopfgeld": 1, "kolonie": 1,
         "landung": 2, "wanderer": 3}
ARCHE = {"frachter": "sturm", "linie": "sturm", "forscher": "sturm", "berger": "sturm", "haendler": "laser",
         "kopfgeld": ("scharf", "raketen", "kanonen"), "kolonie": "gemischt", "landung": "sturm",
         "wanderer": ("gemischt", "laser", "artillerie")}  # artillerie = Mörser, schwere Kanone, Railgun

# --- Decks (wie shipgen.CLUSTERS: Teile, Lage, ab Stufe, braucht Kraftwerk) ---
CLUSTERS = {
    "frachtraum":   ([("steel-chest", i, j, NORTH) for i in range(4) for j in range(2)] +
                     [("bulk-inserter", 1, 2, SOUTH), ("iron-chest", 1, 3, NORTH),
                      ("bulk-inserter", 2, 2, SOUTH), ("iron-chest", 2, 3, NORTH)], "mitte", 1, False),
    "tanklager":    ([("storage-tank", 0, 0, NORTH), ("storage-tank", 3, 0, NORTH), ("pipe", 6, 1, NORTH),
                      ("storage-tank", 7, 0, NORTH)], "heck", 1, False),
    "passagierdeck": ([("small-lamp", i, 0, NORTH) for i in range(0, 7, 2)] +
                      [("display-panel", i, 1, NORTH) for i in range(0, 7, 2)] +
                      [("assembling-machine-1", 0, 2, NORTH), ("assembling-machine-1", 4, 2, NORTH)], "mitte", 1, True),
    "messdeck":     ([("radar", 0, 0, NORTH), ("lab", 3, 0, NORTH), ("lab", 6, 0, NORTH),
                      ("small-lamp", 9, 1, NORTH)], "bug", 2, True),
    "bergungsdeck": ([("recycler", 0, 0, NORTH), ("fast-inserter", 2, 1, WEST), ("steel-chest", 3, 1, NORTH),
                      ("crusher", 4, 0, NORTH), ("steel-chest", 6, 1, NORTH)], "heck", 2, True),
    "handelsdeck":  ([("requester-chest", i, 0, NORTH) for i in range(4)] +
                     [("buffer-chest", i, 1, NORTH) for i in range(4)] +
                     [("display-panel", 0, 2, NORTH), ("small-lamp", 1, 2, NORTH), ("display-panel", 2, 2, NORTH),
                      ("small-lamp", 3, 2, NORTH)], "mitte", 1, False),
    "koloniedeck":  ([("nh-barracks", 0, 0, NORTH), ("steel-chest", 4, 0, NORTH), ("steel-chest", 4, 1, NORTH),
                      ("biochamber", 5, 0, NORTH)], "mitte", 2, True),
    "landedeck":    ([("nh-hangar", 0, 0, NORTH), ("nh-barracks", 4, 0, NORTH)], "mitte", 2, False),
}
ROLE_CLUSTERS = {
    "frachter": ["frachtraum", "tanklager", "frachtraum"], "linie": ["passagierdeck", "nachschub"],
    "forscher": ["messdeck", "forschung"], "berger": ["bergungsdeck", "recycling"],
    "haendler": ["handelsdeck", "frachtraum", "nachschub"], "kopfgeld": ["munitionslager", "bruecke"],
    "kolonie": ["koloniedeck", "werkstatt"], "landung": ["landedeck", "landedeck"],
    "wanderer": ["messdeck", "handelsdeck", "frachtraum", "passagierdeck", "landedeck", "forschung", "bruecke",
                 "nachschub", "messdeck"],
}

_base_loadout = sg.loadout


def loadout(cls, role, rng):
    """Bewaffnung der Sonder-Rollen; Hive-Rollen wie gehabt."""
    if role not in ROLES:
        return _base_loadout(cls, role, rng)
    t = sg.CLASSES[cls]["tier"]
    r = rng.randint
    w = {"gun-turret": 2, "rocket-turret": 0, "laser-turret": 0, "nh-breaker-mortar": 0, "tesla-turret": 0,
         "railgun-turret": 0, "nh-hangar": 0}
    if role in ("frachter", "linie", "forscher"):
        w["gun-turret"] = 2 + r(0, 1)
    elif role == "berger":
        w["gun-turret"] = 2 + r(0, 2)
    elif role == "haendler":
        w["gun-turret"] = 6 + r(0, 3)
        w["rocket-turret"] = 2 + r(0, 2)
        w["laser-turret"] = 4 + r(0, 4)
    elif role == "kopfgeld":
        w["gun-turret"] = 3 + 2 * t + r(0, 2)
        w["rocket-turret"] = r(1, t)
        w["laser-turret"] = r(0, 2) if t >= 3 else 0
        w["railgun-turret"] = 1 if t >= 5 else 0
    elif role == "kolonie":
        w["gun-turret"] = 2 + t + r(0, 2)
        w["rocket-turret"] = r(0, t - 1)
        w["nh-hangar"] = 1
    elif role == "landung":
        w["gun-turret"] = 2 + t
        w["nh-hangar"] = 1 + t // 2
    elif role == "wanderer":  # riesig und schwer bewaffnet (Fläche × ARMAMENT im Generator)
        w.update({"gun-turret": 24 + r(0, 6), "rocket-turret": 12 + r(0, 4), "laser-turret": 16 + r(0, 6),
                  "tesla-turret": 6 + r(0, 3), "railgun-turret": 4 + r(0, 2), "nh-hangar": 3})
    return w


def register():
    """Klassen, Rollen und Decks in shipgen eintragen (vor generate)."""
    sg.CLASSES.update(SPECIAL_CLASSES)
    sg.ENGINES.update(ENG_OF)
    sg.ROLES.update(ROLES)
    sg.ROLES_EN.update(ROLES_EN)
    sg.ARMOR.update(ARMOR)
    sg.CLUSTERS.update(CLUSTERS)
    sg.ROLE_ONLY.update(CLUSTERS)
    sg.ROLE_CLUSTERS.update(ROLE_CLUSTERS)
    sg.CLUSTER_DE.update({"frachtraum": "Frachtraum", "tanklager": "Tanklager", "passagierdeck": "Passagierdeck",
                          "messdeck": "Messdeck", "bergungsdeck": "Bergungsdeck", "handelsdeck": "Handelsdeck",
                          "koloniedeck": "Koloniedeck", "landedeck": "Landedeck"})
    sg.loadout = loadout


# Groesse als Hive-Klasse (Mod: Zaehigkeit, Hive-Kerne, Verbaende – def.size_class)
SIZE_CLASS = {"civil": "corvette", "trader": "cruiser", "bounty-frigate": "frigate", "bounty-destroyer": "destroyer",
              "bounty-cruiser": "cruiser", "colony-2": "corvette", "colony-3": "frigate", "colony-4": "destroyer",
              "landing-2": "corvette", "landing-3": "frigate", "landing-4": "destroyer", "wanderer": "dreadnought"}

# Was gebaut wird: (Klasse, Rolle, Anzahl, Feld fuer die Mod)
PLAN = [
    ("civil", "frachter", 5, {"civil": "freighter"}),
    ("civil", "linie", 4, {"civil": "liner"}),
    ("civil", "forscher", 4, {"civil": "explorer"}),
    ("civil", "berger", 4, {"civil": "salvager"}),
    ("trader", "haendler", 4, {"trader": True}),
    ("bounty-frigate", "kopfgeld", 4, {"bounty": True}),
    ("bounty-destroyer", "kopfgeld", 4, {"bounty": True}),
    ("bounty-cruiser", "kopfgeld", 3, {"bounty": True}),
    ("colony-2", "kolonie", 3, {"colony_ship": True}),
    ("colony-3", "kolonie", 3, {"colony_ship": True}),
    ("colony-4", "kolonie", 3, {"colony_ship": True}),
    ("landing-2", "landung", 3, {"landing_ship": True}),
    ("landing-3", "landung", 3, {"landing_ship": True}),
    ("landing-4", "landung", 3, {"landing_ship": True}),
    ("wanderer", "wanderer", 1, {"wanderer": True}),
]
SHAPES_FOR = {
    "frachter": ["katamaran", "hammer", "turm", "rochen"], "linie": ["nadel", "pfeil", "rochen"],
    "forscher": ["nadel", "gabel", "kreuz"], "berger": ["hammer", "gabel", "sichel"],
    "haendler": ["katamaran", "rochen", "turm", "hammer"], "kopfgeld": ["pfeil", "keil", "sichel", "nadel"],
    "kolonie": ["rochen", "katamaran", "turm"], "landung": ["keil", "hammer", "kreuz"],
    "wanderer": ["rochen", "kreuz", "katamaran"],
}
# Eigener Zufall für den Wanderer (die übrigen Sonder-Entwürfe bleiben gleich)
PLAN_OWN_RNG = {"wanderer"}

# Der Wanderer ist immer dasselbe Schiff (User 2026-12-08: „sollte immer das gleiche Schiff sein“, gewählt Nr. 10 der
# Wanderer-Auswahl: Rochen, gemischt) und danach „überladen“ (User: „fülle den Rochen mehr, ein extremes Schiff“):
# zweiter Geschützring nach innen, mehr Schilde/Akkus/Hangars, weitere Decks.
WANDERER_FIXED = dict(shape="rochen", arche="gemischt", seed=896610772)
OVERDRIVE = {
    "turrets": [("railgun-turret", 8, 10), ("tesla-turret", 10, 9), ("rocket-turret", 20, 9), ("laser-turret", 24, 9),
                ("gun-turret", 24, 9)],          # (Geschütz, Anzahl, höchstens so weit vom Rand)
    "shields": 10, "batteries": 6, "capacitors": 3, "hangars": 3,
    "decks": ["munitionslager", "waffenschmiede", "energiebank", "drohnendeck", "railgunwerk", "brutkammer",
              "werkstatt", "werft"],
}


def overdrive(ship, rng):
    """Füllt den Wanderer nach dem normalen Bau weiter auf; scheitert etwas an der Prüfung, bleibt das Original."""
    O = OVERDRIVE
    keep = copy.deepcopy(ship)
    for name, n, md in O["turrets"]:
        sg.place_turrets(ship, rng, name, n, "wanderer", front_bias=0.3, max_md=md)
    sg.place_interior(ship, rng, "nh-shield-generator", O["shields"] // 2, (0, 0), min_d=2)
    sg.place_interior(ship, rng, "nh-shield-battery", O["batteries"], (0, 4), min_d=2)
    sg.place_interior(ship, rng, "nh-shield-capacitor", O["capacitors"], (0, 8), min_d=2)
    sg.place_interior(ship, rng, "nh-hangar", O["hangars"], (0, 8), min_d=2)
    if not sg.ensure_shield_supply(ship, rng):
        return keep, "Schild-Akkus"
    groups = list(getattr(ship, "character", []))
    for key in O["decks"]:
        if key in sg.CLUSTERS and sg.place_cluster(ship, rng, key):
            groups.append(key)
    ship.character = groups
    if not sg.place_poles(ship, rng, "substation"):
        return keep, "Strom"
    errs = sg.validate(ship)
    if errs:
        return keep, errs[0]
    return ship, None


def build(seed):
    register()
    rng = random.Random(seed * 7919 + 17)
    designs, report = {}, []
    for cls, role, count, extra in PLAN:
        if cls in PLAN_OWN_RNG:
            rng = random.Random(seed * 104729 + 31)
        c = sg.CLASSES[cls]
        shapes = SHAPES_FOR[role]
        n, tries = 0, 0
        while n < count and tries < count * 12:
            tries += 1
            shape = shapes[(n + tries) % len(shapes)]
            if cls in ("civil", "colony-2", "landing-2") and shape == "katamaran":
                shape = "hammer"
            arche = ARCHE[role]
            if isinstance(arche, tuple):
                arche = rng.choice(arche)
            if arche in ("laser", "kanonen", "raketen") and c["tier"] < 3:
                arche = "sturm"
            s = rng.randrange(1 << 30)
            if cls == "wanderer":
                shape, arche, s = WANDERER_FIXED["shape"], WANDERER_FIXED["arche"], WANDERER_FIXED["seed"]
            ship, attempts = sg.generate(cls, shape, role, s, arche)
            if not ship:
                report.append(f"FEHLER {cls} {shape} {role} seed={s}")
                continue
            if cls == "wanderer":
                before = len(ship.ents)
                ship, why = overdrive(ship, random.Random(s + 1))
                report.append(f"Wanderer ueberladen: {before} -> {len(ship.ents)} Gebaeude" + (f" (FEHLER {why})" if why else ""))
            n += 1
            key = f"{cls}-{role}-{shape}-{n:02d}"
            title = f"{ROLES[role]} {sg.SHAPES[shape]} {n}"
            title_en = f"{ROLES_EN[role]} {sg.SHAPES_EN[shape]} {n}"
            entry = {"_title_en": title_en, "_theme": arche, "title": title, "class": cls, "tier": c["tier"],
                     "size_class": SIZE_CLASS[cls], "role": role, "shape": shape, "seed": s}
            entry.update(sg.combat_fields(cls, role, ship))
            if role in ("frachter", "linie", "forscher", "berger", "haendler"):
                entry["boarding"] = None  # Zivile und Haendler entern nicht
            entry.update(extra)
            entry["tile_rows"] = sg.tile_rows(ship)
            entry["entities"] = sg.lua_entities(ship)
            entry["recipes"] = sg.lua_recipes(ship)
            entry["_groups"] = getattr(ship, "character", [])
            u0, v0, u1, v1 = sg.bounds(ship.tiles)
            entry["_stats"] = sg.ship_stats(ship)
            entry["_size"] = [u1 - u0 + 1, v1 - v0 + 1]
            entry["_blueprint"] = sg.blueprint_string(key, ship)
            designs[key] = {k: v for k, v in entry.items() if v is not None}
            report.append(f"ok {key:40s} {u1 - u0 + 1:3d}x{v1 - v0 + 1:<3d} Gebaeude={len(ship.ents):4d} "
                          f"Decks={','.join(entry['_groups'])}")
    return designs, report
