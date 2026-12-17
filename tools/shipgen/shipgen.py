#!/usr/bin/env python3
"""Hive-Schiffs-Generator fuer Nomad Hive.

Baut viele verschiedene Hive-Schiffe (klein bis gross) aus Regeln statt von Hand:
  1. Rumpf: Halbmaske auf einem 2er-Raster (Form-Profil + zufaellige An- und Ausbauten, Pixel-Spaceship-Art),
     gespiegelt, mit dem Hub (8x8 bei 0,0) verbunden, Loecher gefuellt.
  2. Aufbau von hinten nach vorne, innen nach aussen: Triebwerke an der Hinterkante, Frachtbuchten am Hub,
     Waffen nahe der Kante, Hangars innen, Solar + Akkus hinter dem Hub, Strommasten (alle Stromverbraucher
     versorgt, Netz zusammenhaengend), Deko-Fabrik, zuletzt Mauern auf der Aussenkante.
  3. Pruefung: alles auf Fundament, nichts ueberlappt, Triebwerke frei nach hinten, Strom vollstaendig.

Ausgabe:
  scripts/ship-designs.lua            Eintraege fuer config.SHIPS (tile_rows + entities, siehe unten)
  tools/shipgen/out/designs.json      Alles fuer Vorschau und Tests (inkl. Blaupausen-String zum Ansehen im Spiel)

Koordinaten: u nach rechts, v nach unten (Bug zeigt nach oben, -v). Kachel (u, v) = Ecke oben links.
Gebaeude-Position = Mitte. Hub belegt die Kacheln -4..3 x -4..3.

Aufruf: python shipgen.py [--seed N]
"""

import argparse
import sys
import base64
import json
import math
import os
import random
import zlib
from collections import deque

HERE = os.path.dirname(os.path.abspath(__file__))
MOD = os.path.normpath(os.path.join(HERE, "..", ".."))

# name: (breite, hoehe, braucht Strom)  -- Groessen aus dem Spiel ausgelesen (Factorio 2.1.25, Headless-Dump)
ENT = {
    "gun-turret": (2, 2, False),
    "rocket-turret": (3, 3, False),
    "flamethrower-turret": (2, 3, False),  # Feuerschiffe (User 2026-12-06: „ein Feuerschiff soll viel Feuer machen“)
    "laser-turret": (2, 2, True),
    "tesla-turret": (4, 4, True),
    "railgun-turret": (3, 5, True),
    "nh-breaker-mortar": (2, 2, False),
    "nh-hangar": (4, 4, False),
    "stone-wall": (1, 1, False),
    "solar-panel": (3, 3, True),
    "accumulator": (2, 2, True),
    "medium-electric-pole": (1, 1, True),
    "substation": (2, 2, True),
    "thruster": (4, 5, False),
    "asteroid-collector": (3, 3, True),
    "crusher": (2, 3, True),
    "cargo-bay": (4, 4, False),
    "storage-tank": (3, 3, False),
    "assembling-machine-3": (3, 3, True),
    "chemical-plant": (3, 3, True),
    "radar": (3, 3, True),
    "small-lamp": (1, 1, True),
    "lab": (3, 3, True),
    "electric-furnace": (3, 3, True),
    # Kraftwerke (laufen nicht wirklich: Strom kommt per Skript aus nh-hive-power-core an Turbine/Generator)
    "nuclear-reactor": (5, 5, False),
    "heat-exchanger": (3, 2, False),
    "steam-turbine": (3, 5, True),
    "fusion-reactor": (6, 6, True),
    "fusion-generator": (3, 5, True),
    "pipe": (1, 1, False),
    # Fabrik und Versorgung (Schiffe 2026-12-03): Greifarme, Bänder, Ofen
    "fast-inserter": (1, 1, True),
    "express-transport-belt": (1, 1, False),
    # Charakter-Gruppen (Schiffe 2026-12-03)
    "lab": (3, 3, True), "beacon": (3, 3, True), "roboport": (4, 4, True), "steel-chest": (1, 1, False),
    "storage-chest": (1, 1, False), "passive-provider-chest": (1, 1, False), "recycler": (2, 4, True),
    "foundry": (5, 5, True), "electromagnetic-plant": (4, 4, True), "cryogenic-plant": (5, 5, True),
    "biochamber": (3, 3, True), "centrifuge": (3, 3, True), "display-panel": (1, 1, False),
    # Mehr Vielfalt (User, 2026-12-05: „der Generator soll mehr verschiedene Gebäude nutzen“ – lohnt sich beim Bergen
    # der Wracks): Werkstatt, Schmelze, Nachschub, Schaltraum, Werft
    "assembling-machine-1": (3, 3, True), "assembling-machine-2": (3, 3, True),
    "transport-belt": (1, 1, False), "fast-transport-belt": (1, 1, False), "turbo-transport-belt": (1, 1, False),
    "inserter": (1, 1, True), "long-handed-inserter": (1, 1, True), "bulk-inserter": (1, 1, True),
    "stack-inserter": (1, 1, True), "iron-chest": (1, 1, False), "requester-chest": (1, 1, False),
    "buffer-chest": (1, 1, False), "active-provider-chest": (1, 1, False),
    "arithmetic-combinator": (1, 2, True), "decider-combinator": (1, 2, True), "selector-combinator": (1, 2, True),
    "constant-combinator": (1, 1, False), "power-switch": (2, 2, False), "programmable-speaker": (1, 1, True),
    "boiler": (3, 2, False),
    "steam-engine": (3, 5, True),
    # Basen
    "nh-barracks": (4, 4, False),
    "nh-shield-generator": (3, 3, True),
    "nh-shield-battery": (2, 2, True),
    "nh-shield-capacitor": (3, 3, True),
    "nh-vehicle-depot": (6, 6, True),  # Fahrzeugdepot der Mod: spawnt Hive-Fahrzeuge 5 Felder suedlich
    # Hive-Waffen (prototypes/hive-weapons.lua): fuer Spieler nur als Fund, die Hive selbst baut sie in den oberen Stufen
    "nh-hive-gatling": (2, 2, False),
    "nh-hive-laser": (2, 2, True),
    # Planeten-Gebäude der Basen und Startrampe (2026-12-07, User: „alles thematisiert?“)
    "rocket-silo": (9, 9, True), "heating-tower": (3, 3, False), "agricultural-tower": (3, 3, True),
    "lightning-collector": (2, 2, False), "lightning-rod": (1, 1, False), "big-mining-drill": (5, 5, True),
}
POLES = {"medium-electric-pole": (3.5, 9.0), "substation": (9.0, 18.0)}  # Versorgung (halbe Kante), Kabel
# Geschuetze optionaler Mods (Heavy Gun Turret, Scattergun Turret): Groesse aus dem Spiel (headless-Dump 2026-11-29),
# Ersatz aus dem Grundspiel `alt` passt in denselben Platz (die Mod baut ihn, wenn die Mod fehlt).
MOD_TURRETS = {
    #  name                    (w, h, Strom), alt
    "heavy-gun-turret":       ((3, 3, False), "gun-turret"),
    "w93-scattergun-turret":  ((2, 2, False), "gun-turret"),
    "w93-gatling-turret":     ((3, 3, False), "gun-turret"),
    "w93-gatling-turret2":    ((3, 3, False), "gun-turret"),
    "w93-hmg-turret":         ((3, 3, False), "gun-turret"),
    "w93-hmg-turret2":        ((3, 3, False), "gun-turret"),
    "w93-lcannon-turret":     ((3, 3, False), "rocket-turret"),
    "w93-lcannon-turret2":    ((3, 3, False), "rocket-turret"),
    "w93-hcannon-turret":     ((3, 3, False), "rocket-turret"),
    "w93-dcannon-turret":     ((3, 3, False), "rocket-turret"),
    "w93-rocket-turret":      ((3, 3, False), "rocket-turret"),
    "w93-plaser-turret":      ((3, 3, True), "laser-turret"),
    "w93-tlaser-turret":      ((3, 3, True), "laser-turret"),
    "w93-beam-turret":        ((3, 3, True), "laser-turret"),
    "w93-hcannon-turret2":    ((3, 3, False), "rocket-turret"),
    "w93-dcannon-turret2":    ((3, 3, False), "rocket-turret"),
    "w93-rocket-turret2":     ((3, 3, False), "rocket-turret"),
    "w93-plaser-turret2":     ((3, 3, True), "laser-turret"),
    "w93-tlaser-turret2":     ((3, 3, True), "laser-turret"),
    "w93-beam-turret2":       ((3, 3, True), "laser-turret"),
    # Bob's Warfare 3.0.3 (braucht boblibrary)
    "bob-gun-turret-2":       ((2, 2, False), "gun-turret"),
    "bob-gun-turret-3":       ((2, 2, False), "gun-turret"),
    "bob-gun-turret-4":       ((2, 2, False), "gun-turret"),
    "bob-gun-turret-5":       ((2, 2, False), "gun-turret"),
    "bob-sniper-turret-1":    ((2, 2, False), "gun-turret"),
    "bob-sniper-turret-2":    ((2, 2, False), "gun-turret"),
    "bob-sniper-turret-3":    ((2, 2, False), "gun-turret"),
    "bob-laser-turret-2":     ((2, 2, True), "laser-turret"),
    "bob-laser-turret-3":     ((2, 2, True), "laser-turret"),
    "bob-laser-turret-4":     ((2, 2, True), "laser-turret"),
    "bob-laser-turret-5":     ((2, 2, True), "laser-turret"),
    "bob-plasma-turret-1":    ((3, 3, True), "laser-turret"),
    "bob-plasma-turret-2":    ((3, 3, True), "laser-turret"),
    "bob-plasma-turret-3":    ((3, 3, True), "laser-turret"),
    "bob-plasma-turret-4":    ((3, 3, True), "laser-turret"),
}
for _n, (_size, _alt) in MOD_TURRETS.items():
    ENT[_n] = _size
# Weitere Gebaeude optionaler Mods (Repair Turret, Shield Generators); alt = Ersatz oder None (dann entfaellt es)
MOD_SUPPORT = {
    "repair-turret":                        ((2, 2, True), None),
    "shield-generators-generator":          ((3, 3, True), "nh-shield-generator"),
    "shield-generators-generator-advanced": ((3, 3, True), "nh-shield-generator"),
    "shield-generators-generator-elite":    ((3, 3, True), "nh-shield-generator"),
    "shield-generators-generator-ultimate": ((3, 3, True), "nh-shield-generator"),
}
for _n, (_size, _alt) in MOD_SUPPORT.items():
    ENT[_n] = _size
ALT = {n: a for n, (_, a) in MOD_TURRETS.items()}
ALT.update({n: a for n, (_, a) in MOD_SUPPORT.items() if a})
MOD_NAMES = set(MOD_TURRETS) | set(MOD_SUPPORT)
# Schildgenerator-Stufe je Entwurfs-Stufe (Shield Generators)
# Schild-Generator-Paare und Akku-Paare je Stufe (2 = Korvette … 5 = Kreuzer)
SHIELD_PAIRS = {2: 1, 3: 2, 4: 2, 5: 3}
SHIELD_BATTERIES = {2: 1, 3: 2, 4: 2, 5: 3, 6: 4, 7: 5}
SHIELD_BY_TIER = {1: "shield-generators-generator", 2: "shield-generators-generator", 3: "shield-generators-generator-advanced",
                  4: "shield-generators-generator-elite", 5: "shield-generators-generator-ultimate",
                  6: "shield-generators-generator-ultimate", 7: "shield-generators-generator-ultimate"}
# Reihenfolge beim Setzen: grosse zuerst
TURRETS = (["railgun-turret", "tesla-turret"] + [n for n, (sz, _) in MOD_TURRETS.items() if sz[0] == 3] +
           ["rocket-turret", "flamethrower-turret", "nh-breaker-mortar", "laser-turret"] +
           [n for n, (sz, _) in MOD_TURRETS.items() if sz[0] == 2] + ["nh-hive-laser", "nh-hive-gatling", "gun-turret"])
NORTH, EAST, SOUTH, WEST = 0, 4, 8, 12
FLUID_ENTS = {"storage-tank", "chemical-plant", "thruster", "pipe"}  # Deko/Triebwerke mit Rohranschluessen
MIRROR_DIR = {NORTH: NORTH, SOUTH: SOUTH, EAST: WEST, WEST: EAST}

# Grob geschaetzter Stromverbrauch (kW) fuer die Solar-Auslegung; der Headless-Test prueft nach.
DRAIN = {"bob-laser-turret-2": 35, "bob-laser-turret-3": 40, "bob-laser-turret-4": 45, "bob-laser-turret-5": 50,
         "bob-plasma-turret-1": 80, "bob-plasma-turret-2": 90, "bob-plasma-turret-3": 100, "bob-plasma-turret-4": 110,
         "w93-plaser-turret2": 60, "w93-tlaser-turret2": 90, "w93-beam-turret2": 70, "nh-vehicle-depot": 500, "repair-turret": 100, "nh-shield-generator": 100, "nh-hive-laser": 60, "w93-plaser-turret": 50, "w93-tlaser-turret": 80, "w93-beam-turret": 60, "laser-turret": 30, "tesla-turret": 60, "railgun-turret": 100, "asteroid-collector": 20, "crusher": 20,
         "assembling-machine-3": 15, "chemical-plant": 10, "fast-inserter": 5, "roboport": 100, "beacon": 480,
         "foundry": 2500, "electromagnetic-plant": 2000, "cryogenic-plant": 1500, "recycler": 180, "centrifuge": 350,
         "biochamber": 500, "radar": 300, "small-lamp": 5, "lab": 60,
         "electric-furnace": 180, "assembling-machine-1": 75, "assembling-machine-2": 150, "inserter": 13,
         "long-handed-inserter": 20, "bulk-inserter": 20, "stack-inserter": 20, "arithmetic-combinator": 1,
         "decider-combinator": 1, "selector-combinator": 1, "programmable-speaker": 2}
SOLAR_KW = 60

# ---------------------------------------------------------------------------------------------------------------
# Klassen und Rollen

CLASSES = {
    #             Laenge/Halbbreite in 2er-Bloecken, Stufe, Feuerrate, Dauer (min), Masttyp, Anzahl Entwuerfe
    "scout":     dict(L=(9, 11), HW=(4, 5), tier=1, fire=0.4, minutes=6, pole="medium-electric-pole", count=24,
                      title="Späher"),
    "corvette":  dict(L=(10, 13), HW=(6, 7), tier=2, fire=0.55, minutes=7, pole="medium-electric-pole", count=28,
                      title="Korvette", power=("dampf", 1, 1)),
    "frigate":   dict(L=(12, 16), HW=(7, 8), tier=3, fire=0.7, minutes=8, pole="medium-electric-pole", count=32,
                      title="Fregatte", power=("kern", 1, 1)),
    "destroyer": dict(L=(15, 19), HW=(8, 10), tier=4, fire=0.85, minutes=9, pole="substation", count=34,
                      title="Zerstörer", power=("kern", 2, 1)),
    "cruiser":   dict(L=(18, 23), HW=(10, 12), tier=5, fire=1.0, minutes=10, pole="substation", count=32,
                      title="Kreuzer", power=("fusion", 2, 1)),
    # Late Game (User 2026-12-07: „late game sollen die Schiffe größer sein“): zwei Klassen über dem Kreuzer
    "battleship": dict(L=(24, 29), HW=(13, 15), tier=6, fire=1.0, minutes=11, pole="substation", count=24,
                       title="Schlachtschiff", power=("fusion", 3, 2)),
    "dreadnought": dict(L=(30, 36), HW=(16, 18), tier=7, fire=1.0, minutes=12, pole="substation", count=18,
                        title="Dreadnought", power=("fusion", 4, 2)),
    # Wachstationen der Missionen (je Mission eine eigene, basegen.MISSIONS), nicht in der Angriffs-Leiter
    "mission":   dict(L=(11, 14), HW=(6, 7), tier=3, fire=0.65, minutes=8, pole="medium-electric-pole", count=0,
                      title="Wachstation", power=("kern", 1, 1)),
    # Raumstationen (stationgen.py): Werte für combat_fields (Feuerrate, Dauer), Bauformen dort
    "station":   dict(L=(9, 12), HW=(7, 9), tier=4, fire=0.8, minutes=10, pole="substation", count=0,
                      title="Stationsmodul", power=("kern", 1, 1)),
    # power = (Art, Modul-Paare gewuenscht, mindestens); ohne power: Solar + Akkus
}
ENGINES = {"scout": 1, "corvette": 1, "frigate": 1, "destroyer": 2, "cruiser": 2, "battleship": 3, "dreadnought": 3,
           "mission": 1, "station": 0}  # Triebwerks-Paare
SHAPES_EN = {"keil": "Wedge", "pfeil": "Arrow", "nadel": "Needle", "hammer": "Hammer", "katamaran": "Catamaran",
             "schwarm": "Swarm", "sichel": "Sickle", "gabel": "Fork", "kreuz": "Cross", "rochen": "Manta",
             "turm": "Tower"}
ROLES_EN = {"jaeger": "Hunter", "belagerer": "Besieger", "traeger": "Carrier", "festung": "Fortress",
            "laser": "Laser Boat", "railgun": "Railgun Boat"}
CLASSES_EN = {"scout": "Scout", "corvette": "Corvette", "frigate": "Frigate", "destroyer": "Destroyer",
              "cruiser": "Cruiser", "battleship": "Battleship", "dreadnought": "Dreadnought",
              "mission": "Guard Station", "station": "Station Module"}
SHAPES = {"keil": "Keil", "pfeil": "Pfeil", "nadel": "Nadel", "hammer": "Hammer", "katamaran": "Katamaran",
          "schwarm": "Schwarm", "sichel": "Sichel", "gabel": "Gabel", "kreuz": "Kreuz", "rochen": "Rochen",
          "turm": "Turm"}
ROLES = {"jaeger": "Jäger", "belagerer": "Belagerer", "traeger": "Träger", "festung": "Festung",
         "laser": "Laserboot", "railgun": "Railgun-Boot"}
ROLES_BY_CLASS = {
    "scout": ["jaeger", "jaeger", "traeger", "festung"],
    "corvette": ["jaeger", "belagerer", "traeger", "festung"],
    "frigate": ["jaeger", "belagerer", "traeger", "festung", "laser"],
    "destroyer": ["jaeger", "belagerer", "traeger", "festung", "laser", "railgun"],
    "cruiser": ["jaeger", "belagerer", "traeger", "festung", "laser", "railgun"],
    "battleship": ["jaeger", "belagerer", "traeger", "festung", "laser", "railgun"],
    "dreadnought": ["jaeger", "belagerer", "traeger", "festung", "laser", "railgun"],
}
# Mauerstufe: 0 keine, 1 Bug, 2 Bug + Seiten, 3 rundum + doppelt am Bug
ARMOR = {"jaeger": 1, "belagerer": 1, "traeger": 1, "festung": 3, "laser": 2, "railgun": 1}


# Waffen-Thema je Entwurf: Grundspiel, "schwer" (Heavy Gun + Scattergun) oder "w93" (Scattergun-Mod-Familie)
THEMES = ("vanilla", "schwer", "w93")
THEMES_DE = {"vanilla": "Grundspiel", "schwer": "Schwere MGs", "w93": "W93-Arsenal"}


def apply_theme(w, t, rng, theme):
    """Wandelt einen Teil der Grundspiel-Geschuetze in Mod-Geschuetze um (3x3 zaehlt wie 2 Gatlings)."""
    if theme == "vanilla":
        return w

    def add(n, k=1):
        w[n] = w.get(n, 0) + k

    conv = int(w.get("gun-turret", 0) * rng.uniform(0.4, 0.8))
    w["gun-turret"] -= conv
    if theme == "schwer":
        heavy = rng.randint(conv // 4, conv // 2)
        add("heavy-gun-turret", heavy)
        add("w93-scattergun-turret", conv - 2 * heavy)
    else:
        opts = ["w93-gatling-turret", "w93-hmg-turret"] + (["w93-gatling-turret2", "w93-hmg-turret2"] if t >= 4 else [])
        for _ in range(max(1, conv // 2)):
            add(rng.choice(opts))
        if w.get("rocket-turret", 0):
            k = rng.randint(1, w["rocket-turret"])
            w["rocket-turret"] -= k
            opts = (["w93-lcannon-turret", "w93-rocket-turret"]
                    + (["w93-hcannon-turret", "w93-lcannon-turret2"] if t >= 3 else [])
                    + (["w93-dcannon-turret"] if t >= 4 else []))
            for _ in range(k):
                add(rng.choice(opts))
        if w.get("laser-turret", 0) >= 2:
            k = rng.randint(1, w["laser-turret"] // 2)
            w["laser-turret"] -= 2 * k
            opts = ["w93-plaser-turret"] + (["w93-tlaser-turret", "w93-beam-turret"] if t >= 4 else [])
            for _ in range(k):
                add(rng.choice(opts))
    return w


# Charakter je Entwurf: eine Hauptwaffen-Familie (~65 % der Feuerkraft), Nahabwehr (~20 %), eine Nebenwaffe (~15 %).
# (Name, ab Stufe) – die starken Varianten erst weiter oben.
FAMILIES = {
    "sturm":      [("gun-turret", 1), ("w93-scattergun-turret", 1), ("heavy-gun-turret", 1), ("w93-gatling-turret", 2),
                   ("w93-hmg-turret", 2), ("w93-gatling-turret2", 4), ("w93-hmg-turret2", 4), ("bob-gun-turret-2", 2),
                   ("bob-gun-turret-3", 3), ("bob-gun-turret-4", 4), ("bob-gun-turret-5", 5), ("nh-hive-gatling", 4)],
    "scharf":     [("bob-sniper-turret-1", 2), ("bob-sniper-turret-2", 3), ("bob-sniper-turret-3", 4),
                   ("w93-hmg-turret", 2), ("w93-hmg-turret2", 4)],
    "kanonen":    [("w93-lcannon-turret", 2), ("w93-lcannon-turret2", 3), ("w93-hcannon-turret", 3),
                   ("w93-hcannon-turret2", 4), ("w93-dcannon-turret", 4), ("w93-dcannon-turret2", 5)],
    "raketen":    [("rocket-turret", 2), ("w93-rocket-turret", 2), ("w93-rocket-turret2", 4)],
    "feuer":      [("flamethrower-turret", 2)],
    "laser":      [("laser-turret", 2), ("w93-plaser-turret", 3), ("w93-plaser-turret2", 4), ("w93-tlaser-turret", 4),
                   ("w93-beam-turret", 4), ("tesla-turret", 4), ("w93-tlaser-turret2", 5), ("w93-beam-turret2", 5),
                   ("bob-laser-turret-2", 2), ("bob-laser-turret-3", 3), ("bob-laser-turret-4", 4), ("bob-laser-turret-5", 5),
                   ("bob-plasma-turret-1", 3), ("bob-plasma-turret-2", 4), ("bob-plasma-turret-3", 4), ("bob-plasma-turret-4", 5),
                   ("nh-hive-laser", 4)],
    "artillerie": [("nh-breaker-mortar", 2), ("w93-hcannon-turret", 3), ("railgun-turret", 4)],
    # Blitz (User 2026-12-10: „warum haben die Schiffe nie Tesla-Türme?“ – in der Laser-Familie einer von 17 und beim
    # Platztausch als schwächstes Geschütz je Feld immer ersetzt): eigene Familie, betäubt Geschütze (combat stunned).
    "tesla":      [("tesla-turret", 3)],
}
# Nicht in „gemischt“/Nebenwaffen-Auswahl: neue Familien ändern sonst die Zufallsfolge fester Entwürfe (Wanderer).
NEW_FAMILIES = {"tesla"}
ARCHE_DE = {"tesla": "Blitz", "feuer": "Feuer", "scharf": "Scharfschützen", "sturm": "Sturm", "kanonen": "Kanonen", "raketen": "Raketen", "laser": "Laser", "artillerie": "Artillerie",
            "gemischt": "Gemischt"}
ARCHE_EN = {"tesla": "Tesla", "feuer": "Flames", "scharf": "Snipers", "sturm": "Assault", "kanonen": "Cannons", "raketen": "Rockets", "laser": "Lasers", "artillerie": "Artillery",
            "gemischt": "Mixed"}


def cost(name):
    w, h, _ = ENT[name]
    return w * h / 4


def family(f, t):
    return [n for n, mt in FAMILIES[f] if mt <= t]


# Bewaffnung je Rolle (User 2026-12-10: „Thematisierung: Verhalten je Rolle und Bewaffnung“): Gewichte der
# Waffenfamilien statt gleich verteilt. Laser-/Railgun-Boote fest.
ROLE_ARCHE = {
    "jaeger": {"sturm": 3, "scharf": 2, "raketen": 2, "feuer": 1, "tesla": 1},
    "belagerer": {"artillerie": 3, "kanonen": 3, "raketen": 1, "tesla": 1},
    "traeger": {"sturm": 2, "raketen": 2, "laser": 1, "feuer": 1, "tesla": 2},
    "festung": {"kanonen": 3, "laser": 2, "sturm": 1, "feuer": 1, "tesla": 2},
}


def choose_arche(role, t, rng):
    if role == "laser":
        return "laser"
    if role == "railgun":
        return "artillerie"
    ok = [f for f in FAMILIES if family(f, t) and (f not in ("laser", "artillerie") or t >= 3)]
    weights = ROLE_ARCHE.get(role)
    if weights:
        opts = [f for f in weights if f in ok]
        if opts:
            return rng.choices(opts, [weights[f] for f in opts])[0]
    return rng.choice(ok)


# Mehr Waffen und mehr Charakter (User 2026-12-06: „Schiffe mehr bewaffnen, mehr Charakter geben – ein Feuerschiff soll
# viel Feuer machen, bei Raketen soll man merken, dass Raketen da sind“): Feuerkraft × ARMAMENT, die Leitwaffe stellt
# LEAD der Fläche, Nahabwehr und Nebenwaffe nur noch den Rest.
ARMAMENT = 1.4
LEAD, CLOSE, SIDE = 0.8, 0.12, 0.08

# Feuerkraft nach DPS statt nach Fläche (Balance 2026-12-06, User: „Leiter beheben, indem wir die Schiffe besser bauen,
# nicht einfach Kanonen wegnehmen“): Je Feld schwankt die Feuerkraft der Geschütze um Faktor 25 (Mörser 4, Kanone 61,
# Scharfschütze 100 DPS/Feld) – nach Fläche entschied die zufällige Familie über die Stärke, nicht die Klasse
# (Korvette → Fregatte ×3,6, Fregatte → Zerstörer ×1,3). Jetzt bekommt jede Klasse ein DPS-Budget, die Familie
# bestimmt nur, WIE es aussieht: Kanonenschiff = wenige starke Türme, Raketenschiff = viele schwache.
# TURRET_DPS: Schaden/s im Skript-Schiffskampf wie combat.lua (Abklingzeit je Art × COMBAT_PACE, Salve, power_of),
# gemessen mit dem Balance-Skill (balance.py turret_dps) – bei neuen Geschützen oder geänderten Takten nachmessen.
TURRET_DPS = {
    "gun-turret": 25, "heavy-gun-turret": 75, "w93-scattergun-turret": 24, "w93-gatling-turret": 100,
    "w93-gatling-turret2": 100, "w93-hmg-turret": 30, "w93-hmg-turret2": 30, "bob-gun-turret-2": 31,
    "bob-gun-turret-3": 38, "bob-gun-turret-4": 44, "bob-gun-turret-5": 50, "nh-hive-gatling": 50,
    "bob-sniper-turret-1": 50, "bob-sniper-turret-2": 75, "bob-sniper-turret-3": 100,
    "w93-lcannon-turret": 138, "w93-lcannon-turret2": 138, "w93-hcannon-turret": 138, "w93-hcannon-turret2": 138,
    "w93-dcannon-turret": 183, "w93-dcannon-turret2": 183,
    "rocket-turret": 25, "w93-rocket-turret": 12.5, "w93-rocket-turret2": 12.5, "flamethrower-turret": 23,
    "laser-turret": 20, "w93-plaser-turret": 25, "w93-plaser-turret2": 25, "w93-tlaser-turret": 20,
    "w93-tlaser-turret2": 20, "w93-beam-turret": 45, "w93-beam-turret2": 45, "tesla-turret": 20,
    "bob-laser-turret-2": 30, "bob-laser-turret-3": 60, "bob-laser-turret-4": 60, "bob-laser-turret-5": 60,
    "bob-plasma-turret-1": 10, "bob-plasma-turret-2": 10, "bob-plasma-turret-3": 10, "bob-plasma-turret-4": 10,
    "nh-hive-laser": 30, "railgun-turret": 120, "nh-breaker-mortar": 4,
}
# Ziel-Feuerkraft je Klasse (wirksame DPS inkl. Feuerrate CLASSES fire): gleichmäßig ×1,9 je Stufe, Kreuzer wie bisher.
CLASS_DPS = {"scout": 75, "corvette": 145, "frigate": 275, "destroyer": 520, "cruiser": 980, "battleship": 1650,
             "dreadnought": 2700}
# Charakter der Rolle: Jäger schießen mehr, Träger kämpfen mit Hangars/Enterern, Festungen mit Mauern und Schilden.
ROLE_DPS = {"jaeger": 1.25, "belagerer": 0.9, "traeger": 0.65, "festung": 0.85, "laser": 1.0, "railgun": 1.05}
# Werkzeuge statt Waffen: zählen nicht zum DPS-Budget (Mauerbrecher bricht Mauern, Anzahl aus loadout()).
UTILITY_TURRETS = {"nh-breaker-mortar"}
# Höchstens so viel Geschützfläche wie früher × AREA_SLACK (schwache Familien füllen sonst den ganzen Rumpf).
AREA_SLACK = 1.5
# Schlachtschiff/Dreadnought erreichten ihr DPS-Budget mit 1,5 nicht (User 2026-12-17)
CLASS_AREA_SLACK = {"battleship": 2.0, "dreadnought": 2.0}


def dps_target(cls, role, rng):
    """DPS-Budget (ohne Feuerrate) eines Angriffsschiffs; None = altes Flächen-Verfahren (Basen, Stationen, Sonder-Rollen)."""
    if cls not in CLASS_DPS or role not in ROLE_DPS:
        return None
    return CLASS_DPS[cls] * ROLE_DPS[role] * rng.uniform(0.85, 1.15) / CLASSES[cls]["fire"]


def archetype_loadout(w, t, rng, arche, role, dps=None, slack=AREA_SLACK):
    """Ersetzt die Geschuetze aus loadout() durch die Familie des Charakters. Mit `dps`: Budget nach Feuerkraft
    (TURRET_DPS), Fläche höchstens AREA_SLACK × bisher; ohne: Feuerkraft × ARMAMENT nach Fläche (Basen, Stationen)."""
    if dps is not None:
        return _dps_loadout(w, t, rng, arche, role, dps, slack)
    B = sum(cost(n) * c for n, c in w.items() if n in TURRETS) * ARMAMENT
    out = {k: v for k, v in w.items() if k not in TURRETS}
    if arche == "gemischt":
        fams = [f for f in FAMILIES if family(f, t) and f not in NEW_FAMILIES]
        dom = sorted({n for f in rng.sample(fams, min(2, len(fams))) for n in family(f, t)})
    else:
        dom = family(arche, t) or family("sturm", t)
    picks = rng.sample(dom, min(len(dom), rng.randint(2, 3)))
    if role == "railgun" and "railgun-turret" in dom and "railgun-turret" not in picks:
        picks[0] = "railgun-turret"
    if role == "belagerer" and "nh-breaker-mortar" not in picks:
        picks[0] = "nh-breaker-mortar"
    others = [f for f in FAMILIES if f != arche and family(f, t) and f not in NEW_FAMILIES]
    second = rng.choice(family(rng.choice(others), t)) if others else None

    def spend(names, amount):
        while amount > 0.5:
            n = rng.choice(names)
            out[n] = out.get(n, 0) + 1
            amount -= cost(n)

    spend(picks, B * LEAD)
    spend(["gun-turret", "w93-scattergun-turret"] if t >= 2 else ["gun-turret"], B * CLOSE)
    if second and second not in picks:
        spend([second], B * SIDE)
    return out


def _dps_loadout(w, t, rng, arche, role, D, slack=AREA_SLACK):
    """Wie archetype_loadout, aber Leitwaffe/Nahabwehr/Nebenwaffe teilen sich ein DPS-Budget D."""
    area_cap = sum(cost(n) * c for n, c in w.items() if n in TURRETS and n not in UTILITY_TURRETS) * ARMAMENT * slack
    out = {k: v for k, v in w.items() if k not in TURRETS}
    for n in UTILITY_TURRETS:
        if w.get(n):
            out[n] = w[n]
    if arche == "gemischt":
        fams = [f for f in FAMILIES if family(f, t) and f not in NEW_FAMILIES]
        dom = sorted({n for f in rng.sample(fams, min(2, len(fams))) for n in family(f, t)})
    else:
        dom = family(arche, t) or family("sturm", t)
    dom = [n for n in dom if n not in UTILITY_TURRETS] or family("sturm", t)
    picks = rng.sample(dom, min(len(dom), rng.randint(2, 3)))
    if role == "railgun" and "railgun-turret" in dom and "railgun-turret" not in picks:
        picks[0] = "railgun-turret"
    others = [f for f in FAMILIES if f != arche and family(f, t) and f not in NEW_FAMILIES]
    side = [n for n in family(rng.choice(others), t) if n not in UTILITY_TURRETS] if others else []
    second = rng.choice(side) if side else None
    used = [0.0]

    def spend(names, amount):
        # kleinste Rest-Abweichung: lieber einen Turm weniger als das Budget weit zu überziehen
        while amount > 0 and used[0] < area_cap:
            n = rng.choice(names)
            d = TURRET_DPS.get(n, 25)
            if d > amount * 1.6 and any(TURRET_DPS.get(m, 25) <= amount * 1.6 for m in names):
                names = [m for m in names if TURRET_DPS.get(m, 25) <= amount * 1.6]
                continue
            if d > amount * 1.6 and amount < d / 2:
                break
            out[n] = out.get(n, 0) + 1
            amount -= d
            used[0] += cost(n)
        return amount

    rest = spend(picks, D * LEAD)
    # Fläche voll, Budget nicht erreicht: das stärkste Geschütz der Familie je Feld ergänzt (bleibt im Charakter)
    if rest > 0 and used[0] >= area_cap:
        best = max(dom, key=lambda n: TURRET_DPS.get(n, 25) / cost(n))
        swap = min((n for n in picks if out.get(n)), key=lambda n: TURRET_DPS.get(n, 25) / cost(n), default=None)
        while rest > 0 and swap and out.get(swap) and TURRET_DPS.get(best, 25) / cost(best) > TURRET_DPS.get(swap, 25) / cost(swap):
            out[swap] -= 1
            rest += TURRET_DPS.get(swap, 25)
            used[0] -= cost(swap)
            out[best] = out.get(best, 0) + 1
            rest -= TURRET_DPS.get(best, 25)
            used[0] += cost(best)
    used[0] = min(used[0], area_cap * 0.9)  # Nahabwehr bekommt immer etwas Platz
    spend(["gun-turret", "w93-scattergun-turret"] if t >= 2 else ["gun-turret"], D * CLOSE)
    if second and second not in picks:
        spend([second], D * SIDE)
    return {k: v for k, v in out.items() if v or k not in TURRETS}


def loadout(cls, role, rng):
    """Anzahl Gebaeude je Art (wird paarweise gespiegelt gesetzt, ungerade Zahlen werden aufgerundet)."""
    t = CLASSES[cls]["tier"]
    r = rng.randint
    w = {"gun-turret": 2 + t + r(0, t), "rocket-turret": 0, "laser-turret": 0, "nh-breaker-mortar": 0,
         "tesla-turret": 0, "railgun-turret": 0, "nh-hangar": 1 if t >= 2 or role == "traeger" else r(0, 1)}
    if t >= 2:
        w["rocket-turret"] = r(0, t - 1)
    if t >= 3:
        w["laser-turret"] = r(0, 2)
    if role == "jaeger":
        w["gun-turret"] += t + r(0, 2)
        w["rocket-turret"] += r(0, t // 2 + 1) if t >= 2 else 0
    elif role == "belagerer":
        w["nh-breaker-mortar"] = 2 + r(0, t)
        w["gun-turret"] = max(2, w["gun-turret"] - 2)
    elif role == "traeger":
        w["nh-hangar"] = 1 + t // 2 + r(0, 1)
        w["gun-turret"] = max(2, w["gun-turret"] - t)
    elif role == "festung":
        w["gun-turret"] = max(2, w["gun-turret"] - 1)
        w["rocket-turret"] += 1 if t >= 3 else 0
    elif role == "laser":
        w["laser-turret"] = 2 + 2 * t + r(0, 2)
        w["tesla-turret"] = r(0, t - 3) if t >= 4 else 0
        w["gun-turret"] = max(2, w["gun-turret"] - t)
    elif role == "railgun":
        w["railgun-turret"] = 1 + (1 if t >= 5 else 0) + (t - 5 if t > 5 else 0)
        w["gun-turret"] = max(2, w["gun-turret"] - t)
    return w


# ---------------------------------------------------------------------------------------------------------------
# Rumpf

def profile(shape, t, p):
    """Halbbreite (0..1) bei t = 0 (Bug) .. 1 (Heck)."""
    if shape == "keil":
        return 0.25 + 0.75 * t ** p["k"]
    if shape == "pfeil":
        base = 0.25 + 0.4 * t
        if p["w0"] < t < p["w1"]:
            return max(base, ((t - p["w0"]) / (p["w1"] - p["w0"])) ** 0.6)
        return base
    if shape == "nadel":
        base = 0.3 + 0.15 * t
        return 0.85 if t > p["fin"] else base
    if shape == "hammer":
        if t < p["head"]:
            return 1.0 if t > 0.04 else 0.7
        if t < p["head"] + 0.12:
            return 0.35
        return 0.5 + 0.3 * t
    if shape == "schwarm":
        v = 0.6 + sum(a * math.sin(f * t * math.pi * 2 + ph) for a, f, ph in p["waves"])
        return max(0.3, min(1.0, v * (0.5 + 0.5 * min(1.0, t * 4))))
    if shape == "sichel":
        # breite, nach vorn gezogene Fluegel, schmales Heck
        return max(0.3, math.sin(math.pi * min(1.0, t ** p["k"] * 1.15)) ** 0.7)
    if shape == "kreuz":
        return 1.0 if p["w0"] - 0.08 < t < p["w0"] + 0.1 else 0.3 + 0.1 * t
    if shape == "rochen":
        # Raute: spitzer Bug, breiteste Stelle in der Mitte, schmaler Schwanz
        m = p["w0"]
        return max(0.25, t / m if t < m else 1.0 - (t - m) / (1.0 - m) * 0.75)
    if shape == "turm":
        # schmaler Bug, breiter kantiger Block hinten
        return 0.35 + 0.05 * t if t < p["head"] + 0.25 else 0.9
    raise ValueError(shape)


def make_hull(rng, shape, L, HW):
    """Menge von Kacheln (u, v) und die Hub-Zeile; Hub = Kacheln -4..3."""
    p = {"k": rng.uniform(0.5, 1.0), "w0": rng.uniform(0.45, 0.6), "w1": rng.uniform(0.78, 0.92),
         "fin": rng.uniform(0.75, 0.85), "head": rng.uniform(0.15, 0.25),
         "waves": [(rng.uniform(0.08, 0.2), rng.uniform(1, 3.5), rng.uniform(0, 6.3)) for _ in range(3)]}
    hub_by = int(L * rng.uniform(0.4, 0.55))
    half = set()  # Bloecke (bx >= 0, by)
    for by in range(L):
        t = by / max(1, L - 1)
        if shape == "gabel":
            # zwei Zinken vorne, breiter Rumpf hinten
            if t < p["head"] + 0.15:
                for bx in range(int(HW * 0.45), int(HW * 0.8)):
                    half.add((bx, by))
            else:
                for bx in range(0, max(2, int(HW * (0.85 - 0.25 * t)))):
                    half.add((bx, by))
            continue
        if shape == "katamaran":
            inner = int(HW * 0.55)
            for bx in range(inner, HW):
                if by >= 2 or bx < HW - 1:
                    half.add((bx, by))
            if 0.28 < t < 0.72:
                for bx in range(0, inner):
                    half.add((bx, by))
            if 0.15 < t < 0.95:
                for bx in range(0, max(2, int(HW * 0.25))):
                    half.add((bx, by))
        else:
            wid = profile(shape, t, p) * HW
            for bx in range(HW):
                if bx + 0.5 <= wid + 0.25:
                    half.add((bx, by))
    # Zufaellige Anbauten (Kanten) und Ausschnitte (nicht am Hub)
    for _ in range(rng.randint(1, 3) + HW // 3):
        bx0, by0 = rng.randint(0, HW - 2), rng.randint(1, L - 2)
        for bx in range(bx0, min(HW, bx0 + rng.randint(1, 3))):
            for by in range(by0, min(L, by0 + rng.randint(1, 3))):
                half.add((bx, by))
    for _ in range(rng.randint(0, 2) + HW // 4):
        bx0, by0 = rng.randint(2, HW - 1), rng.randint(0, L - 1)
        if abs(by0 - hub_by) <= 3:
            continue
        for bx in range(bx0, min(HW, bx0 + rng.randint(1, 2))):
            for by in range(by0, min(L, by0 + rng.randint(1, 2))):
                half.discard((bx, by))
    # Hub + Rand sicher drin
    for bx in range(0, 4):
        for by in range(hub_by - 3, hub_by + 3):
            if 0 <= by < L:
                half.add((bx, by))
    tiles = set()
    for bx, by in half:
        v = 2 * (by - hub_by)
        for dv in (0, 1):
            for du in (0, 1):
                tiles.add((2 * bx + du, v + dv))
                tiles.add((-2 * bx - 2 + du, v + dv))
    tiles = keep_connected(tiles)
    tiles = fill_holes(tiles)
    return tiles


def neighbours4(u, v):
    return ((u + 1, v), (u - 1, v), (u, v + 1), (u, v - 1))


def keep_connected(tiles):
    seen, q = {(0, 0)}, deque([(0, 0)])
    while q:
        c = q.popleft()
        for n in neighbours4(*c):
            if n in tiles and n not in seen:
                seen.add(n)
                q.append(n)
    return seen


def bounds(tiles):
    us = [u for u, _ in tiles]
    vs = [v for _, v in tiles]
    return min(us), min(vs), max(us), max(vs)


def fill_holes(tiles):
    u0, v0, u1, v1 = bounds(tiles)
    outside, q = set(), deque()
    for u in range(u0 - 1, u1 + 2):
        for v in (v0 - 1, v1 + 1):
            q.append((u, v))
    for v in range(v0 - 1, v1 + 2):
        for u in (u0 - 1, u1 + 1):
            q.append((u, v))
    while q:
        c = q.popleft()
        if c in outside or c in tiles:
            continue
        u, v = c
        if u < u0 - 1 or u > u1 + 1 or v < v0 - 1 or v > v1 + 1:
            continue
        outside.add(c)
        q.extend(neighbours4(u, v))
    filled = set(tiles)
    for u in range(u0, u1 + 1):
        for v in range(v0, v1 + 1):
            if (u, v) not in outside:
                filled.add((u, v))
    return filled


def edge_distance(tiles):
    """Abstand jeder Kachel zur Aussenkante (1 = Randkachel), 8er-Nachbarschaft."""
    dist, q = {}, deque()
    for (u, v) in tiles:
        for du in (-1, 0, 1):
            for dv in (-1, 0, 1):
                if (u + du, v + dv) not in tiles:
                    dist[(u, v)] = 1
                    q.append((u, v))
                    break
            if (u, v) in dist:
                break
    while q:
        u, v = q.popleft()
        for du in (-1, 0, 1):
            for dv in (-1, 0, 1):
                n = (u + du, v + dv)
                if n in tiles and n not in dist:
                    dist[n] = dist[(u, v)] + 1
                    q.append(n)
    return dist


# ---------------------------------------------------------------------------------------------------------------
# Aufbau

class Ship:
    def __init__(self, tiles):
        self.tiles = tiles
        self.occ = {}
        self.reserved = set()
        self.ents = []
        self.noflu = set()  # Rand der Kraftwerke: keine Gebaeude mit Rohranschluss
        self.recipes = []   # (u, v, rezept) – Mitte des Gebaeudes, linke Seite und Spiegelbild
        self.reserved_free = set()  # frei halten (neben Rohren), ohne Mauer
        self.feed_ins = {}          # Abholfeld → Greifarm am Geschütz
        self.dist = edge_distance(tiles)
        self.u0, self.v0, self.u1, self.v1 = bounds(tiles)
        for u in range(-4, 4):
            for v in range(-4, 4):
                self.occ[(u, v)] = -1  # Hub

    def foot(self, u, v, w, h):
        return [(u + i, v + j) for i in range(w) for j in range(h)]

    def free(self, u, v, w, h, allow_reserved=False):
        for c in self.foot(u, v, w, h):
            if c not in self.tiles or c in self.occ or (not allow_reserved and c in self.reserved):
                return False
        return True

    def size(self, name, direction):
        w, h, _ = ENT[name]
        return (h, w) if direction in (EAST, WEST) else (w, h)

    def put(self, name, u, v, direction=NORTH, mirror=True, allow_reserved=False):
        """Setzt das Gebaeude (Ecke u, v) und sein Spiegelbild. True, wenn beide (oder ein mittiges) passen."""
        w, h = self.size(name, direction)
        mu = -u - w
        centered = (mu == u)
        if not self.free(u, v, w, h, allow_reserved):
            return False
        if mirror and not centered:
            fm = self.foot(mu, v, w, h)
            if set(fm) & set(self.foot(u, v, w, h)):
                return False
            if not self.free(mu, v, w, h, allow_reserved):
                return False
        self._place(name, u, v, w, h, direction)
        if mirror and not centered:
            self._place(name, mu, v, w, h, MIRROR_DIR[direction])
        return True

    def _place(self, name, u, v, w, h, direction):
        idx = len(self.ents)
        self.ents.append({"name": name, "u": u, "v": v, "w": w, "h": h, "dir": direction})
        for c in self.foot(u, v, w, h):
            self.occ[c] = idx

    def remove_at(self, cells):
        """Gebaeude auf diesen Kacheln entfernen (samt Spiegelbild, falls dort dasselbe steht)."""
        drop = set()
        for (u, v) in cells:
            for c in ((u, v), (-u - 1, v)):
                i = self.occ.get(c, -1)
                if i >= 0:
                    drop.add(i)
        if not drop:
            return
        self.ents = [e for i, e in enumerate(self.ents) if i not in drop]
        self.occ = {c: -1 for c, i in self.occ.items() if i == -1}
        for i, e in enumerate(self.ents):
            for c in self.foot(e["u"], e["v"], e["w"], e["h"]):
                self.occ[c] = i

    def min_dist(self, u, v, w, h):
        return min(self.dist.get(c, 0) for c in self.foot(u, v, w, h))

    def count(self, name):
        return sum(1 for e in self.ents if e["name"] == name)


def center(e):
    return e["u"] + e["w"] / 2, e["v"] + e["h"] / 2


def place_thrusters(ship, rng, n_pairs):
    """Triebwerke an der Hinterkante: unter dem Triebwerk kein Fundament mehr."""
    cands = []
    for u in range(ship.u0, 1):
        for v in range(ship.v0, ship.v1 + 1):
            if v < 6:
                continue
            if not ship.free(u, v, 4, 5):
                continue
            if all((u + i, v + 5) not in ship.tiles for i in range(4)):
                cands.append((u, v))
    rng.shuffle(cands)
    cands.sort(key=lambda c: -c[1])
    placed = 0
    for u, v in cands:
        if placed >= n_pairs:
            break
        if ship.put("thruster", u, v):
            placed += 1
    return placed


def place_cargo_bays(ship, rng, n):
    spots = [(4, -4), (4, 0), (-2, -8), (-2, 4)]
    rng.shuffle(spots)
    done = 0
    for u, v in spots:
        if done >= n:
            break
        if ship.put("cargo-bay", u, v):
            done += 1


def reserve_walls(ship, level):
    if level <= 0:
        return
    length = ship.v1 - ship.v0 + 1
    for (u, v), d in ship.dist.items():
        t = (v - ship.v0) / max(1, length - 1)
        if d == 1:
            if level == 1 and t > 0.4:
                continue
            if level == 2 and t > 0.85:
                continue
            ship.reserved.add((u, v))
        elif d == 2 and level >= 3 and t < 0.35:
            ship.reserved.add((u, v))


def place_turrets(ship, rng, name, n, role, front_bias=None, max_md=3):
    w, h, _ = ENT[name]
    pairs = (n + 1) // 2
    if pairs <= 0:
        return 0
    length = ship.v1 - ship.v0 + 1
    if front_bias is None:
        front_bias = 1.5 if role in ("jaeger", "railgun", "laser") else 0.8
    cands = []
    for u in range(ship.u0, 1):
        for v in range(ship.v0, ship.v1 + 1):
            if u + w > 0 and -u - w != u:  # Spiegelbild wuerde ueberlappen
                continue
            if not ship.free(u, v, w, h):
                continue
            if name == "flamethrower-turret" and any(c in ship.noflu for c in ship.foot(u, v, w, h)):
                continue  # Rohranschluss: nicht neben Kraftwerk/Triebwerke (zöge deren Flüssigkeit)
            md = ship.min_dist(u, v, w, h)
            if md > max_md:
                continue
            t = (v - ship.v0) / max(1, length - 1)
            score = -md * 0.6 - t * front_bias + rng.random() * 0.8
            cands.append((score, u, v))
    cands.sort(reverse=True)
    placed, centers = 0, [center(e) for e in ship.ents if e["name"] in TURRETS]
    gap = max(w, h) + 1.5
    for _, u, v in cands:
        if placed >= pairs:
            break
        cu, cv = u + w / 2, v + h / 2
        if any(abs(cu - a) < gap and abs(cv - b) < gap for a, b in centers):
            continue
        if ship.put(name, u, v):
            placed += 1
            centers.append((cu, cv))
            centers.append((-cu, cv))
    return placed


def top_up(ship, rng, theme, role, t, want, goal):
    """Große Schiffe erreichen ihr DPS-Budget nicht, weil am Rumpfrand kein Platz mehr ist (schwache Familien: Raketen,
    Feuer, Laser; User 2026-12-17). Erst die fehlenden Geschütze weiter innen, dann schwere Kanonen/Scharfschützen dazu."""
    def dps():
        return sum(TURRET_DPS.get(e["name"], 25) for e in ship.ents if e["name"] in TURRETS)
    for name in TURRETS:
        have = sum(1 for e in ship.ents if e["name"] == name)
        miss = want.get(name, 0) - have
        if miss > 1 and name not in UTILITY_TURRETS and dps() < goal:
            place_turrets(ship, rng, name, miss, role, max_md=8)
    heavy = family("kanonen", t) + [n for n in family("scharf", t) if n.startswith("bob-sniper")]
    rng.shuffle(heavy)
    for name in heavy[:3]:
        miss = goal - dps()
        if miss < TURRET_DPS[name]:
            continue
        place_turrets(ship, rng, name, round(miss / TURRET_DPS[name]), role, max_md=8)


def place_interior(ship, rng, name, n_pairs, target, min_d=3, max_tries=None):
    """Setzt n Paare nah an `target` (u, v), mindestens min_d von der Kante."""
    w, h, _ = ENT[name]
    cands = []
    for u in range(ship.u0, 1):
        for v in range(ship.v0, ship.v1 + 1):
            if u + w > 0 and -u - w != u:
                continue
            if not ship.free(u, v, w, h):
                continue
            if ship.min_dist(u, v, w, h) < min_d:
                continue
            cu, cv = u + w / 2, v + h / 2
            cands.append(((cu - target[0]) ** 2 + (cv - target[1]) ** 2 + rng.random() * 4, u, v))
    cands.sort()
    placed = 0
    for _, u, v in cands:
        if placed >= n_pairs:
            break
        if ship.put(name, u, v):
            placed += 1
    return placed


# Schildradius im Spiel: config.SHIELD_RADIUS = 12 um die Generatormitte (normale Qualität), getroffen wird die Mitte
# eines Gebäudes. Etwas Abstand, damit auch Gebäude am Rand sicher drin sind.
SHIELD_COVER_R = 11.0
SHIELD_NAMES = {"nh-shield-generator"} | {n for n in MOD_SUPPORT if n.startswith("shield-generators-")}


def uncovered_tiles(ship):
    gens = [(e["u"] + e["w"] / 2, e["v"] + e["h"] / 2) for e in ship.ents if e["name"] in SHIELD_NAMES]
    r2 = SHIELD_COVER_R ** 2
    return [c for c in ship.tiles
            if not any((c[0] + 0.5 - gu) ** 2 + (c[1] + 0.5 - gv) ** 2 <= r2 for gu, gv in gens)]


def cover_shields(ship, rng, max_extra=20, first="nh-shield-generator"):
    """Weitere Generator-Paare, bis jedes Feld des Rumpfs unter einer Blase liegt (gierig: jedes Paar dorthin, wo es
    die meisten ungeschützten Felder abdeckt; Paare sind gespiegelt). False = geht nicht."""
    w, h, _ = ENT["nh-shield-generator"]
    r2 = SHIELD_COVER_R ** 2
    R = int(SHIELD_COVER_R) + 1
    # Riesenschiffe (Wanderer, 2026-12-08): 20 Paare decken den Rumpf nie ab → jeder Versuch scheiterte nach Minuten.
    # Ab 7000 Feldern wächst die Grenze mit der Fläche; kleinere Schiffe (bis Dreadnought, ~5000) bleiben unverändert.
    if len(ship.tiles) >= 7000:
        max_extra = max(max_extra, len(ship.tiles) // 180)
    for _ in range(max_extra):
        left = uncovered_tiles(ship)
        if not left:
            return True
        rows = {}
        for (tu, tv) in left:
            rows.setdefault(tv, []).append(tu + 0.5)
        best, best_gain = None, 0
        for u in range(ship.u0, -w + 1):
            for v in range(ship.v0, ship.v1 + 1):
                if not (ship.free(u, v, w, h) and ship.free(-u - w, v, w, h)):
                    continue
                cu, cm, cv = u + w / 2, -u - w / 2, v + h / 2
                gain = 0
                for tv in range(int(cv) - R, int(cv) + R + 1):
                    us = rows.get(tv)
                    if not us:
                        continue
                    dy2 = (tv + 0.5 - cv) ** 2
                    if dy2 > r2:
                        continue
                    for tu in us:
                        if (tu - cu) ** 2 + dy2 <= r2 or (tu - cm) ** 2 + dy2 <= r2:
                            gain += 1
                if gain > best_gain:
                    best, best_gain = (u, v), gain
        name = first if not any(e["name"] in SHIELD_NAMES for e in ship.ents) else "nh-shield-generator"
        if not best or not ship.put(name, best[0], best[1]):
            return False
    return not uncovered_tiles(ship)


# Schild-Versorgung (Mod config.SHIELD_SUPPLY, User 2026-12-10: „mindestens so viele Akkus wie Generatoren, damit es
# 100 % effizient läuft; Kondensatoren 3 Generatoren“): ein Akku versorgt 1 Schildgenerator, ein Kondensator 3.
SUPPLY = {"nh-shield-battery": 1, "nh-shield-capacitor": 3}


def shield_supply(ship):
    """(Schildgeneratoren, Versorgung). Generatoren von Shield Generators zählen mit: ohne die Mod werden sie zu
    nh-shield-generator (alt-Name in der Entwurfs-Datei)."""
    gens = sum(1 for e in ship.ents if e["name"] in SHIELD_NAMES)
    return gens, sum(SUPPLY.get(e["name"], 0) for e in ship.ents)


def ensure_shield_supply(ship, rng, target=(0, 4), min_d=2):
    """Setzt Kondensatoren (bei Bedarf ≥ 2, dichter) bzw. Akkus nach, bis die Versorgung reicht. False = kein Platz."""
    for _ in range(80):
        gens, sup = shield_supply(ship)
        need = gens - sup
        if need <= 0:
            return True
        order = ["nh-shield-capacitor", "nh-shield-battery"] if need >= 2 else ["nh-shield-battery", "nh-shield-capacitor"]
        got = 0
        for d in (min_d, 1):
            for name in order:
                got = place_interior(ship, rng, name, 1, target, min_d=d)
                if got:
                    break
            if got:
                break
        if not got:
            return False
    return shield_supply(ship)[1] >= shield_supply(ship)[0]


BARRACKS_ROLES = {"belagerer", "festung", "traeger"}


def barracks_pairs(cls, role, t):
    """Kasernen-Paare eines Angriffsschiffs: ab Fregatte 1, ab Kreuzer 2, Belagerer/Festung/Träger +1."""
    if cls not in CLASS_DPS:
        return 0
    return (1 if t >= 3 else 0) + (1 if t >= 5 else 0) + (1 if role in BARRACKS_ROLES and t >= 2 else 0)


def place_collectors(ship, rng, n_pairs):
    """Asteroiden-Sammler an der Bugkante (Deko), schauen nach aussen."""
    cands = []
    for u in range(ship.u0, 1):
        for v in range(ship.v0, ship.v1 + 1):
            if u + 3 > 0:
                continue
            if not ship.free(u, v, 3, 3, allow_reserved=True):
                continue
            if all((u + i, v - 1) not in ship.tiles for i in range(3)):
                cands.append((v + rng.random() * 3, u, v, NORTH))
            elif all((u - 1, v + j) not in ship.tiles for j in range(3)):
                cands.append((v + 6 + rng.random() * 3, u, v, WEST))
    cands.sort()
    placed = 0
    for _, u, v, d in cands:
        if placed >= n_pairs:
            break
        if ship.put("asteroid-collector", u, v, d, allow_reserved=True):
            placed += 1
    return placed


def power_module(kind):
    """Kleines Kraftwerk fuer die linke Seite (Name, u, v, Richtung; Ecke oben links ab 0, 0), wird gespiegelt.
    Anschluesse nach den Prototypen von Factorio 2.1:
      kern:   Reaktor, darunter Waermetauscher (Waerme direkt vom Reaktor), darunter Dampfturbine (Dampf direkt),
              Wasser ueber zwei Rohre aus dem Tank neben der Turbine.        7 x 12
      fusion: heisser Fluorketon-Tank + Sammelrohr, zwei Fusionsgeneratoren (Plasma direkt vom Reaktor),
              Fusionsreaktor, Kuehlmittel-Rohre links zum kalten Tank.       7 x 18"""
    if kind == "kern":
        return [("nuclear-reactor", 0, 0, NORTH), ("heat-exchanger", 1, 5, SOUTH), ("steam-turbine", 1, 7, NORTH),
                ("pipe", 4, 5, NORTH), ("pipe", 4, 6, NORTH), ("storage-tank", 4, 7, NORTH)]
    if kind == "dampf":
        return [("boiler", 1, 0, SOUTH), ("steam-engine", 1, 2, NORTH), ("steam-engine", 1, 7, NORTH),
                ("pipe", 4, 0, NORTH), ("storage-tank", 4, 1, NORTH)]
    if kind == "fusion":
        return ([("storage-tank", 0, 0, NORTH)] + [("pipe", u, 3, NORTH) for u in range(6)] +
                [("fusion-generator", 0, 4, NORTH), ("fusion-generator", 3, 4, NORTH),
                 ("fusion-reactor", 1, 9, NORTH)] + [("pipe", 0, v, NORTH) for v in range(10, 15)] +
                [("storage-tank", 0, 15, NORTH)])
    raise ValueError(kind)


# Abwandlungen (User 2026-12-08: „bei kleinen bleiben, aber immer dasselbe Layout ist langweilig“): weitere Anordnungen
# derselben Teile in derselben Grundfläche (Maschinensektion und Rumpf bleiben gleich) und jede davon gespiegelt
# und/oder auf den Kopf gestellt. Ein Schiff wählt eine Abwandlung für alle seine Kraftwerke.
def power_layouts(kind):
    base = [power_module(kind)]
    if kind == "kern":
        # Reaktor in der Mitte, zwei Wärmetauscher an seinen äußeren Wärme-Anschlüssen (u 1 und 5), je eine Turbine
        # darunter, Wasser kommt über die Rohrsäule in der Mitte (verbindet beide Tauscher-Enden bei u 3)
        base.append([("nuclear-reactor", 1, 0, NORTH), ("heat-exchanger", 0, 5, SOUTH), ("heat-exchanger", 4, 5, SOUTH),
                     ("steam-turbine", 0, 7, NORTH), ("steam-turbine", 4, 7, NORTH)] +
                    [("pipe", 3, v, NORTH) for v in range(5, 12)])
    W = max(u + ENT[n][0] for layout in base for n, u, v, d in layout)  # alle Bauteile hier NORTH/SOUTH
    H = max(v + ENT[n][1] for layout in base for n, u, v, d in layout)
    out = []
    for layout in base:
        for flip_u in (False, True):
            for flip_v in (False, True):
                parts = []
                for n, u, v, d in layout:
                    w, h, _ = ENT[n]
                    if d in (EAST, WEST):
                        w, h = h, w
                    if flip_u:
                        u, d = W - u - w, mirror_dir(n, d)
                    if flip_v:
                        v = H - v - h
                        if n == "storage-tank":
                            d = EAST if d == NORTH else NORTH
                        elif d in (NORTH, SOUTH):
                            d = SOUTH if d == NORTH else NORTH
                    parts.append((n, u, v, d))
                if sorted(parts) not in [sorted(o) for o in out]:  # symmetrische Formen nur einmal
                    out.append(parts)
    return out


def mirror_dir(name, d):
    # Tank: Anschluesse oben links/unten rechts (Nord) <-> oben rechts/unten links (Ost)
    if name == "storage-tank":
        return EAST if d == NORTH else NORTH
    return MIRROR_DIR[d]


def place_power(ship, rng, kind, want, need, target_v=None):
    """Setzt bis zu `want` Modul-Paare (links + Spiegelbild), verteilt ueber das Innere, mind. 2 Felder vom Rand."""
    # Abwandlung (power_layouts) aus dem Zustand des Zufalls, ohne ihn weiterzudrehen: Abwandlung 0 = Grundform, damit
    # bleiben die übrigen Entwürfe gleich. Passt die Abwandlung nirgends, die Grundform.
    layouts = power_layouts(kind)
    pick = random.Random(repr(rng.getstate()[1][:8])).randrange(len(layouts))
    mods = [[(n, u, v) + ship.size(n, d) + (d,) for n, u, v, d in layouts[i]] for i in ([pick, 0] if pick else [0])]
    W = max(u + w for _, u, _, w, _, _ in mods[0])
    H = max(v + h for _, _, v, _, h, _ in mods[0])
    placed = []
    # Basen (ohne target_v) wie bisher; Schiffe prüfen auch Rohre der Triebwerks-Versorgung
    fluid = FLUID_ENTS if target_v is not None else FLUID_ENTS - {"pipe"}

    def candidates(mod):
        cands = []
        for ou in range(ship.u0, -W + 1):
            for ov in range(ship.v0, ship.v1 - H + 2):
                ok = True
                for a in (ou - 1, ou + W):
                    for b in range(ov - 1, ov + H + 1):
                        if ship.ents and ship.occ.get((a, b), -1) >= 0 and ship.ents[ship.occ[(a, b)]]["name"] in fluid:
                            ok = False
                for a in range(ou - 1, ou + W + 1):
                    for b in (ov - 1, ov + H):
                        if ship.ents and ship.occ.get((a, b), -1) >= 0 and ship.ents[ship.occ[(a, b)]]["name"] in fluid:
                            ok = False
                for _, u, v, w, h, _ in mod:
                    if not ok:
                        break
                    a, b = ou + u, ov + v
                    if (not ship.free(a, b, w, h) or not ship.free(-a - w, b, w, h)
                            or ship.min_dist(a, b, w, h) < 2):
                        ok = False
                        break
                if not ok:
                    continue
                cu, cv = ou + W / 2, ov + H / 2
                spread = min((math.dist((cu, cv), p) for p in placed), default=0)
                if target_v is None:
                    score = abs(cu) * 0.3 + abs(cv - 6) * 0.2
                else:  # Schiffe: Kraftwerk zwischen Hub und Triebwerken
                    score = abs(cu) * 0.15 + abs(cv - target_v) * 0.5 + (4 if cv < 0 else 0)
                cands.append((score - spread * 0.8 + rng.random(), ou, ov))
        return cands

    for _ in range(want):
        mod, cands = None, []
        for m in mods:
            mod, cands = m, candidates(m)
            if cands:
                break
        if not cands:
            break
        _, ou, ov = min(cands)
        for n, u, v, w, h, d in mod:
            ship._place(n, ou + u, ov + v, w, h, d)
            ship._place(n, -(ou + u) - w, ov + v, w, h, mirror_dir(n, d))
        # Rand rundum: dort keine Gebaeude mit Rohranschluss, damit nichts Fremdes an freie Anschluesse andockt
        for a in range(ou - 1, ou + W + 1):
            for b in range(ov - 1, ov + H + 1):
                ship.noflu.add((a, b))
                ship.noflu.add((-a - 1, b))
        placed.append((ou + W / 2, ov + H / 2))
    return len(placed) >= need


def covers(pole, e):
    d, _ = POLES[pole["name"]]
    cu, cv = center(pole)
    return (e["u"] < cu + d and e["u"] + e["w"] > cu - d and e["v"] < cv + d and e["v"] + e["h"] > cv - d)


def pole_candidates(ship, name):
    w, h, _ = ENT[name]
    out = []
    for u in range(ship.u0, 1):
        for v in range(ship.v0, ship.v1 + 1):
            if (u + w > 0 and -u - w != u) or not ship.free(u, v, w, h):
                continue
            out.append((u, v))
    return out


def place_poles(ship, rng, name):
    """Strommasten: alle Stromverbraucher versorgt (gierige Abdeckung), dann Netz verbinden."""
    w, h, _ = ENT[name]
    d, wire = POLES[name]
    consumers = [e for e in ship.ents if ENT[e["name"]][2] and e["name"] not in POLES]
    uncovered = list(range(len(consumers)))
    guard = 0
    while uncovered and guard < 200:
        guard += 1
        best, best_n = None, 0
        for u, v in pole_candidates(ship, name):
            fake = [{"name": name, "u": u, "v": v, "w": w, "h": h},
                    {"name": name, "u": -u - w, "v": v, "w": w, "h": h}]
            n = sum(1 for i in uncovered if any(covers(p, consumers[i]) for p in fake))
            if n > best_n:
                best, best_n = (u, v), n
        if not best:
            return False
        ship.put(name, best[0], best[1])
        poles = [e for e in ship.ents if e["name"] == name]
        uncovered = [i for i in uncovered if not any(covers(p, consumers[i]) for p in poles)]
    if uncovered:
        return False
    # Verbinden: Komponenten ueber Kabelreichweite, fehlende Bruecken mit Zwischenmasten
    for _ in range(60):
        poles = [e for e in ship.ents if e["name"] == name]
        comps = components(poles, wire)
        if len(comps) <= 1:
            return True
        a = comps[0]
        best = None
        for b in comps[1:]:
            for i in a:
                for j in b:
                    pa, pb = center(poles[i]), center(poles[j])
                    dd = math.dist(pa, pb)
                    if best is None or dd < best[0]:
                        best = (dd, pa, pb)
        _, pa, pb = best
        # Zwischenmast: freie Stelle in Kabelreichweite von pa, moeglichst nah Richtung pb
        cands = []
        for u, v in pole_candidates(ship, name):
            c = (u + w / 2, v + h / 2)
            if math.dist(c, pa) <= wire - 0.5:
                cands.append((math.dist(c, pb), u, v))
            mc = (-u - w + w / 2, v + h / 2)  # Spiegelbild zaehlt auch
            if math.dist(mc, pa) <= wire - 0.5:
                cands.append((math.dist(mc, pb), u, v))
        cands.sort()
        if not cands or cands[0][0] >= math.dist(pa, pb):
            return False
        ship.put(name, cands[0][1], cands[0][2])
    return False


def components(poles, wire):
    n = len(poles)
    seen, comps = set(), []
    for s in range(n):
        if s in seen:
            continue
        comp, q = [], [s]
        seen.add(s)
        while q:
            i = q.pop()
            comp.append(i)
            for j in range(n):
                if j not in seen and math.dist(center(poles[i]), center(poles[j])) <= wire:
                    seen.add(j)
                    q.append(j)
        comps.append(comp)
    comps.sort(key=len, reverse=True)
    return comps


def place_walls(ship):
    for c in sorted(ship.reserved):
        if c not in ship.occ and c in ship.tiles:
            ship._place("stone-wall", c[0], c[1], 1, 1, NORTH)


def place_deco(ship, rng, fill, names=None, radar=True):
    """Hive-Fabrik als Deko im Inneren (nimmt Treffer auf, sieht nach Fabrik aus)."""
    names = names or ["assembling-machine-3", "chemical-plant", "storage-tank", "crusher", "assembling-machine-3"]
    free_tiles = [c for c in ship.tiles if c not in ship.occ and c not in ship.reserved]
    target = int(len(free_tiles) * fill)
    used, tries = 0, 0
    while used < target and tries < 400:
        tries += 1
        name = rng.choice(names)
        w, h, _ = ENT[name]
        c = rng.choice(free_tiles)
        u, v = c
        if u > 0:
            u = -u - w
        if name in FLUID_ENTS and any(c in ship.noflu for c in ship.foot(u, v, w, h) + ship.foot(-u - w, v, w, h)):
            continue
        if ship.free(u, v, w, h) and ship.min_dist(u, v, w, h) >= 2 and ship.put(name, u, v):
            used += 2 * w * h
    if radar and rng.random() < 0.5:
        place_interior(ship, rng, "radar", 1, (0, ship.v0 + 4), min_d=2)
    # Lampen als rote Positionslichter an den Fluegelspitzen
    lamps = 0
    for (u, v), d in sorted(ship.dist.items(), key=lambda kv: (-abs(kv[0][0]), kv[0][1])):
        if lamps >= 2 or u > -3 or d != 2:
            continue
        if ship.put("small-lamp", u, v):
            lamps += 1


# ---------------------------------------------------------------------------------------------------------------
# Echtere Schiffe (User, 2026-12-03: „klare Bereiche, funktionierende Fabrik, schönere Rümpfe“)
#
#   Rumpf:  klare Form ohne Zufallsbeulen/-löcher, gespiegelte Geschütz-Ausleger, hinten eine Triebwerkssektion.
#   Heck:   je Triebwerk zwei Chemiewerke (Treibstoff/Oxidator) mit echten Rohranschlüssen (Factorio 2.1:
#           Triebwerk Treibstoff W(−1,5|−2)/O(1,5|0), Oxidator O(1,5|−2)/W(−1,5|0); Chemiewerk Ausgang S (±1|1)).
#   Munition: Sammler → Greifarm → Brecher → Ofen → Assembler → Band, oder Greifarm aus Hub/Frachtbucht aufs Band;
#           das Band läuft an jedem Munitionsgeschütz vorbei, ein Greifarm legt hinein.

ELECTRIC_ONLY = {n for n, (w, h, pw) in ENT.items() if pw} - {"railgun-turret"}
DIR_VEC = {NORTH: (0, -1), EAST: (1, 0), SOUTH: (0, 1), WEST: (-1, 0)}
VEC_DIR = {v: k for k, v in DIR_VEC.items()}
ENGINE_PITCH = 9      # Abstand der Triebwerke samt Versorgung (Felder)
ENGINE_ROWS = 8       # Höhe der Triebwerkssektion: 3 Reihen Chemiewerke + 5 Triebwerk


def engine_half_tiles(n):
    """Halbe Breite (Felder) der Triebwerkssektion für n Triebwerks-Paare."""
    return 10 + ENGINE_PITCH * (n - 1)


def power_section(power):
    """(Blöcke lang, halbe Breite in Blöcken) der Maschinensektion für power = (art, paare, mindestens) oder None."""
    if not power:
        return 0, 0
    mod = power_module(power[0])
    W = max(u + ENT[n][0] for n, u, v, d in mod)
    H = max(v + ENT[n][1] for n, u, v, d in mod)
    return (H + 3) // 2 + 1, (1 + power[1] * (W + 1) + 3 + 1) // 2


def make_hull2(rng, shape, L, HW, eng_pairs, power=None):
    """Wie make_hull, aber ohne zufällige Beulen/Löcher: Grundform + gespiegelte Ausleger + Triebwerkssektion."""
    p = {"k": rng.uniform(0.6, 1.0), "w0": rng.uniform(0.45, 0.6), "w1": rng.uniform(0.78, 0.92),
         "fin": rng.uniform(0.75, 0.85), "head": rng.uniform(0.15, 0.25),
         "waves": [(rng.uniform(0.08, 0.2), rng.uniform(1, 3.5), rng.uniform(0, 6.3)) for _ in range(3)]}
    eng_blocks = (engine_half_tiles(eng_pairs) + 1) // 2
    pow_len, pow_half = power_section(power)
    eng_rows = ENGINE_ROWS // 2 if eng_pairs else 0  # Stationen: ohne Triebwerkssektion
    body = L - eng_rows                  # Blöcke vor Maschinen- und Triebwerkssektion
    L = body + pow_len + eng_rows
    hub_by = int(body * rng.uniform(0.35, 0.5))  # Hub eher vorn: dahinter Platz für das Kraftwerk
    half = set()
    for by in range(body):
        t = by / max(1, L - 1)
        if shape == "gabel":
            if t < p["head"] + 0.15:
                for bx in range(int(HW * 0.45), int(HW * 0.8)):
                    half.add((bx, by))
            else:
                for bx in range(0, max(2, int(HW * (0.85 - 0.25 * t)))):
                    half.add((bx, by))
            continue
        if shape == "katamaran":
            inner = int(HW * 0.55)
            for bx in range(inner, HW):
                if by >= 2 or bx < HW - 1:
                    half.add((bx, by))
            if 0.28 < t < 0.72:  # Brücke mit dem Hub
                for bx in range(0, inner):
                    half.add((bx, by))
            if 0.15 < t:
                for bx in range(0, max(2, int(HW * 0.25))):
                    half.add((bx, by))
            continue
        if shape == "schwarm":
            wid = 0.4 * HW  # schmaler Rumpf, Ausleger kommen unten dazu
        else:
            wid = profile(shape, t, p) * HW
        for bx in range(HW):
            if bx + 0.5 <= wid + 0.25:
                half.add((bx, by))
    # Ausleger (Geschütz-Plattformen an den Seiten), gespiegelt durch die Halbmaske
    n_spon = rng.randint(0, 2) + (2 if shape == "schwarm" else 0) + (1 if shape == "nadel" else 0)
    for _ in range(n_spon):
        by0 = rng.randint(1, max(1, body - 3))
        if abs(by0 - hub_by) <= 1 and shape != "schwarm":
            continue
        ln = rng.randint(2, 3)
        edge = max([bx for bx, by in half if by == by0] or [1]) + 1
        out = min(HW + 1, edge + rng.randint(1, 3))
        for by in range(by0, min(body, by0 + ln)):
            for bx in range(0, out):
                half.add((bx, by))
    # Triebwerkssektion: flaches Heck über die nötige Breite, Übergang in 2er-Stufen
    prev = max([bx for bx, by in half if by == body - 2] or [2]) + 1
    for bx in range(max(prev, (prev + eng_blocks) // 2)):  # Übergang im letzten Rumpf-Block
        half.add((bx, body - 1))
    for by in range(body, body + pow_len):  # Maschinensektion (Kraftwerk)
        for bx in range(max(pow_half, prev - 1, 3)):
            half.add((bx, by))
    for by in range(body + pow_len, L):
        for bx in range(eng_blocks):
            half.add((bx, by))
    for bx in range(0, 4):
        for by in range(hub_by - 3, hub_by + 3):
            if 0 <= by < L:
                half.add((bx, by))
    tiles = set()
    for bx, by in half:
        v = 2 * (by - hub_by)
        for dv in (0, 1):
            for du in (0, 1):
                tiles.add((2 * bx + du, v + dv))
                tiles.add((-2 * bx - 2 + du, v + dv))
    tiles = keep_connected(tiles)
    tiles = fill_holes(tiles)
    power_v = 2 * (body - hub_by) + pow_len  # Mitte der Maschinensektion (Felder)
    return tiles, power_v


def engine_template(u0, v0):
    """Triebwerk (Ecke u0, v0) mit Versorgung links: [(name, u, v, richtung, rezept)], Rohre, Randfelder."""
    parts = [("thruster", u0, v0, NORTH, None),
             ("chemical-plant", u0 - 1, v0 - 3, NORTH, "thruster-fuel"),       # Ausgang (u0-1, v0-1) → Rohr
             ("chemical-plant", u0 - 4, v0 - 3, NORTH, "thruster-oxidizer")]   # Ausgang (u0-4, v0-1) → Rohre
    pipes = [(u0 - 1, v0)] + [(u0 - 4, v0), (u0 - 4, v0 + 1), (u0 - 4, v0 + 2), (u0 - 3, v0 + 2),
                              (u0 - 2, v0 + 2), (u0 - 1, v0 + 2)]
    for u, v in pipes:
        parts.append(("pipe", u, v, NORTH, None))
    area = [(u, v) for u in range(u0 - 5, u0 + 5) for v in range(v0 - 4, v0 + 5)]
    keep_free = [(u, v) for u in range(u0 - 4, u0) for v in (v0 + 1, v0 + 3, v0 + 4)] + [(u0 - 2, v0), (u0 - 3, v0)]
    return parts, area, keep_free


def place_engines(ship, n_pairs):
    """Triebwerke am Heck (unterste Reihe), je mit zwei Chemiewerken und Rohren. Gibt die Zahl gesetzter Paare."""
    v0 = ship.v1 - 4
    placed = 0
    for i in range(n_pairs):
        u0 = -5 - ENGINE_PITCH * i
        parts, area, keep_free = engine_template(u0, v0)
        ok = True
        for name, u, v, d, _ in parts:
            w, h = ship.size(name, d)
            if not ship.free(u, v, w, h) or not ship.free(-u - w, v, w, h):
                ok = False
                break
        if not ok or any((u0 + k, v0 + 5) in ship.tiles for k in range(4)):
            break
        for name, u, v, d, rec in parts:
            w, h = ship.size(name, d)
            ship._place(name, u, v, w, h, d)
            ship._place(name, -u - w, v, w, h, MIRROR_DIR[d])
            if rec:
                ship.recipes.append((u + w / 2, v + h / 2, rec))
                # gespiegelt sitzt das nahe Werk am Oxidator-Anschluss und umgekehrt
                other = "thruster-oxidizer" if rec == "thruster-fuel" else "thruster-fuel"
                ship.recipes.append((-u - w / 2, v + h / 2, other))
        for (u, v) in area:
            ship.noflu.add((u, v))
            ship.noflu.add((-u - 1, v))
        for (u, v) in keep_free:  # neben den Rohren nichts, was anschließt oder im Weg steht
            if (u, v) in ship.tiles and (u, v) not in ship.occ:
                ship.reserved_free.add((u, v))
                ship.reserved_free.add((-u - 1, v))
        placed += 1
    return placed


def is_ammo_turret(name):
    return name in TURRETS and name not in ELECTRIC_ONLY and name != "flamethrower-turret"


def free_left(ship, c):
    return c in ship.tiles and c not in ship.occ and c not in ship.reserved and c not in ship.reserved_free and c[0] <= -1


def turret_feeds(ship):
    """Je Munitionsgeschütz der linken Seite ein Greifarm (legt hinein) → Liste der Abholfelder fürs Band."""
    pickups = []
    for e in list(ship.ents):
        if not is_ammo_turret(e["name"]) or e["u"] + e["w"] / 2 > 0:
            continue
        u, v, w, h = e["u"], e["v"], e["w"], e["h"]
        cands = []
        for (ins, vec) in ([((u + k, v + h), (0, 1)) for k in range(w)] + [((u + k, v - 1), (0, -1)) for k in range(w)] +
                           [((u + w, v + k), (1, 0)) for k in range(h)] + [((u - 1, v + k), (-1, 0)) for k in range(h)]):
            pick = (ins[0] + vec[0], ins[1] + vec[1])
            if free_left(ship, ins) and free_left(ship, pick):
                cands.append((-(ship.dist.get(pick, 0)) - (0.5 if vec == (0, 1) else 0), ins, pick, vec))
        if not cands:
            continue
        cands.sort()
        _, ins, pick, vec = cands[0]
        if ship.put("fast-inserter", ins[0], ins[1], VEC_DIR[vec]):  # Richtung = Abholseite
            pickups.append(pick)
            ship.feed_ins[pick] = ins
    return pickups


def ammo_factory(ship, rng, ammo_recipe):
    """Munitionsstraße (3 breit) von einer Außenkante nach innen: Sammler → Brecher → (Ofen →) Assembler → Band.
    Waagerecht von der linken Kante oder senkrecht vom Bug/von der Seite. Startfeld des Bandes oder None."""
    full = [("asteroid-collector", None), ("crusher", "metallic-asteroid-crushing"), ("electric-furnace", None),
            ("assembling-machine-3", ammo_recipe)]
    short = [("asteroid-collector", None), ("crusher", "metallic-asteroid-crushing"),
             ("assembling-machine-3", ammo_recipe)]
    for chain in (full, short):
        cands = []
        for axis in ("h", "v"):
            step = (1, 0) if axis == "h" else (0, 1)      # Richtung der Straße (nach innen)
            ins_dir = WEST if axis == "h" else NORTH        # Greifarm holt von der Seite davor
            parts, length = [], 0
            for name, rec in chain:
                d = NORTH if (name != "crusher" or axis == "h") else EAST
                w, h = ship.size(name, d)
                parts.append((name, d, w, h, rec, length))
                length += (w if axis == "h" else h) + 1     # + Greifarm dahinter
            for u in range(ship.u0, 0):
                for v in range(ship.v0, ship.v1 - ENGINE_ROWS):
                    # Sammler (erstes Teil) muss nach außen frei sein: links (waagerecht) oder oben/links (senkrecht)
                    if axis == "h":
                        if any((u - 1, v + k) in ship.tiles for k in range(3)):
                            continue
                        coll_dir = WEST
                    else:
                        if all((u + k, v - 1) not in ship.tiles for k in range(3)):
                            coll_dir = NORTH
                        elif all((u - 1, v + k) not in ship.tiles for k in range(3)):
                            coll_dir = WEST
                        else:
                            continue
                    end = (u + length, v + 1) if axis == "h" else (u + 1, v + length)
                    if end[0] > -1:
                        continue
                    cells = []
                    for name, d, w, h, rec, off in parts:
                        a, b = (u + off, v) if axis == "h" else (u, v + off)
                        cells += [(a + i, b + j) for i in range(w) for j in range(h)]
                        cells.append((a + w, v + 1) if axis == "h" else (u + 1, b + h))  # Greifarm
                    cells.append(end)
                    if all(free_left(ship, c) for c in cells):
                        cands.append((abs(v - 3) * 0.3 + rng.random() * 3, axis, u, v, coll_dir, parts, end, ins_dir, step))
        if cands:
            break
    if not cands:
        return None
    cands.sort(key=lambda c: c[0])
    _, axis, u, v, coll_dir, parts, end, ins_dir, step = cands[0]
    for name, d, w, h, rec, off in parts:
        a, b = (u + off, v) if axis == "h" else (u, v + off)
        if name == "asteroid-collector":
            d = coll_dir
        ship.put(name, a, b, d)
        if rec:
            ship.recipes.append((a + w / 2, b + h / 2, rec))
            ship.recipes.append((-a - w / 2, b + h / 2, rec))
        ins = (a + w, v + 1) if axis == "h" else (u + 1, b + h)
        ship.put("fast-inserter", ins[0], ins[1], ins_dir)
    return end


# Charakter-Gruppen: (Name, Teile [(gebäude, du, dv, richtung)], Ziel "bug"/"mitte"/"heck", ab Stufe, braucht Kraftwerk)
CLUSTERS = {
    "bruecke":    ([("radar", 0, 0, NORTH), ("small-lamp", 3, 0, NORTH), ("display-panel", 3, 1, NORTH),
                    ("small-lamp", 3, 2, NORTH)], "bug", 1, False),
    "signal":     ([("small-lamp", 0, 0, NORTH), ("display-panel", 0, 1, NORTH), ("small-lamp", 0, 2, NORTH)],
                   "bug", 1, False),
    "drohnendeck": ([("roboport", 0, 0, NORTH), ("storage-chest", 4, 0, NORTH), ("storage-chest", 4, 1, NORTH),
                     ("passive-provider-chest", 4, 2, NORTH), ("passive-provider-chest", 4, 3, NORTH)], "mitte", 1, False),
    # 2026-12-07 (User: „warum so viele Kisten?“): 3 statt 7 Kisten je Seite – Kisten tragen im Wrack Beute
    "munitionslager": ([("steel-chest", 0, 0, NORTH), ("steel-chest", 2, 0, NORTH), ("fast-inserter", 1, 0, EAST),
                        ("fast-inserter", 1, 1, NORTH), ("steel-chest", 1, 2, NORTH)], "mitte", 1, False),
    "waffenschmiede": ([("foundry", 0, 0, NORTH), ("fast-inserter", 5, 2, WEST), ("assembling-machine-3", 6, 1, NORTH)],
                       "mitte", 3, True),
    "railgunwerk": ([("electromagnetic-plant", 0, 0, NORTH), ("fast-inserter", 4, 2, WEST),
                     ("cryogenic-plant", 5, 0, NORTH)], "mitte", 4, True),
    "energiebank": ([("accumulator", 2 * i, 2 * j, NORTH) for i in range(3) for j in range(2)], "heck", 2, False),
    "forschung":   ([("lab", 0, 0, NORTH), ("beacon", 3, 0, NORTH), ("lab", 6, 0, NORTH)], "mitte", 3, True),
    "aufbereitung": ([("centrifuge", 0, 0, NORTH), ("fast-inserter", 3, 1, WEST), ("steel-chest", 4, 1, NORTH),
                      ("centrifuge", 5, 0, NORTH)], "heck", 3, True),
    "brutkammer":  ([("biochamber", 0, 0, NORTH), ("biochamber", 3, 0, NORTH), ("fast-inserter", 1, 3, NORTH),
                     ("steel-chest", 1, 4, NORTH)], "mitte", 3, True),
    "recycling":   ([("recycler", 0, 0, NORTH), ("fast-inserter", 2, 1, WEST), ("steel-chest", 3, 1, NORTH)],
                    "heck", 2, False),
    # Mehr Vielfalt (2026-12-05)
    "schaltraum":  ([("arithmetic-combinator", 0, 0, NORTH), ("decider-combinator", 1, 0, NORTH),
                     ("selector-combinator", 2, 0, NORTH), ("constant-combinator", 3, 0, NORTH),
                     ("constant-combinator", 3, 1, NORTH), ("power-switch", 4, 0, NORTH),
                     ("programmable-speaker", 0, 2, NORTH), ("small-lamp", 1, 2, NORTH)], "bug", 1, False),
    "werkstatt":   ([("assembling-machine-2", 0, 0, NORTH), ("inserter", 3, 1, EAST), ("iron-chest", 4, 1, NORTH),
                     ("long-handed-inserter", 5, 1, EAST), ("assembling-machine-1", 7, 0, NORTH)], "mitte", 1, True),
    "schmelze":    ([("electric-furnace", 0, 0, NORTH), ("bulk-inserter", 3, 1, EAST), ("steel-chest", 4, 1, NORTH),
                     ("bulk-inserter", 5, 1, EAST), ("electric-furnace", 6, 0, NORTH)], "heck", 2, True),
    "nachschub":   ([("requester-chest", 0, 0, NORTH), ("buffer-chest", 1, 0, NORTH),
                     ("active-provider-chest", 2, 0, NORTH), ("stack-inserter", 0, 1, SOUTH),
                     ("bulk-inserter", 2, 1, SOUTH), ("iron-chest", 0, 2, NORTH), ("iron-chest", 1, 2, NORTH),
                     ("steel-chest", 2, 2, NORTH)], "mitte", 2, False),
    "werft":       ([("assembling-machine-3", 0, 0, NORTH), ("stack-inserter", 3, 1, EAST),
                     ("requester-chest", 4, 1, NORTH), ("stack-inserter", 5, 1, EAST),
                     ("assembling-machine-3", 6, 0, NORTH)], "mitte", 3, True),
}
# Decks, die nur ihre Rolle bekommt (specialgen.py: Frachtraum, Koloniedeck …), nie als Zufalls-Extra
ROLE_ONLY = set()
# Kennzeichen je Rolle (zuerst gesetzt), dazu 1–2 zufällige weitere nach Stufe
ROLE_CLUSTERS = {
    "jaeger": ["munitionslager", "bruecke"], "belagerer": ["waffenschmiede", "munitionslager"],
    "traeger": ["drohnendeck", "brutkammer"], "festung": ["energiebank", "munitionslager"],
    "laser": ["energiebank", "forschung"], "railgun": ["railgunwerk", "energiebank"],
}
CLUSTER_DE = {"bruecke": "Kommandobrücke", "drohnendeck": "Drohnendeck", "munitionslager": "Munitionslager",
              "waffenschmiede": "Waffenschmiede", "railgunwerk": "Railgun-Werk", "energiebank": "Energiebank",
              "forschung": "Forschungsdeck", "aufbereitung": "Uran-Aufbereitung", "brutkammer": "Brutkammer",
              "recycling": "Recycling", "schaltraum": "Schaltraum", "werkstatt": "Werkstatt", "schmelze": "Schmelze",
              "nachschub": "Nachschub", "werft": "Werft"}


def place_cluster(ship, rng, key):
    parts, where, _, _ = CLUSTERS[key]
    if where == "bug":
        target = (-4, ship.v0 + 6)
    elif where == "heck":
        target = (-6, ship.v1 - ENGINE_ROWS - 4)
    else:
        target = (-7, 0)
    dims = [(n, du, dv, d) + ship.size(n, d) for n, du, dv, d in parts]
    W = max(du + w for _, du, _, _, w, _ in dims)
    cands = []
    for u in range(ship.u0, 0):
        if u + W > 0:
            continue
        for v in range(ship.v0, ship.v1 + 1):
            if all(ship.free(u + du, v + dv, w, h) and ship.min_dist(u + du, v + dv, w, h) >= 2 and
                   not any(c in ship.reserved_free for c in ship.foot(u + du, v + dv, w, h))
                   for _, du, dv, _, w, h in dims):
                cands.append(((u + W / 2 - target[0]) ** 2 + (v - target[1]) ** 2 + rng.random() * 6, u, v))
    if not cands:
        return False
    _, u, v = min(cands)
    for n, du, dv, d, w, h in dims:
        ship.put(n, u + du, v + dv, d)
    return True


def place_character(ship, rng, role, t, has_plant):
    """Kennzeichen-Gruppen der Rolle + zufällige weitere; gibt die gesetzten Gruppen zurück."""
    wanted = list(ROLE_CLUSTERS.get(role, []))
    if "bruecke" not in wanted:
        wanted.append("bruecke")
    extra = [k for k in CLUSTERS if k not in wanted and k not in ("signal", "bruecke") and k not in ROLE_ONLY]
    rng.shuffle(extra)
    wanted += extra[:2 + t // 2]  # mehr Gruppen je Schiff (Vielfalt, 2026-12-05)
    if not has_plant:  # Solar-Schiffe: nur sparsame Gruppen (Brücke ohne Radar)
        wanted = ["signal" if k == "bruecke" else k for k in wanted]
        wanted = [k for k in wanted if sum(DRAIN.get(n, 0) for n, *_ in CLUSTERS[k][0]) <= 120]
    done = []
    for key in wanted:
        _, _, min_t, needs_plant = CLUSTERS[key]
        if t < min_t or (needs_plant and not has_plant):
            continue
        if place_cluster(ship, rng, key):
            done.append(key)
    return done


def hub_feeder(ship, target):
    """Greifarm am Hub oder an einer Frachtbucht (linke Seite), legt aufs Band. Startfeld oder None."""
    store = {c for c, i in ship.occ.items() if i == -1 or (i >= 0 and ship.ents[i]["name"] == "cargo-bay")}
    cands = []
    for (su, sv) in store:
        for vec in DIR_VEC.values():
            ins = (su - vec[0], sv - vec[1])
            drop = (ins[0] - vec[0], ins[1] - vec[1])
            if ins in store or not free_left(ship, ins) or not free_left(ship, drop):
                continue
            cands.append((math.dist(drop, target), ins, drop, vec))
    if not cands:
        return None
    cands.sort()
    _, ins, drop, vec = cands[0]
    ship.put("fast-inserter", ins[0], ins[1], VEC_DIR[vec])
    return drop


def bfs_path(ship, start, goal, extra_ok=()):
    prev, q = {start: None}, deque([start])
    while q:
        c = q.popleft()
        if c == goal:
            break
        for n in neighbours4(*c):
            if n not in prev and (free_left(ship, n) or n in extra_ok):
                prev[n] = c
                q.append(n)
    if goal not in prev:
        return None
    path, c = [], goal
    while c is not None:
        path.append(c)
        c = prev[c]
    return path[::-1]


def lay_belt(ship, start, pickups):
    """Ein Band vom Start an möglichst vielen Abholfeldern vorbei (nächstes zuerst). Menge der erreichten Felder."""
    if start is None or not free_left(ship, start):
        return set()
    route, left, cur, fed = [start], set(pickups), start, set()
    left.discard(start)
    if start in pickups:
        fed.add(start)
    taken = {start}
    while left:
        best = None
        for goal in sorted(left):
            # Weg darf keine schon gelegten Bandfelder kreuzen
            saved = [c for c in taken if c != cur]
            for c in saved:
                ship.reserved_free.add(c)
            path = bfs_path(ship, cur, goal, extra_ok=(cur,))
            for c in saved:
                ship.reserved_free.discard(c)
            if path and (best is None or len(path) < len(best)):
                best = path
        if not best:
            break
        for c in best[1:]:
            route.append(c)
            taken.add(c)
            if c in left:
                left.discard(c)
                fed.add(c)
        cur = best[-1]
    # Bänder setzen: Richtung zum nächsten Feld, das letzte läuft geradeaus weiter
    for i, c in enumerate(route):
        if i + 1 < len(route):
            nxt = route[i + 1]
            vec = (nxt[0] - c[0], nxt[1] - c[1])
        elif i > 0:
            vec = (c[0] - route[i - 1][0], c[1] - route[i - 1][1])
        else:
            vec = (0, -1)
        ship.put("express-transport-belt", c[0], c[1], VEC_DIR[vec])
    return fed


def main_ammo(ship):
    """Rezept der Munitionsstraße nach den häufigsten Munitionsgeschützen."""
    rockets = sum(1 for e in ship.ents if "rocket" in e["name"] or "cannon" in e["name"])
    guns = sum(1 for e in ship.ents if is_ammo_turret(e["name"])) - rockets
    return "rocket" if rockets > guns else "firearm-magazine"


# ---------------------------------------------------------------------------------------------------------------
# Pruefung

def validate(ship):
    errs = []
    seen = {}
    for i, e in enumerate(ship.ents):
        for c in ship.foot(e["u"], e["v"], e["w"], e["h"]):
            if c not in ship.tiles:
                errs.append(f"{e['name']} ausserhalb Fundament bei {c}")
            if -4 <= c[0] < 4 and -4 <= c[1] < 4:
                errs.append(f"{e['name']} auf dem Hub bei {c}")
            if c in seen:
                errs.append(f"{e['name']} ueberlappt {ship.ents[seen[c]]['name']} bei {c}")
            seen[c] = i
        if e["name"] == "thruster":
            if any((e["u"] + k, e["v"] + e["h"]) in ship.tiles for k in range(e["w"])):
                errs.append("Triebwerk nicht frei nach hinten")
    poles = [e for e in ship.ents if e["name"] in POLES]
    for e in ship.ents:
        if ENT[e["name"]][2] and e["name"] not in POLES and not any(covers(p, e) for p in poles):
            errs.append(f"{e['name']} ohne Strom bei {e['u']},{e['v']}")
    if poles:
        wire = min(POLES[p["name"]][1] for p in poles)
        if len(components(poles, wire)) > 1:
            errs.append("Stromnetz nicht zusammenhaengend")
    if not any(e["name"] in TURRETS or e["name"] == "nh-hangar" for e in ship.ents):
        errs.append("keine Waffe und kein Hangar (waere sofort besiegt)")
    # Spiegelgleich?
    key = sorted((e["name"], center(e)) for e in ship.ents)
    mkey = sorted((e["name"], (-center(e)[0], center(e)[1])) for e in ship.ents)
    if key != mkey:
        errs.append("nicht spiegelgleich")
    return errs


# ---------------------------------------------------------------------------------------------------------------
# Ein Schiff

FAILS = {}  # Diagnose: Zeile in generate() → Anzahl verworfener Versuche


def generate(cls, shape, role, seed, theme="vanilla"):
    c = CLASSES[cls]
    rng = random.Random(seed)
    for attempt in range(25):
        L = rng.randint(*c["L"]) + 2  # +2 Blöcke: die Triebwerkssektion (4 Blöcke) ersetzt das alte spitze Heck
        HW = rng.randint(*c["HW"])
        if shape == "katamaran" and HW < 5:
            HW = 5
        t = c["tier"]
        eng = ENGINES[cls]
        plant = c.get("power")
        tiles, power_v = make_hull2(rng, shape, L, HW, eng, plant)
        ship = Ship(tiles)
        if place_engines(ship, eng) < eng:
            FAILS[sys._getframe().f_lineno] = FAILS.get(sys._getframe().f_lineno, 0) + 1
            continue
        plant = c.get("power")
        if plant and not place_power(ship, rng, plant[0], plant[1], plant[1] if attempt < 15 else plant[2],
                                     target_v=power_v):
            FAILS[sys._getframe().f_lineno] = FAILS.get(sys._getframe().f_lineno, 0) + 1
            continue
        place_cargo_bays(ship, rng, rng.randint(0, min(4, t)))
        reserve_walls(ship, ARMOR[role] if t >= 2 or role == "festung" else 0)
        # Schilde ab der Korvette (User, 2026-12-03: „mehr Schilde ab allen Stufen nach Scout“) – zuerst, solange der
        # Rumpf frei ist (User, 2026-12-05: „Schilde sollen das ganze Schiff bedecken“): Grund-Paare über die Länge,
        # dann gierig weitere, bis jedes Feld unter einer Blase liegt; sonst neuer Grundriss.
        if t >= 2:
            first = SHIELD_BY_TIER[t] if rng.random() < 0.6 else "nh-shield-generator"
            if not cover_shields(ship, rng, first=first):
                FAILS[sys._getframe().f_lineno] = FAILS.get(sys._getframe().f_lineno, 0) + 1
                continue
        goal = dps_target(cls, role, rng)
        want = archetype_loadout(loadout(cls, role, rng), t, rng, theme, role, goal,
                                 CLASS_AREA_SLACK.get(cls, AREA_SLACK))
        for name in TURRETS:
            place_turrets(ship, rng, name, want.get(name, 0), role)
        if cls in CLASS_AREA_SLACK:
            top_up(ship, rng, theme, role, t, want, goal)
        # Munitionsversorgung: Greifarm je Geschütz, Band von der Munitionsstraße (ab Fregatte, wenn Platz) oder vom Hub
        pickups = turret_feeds(ship)
        if pickups:
            cu = sum(p[0] for p in pickups) / len(pickups)
            cv = sum(p[1] for p in pickups) / len(pickups)
            start = ammo_factory(ship, rng, main_ammo(ship)) if t >= 3 or rng.random() < 0.3 else None
            if start is None:
                start = hub_feeder(ship, (cu, cv))
            fed = lay_belt(ship, start, pickups)
            # nicht erreichte Geschütze: bis zu zwei weitere Bänder aus Hub/Frachtbucht
            for _ in range(2):
                rest = [p for p in pickups if p not in fed and free_left(ship, p)]
                if not rest:
                    break
                cu = sum(p[0] for p in rest) / len(rest)
                cv = sum(p[1] for p in rest) / len(rest)
                more = lay_belt(ship, hub_feeder(ship, (cu, cv)), rest)
                if not more:
                    break
                fed |= more
            # Greifarme ohne Band wieder weg
            ship.remove_at([ship.feed_ins[p] for p in pickups if p not in fed])
            fed = len(fed)
            if fed < len(pickups) * 0.6 and attempt < 18:
                FAILS[sys._getframe().f_lineno] = FAILS.get(sys._getframe().f_lineno, 0) + 1
                continue  # Band erreicht zu wenige Geschütze: neuer Grundriss
        if want["nh-hangar"]:
            place_interior(ship, rng, "nh-hangar", (want["nh-hangar"] + 1) // 2, (0, 8), min_d=2)
        # Kasernen (User 2026-12-10: „mehr Gegnerschiffe mit Kasernen, um mehr zu entern“): Paare nach Klasse und Rolle;
        # jede stehende Kaserne bringt im Kampf mehr Enterer (Mod config.BOARDING_PER_BARRACKS). Nicht der Wanderer.
        n_bar = barracks_pairs(cls, role, t)
        if n_bar:
            place_interior(ship, rng, "nh-barracks", n_bar, (0, 6), min_d=2)
        if t >= 3:
            place_turrets(ship, rng, "repair-turret", 2, role, front_bias=0.0, max_md=5)
        if t >= 2:
            place_interior(ship, rng, "nh-shield-battery", SHIELD_BATTERIES[t], (0, 4), min_d=3)
            if t >= 4:
                place_interior(ship, rng, "nh-shield-capacitor", 1, (0, 8), min_d=3)
            # Wanderer (fester Entwurf, User 2026-12-08): Akkus erst im overdrive (specialgen), sonst verschiebt der
            # Zufall hier alles Spätere
            if cls != "wanderer" and not ensure_shield_supply(ship, rng):
                FAILS[sys._getframe().f_lineno] = FAILS.get(sys._getframe().f_lineno, 0) + 1
                continue  # kein Platz für genug Schild-Akkus: neuer Grundriss
        if t >= 2:
            place_collectors(ship, rng, rng.randint(0, 2))
        ship.character = place_character(ship, rng, role, t, bool(plant))
        # wenig Deko: die Fabrik ist jetzt echt (Munitionsstraße, Triebwerks-Versorgung). Keine Kisten und Kombinatoren
        # mehr (User 2026-12-07: „warum so viele Kisten?“ – 1×1-Deko füllte die Fläche mit ~50 leeren Kisten); Kisten
        # gibt es nur noch in den Gruppen (Munitionslager, Nachschub …), im Wrack tragen sie Beute (scripts/wrecks.lua).
        place_deco(ship, rng, {"festung": 0.05, "traeger": 0.08}.get(role, 0.06) + 0.01 * t,
                   ["storage-tank", "cargo-bay"] +
                   (["radar", "assembling-machine-3", "assembling-machine-2", "electric-furnace"] if plant else []),
                   radar=bool(plant))
        demand = sum(DRAIN.get(e["name"], 0) for e in ship.ents)
        rear = (0, ship.v1 - 6)
        if not plant:
            n_solar = max(1, math.ceil(demand * 1.2 / SOLAR_KW / 2))
            got = place_interior(ship, rng, "solar-panel", n_solar, rear, min_d=1)
            if got < n_solar:
                FAILS[sys._getframe().f_lineno] = FAILS.get(sys._getframe().f_lineno, 0) + 1
                continue
        place_interior(ship, rng, "accumulator", max(1, t // 2 + (1 if role == "laser" else 0)), rear, min_d=2)
        if not place_poles(ship, rng, c["pole"]):
            FAILS[sys._getframe().f_lineno] = FAILS.get(sys._getframe().f_lineno, 0) + 1
            continue
        place_walls(ship)
        errs = validate(ship)
        n_weapons = sum(1 for e in ship.ents if e["name"] in TURRETS)
        if errs or n_weapons < 2:
            FAILS[sys._getframe().f_lineno] = FAILS.get(sys._getframe().f_lineno, 0) + 1
            continue
        tier_parts(ship, t)
        return ship, attempt
    return None, None


# Bänder, Greifarme und Kisten nach Schiffsstufe (User, 2026-12-05: „mehr verschiedene Gebäude“): kleine Schiffe gelb,
# große Turbo – sieht unterschiedlich aus und gibt beim Bergen passendere Teile. Gleiche Größe, nach validate().
TIER_PARTS = {
    "express-transport-belt": {1: "transport-belt", 2: "fast-transport-belt", 3: "express-transport-belt",
                               4: "turbo-transport-belt", 5: "turbo-transport-belt", 6: "turbo-transport-belt",
                               7: "turbo-transport-belt"},
    "fast-inserter": {4: "bulk-inserter", 5: "stack-inserter", 6: "stack-inserter", 7: "stack-inserter"},
    "steel-chest": {1: "iron-chest"},
}


def tier_parts(ship, t):
    for e in ship.ents:
        alt = TIER_PARTS.get(e["name"], {}).get(t)
        if alt:
            e["name"] = alt


def ship_stats(ship):
    st = {}
    for e in ship.ents:
        st[e["name"]] = st.get(e["name"], 0) + 1
    return st


def tile_rows(ship):
    u0, v0, u1, v1 = bounds(ship.tiles)
    rows = []
    for v in range(v0, v1 + 1):
        rows.append("".join("#" if (u, v) in ship.tiles else "." for u in range(u0, u1 + 1)))
    return {"u0": u0, "v0": v0, "rows": rows}


def lua_entities(ship):
    out = []
    for e in ship.ents:
        cu, cv = center(e)
        ent = {"name": e["name"], "u": cu, "v": cv, "direction": e["dir"]}
        if e["name"] in ALT:
            ent["alt"] = ALT[e["name"]]
        if e["name"] in MOD_NAMES:
            ent["mod"] = True  # Gebaeude einer optionalen Mod: beim Bau script_raised_built, damit die Mod es kennt
        out.append(ent)
    return out


def lua_recipes(ship):
    """Rezepte als "u,v,rezept" (Mitte des Gebaeudes, wie in ents); ships.build setzt sie nach dem Bau."""
    return [f"{lua_value(float(u))},{lua_value(float(v))},{r}" for u, v, r in getattr(ship, "recipes", [])]


def blueprint_string(key, ship):
    recipes = {(u, v): r for u, v, r in getattr(ship, "recipes", [])}
    ents = []
    for i, e in enumerate(lua_entities(ship), 1):
        # Blaupause zum Ansehen: Grundspiel-Ersatz, damit sie auch ohne die Mods importiert (ohne Ersatz: weglassen)
        if e.get("mod") and not e.get("alt"):
            continue
        b = {"entity_number": i, "name": e.get("alt", e["name"]), "position": {"x": e["u"], "y": e["v"]}}
        rec = recipes.get((e["u"], e["v"]))
        if rec:
            b["recipe"] = rec
        if e["direction"]:
            b["direction"] = e["direction"]
        ents.append(b)
    tiles = [{"name": "space-platform-foundation", "position": {"x": u, "y": v}} for u, v in sorted(ship.tiles)]
    bp = {"blueprint": {"item": "blueprint", "label": key,
                        "icons": [{"signal": {"name": "gun-turret"}, "index": 1}],
                        "entities": ents, "tiles": tiles,
                        "version": (2 << 48) | (1 << 32) | (25 << 16)}}
    raw = json.dumps(bp, separators=(",", ":")).encode()
    return "0" + base64.b64encode(zlib.compress(raw, 9)).decode()


# ---------------------------------------------------------------------------------------------------------------
# Lua-Ausgabe

def lua_value(x, indent=""):
    if isinstance(x, bool):
        return "true" if x else "false"
    if isinstance(x, (int, float)):
        if isinstance(x, float) and x.is_integer():
            return str(int(x))
        return repr(x)
    if isinstance(x, str):
        return '"' + x.replace("\\", "\\\\").replace('"', '\\"') + '"'
    if isinstance(x, list):
        if all(isinstance(i, str) for i in x):
            inner = (",\n" + indent + "  ").join(lua_value(i) for i in x)
            return "{\n" + indent + "  " + inner + "\n" + indent + "}"
        return "{" + ", ".join(lua_value(i, indent + "  ") for i in x) + "}"
    if isinstance(x, dict):
        parts = []
        for k, v in x.items():
            key = k if k.isidentifier() else "[" + lua_value(k) + "]"
            parts.append(f"{key} = {lua_value(v, indent + '  ')}")
        return "{" + ", ".join(parts) + "}"
    raise TypeError(type(x))


def combat_fields(cls, role, ship):
    c = CLASSES[cls]
    t = c["tier"]
    hangars = ship.count("nh-hangar")
    boarding = {"every": max(10, 30 - 3 * t) * 60, "drones": (1 + t) if hangars else 0, "soldiers": 1 + t // 2}
    if role == "traeger":
        boarding["every"] = max(8, boarding["every"] // 60 - 6) * 60
        boarding["drones"] += 2 * hangars
    if role == "belagerer":
        boarding["soldiers"] += 1
    loot = [{"name": "steel-plate", "count": 40 * t}, {"name": "advanced-circuit", "count": 15 * t}]
    if role == "belagerer":
        loot.append({"name": "nh-breaker-shell", "count": 10 * t})
    if t >= 3:
        loot.append({"name": "processing-unit", "count": 8 * (t - 2)})
    if t >= 5:
        loot.append({"name": "low-density-structure", "count": 20})
    return {"attacker": True, "duration": c["minutes"] * 3600, "fire_rate": c["fire"],
            "boarding": boarding, "loot": loot}


def pack_entities(ents):
    """Gebaeude als ein String (spart Speicher und Ladezeit bei Hunderten Entwuerfen, config.unpack entpackt):
    Eintraege mit ';' getrennt, Felder mit ',': name,u,v,richtung[,alt[,m]] (m = Gebaeude einer optionalen Mod)."""
    out = []
    for e in ents:
        f = [e["name"], lua_value(e["u"]), lua_value(e["v"]), str(e["direction"])]
        if e.get("alt") or e.get("mod"):
            f.append(e.get("alt") or "")
        if e.get("mod"):
            f.append("m")
        out.append(",".join(f))
    return ";".join(out)


def write_lua(path, designs, seed):
    lines = ["-- Von tools/shipgen/shipgen.py erzeugt (--seed %d). Nicht von Hand aendern, neu erzeugen." % seed,
             "-- tile_rows: rows[i] Zeichen j = Kachel (u0 + j - 1, v0 + i - 1), '#' = Fundament.",
             "-- ents: gepackte Gebaeude (config.unpack): name,u,v,richtung[,alt[,m]] je Eintrag, ';' dazwischen;",
             "-- u/v = Mitte relativ zum Hub (0, 0), richtung = defines.direction.",
             "return {"]
    for key, e in designs.items():
        pub = {k: v for k, v in e.items() if not k.startswith("_")}
        lines.append(f"  [{lua_value(key)}] = {{")
        for k, v in pub.items():
            if k == "entities":
                packed = pack_entities(v)
                # Liste von Stuecken zu ~200 Zeichen (lesbare Zeilen; kein langer ..-Ausdruck, der stoesst an
                # Lua-Registergrenzen), config.unpack verbindet sie mit table.concat
                chunks = [packed[i:i + 200] for i in range(0, len(packed), 200)] or [""]
                lines.append("    ents = {\n" + ",\n".join("      " + lua_value(c) for c in chunks) + "\n    },")
            elif k == "tile_rows":
                rows = ",\n".join("        " + lua_value(r) for r in v["rows"])
                lines.append(f"    tile_rows = {{u0 = {v['u0']}, v0 = {v['v0']}, rows = {{\n{rows}\n      }}}},")
            else:
                lines.append(f"    {k} = {lua_value(v, '    ')},")
        lines.append("  },")
    lines.append("}")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


def write_locale(designs):
    """locale/<de|en>/ship-designs.cfg, Abschnitt [nomad-hive-ship]: <entwurf>=<Titel> (Mod nimmt das zuerst)."""
    for lang, field in (("de", "title"), ("en", "_title_en")):
        path = os.path.join(MOD, "locale", lang, "ship-designs.cfg")
        lines = ["; Von tools/shipgen/shipgen.py erzeugt. Nicht von Hand aendern.", "[nomad-hive-ship]"]
        lines += [f"{k}={v.get(field) or v['title']}" for k, v in designs.items()]
        # Missionen: Name und Lagebericht je Basis (Mod: Meldung beim Öffnen, Missions-Fenster)
        lines.append("[nomad-hive-mission]")
        lines += [f"{k}={v['_mission'][lang][0]}" for k, v in designs.items() if v.get("_mission")]
        lines.append("[nomad-hive-mission-text]")
        lines += [f"{k}={v['_mission'][lang][1]}" for k, v in designs.items() if v.get("_mission")]
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(lines) + "\n")


def replace_classes(classes, designs):
    """Nur die Entwürfe dieser Klassen in ship-designs.lua und Locale austauschen, alles andere bleibt."""
    import mothergen
    drop = tuple(k + "-" for k in classes)
    p = os.path.join(MOD, "scripts", "ship-designs.lua")
    text = mothergen.replace_entries(open(p, encoding="utf-8").read(), lambda k: k.startswith(drop),
                                     mothergen.lua_entries(designs))
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    for lang, field in (("de", "title"), ("en", "_title_en")):
        p = os.path.join(MOD, "locale", lang, "ship-designs.cfg")
        lines = [ln for ln in open(p, encoding="utf-8").read().split("\n") if not ln.startswith(drop)]
        i = lines.index("[nomad-hive-ship]") + 1
        lines[i:i] = [f"{k}={v[field]}" for k, v in designs.items()]
        with open(p, "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(lines))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--only", default="", help="nur diese Klassen (battleship,dreadnought) neu bauen und eintragen")
    args = ap.parse_args()
    only = [k for k in args.only.split(",") if k]
    assert all(CLASSES[k]["tier"] > 5 for k in only), "--only geht nur mit Klassen mit eigener Zufallsquelle"
    master = random.Random(args.seed)
    designs, report = {}, []
    import basegen
    for cls, c in CLASSES.items():
        if cls not in ROLES_BY_CLASS or (only and cls not in only):
            continue
        roles = ROLES_BY_CLASS[cls]
        shapes = list(SHAPES)
        if cls == "scout":
            shapes.remove("katamaran")
        n, idx, fails = 0, 0, 0
        # Klassen über dem Kreuzer (2026-12-07) mit eigener Zufallsquelle: alle älteren Entwürfe bleiben gleich
        rng_cls = master if c["tier"] <= 5 else random.Random(args.seed * 1000 + c["tier"])
        while n < c["count"] and fails < 150:
            role = roles[idx % len(roles)]
            shape = shapes[(idx * 7 + idx // len(roles)) % len(shapes)]
            idx += 1
            seed = rng_cls.randrange(1 << 30)
            theme = choose_arche(role, c["tier"], rng_cls)
            ship, attempts = generate(cls, shape, role, seed, theme)
            if not ship:
                fails += 1
                report.append(f"FEHLER {cls} {shape} {role} seed={seed}")
                continue
            n += 1
            key = f"{cls}-{shape}-{role}-{n:02d}"
            title = f"{c['title']} {SHAPES[shape]} ({ROLES[role]}, {ARCHE_DE[theme]}) {n}"
            title_en = f"{CLASSES_EN[cls]} {SHAPES_EN[shape]} ({ROLES_EN[role]}, {ARCHE_EN[theme]}) {n}"
            entry = {"_title_en": title_en, "_theme": theme, "title": title, "class": cls, "tier": c["tier"], "role": role, "shape": shape, "seed": seed}
            entry.update(combat_fields(cls, role, ship))
            entry["tile_rows"] = tile_rows(ship)
            entry["entities"] = lua_entities(ship)
            entry["recipes"] = lua_recipes(ship)
            entry["_groups"] = getattr(ship, "character", [])
            designs[key] = entry
            u0, v0, u1, v1 = bounds(ship.tiles)
            report.append(f"ok {key:36s} {u1 - u0 + 1:3d}x{v1 - v0 + 1:<3d} Kacheln={len(ship.tiles):5d} "
                          f"Gebaeude={len(ship.ents):4d} Versuche={attempts + 1}")
            entry["_stats"] = ship_stats(ship)
            entry["_size"] = [u1 - u0 + 1, v1 - v0 + 1]
            entry["_blueprint"] = blueprint_string(key, ship)
    if only:
        replace_classes(only, designs)
        print("\n".join(report))
        return
    # Wachstationen der Missionen: je Mission (Art x Planet) eine eigene, passend zur Art
    shapes = list(SHAPES)
    for i, m in enumerate(basegen.mission_plan()):
        key = f"mission-{m['type']}-{m['planet']}"
        t = basegen.MISSION_TYPES[m["type"]]
        role, arche = t["ship"]
        ship = None
        for k in range(24):
            shape = shapes[(i * 5 + 3 + k // 3) % len(shapes)]  # Form wechseln, wenn sie nicht passt
            seed = master.randrange(1 << 30)
            ship, attempts = generate("mission", shape, role, seed, arche)
            if ship:
                break
        if not ship:
            report.append(f"FEHLER {key} seed={seed}")
            continue
        entry = {"_title_en": f"Guard Station {m['code']}", "_theme": arche, "title": f"Wachstation {m['code']}",
                 "class": "mission", "tier": 3, "role": role, "shape": shape,
                 "mission": m["type"], "seed": seed}
        entry.update(combat_fields("mission", role, ship))
        entry["tile_rows"] = tile_rows(ship)
        entry["entities"] = lua_entities(ship)
        entry["recipes"] = lua_recipes(ship)
        entry["_groups"] = getattr(ship, "character", [])
        u0, v0, u1, v1 = bounds(ship.tiles)
        entry["_stats"] = ship_stats(ship)
        entry["_size"] = [u1 - u0 + 1, v1 - v0 + 1]
        entry["_blueprint"] = blueprint_string(key, ship)
        designs[key] = entry
        report.append(f"ok {key:36s} {u1 - u0 + 1:3d}x{v1 - v0 + 1:<3d} Kacheln={len(ship.tiles):5d} "
                      f"Gebaeude={len(ship.ents):4d} Versuche={attempts + 1}")
    # Wachstationen der weiteren Missions-Varianten (2026-12-07): eigener Zufall, ältere Entwürfe bleiben gleich
    rng_m = random.Random(args.seed * 1000 + 77)
    for i, m in enumerate(basegen.mission_plan_extra()):
        key = f"mission-{m['type']}-{m['planet']}-{m['variant']}"
        t = basegen.MISSION_TYPES[m["type"]]
        role, arche = t["ship"]
        ship = None
        for k in range(24):
            shape = shapes[(i * 3 + 1 + k // 3) % len(shapes)]
            seed = rng_m.randrange(1 << 30)
            ship, attempts = generate("mission", shape, role, seed, arche)
            if ship:
                break
        if not ship:
            report.append(f"FEHLER {key} seed={seed}")
            continue
        entry = {"_title_en": f"Guard Station {m['code']}", "_theme": arche, "title": f"Wachstation {m['code']}",
                 "class": "mission", "tier": 3, "role": role, "shape": shape,
                 "mission": m["type"], "seed": seed}
        entry.update(combat_fields("mission", role, ship))
        entry["tile_rows"] = tile_rows(ship)
        entry["entities"] = lua_entities(ship)
        entry["recipes"] = lua_recipes(ship)
        entry["_groups"] = getattr(ship, "character", [])
        u0, v0, u1, v1 = bounds(ship.tiles)
        entry["_stats"] = ship_stats(ship)
        entry["_size"] = [u1 - u0 + 1, v1 - v0 + 1]
        entry["_blueprint"] = blueprint_string(key, ship)
        designs[key] = entry
        report.append(f"ok {key:36s} {u1 - u0 + 1:3d}x{v1 - v0 + 1:<3d} Kacheln={len(ship.tiles):5d} "
                      f"Gebaeude={len(ship.ents):4d} Versuche={attempts + 1}")
    # Raumstationen (stationgen.py, User 2026-12-06: „eigenes Ding, nicht zusammengesteckte Schiffe“): Ring, Stern,
    # Spindel, Gitter mit Kapseln und Solarflügeln, eigener Zufall – die übrigen Entwürfe bleiben gleich.
    import stationgen
    stdesigns, strep = stationgen.build(args.seed)
    designs.update(stdesigns)
    report += strep
    # ERM-Festungen im All (User 2026-12-06): dieselben Bauformen aus Gebäuden der Rasse
    fsdesigns, fsrep = stationgen.build_factions(args.seed)
    designs.update(fsdesigns)
    report += fsrep
    # Sonder-Schiffe (Zivile, Haendler, Kopfgeldjaeger, Kolonie-/Landungsschiffe), eigener Zufall (specialgen.py)
    import specialgen
    sdesigns, srep = specialgen.build(args.seed)
    designs.update(sdesigns)
    report += srep
    # Fraktions-Schiffe (ERM: Zerg, Protoss, Rote Armee), eigener Zufall (Hive-Entwuerfe bleiben gleich)
    import factiongen
    fdesigns, frep = factiongen.build(args.seed)
    designs.update(fdesigns)
    report += frep
    write_lua(os.path.join(MOD, "scripts", "ship-designs.lua"), designs, args.seed)
    # Basen und Wachstums-Bauteile (basegen.py)
    bases, brep = basegen.build(master, set(designs))
    report += brep
    # Fraktions-Basen und -Lager (ERM), eigener Zufall
    import factionbases
    fbases, fbrep = factionbases.build(args.seed)
    bases.update(fbases)
    report += fbrep
    # Funde auf Hive-Plaetzen (Dorf, Absturzstelle, Lager, Schmuggler, Brutstaette), eigener Zufall (findgen.py)
    import findgen
    fdbases, fdrep = findgen.build(args.seed)
    bases.update(fdbases)
    report += fdrep
    # Dörfer und Städte (Siedlungen, docs/plan-siedlungen.md), eigener Zufall (settlementgen.py)
    import settlementgen
    stbases, strep = settlementgen.build(args.seed)
    bases.update(stbases)
    report += strep
    write_lua(os.path.join(MOD, "scripts", "base-designs.lua"), bases, args.seed)
    write_locale({**designs, **bases})
    designs = {**designs, **bases}
    os.makedirs(os.path.join(HERE, "out"), exist_ok=True)
    with open(os.path.join(HERE, "out", "designs.json"), "w", encoding="utf-8") as f:
        json.dump({"seed": args.seed, "ents": {k: list(v[:2]) for k, v in ENT.items()}, "designs": designs},
                  f, ensure_ascii=False)
    with open(os.path.join(HERE, "out", "blaupausen.txt"), "w", encoding="utf-8") as f:
        f.write("Hive-Schiffe als Blaupausen: Zeile kopieren, im Spiel Blaupause importieren (Strg+V im Bibliotheks-Fenster).\n\n")
        for k, v in designs.items():
            f.write(f"{k}  ({v['title']}, {v['_size'][0]}x{v['_size'][1]})\n{v['_blueprint']}\n\n")
    print("\n".join(report))
    n_ships = sum(1 for v in designs.values() if v.get("class") not in ("base", "module"))
    n_bases = sum(1 for v in designs.values() if v.get("class") == "base")
    n_missions = sum(1 for v in designs.values() if v.get("class") == "base" and v.get("role") == "mission")
    fails = sum(1 for r in report if r.startswith("FEHLER"))
    print(f"{n_ships} Schiffe, {n_bases} Basen (davon {n_missions} Missionen), Fehlversuche {fails}")


if __name__ == "__main__":
    main()
