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
    "boiler": (3, 2, False),
    "steam-engine": (3, 5, True),
    # Basen
    "nh-barracks": (4, 4, False),
    "nh-shield-generator": (3, 3, True),
    "nh-shield-battery": (2, 2, True),
    "nh-shield-capacitor": (3, 3, True),
    "nh-vehicle-depot": (6, 6, True),  # Fahrzeugdepot der Mod: spawnt Hive-Fahrzeuge 5 Felder suedlich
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
SHIELD_BY_TIER = {1: "shield-generators-generator", 2: "shield-generators-generator", 3: "shield-generators-generator-advanced",
                  4: "shield-generators-generator-elite", 5: "shield-generators-generator-ultimate"}
# Reihenfolge beim Setzen: grosse zuerst
TURRETS = (["railgun-turret", "tesla-turret"] + [n for n, (sz, _) in MOD_TURRETS.items() if sz[0] == 3] +
           ["rocket-turret", "nh-breaker-mortar", "laser-turret"] +
           [n for n, (sz, _) in MOD_TURRETS.items() if sz[0] == 2] + ["gun-turret"])
NORTH, EAST, SOUTH, WEST = 0, 4, 8, 12
FLUID_ENTS = {"storage-tank", "chemical-plant", "thruster"}  # Deko/Triebwerke mit Rohranschluessen
MIRROR_DIR = {NORTH: NORTH, SOUTH: SOUTH, EAST: WEST, WEST: EAST}

# Grob geschaetzter Stromverbrauch (kW) fuer die Solar-Auslegung; der Headless-Test prueft nach.
DRAIN = {"bob-laser-turret-2": 35, "bob-laser-turret-3": 40, "bob-laser-turret-4": 45, "bob-laser-turret-5": 50,
         "bob-plasma-turret-1": 80, "bob-plasma-turret-2": 90, "bob-plasma-turret-3": 100, "bob-plasma-turret-4": 110,
         "w93-plaser-turret2": 60, "w93-tlaser-turret2": 90, "w93-beam-turret2": 70, "nh-vehicle-depot": 500, "repair-turret": 100, "nh-shield-generator": 100, "w93-plaser-turret": 50, "w93-tlaser-turret": 80, "w93-beam-turret": 60, "laser-turret": 30, "tesla-turret": 60, "railgun-turret": 100, "asteroid-collector": 20, "crusher": 20,
         "assembling-machine-3": 15, "chemical-plant": 10, "radar": 300, "small-lamp": 5, "lab": 60,
         "electric-furnace": 180}
SOLAR_KW = 60

# ---------------------------------------------------------------------------------------------------------------
# Klassen und Rollen

CLASSES = {
    #             Laenge/Halbbreite in 2er-Bloecken, Stufe, Feuerrate, Dauer (min), Masttyp, Anzahl Entwuerfe
    "scout":     dict(L=(9, 11), HW=(4, 5), tier=1, fire=0.4, minutes=6, pole="medium-electric-pole", count=24,
                      title="Späher"),
    "corvette":  dict(L=(11, 14), HW=(5, 6), tier=2, fire=0.55, minutes=7, pole="medium-electric-pole", count=28,
                      title="Korvette"),
    "frigate":   dict(L=(14, 18), HW=(6, 8), tier=3, fire=0.7, minutes=8, pole="medium-electric-pole", count=32,
                      title="Fregatte", power=("kern", 1, 1)),
    "destroyer": dict(L=(18, 23), HW=(8, 10), tier=4, fire=0.85, minutes=9, pole="substation", count=34,
                      title="Zerstörer", power=("kern", 2, 1)),
    "cruiser":   dict(L=(23, 29), HW=(10, 12), tier=5, fire=1.0, minutes=10, pole="substation", count=32,
                      title="Kreuzer", power=("fusion", 2, 1)),
    # Wachstationen der Missionen (je Mission eine eigene, basegen.MISSIONS), nicht in der Angriffs-Leiter
    "mission":   dict(L=(13, 17), HW=(6, 7), tier=3, fire=0.65, minutes=8, pole="medium-electric-pole", count=0,
                      title="Wachstation", power=("kern", 1, 1)),
    # power = (Art, Modul-Paare gewuenscht, mindestens); ohne power: Solar + Akkus
}
SHAPES_EN = {"keil": "Wedge", "pfeil": "Arrow", "nadel": "Needle", "hammer": "Hammer", "katamaran": "Catamaran",
             "schwarm": "Swarm", "sichel": "Sickle", "gabel": "Fork", "kreuz": "Cross", "rochen": "Manta",
             "turm": "Tower"}
ROLES_EN = {"jaeger": "Hunter", "belagerer": "Besieger", "traeger": "Carrier", "festung": "Fortress",
            "laser": "Laser Boat", "railgun": "Railgun Boat"}
CLASSES_EN = {"scout": "Scout", "corvette": "Corvette", "frigate": "Frigate", "destroyer": "Destroyer",
              "cruiser": "Cruiser", "mission": "Guard Station"}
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
                   ("bob-gun-turret-3", 3), ("bob-gun-turret-4", 4), ("bob-gun-turret-5", 5)],
    "scharf":     [("bob-sniper-turret-1", 2), ("bob-sniper-turret-2", 3), ("bob-sniper-turret-3", 4),
                   ("w93-hmg-turret", 2), ("w93-hmg-turret2", 4)],
    "kanonen":    [("w93-lcannon-turret", 2), ("w93-lcannon-turret2", 3), ("w93-hcannon-turret", 3),
                   ("w93-hcannon-turret2", 4), ("w93-dcannon-turret", 4), ("w93-dcannon-turret2", 5)],
    "raketen":    [("rocket-turret", 2), ("w93-rocket-turret", 2), ("w93-rocket-turret2", 4)],
    "laser":      [("laser-turret", 2), ("w93-plaser-turret", 3), ("w93-plaser-turret2", 4), ("w93-tlaser-turret", 4),
                   ("w93-beam-turret", 4), ("tesla-turret", 4), ("w93-tlaser-turret2", 5), ("w93-beam-turret2", 5),
                   ("bob-laser-turret-2", 2), ("bob-laser-turret-3", 3), ("bob-laser-turret-4", 4), ("bob-laser-turret-5", 5),
                   ("bob-plasma-turret-1", 3), ("bob-plasma-turret-2", 4), ("bob-plasma-turret-3", 4), ("bob-plasma-turret-4", 5)],
    "artillerie": [("nh-breaker-mortar", 2), ("w93-hcannon-turret", 3), ("railgun-turret", 4)],
}
ARCHE_DE = {"scharf": "Scharfschützen", "sturm": "Sturm", "kanonen": "Kanonen", "raketen": "Raketen", "laser": "Laser", "artillerie": "Artillerie",
            "gemischt": "Gemischt"}
ARCHE_EN = {"scharf": "Snipers", "sturm": "Assault", "kanonen": "Cannons", "raketen": "Rockets", "laser": "Lasers", "artillerie": "Artillery",
            "gemischt": "Mixed"}


def cost(name):
    w, h, _ = ENT[name]
    return w * h / 4


def family(f, t):
    return [n for n, mt in FAMILIES[f] if mt <= t]


def choose_arche(role, t, rng):
    if role == "laser":
        return "laser"
    if role == "railgun" or (role == "belagerer" and rng.random() < 0.5):
        return "artillerie"
    opts = [f for f in FAMILIES if family(f, t) and (f not in ("laser", "artillerie") or t >= 3)]
    return rng.choice(opts)


def archetype_loadout(w, t, rng, arche, role):
    """Ersetzt die Geschuetze aus loadout() durch die Familie des Charakters, gleiche Feuerkraft (Flaeche)."""
    B = sum(cost(n) * c for n, c in w.items() if n in TURRETS)
    out = {k: v for k, v in w.items() if k not in TURRETS}
    if arche == "gemischt":
        fams = [f for f in FAMILIES if family(f, t)]
        dom = sorted({n for f in rng.sample(fams, min(2, len(fams))) for n in family(f, t)})
    else:
        dom = family(arche, t) or family("sturm", t)
    picks = rng.sample(dom, min(len(dom), rng.randint(2, 3)))
    if role == "railgun" and "railgun-turret" in dom and "railgun-turret" not in picks:
        picks[0] = "railgun-turret"
    if role == "belagerer" and "nh-breaker-mortar" not in picks:
        picks[0] = "nh-breaker-mortar"
    others = [f for f in FAMILIES if f != arche and family(f, t)]
    second = rng.choice(family(rng.choice(others), t)) if others else None

    def spend(names, amount):
        while amount > 0.5:
            n = rng.choice(names)
            out[n] = out.get(n, 0) + 1
            amount -= cost(n)

    spend(picks, B * 0.65)
    spend(["gun-turret", "w93-scattergun-turret"] if t >= 2 else ["gun-turret"], B * 0.2)
    if second:
        spend([second], B * 0.15)
    return out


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
        w["railgun-turret"] = 1 + (1 if t >= 5 else 0)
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


def mirror_dir(name, d):
    # Tank: Anschluesse oben links/unten rechts (Nord) <-> oben rechts/unten links (Ost)
    if name == "storage-tank":
        return EAST if d == NORTH else NORTH
    return MIRROR_DIR[d]


def place_power(ship, rng, kind, want, need):
    """Setzt bis zu `want` Modul-Paare (links + Spiegelbild), verteilt ueber das Innere, mind. 2 Felder vom Rand."""
    mod = [(n, u, v) + ship.size(n, d) + (d,) for n, u, v, d in power_module(kind)]
    W = max(u + w for _, u, _, w, _, _ in mod)
    H = max(v + h for _, _, v, _, h, _ in mod)
    placed = []
    for _ in range(want):
        cands = []
        for ou in range(ship.u0, -W + 1):
            for ov in range(ship.v0, ship.v1 - H + 2):
                ok = True
                for a in (ou - 1, ou + W):
                    for b in range(ov - 1, ov + H + 1):
                        if ship.ents and ship.occ.get((a, b), -1) >= 0 and ship.ents[ship.occ[(a, b)]]["name"] in FLUID_ENTS:
                            ok = False
                for a in range(ou - 1, ou + W + 1):
                    for b in (ov - 1, ov + H):
                        if ship.ents and ship.occ.get((a, b), -1) >= 0 and ship.ents[ship.occ[(a, b)]]["name"] in FLUID_ENTS:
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
                cands.append((abs(cu) * 0.3 + abs(cv - 6) * 0.2 - spread * 0.8 + rng.random(), ou, ov))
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


def place_deco(ship, rng, fill, names=None):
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
    if rng.random() < 0.5:
        place_interior(ship, rng, "radar", 1, (0, ship.v0 + 4), min_d=2)
    # Lampen als rote Positionslichter an den Fluegelspitzen
    lamps = 0
    for (u, v), d in sorted(ship.dist.items(), key=lambda kv: (-abs(kv[0][0]), kv[0][1])):
        if lamps >= 2 or u > -3 or d != 2:
            continue
        if ship.put("small-lamp", u, v):
            lamps += 1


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

def generate(cls, shape, role, seed, theme="vanilla"):
    c = CLASSES[cls]
    rng = random.Random(seed)
    for attempt in range(25):
        L = rng.randint(*c["L"])
        HW = rng.randint(*c["HW"])
        if shape == "katamaran" and HW < 5:
            HW = 5
        tiles = make_hull(rng, shape, L, HW)
        ship = Ship(tiles)
        t = c["tier"]
        place_thrusters(ship, rng, 1 if t <= 2 else 2 if t <= 4 else 3)
        if ship.count("thruster") == 0:
            continue
        plant = c.get("power")
        if plant and not place_power(ship, rng, plant[0], plant[1], plant[1] if attempt < 15 else plant[2]):
            continue
        place_cargo_bays(ship, rng, rng.randint(0, min(4, t)))
        reserve_walls(ship, ARMOR[role] if t >= 2 or role == "festung" else 0)
        want = archetype_loadout(loadout(cls, role, rng), t, rng, theme, role)
        for name in TURRETS:
            place_turrets(ship, rng, name, want.get(name, 0), role)
        if want["nh-hangar"]:
            place_interior(ship, rng, "nh-hangar", (want["nh-hangar"] + 1) // 2, (0, 8), min_d=2)
        if t >= 3:
            place_turrets(ship, rng, "repair-turret", 2, role, front_bias=0.0, max_md=5)
        if t >= 4:
            sg_name = SHIELD_BY_TIER[t] if rng.random() < 0.6 else "nh-shield-generator"
            place_interior(ship, rng, sg_name, 1, (0, 0), min_d=3)
            place_interior(ship, rng, "nh-shield-battery", 1, (0, 4), min_d=3)
        if t >= 2:
            place_collectors(ship, rng, rng.randint(0, 2))
        place_deco(ship, rng, {"festung": 0.15, "traeger": 0.25}.get(role, 0.2) + 0.03 * t)
        demand = sum(DRAIN.get(e["name"], 0) for e in ship.ents)
        rear = (0, ship.v1 - 6)
        if not plant:
            n_solar = max(1, math.ceil(demand * 1.4 / SOLAR_KW / 2))
            got = place_interior(ship, rng, "solar-panel", n_solar, rear, min_d=2)
            if got < n_solar:
                continue
        place_interior(ship, rng, "accumulator", max(1, t // 2 + (1 if role == "laser" else 0)), rear, min_d=2)
        if not place_poles(ship, rng, c["pole"]):
            continue
        place_walls(ship)
        errs = validate(ship)
        n_weapons = sum(1 for e in ship.ents if e["name"] in TURRETS)
        if errs or n_weapons < 2:
            continue
        return ship, attempt
    return None, None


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


def blueprint_string(key, ship):
    ents = []
    for i, e in enumerate(lua_entities(ship), 1):
        # Blaupause zum Ansehen: Grundspiel-Ersatz, damit sie auch ohne die Mods importiert (ohne Ersatz: weglassen)
        if e.get("mod") and not e.get("alt"):
            continue
        b = {"entity_number": i, "name": e.get("alt", e["name"]), "position": {"x": e["u"], "y": e["v"]}}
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


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", type=int, default=1)
    args = ap.parse_args()
    master = random.Random(args.seed)
    designs, report = {}, []
    import basegen
    for cls, c in CLASSES.items():
        if cls not in ROLES_BY_CLASS:
            continue
        roles = ROLES_BY_CLASS[cls]
        shapes = list(SHAPES)
        if cls == "scout":
            shapes.remove("katamaran")
        n, idx, fails = 0, 0, 0
        while n < c["count"] and fails < 150:
            role = roles[idx % len(roles)]
            shape = shapes[(idx * 7 + idx // len(roles)) % len(shapes)]
            idx += 1
            seed = master.randrange(1 << 30)
            theme = choose_arche(role, c["tier"], master)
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
            designs[key] = entry
            u0, v0, u1, v1 = bounds(ship.tiles)
            report.append(f"ok {key:36s} {u1 - u0 + 1:3d}x{v1 - v0 + 1:<3d} Kacheln={len(ship.tiles):5d} "
                          f"Gebaeude={len(ship.ents):4d} Versuche={attempts + 1}")
            entry["_stats"] = ship_stats(ship)
            entry["_size"] = [u1 - u0 + 1, v1 - v0 + 1]
            entry["_blueprint"] = blueprint_string(key, ship)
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
        u0, v0, u1, v1 = bounds(ship.tiles)
        entry["_stats"] = ship_stats(ship)
        entry["_size"] = [u1 - u0 + 1, v1 - v0 + 1]
        entry["_blueprint"] = blueprint_string(key, ship)
        designs[key] = entry
        report.append(f"ok {key:36s} {u1 - u0 + 1:3d}x{v1 - v0 + 1:<3d} Kacheln={len(ship.tiles):5d} "
                      f"Gebaeude={len(ship.ents):4d} Versuche={attempts + 1}")
    write_lua(os.path.join(MOD, "scripts", "ship-designs.lua"), designs, args.seed)
    # Basen und Wachstums-Bauteile (basegen.py)
    bases, brep = basegen.build(master, set(designs))
    report += brep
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
