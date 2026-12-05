# Nomad Hive – Factorio-Zusatz-Mod

Ausführliche Entstehungsgeschichte (Testergebnisse, alte Zwischenstände): `git log -p -- CLAUDE.md`.

## Projekt
- Factorio **2.1** mit Space Age. Interner Name `nomad-hive`, Prototyp-Präfix `nh-`, Force `nomad-hive`.
- Ordner `Desktop\Nomad Hive`, Junction `%APPDATA%\Factorio\mods\nomad-hive`. Version 1.0.0, nicht veröffentlicht.
- Abhängigkeiten: `Thud` (Pflicht, fester Bestandteil), `? nomad` (auch ohne spielbar), optional AAI-Fahrzeuge,
  Robot Army, Heavy Gun Turret, Scattergun Turret, Bob's Warfare (+ boblibrary), Repair Turret, Shield Generators
  (braucht migratus-orchestrus), Aircraft-space-age, Enemy Race Manager (ERM).
- API-Doku lokal: `Factorio\doc-html\runtime-api.json`.
- `test-ships/` = Space-Warfare-Blaupausen (studla_2, **ohne Lizenz**): nur lokal, nie veröffentlichen/zippen/pushen
  (`.gitignore`). Arten `sw-<name>`. config.resolve nimmt SW-Namen zuerst, sonst Generator-Klassen, sonst Platzhalter.
- Grafiken: CMA Graphics 0.3.0 (CC0, graphics/cma/, Herkunft README.txt) → Namensnennung beim Veröffentlichen.
  Eigene Grafiken per Python/Pillow in tools/gfx/ (Schildblase, cma_square.py für quadratische CMA-Bilder).

## Arbeitsweise
- Wie bei Nomad: eine Stufe auf einmal, danach sagen, was im Spiel zu testen ist (mit fertigen Befehlen).
- Bugfixes sofort committen, Features erst nach Rückmeldung. Andere Claude-Sitzungen arbeiten parallel → nur eigene
  Hunks committen (ggf. `git hash-object` + `git update-index --cacheinfo`).
- Generator (`tools/shipgen/`, erzeugt scripts/ship-designs.lua, scripts/base-designs.lua, locale/*/ship-designs.cfg)
  gehört der Generator-Sitzung. `python tools/shipgen/shipgen.py`, Vorschau `preview.py` (Artifact „Hive-Werft“).
- Jedes neue System: Tipps-&-Tricks-Eintrag (prototypes/tips.lua, Namen `nh-tips-*`, starting_status "unlocked",
  ohne Auslöser/Abhängigkeit) + Beschreibungen; jede Forschung mit passendem Icon und de/en-Text.
- Meldungen immer über `config.tell(target, msg, opts)` (Stufe aus Schlüssel, Einstellung nh-messages).
- Ortsnamen über `config.loc_name(location)`, Forschungsnamen über `prototype.localised_name`.
- Einstellungen über `config.opt("<name>")`; Abstände über `config.often`, Stufen über `config.tier`.

## Factorio-2.1-Fallen
- Rezepte: `categories = {...}`, nicht `category`. Wissenschaftspakete nicht mehr unter `tool` in data.raw.
- `get_item_count(name)`/`remove{name}` ohne Qualität sehen nur „normal“ → `get_contents()` bzw. quality angeben.
- `entity.fluidbox_neighbours` / `fluids_count` statt `entity.fluidbox`. Munitionskategorie über
  `LuaItemPrototype.ammo_category`.
- GUI: spacing nur an Flows/Tabellen, nicht an Frames. GUI-Element-Namen dürfen nicht wie LuaGuiElement-Eigenschaften
  heißen (name, state, caption …). Fremde GUIs (Thud) sind nicht änderbar → eigene relative/screen-Leisten.
- Neutrale Force lässt sich nicht zum Feind machen. Tore öffnen sich nicht für Einheiten (Skript: request_to_open).
- Einheiten auf Plattformen bewegen sich nicht (Skript schiebt sie, scripts/movers.lua).
- Thud entfernt in data-final-fixes surface_conditions aller `car` → Factorio zeigt Thud als letzten Ändernden (nicht änderbar).
- Locale: mehrzeilige Texte nur mit wörtlichem `\n` in einer Zeile. Python-Heredocs über Bash machen aus `\n` echte
  Umbrüche → Skriptdatei benutzen. Tastenbelegungen unter [controls].
- Mod-Einstellungen anderer Mods sind nicht schreibbar (→ Remote set_option/set_time_scale).
- Große Daten-Dateien: Gebäude als Text-Stücke `ents = {"name,u,v,dir[,alt[,m]];…"}` (Lua-Registergrenze),
  `config.unpack(def)`.
- Suchen über ganze Planeten kosten 10–25 ms → Bau-Ereignisse/Stichproben/Umkreis statt find_entities über alles.
  Hive-Schiff erzeugen kostet 90–215 ms (Engine, nicht lösbar).

## Headless-Test
- Eigener Scratchpad-Ordner je Test (Config mit eigenem write-data, eigener Port ≥ 34217, weil parallele Sitzungen
  testen), Mods: Thud-Zip, Junctions nomad + nomad-hive, Test-Mod `nh-test`; `--create`, dann `--start-server` mit
  `auto_pause = false`. Junction nomad-hive im Test-Mods-Ordner verschwindet gern → vor jedem Lauf neu anlegen.
- Nomads `create_mothership` erwartet den Force-Namen. Headless lädt keine Bilder, kartiert nichts, hat keine GUI-/
  Auswahl-Ereignisse → das nur im Spiel prüfbar. Icons per /qol-Export rendern.
- Erste Termine werden bei Tick 0 geplant – später gesetzter Zeitraffer (nh-time-scale) gilt erst danach.
- run.ps1-Marker ist case-insensitiv → eigenes Endwort (TESTENDE). Leistung: remote profile(true) → Log „[nh-prof]“,
  ganze Ticks per `factorio --benchmark`.
- Viele Remote-Befehle (`nomad-hive`) für Tests: spawn_ship (auch "class:<klasse>"), engage, open_mission(kind, tier,
  planet), open_outpost, invade, raid_now, ally_order, fill_barracks, sat_launch, sat_bomb, trader_call, hive_skill,
  set_option, progress_tier, fire, battle_bar … Befehle /nh-ship, /nh-mission, /nh-threat, /nh-skip, /nh-hive-skill.

## Dateien (Überblick)
- control.lua verteilt Ereignisse; config.lua alle Zahlen; settings.lua Einstellungen.
- Schiffskampf: scripts/combat.lua, battle-bar.lua (Gefechtsleiste), gui.lua (Kampf-Fenster), shields.lua,
  shield-net.lua, mortar.lua, movers.lua, loot-fly.lua, hive-power.lua, ship-names.lua, hive-ships.lua (Bau).
- Hive-Welt: hive-sites.lua (Orte, Basen, Abwehr), missions.lua, hive-growth.lua, hive-labs.lua, hive-skills.lua,
  threat.lua (Fertigung), invasions.lua, counter-strike.lua, progress.lua, erm-missions.lua, trader, satellites.lua.
- Spieler: allies.lua (Truppen), ally-bar.lua, air-weapons.lua, turret-assist.lua, thud-land.lua (Hub-Leiste),
  slot-bar.lua, windows.lua (Hive-/Satelliten-Fenster), vault-gui.lua, start.lua, hive-weapons.lua.
- data-final-fixes: hive-vehicles, ally-vehicles, airport, hive-growth, barracks-upgrades, Hive-Wissenschaft in Labore.

## Spieldesign (Entscheidungen des Users)
### Hive und Welt
- Gegner „Hive“: zwei feste **Mütter** – Gleba-Hive (Mini-Boss, sichtbar mit Verbindung) und Haupt-Hive
  (nh-hive-prime, hinter Aquilo). Wachen gestaffelt auf (Gleba 60 min nach Entdeckung, Haupt-Hive 180 min +
  Fortschritt 6). Beide zerstört = Sieg (weiterspielen möglich, abschaltbar). **Kaputt ist kaputt.**
- Je Planet drei Plätze `nh-hive-<planet>-<1..3>` („Nauvis 1“ …, Originalfarbe + Nummer), **nur für Missionen**
  (auch „Kolonie zerstören“, Kolonien bauen Schiffe/Invasionen). Invasionen treffen nur echte Planeten.
- Entdeckung: mit Nomad sofort, ohne erst beim ersten echten Abflug. Per Skript erforschte Techs lösen nichts aus.
- **Fortschrittsstufe 0–8** je Force aus hergestellten Wissenschaftspaketen (progress.lua) skaliert Missionen,
  Überfälle, Beute.
- Basen weit weg vom Startpunkt (BASE_DISTANCE), Sperrzone für weiche Landungen (Notlandung überall), Kreis nur für
  Forces, die die Mitte kartiert haben. Basis wehrt sich mit allen Mitteln (Kasernen, Fahrzeug-Wachen, Wellen,
  Truppen zuerst). Fernbeschuss (Artillerie/> 60 Felder) → Zerstörtrupp gegen den Schützen.
- Basen wachsen per Baudrohnen: Mütter/Kolonien endlos (langsamer werdend), Missionen gedeckelt. Wiederaufbau
  zerstörter Gebäude erst nach 2 min, eines je 20 s (User: „repariert zu schnell“).
- Hive-Entwicklung: Skilltree (4 Äste, 27 Stufen) wächst über Zeit, Chat-Meldung, abschaltbar.
- Hive-Labore in Basen mit Paketen aller Art/Qualität; beim Löschen einer Platz-Oberfläche wird Bodenbeute geborgen.
- Beißer und Hive bekämpfen sich. Vulkanus-Würmer auf Plätzen erst ab Fortschritt 7.

### Angriffe
- Forschungs-Angriffe (Gießerei, Mech-Rüstung, Kernkraft, Biolabor, Fusion …) mit Vorlauf und Chat „Ein neues
  Hive-Schiff beginnt mit der Fertigung“; eigene Fertigung der Hives (immer nur ein Schiff je Hive/Force, 20–40 min).
- Startkampf: kleiner Späher, den das Startschiff schafft. Bewusst: Kernkraft Stufe 2, spätere Weltraum-Auslöser Stufe 1.
- Invasionen: Landekapseln, Absturz, weiche Landung → Vorposten mit Wellen. Ziele militärisch zuerst, sonst Gebäude.
- Überfälle mit Zufallsbeute (themenbasiert, Qualität bis legendär, nur selbst Erforschtes) alle 45–75 min, auch
  ERM-Fraktionstrupps (ERM selbst bleibt von der Hauptkarte fern: Nauvis = Beißer, ERM-Überfälle aus).

### Schiffskampf
- Zwei echte Plattformen am selben Ort, Treffer per Skript, 10 s Vorwarnung; Beschuss immer von vorne (FIGHT_SIDE).
- **Feuern per Klick**: Waffe in der Gefechtsleiste wählen, Ziele anklicken/einrahmen; Abklingzeit je Waffenart für
  beide Seiten (COMBAT_PACE 2). Auto-Zielen per Forschung (braucht die 3 Space-Age-Planetenpakete) oder Einstellung.
- Ein Geschoss je Turm (Raketen, Kanonen, Laser …), Gatling/Schrot Streufeuer; Stärke je Turm (power_of) und Qualität
  wirken. Animationen wichtig (Spuren, sichtbare Geschosse). Flammenwerfer nur gegen Enterer. Spezialmunition echt.
- Hubs: Leben ×5, immer abschießbar; Hive-Hubs nehmen doppelten Schaden (hält 2,5×). Hive-Schiff fällt mit seinem Hub.
- Wehrlos (keine Geschütze) → Hive plündert 20 % und zieht ab. Mauerbrecher-Mörser gegen Mauern, Railgun durchschlägt.
- Schilde (Akku, Kondensator, Generator; 2500 J je Schadenspunkt), Blase fängt Geschosse am Rand ab, **Überlast** bei
  zu viel Schaden auf einmal (15 s aus). Hive-Schilde wirken genauso. Blasen je Generator
  von blau (voll) nach rot (leer), ausgefallen fast durchsichtig, eigene wie Hive-Schilde. Hive-Kraftwerke echt angeordnet; zerstört →
  Strom/Schilde weg.
- Enterer: Drohnen von allen Seiten, Soldaten auf dem Fundament (abschaltbar).

### Beute und Wirtschaft
- Hive-Kerne (je Klasse) → Hive-Daten → Hive-Wissenschaft (25 Pakete je Daten, abschaltbar); Beute fliegt sichtbar in
  den Hub (sonst Landeplatz, Figur, wartet im Orbit).
- **Hive-Waffen nur als Fund** (Tresore, Phasen-Beute, Boss, Kreuzer-Wracks, Händler), Qualität nach Fortschritt.
- Missionen mehrphasig (Orbit, Töten, Lager, Halten, Tresor einnehmen, Basis), Ketten ab Stufe 2, Bonus-Gebäude in
  Qualität, Händler danach. Außenposten selbst anfordern (leicht/mittel/schwer, jeder 10. Boss).
- Händler: 8 Waren (4 Gebäude, 2 Sonderware, Ausrüstung, Massenware) + 1 Sonderangebot, Lieferung per Kapsel.
- ERM-Fraktionsbeute (2026-12-05): Zerg → Platzhalter `nh-faction-building`, beim Zustellen (lootfly.expanders) ein
  zufälliges Gebäude in zufälliger Qualität, mit 35 % ein noch gesperrtes (jedes, auch späte; Rekombinator-/Recycling-
  Rezepte zählen nicht).
  Protoss-Kristalle: einmal je Besuch 20 einsetzen → alle Waren −20 %. Organe: Händler kauft sie gegen eine je Besuch
  zufällige Zahlungsware. Kristalle/Organe verderben nicht mehr (data-final-fixes).
  Schiffe: statt Gebäude „Bergungsgut“ `nh-ship-salvage` (lootfly.expanders): je Stück zufällige Ware aus schon
  freigeschalteten Rezepten in zufälliger Qualität.
- Satellit: Silo (Kiste) auf Plattformen, zu jedem freigeschalteten Ort schickbar (Treibstoff/Reisezeit nach
  Entfernung, Logik-Anschluss), Live-Sicht + Sektor-Scan, von Hand steuerbar, keine Lebensdauer, über Hive-Orten
  abschießbar, Upgrades (Optik, Antrieb, Scan, Signal, Treibstoff, Clusterbombe einmal je Satellit).

### Fraktionen (ERM: Zerg, Protoss, Rote Armee; 2026-12-05)
- Generator `tools/shipgen/factiongen.py` (54 Fraktions-Schiffe, Feld `faction`) und `factionbases.py` (Basen s/m/l nach
  Missions-Stufe 0–2/3–5/6–8 + Lager, role "faction"/"faction-camp"). Echte ERM-Gebäude in Stufe 1, die Mod setzt die
  Missions-Stufe ein (erm.level) und würfelt Qualität (config.FACTION_QUALITY, Mauern nie).
- Schiffe: Plattformen der Hive-Force, ERM-Geschütze feuern über faction-ships.GUNS (combat: Typ „turret“). Brut: je
  lebendem Nest 2 Einheiten alle 10 s, landen direkt auf dem Fundament des Spielers (User: „auf meiner Seite“).
  Nie in Hive-Angriffen/Händler (config.resolve, trader). Orbit-Ziel in Phase 1 jeder Fraktions-Mission.
- Missionen und Außenposten (nicht Boss): Hive und jede aktive Rasse gleich oft (factions.roll).
- Basen mit Mauern; Tore `nh-faction-gate-<rasse>` (prototypes/faction-gates.lua): eigene Kollisionsebene, die alle
  Bodeneinheiten außer der Rasse bekommen → eigene Truppen laufen durch, Spieler nicht, kein Skript (User: UPS).
  Zerg: keine Ringmauer, Mauerbögen vor den Kolonie-Nestern.

### Eigene Truppen
- Kaserne (auch im All: Besatzung 25 → 50 per Forschung, steigt bei T.H.U.D-Landung aus, beim Abheben wieder ein),
  Soldaten, Drohnen, Fahrzeuge (aus Original-Zutaten), Robot-Army-Droiden, Flughafen (Aircraft, 1 → 5 Flugzeuge,
  begrenzte Munition, Nachladen + Heilen am Flughafen; Einzel-Anpassungen in ally-vehicles.lua AIR_TWEAKS, z. B.
  Fliegende Festung 500 statt 2000 Wolfram, Leben ×1,25). Kasernen-Upgrades: Tempo, Module, Produktivität, Qualität
  als echte Effekte. Keine Soldaten im All.
- Truppen-Leiste neben der Hotbar: Auswahl je Art, Befehle Angriff (Ziele markieren wie im Schiffskampf), Patrouille,
  Halten (Position), Stopp, Folgen, Wache, Einsteigen, Aussteigen; Umschalt = anhängen. Mit ERM: wer zuletzt befiehlt,
  gewinnt (Nomad-Leiste bleibt sichtbar).

### Spielweise
- Viele Einstellungen (Angriffe, Invasionen, Überfälle, Missionen, Händler, Enterer, Wachstum, Feuern per Klick,
  Sieg, Häufigkeit, Stärke, Schonfrist, Beute-Faktor, Truppen-Höchstzahl, Schilde ab Start …), „jeder soll so spielen
  können, wie er will“. Start: Nomad / Vanilla / Kolonisator-Flotte; optional Game Over beim Verlust des Mutterschiffs.
- T.H.U.D von Anfang an (nh-early-thud). Feste Hub-Leiste im Bildschirm (Deck, Notlandung, Landeplatz, Landen).

## Offen
- Kolonisator-Start: echte Entwürfe statt Platzhalter-Schiffe (ships.build braucht force-Parameter).
- Gebäude „einen Block höher als die Textur“: Screenshot vom User nötig.
- Ohne Leiste mit ERM fehlen Einsteigen/Angriffs-Werkzeug? (im Spiel beobachten). Wellen der ERM-Missionen im Spiel ansehen.
- Balance per `/balance` (Hive-Entwicklung, Hive-Schilde) nach Spiel-Rückmeldung; Mehrspieler nur headless geprüft.
- Idee: Gefangene befreien (werden eigene Soldaten), Decoder für Hive-Daten (verrät Schiffe/Missionsinhalt).
- Später (nur 2.0): jungle-raiders, robot-enemies als Gegner.
- **Veröffentlichung:** Build-Skript (Zip ohne test-ships/, tools/, .git), Beschreibung, Bild, Portal-Seite,
  Namensnennung CMA Graphics. Mit SW-Schiffen nicht veröffentlichbar (Release-Test ohne test-ships war fehlerfrei).
