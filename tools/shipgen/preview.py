#!/usr/bin/env python3
"""Daten fuer die Vorschau-Seite (out/preview/ships.json) aus out/designs.json und optional out/fights.txt."""
import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")

with open(os.path.join(OUT, "designs.json"), encoding="utf-8") as f:
    data = json.load(f)
sizes = data["ents"]

fights = {}
path = os.path.join(OUT, "fights.txt")
if os.path.exists(path):
    for line in open(path, encoding="utf-8"):
        m = re.search(r"\[nh-fight\] (\S+)\s+(SIEG|ABZUG|VERLOREN|ZEIT)\s+(-?\d+)s\s+Spieler-Geschuetze (\d+)/(\d+)", line)
        if m:
            fights[m.group(1)] = {"result": m.group(2), "seconds": int(m.group(3)),
                                  "left": int(m.group(4)), "total": int(m.group(5))}

ships = []
for key, d in data["designs"].items():
    ents = []
    for e in d["entities"]:
        w, h = sizes[e["name"]]
        if e["direction"] in (4, 12):
            w, h = h, w
        ents.append([e["name"], e["u"] - w / 2, e["v"] - h / 2, w, h])
    tiles = d.get("tile_rows") or {"u0": -6, "v0": -6, "rows": ["#" * 12] * 12}  # Bauteil: 12 x 12
    ships.append({"key": key, "title": d["title"], "class": d["class"], "tier": d.get("tier", 0),
                  "role": d.get("role", "bauteil"), "planet": d.get("planet"), "shape": d.get("shape"),
                  "size": d["_size"], "stats": d["_stats"], "tiles": tiles, "ents": ents, "bp": d["_blueprint"],
                  "fight": fights.get(key), "fire": d.get("fire_rate"), "boarding": d.get("boarding"),
                  "weight": d.get("weight"), "theme": d.get("_theme"), "layout": d.get("_layout")})

os.makedirs(os.path.join(OUT, "preview"), exist_ok=True)
with open(os.path.join(OUT, "preview", "ships.json"), "w", encoding="utf-8") as f:
    json.dump(ships, f, ensure_ascii=False, separators=(",", ":"))
print(len(ships), "Schiffe,", len(fights), "Kampfergebnisse")
