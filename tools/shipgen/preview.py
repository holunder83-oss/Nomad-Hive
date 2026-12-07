#!/usr/bin/env python3
"""Daten fuer die Vorschau-Seite (out/preview/ships.json) aus out/designs.json, den Locale-Dateien
(Missions-Namen, Lageberichte, Phasen) und optional out/fights.txt."""
import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
MOD = os.path.normpath(os.path.join(HERE, "..", ".."))

with open(os.path.join(OUT, "designs.json"), encoding="utf-8") as f:
    data = json.load(f)
sizes = data["ents"]


def read_cfg(path):
    """Locale-Datei -> {abschnitt: {schluessel: text}}"""
    out, sec = {}, ""
    if not os.path.exists(path):
        return out
    for line in open(path, encoding="utf-8"):
        line = line.rstrip("\n")
        if line.startswith("[") and line.endswith("]"):
            sec = line[1:-1]
        elif "=" in line and not line.startswith(";"):
            k, v = line.split("=", 1)
            out.setdefault(sec, {})[k] = v
    return out


loc = read_cfg(os.path.join(MOD, "locale", "de", "missions.cfg"))
for extra in ("erm.cfg", "mission-events.cfg"):  # Fraktions-Missionen, neue Missions-Arten (Startrampe …)
    for sec, vals in read_cfg(os.path.join(MOD, "locale", "de", extra)).items():
        loc.setdefault(sec, {}).update(vals)
ship_loc = read_cfg(os.path.join(MOD, "locale", "de", "ship-designs.cfg"))


def parse_phases(body, names=None):
    """Phasen eines TYPES-Eintrags: je Phase Ziele (k/label) und Beute (Variablen über `names` aufgelöst)."""
    phases = []
    for pm in re.finditer(r"\n    \{(\{k = .*?)\},?(?=\n    \{|\Z)", "\n" + body, re.S):
        text = pm.group(1)
        objs = re.findall(r'k = "(\w+)"(?:, label = "([\w-]+)")?', text)
        if any(o[0] == "orbit" for o in objs) and '"@station"' in text:
            objs = [("orbit", "station") if (o[0] == "orbit" and not o[1] and i == 0) else o for i, o in enumerate(objs)]
        loot = re.findall(r'\{"?([\w-]+)"?, (\d+)\}', text.split("loot =", 1)[1]) if "loot =" in text else []
        phases.append({"objs": [o[0] + ("-" + o[1] if o[1] else "") for o in objs],
                       "loot": [[(names or {}).get(n, n), int(c)] for n, c in loot]})
    return phases


# Phasen-Beute und Ziele je Missions-Art aus scripts/missions.lua (nur lesen: je Phase eine Zeile ab "{{k = ")
phase_info = {}
src = open(os.path.join(MOD, "scripts", "missions.lua"), encoding="utf-8").read()
block = src[src.index("missions.TYPES = {"):src.index("\nlocal function location")]
for m in re.finditer(r"\n  (\w+) = \{\n(.*?)\n  \},", block, re.S):
    phase_info[m.group(1)] = parse_phases(m.group(2))
OBJ = loc.get("nomad-hive-mobj", {})

# Fraktions-Missionen (scripts/erm-missions.lua): eine Art je Rasse; Beute steht dort in Variablen
erm_src = open(os.path.join(MOD, "scripts", "erm-missions.lua"), encoding="utf-8").read()
ERM_NAMES = {"B": "nh-faction-building", "EGG": "enemy_erm_zerg--larva_egg", "CRYSTAL": "enemy_erm_toss--crystal",
             "ORGAN": "enemy_erm_redarmy--organ"}
erm_info, erm_loot = {}, {}
for m in re.finditer(r'erm\.TYPES\["erm-(\w+)"\] = \{[^\n]*\n(.*?)\n  \}', erm_src, re.S):
    erm_info[m.group(1)] = parse_phases(m.group(2), ERM_NAMES)
for m in re.finditer(r'erm\.SHIPS\["erm-(\w+)"\] = \{[^}]*?loot = \{(.*?)\}\}', erm_src, re.S):
    erm_loot[m.group(1)] = [[ERM_NAMES.get(n, n), int(c)] for n, c in re.findall(r'\{"?([\w-]+)"?, (\d+)', m.group(2))]

# Beute je Missions-Art macht die Mod (config.MISSION_TYPE_LOOT), nicht der Generator
cfg_src = open(os.path.join(MOD, "scripts", "config.lua"), encoding="utf-8").read()
type_loot = {}
tl = re.search(r"MISSION_TYPE_LOOT = \{(.*?)\n  \},", cfg_src, re.S)
if tl:
    for m in re.finditer(r"\n    (\w+) = \{(.*?)\},?\n", tl.group(1) + "\n"):
        type_loot[m.group(1)] = [[n, int(c)] for n, c in re.findall(r'name = "([\w-]+)", count = (\d+)', m.group(2))]

fights = {}
path = os.path.join(OUT, "fights.txt")
if os.path.exists(path):
    for line in open(path, encoding="utf-8"):
        m = re.search(r"\[nh-fight\] (\S+)\s+(SIEG|ABZUG|VERLOREN|ZEIT)\s+(-?\d+)s\s+Spieler-Geschuetze (\d+)/(\d+)", line)
        if m:
            fights[m.group(1)] = {"result": m.group(2), "seconds": int(m.group(3)),
                                  "left": int(m.group(4)), "total": int(m.group(5))}


def objective_text(key):
    k, _, label = key.partition("-")
    if k == "orbit":
        return OBJ.get("orbit-" + (label or "escort"), key)
    if k == "kill":
        return OBJ.get("kill-" + label, key)
    return OBJ.get(key, OBJ.get(k, key))  # seize-plans, base-erm …, sonst die Art allein


ships = []
for key, d in data["designs"].items():
    ents = []
    for e in d["entities"]:
        w, h = sizes.get(e["name"], (3, 3))  # ERM-Gebäude (Fraktionen) stehen nicht in ents: 3 x 3
        if e["direction"] in (4, 12):
            w, h = h, w
        ents.append([e["name"], e["u"] - w / 2, e["v"] - h / 2, w, h])
    tiles = d.get("tile_rows") or {"u0": -6, "v0": -6, "rows": ["#" * 12] * 12}  # Bauteil: 12 x 12
    entry = {"key": key, "title": d["title"], "class": d["class"], "tier": d.get("tier", 0),
             "role": d.get("role", "bauteil"), "planet": d.get("planet"), "shape": d.get("shape"),
             "size": d["_size"], "stats": d["_stats"], "tiles": tiles, "ents": ents, "bp": d["_blueprint"],
             "fight": fights.get(key), "fire": d.get("fire_rate"), "boarding": d.get("boarding"),
             "weight": d.get("weight"), "theme": d.get("_theme"), "layout": d.get("_layout"),
             "character": d.get("character"), "faction": d.get("faction"), "vehicles": d.get("vehicles"), "mission": d.get("mission"),
             "station": d.get("station"), "outpost": d.get("outpost"), "settlement": d.get("settlement"), "defense": d.get("defense"), "groups": d.get("_groups"), "loot": [[it["name"], it["count"]] for it in d.get("loot", [])]}
    if d.get("class") == "base" and d.get("mission"):
        entry["loot"] = type_loot.get(d["mission"], entry["loot"])
    if d.get("class") == "base" and d.get("role") == "faction" and d.get("faction") in erm_info:
        t = "erm-" + d["faction"]
        entry["mission"] = t
        entry["loot"] = erm_loot.get(d["faction"], [])
        phases = []
        for i, ph in enumerate(erm_info[d["faction"]], 1):
            # Phase 1 bekommt im Spiel das Fraktions-Schiff im Orbit dazu (faction-ships.lua, ab Stufe 5 Festung)
            objs = (["orbit-faction"] if i == 1 else []) + ph["objs"]
            phases.append({"name": loc.get("nomad-hive-mphase", {}).get(f"{t}-{i}", f"Phase {i}"),
                           "text": loc.get("nomad-hive-mphase-text", {}).get(f"{t}-{i}", ""),
                           "objs": [objective_text(o) for o in objs], "loot": ph["loot"]})
        entry["brief"] = {"name": loc.get("nomad-hive-mission", {}).get(t, d["title"]) + " · " + d["title"],
                          "text": loc.get("nomad-hive-mission-text", {}).get(t, ""), "phases": phases}
    elif d.get("class") == "base" and d.get("mission"):
        t = d["mission"]
        phases = []
        for i, ph in enumerate(phase_info.get(t, []), 1):
            phases.append({"name": loc.get("nomad-hive-mphase", {}).get(f"{t}-{i}", f"Phase {i}"),
                           "text": loc.get("nomad-hive-mphase-text", {}).get(f"{t}-{i}", ""),
                           "objs": [objective_text(o) for o in ph["objs"]], "loot": ph["loot"]})
        entry["brief"] = {"name": ship_loc.get("nomad-hive-mission", {}).get(key, d["title"]),
                          "text": ship_loc.get("nomad-hive-mission-text", {}).get(key, ""), "phases": phases}
    ships.append(entry)

os.makedirs(os.path.join(OUT, "preview"), exist_ok=True)
with open(os.path.join(OUT, "preview", "ships.json"), "w", encoding="utf-8") as f:
    json.dump(ships, f, ensure_ascii=False, separators=(",", ":"))
n_m = sum(1 for s in ships if s.get("brief"))
print(len(ships), "Entwuerfe,", n_m, "Missionen,", len(fights), "Kampfergebnisse")
