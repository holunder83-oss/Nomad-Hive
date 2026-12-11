#!/usr/bin/env python3
"""Mutter-Basen (Gleba-Hive, Haupt-Hive) auswählen und eintragen, ohne den ganzen Generator laufen zu lassen.

  python mothergen.py vorschlag [n]           n Vorschläge je Mutter (Standard 4) → out/mothers/<art>-<i>.png + .json
  python mothergen.py eintragen gleba=2 prime=3   gewählte Vorschläge fest in basegen.MOTHER_FIXED schreiben und
                                                  scripts/base-designs.lua + locale/*/ship-designs.cfg anpassen
Vorschläge kommen aus eigenem Zufall (basegen.mother_candidates), der Haupt-Zufall von shipgen.py bleibt unberührt.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import basegen  # noqa: E402
import shipgen as sg  # noqa: E402

MOD = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(HERE, "out", "mothers")

LONG = {n for (_, names) in [g[0] for g in basegen.MOTHER_GUNS.values()] for n in names} | {"railgun-turret"}
CLOSE = {n for (_, names) in [g[1] for g in basegen.MOTHER_GUNS.values()] for n in names}


def color(name):
    if name == "stone-wall":
        return (150, 150, 140)
    if name in LONG:
        return (230, 40, 40)
    if name in CLOSE:
        return (255, 150, 30)
    if name == "tesla-turret":
        return (80, 220, 255)
    if name == "nh-breaker-mortar":
        return (190, 90, 255)
    if name.startswith("fusion") or name in ("accumulator", "substation"):
        return (255, 230, 60)
    if "shield" in name:
        return (60, 120, 255)
    if name in ("nh-hangar", "nh-barracks", "nh-vehicle-depot"):
        return (60, 200, 80)
    if name == "repair-turret":
        return (255, 255, 255)
    return (95, 90, 80)


def render(e, path, scale):
    from PIL import Image, ImageDraw
    rows = e["tile_rows"]
    u0, v0 = rows["u0"], rows["v0"]
    w, h = max(len(r) for r in rows["rows"]), len(rows["rows"])
    img = Image.new("RGB", (w * scale, h * scale), (20, 22, 26))
    d = ImageDraw.Draw(img)
    for j, r in enumerate(rows["rows"]):
        for i, ch in enumerate(r):
            if ch == "#":
                d.rectangle([i * scale, j * scale, (i + 1) * scale - 1, (j + 1) * scale - 1], fill=(48, 46, 42))
    for ent in e["entities"]:
        w0, h0 = sg.ENT[ent["name"]][:2]
        if ent.get("direction") in (4, 12):
            w0, h0 = h0, w0
        x, y = (ent["u"] - w0 / 2 - u0) * scale, (ent["v"] - h0 / 2 - v0) * scale
        d.rectangle([x, y, x + w0 * scale - 1, y + h0 * scale - 1], fill=color(ent["name"]), outline=(0, 0, 0))
    img.save(path)


def counts(e):
    out = {"long": 0, "close": 0, "tesla": 0, "mortar": 0, "all": len(e["entities"])}
    for ent in e["entities"]:
        n = ent["name"]
        if n in LONG:
            out["long"] += 1
        elif n in CLOSE:
            out["close"] += 1
        elif n == "tesla-turret":
            out["tesla"] += 1
        elif n == "nh-breaker-mortar":
            out["mortar"] += 1
    return out


def vorschlag(n):
    os.makedirs(OUT, exist_ok=True)
    for kind in basegen.MOTHER_PLANET:
        for i, pick in enumerate(basegen.mother_candidates(kind, n), 1):
            key, e, line = basegen.mother_design(kind, pick)
            print(f"{kind} {i}: {line}", flush=True)
            if not e:
                continue
            c = counts(e)
            info = dict(pick, title=e["title"], size=e["_size"], **c)
            with open(os.path.join(OUT, f"{kind}-{i}.json"), "w", encoding="utf-8") as f:
                json.dump(info, f, ensure_ascii=False)
            render(e, os.path.join(OUT, f"{kind}-{i}.png"), 6 if kind == "gleba" else 4)


def replace_entries(text, keys_to_drop, new_entries_lua):
    """Einträge `  ["key"] = {` … `  },` entfernen, neue vor dem letzten `}` einfügen."""
    lines = text.split("\n")
    out, skip = [], False
    for ln in lines:
        m = re.match(r'^  \["([^"]+)"\] = \{$', ln)
        if m:
            skip = keys_to_drop(m.group(1))
        if not skip:
            out.append(ln)
        elif ln == "  },":
            skip = False
    while out and out[-1].strip() == "":
        out.pop()
    assert out[-1] == "}", out[-1]
    return "\n".join(out[:-1] + new_entries_lua + ["}"]) + "\n"


def lua_entries(designs):
    tmp = os.path.join(OUT, "_tmp.lua")
    sg.write_lua(tmp, designs, 0)
    body = open(tmp, encoding="utf-8").read().split("\n")
    os.remove(tmp)
    start = body.index("return {") + 1
    end = len(body) - 1 - body[::-1].index("}")
    return body[start:end]


def eintragen(choice):
    designs = {}
    fixed = {}
    for kind, idx in choice.items():
        with open(os.path.join(OUT, f"{kind}-{idx}.json"), encoding="utf-8") as f:
            info = json.load(f)
        pick = {"layout": info["layout"], "char": info["char"], "seed": info["seed"]}
        key, e, line = basegen.mother_design(kind, pick)
        print(line)
        assert e, line
        designs[key] = e
        fixed[kind] = pick
    # basegen.MOTHER_FIXED fest eintragen
    p = os.path.join(HERE, "basegen.py")
    src = open(p, encoding="utf-8").read()
    cur = dict(basegen.MOTHER_FIXED)
    cur.update(fixed)
    new = "MOTHER_FIXED = {" + ", ".join(
        f'"{k}": ' + (f'{{"layout": "{v["layout"]}", "char": "{v["char"]}", "seed": {v["seed"]}}}' if v else "None")
        for k, v in cur.items()) + "}"
    src = re.sub(r"^MOTHER_FIXED = \{.*\}$", new, src, count=1, flags=re.M)
    open(p, "w", encoding="utf-8", newline="").write(src)
    # scripts/base-designs.lua: alle alten Mutter-Entwürfe der gewählten Arten raus, neue rein
    prefixes = tuple({"gleba": "base-gleba-mother-", "prime": "base-prime-"}[k] for k in choice)
    lp = os.path.join(MOD, "scripts", "base-designs.lua")
    text = open(lp, encoding="utf-8").read()
    text = replace_entries(text, lambda k: k.startswith(prefixes), lua_entries(designs))
    open(lp, "w", encoding="utf-8", newline="\n").write(text)
    # Locale: Titel
    for lang, field in (("de", "title"), ("en", "_title_en")):
        cp = os.path.join(MOD, "locale", lang, "ship-designs.cfg")
        lines = open(cp, encoding="utf-8").read().split("\n")
        lines = [ln for ln in lines if not ln.split("=", 1)[0].startswith(prefixes)]
        i = lines.index("[nomad-hive-ship]") + 1
        lines[i:i] = [f"{k}={v.get(field) or v['title']}" for k, v in designs.items()]
        open(cp, "w", encoding="utf-8", newline="\n").write("\n".join(lines))
    # Vorschau-Daten
    dp = os.path.join(HERE, "out", "designs.json")
    if os.path.exists(dp):
        dj = json.load(open(dp, encoding="utf-8"))
        dj["designs"] = {k: v for k, v in dj["designs"].items() if not k.startswith(prefixes)}
        dj["designs"].update(designs)
        json.dump(dj, open(dp, "w", encoding="utf-8"), ensure_ascii=False)
    print("eingetragen:", ", ".join(designs))


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "eintragen":
        eintragen({a.split("=")[0]: int(a.split("=")[1]) for a in sys.argv[2:]})
    else:
        vorschlag(int(sys.argv[2]) if len(sys.argv) > 2 else 4)
