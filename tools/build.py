"""Release-Zip für das Mod-Portal bauen: python tools/build.py [--out ORDNER]

Packt nur den committeten Stand (git archive HEAD), damit halbfertige Änderungen paralleler Sitzungen nicht mit
hineinrutschen. Ausgelassen: Entwicklungs-Dateien (tools/, docs/, CLAUDE.md, .gitignore, Markdown/PlantUML) und
natürlich test-ships/ (Space-Warfare-Blaupausen ohne Lizenz – liegen ohnehin nicht im Git).
Ergebnis: dist/nomad-hive_<version>.zip mit dem Ordner nomad-hive_<version>/ darin (Format des Mod-Portals).
"""
import argparse
import io
import json
import os
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SKIP_DIRS = ("tools/", "docs/", "test-ships/", ".git/")
SKIP_FILES = {"CLAUDE.md", ".gitignore"}
SKIP_EXT = (".md", ".puml", ".py", ".pyc")


def git(*args):
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, check=True).stdout


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(ROOT, "dist"))
    args = ap.parse_args()

    info = json.loads(git("show", "HEAD:info.json").decode("utf-8"))
    name, version = info["name"], info["version"]
    top = f"{name}_{version}"

    dirty = git("status", "--porcelain", "--untracked-files=no").decode("utf-8").strip()
    if dirty:
        print("Hinweis: nicht committete Änderungen werden NICHT mitgepackt:")
        for line in dirty.splitlines():
            print("   ", line)

    files = git("ls-tree", "-r", "--name-only", "HEAD").decode("utf-8").splitlines()
    keep = [f for f in files
            if not f.startswith(SKIP_DIRS) and f not in SKIP_FILES and not f.endswith(SKIP_EXT)]
    bad = [f for f in keep if "test-ships" in f or "sw-ships" in f]
    if bad:
        sys.exit("Abbruch: Space-Warfare-Dateien im Paket: " + ", ".join(bad))

    os.makedirs(args.out, exist_ok=True)
    path = os.path.join(args.out, top + ".zip")
    total = 0
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for f in keep:
            data = git("show", "HEAD:" + f)
            # Lua-Quellen dürfen nicht auf test-ships verweisen (Space Warfare ist seit 2026-12-11 entfernt)
            if f.endswith(".lua") and b"test-ships" in data:
                sys.exit("Abbruch: " + f + " verweist auf test-ships")
            z.writestr(top + "/" + f, data)
            total += len(data)
    print(f"{path}: {len(keep)} Dateien, {total / 1e6:.1f} MB ungepackt, {os.path.getsize(path) / 1e6:.1f} MB gepackt")


if __name__ == "__main__":
    main()
