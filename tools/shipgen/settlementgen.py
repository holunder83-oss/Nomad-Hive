"""Dörfer und Städte auf den Missions-Plätzen (User 2026-12-07, Bauplan docs/plan-siedlungen.md, Stufe 1).

Organisch gewachsen statt Raster: ein Platz in der Mitte (Rathaus, Markt), 3–6 Hauptstraßen, die vom Platz
aus leicht schlingernd nach außen laufen, Seitengassen zweigen ab, Großstädte haben zusätzlich eine Ringstraße.
Häuser stehen an den Straßen, innen dicht und hoch (Wohnblocks), außen locker (Hütten), Lagerhallen an den
Ausfallstraßen, Wachtürme am Rand. Annahmestellen (Liefervertrag) am Ende von Hauptstraßen.

Ein Grundriss gilt für alle Bewohner: Häuser heißen nh-town-<art>-civil, die Mod tauscht die Endung gegen den
Bewohner (hive/zerg/toss/redarmy). Freie Plätze für die Verteidigung, die die Mod je Bewohner füllt
(Zivil-Geschütze, Hive-Kasernen, ERM-Gebäude), stehen in `defense = {"u,v,größe", …}`.

Kacheln in tile_rows: '#' = Gelände (bleibt), 'r' = Straße (stone-path), 'c' = Platz (concrete), '.' = außerhalb.
Ausgabe: Einträge in scripts/base-designs.lua (class = "base", role = "settlement", settlement = dorf/stadt/
grossstadt).
"""
import math
import random

import shipgen as sg
from factionbases import Grid

KINDS = ["hut", "house", "apartment", "warehouse", "hall", "tower"]
SIZES = {"hut": (3, 3), "house": (4, 3), "apartment": (5, 4), "warehouse": (6, 4), "hall": (7, 6), "tower": (2, 2),
         "depot": (4, 4)}
for _k, (_w, _h) in SIZES.items():
    sg.ENT.setdefault(f"nh-town-{_k}-civil", (_w, _h, False))
sg.ENT.setdefault("nh-town-depot", (4, 4, False))
sg.ENT.setdefault("market", (3, 3, False))
sg.ENT.setdefault("small-lamp", (1, 1, True))
sg.ENT.setdefault("stone-wall", (1, 1, False))
sg.ENT.setdefault("gate", (1, 1, False))
NORTH, EAST = 0, 4

# Größe: Radius, Hauptstraßen, Seitengassen je Hauptstraße, Platz-Radius, Annahmestellen, Verteidigungsplätze
SPEC = {
    "dorf": dict(R=(24, 30), mains=(3, 4), sides=(2, 3), plaza=4, depots=1, defense=(5, 7), count=12,
                 de="Dorf", en="Village"),
    "stadt": dict(R=(38, 46), mains=(4, 5), sides=(2, 4), plaza=6, depots=2, defense=(13, 16), count=10,
                  de="Stadt", en="Town"),
    "grossstadt": dict(R=(56, 66), mains=(5, 6), sides=(3, 5), plaza=8, depots=3, defense=(26, 32), ring=True,
                       count=6, de="Großstadt", en="City"),
}
NAMES = ["Altbrunn", "Birkenfeld", "Dornau", "Eichstedt", "Falkenrode", "Grünwald", "Hohenau", "Kaltenbach",
         "Lindhof", "Moosburg", "Neudorf", "Ostheim", "Rabenstein", "Sandhausen", "Tannberg", "Uferstadt",
         "Waldkirch", "Zwiesel", "Ashford", "Brightwater", "Coldharbor", "Deepdale", "Elmstead", "Fairhaven",
         "Glenmoor", "Highgate", "Ironbridge", "Kingsley"]


def disk(R):
    return {(u, v) for u in range(-R, R + 1) for v in range(-R, R + 1) if u * u + v * v <= R * R}


def stroke(road, u, v, width):
    for i in range(-(width // 2), width - width // 2):
        for j in range(-(width // 2), width - width // 2):
            road.add((round(u) + i, round(v) + j))


def walk(road, rng, u, v, ang, length, width, R, wobble=0.12):
    """Straße von (u, v) in Richtung ang, schlingernd; gibt die Punkte zurück."""
    pts = []
    for _ in range(int(length)):
        ang += rng.uniform(-wobble, wobble)
        u += math.cos(ang)
        v += math.sin(ang)
        if u * u + v * v > (R - 2) ** 2:
            break
        stroke(road, u, v, width)
        pts.append((u, v, ang))
    return pts


def build_one(rng, size):
    sp = SPEC[size]
    R = rng.randint(*sp["R"])
    area = disk(R)
    g = Grid(area)
    road, plaza = set(), set()
    P = sp["plaza"]
    for (u, v) in disk(P):
        plaza.add((u, v))
    # Hauptstraßen
    mains, main_cells = [], []
    n_main = rng.randint(*sp["mains"])
    a0 = rng.random() * 2 * math.pi
    for i in range(n_main):
        ang = a0 + i * 2 * math.pi / n_main + rng.uniform(-0.3, 0.3)
        mroad = set()
        pts = walk(mroad, rng, math.cos(ang) * P, math.sin(ang) * P, ang, R, 3 if size != "dorf" else 2, R)
        road |= mroad
        mains.append(pts)
        main_cells.append(mroad)
    # Seitengassen
    for pts in mains:
        for _ in range(rng.randint(*sp["sides"])):
            if len(pts) < 10:
                break
            u, v, ang = pts[rng.randint(len(pts) // 4, len(pts) - 5)]
            side = ang + rng.choice([-1, 1]) * (math.pi / 2 + rng.uniform(-0.4, 0.4))
            walk(road, rng, u, v, side, rng.uniform(R * 0.25, R * 0.6), 2, R, 0.18)
    if sp.get("ring"):
        rr = R * rng.uniform(0.55, 0.65)
        for k in range(int(2 * math.pi * rr * 1.2)):
            a = k / (2 * math.pi * rr * 1.2) * 2 * math.pi
            stroke(road, math.cos(a) * rr, math.sin(a) * rr, 2)
    road -= plaza
    road &= area
    # Straßen und Platz belegen (Häuser dürfen nicht darauf)
    for c in road | plaza:
        g.occ[c] = -1

    # Stadtmauer (User 2026-12-07: „keine Mauern, keine Verteidigung – warum nicht?“): leicht unrunder Ring kurz vor
    # dem Rand, Tore wo Straßen durchgehen; außerhalb wird nicht gebaut (Felder, Vorgelände).
    p1, p2 = rng.random() * 6.3, rng.random() * 6.3
    def wall_r(a):
        return R - 4 + 1.6 * math.sin(3 * a + p1) + 0.9 * math.sin(5 * a + p2)
    inside = {(u, v) for (u, v) in area if math.hypot(u, v) < wall_r(math.atan2(v, u))}
    ring = [c for c in inside if any((c[0] + du, c[1] + dv) not in inside for du in (-1, 0, 1) for dv in (-1, 0, 1))]  # 8er-Nachbarn: Mauer ohne Diagonal-Lücken
    ring_set = set(ring)
    main_all = set().union(*main_cells) if main_cells else set()
    for c in list(road):
        if (c not in inside or c in ring_set) and c not in main_all:
            road.discard(c)
            if g.occ.get(c) == -1:
                del g.occ[c]
    gates = []
    for (u, v) in ring:
        d = EAST if abs(v) > abs(u) else NORTH
        if (u, v) in road:
            g.occ.pop((u, v), None)
            g.put("gate", u, v, d)
            gates.append((u, v))
        else:
            g.put("stone-wall", u, v, d)
    for c in area - inside:
        g.occ.setdefault(c, -3)
    R_in = R - 4

    def at_dist(pts, dist):
        for (u, v, ang) in pts:
            if math.hypot(u, v) >= dist:
                return u, v, ang
        return pts[-1] if pts else None

    # Rathaus am Platz (Nordseite), Markt gegenüber, Laternen im Kreis
    hw, hh = SIZES["hall"]
    hall = False
    spots = []
    for du in (0, -2, 2, -4, 4, -6, 6):
        spots += [(du - hw // 2, -P - hh - 1), (du - hw // 2, P + 2), (-P - hw - 1, du - hh // 2), (P + 2, du - hh // 2)]
    for (u, v) in sorted(spots, key=lambda c: abs(c[0] + hw / 2) + abs(c[1] + hh / 2)):
        if g.put("nh-town-hall-civil", u, v, margin=0):
            hall = True
            break
    for du in range(-1, 2):  # 3x3 für den Markt freiräumen
        for dv in range(-1, 2):
            g.occ.pop((du, dv), None)
    g.put("market", -1, -1)
    for c in [(u, v) for (u, v) in plaza]:
        g.occ[c] = -1
    for k in range(8):
        a = k / 8 * 2 * math.pi
        u, v = round(math.cos(a) * (P - 1)), round(math.sin(a) * (P - 1))
        g.occ.pop((u, v), None)
        g.put("small-lamp", u, v)
        g.occ[(u, v)] = g.occ.get((u, v), -1)

    # Annahmestellen am Ende von Hauptstraßen
    depots = 0
    for pts in sorted(mains, key=lambda p: -len(p)):
        if depots >= sp["depots"] or len(pts) < 8:
            continue
        u, v, ang = at_dist(pts, R_in - 8)
        nu, nv = u + math.cos(ang + math.pi / 2) * 4, v + math.sin(ang + math.pi / 2) * 4
        if g.near("nh-town-depot", nu, nv, reach=6, margin=1, rng=rng):
            depots += 1

    # Verteidigungsplätze (3x3): erst an den Toren der Hauptstraßen, dann gleichmäßig hinter der Mauer, ein paar
    # am Platz (letzte Linie). Die Mod füllt sie je Bewohner.
    defense = []
    want = rng.randint(*sp["defense"])

    def spot(cu, cv, reach=3):
        for r in range(reach + 1):
            for du in range(-r, r + 1):
                for dv in range(-r, r + 1):
                    u, v = round(cu) + du - 1, round(cv) + dv - 1
                    if g.free(u, v, 3, 3, margin=1):
                        for c in g.foot(u, v, 3, 3):
                            g.occ[c] = -2
                        defense.append(f"{u + 1},{v + 1},3")
                        return True
        return False

    for pts in mains:
        hit = len(pts) > 6 and at_dist(pts, R_in - 6)
        if hit and len(defense) < want:
            spot(hit[0], hit[1])
    n_ring = max(0, want - len(defense) - (2 if size != "dorf" else 0))
    a1 = rng.random() * 2 * math.pi
    for k in range(n_ring):
        a = a1 + k * 2 * math.pi / max(1, n_ring)
        rr = wall_r(a) - 4
        spot(math.cos(a) * rr, math.sin(a) * rr, 4)
    if size == "grossstadt":  # Großstadt: zweite Linie in den Vierteln (User: „große Städte mehr bewaffnen“)
        n_mid = (want - len(defense)) // 2
        a2 = rng.random() * 2 * math.pi
        for k in range(n_mid):
            a = a2 + k * 2 * math.pi / max(1, n_mid)
            rr = (P + R_in) * 0.5
            spot(math.cos(a) * rr, math.sin(a) * rr, 5)
    for k in range(want - len(defense)):
        a = rng.random() * 2 * math.pi
        spot(math.cos(a) * (P + 4), math.sin(a) * (P + 4), 4)

    # Häuser an den Straßen: neben jedem Straßenfeld (1 Feld Gehweg) ein Haus, das an die Straße grenzt;
    # innen dicht und hoch, außen locker und klein. Größere Art zuerst, sonst kleinere.
    count = {k: 0 for k in KINDS}
    edge = list(road)
    for _pass in range(3):
        rng.shuffle(edge)
        for (u, v) in edge:
            d = math.hypot(u, v) / R
            if d < 0.35 and size != "dorf":
                order = rng.choices([["apartment", "house", "hut"], ["house", "hut"], ["warehouse", "house", "hut"]],
                                    [6, 3, 1])[0]
            elif d < 0.7:
                order = rng.choices([["house", "hut"], ["hut"], ["apartment", "house", "hut"],
                                     ["warehouse", "house", "hut"]], [6, 3, 1 if size != "dorf" else 0, 1])[0]
            else:
                if size != "dorf" and rng.random() < 0.3:
                    continue  # außen Lücken: Gärten, Felder (Dörfer bleiben dicht)
                order = rng.choices([["hut"], ["house", "hut"], ["warehouse", "hut"]], [6, 2, 1])[0]
            dirs = [(1, 0), (-1, 0), (0, 1), (0, -1)]
            rng.shuffle(dirs)
            done = False
            for du, dv in dirs:
                if (u + du, v + dv) in road or (u + du, v + dv) in plaza:
                    continue
                for kind in order:
                    w, h = SIZES[kind]
                    for _ in range(3):
                        if du == 1:
                            ou, ov = u + 2, v - rng.randint(0, h - 1)
                        elif du == -1:
                            ou, ov = u - 1 - w, v - rng.randint(0, h - 1)
                        elif dv == 1:
                            ou, ov = u - rng.randint(0, w - 1), v + 2
                        else:
                            ou, ov = u - rng.randint(0, w - 1), v - 1 - h
                        if g.put(f"nh-town-{kind}-civil", ou, ov, margin=1):
                            count[kind] += 1
                            done = True
                            break
                    if done:
                        break
                if done:
                    break

    # Hinterhöfe: freie Flächen zwischen den Straßen auffüllen (Hütten und Häuser, innen auch Wohnblocks)
    fill = {"dorf": 14, "stadt": 30, "grossstadt": 60}[size]
    tries = 0
    while fill > 0 and tries < fill * 40:
        tries += 1
        a = rng.random() * 2 * math.pi
        d = rng.uniform(P + 3, R_in - 3)
        kind = rng.choice(["hut", "hut", "house"] if d > R * 0.5 or size == "dorf" else ["house", "apartment", "hut"])
        w, h = SIZES[kind]
        if g.put(f"nh-town-{kind}-civil", round(math.cos(a) * d - w / 2), round(math.sin(a) * d - h / 2), margin=0):
            count[kind] += 1
            fill -= 1

    # Wachtürme: beidseits jedes Tors an einer Hauptstraße, direkt hinter der Mauer
    for pts in mains:
        hit = len(pts) > 6 and at_dist(pts, R_in - 3)
        if hit:
            u, v, ang = hit
            for side in (1, -1):
                if g.near("nh-town-tower-civil", u + math.cos(ang + side * math.pi / 2) * 3,
                          v + math.sin(ang + side * math.pi / 2) * 3, reach=2, margin=0, rng=rng):
                    count["tower"] += 1

    # Laternen an den Straßen
    lamps = 0
    for (u, v) in sorted(road)[::rng.randint(11, 15)]:
        for du, dv in ((1, 1), (-1, -1)):
            if g.put("small-lamp", u + du, v + dv):
                lamps += 1
                break

    tiles = {}
    for c in area:
        tiles[c] = "c" if c in plaza else ("r" if c in road else "#")
    count["gates"] = len(gates)
    count["wall"] = len(ring) - len(gates)
    return g, R, tiles, defense, count, hall, depots, lamps


def tile_rows(tiles):
    u0 = min(u for u, _ in tiles)
    v0 = min(v for _, v in tiles)
    u1 = max(u for u, _ in tiles)
    v1 = max(v for _, v in tiles)
    rows = ["".join(tiles.get((u, v), ".") for u in range(u0, u1 + 1)) for v in range(v0, v1 + 1)]
    return {"u0": u0, "v0": v0, "rows": rows}, (u1 - u0 + 1, v1 - v0 + 1)


def build(seed):
    rng = random.Random(seed * 7919 + 2026)
    out, report = {}, []
    names = NAMES[:]
    rng.shuffle(names)
    i = 0
    for size, sp in SPEC.items():
        for n in range(1, sp["count"] + 1):
            for _ in range(5):
                g, R, tiles, defense, count, hall, depots, lamps = build_one(rng, size)
                if hall and depots >= 1 and len(defense) >= SPEC[size]["defense"][0]:
                    break
            name = names[i % len(names)]
            i += 1
            key = f"town-{size}-{n:02d}"
            rows, dims = tile_rows(tiles)
            out[key] = {"_title_en": f"{sp['en']} {name}", "title": f"{sp['de']} {name}", "class": "base",
                        "role": "settlement", "settlement": size, "town_name": name,
                        "tile_rows": rows, "entities": sg.lua_entities(g), "defense": defense, "_groups": [],
                        "_stats": sg.ship_stats(g), "_size": list(dims),
                        "_blueprint": sg.blueprint_string(key, g)}
            report.append(f"ok {key:20s} {dims[0]:3d}x{dims[1]:<3d} {name:12s} Häuser="
                          + " ".join(f"{k}:{v}" for k, v in count.items() if v)
                          + f" Annahme={depots} Laternen={lamps} Verteidigung={len(defense)}")
    return out, report


if __name__ == "__main__":
    o, r = build(1)
    print("\n".join(r))
