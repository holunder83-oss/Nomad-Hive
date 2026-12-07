"""Funde auf Hive-Plaetzen (scripts/finds.lua, Bauplan Stufe 4) als echte Anlagen.

User, 2026-12-05: „der Generator soll alle moeglichen Sachen generieren“ – statt ein paar Kisten:
  village   Dorf (Zivil): Markt am Platz in der Mitte, Huetten aus Steinmauern mit Tuer, Feuerstelle (Steinofen),
            Kiste darin, Laternen und Masten am Weg, Solarfeld am Rand, manchmal ein Zaun mit Toren
  crash     Absturzstelle: Wrack (crash-site-spaceship) quer, Truemmer in einer Schleifspur dahinter,
            Rettungskisten (crash-site-chest) verstreut
  camp      Lager/Ruine: Barrikaden (Mauerstuecke), Kistenstapel, Feuerstellen, ein Radar-Mast
  smuggler  Schmuggler-Versteck: ummauerter Hof mit einem Tor, Stahlkisten in Reihen, Laternen, Radar
  brood     Hive-Brutstaette: Kaserne in der Mitte, Hangar, Ring aus Mauerstuecken, Plaetze fuer Geschuetze
Gebaut unter einer Force je Art (finds.lua); Kisten fuellt die Mod mit Beute, den Markt mit Waren, Wachen setzt sie dazu.

Ausgabe: Eintraege in scripts/base-designs.lua (class = "base", role = "find-<art>").
"""

import math
import random

import shipgen as sg
from shipgen import NORTH, EAST
from factionbases import Grid

for _n, _s in {"market": (3, 3, False), "wooden-chest": (1, 1, False), "stone-furnace": (2, 2, False),
               "small-electric-pole": (1, 1, False), "gate": (1, 1, False), "crash-site-spaceship": (16, 8, False),
               "crash-site-chest-1": (1, 1, False), "crash-site-chest-2": (1, 1, False),
               "crash-site-spaceship-wreck-big-1": (3, 2, False), "crash-site-spaceship-wreck-big-2": (3, 3, False),
               "crash-site-spaceship-wreck-medium-1": (3, 2, False), "crash-site-spaceship-wreck-medium-2": (2, 2, False),
               "crash-site-spaceship-wreck-medium-3": (2, 3, False),
               "crash-site-spaceship-wreck-small-1": (2, 2, False), "crash-site-spaceship-wreck-small-2": (2, 1, False),
               "crash-site-spaceship-wreck-small-3": (2, 2, False), "crash-site-spaceship-wreck-small-4": (2, 2, False),
               "crash-site-spaceship-wreck-small-5": (2, 1, False), "crash-site-spaceship-wreck-small-6": (2, 1, False),
               "big-electric-pole": (2, 2, False)}.items():
    sg.ENT.setdefault(_n, _s)

WRECK_SMALL = [f"crash-site-spaceship-wreck-small-{i}" for i in range(1, 7)]
WRECK_MED = [f"crash-site-spaceship-wreck-medium-{i}" for i in range(1, 4)]
WRECK_BIG = ["crash-site-spaceship-wreck-big-1", "crash-site-spaceship-wreck-big-2"]


def disk(R):
    return {(u, v) for u in range(-R, R + 1) for v in range(-R, R + 1) if u * u + v * v <= R * R}


def hut(g, rng, u, v):
    """Huette 5x5 aus Steinmauern, Tuer im Sueden, drin Feuerstelle und Kiste."""
    if not g.free(u - 1, v - 1, 7, 7):
        return False
    for i in range(5):
        for j in range(5):
            edge = i in (0, 4) or j in (0, 4)
            if edge and not (j == 4 and i == 2):
                g.put("stone-wall", u + i, v + j)
    g.put("stone-furnace", u + 1, v + 1)
    g.put(rng.choice(["wooden-chest", "iron-chest"]), u + 3, v + 1)
    g.put("small-lamp", u + 3, v + 3)
    return True


def village(rng):
    R = rng.randint(16, 22)
    g = Grid(disk(R + 2))
    g.put_center("market", 0, 0, margin=1)
    # Platz: Laternen im Kreis
    for k in range(8):
        a = k / 8 * 2 * math.pi
        g.put("small-lamp", round(math.cos(a) * 4), round(math.sin(a) * 4))
    huts = 0
    for k in range(rng.randint(5, 9)):
        for _ in range(20):
            a = rng.random() * 2 * math.pi
            d = rng.uniform(7, R - 4)
            if hut(g, rng, round(math.cos(a) * d) - 2, round(math.sin(a) * d) - 2):
                huts += 1
                break
    # Masten und Solarfeld am Rand
    for k in range(6):
        a = k / 6 * 2 * math.pi + rng.random() * 0.3
        g.put("small-electric-pole", round(math.cos(a) * (R - 2)), round(math.sin(a) * (R - 2)))
    a = rng.random() * 2 * math.pi
    for i in range(rng.randint(2, 4)):
        g.put("solar-panel", round(math.cos(a) * (R - 6)) + 3 * i - 4, round(math.sin(a) * (R - 6)))
    # manchmal ein Zaun mit vier Toren
    if rng.random() < 0.5:
        for k in range(int(2 * math.pi * R)):
            a = k / (2 * math.pi * R) * 2 * math.pi
            u, v = round(math.cos(a) * R), round(math.sin(a) * R)
            gate = min(abs(u), abs(v)) <= 1
            g.put("gate" if gate else "stone-wall", u, v, EAST if abs(v) > abs(u) else NORTH)
    return g, f"{huts} Hütten"


def crash(rng):
    g = Grid(disk(30))
    a = rng.choice([0, 1])
    g.put("crash-site-spaceship", -8, -4)
    # Schleifspur hinter dem Wrack: Truemmer nach Groesse abnehmend
    dx, dy = (1, rng.uniform(-0.4, 0.4)) if a else (-1, rng.uniform(-0.4, 0.4))
    for i in range(rng.randint(10, 16)):
        d = 10 + i * rng.uniform(1.2, 2.0)
        name = rng.choice(WRECK_BIG if i < 3 else WRECK_MED if i < 7 else WRECK_SMALL)
        g.put(name, round(dx * d + rng.uniform(-3, 3)), round(dy * d + rng.uniform(-3, 3)))
    for _ in range(rng.randint(4, 7)):
        g.put(rng.choice(["crash-site-chest-1", "crash-site-chest-2"]), rng.randint(-12, 12), rng.randint(-9, 9))
    return g, "Wrack"


def camp(rng):
    R = rng.randint(9, 13)
    g = Grid(disk(R + 1))
    # Barrikaden: Mauerstuecke im Kreis mit Luecken
    for k in range(rng.randint(4, 7)):
        a0 = rng.random() * 2 * math.pi
        for j in range(rng.randint(3, 6)):
            a = a0 + j / R
            g.put("stone-wall", round(math.cos(a) * R), round(math.sin(a) * R))
    for _ in range(rng.randint(3, 6)):
        u, v = rng.randint(-R + 3, R - 4), rng.randint(-R + 3, R - 4)
        for i in range(rng.randint(1, 3)):
            g.put(rng.choice(["wooden-chest", "iron-chest", "wooden-chest"]), u + i, v)
    for _ in range(rng.randint(1, 3)):
        g.put("stone-furnace", rng.randint(-5, 4), rng.randint(-5, 4))
    g.put_center("radar", rng.randint(-3, 3), rng.randint(-3, 3))
    for _ in range(3):
        g.put("small-lamp", rng.randint(-R + 2, R - 2), rng.randint(-R + 2, R - 2))
    return g, "Lager"


def smuggler(rng):
    W, H = rng.randint(8, 11), rng.randint(6, 9)
    g = Grid({(u, v) for u in range(-W - 1, W + 2) for v in range(-H - 1, H + 2)})
    gate_u = rng.randint(-W + 2, W - 2)
    for u in range(-W, W + 1):
        for v in (-H, H):
            g.put("gate" if (v == H and abs(u - gate_u) <= 1) else "stone-wall", u, v, EAST)
    for v in range(-H + 1, H):
        for u in (-W, W):
            g.put("stone-wall", u, v)
    rows = rng.randint(2, 3)
    for r in range(rows):
        v = -H + 2 + r * 3
        for u in range(-W + 2, W - 1, 1):
            if rng.random() < 0.7:
                g.put("steel-chest", u, v)
    g.put_center("radar", W - 3, H - 3)
    for u in (-W + 1, W - 1):
        g.put("small-lamp", u, 0)
    return g, "Hof"


def brood(rng):
    R = rng.randint(10, 13)
    g = Grid(disk(R + 1))
    g.put_center("nh-barracks", 0, 0, margin=1)
    g.put_center("nh-hangar", rng.choice([-6, 6]), rng.choice([-5, 5]), margin=1)
    for k in range(rng.randint(5, 8)):
        a0 = k / 7 * 2 * math.pi
        for j in range(rng.randint(2, 4)):
            a = a0 + j / R
            g.put("stone-wall", round(math.cos(a) * R), round(math.sin(a) * R))
    return g, "Brut"


# Anzahl je Art verdoppelt (2026-12-07, User: „gibt es alles in genügender Menge?“)
KINDS = {"village": (village, 12, "Dorf", "Village"), "crash": (crash, 12, "Absturzstelle", "Crash site"),
         "camp": (camp, 12, "Lager", "Camp"), "smuggler": (smuggler, 8, "Schmuggler-Versteck", "Smuggler hideout"),
         "brood": (brood, 8, "Hive-Brutstätte", "Hive brood site")}


def build(seed):
    rng = random.Random(seed * 104729 + 5)
    out, report = {}, []
    for kind, (fn, count, de, en) in KINDS.items():
        for n in range(1, count + 1):
            g, note = fn(rng)
            key = f"find-{kind}-{n:02d}"
            u0, v0, u1, v1 = sg.bounds(set(g.tiles))
            out[key] = {"_title_en": f"{en} {n}", "title": f"{de} {n}", "class": "base", "role": "find-" + kind,
                        "tile_rows": sg.tile_rows(g), "entities": sg.lua_entities(g), "_groups": [],
                        "_stats": sg.ship_stats(g), "_size": [u1 - u0 + 1, v1 - v0 + 1],
                        "_blueprint": sg.blueprint_string(key, g)}
            report.append(f"ok {key:24s} {u1 - u0 + 1:3d}x{v1 - v0 + 1:<3d} Gebaeude={len(g.ents):4d} {note}")
    return out, report
