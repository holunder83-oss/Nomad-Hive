# Bauplan Einsatzzentrale (User 2026-12-14)

User: „ein Gebäude, das quasi eine Truppenkapazität hat, quasi ein Hub, der Landekapseln verschießen kann zu
Missionszielen, und der Spieler kann auch einsteigen. So könnten Missionen gemacht werden vor dem Schiff.“
Vorschlag angenommen („ja mach mal alle 3 im swarm“).

## Entscheidungen
- Großes Bodengebäude (8×8), nur auf Planeten, nie auf Plattformen. Name `nh-command-center`.
- Eigene Truppenplätze: 30 (User 2026-12-17, vorher 20), per Forschung mehr. Keine Flugzeuge.
- Forschung mit roter, grüner und Militär-Wissenschaft, klar vor dem Raketensilo. Nichts in der Kette bis zum ersten
  Einsatz (Zentrale, Kaserne, Soldaten) darf ein Schiff, Weltraum-Pakete oder Hive-Beute brauchen.
- Kapselstart kostet Treibstoff (Gegenstand im Gebäude, früh herstellbar), weiter weg mehr.
- Ohne spätere Forschung nur Orte am eigenen Planeten (die Plätze `nh-hive-<planet>-<n>`), danach auch andere Planeten.
- Der Spieler kann in der ersten Kapsel mitfliegen und landet mit den Truppen.
- Rückweg: Kapsel bleibt stehen, Einsteigen bringt zurück zur Zentrale. Kapsel zerstört → gegen Treibstoff neue
  anfordern (niemand darf ohne Schiff festsitzen, auch wenn die Zentrale leer oder zerstört ist: Notausweg).
- Beute wie bisher ins Beute-Lager.
- Bodeneinsätze: eigene leichte Missionen ohne Orbit-Phase am eigenen Planeten (Außenlager, Absturzstelle, belagertes
  Dorf, Gefangene befreien). Große Missionen und Mütter brauchen weiter ein Schiff.
- Bodeneinsätze verraten den Spieler der Hive nicht (ships.discovered bleibt unverändert, kein Racheschiff, keine
  Gegenschläge im All).

## Aufteilung
| Teil | Dateien (gehören nur diesem Teil) |
|---|---|
| A Gebäude, Truppen, Start, Rückholung | prototypes/command-center.lua, scripts/command-center.lua, locale/*/command-center.cfg |
| B Selbst mitfliegen | scripts/command-ride.lua, ggf. prototypes/command-ride.lua, locale/*/command-ride.cfg |
| C Bodeneinsätze | scripts/ground-ops.lua, ggf. prototypes/ground-ops.lua, locale/*/ground-ops.cfg |

Gemeinsame Dateien nur mit kleinen, eigenen Hunks: control.lua, data.lua, scripts/config.lua (eigene Tabellen
COMMAND_CENTER / COMMAND_RIDE / GROUND_OPS). Dazu: allies.lua nur A (B nur die Rückflug-Stelle für Mitflieger),
missions.lua und hive-sites.lua und windows.lua nur C. Tipps-Einträge in die eigene Prototypen-Datei, nicht in tips.lua.
Nicht anfassen: CLAUDE.md, changelog.txt, info.json, settings.lua, tips.lua, locale/*/threat.cfg (andere Sitzung).

## Schnittstellen

### scripts/command-center.lua (Teil A), Modul `cc`
- `cc.NAME = "nh-command-center"`
- `cc.list(force, surface?)` → Liste gültiger Zentralen (LuaEntity)
- `cc.can_reach(entity, surface_name)` → bool, Grund
- `cc.targets(entity)` → `{ {surface = <name>, parent = <platz|nil>, label = <LocalisedString>} }`: offene Plätze,
  die erreichbar sind (sites.get(parent) gegründet, nicht zerstört, Oberfläche da)
- `cc.fuel_cost(entity, surface_name)` → Zahl je Kapsel
- `cc.launch(entity, {surface = LuaSurface, at = {x, y}, counts = {[einheit] = n} | all = true, rider = player_index|nil})`
  → `n, kapseln, grund`. Mit `rider` darf n auch 0 sein (allein fliegen). Kapsel-Datensatz über drop-pods:
  `kind = "ground"`, `ctx = {cc = unit_number, force = name, rider = player_index}`; Rider nur in der ersten Kapsel.
- `cc.call_pod(force, surface, at, player_index?)` → bool, Grund: leere Rückhol-Kapsel zu einem Punkt schicken.
- `cc.sections[#cc.sections + 1] = function(player, entity, flow) end`: andere Teile hängen Abschnitte ins Fenster.
  Aufruf bei jedem Neuaufbau des Fensters. `cc.refresh(entity)` baut offene Fenster neu.
- `cc.ride` = Modul aus Teil B (in control.lua gesetzt, sonst nil). A ruft, falls vorhanden:
  - `cc.ride.on_launch(rec, player_index)` direkt nach droppods.launch
  - `cc.ride.on_landed(rec, at)` wenn die Kapsel offen ist
  - `cc.ride.on_lost(rec)` wenn das Ziel verschwindet, bevor die Kapsel gelandet ist
- Bodenkapseln bleiben `storage.nh_ground_pods[unit] = {entity, own, force, inside, cc = unit_number|nil, riders = {player_index…}|nil}`.
  Kapseln mit `cc` fliegen zur Zentrale zurück (Handler "cc-return", ctx.riders = {…}); ist sie weg, zur nächsten
  Zentrale der Force, sonst zum Startpunkt der Force auf dem Heimatplaneten. A startet auch, wenn nur `riders` drin sind.
  Landung: je Mitflieger `cc.ride.on_returned(player_index, surface, at)`.

### scripts/command-ride.lua (Teil B), Modul `ride`
- die vier Rückrufe oben (on_launch, on_landed, on_lost, on_returned)
- Abschnitt im Fenster der Zentrale: „Selbst mitfliegen“ → `ride.armed(player_index)` → bool; A fragt das beim Klick auf
  die Landestelle ab und gibt dann `rider` an cc.launch.
- Einsteigen in eine gelandete Kapsel: trägt den Spieler in `pod.riders` ein, setzt `pod.last_in = game.tick`.
- Ohne Kapsel auf einem Einsatz-Ort: Knopf „Kapsel anfordern“ → `cc.call_pod`.

### scripts/ground-ops.lua (Teil C), Modul `ops`
- `ops.offers(force, planet)` → Liste Angebote, `ops.accept(force, planet, i)` → parent (Platz), Grund
- Plätze mit `site.origin = "ground"`, `site.ground_op = true`: keine Station, keine Orbit-Phasen, keine Schiffe, kein
  Verrat. Abschnitt „Bodeneinsätze“ im Fenster der Zentrale (cc.sections), dazu ein Eintrag im Hive-Fenster.
