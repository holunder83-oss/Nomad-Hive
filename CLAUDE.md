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
  Eigene Grafiken per Python/Pillow in tools/gfx/ (Schildblase, cma_square.py für quadratische CMA-Bilder,
  cma_rod.py: Schildgenerator als hoher Tesla-Turm, cma.machine{rod = true}).

## Arbeitsweise
- Wie bei Nomad: eine Stufe auf einmal, danach sagen, was im Spiel zu testen ist (mit fertigen Befehlen).
- Bugfixes sofort committen, Features erst nach Rückmeldung. Andere Claude-Sitzungen arbeiten parallel → nur eigene
  Hunks committen (ggf. `git hash-object` + `git update-index --cacheinfo`).
- Generator (seit 2026-12-05 mehr Vielfalt: Gruppen Schaltraum/Werkstatt/Schmelze/Nachschub/Werft, Bänder/Greifarme/
  Kisten nach Stufe, TIER_PARTS; Schilde decken jedes Feld des Rumpfs ab: cover_shields setzt Generator-Paare gierig
  vor den Geschützen, Radius 11 statt 12 als Rand) (`tools/shipgen/`, erzeugt scripts/ship-designs.lua, scripts/base-designs.lua, locale/*/ship-designs.cfg)
  gehört der Generator-Sitzung. `python tools/shipgen/shipgen.py`, Vorschau `preview.py` (Artifact „Hive-Werft“).
  Seit 2026-12-05 (User: „alle möglichen Sachen generieren“) zusätzlich: `specialgen.py` Sonder-Schiffe mit eigenen
  Klassen (civil, trader, bounty-frigate/-destroyer/-cruiser, colony-2..4, landing-2..4; Feld size_class = Hive-Größe
  für Zähigkeit/Kerne/Verbände) und Rollen-Decks (Frachtraum, Passagier-, Mess-, Bergungs-, Handels-, Kolonie-,
  Landedeck; ROLE_ONLY = nie Zufalls-Extra), Felder civil=<art>/trader/bounty/colony_ship/landing_ship; `findgen.py`
  Fund-Anlagen (role find-village/-crash/-camp/-smuggler/-brood); Fraktionen verdoppelt (36 Schiffe je Rasse, 7 Basen
  je Größe). Mod wählt über config.pick_design(feld, wert) bzw. "class:<klasse>", Ersatz bleibt als Rückfall.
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
- Schiffsstatus-Sender nh-ship-status (scripts/ship-status.lua, ab Schaltungsnetz): Konstant-Kombinator, jede Sekunde
  Ortsmarke gelandet, Stern All, Waffe Kampf, Totenkopf Gegner, Alarm Enterer (Symbole, nicht Buchstaben), Schildgenerator-Signal = Schild-%; Bau/Klon-Ereignisse, storage.nh_status.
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
  zerstörter Gebäude erst nach 2 min, eines je 20 s (User: „repariert zu schnell“): Todes-Geister
  räumt growth.tick ab und setzt sie aus g.queue einzeln neu (sonst bauten Drohnen sie mit Bauteil-Material sofort).
  Grenze (Stufe 0 Bauplan): insgesamt höchstens GROWTH.rebuild.cap 0,5 × Gebäude (g.peak), dann aufgegeben + Meldung.
- Hive-Entwicklung: Skilltree (4 Äste, 30 Stufen) wächst über Zeit, Chat-Meldung, abschaltbar.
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
- Zwei echte Plattformen am selben Ort, Treffer per Skript, 10 s Vorwarnung.
- **Schusslinien** (scripts/lanes.lua, 2026-12-05, User): Gefechtsleiste Schalter „Fokus“ / „Breitseite“ (aktiver mit
  ✔ und Farbe, User: „nicht klar, was gewählt ist“; ohne Waffe = alle) → Ansicht beim Gegner, `nh-lane-tool` bzw.
  `nh-broadside-tool` in der Hand; Waffenwechsel in der Leiste ohne Kamerasprung. Linie ZIEHEN (2.1: event.position =
  Start, cursor_position = Ende; Vorschau über send_pre_selection_events): ziehen = Art des Werkzeugs,
  Umschalt+ziehen = die andere Art, rechts ziehen = Linie der Waffe löschen. Je Geschützart eine Linie (Farbe + Symbol).
  Fokus: Schüsse entlang, Ziele über die Linie verteilt; Breitseite: Plätze über die Länge, quer von links der
  Zugrichtung. Linien-Schüsse fliegen direction_only: treffen das erste Gebäude im Weg, sonst weiter bis aus dem Bild
  (lane_shot, User). Auch direction_only-Geschosse enden am Zielpunkt → Ziel weit hinter das Schiff legen, echter
  Punkt in shield_at (Schild/Punktabwehr). Von Süden (±45°) rastet ein. Linien je Kampf, nur eigene Force sieht sie.
  Feuerleitung (User: „Gegner sollen auch so schießen, jede Kanone von anderen Winkeln“): Hive-Arten und Auto-Zielen
  (Arten ohne eigene Linie, Automatik an) bekommen KI-Linien (lanes.ai_refresh, storage.nh_alines, Winkel ≤ 120°,
  Gatling/Schrot meist Breitseite, sonst Fokus durch Geschütz/Hub, alle 25–45 s neu); Hive-Linien rot „!“ für den
  Angegriffenen, eigene blass „A“. Hive-Taktik je Schiff/Gegner alle 60–120 s neu (User: „nicht immer gleich“):
  mixed/focus (Kreuzfeuer auf ein Ziel)/broadside (eine Seite)/pincer/front. Vorlage (Knopf „Vorlage“, links speichern,
  rechts löschen; storage.nh_lane_tpl, relativ zum Gegner-Rahmen): jeder Kampf beginnt damit (engage, nur freie
  Geschütze). Waffen-Knöpfe: Streifen blau = Fokus-, orange = Breitseiten-Linie. Ohne Linie: von vorne (Spieler) bzw. lanes.side_dir (Rückfall). Weitere Arten (User): Sperrfeuer `nh-zone-tool` (Rechteck, Kreuzfeuer: je Geschütz zufälliger Winkel ≤ 120°, Schüsse landen im Rechteck), Schwenk
  `nh-sweep-tool` (je Salve ein Durchgang in SWEEP_PASS 2 s, Richtung wechselt, dann Pause), Wechselfeuer = Schalter je Waffe (lanes.alternate, combat
  launch_delay: Abschüsse über die Nachladezeit verteilt); Mülleimer löscht alle Linien des Schiffs. Auto-Linien („A“)
  nur im Planmodus sichtbar (Werkzeug in der Hand/Linienart an), gezogene und Hive-Linien im Kampf immer.
  Kampflinien (User): Hub-Knopf (immer, ohne Forschung; Vorlagen-Teil ab Auto-Zielen) links → Kampflinien-Fenster (scripts/lane-window.lua): Gruppen mit Anzahl je
  Geschützart (storage.nh_lane_groups, Entwurf bis „Speichern“), Vorlage speichern/löschen; in der Gefechtsleiste
  Gruppen-Knöpfe, Auswahl "grp:<id>" → eine Linie für die ganze Gruppe (l.group/l.label/l.kinds). nh-fight-lanes aus = alter Kampf. Stabiler Stand davor: tools/backup/kampf-frontal-2026-12-05/.
- ERM-Knöpfe der Verknüpfungsleiste standardmäßig aus (scripts/erm-shortcuts.lua, Spieler-Einstellung nh-erm-shortcuts).
  Einstellung nh-fight-lanes aus = alter Kampf (FIGHT_SIDE). Stabiler Stand davor: tools/backup/kampf-frontal-2026-12-05/.
  Linien-Vorlage je Schiff: Knopf in der Hub-Leiste links unter dem Satelliten-Knopf (gui.lua → battlebar.add_tpl_button)
  ab Auto-Zielen; nicht in der Gefechtsleiste, nicht oben am Rand (User).
- Streuung (2026-12-05, User): keine Fehlschuss-Chance (HIT_CHANCE 1, „nicht genau statt nicht treffen“), nur Zielungenauigkeit AIM_WOBBLE 1,6 (Laser 0,9, Rayleigh, auch Railgun), SPREAD 3,5 (Streufeuer).
- **Feuern per Klick**: Waffe in der Gefechtsleiste wählen, Ziele anklicken/einrahmen; Abklingzeit je Waffenart für
  beide Seiten (COMBAT_PACE 2). Auto-Zielen per Forschung (braucht die 3 Space-Age-Planetenpakete) oder Einstellung.
- Ein Geschoss je Turm (Raketen, Kanonen, Laser …), Gatling/Schrot Streufeuer; Stärke je Turm (power_of) und Qualität
  wirken. Animationen wichtig (Spuren, sichtbare Geschosse). Flammenwerfer nur gegen Enterer. Spezialmunition echt.
- Hubs: Leben ×5, immer abschießbar; Hive-Hubs nehmen doppelten Schaden (hält 2,5×). Hive-Schiff fällt mit seinem Hub.
  Kernreaktoren Leben ×3 (data-updates, alle Forces, User).
- Wehrlos (keine Geschütze) → Hive plündert 20 % und zieht ab. Mauerbrecher-Mörser gegen Mauern, Railgun durchschlägt.
- Schilde (Akku, Kondensator, Generator; 2500 J je Schadenspunkt), Blase fängt Geschosse am Rand ab, **Überlast** bei
  zu viel Schaden auf einmal (8 s aus, User: „15 s zu lange“). Hive-Schilde wirken genauso.
  **Schilde überladen** (Knopf Gefechtsleiste → nh-overcharge-tool, eigene Generatoren anklicken; config.SHIELD_OVERCHARGE:
  6 s Treffer × 0,35 Energie, keine Überlast, Notstart; 40 s Pause). Schwere Hive-Schüsse (Railgun/Kanone/Mörser)
  blinken HEAVY_WARN = 4 s vorher rot auf ihrer Linie (combat warn_heavy, Linie bleibt bis zum Schuss). Blasen je Generator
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
- Wracks (scripts/wrecks.lua, 2026-12-05): besiegtes Hive-Schiff (nicht Händler) wird ein Wrack nur, wenn > 50 % der Gebäude stehen (WRECK.min_standing), Chance linear 10 % → 80 % bei ganz heil (config.wreck_chance; Gefechtsleiste „Schiff n % intakt“ + Chance), explodiert
  nach 60 s (User). Raus aus ships.data, Geschütze/Nester disabled_by_script, Wertvolles markiert (gold = Hive-Waffe,
  Qualitäts-Symbol). Wrack-Leiste oben → „Bergen“ → `nh-salvage-tool`; 3 Drohnen parallel. config.WRECK, nh-wrecks,
  Remote wrecks/wreck_mark/wreck_always.
- Bergung (scripts/salvage.lua): zerlegtes Gebäude = es selbst (Chance, Qualität bleibt, nur mit Rezept) oder Teil der
  Rezept-Zutaten in derselben Qualität; Hive-eigene → Bergungsgut. Am Boden (Vorschlag 7): Hive-Gebäude, von Spieler-
  Force zerstört → Bergungskiste `nh-salvage-crate` (60 %), je Stelle nur einmal (Wiederaufbau gibt nichts),
  config.GROUND_SALVAGE, nh-ground-salvage; fly.salvage nimmt Kisten beim Löschen eines Orts mit.
- Beute-Lager (scripts/loot-tab.lua, User): lootfly.store legt Beute in ein endloses Lager je Force (Knopf oben neben
  Satellit) statt in den Hub; Hive-Kerne/-Daten weiter direkt (config.LOOT_TAB.direct). Klick = Stapel, Umschalt =
  alles → Hub des Schiffs, auf dem man ist (sonst Inventar); Suche mit übersetzten Namen; Löschmodus. nh-loot-tab.
- Schild-Ausfall/Überlast: kein Chat mehr (User), nur Text am Schild (shields.flash).
- Überlast-Grenze je Generator × min(1, 4 / Generatoren auf dem Schiff), mindestens × 0,3 (User: „je mehr Generatoren,
  desto weniger Kurzschluss verträgt der einzelne“), für alle Forces; SHIELD_OVERLOAD.ref/min_factor. Forschung nh-shield-grid-1..3 bzw. Hive-Entwicklung
  „shield-grid“: je Stufe +2 Generatoren ohne Abzug, Untergrenze +0,1 (grid_ref/grid_min).
- Überlast-Ausfall 15 s, Forschung nh-shield-reboot-1..10 je −1 s bis 5 s (ab Stufe 6 mit Planetenpaketen); Hive: 3 Stufen
  je Schildregeneration (shields.down_time).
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
  Soldaten, Drohnen, Fahrzeuge (aus Original-Zutaten), Robot-Army-Droiden, Flughafen (Aircraft, 1 → 25 Flugzeuge, 6 Stufen je +4,
  begrenzte Munition, Nachladen + Heilen am Flughafen; Einzel-Anpassungen in ally-vehicles.lua AIR_TWEAKS, z. B.
  Fliegende Festung 500 statt 2000 Wolfram, Leben ×1,25). Kasernen-Upgrades: Tempo, Module, Produktivität, Qualität
  als echte Effekte. Keine Soldaten im All – außer beim Entern: Besatzung (Bodeneinheiten) steigt aus, wehrt ab, steigt
  nach 5 s Ruhe wieder ein (allies.sortie, storage.nh_sortie, config.ALLIES.sortie).
- Truppen-Leiste neben der Hotbar: Auswahl je Art, Befehle Angriff (Ziele markieren wie im Schiffskampf), Patrouille,
  Halten (Position), Stopp, Folgen, Wache, Einsteigen, Aussteigen; Umschalt = anhängen. Mit ERM: wer zuletzt befiehlt,
  gewinnt (Nomad-Leiste bleibt sichtbar).

### Spielweise
- Viele Einstellungen (Angriffe, Invasionen, Überfälle, Missionen, Händler, Enterer, Wachstum, Feuern per Klick,
  Sieg, Häufigkeit, Stärke, Schonfrist, Beute-Faktor, Truppen-Höchstzahl, Schilde ab Start …), „jeder soll so spielen
  können, wie er will“. Start: Nomad / Vanilla / Kolonisator-Flotte; optional Game Over beim Verlust des Mutterschiffs.
- T.H.U.D von Anfang an (nh-early-thud). Feste Hub-Leiste im Bildschirm (Deck, Notlandung, Landeplatz, Landen).
  Schwimmfundament (User 2026-12-05): Forschung nh-thud-pontoons → unser „Landeplatz wählen“ (thud-land.lua pave) legt
  vor set_landing_site Fundament auf water_tile-Felder (Ammoniak: ice-platform, sonst foundation/landfill); Vorschau-
  Kachel nh-landing-preview-wet. Thud selbst prüft nur water_tile, hat keine Ereignisse → Thuds Platzwahl/Notlandung ohne.

### Abhängigkeiten in Nomad
- Nomad 1.1.4 (2026-12-05, wegen Nomad Hive): Schiffs-Quellen höherer Qualität haben mehr Ergiebigkeit, +30 % pro Stufe
  (legendär 250 %), `scripts/sources.lua` in Nomad.

## Offen
- Kolonisator-Start: echte Entwürfe statt Platzhalter-Schiffe (ships.build braucht force-Parameter).
- Gebäude „einen Block höher als die Textur“: Screenshot vom User nötig.
- Ohne Leiste mit ERM fehlen Einsteigen/Angriffs-Werkzeug? (im Spiel beobachten). Wellen der ERM-Missionen im Spiel ansehen.
- Balance per `/balance` (Hive-Entwicklung, Hive-Schilde) nach Spiel-Rückmeldung; Mehrspieler nur headless geprüft.
- **Bauplan Zivilschiffe/Intel/Satelliten-Plätze/Hive-Schwarm:** `docs/plan-zivil-intel.md` (Stufen 0–6, Entscheidungen
  des Users vom 2026-12-05). Stufe 0–6 und Flottenkämpfe gebaut (5, 6, Flotten warten auf Test im Spiel). Plan damit abgeschlossen.
- Zivilschiffe (Stufe 1, scripts/civil.lua): Force nh-civil (config.CIVIL_FORCE, Waffenruhe mit allen außer Hive),
  ships.spawn(..., {force}), entry.civil. config.is_ai(force) = Hive oder Zivil → feuert selbst, Hub als Ziel, Schilde
  ohne Akkus (combat/shields). Hive-Angreifer greifen Zivile an (combat.tick). Zivil-Abschuss: nur Ladung (early_loot),
  keine Kerne/Wracks/skills.on_defeat; wehrloser Angreifer → Zivil flieht. Kontakt-Fenster (Ansehen/Ignorieren/
  Angreifen), Notruf bei Hive-Angriff, Kampf-Fenster listet Zivile. Einstellung nh-civil-ships, CIVIL in config.
  Remote spawn_civil/spawn_random/civil_status, Hive-Fenster-Knöpfe „Zufälliges Schiff“/„Zivilschiff“.
  Entwürfe aus specialgen.py (civil=freighter/liner/explorer/salvager).
- Stufe 2: Aufträge (civil.make_jobs an Planeten mit Plätzen, Funk-Fenster „Annehmen“ → sites.open_job, Bezahlung als
  site.extra_loot in missions.finish), erster Auftrag im Hive-Fenster (Abschnitt „Aufträge“, FIRST_JOB: Silo + 3
  Satelliten), storage.nh_intel (Spurenbuch, Grundlage Stufe 3). Einstellung nh-civil-missions: an = mission_tick öffnet
  nichts mehr von selbst. Ruf scripts/reputation.lua (REPUTATION: Abschuss −30, Rettung +15, erholt sich 6/h,
  Händlerpreise ×, Anzeige Händler/Funk/Hive-Fenster). Rettung: Hive-Schiff besiegt, das ein Zivilschiff angriff
  (s.hive_foes) → Ladung × stehender Anteil (ab 30 %). Kopfgeldjäger: Force nh-bounty, entry.bounty/only_force, ab Ruf
  ≤ −40 alle 30–50 min, Klasse nach Fortschritt, nur Hive-Force entert. Remote rep/spawn_bounty/accept_job/accept_first/intel.
- Stufe 3 Spurenbuch (scripts/intel.lua): Spur = Pin auf einen Platz, reserviert (storage.nh_intel_reserved, free_slots
  überspringt ihn), Ort bleibt gesperrt, ist aber Satelliten-Ziel (satellites targets/check, oben in der Silo-Liste).
  Satellit kommt an → intel.on_arrival → sites.open_job_at (Mission, Bezahlung), Ort frei. Quellen: Auftrag (statt
  sofortiger Mission), erster Auftrag (Mission sofort + Bonus-Spur), Funk beim Hive-Abschuss 25 %, Wrack-Logbuch 50 %
  (erstes geborgenes Gebäude, wrecks.on_first_salvage), Händler „Hive-Koordinaten“ 10 Hive-Daten je Besuch, Sektor-Scan
  über einem Planeten ohne Kolonie 50 %. config.INTEL. Remote intel_add/intel_arrive.
- Stufe 4 Funde (scripts/finds.lua): sites.on_opened → finds.roll würfelt 1–3 Funde je Mission (site.finds, nur Stelle),
  gebaut erst, wenn eine Spieler-Force den Chunk kartiert (finds.tick alle 5 s; Headless kartiert nicht → Remote
  find_reveal). Stelle auf festen Boden verschoben (land_search). Dorf (Markt nh-civil, Waren gegen Hive-Kerne/-Daten,
  Belagerung 40 %: Trupp wartet, bis eine Figur ≤ 120 Felder nah ist, 5 min halten → Ruf +8), Absturzstelle (Bergungsgut
  + nh-ally-soldier), Lager (Kisten, 50 % Wachen), Brutstätte (Hive-Kaserne + Geschütze, alle 8 min +1, zerstört →
  Kiste mit Kernen), Erzfeld, Funkbake (Figur ≤ 8 Felder → Spur), Schmuggler (nur bei Ruf < −10, nh-bounty-Wachen).
  config.FINDS, Einstellung nh-finds, Remote finds/find_reveal.
- Stufe 5 Hive-Schwarm (scripts/swarm.lua): Missions-Plätze (nicht Kolonien/Mütter) bekommen site.swarm_at = Gründung +
  nh-swarm-hours (10 h; alte Plätze mind. 61 min), Warnungen 60/10/1 min, Restzeit in Missions-Karte und Leiste.
  Fertige Mission → „Schwarm rufen“ (Hive-Fenster, Abschnitt erledigte Plätze, zwei Klicks, 30–60 s). Ankunft: 30 Hive-
  Einheiten um Figuren/T.H.U.D, nach 25 s thud.take_off für gelandete Hubs, laufende Mission → sites.abort(…, {swarm})
  (kein Racheschiff), site.wipe; nach 12 s Figuren aufs Schiff im Orbit (teleport). Bodenbeute nur mit nh-swarm-salvage
  (site.swarm_no_salvage in delete_site_surface). nh-swarm an = cleanup_tick räumt Missions-Plätze nicht mehr still.
  config.SWARM, Remote swarm_now/swarm_call/swarm_status.
- Stufe 6 Kolonien stärker: config.colony_age_bonus(parent) = +1 Stärke-Stufe je COLONY.age_every (120 min,
  Zeitraffer) bis age_max 3, nur lebende Kolonien. Wirkt über sites.bonus (Gegenschlag, Depots), threat.prod_bonus
  (Schiffe, Fertigungspausen), invasions (Wellen/Fahrzeuge) und site.growth.bonus (Wachstum, Meldung colony-stronger).
  Kolonieschiffe je COLONY.ship_grow gegründeten Kolonien eine TIERS-Klasse größer (st.founded_count). Remote colony_age.
- Flottenkämpfe (scripts/fleet.lua, User 2026-12-05): nur Gegner (Hive/Fraktionen) als Verband auf EINER Plattform;
  weitere Schiffe per ships.build mit Versatz + Ersatz-Hub `nh-fleet-hub` (simple-entity-with-force, Hub-Bild, 25000 HP),
  verbunden durch durchsichtige Fundament-Felder `nh-fleet-link` (prototypes/fleet.lua; sonst fielen getrennte Teile
  ab). Größe config.FLEET.size (1–5, Gewichte), +heavy (ab Zerstörer)/boss/mission; Begleiter bis 2 Klassen kleiner,
  Fraktionen über factions.pick; Abstand gap 10–70 (Wurzel → eher groß). Genutzt in threat (Angriffe) und missions
  (Orbit-Ziele mit label; Wachstation allein). combat: Ersatz-Hub-Schaden wie Hive-Hub → storage.nh_fleet_down;
  fleet_tick: gefallener Hub → Schiff im Umkreis m.r zerlegt, Beute je Schiff (ship_loot), echter Hub wird
  unverwundbar; Sieg erst mit dem letzten (dann nh_hub_down). Gefechtsleiste „Verband n/m“. Einstellung nh-fleets,
  Remote spawn_fleet/fleet_status.
- Idee: Gefangene befreien (werden eigene Soldaten), Decoder für Hive-Daten (verrät Schiffe/Missionsinhalt).
- Später (nur 2.0): jungle-raiders, robot-enemies als Gegner.
- **Veröffentlichung:** Build-Skript (Zip ohne test-ships/, tools/, .git), Beschreibung, Bild, Portal-Seite,
  Namensnennung CMA Graphics. Mit SW-Schiffen nicht veröffentlichbar (Release-Test ohne test-ships war fehlerfrei).
