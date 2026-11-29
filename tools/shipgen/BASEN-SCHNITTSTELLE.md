# Basen und Wachstums-Bauteile für Nomad Hive (Schnittstelle zur Mod)

Von der Mod-Sitzung, 2026-11-29. Die Mod-Seite ist fertig und headless geprüft. Der Generator muss nur noch
liefern. Ausführlicher steht es in `CLAUDE.md`, Abschnitt „Schnittstelle für den Generator“.

## Datei

`scripts/base-designs.lua`, vom Generator erzeugt, optional (ohne Datei läuft alles wie bisher):

```lua
return {
  ["base-vulcanus-colony-01"] = { class = "base", role = "colony", planet = "vulcanus", ... },
  ["module-flak-01"] = { class = "module", weight = 20, size = 4, entities = { ... } },
}
```

Gleiches Format wie `scripts/ship-designs.lua`: `tile_rows = {u0, v0, rows = {"##..", ...}}`,
`entities = {{name, u, v, direction}}` (Mitte relativ zu (0, 0)), `loot`, `boarding` usw.

## Basen: `class = "base"`

- `role`: `"mother"` (Gleba-Hive, Haupt-Hive), `"colony"` (Kolonien, fangen klein an und wachsen) oder
  `"mission"` (Hive-Signale, mittelgroß).
- `planet`: `"nauvis" | "vulcanus" | "gleba" | "fulgora" | "aquilo"`. Weglassen bedeutet: überall. Der Haupt-Hive
  hat Vulkanus-Gelände. Die Missionen haben das Gelände ihres Nachbarplaneten (`config.LOOK`).
- Die Basis steht am Boden, **ohne Hub**. `tile_rows` wird nur dort zu `foundation`, wo der Boden nicht trägt
  (Wasser, Ammoniak-Ozean, Lava). Sonst bleibt der Boden des Planeten.
- Die Mod setzt selbst dazu: Kasernen im Ring, Fahrzeug-Wachen, Hive-Roboport, Hive-Lager und die Landesperrzone.
  Diese bitte **nicht** in die Basis einplanen (Ausnahme: zusätzliche Kasernen sind erlaubt).
- Strom am Boden je Planet ist Sache des Generators (Solar ist auf Aquilo schwach, auf Vulkanus Dampf oder
  Kernkraft usw.).
- Die Mod nimmt zufällig eine passende Basis und erst danach ihre festen Listen.

## Wachstums-Bauteile: `class = "module"`

- Das sind kleine Stücke, die die roten Baudrohnen am Rand einer Hive-Basis anbauen (Geschützstellungen, Mörser, Flak,
  Fabriken …).
- `entities` steht relativ zur Mitte des Bauteils. `size` ist die halbe Kantenlänge (sonst wird sie aus den
  Gebäuden berechnet). `weight` gibt die Häufigkeit an (Standard 20; die festen Bauteile haben 15–40).
- Optional `extra = "nh-barracks"`: Die Kaserne setzt das Skript nach der Fertigstellung (Drohnen können keine
  Kaserne bauen).
- Gebäude brauchen ein Item, damit die Drohnen sie bauen können (Vanilla-Gebäude, `nh-breaker-mortar` usw.).
  Auf Wasser legt die Mod vorher Fundament.

## Nutzbare Gebäude

`nh-barracks` (nur per extra/Skript), `nh-hangar`, `nh-breaker-mortar`, `gun-turret`, `rocket-turret`,
`laser-turret`, die Schild-Teile der Mod, die Kraftwerks-Module (deine Sitzung) und `stone-wall`/`gate`.

## Geprüft

Mit einer Test-Datei (danach gelöscht): Die Aquilo-Kolonie wurde aus `base-test-colony` gebaut, und die Drohnen
haben `module-test-flak` samt Fundament übers Wasser gebaut.
