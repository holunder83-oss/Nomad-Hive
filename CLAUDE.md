# Nomad Hive – Factorio-Zusatz-Mod

## Projekt
- Factorio **2.1** mit Space Age. Interner Name `nomad-hive`, Prototyp-Präfix `nh-`, Force `nomad-hive`.
- Ordner `Desktop\Nomad Hive`, Junction `%APPDATA%\Factorio\mods\nomad-hive`.
- Abhängigkeiten: `Thud` (Pflicht, für spätere Landungen), `? nomad` (auch ohne Nomad spielbar, „Quest-Mod“).
- API-Doku lokal: `Factorio\doc-html\runtime-api.json` (z. B. `LuaPlayer.add_pin`).
- `test-ships/` = Schiffs-Blaupausen aus Space Warfare 0.5.1 (studla_2, **ohne Lizenz**): nur lokal zum Testen,
  nie veröffentlichen, nicht ins Zip, nicht auf GitHub (`.gitignore`). Arten heissen `sw-<name>`.

## Entscheidungen des Users (2026-11-28)
- Endgegner: Fabrik-Stationen, die Gegner bauen. Eigener Ort **„Hive“** nach Aquilo-Entdeckung, kleinere
  Mini-Boss-Station **vor Gleba**. Langsamer Start, aber direkt am Anfang ein kleiner Kampf, den das Startschiff schafft.
- Angriffe nach Forschung mit Vorlauf, Chat „Ein neues Hive-Schiff beginnt mit der Fertigung“: Giesserei (leicht),
  Mech-Rüstung, Kernkraft, Biolabor, Fusionsreaktor; dazu kleinere Techs für kleine Angriffe. Grosse Angriffe länger
  Vorlauf, Invasionen (T.H.U.D-Landung, Landekapseln) noch länger. **Noch nicht gebaut.**
- **Schiffskampf** wie Space Warfare, nur besser: zwei echte Plattformen am selben Ort, Treffer per Skript.
  Angreifer kämpfen automatisch (10 s Vorwarnung), Stationen startet der Spieler per Knopf.
  Ideen: Schildsteuerung, Energie verteilen, Railgun zielen. User baut die Gegner-Schiffe später selbst (Blaupausen).
- **Schiffs-Generator (2026-11-28, geplant):** statt Handarbeit viele Hive-Schiffe klein bis gross per Python-Generator
  (eigene Entwürfe, Netz-Blaupausen nur als Vorbild). Nutzen die Mod-Gebäude (Hangar, Mörser, Schilde, Kaserne).
  **Echte Stromversorgung** auf Hive-Schiffen (Solar → Dampf → Kernkraft → Fusion je Stufe), Skript füllt nur
  Brennstoff/Kühlmittel nach; Spieler kann Kraftwerk abschiessen → Schilde fallen aus.
- **Enterer**: Drohnen von allen Seiten, Soldaten per Enterkapsel auf dem Fundament.
- Verworfen: Feindschiff auf der Fläche des Spielerschiffs (Reichweite, Fundament-Probleme), asteroidenartiges Einzel-Objekt.
- Offen: Was passiert, wenn der Spieler keine Geschütze mehr hat (so lassen / Abzug / Plündern) – User unentschieden.

## Stand (1.0.0, nicht veröffentlicht; 0.1.0-Teile unten)
- `prototypes/units.lua`: `nh-soldier` (Spielfigur rot, MG), `nh-drone` (Destroyer rot, Laser, Kollisionsebene `nh_drone`).
- `prototypes/spawners.lua`: `nh-barracks` (Roboport-Look, Soldaten+Drohnen), `nh-hangar` (Drohnen, auf Hive-Schiffen),
  `nh-carrier-scout` (Wrack-Grafik, derzeit unbenutzt).
- `prototypes/projectiles.lua`: Kugeln `nh-shot-*` (Flächentreffer 0,6, Streufeuer), `nh-laser-bolt` (40), Zielwerkzeug `nh-targeting`.
- `scripts/hive-ships.lua`: Hive-Schiff = eigene Plattform (Starterpaket + Aufbau aus `config.SHIPS`, Blaupause oder
  Platzhalter), Startkampf (Späher 3 min nach erstem Schiff mit ≥ 2 Geschützen im Orbit, einmal pro Force).
  Entfernen: `platform.destroy()`, sonst `game.delete_surface`.
- `scripts/combat.lua`: Kämpfe `storage.fights`; jede Sekunde Salven: Gatling 1 Magazin → 10 Kugeln mit Streuung
  (40 % auf Geschütze/Hangars), Raketen gezielt, Laser alle 3 s 3 Blitze (500 kJ aus dem Turm), markierte Ziele zuerst.
  Hive hat unbegrenzt Munition. Besiegt = kein Munitions-/Laserturm und kein Spawner mehr → Beute in den Hub,
  Schiff weg. Wegfliegen beendet den Kampf. Vorwarnung + Alarm + Pin (`add_pin`) unter der Minikarte.
  Enterer alle `boarding.every`: Drohnen (nur solange ein Hangar steht) im Kreis um das Schiff, Soldaten auf Fundament.
- `scripts/movers.lua`: Auf Plattformen bewegen sich Einheiten nicht (keine Schwerkraft) → Skript schiebt Drohnen
  (0,1/Tick) und Soldaten (0,05/Tick, nur über Fundament) jeden Tick zum nächsten Gegner bis Schussweite.
- `scripts/gui.lua`: Fenster „Schiffskampf“ links am Hub: Ansehen, Zielen (im Gefecht), Angreifen (nicht im Gefecht).
- Befehle: `/nh-scout`, `/nh-ship <art>` (ohne Art: Liste). Remote `nomad-hive`: `spawn_ship`, `engage`,
  `spawn_barracks`, `spawn_units`.

## Headless-Test
- Eigener Ordner `scratchpad\hivetest` (Config mit eigenem write-data, Mods: Thud-Zip, Junctions nomad + nomad-hive,
  Test-Mod `nh-test`), `--create`, dann `--start-server` mit `auto_pause = false`; Test-Mod setzt `game.speed = 4`.
- Nomads `create_mothership` erwartet den Force-**Namen** („player“).
- Headless lädt keine Bilder (fehlender Icon-Pfad fiel erst im Spiel auf).
- Ergebnisse: Späher in ~20 s besiegt; Gunship (SW) mit 4 Lasern + 20 Gatlings in ~50 s; Enterer bewegen sich.
- Ohne Nomad (2026-11-28): Starterpaket-Schiff hat nur den Hub (kein Fundament) → ohne Geschütze kein Startkampf (gewollt).
  Mit 4 Gatlings (50 Magazine): Späher kommt nach 3 min, Kampf 10 s später, 3 Späher-Geschütze in ~25 s weg.
  Wegfliegen (space_location ändern) beendet den Kampf; Speichern/Laden mitten im Kampf geht (game.auto_save,
  server_save geht im Test nicht).
- Gefunden und behoben: Hubs fingen Kugeln ab und konnten sterben (Schiff weg) → Hubs nehmen keinen Schiffskampf-
  Schaden (combat.on_hub_damaged, nur Treffer ohne Verursacher; Enterer dürfen). Späher-Aufbau jetzt an den Ecken
  um den Hub. Hive-Feuerrate pro Schiff fire_rate (Späher 0,4). Angreifer ziehen nach duration auch im Kampf ab.
  Mauern fangen Gatling-Kugeln ab (Richtung pro Kampf zufällig, in der Startmeldung).

## Arbeitsweise
- Wie bei Nomad: eine Stufe auf einmal, danach sagen, was im Spiel zu testen ist.

## Waffen und Schilde im Schiffskampf (2026-11-28)
- **Mauerbrecher-Mörser** (prototypes/mortar.lua, scripts/mortar.lua, Wunsch des Users: Mauern sonst zu OP):
  Gatling-Kopie nh-breaker-mortar, Munition nh-breaker-shell (2 Stahl + 2 Sprengstoff), Forschung nach
  Sprengstoff + Militär 2. Im Kampf alle 4 s eine Granate im Bogen (Artillerie-Projektil) auf eine Mauer ±4 Felder,
  Skript-Schaden im Radius 3: Mauern/Tore 300, sonst 30, Hubs nie. Zwei Projektile (Spieler/Hive) für die Force.
  Hive-Schiff breaker (2 Mörser + 2 Gatlings).
- **Railgun** (Space-Age-Turm, Munition railgun-ammo): alle 5 s ein Schuss in gerader Linie aus der Richtung des
  Gegners durch alles hindurch (1200 je Gebäude, Hubs nicht), markierte Ziele zuerst, sichtbare Linie.
- **Flammenwerfer**: im Fernkampf nicht (User einverstanden), wirkt auf dem eigenen Schiff normal gegen Enterer.
  Tesla-Turm ist electric-turret und schießt wie ein Laser.
- **Schilde** (prototypes/shield.lua, scripts/shields.lua, Wunsch des User): Schild-Akku (50 MJ) und großer
  Schild-Kondensator (500 MJ, eigene Forschung nach Kapazität 3) = Akkus mit tertiary, Ausgabe 0 → laden nur aus
  Überschuss. Schildgenerator (Radar-Look, EEI 100 kW Eigenbedarf) schützt einen Kreis (Radius 12, +2 je Stufe
  „Schildreichweite“ 1–3); eigener Speicher 20 MJ (+25 % je Stufe „Schildkapazität“ 1–3). Jede Sekunde wird der
  Schiffsakku gleichmäßig auf die Generatoren verteilt. Treffer (Geschosse ohne Verursacher, Railgun, Mörser) zahlt
  der abdeckende Generator mit dem meisten Speicher (5 kJ je Schadenspunkt); leer → Schild fällt aus (Chat-Meldung),
  wieder an ab 25 %. Kreise im Gefecht blau/rot. Kampf-Fenster: Schiffsakku MJ, Balken, aktiv/ausgefallen.
  Skript-Schaden über shields.direct_damage (Flag storage.nh_direct, damit nicht doppelt abgefangen).
- Hangar spawnt nicht mehr selbst (Wunsch des Users: Drohnen nur auf dem Spielerschiff).
- Headless: Mörser-Granaten treffen den Mauerring; Railgun feuert; Akkus laden 0 → 227 MJ aus Überschuss,
  Generatoren voll, Treffer außerhalb der Kreise beschädigen weiter.

## Hive-Orte pro Planet (User, 2026-11-29)
- **Jeder Planet bekommt einen Hive** (z. B. „Vulkanus-Hive“), Stärke wächst mit dem Planeten. Eigener Ort nahe
  dem Planeten (wie Space Warfare oberes/unteres Orbit): oben Hive-Station = Schiffskampf, unten Oberfläche mit
  Hive-Basis, Angriff per T.H.U.D-Landung. Technisch eigener Planet mit Oberfläche (sonst keine Landung).
- Idee „Hive-KI“: Basis baut sich langsam selbst aus (regelbasiert, gedeckelt). Details offen.
- **Die Bodenbasis ist der Produktionsort** (User): Dort werden die Hive-Schiffe dieses Planeten gebaut, die Station
  im Orbit bewacht sie. Erst wenn die Basis zerstört ist, kommen keine neuen Schiffe mehr von diesem Planeten.
- **Kaputt ist kaputt** (User): ein zerstörter Hive kommt nie wieder. Alle Hives weg = Ruhe.
- **Die Basis wehrt sich mit allen Mitteln** gegen die Landezone (Soldaten, Drohnen, Geschütze).
- Eigene Soldaten für den Spieler: eher nicht (ein Spieler schafft eine Basis auch allein), höchstens später.
- **Knotenpunkt verschwindet** nach Zerstörung (User): force.lock_space_location, aber erst wenn niemand der Force
  mehr unten steht; Plattformen im Orbit vorher per space_location zum Mutterplaneten. Noch nicht gebaut.
- **Gebaut (Schritt 1):** prototypes/hive-planets.lua – Kopie jedes Planeten als nh-hive-<planet> (rot getönt,
  kleiner, distance +1,2, ohne Beißer/Pentapoden/Dämonen/Würmer), Verbindung <planet>-nh-hive-<planet> (3000 km,
  braucht icons). Gesperrt bis /nh-hive-unlock [planet] bzw. Remote unlock_hive(force, planet).
  Headless (auch mit Nomad): Orte laden, Freischalten geht, Thud-Notlandung auf nh-hive-vulcanus läuft
  (Vulkanus-Boden, ohne Dämpfer = Absturz mit Wrack, wie bei Thud üblich). Eigener Test: Scratchpad hivetest.
- **Test-Aufbau (User-Wunsch):** scripts/hive-sites.lua, config.SITES (default: SW-Gunship als Station und Basis).
  Beim Freischalten: Wachstation = ships.spawn(..., {station = true}) – greift Ankömmlinge an, ohne Verweildauer,
  besiegt = nie neu. Basis = ships.build(surface, def, offset) am Boden bei (0, 0), Umgebung 40 Felder geräumt,
  Geschütze alle 5 s mit Munition aufgefüllt. Headless: Basis 304 Gebäude, zerstört 3 Spieler-Geschütze am Boden
  in ~30 s; Station fällt gegen 12 Gatlings (Uran) in ~40 s, 7 Gatlings verloren. Basis zählt noch nicht als
  „zerstört“ und baut noch keine Schiffe.
- **Landesperrzone** (User): nur für weiche Landungen (Notlandung kostet die Triebwerke, darf überall hin).
  Radius = weitestes Hive-Gebäude + config.NO_LAND_MARGIN (30), roter Kreis am Boden. sites.tick schiebt alle 5 s
  den Thud-Landeplatz (get/set_landing_site) von Spielerschiffen am Hive-Ort an den Rand + Meldung.
  Headless: Gunship-Basis → Radius 55, Landeplatz (6, 6) → (42, 42), Plätze außerhalb bleiben.
- User: Thud ist fester Bestandteil, Hive-Orte müssen von Nauvis aus erreichbar sein.

## Aufklärung per Satellit (User, 2026-11-29, noch nicht gebaut)
- Teurer Satellit, bringt viel: sehr großer Teil eines Planeten **dauerhaft live sichtbar** (Idee: verstecktes
  Radar-Gebäude auf der Oberfläche mit großem Live-Bereich); geht nach langer Zeit kaputt (Warnung vorher).
- Start per Raketensilo oder im All über ein eigenes Gebäude (Startrampe auf der Plattform).
- Auf Hive-Orten kann er **abgeschossen** werden (User mag das).
- Liefert **Infos über feindliche Schiffe im System**: Hive-Schiffe am Planeten, laufende Fertigungen mit Ankunft.
- Ortet die Hive-Orte (Vorschlag: Hive erscheint erst nach Scan auf der Sternenkarte).
- **Nauvis-Hive wird nach dem ersten gewonnenen Weltraumkampf aufgedeckt** (User), die anderen per Satellit.
- Vorschlag Kosten: u. a. 10 Hive-Daten (Hive-Daten gibt es bisher nur aus Hive-Kernen besiegter Hive-Schiffe).

## Offen / Ideen (Stand 2026-11-28)
- **Ohne Nomad „unter dem Radar“** (User): Startkampf erst, wenn man entdeckt wird – Vorschlag: wenn das erste
  Schiff Nauvis verlässt.
- **Beute mit Sinn** (Punkt 7, User „supergenial“): Hive-Teile, mit denen man etwas freischaltet.
- Angriffe nach Forschung, Stationen (Mini-Boss vor Gleba, Hive), Invasionen, eigene Schiffsentwürfe, Hive-Schilde.

## Angriffe nach Forschung, Beute, Entdeckung (2026-11-28)
- scripts/threat.lua: on_research_finished (nicht by_script, einmal pro Force/Tech) → Chat „Ein neues
  Hive-Schiff beginnt mit der Fertigung“ + Ton, Erinnerung bei halber Zeit und 1 min vorher, dann ships.spawn
  beim größten Schiff der Force im Orbit (sonst warten). Auslöser/Stufen/Vorlauf in config.TRIGGERS, Stufen
  config.TIERS = scout, raider, breaker, warship; +1 Stufe je 4 erlebte Angriffe (außer fixed, Gießerei).
  Kampf-Fenster zeigt laufende Fertigungen. Befehle /nh-threat <tech>, /nh-skip; Remote trigger, skip,
  set_time_scale.
- Einstellung nh-time-scale (runtime-global, Standard 1): teilt Startkampf-Wartezeit und Vorlauf
  (config.ticks), **nicht** die Verweildauer der Hive-Schiffe (sonst ziehen sie im Test ab, bevor sie fallen).
  Andere Mods dürfen die Einstellung nicht schreiben → Remote set_time_scale.
- Neue Platzhalter: raider (6 Gatlings, 1 Raketenturm, Hangar), warship (8 Gatlings, 2 Raketen, 2 Mörser,
  Railgun, 2 Hangars).
- **Beute** (prototypes/loot.lua): Hive-Kern (Späher 2, Mauerbrecher 5, Plünderer 6, Kriegsschiff 20) →
  Rezept „Hive-Kern analysieren“ (ab Start, Assembler 2+, 30 s) → 5 Hive-Daten. Erste Hive-Daten lösen die
  Trigger-Forschung „Hive-Analyse“ aus, Voraussetzung für „Schildgenerator“. Schildgenerator-Rezept +5 Hive-Daten,
  Kondensator +20. Rezepte in 2.1: categories = {...}, nicht category.
- **Ohne Nomad unter dem Radar**: ships.discovered(force) – mit Nomad immer, sonst erst wenn ein Schiff der Force
  losfliegt (on_space_platform_changed_state → on_the_path, Meldung). Vorher erforschte Auslöser werden gemerkt
  und nach der Entdeckung eingeplant. Startkampf zählt erst ab Entdeckung.
- Richtung im Schiffskampf jetzt gegenüber (User: „meine Schüsse kommen von hinten, seine von rechts“).
- **Schiffs-Generator** (andere Claude-Sitzung, tools/shipgen/, erzeugt scripts/ship-designs.lua): Einträge
  werden in config.SHIPS gemischt; build() kann tile_rows = {u0, v0, rows} und entities = {{name, u, v,
  direction}}; Strommasten werden nach dem Bau verkabelt. Diese Dateien gehören der anderen Sitzung.
- **Generator pausiert (User, 2026-11-29):** erst alle Nomad-Hive-Gebäude fertig bauen, dann den Generator
  einmal darauf anpassen (sonst ständig nachführen). Bis dahin tools/shipgen/ nicht weiterentwickeln.
- Headless: Gießerei → Späher nach 10 s (Zeitraffer 60), Mech-Rüstung → Plünderer nach 20 s, beide plus Startkampf
  besiegt, Hive-Kerne im Hub.

## Version 1.0.0 (2026-11-29, nicht veröffentlicht)
- Hive-Orte pro Planet mit SW-Schiffen (config.SITES, je Art Liste – erste vorhandene zählt, ohne test-ships
  Platzhalter): Nauvis Drone/Gunship, Vulkanus Gunship/Ambusher, Gleba Ambusher/Inquisitor, Fulgora
  Inquisitor/Enforcer, Aquilo Enforcer/Calamity (Station/Basis). **Mit SW-Schiffen nicht veröffentlichbar.**
- Nauvis-Hive: sites.on_won über combat.on_won (erster gewonnener Kampf). Station-Beute 30 Kerne
  (entry.loot), Basis zerstört (keine Geschütze, Kaserne, Hangar) → 60 Kerne + 20 Daten am Boden, Meldung,
  Ort gesperrt, sobald niemand der Force dort ist (Orbit, Figur, thud-landed-hub). SW-Schiffe 4 Kerne.
- Satellit: scripts/satellites.lua, prototypes/satellite.lua. Startrampe (Platzhalter-Grafik: lila Stahlkiste,
  nur im All) setzt aus, wenn das Schiff an einem Planeten hält (einer je Force/Ort). Auge = verstecktes Radar
  (void, nearby 12 Chunks, unzerstörbar) bei (0, 0) bzw. am Hive-Ort neben der Sperrzone. Scan
  config.SAT_SCAN → sites.reveal. Über Hive-Ort mit Station: Abschuss nach SAT_SHOT_DOWN. Lebensdauer SAT_LIFE
  (15 h), Warnung 30 min vorher. Kampf-Fenster zeigt Satelliten, Restzeit und Hive-Schiffe am Ort.
  Forschung nh-recon-satellite (nach Hive-Analyse + Weltraumplattform), Satellit kostet u. a. 10 Hive-Daten.
- Headless: Nauvis-Hive nach Sieg über Späher aufgedeckt; Satellit über Vulkanus ortet Vulkanus-Hive
  (Ambusher-Basis 316 Gebäude, Sperrzone 72); Satellit über Vulkanus-Hive nach 2 min abgeschossen; Nauvis-Basis
  zerstört → 80 Beutehaufen, Ort gesperrt. **Headless kartiert gar nichts** (auch kein Vanilla-Radar,
  force.chart) → Live-Sicht nur im Spiel prüfbar.
- **Hives bauen die Schiffe** (User, 2026-11-29): threat.schedule wählt den Hersteller – Hive des Planeten, an dem
  das größte Schiff der Force steht (auch am Hive-Ort selbst), sonst der schwächste lebende in config.HIVE_ORDER;
  keiner mehr = kein Angriff (Meldung). Stufe + SITES[hive].tier_bonus (Nauvis 0, Vulkanus/Gleba 1, Fulgora 2,
  Aquilo 3). SW-Schiffe verlängern config.TIERS (gunship … enforcer). Hive zerstört → laufende Fertigungen
  abgebrochen (Meldung). Lebt = sites.alive (auch unentdeckt). Meldungen/Fenster nennen den Hive; Schiffsnamen
  mit Rückfall auf den internen Namen (threat.ship_name). Headless: Mech-Rüstung bei Vulkanus → breaker vom
  Vulkanus-Hive; Basis zerstört → beide Fertigungen weg; Fusion danach → warship vom Nauvis-Hive, kam an.
- **Eigene Fertigung der Hives** (User: „Bauen braucht auch Zeit, nicht zu viel“): threat.idle_tick (alle 10 s).
  Jeder lebende Hive baut von sich aus, sobald die Force entdeckt ist, der Startkampf vorbei ist und die Force
  ihn aufgedeckt hat oder ein Schiff an seinem Planeten/Hive-Ort hat. Immer nur ein Schiff je Hive und Force:
  erste Fertigung nach 20–40 min, Bauzeit 15–25 min, nach Ankunft Pause 25–40 min (config.IDLE, Zeitraffer gilt;
  Pausen 10 % kürzer je tier_bonus). Stufe 1 + tier_bonus + 1 je 3 h aktiv. Ziel: Schiff am Planeten/Hive-Ort,
  sonst das größte. Meldung threat-idle-started, sonst wie Forschungs-Angriffe (Erinnerungen, Abbruch).
  Headless (Zeitraffer 60): Nauvis Späher → später Plünderer, Vulkanus Plünderer → Mauerbrecher, kommen
  abwechselnd. Im Zeitraffer stapeln sich unbesiegte Schiffe (Verweildauer wird nicht geteilt), im Spiel nicht.
- **Bodenabwehr** (User: „wehrt sich mit allen Mitteln“): beim Bau 2 + tier_bonus Kasernen im Ring um die Basis
  (zählen für „zerstört“). sites.defend alle 5 s: nächstes Ziel einer Gegner-Force im Umkreis Sperrzone + 200
  (kein Strommast) → Meldung einmal, jede Minute (−10 % je tier_bonus) eine Welle: 4 + 2 × tier_bonus neue
  Einheiten aus den Kasernen (×1,5 näher als Sperrzone + 40; max. 80 Einheiten) plus alle Einheiten um die Basis,
  als Gruppe attack_area aufs Ziel (config.DEFENCE). Headless Vulkanus-Hive (3 Kasernen) gegen 4 Geschütze in
  110 Feldern: Wellen kommen an (7 bzw. 4 Einheiten am Ziel), nach 4 min 2 Geschütze weg; heimkehrende
  Einheiten sammeln sich bis zur nächsten Welle bei der Basis.
- **Haupt-Hive „Hive“** (nh-hive-prime, Parent-Schlüssel `prime`): eigener Planet 8 hinter Aquilo, Gelände wie
  Vulkanus (dunkelrot, ohne Dämonen), Verbindung aquilo-nh-hive-prime 30000 km. Aufgedeckt durch die Forschung
  planet-discovery-aquilo (sites.on_research_finished, auch by_script). SITES.prime: Catastrophe als Station und
  Basis, tier_bonus 4 (6 Kasernen), letzter in HIVE_ORDER. Zerstört → sites.victory: game.set_win_ending_info +
  set_game_state{game_finished, player_won, can_continue = true}; die übrigen Hives bauen weiter.
- **Blaupausen selbst gelesen** (ships.blueprint_parts: helpers.decode_string + json_to_table, Cache je Text):
  unbekannte Gebäude (SW „fire-control-system“) werden übersprungen – mit import_stack scheiterte Catastrophe ganz.
  Headless: alle Hives bauen (Basis/Station): Nauvis 306/116, Vulkanus 319/304, Gleba 922/316, Fulgora 1683/919,
  Aquilo 2552/1681, Haupt-Hive 2564 mit Sperrzone 150; Haupt-Hive zerstört → finished_but_continuing.
- **Invasionen** (User: „endlich“; drei Arten): scripts/invasions.lua, prototypes/invasion.lua.
  pods = Landekapseln (Artillerie-Projektil nh-drop-pod, Skript-Effekt → 3–5 Soldaten/Drohnen + Wrack, greifen an);
  crash = Hive-Schiff per thud.emergency_land{confirmed, forced}; landing = thud.set_charge(1e18) + soft_land
  (keine Dämpfer nötig). Schiffe = ships.spawn(..., {invader = true}) (kein Schiffskampf-Angreifer).
  Landeplatz: 40–80 Felder (+ Schiffsgröße) neben einem Gebäude der Force, frei von ihren Gebäuden, kein Wasser.
  Nach land_wait (45 s) Vorposten: Kasernen (Absturz 1, Landung 2+), Überlebende beim Absturz, alle 90 s Wellen,
  Munition unbegrenzt; ohne Geschütze/Kaserne → zerstört, Beute 5/12 Kerne. Ziele: militärisch zuerst, sonst
  nächstes Gebäude. Auslöser: Kernkraft → pods, Biolabor → crash, Fusion → landing (Zielplanet = meiste Gebäude
  mit lebendem Hive, der baut); jede 3. eigene Fertigung eines Hives wird Invasion seines Planeten (ab 20
  Gebäuden), Arten nach tier_bonus. Vorlauf × 1,5. Remote invade(force, art, planet, kind), outposts().
  Headless Nauvis (66 Assembler, 8 Geschütze): alle drei Arten kommen an, Absturz-Gunship behält ~300 Gebäude,
  Vorposten schicken Wellen, Geschütze nach ~2 min weg, danach Fabriken.
- **Ziele der Invasions-Einheiten** (User: „auch neutrale Gebäude“ = Öfen, Bänder, also nicht-militärische
  Gebäude des Spielers): nächstes militärisches Ziel (attack_area) oder nächstes feste Bauwerk der Force (Befehl
  attack auf genau dieses), Suchradien config.INVASION.search 40 … 10000, nichts gefunden → 1 min Pause je
  Oberfläche. inv.regroup alle 5 s: Kapsel-/Überlebenden-Einheiten (storage.nh_raiders) ohne Gruppe oder mit
  fertiger Gruppe → Trupps zu 3, jeder ein anderes Ziel. Headless: 16 Einheiten zerstören 17 Öfen + 85 Bänder in
  ~2 min. Neutrale Force lässt sich nicht zum Feind machen (set_cease_fire wirkungslos) – nicht nötig.
  Invasions-Befehl meldet Gründe (invasion-fail-*), Anker = jedes feste Bauwerk der Force. Wracks der Kapseln
  gehören der Hive.
- **Festhängende Trupps** (User: „viele stecken nach dem ersten Gebäude fest“): regroup erfasst jetzt alle
  Hive-Einheiten auf Spieler-Planeten (nicht nh-hive-*, keine Plattformen), nicht nur gemerkte. Trupps in
  storage.nh_squads (Gruppe, Ziel, letzte Bewegung); frei = keine Gruppe, Gruppe fertig/ohne Befehl, Ziel weg, oder
  20 s ohne Bewegung und ohne Kampf (stuck_ticks) → Gruppe auflösen, neu verteilen. Headless: dichte Ofen-/Band-
  Blöcke an zwei Orten (220 Felder auseinander, 182 Öfen, 364 Bänder) von 18 Einheiten in 10 min ganz zerstört.
- **Beißer gegen Hive** (User): keine Waffenruhe mehr zwischen Hive und `enemy` (invasions.relations, alle 5 s,
  überschreibt control.hive_force; abschaltbar config.INVASION.biters_fight). Hive-Ziele nur noch militärische
  Ziele der Spieler-Forces (find_entities_filtered is_military_target), Nester werden nicht gesucht. Trupp näher als
  nest_alert (60) an einem Nest → Beißer im Umkreis nest_guard (40) ohne Gruppe greifen ihn an (je Nest alle 20 s).
  Headless: Trupp aus 9 Soldaten an einem Nest vorbei → Beißer dort greifen an und fallen, fernes Nest bleibt ruhig.
- Noch nicht: Raketensilo-Start,
  Haupt-Hive nach Aquilo, Ausbau-KI.

## Kraftwerke auf Hive-Schiffen (2026-11-29)
- User-Entscheidung: Kraftwerke müssen nicht wirklich laufen, aber sinnvoll angeordnet sein (Rohre, Wärme, Dampf)
  und beim Zerstören muss der Strom weg. Lieber **mehrere kleine Module** als ein großes Kraftwerk.
- Generator (`tools/shipgen/shipgen.py`, `power_module`/`place_power`): Späher/Korvette Solar + Akkus;
  Fregatte 1 Paar Kernkraft-Module, Zerstörer bis 2 Paare, Kreuzer 2 Paare Fusion. Modul Kernkraft (7x12):
  Reaktor → Wärmetauscher → Dampfturbine, Wasser aus Tank über Rohre. Modul Fusion (7x18): heißer Tank + Rohr,
  2 Fusionsgeneratoren, Fusionsreaktor, Kühlmittel-Rohre zum kalten Tank. Gespiegelt; Rand ohne Gebäude mit Rohranschluss.
- Mod: `prototypes/power-core.lua` (unsichtbare EEI `nh-hive-power-core`), `scripts/hive-power.lua`: je Turbine
  5,8 MW / Generator 50 MW ein Kern, gekoppelt an nächsten Reaktor (+ Wärmetauscher). Turbine/Tauscher/Reaktor
  stirbt → Kern weg; letzter Kern weg → Meldung `nomad-hive.power-lost` an den Gegner. Aufruf am Ende von ships.build.
- Headless geprüft: alle Anschlüsse verbunden, Wärme kommt an, Laser haben Strom, Teil-/Totalausfall wirkt
  (Akkus nach 2 min leer). Achtung 2.1-API: `entity.fluidbox_neighbours` / `fluids_count` statt `entity.fluidbox`.

## Hive-Fahrzeuge (User, 2026-11-29: „Fahrzeuge aller Mods auch für die Hive“)
- data-final-fixes.lua → prototypes/hive-vehicles.lua: jedes `car` (aller Mods, auch Vanilla Auto/Panzer) wird
  Einheit `nh-v-<name>` (Vorlage nh-soldier, Wanne + Turm als Ebenen rot getönt, Turm-Einzelbilder per
  repeat_count, max_advance angeglichen; Leben/Widerstände/Kollision vom Fahrzeug; Angriff = erste Bordwaffe mit
  Munition der passenden Kategorie, Flammenwerfer-Ströme gehen; Tempo 0,2 → 0,07 je nach Leben). Turm dreht mit
  der Wanne. `spider-vehicle` bleibt echt. Robot-Army-Droiden (droid-rifle/smg/rocket/flame, terminator) direkt.
  Liste nach Stärke (score) als mod-data "nh-vehicles".
- scripts/hive-vehicles.lua: veh.pick(tier_bonus) aus Stärke-Bändern (config.VEHICLES.bands), Spinnen ab
  tier_bonus 2. Spinnen: vehicle_automatic_targeting_parameters, Munition/Brennstoff nachfüllen, Autopilot vor das
  nächste Ziel (spider_keep 14), Wachen mit home/leash kehren heim. veh.tick läuft in invasions.regroup.
- Einsatz: Kapseln mit pod_chance (10–50 % je Bonus) als Fahrzeugkapsel; Vorposten laden beim Landen Fahrzeuge
  aus (Landung 1 + Bonus/2 + 1, Absturz Bonus/2 + 1), je Welle 35 % ein Fahrzeug; Hive-Basen 2 + tier_bonus Wachen.
- Headless (AAI-Fahrzeuge + Robot Army): 12 Fahrzeuge in der Liste (Droiden → Chaingunner → Auto → Tumbler →
  Flammenpanzer → Panzer/Laserpanzer → Spidertron). Auto, Panzer, Chaingunner, Flammen- und Laserpanzer fahren
  und zerstören Öfen; Haupt-Hive: 4 Spidertrons + 2 Tumbler, Spinnen zerstören Geschütze am Rand und kehren heim.
- Achtung Aquilo-Hive: Boden ist fast nur Ozean (Kopie von Aquilo) → Platz nur auf dem Fundament der Basis,
  Landen dort schwierig. Offen.
- Empfohlen (info.json, optional): AAI-Fahrzeuge, Bob's Warfare, Robot Army, Heavy Gun Turret, Modular Turrets.
  Im Schiffskampf schießen fremde Munitionsgeschütze nur mit Munition aus config.AMMO_SHOTS.

## Wachstum der Hive-Basen (User, 2026-11-29: „Arbeiterdrohnen bauen die Basis langsam größer“)
- prototypes/hive-growth.lua (in data-final-fixes): nh-hive-roboport (rot, void-Energie, keine Heizung, Logistik
  32 / Bau 64), nh-hive-construction-robot (keine Energie nötig, Tempo 0,08), nh-hive-storage (96 Felder).
- scripts/hive-growth.lua: growth.init beim Bau der Basis (Roboport + Lager + 20 + 5 × Bonus Drohnen,
  force.create_ghost_on_entity_death = true → Zerstörtes wird wieder aufgebaut). growth.tick (aus sites.tick):
  alle `every` (6 min, −10 %/Bonus, Zeitraffer) ein Bauteil am Ring (Geschütze, Mörser, Raketen, Kaserne – Kaserne
  setzt das Skript nach Fertigstellung, Mauerring mit Lücke im Süden); außer Reichweite → erst Roboport in
  Reichweite des nächsten. Auf Wasser erst Fundament-Geister. Lager füllt das Skript mit allem, was Geister
  brauchen. Bauteil fertig → Sperrzone wächst mit (Kreis-Radius aktualisiert). Höchstens 4 + 3 × Bonus Bauteile.
  Basis zerstört → growth.shutdown (Drohnen, Roboports, Lager, Geister weg).
- Absicherung assist: Geister, die nach 90 s nicht gebaut sind, setzt das Skript selbst (Drohnen bauen Fundament
  auf dem Ammoniak-Ozean und Todes-Geister nicht zuverlässig – Ursache unbekannt, Netz/Material/Platz passen).
- Hive-Planeten: entities_require_heating = false (Aquilo-Hive fror sonst ein: Roboport ohne Netz).
- Headless (Zeitraffer 10): Vulkanus-Hive baut in 8 min 5 Bauteile + 2. Roboport, Sperrzone 76 → 92, zerstörtes
  Geschütz wieder aufgebaut; Aquilo-Hive legt Fundament-Brücken (128 Felder) und Roboports übers Wasser.
- Missions-Planeten (User: „dazu wären super cool“) – geplant, noch nicht gebaut: vorab 6–8 versteckte Plätze,
  Signal → Platz erscheint mit frischer Oberfläche und Aufgabe, gewonnen → Beute, Platz weg, Oberfläche gelöscht.

## Zwei Mütter, Kolonien (User, 2026-11-29 – ersetzt „jeder Planet hat einen festen Hive“)
- Nur zwei feste Hives (config.MOTHERS): **Gleba-Hive** (nh-hive-gleba, Mini-Boss) und **Haupt-Hive** (prime).
  Aufgedeckt, wenn die Entdeckung von Gleba/Aquilo erforscht ist; mit Nomad (dort schon zu Beginn erforscht)
  erst, wenn ein Schiff der Force einmal an Gleba/Aquilo war (mother_reveal_tick, alle 30 s). Zerstört = für
  immer; beide zerstört = Sieg. Gleba-Hive prod_bonus 0 (milde Angriffe), Haupt-Hive 3.
- **Kolonien** (User: „unlimitiert, aber es passiert nicht so viel“; Nauvis darf kolonisiert werden): die übrigen
  Hive-Orte (Nauvis, Vulkanus, Fulgora, Aquilo) sind Kolonie-Plätze. Wache Mutter schickt erst nach 2–3 h, dann
  alle 4–6 h ein Kolonieschiff (config.COLONY, Zeitraffer gilt) an einen freien Platz; es steht 10 min im Orbit
  des Zielplaneten (invader, abfangbar → keine Kolonie, Meldung), dann gründet es: kleine Basis (seed „scout“,
  Station Drone/scout), wächst mit den Baudrohnen. Kolonien bauen Schiffe/Invasionen (tier_bonus ihres Planeten).
- **Versteckt**: Kolonien und Kolonieschiffe sieht man erst, wenn man sie entdeckt (User: „Radare bekommen eine
  Suchfunktion“): alle 5 min je Force base_chance 2 % + 3 % je Radar der Force auf dem Planeten (max 60 %);
  Satellit über dem Planeten = sicher. Entdeckt → Ort auf der Sternenkarte bzw. Meldung zum Kolonieschiff.
- Zerstörte Kolonie: Beute, Ort weg (wie bisher), nach 6 h Sperrzeit Oberfläche gelöscht, Platz wieder frei.
- Angriffe: Hersteller wie bisher (Kolonie am Planeten des Schiffs, sonst schwächster lebender Hive – ohne
  Kolonien die Gleba-Mutter). Invasionen treffen den Planeten mit den meisten Gebäuden; Hersteller ist die
  Kolonie dort, sonst die erste lebende Mutter. sites.on_won deckt nichts mehr auf.
- Headless (Nomad, Zeitraffer 60, 10 Radare auf Nauvis): Gleba-Hive nach Besuch aufgedeckt, Kolonien nach 3, 10,
  15, 20 min (Vulkanus, Nauvis, Aquilo, Fulgora), Kolonieschiff sichtbar, Nauvis-Kolonie per Radar entdeckt,
  Kolonien wachsen (z. B. Aquilo 90 → 452 Gebäude).

## >>> WEITERMACHEN HIER (Stand 2026-11-29, Ende der Sitzung) <<<
- Alles bis „Zwei Mütter, Kolonien“ ist gebaut, headless getestet und lokal committet (nicht gepusht, nicht
  veröffentlicht; Version 1.0.0 enthält SW-Schiffe aus test-ships → so nicht veröffentlichbar).
- **Parallel arbeitet eine andere Claude-Sitzung** am Hive-Kraftwerk: control.lua, data.lua, scripts/hive-ships.lua,
  locale/*/nomad-hive.cfg, prototypes/power-core.lua, scripts/hive-power.lua und ihr CLAUDE.md-Abschnitt
  „Kraftwerke auf Hive-Schiffen“ – nicht anfassen, nicht mitcommitten. Eigene CLAUDE.md-Abschnitte wurden per
  `git hash-object` + `git update-index --cacheinfo` gestagt (HEAD + eigener Abschnitt), damit ihr Teil draußen bleibt.
  Deshalb laufen neue Ticks über bestehende Aufrufe (sites.tick, invasions.regroup) statt über control.lua.
- Headless-Test dieser Sitzung: Scratchpad `hivetest` (eigener Port 34217 in run.ps1, weil der andere Test-Server
  den Standardport belegt). Mods dort: Thud, nomad, nomad-hive (Junction), nh-test, AAI-Fahrzeuge, robotarmy.
- **Idee Satellit neu (User, 2026-11-29, noch nicht gebaut):** scannt langsam wie ein Radar die ganze Karte
  (Sektor-Scan statt nur fester Live-Fläche) und lässt sich von Hand steuern, um schnell zu erkunden. Vorschlag:
  Steuer-Werkzeug (Klick auf die Karte → Auge fliegt hin, deckt live auf), Forschungen: Optik (größerer Live-
  Radius, je Stufe eigenes Auge-Prototyp), Antrieb (schneller), Weitwinkel (schnellerer Sektor-Scan).
- **Missions-Planeten: Grundform gebaut** (siehe Abschnitt „Missionen“). Nächster Schritt: mehr Aufgaben-Arten
  (Werft vor Fertigstellung zerstören, Wrack bergen, Station in Zeit X), eigene Belohnungen je Art.
  User mag, dass Hive-Orte aussehen wie „nur Orbit wechseln und auf dem gleichen Planeten landen“.
- Weitere offene Punkte: Schiffskampf feuert fremde Munition nicht (config.AMMO_SHOTS erweitern / aus Munitions-
  schaden ableiten); Raketensilo-Start des Satelliten; eigene Grafik der Startrampe; Schiffe sichtbar vor Abflug
  beim Hive; Generator (tools/shipgen) erst nach allen Gebäuden wieder aufnehmen; Bob's Warfare ungetestet
  (braucht boblibrary); Drohnen bauen Fundament/Todesgeister nicht selbst (assist-Notlösung, Ursache offen).
- Im Spiel noch nicht geprüft (headless geht nicht): Satelliten-Live-Sicht, Aussehen der Hive-Fahrzeuge (Turm dreht
  mit Wanne), Baudrohnen, Sternenkarte mit Mutter-/Kolonie-Orten.

## Missionen (2026-11-29, Grundform)
- prototypes/hive-planets.lua: sechs Orte nh-hive-mission-1 … 6 („Hive-Signal Alpha … Zeta“, violett), je am
  Rand eines Planeten (Gelände wie dieser, ohne Gegner/Heizpflicht), Verbindung 4000 km. Sind normale Hive-Orte
  (Parent "mission-N", nicht in HIVE_ORDER → bauen keine Schiffe), nutzen Station, Basis, Wachstum, Sperrzone,
  Bodenabwehr, Fahrzeug-Wachen.
- sites.mission_tick: solange eine Mutter lebt, nach 1–1,5 h, dann alle 2–3 h (config.MISSION, Zeitraffer) ein
  freier Platz: alte Oberfläche löschen, Vorposten (seed breaker/raider, Station scout) gründen, für alle Forces
  freischalten + Meldung mission-opened. Höchstens 2 offen. Zerstört → BASE_LOOT + 30 Hive-Daten, Ort gesperrt,
  nach 2 h Sperre wieder verfügbar. sites.open_mission() zum Testen (nicht als Remote, control.lua gehört gerade
  der anderen Sitzung).
- Headless: Mission öffnet sich und wächst; zerstört → 110 Beutehaufen, Ort von der Karte. Achtung Test:
  Der erste Termin wird bei Tick 0 geplant, ein später gesetzter Zeitraffer gilt erst ab dem nächsten.

## Satellit 2.0 (User, 2026-11-29: „scannt langsam die ganze Karte, von Hand steuerbar, Upgrades“)
- Augen nh-satellite-eye-<optik 1–4>-<scan 1–3> (prototypes/satellite.lua): Live-Radius 3/4/6/8 Chunks,
  Sektor-Scan 40 Chunks wie ein Radar (300 kW, 20/10/5 MJ je Sektor). satellites.tick tauscht das Auge, wenn die
  Forschung es verlangt (headless geprüft: 1-1 → 3-2 nach Optik 2 + Scan 1).
- Forschungen (nach nh-recon-satellite): nh-sat-optics-1..3, nh-sat-drive-1..3 (Steuer-Tempo config.SAT_SPEED
  20/40/70/110 Felder/s), nh-sat-scan-1..2, nh-sat-signal-1..2 (+10 % je Stufe auf die Kolonie-Entdeckung).
- Steuern: Knopf „Steuern“ im Kampf-Fenster je Satellit → Fernansicht + Werkzeug nh-satellite-control; Klick auf
  die Karte setzt das Ziel, sats.move (jede Sekunde, aus control.lua) setzt das Auge schrittweise neu.
  In control.lua zwei eigene Zeilen (selected_area → sats.on_selected, FIRE_TICKS → sats.move), per
  hash-object gestagt. Steuern headless nicht testbar (keine Auswahl-Ereignisse) – im Spiel prüfen.

## Schnittstelle für den Generator: Basen und Wachstums-Bauteile (2026-11-29, Mod-Seite fertig)
- Datei `scripts/base-designs.lua` (vom Generator erzeugt, optional; config.lua lädt sie per pcall in config.SHIPS),
  `return { [name] = def, ... }`, gleiches Format wie ship-designs (tile_rows {u0, v0, rows}, entities {{name, u, v,
  direction}}, loot, boarding …), zusätzlich:
  - **Basis**: `class = "base"`, `role = "mother" | "colony" | "mission"`, `planet = "nauvis" | "vulcanus" | "gleba"
    | "fulgora" | "aquilo"` (weglassen = überall). Haupt-Hive zählt als „vulcanus“, Missionen nach config.LOOK.
    sites wählt zufällig eine passende Basis vor den festen Listen (SITES/COLONY.seed/MISSION.seed). Am Boden kein
    Hub, tile_rows werden nur dort zu `foundation`, wo der Boden nicht trägt (Wasser/Ozean/Lava); Kasernen, Wachen,
    Roboport, Lager und Sperrzone setzt die Mod selbst dazu.
  - **Wachstums-Bauteil**: `class = "module"`, `entities` relativ zur Mitte, `weight` (Häufigkeit, Standard 20),
    `size` (halbe Kantenlänge, sonst aus den Gebäuden), optional `extra = "nh-barracks"` (setzt das Skript nach
    Fertigstellung). Die Drohnen bauen es (Wasser vorher Fundament); Name in growth: `gen:<name>`.
- Gebäude für Basen: nh-barracks (Kaserne, nur per Skript/extra), nh-hangar, nh-breaker-mortar, gun-/rocket-/laser-
  turret, Schild-Teile, Kraftwerks-Module (andere Sitzung). Strom am Boden je Planet ist Sache des Generators.
- Headless geprüft mit einer Test-Datei (danach gelöscht): Aquilo-Kolonie aus „base-test-colony“, Drohnen bauen
  „module-test-flak“ samt Fundament übers Wasser.
- Schiffskampf: Munition anderer Mods schießt jetzt nach Kategorie (config.AMMO_BY_CATEGORY: bullet, shotgun-shell,
  rocket, cannon-shell, railgun, default) – ungetestet mangels Mod-Munition im Test.

## Spielstart mit/ohne Nomad (headless simuliert 2026-11-29, Zeitraffer 60)
- Ohne Nomad: nichts, bis ein Schiff wirklich losfliegt (on_the_path → entdeckt; per Skript versetzen zählt nicht).
  Danach Startkampf (Späher), Forschungs-Angriffe (vorher erforschte werden nachgeholt). Gleba-Hive erscheint mit
  der Gleba-Forschung, Kolonien dann ca. alle 4–6 h (Test: 4 Kolonien in ~18 Spielstunden).
- Mit Nomad: sofort „entdeckt“, Startkampf nach 3 h im Orbit (headless zwischen den Log-Stichproben besiegt).
  Gleba-Hive erst nach dem ersten Besuch an Gleba, erste Kolonie 2–3 h danach. Eigene Fertigung des Gleba-Hives
  zielt auf Schiffe an Gleba; im Zeitraffer stapeln sich Schiffe (Verweildauer ungeteilt) – im Spiel nicht.
- Gefunden und behoben: Missionen wären schon 1–1,5 h nach Spielstart gekommen → jetzt erst, wenn eine Mutter wach ist.
- Per Skript erforschte Techniken (research_recursive, Nomad-Startforschung) lösen keine Angriffe aus (gewollt).

## Mütter von Anfang an aktiv (User, 2026-11-29: „die 2 Haupt-Hives sollten von Anfang an aktiv sein“)
- Mütter wachen auf, sobald die Hive eine Force entdeckt hat (Nomad: sofort; ohne: erster Abflug), nicht erst beim
  Aufdecken: Kolonien 2–3 h danach, eigene Fertigung beider Mütter nach dem Startkampf, Missionen ab dann.
- Forschungs-Angriffe: Kolonie am Planeten des Schiffs, sonst zufällig eine der lebenden Mütter.
- Eine Mutter, die die Force noch nicht aufgedeckt hat, baut mild (prod_bonus 0); erst aufgedeckt voll (Haupt-Hive 3).
- Alter macht Schiffe stärker, aber höchstens +3 Stufen (config.IDLE.age_max) – vorher kamen nach ~1 Tag nur noch
  Calamity-Schiffe. Headless (Nomad): Startkampf nach 2 min (Zeitraffer), dann Späher/Plünderer von Gleba und Haupt-Hive.

## Optimierung (2026-11-29): Leistung, Robustheit, Meldungen
- Leistung: invasions.regroup durchsucht nicht mehr jede Oberfläche, sondern gemerkte Invasions-Einheiten
  (storage.nh_raiders/nh_raider_set, inv.track) plus den Umkreis der Vorposten; Spinnen-Munition je Kategorie
  zwischengespeichert; Wachstum sucht Geister nur im Umkreis der Basis (Sperrzone + 80).
- Robustheit: sites.migrate einmal je Mod-Version (alte feste Hives gelten als gegründet, fehlendes Wachstum wird
  nachgerüstet, Kolonie-Zustand vervollständigt). Neue storage-Felder sonst immer mit `or {}` angelegt.
- Meldungen: eigene Fertigung eines Hives, den die Force noch nicht kennt, ist leise (nur Kampf-Fenster, keine
  Halbzeit-Erinnerung); Ankunft, 1-Minuten-Warnung, Alarm und Pin bleiben.
- Headless: 153 Öfen + 153 Bänder von Kapseln + Vorposten in ~5 min zerstört; Haupt-Hive wächst (Roboport-Kette,
  Geschützstellungen, Sperrzone 150 → 167).
- Offen: Balance braucht Spiel-Rückmeldung; Mehrspieler ungetestet; Drohnen-Ursache (Fundament/Todesgeister) offen.

## Mehrspieler und Drohnen-Ursache (2026-11-29)
- Mehrere Spieler-Forces headless geprüft („player“ + „blau“): beide gleichzeitig per Kapseln angegriffen, beide
  Basen zerstört, Hive-Schiffe kommen zu den Schiffen beider Forces. Keine Fehler.
- (Ursache inzwischen gefunden, siehe „B behoben“.) Drohnen und Todes-Geister: Hive-Roboport/-Drohnen/-Lager bauen ein zerstörtes Geschütz allein (ohne Feinde, ohne
  Basis drumherum) in ~20 s wieder auf – in allen Kombinationen mit Vanilla-Teilen. Der Prototyp ist also nicht
  schuld; in den Hive-Basen blockiert vermutlich etwas den Platz (Wachen/Einheiten) oder die Aufträge stauen sich.
  Notlösung assist (90 s) bleibt. Fundament auf dem Ammoniak-Ozean weiter ungeklärt.
- Testumgebung: Die Junctions nomad-hive/nomad im Test-Mod-Ordner können verschwinden („Missing required dependency
  nomad-hive“) → mit New-Item -ItemType Junction neu anlegen.

## Weg zur veröffentlichbaren 1.0 (User, 2026-11-29)
- Mod-Seite: config.resolve – Listen in TIERS/SITES/COLONY/MISSION, "class:<scout|corvette|frigate|destroyer|cruiser>"
  = zufälliger Generator-Entwurf, SW-Namen zuerst (nur lokal), Platzhalter zuletzt. Meldungen zeigen `title` bzw.
  Locale [nomad-hive-ship]. Release-Test ohne test-ships (Ordner kurz umbenannt): fehlerfrei, alle Hives/Stationen/
  Angriffe aus Generator-Klassen; Mutter-Basen aber nur ein Schiff groß (Gleba 192, Haupt-Hive 223 Gebäude).
- Vom Generator (andere Sitzung, per SendMessage angefragt): Basen (mother gleba/vulcanus, colony je Planet, mission),
  5–10 Wachstums-Bauteile, locale/de|en/ship-designs.cfg, keine SW-Inhalte.
- Danach: Zip ohne test-ships/, tools/, .git (Build-Skript fehlt noch), info.json-Beschreibung, Bild, Mod-Portal.

## Generator: Basen, Bauteile, Namen (2026-11-29, Generator-Sitzung)
- `python tools/shipgen/shipgen.py` erzeugt alles: `scripts/ship-designs.lua` (60 Schiffe), `scripts/base-designs.lua`
  (22 Basen + 7 Bauteile, aus `tools/shipgen/basegen.py`), `locale/{de,en}/ship-designs.cfg` ([nomad-hive-ship]),
  `out/designs.json`, `out/blaupausen.txt`; danach `python tools/shipgen/preview.py` für die Vorschau
  (veröffentlicht als Artifact „Hive-Werft“ https://claude.ai/artifact/VH4BmgVnfHKDZoqJCwi4Q6).
- Basen: organischer Grundriss (Kreis + Ausbuchtungen, gespiegelt), Mauerring (Mütter doppelt), Geschütze rundum innen,
  Schildgeneratoren (Mission/Mutter), Hangars, Deko, Mitte 8x8 frei (Roboport/Lager der Mod). Strom je Planet
  (basegen.POWER): Nauvis-Kolonie/Gleba-Mission Solar, Dampf (Kessel + 2 Dampfmaschinen) für Vulkanus-/Fulgora-Kolonie
  und Nauvis-Mission, Kernkraft sonst, Fusion für Aquilo-Mission und Haupt-Hive (+ 2 Paare Kern).
- Bauteile `module-*`: 12x12, Mauerring mit Lücke im Süden, nur Gebäude mit Item (kein nh-hangar).
- Mod-Fixes dabei: ships.extent für Entwürfe ohne Blaupause echt berechnet (vorher 30 → Kasernen in der Basis),
  Versatz bei entities in ships.build, Dampfmaschinen in hive-power, Drohnen-Wiederaufbau setzt Kerne neu
  (on_robot_built_entity, nur wenn alle Quellen stehen).
- Headless (unlock_hive für 11 Orte, 2 Läufe): alle Basen vollständig, Kerne = Generatoren, Elektro-Türme mit Strom,
  keine Gebäude-Überlappung (an Mauern nur Einheiten/Spinnenbeine), Wachstum baut die Bauteile.

## Generator: Mod-Geschütze und mehr Vielfalt (2026-11-29, Generator-Sitzung)
- User: „die neuen Mods miteinbeziehen … viel mehr Variation“. Geschütze aus Heavy Gun Turret 0.2.1 und
  Scattergun Turret 8.1.4 (Größen per headless-Dump): heavy-gun-turret, w93-scattergun (2x2), w93-gatling/hmg(2)/
  lcannon(2)/hcannon/dcannon/rocket/plaser/tlaser/beam (3x3). Jedes Entwurfs-Gebäude hat `alt` (Grundspiel-Ersatz
  im selben Platz: gun-/rocket-/laser-turret); ships.build nimmt alt, wenn der Prototyp fehlt. Blaupausen nutzen alt.
  Bob's Warfare fehlt (braucht boblibrary, nicht vorhanden).
- Waffen-Themen je Entwurf (shipgen.apply_theme): Grundspiel / „schwer“ (Heavy Gun + Scattergun) / „w93“
  (W93-Familie nach Stufe). Neue Schiffsformen Sichel, Gabel, Kreuz; 80 Schiffe (12/14/18/18/18).
  Basen-Grundrisse Kuppel/Zellen/Stern, 33 Basen (je 3), 13 Bauteile (neu: bunker, schwer-mg, schrot, kanonen,
  w93-raketen, plasma; Mod-Bauteile überspringt growth ohne die Mod).
- Fix: nh-hive-power-core hat jetzt die Größe 3x5 (vorher winzig → mit mittleren Masten oft in keinem Netz,
  Laser in Vorposten ohne Strom). HIVE_AMMO cannon-shell/shotgun-shell von der Mod-Sitzung ergänzt.
- Headless mit und ohne die Mods: 80 Schiffe ohne Fehler (218 Mod-Geschütze echt gebaut bzw. 0 + Ersatz), alle
  11 Orte vollständig, alle Elektro-Türme mit Strom, alle Munitionstürme mit Munition.

## Generator: Depots, Reparatur, Shield Generators (2026-11-29, Generator-Sitzung)
- User: „alles soll vom Hive gebaut werden können“ + Fahrzeug-Spawner in Basen. nh-vehicle-depot (Mod-Sitzung,
  6x6, 500 kW) in Basen: Vorposten 1, Mütter 2–4, Haupt-Hive 4, Kolonien wenn Platz (4/12); freie Ausfahrt nach
  Süden bis zum Rand (Mauer dort offen, basegen.place_depots). Kein Depot-Bauteil (Strom am Rand unsicher).
- Repair Turret 2.1.0 (repair-turret, roboport-Typ 2x2, Strom): Basen 2/4/8/12, Schiffe ab Stufe 3, Bauteil
  module-werkstatt; ships.build legt 50 repair-pack hinein. Shield Generators 1.0.1 (shield-generators-generator
  -advanced/-elite/-ultimate, 3x3, braucht migratus-orchestrus) je Stufe, alt = nh-shield-generator; Schiffe ab
  Stufe 4 mit Schild + Schild-Akku. Einträge mit `mod = true` → ships.build ruft script.raise_script_built nach
  dem Verkabeln (damit die Mods sie registrieren).
- Nauvis-Kolonie und Gleba-Vorposten jetzt mit Dampf (Depot 500 kW passt nicht in Solar).
- Mods beim User installiert (2026-11-29, mod-list.json): AAI x4, robotarmy, heavy_gun_turret, scattergun_turret,
  Repair_Turret aktiv; bobwarfare und shield-generators deaktiviert, bis boblibrary/migratus-orchestrus da sind
  (Download über das Portal mit Token wurde von der Claude-Code-Prüfung blockiert → User installiert im Spiel).
- Headless (Heavy Gun, Scattergun, Repair Turret, robotarmy, AAI): 80 Schiffe ohne Fehler (104 Reparaturtürme mit
  Paketen), 11 Orte vollständig, Depots/Elektro-Türme mit Strom, Munition überall, 15–51 Fahrzeuge/Einheiten je Ort.

## Versteckte Hive-Orte, Reisen nur übers Fenster (User, 2026-11-29)
- Alle Hive-Orte (Kolonie-Plätze, Mütter, Missionen) sind `hidden = true` und haben **keine** space-connection mehr
  (am Ende von prototypes/hive-planets.lua entfernt): unsichtbar auf der Sternenkarte, Flugplan kommt weder hin
  noch weg (headless: Schiff bleibt mit Flugplan am Hive-Ort stehen).
- scripts/hive-travel.lua: Kampf-Fenster am Hub, Abschnitt „Hive-Orte“: am Heimatplaneten (config.HOME, sonst
  config.LOOK bzw. der Planet selbst; Haupt-Hive = Aquilo) Knopf „Anfliegen“ je aufgedecktem Ort, am Hive-Ort
  „Zurück nach …“. Sprung nach config.JUMP_TICKS (20 s) per platform.space_location (headless: hin und zurück
  geht, T.H.U.D-Notlandung am versteckten Ort startet). Meldungen hive-revealed/mission-opened verweisen aufs Fenster.
- Nachtrag (User sah Gleba-Hive und Haupt-Hive nicht mehr): Die zwei **Mütter bleiben sichtbar** und behalten ihre
  Verbindung (gleba-nh-hive-gleba, aquilo-nh-hive-prime); versteckt sind nur Kolonie-Plätze und Missionen.
- Im Spiel prüfen: Sternenkarte ohne Hive-Orte, Knöpfe im Fenster, Sprung, T.H.U.D-Abheben zurück in den Orbit.

## Generator: Charaktere + Bob's Warfare (2026-11-29, Generator-Sitzung)
- User: „ein wenig 1 (seltene Waffen in obere Stufen) und viel 2 (Charakter je Entwurf)“. shipgen.FAMILIES:
  sturm, scharf (Scharfschützen), kanonen, raketen, laser, artillerie (+ gemischt für Mütter), je (Name, ab Stufe).
  archetype_loadout: ~65 % Hauptfamilie (2–3 Typen), ~20 % Nahabwehr, ~15 % Nebenwaffe, gleiche Feuerkraft
  (Fläche). Charakter steht im Namen („Fregatte Keil (Jäger, Kanonen) 3“). Ersetzt die Waffen-Themen.
- Bob's Warfare 3.0.3 + boblibrary 3.0.2 (User hat die Library selbst geladen, sha1 geprüft, beim User aktiv):
  bob-gun-turret-2..5, bob-sniper-turret-1..3, bob-laser-turret-2..5 (2x2), bob-plasma-turret-1..4 (3x3), alle mit alt.
  Ohne bobplates loggt boblibrary harmlose Warnungen (bob-tungsten-processing).
- 40 Geschütztypen im Einsatz. Headless mit allen Mods (außer shield-generators, migratus fehlt): 80 Schiffe ohne
  Fehler, 11 Orte vollständig, Strom/Munition überall.

## Plätze je Planet statt versteckter Orte (User, 2026-11-29: „Nauvis normal und 3 kleine Nauvis 1, 2, 3“)
- prototypes/hive-planets.lua: je Planet (nauvis, vulcanus, gleba, fulgora, aquilo) drei Orte nh-hive-<planet>-<1..3>
  („Nauvis 1“ …, violett, nah am Planeten, Gelände wie dieser), sichtbar, Verbindung 1500 km. Alte Orte
  (Nauvis-/Vulkanus-/Fulgora-/Aquilo-Hive, Hive-Signale Alpha–Zeta) entfernt; Mütter Gleba-Hive und Haupt-Hive bleiben.
  Fenster-Sprung (hive-travel) aus dem Kampf-Fenster entfernt – normal anfliegen.
- Runtime: config.SLOTS; sites.planet_of("nauvis-2") = "nauvis"; site.role = "colony" | "mission" (sites.is_mission);
  free_slots/mission_tick/scan über SLOTS; Kolonieschiff steht im Orbit des Platzes; zerstörte Plätze nach der
  Sperrzeit (recycle) frei, Oberfläche gelöscht. threat: Hersteller = Kolonie am Planeten (sites.colony_at), sonst
  Mutter; idle über sites.producers(); Meldungen „Hive (Nauvis 2)“. Satellit über dem Planeten deckt dessen Kolonien
  auf (sites.reveal_planet). migrate löscht Einträge alter Orte. Neues Spiel empfohlen.
- Headless: 17 Hive-Orte, Plätze sichtbar und verbunden, Missionen auf fulgora-2 und nauvis-2.

## Hive-Fenster mit Reitern (2026-11-29, im Spiel noch ungetestet)
- scripts/windows.lua: Knopf oben links (Hive-Kern-Icon) → Fenster „Nomad Hive“ mit Reitern Missionen / Schilde /
  Satelliten; Schilde jede Sekunde, sonst alle 5 s neu gefüllt (nur der gewählte Reiter). Fehler beim Füllen werden
  per pcall als Text im Fenster gezeigt (headless ohne Spieler nicht prüfbar).
- Missionen: Karten je Mission/Kolonie/Mutter (sites.status: Gebäude, Station, Ausbau, Sperrzone, seit, Belohnung),
  „Ansehen“ (Fernansicht), gesichtete Kolonieschiffe (sites.spotted_ships), Fertigung (threat.pending).
- Schilde: 3 Karten (Laden/Verbrauch/Ladung), Zeitraum 5s/1m/10m/1h, 3 Graphen mit Achse aus nh_bar_*-Säulen
  (prototypes/gui-styles.lua), jeder Generator einzeln (shields.generator_list), Akkus/Kondensatoren.
- Kampf-Fenster: Knöpfe öffnen den passenden Reiter. Nächstes Mal: Screenshots vom User ansehen, Fenster nachbessern.

## Hive-Schiffe fallen erst mit ihrem Hub (User, 2026-11-30)
- combat: Hive-Hubs sind Ziel (Salven, Railgun) und nehmen Schaden; bei 0 bleibt der Hub mit 1 stehen,
  storage.nh_hub_down markiert das Schiff → Sieg mit Beute (statt „keine Geschütze mehr“). Spieler-Hubs bleiben
  gegen Schiffskampf-Beschuss geschützt. Remote spawn_ship versteht "class:<klasse>".
- Headless: Korvette gegen 16 Uran-Gatlings fiel nach ~40 s, als der Hub (5000) zerstört war – mit 5 Geschützen übrig.

## Eigene Truppen (User, 2026-11-30)
- Wünsche: Angriff auf Hive-Orte **und** Verteidigung daheim; keine Soldaten auf dem Schiff, dafür später ein
  **Drohnen-Werfer** auf dem Schiff; Herstellung in eigener Kaserne; Steuerung automatisch **plus** Befehls-Werkzeug;
  Arten Soldaten, Kampfdrohnen, Fahrzeuge. Plan: 1 Kaserne + Verteidigung (gebaut), 2 Befehls-Werkzeug/Angriff
  auf Hive-Orte, 3 eigene Fahrzeuge, 4 Drohnen-Werfer.
- Invasionen treffen nur echte Planeten (HIVE_ORDER, meiste Gebäude), nie die Plätze Nauvis 1–3 usw.
- **Stufe 1 gebaut:** prototypes/allies.lua – Kaserne nh-ally-barracks (Assembler 4x4, blauer Roboport, 400 kW,
  Kategorie nh-ally-training), Rezepte nh-ally-soldier (10 Magazine, 5 Stahl, 2 Schaltkreise, 20 s) und
  nh-ally-drone (5 Stahl, 3 rote Schaltkreise, 4 Batterien, 30 s) liefern Items; Einheiten nh-ally-soldier/-drone
  (blaue Kopien, Leben ×1,25, heilen langsam). Forschungen „Nomad Hive: Kaserne“ (nach Militär 2) und
  „Nomad Hive: Kampfdrohnen“ (nach Laser + Batterie). Texte in locale/*/allies.cfg.
- scripts/allies.lua (allies.tick jede Sekunde aus control.lua): Kasernen per Suche alle 5 s (keine Bau-Ereignisse),
  Items im Ausgang → Einheit 3 Felder südlich; config.ALLIES per_barracks 12, per_force 150 (voll → Kaserne stockt).
  Wache alle 5 s: nächstes Hive-Militär oder Beißer-Einheit (keine Nester) im Umkreis guard 80 um die Kaserne →
  attack_area, sonst heim (home_radius 12). u.order ist für das Befehls-Werkzeug reserviert.
- Headless (eigener Test scratchpad allytest, Port 34218, ohne Nomad): Soldaten/Drohne werden ausgebildet,
  12er-Grenze hält, 9 Hive-Einheiten in 40 s besiegt, angreifende Beißer bekämpft, Nest außerhalb bleibt, alle
  kehren heim. Im Spiel prüfen: Aussehen (blau), Kaserne-Grafik, Rezeptwahl.
- **Truppen zuerst** (User, 2026-11-30): eigene Truppen nehmen erst Hive-Einheiten/-Fahrzeuge und Beißer im
  Wachkreis, dann Hive-Gebäude. Hive-Invasionstrupps (invasions.nearest_target) nehmen gegnerische Einheiten,
  Spielfiguren und besetzte Fahrzeuge in 40 Feldern (TROOP_RANGE) vor Gebäuden; regroup lässt Trupps auf dem Weg
  zu einem Gebäude abdrehen, sobald Truppen in Reichweite sind (sq.troop). Bodenabwehr der Hive-Basen
  (hive-sites.defend) noch unverändert (Datei gehört gerade der Generator-Sitzung).
  Headless: 10 Soldaten gegen Kapsel-Invasion (13 Einheiten) – Gefecht zuerst, danach Öfen/Kaserne, keine Fehler.
- **Besatzung für Landungen** (User, 2026-11-30: „Kasernen funktionieren im All, Kapazität 25, spawnen bei Landung,
  keine Truppen im All, nur Drohnen“): config.ALLIES.capacity 25 (ersetzt per_barracks). Kaserne auf einer Plattform
  legt fertige Items in b.garrison (voll → Ausgang bleibt, Kaserne stockt), Status „Besatzung n/25“ (custom_status).
  T.H.U.D klont die Kaserne auf den Boden → allies.on_cloned (control.lua, Filter Name) übernimmt die Besatzung →
  alle steigen in 25 Feldern aus (Meldung ally-landed mit gps) und bewachen den Landeplatz (guard 80, Truppen zuerst).
  Beim Abheben bleiben ausgestiegene Truppen am Boden (ohne Kaserne untätig) – Rückkehr an Bord kommt mit dem
  Befehls-Werkzeug. Headless: 25 an Bord, soft_land → 25 ausgestiegen, 6 Hive-Soldaten in ~15 s ohne Verluste.
  Nächstes: Befehls-Werkzeug (Trupp markieren, Ziel klicken), dann Fahrzeuge, dann Drohnen-Werfer im All.

## Generator: 200 Schiffe, 200 Basen, 50 Missionen (2026-11-30)
- User: „von beiden 200, 50 davon speziell für Missionen … denk an die Fahrzeug-Mods, gib den Basen Charakter“.
- Schiffe: scout 24, corvette 28, frigate 32, destroyer 34, cruiser 32 (neue Formen Rochen, Turm) + 50 Wachstationen
  `class = "mission"` (`mission-<art>-<planet>`, nicht in der Angriffs-Leiter). Basen: Kolonien 24 je Planet (jetzt
  auch Gleba), Gleba-Hive 16, Haupt-Hive 14, Missionen 50. Laufzeit ~70 s.
- Basis-Charaktere (basegen.CHARS): Bollwerk, Brutstätte (Kasernen), Artilleriestellung, Schmiede (Elektroöfen),
  Schildburg, Garnison (Depots), Igel. Feld `vehicles` = Fahrzeug-Stil: veh.pick(bonus, style) mit leicht / panzer /
  flammen (Kategorie flamethrower, mod-data `cat`) / droiden (Robot Army) / spinnen (Spinnen erst ab
  spider_min_bonus); passt nichts → ganze Liste. Gilt für Wachen und Depots (site.vehicles).
- Missionen (basegen.MISSION_TYPES x 5 Gelände, Decknamen CODENAMES): Werft, Artilleriestellung, Forschungslabor,
  Panzerdepot, Brutkammer, Schildfestung, Hive-Kraftwerk, Schmelzwerk, Horchposten, Kommandobunker. Basis hat
  `mission`, `station` (eigene Wachstation), `loot` (zusätzlich zu MISSION.loot). sites: Basis-Art wird zuerst gewählt
  (site.base_pick), Station = def.station; Meldung mission-briefing + Lagebericht (Locale [nomad-hive-mission],
  [nomad-hive-mission-text] in ship-designs.cfg); Missions-Fenster zeigt beides (im Spiel prüfen).
- Factorio-Grenzen: Gebäude gepackt als `ents = {"name,u,v,dir[,alt[,m]];…", …}` (Text-Stücke statt Tabellen,
  kein langer ..-Ausdruck wegen Lua-Registergrenze), config.unpack(def) entpackt bei Bedarf (ships.build/extent,
  growth). Dateien 1,2 MB + 2,4 MB statt ~10 MB.
- Headless (Scratchpad hivetest dieser Sitzung, Port 34219, alle Waffen-/Fahrzeug-Mods): 200 Schiffe und 200 Basen
  ohne Fehler (71 154 Gebäude), 8 Missionen mit eigener Station, Fahrzeuge je Stil, Strom überall, zerstörte
  Mission lässt eigene Beute fallen.

## Hive-Daten: Verwendung (User, 2026-11-30, noch nicht gebaut)
- Neue Icons (prototypes/loot.lua, aus Space-Age-Grafiken zusammengesetzt): Hive-Kern = roter Promethium-Kristall mit
  Quantenchip, Hive-Daten = violetter Quantenchip mit Kern-Splitter (auch Forschung Hive-Analyse). Im Spiel gerendert
  per /qol-Export geprüft.
- Gewählt: **Hive-Wissenschaft** (eigenes Forschungspaket aus Hive-Daten, alle Nomad-Hive-Upgrades brauchen es) und
  **Entschlüsseln** (Decoder-Gebäude verbraucht Daten, verrät nächstes Hive-Schiff, Kolonie-Orte, Missionsinhalt).
- **Hive-Waffen nur als Fund** (User: „sollte nur gefunden werden können, cool wenn man Hive-Waffen finden kann“):
  keine Rezepte, sondern Beute aus besiegten Schiffen/Basen/Missionen. Störsender verworfen.

## Mehrstufige Missionen und Missions-Fenster (2026-11-30)
- User: „Missionen dürfen mehr als einen Schiffs- und einen Landkampf haben, du kannst dich austoben; Interface gut
  durchbauen“. scripts/missions.lua: missions.TYPES je Art 3–4 Phasen; Ziele orbit (@station / @type / class:…,
  delay Minuten), kill (Gebäude-Namen in der Hauptbasis, Radius no_land), camps (Außenposten = Kolonie-Basen des
  Geländes im Ring no_land + 60 + Ausdehnung, beim Öffnen gebaut), hold (Figur oder thud-landed-hub am Boden,
  Minuten), base (site.destroyed). Bodenziele zählen auch vor ihrer Phase. Phasen-Beute (`loot`) und End-Beute
  (MISSION.loot + def.loot) in den Hub eines eigenen Schiffs im Orbit, sonst auf den Boden. Verlauf
  storage.nh_mission_log (12).
- hive-sites: sites.lay_base (Bau am Boden, auch für Außenposten), missions.start nach dem Öffnen, missions.tick in
  sites.tick; check_destroyed sperrt Missionen mit Phasen nicht (lock/free_at setzt missions.finish), free_slots hält
  laufende Missionen fest. sites.open_mission(kind) / /nh-mission <art> / Remote open_mission(kind) (2 Zeilen in
  control.lua). sites.status(...).progress, sites.mission_overview().
- Fenster (windows.lua, Reiter Missionen): Karte je Mission mit Symbol, Name, Ort, Phase x/y, Lagebericht,
  Gesamtbalken, Phasenliste (erledigt/aktiv/offen, Text der aktiven Phase, Ziele mit Balken/Zeit/Schiffen,
  Phasen-Beute als Symbole), Belohnung, Knöpfe „Kurs setzen“ (temporärer Halt im Flugplan: get_schedule().add_record
  {temporary} + go_to_station) und „Ansehen“; darunter Kolonien/Mütter, abgeschlossene Missionen. Im Spiel prüfen!
- Locale: locale/*/missions.cfg ([nomad-hive-mphase], [nomad-hive-mphase-text], [nomad-hive-mobj], Meldungen).
  Lageberichte im Generator um einen Gelände-Satz je Planet ergänzt (basegen.PLANET_FLAVOR).
- Headless (Zeitraffer 60, Ziele per Testskript erfüllt): alle 10 Arten bis zum Ende, Beute je Art korrekt.
  Test-Hinweis: run.ps1-Marker ist case-insensitiv („DONE“ traf „done“) → eigenes Endwort (TESTENDE).
- Vorschau „Hive-Werft“ (Artifact) mit 200/200 Entwürfen, Filtern Planet/Charakter, Missions-Akten (Basis +
  Wachstation, Phasen, Beute); preview.py liest Phasen aus missions.lua und Texte aus den Locale-Dateien.

## Missionen mit Truppen und Hive-Tresoren (2026-11-30)
- User: „arbeite mit dem, was die andere Sitzung gemacht hat (Missionen), und mache sie spannender“.
- Neues Missionsziel `seize` (scripts/missions.lua): Hive-Tresor nh-hive-vault (rote Stahlkiste ×2,6, unzerstörbar,
  nicht abbaubar) wird beim Öffnen 7 Felder südlich der Basis-Mitte gesetzt (Karten-Markierung), Inhalt = `vault`.
  Eigene Truppen/Figur/besetzte Fahrzeuge in 10 Feldern und keine Hive-Einheit/kein Geschütz/Fahrzeug in 14 Feldern
  → Fortschritt, 45 s (SEIZE, ohne Zeitraffer), umkämpft = Pause (Fortschritt bleibt). Danach gehört er dem Spieler.
  Zählt auch vor seiner Phase. Neue Phasen: Werft 3 (Bauplan-Tresor: 4 Hive-Gatling + 20 Daten), Labor 3
  (Datenarchiv: 40 Daten + 2 Hive-Laser), Depot 4 (Waffenkammer: 6 Gatling + 2 Laser), Bunker 3 (Kommandotresor:
  4 Laser + 30 Daten). Phasen-Texte in locale/*/missions.cfg umnummeriert, Fenster zeigt Balken, „umkämpft“, Inhalt.
- Hive-Waffen (prototypes/hive-weapons.lua, nur Fund, keine Rezepte): nh-hive-gatling (Gun-Turret rot, Feuerrate ×2,
  Schaden ×1,5, +4 Reichweite, 1500 Leben), nh-hive-laser (Laser-Turm rot, Schaden ×2,5, +6 Reichweite). Texte
  locale/*/hive-weapons.cfg. Im Schiffskampf zählen sie nach Typ wie normale Geschütze (noch ohne Bonus).
- „Am Boden aushalten“ zählt eigene Truppen (Einheiten der Force) mit. Bodenabwehr der Hive-Basen (sites.defend)
  greift Truppen zuerst an.
- Headless: Werft-Mission legt Tresor mit Inhalt an; 20 Soldaten ohne Abwehr ringsum → nach 45 s gehört er dem
  Spieler; mit Kasernen/Fahrzeug-Wachen in der Nähe umkämpft, Soldaten fallen (Basis wehrt sich, gewollt).
  Ladetest mit allen Mods des Users (qol-Export) fehlerfrei, Icons rot.
- Offen/Ideen: Hive-Waffen im Schiffskampf stärker werten; Gefangene befreien (werden eigene Soldaten);
  Decoder (Hive-Daten) verrät Missionsinhalt/Tresor-Lage; Hive-Wissenschaft.

## Truppen-Leiste statt Markieren (User, 2026-11-30)
- User: „Markieren ist mühsam – feste Knöpfe über der Hotbar für die Truppen, vielleicht sogar Kasernen“; Ziel per
  Klick mit Optionen Angriff, Halten, Patrouille und Umschalt-Klick für weitere Befehle wie AoE4. Eigene Leiste gewählt.
- scripts/ally-bar.lua: Fenster nh_ally_bar (screen, über der Hotbar, verschiebbar, Platz je Spieler gemerkt), nur
  wenn die Force auf der aktuellen (Boden-)Oberfläche Kasernen/Truppen hat. Oben je Kaserne ein Knopf (Zahl = Truppen
  draußen, darunter „Kaserne n“, „(an Bord)“), „ohne Kaserne“, „Alle“ – Klick wählt, Umschalt-Klick ergänzt. Unten
  Angriff, Patrouille (scharf schalten → Klick in Welt/Karte = Ziel, Umschalt-Klick = weiterer Wegpunkt, Rechtsklick
  = fertig; Kreise/Linien nur für den Spieler), Halten, Folgen, Wache, Einsteigen, Aussteigen. Neu gebaut nur bei
  geänderter Signatur (jede Sekunde geprüft). Custom-Inputs nh-troops-click/-queue/-cancel (consuming none, in_gui
  wird ignoriert).
- scripts/allies.lua: Kasernen haben Nummern (s.next_no, bleiben bei T.H.U.D-Klon). u.order: attack (Wegpunkte,
  danach Halten), patrol (Start + Punkte im Kreis), hold, follow (Spielfigur), board (zur Kaserne, dann in die
  Besatzung). Weiter zum nächsten Punkt, wenn in 6 Feldern und kein Feind in 18 (attack_area endet nicht von selbst).
  b.boarded: Kaserne am Boden behält Besatzung/Ausbildung an Bord (fürs Abheben), Aussteigen hebt es auf.
  Remote ally_order(force, surface, kind, pos, queue) für Tests.
- Headless: Angriff mit Wegpunkt (130,0 → 130,60) und 4 Hive-Soldaten, Halten, Patrouille pendelt, Einsteigen (9 in
  die Besatzung), Aussteigen. Leiste selbst nur im Spiel prüfbar (Stile per Daten-Export geprüft).

## Balance-Runde 1 (User, 2026-11-30: „fixe was /balance gefunden hat“ + Bonus-Gebäude bei Missionen)
- Werkzeug: Skill `/balance` (~/.claude/skills/balance/balance.py, Bericht %TEMP%\nh-balance\report\balance.md).
- **Hive-Kerne je Angriffsschiff** nach Klasse (config.CLASS_LOOT: Späher 2, Korvette 4, Fregatte 7, Zerstörer 11,
  Kreuzer 16), in combat.lua beim Sieg, nicht für Stationen/Missions-Schiffe. Vorher droppten Generator-Schiffe 0 Kerne.
- **Weniger Hive-Beute:** STATION_LOOT 30 → 8 Kerne, BASE_LOOT 60 Kerne + 20 Daten → 15 + 25, MISSION.loot 30 → 20
  Daten. Achtung: hive-sites schüttet STATION_LOOT und BASE_LOOT auch bei Missionen aus.
- **Hive-Wissenschaft gebaut** (prototypes/hive-science.lua): Paket nh-hive-science-pack (1 Hive-Daten + 1 blauer
  Chip → 10 Pakete, 20 s, Assembler 2+), Rezept mit „Hive-Analyse“. Alle Schild- und Satelliten-Forschungen brauchen
  1 Paket je Einheit (Zutatenliste wird kopiert – die Schild-Forschungen teilen sich sonst eine Tabelle). Labore mit
  Weltraum-Wissenschaft nehmen es an (data-final-fixes.lua). Bedarf aller Forschungen ≈ 350 Kern-Äq. ≈ 9 Missionen.
- **Missionen angeglichen** (missions.TYPES, Hive-Beute je Aufwand jetzt 0,65–1,2 statt 0,1–0,8): Artillerie +40
  Mauerbrecher-Granaten und 6 Kerne fürs Halten, Schild +20 Daten + 4 Schild-Akkus, Kraftwerk +5 Kerne, Schmelze
  mehr Platten + 4 Kerne; Labor, Werft, Horchposten, Bunker, Brut, Depot etwas weniger (Tresore 1 Waffe weniger).
- **Bonus-Gebäude** (config.MISSION.bonus, User-Wunsch): 1–3 verschiedene Gebäude (Kleiner Strommast … Railgun,
  gewichtet, seltene teure), je 2–3 Stück, jedes in zufälliger Qualität (normal 40 … legendär 4). Beim Öffnen gewürfelt
  (missions.bonus, alte Spielstände beim ersten Aufruf), im Missions-Fenster unter Belohnung mit Qualitäts-Symbol,
  Lieferung mit der End-Beute. Headless: Würfeln und Qualität im Hub geprüft.
- **Hive-Waffen schwächer:** Gatling Feuerrate ×2 ohne Schadensbonus, 1000 Leben (vorher ×3 Schaden, 1500); Laser
  Schaden ×2, 1200 Leben (vorher ×2,5, 1500). Texte de/en angepasst.
- **Satelliten-Forschungen teurer:** Upgrades 400/800/1200 statt 200/400/600, Aufklärungssatellit 500 statt 300.
- Bewusst gelassen: Kernkraft löst Stufe 2 aus, spätere Weltraum-Auslöser nur Stufe 1 (Entscheidung des Users 2026-11-28).

## Rückmeldungen aus dem Spiel (User, 2026-12-01)
- **Fehler im Missions-Reiter** („Expected Table or Flow … but was Frame“): vertical_spacing an einem Frame →
  mission_card nutzt jetzt einen Flow im Rahmen. Regel: Abstände (spacing) nur an Flows/Tabellen setzen.
- **„Mit T.H.U.D gelandet und plötzlich auf Nauvis“**: Wahrscheinliche Ursache: Platz wurde neu belegt/zurückgesetzt
  (game.delete_surface schiebt alle Spieler dort nach Nauvis, Basisbau räumt 40 Felder). Jetzt sites.occupied(parent):
  Schiff im Orbit, Spieler auf der Oberfläche oder irgendein Gebäude/Einheit einer Spieler-Force → Platz wird weder
  neu belegt (free_slots) noch zurückgesetzt (recycle); auch lock_pending hält ihn. Trümmer (neutral) zählen nicht und
  verschwinden beim Zurücksetzen. Wer ein Wrack/Gebäude dort lässt, hält den Platz fest (gewollt).
- **Missionen nur an freigeschalteten Planeten**: mission_tick nimmt nur Plätze, deren Planet (planet_of) eine Force
  freigeschaltet hat; Freischalten/Meldung nur an diese Forces.
- **Beute fliegt in den Hub** (scripts/loot-fly.lua, wie Space Warfare): Bilder je Sorte (max 3 je Sorte, 24 gesamt)
  fliegen im Bogen 45 Felder aus der Gegner-Richtung (f.side) in den Hub, eingelagert erst bei Ankunft (Rest auf den
  Boden). fly.on_tick aus control.lua (on_tick zusammen mit movers). Missions-Beute: Schiff im Orbit → gelandeter
  T.H.U.D-Hub (cargo_landing_pad_main) → Figur am Boden → sonst **wartet im Orbit** (storage.nh_loot_wait) und fliegt
  in das erste eigene Schiff am Ort oder am Planeten darunter (pending_tick aus sites.tick); Missions-Reiter zeigt sie.
  Remote loot_fly/loot_wait für Tests.
- **T.H.U.D von Anfang an**: Startup-Einstellung nh-early-thud (Standard an), data-updates.lua: thud-orbital-ascent
  ohne Voraussetzungen, 50 rote Wissenschaft; Trägheitsdämpfer aus 50 Stahl, 40 Schaltkreisen, 40 Zahnrädern,
  100 Kupferkabel, normal herstellbar. Notlandung ging ohnehin immer.
- **Satelliten-Lebensdauer**: Grund 20 h (config.SAT_LIFE), Forschung nh-sat-life-1..4 je +20 h → 100 h, wirkt auch
  auf Satelliten im Orbit (sats.life, im tick nachgeführt); braucht Hive-Wissenschaft.
- **Truppen-Leiste**: links neben der Hotbar (HOTBAR_HALF 340 px + Leistenbreite 300, unten bündig, alter
  Standardplatz verworfen per loc_v), Befehle in zwei Reihen. Oben Knöpfe je **Truppenart** (Soldaten, Drohnen,
  Fahrzeuge; Zahl draußen, „+n an Bord“) statt je Kaserne, „Alle“ + Zahl der Kasernen. Einsteigen/Aussteigen gilt für
  alle Kasernen der Oberfläche. Im Spiel prüfen (headless keine GUI).
- **Fahrzeuge aus der Kaserne** (prototypes/ally-vehicles.lua in data-final-fixes): je Hive-Fahrzeug nh-v-<auto> mit
  baubarem Item eine blaue Truppe nh-av-<auto> + Item + Rezept (1 Fahrzeug, 10 Stahl, 20 passende Munition, 40 s),
  Forschung nh-ally-vehicles (nach Kaserne + Automobil). allies.lua erkennt sie über die Untergruppe nh-ally-vehicles.
  Headless: 8 Fahrzeug-Truppen (Auto, Panzer, Bob-Panzer, AAI), Auto/Panzer/Laserpanzer + 2 Soldaten besiegen
  4 Hive-Soldaten ohne Verluste. Spinnen nicht (bleiben echte Fahrzeuge).
- Headless (eigener Test scratchpad t1, Port 34220, ohne Nomad): alles oben geprüft außer GUI.
  Achtung: Junction nomad-hive im Test-Mods-Ordner verschwindet zwischen Aufrufen → vor jedem Lauf mit mklink /J anlegen.
- **Beute auch nach Bodenkämpfen in den Hub** (User, 2026-12-01): fly.deliver(surface, from, location, planet, items,
  is_target_force, opts) – Empfänger: nächster cargo-landing-pad der Spieler-Forces auf der Oberfläche (gelandeter
  T.H.U.D-Hub ist auch einer, oder ein Landeplatz) → Schiff im Orbit → Figur → wartet im Orbit (ohne Ort: Boden).
  opts.orbit_first für Missions-Phasen, opts.force bevorzugt eine Force. Genutzt für: zerstörte Hive-Basen (BASE_LOOT +
  Missions-Grundbeute), Missions-Phasen/-Ende, zerstörte Invasions-Vorposten (zum Landeplatz auf dem eigenen Planeten).
  Headless: Kolonie auf nauvis-3 zerstört → 15 Kerne + 25 Daten im Landeplatz, nichts am Boden.
- **Namen der Plätze** (Bugfix, committet): „Unknown key: space-location-name.nh-hive-nauvis-1“ → config.loc_name(location)
  nimmt localised_name des Prototyps (Plätze: nh-slot „Nauvis 1“). Überall statt {"space-location-name." .. x} benutzen.
- **„Landen“ am Hub** (User: neben Thuds „Step out onto the deck“/„Emergency landing“): scripts/thud-land.lua, eigene
  Leiste gui.relative unten am Hub-Fenster (Thud ist Zip, fremde GUI nicht änderbar), Knopf ruft
  remote thud.soft_land(platform). Grau + Tooltip: kein Planet / kein Landeplatz (im Dämpfer-Fenster wählen) /
  Ladung x von y GJ. Jede Sekunde nachgeführt, solange das Hub-Fenster offen ist. Headless: Thud-Schnittstelle
  liefert no-site → not-charged → Landung, gelandeter Hub auf Nauvis. Lage der Leiste neben Thuds Knöpfen im Spiel prüfen.
- **Schiffskampf: Stärke je Turm + Animationen** (User: „viele Geschütze/Mod-Elemente nicht eingebaut“, „Animationen
  sehr wichtig, damit man sieht, was was tut“). Befund: alle Mod-Türme feuerten schon (Kategorie), aber gleich stark.
  combat.power_of: Feuerrate × Schadensbonus gegen den Vanilla-Turm der Kategorie (POWER_REF), 0,5–5 (Heavy Gun 3,
  W93-Gatling 4, Bob-Laser 5 → 5, Plasma 0,5, Hive-Gatling/-Laser 2); Schüsse/Blitze zufällig gerundet skaliert,
  Laser-Energie je Blitz. Sichtbarkeit: trace() auf dem schießenden Schiff (Mündungsfeuer + Leuchtspur zum Rand
  Richtung Gegner, Farbe/Breite je Art: bullet, Schrot, Kanone, Rakete, Mörser, Railgun, Laser, Plasma, Tesla);
  beim Ziel Kanonen als cannon-projectile, Plasma nh-plasma-bolt (violett, groß), Tesla nh-tesla-bolt; Geschosse
  kommen jetzt aus der Angriffsrichtung (incoming), vorher immer von Norden. Gefechtstest noch offen.
- **Basen nicht mehr am Startpunkt** (User: „Scouten nützt nichts, alles spawnt am Spawnpoint“): build_base wählt
  zufällige Richtung, Abstand config.BASE_DISTANCE (Kolonie 200–500, Mission 250–600, Mutter 450–900). Fenster zeigt
  „Ansehen“ erst, wenn der Chunk der Basis kartiert ist, sonst Peilung (8 Richtungen, ~50er-Schritte). Kartenmarker
  (Lager/Tresor) per pcall. Alte Spielstände behalten ihre Basen bei (0, 0). Noch ungetestet.
- **„Abheben“ im gelandeten Hub** (User: „Startbutton im Hub für Thud“): thud-land.lua, Leiste am
  cargo_landing_pad_gui (nur sichtbar bei gelandeten T.H.U.D-Hubs, mod-data thud-landed-hubs), remote
  thud.take_off(landed) – zweimal klicken (5 s „Wirklich abheben?“, rot), grau bei laufendem Start oder fehlender
  Ladung. Headless: ungeladen abgelehnt, geladen hebt ab, gelandeter Hub danach weg.
- **Robot-Army-Droiden in der Kaserne** (User): prototypes/ally-vehicles.lua – Item/Rezept nh-ad-<droide> (1 Droiden-
  Item von Robot Army, 10 s), Einheit = echter Droide (droid-rifle/-smg/-rocket/-flame, terminator), freigeschaltet mit
  der Robot-Army-Forschung des Droiden. Per Skript erzeugt → Robot Army führt sie nicht als Trupp (keine „no droid
  assemblers“-Meldung). allies: Truppenart „droid“ (DROID-Set, ITEM_OF fürs Einsteigen), Leiste mit 4 Arten.
  Headless: 3 Rifle + 3 Terminator + 3 Flame ausgebildet, 5 Hive-Soldaten ohne Verluste besiegt, alle 9 eingestiegen.
- **Robot-Army-Meldung „no droid assemblers“** (User: spamt): kommt von Droiden, die der Spieler selbst hinstellt
  (auch Editor) – nur die führt Robot Army als Trupps. allies.adopt_droids (alle 5 s): Droiden einer Spieler-Force auf
  Oberflächen ohne droid-assembling-machine dieser Force → an gleicher Stelle mit gleichem Leben neu erzeugt, gehören
  zu unseren Truppen (nächste Kaserne), Meldung ally-adopted-droids; Robot-Army-Trupp wird leer. Headless: 5 Droiden
  übernommen, Befehle wirken. Robot-Army-Meldung selbst headless nicht sichtbar (geht nur an Spieler).
- Remote fill_barracks(force, item?): alle Kasernen bis zur Kapazität füllen (Besatzung, am Boden steigen sie aus).
- **Keine Missionen sichtbar** (User-Spielstand 2026-12-01 geprüft): 2 Missionen waren offen, aber für den Spieler
  gesperrt (vor der Planeten-Regel geöffnet) und blockierten max_open; alle 15 Plätze voll mit Kolonien.
  Jetzt: reveal_missions (in mission_tick) schaltet offene Missionen frei, sobald die Force den Planeten hat; nur
  sichtbare Missionen zählen zu max_open (auch mission_overview); Kolonien höchstens COLONY.max_per_planet (2) je
  Planet; Schiffe im Orbit blockieren keinen Platz mehr (occupied = nur Boden). Zerstörte Orte bleiben aber gesperrt
  (lock_pending), solange ein Schiff der Force dort parkt.
- Truppen-Befehle headless geprüft für alle Arten (Soldat, Drohne, Auto, Panzer, Laserpanzer, Rifle, Terminator):
  Angriff + Wegpunkt, Halten, Patrouille, Wache, Auswahl nach Art, Einsteigen, Aussteigen. Fix: große Fahrzeuge fahren
  zum Einsteigen vor die Kaserne (vorher Weg in die Mitte → nie eingestiegen). Folgen nur im Spiel prüfbar.

## Fortschritt statt fester Stufen (User, 2026-12-01: Balance-Runde Missionen, „im normalen Factorio ein Problem?“)
- scripts/progress.lua: Fortschrittsstufe 0–8 je Force aus **hergestellten** Wissenschaftspaketen (≥ 50, alle
  Oberflächen; Nomad erforscht vieles per Skript, deshalb nicht Forschungen): 1 grün, 2 blau/militär, 3 lila/gelb,
  4 Weltraum, 5 ein / 6 drei Planetenpakete, 7 Kryo, 8 Promethium. Cache 5 min, fällt nie zurück.
- **A Missionen nach Fortschritt:** Stufe beim Öffnen = bester Fortschritt der Forces mit dem Planeten +
  MISSION.scale.planet_add (Fulgora/Aquilo +1), gespeichert in site.tier (alte Missionen ohne Stufe = volle Stärke).
  Je Stufe: class_cap (Missions-Schiffe und Wachstation höchstens diese Klasse, „@type“-Stationen früh ersetzt),
  keep_turrets (Geschütze zufällig entfernen, Wachstum im selben Verhältnis), reward (Hive-Kerne/-Daten inkl.
  STATION/BASE_LOOT), Bonus-Gebäude (Arten/Stück/beste Qualität; Stufe 0–1: 1 Stück, höchstens „ungewöhnlich“).
  Fenster zeigt „Stufe n“. /nh-mission [art] [stufe] [planet] bzw. Remote open_mission(kind, tier, planet).
- **B Mütter wachen gestaffelt auf** (auch mit Nomad): config.MOTHER_WAKE – Gleba 60 min nach der Entdeckung,
  Haupt-Hive 180 min + Fortschritt 6. Nur wache Mütter bauen (sites.awake/producers), Forschungs-Angriffe sonst von
  Gleba. Headless (Nomad, Zeitraffer 60): Gleba nach 60 min, Haupt-Hive erst nach drei Planetenpaketen.
- **C Überfälle mit Zufallsbeute** (config.EARLY_RAID + RAID_THEMES, invasions.early_tick), User: „länger, Beute nur
  so weit wie selbst geforscht, Seltenheit bis legendär, möglichst viel Variation themenbasiert, gesunder Abstand,
  Trigger-Techs“: ab 20–30 min nach Spielstart (auch vor der Entdeckung, ohne Nomad) das ganze Spiel, alle 45–75 min,
  dazu nach Auslöser-Forschungen (selbst erforscht) in 3–6 min, nie näher als 20 min am letzten (Meldung
  raid-triggered). Planet mit den meisten Gebäuden (≥ 20). Themen nach Fortschritt: Späher, Drohnenschwarm,
  Droiden-Kommando (Robot Army), Fahrzeug-Kolonne, Flammen-Trupp, Panzerangriff (Fahrzeuge über veh.pick-Stil; fehlt der
  Stil, entfällt das Thema). Kapseln/Einheiten wachsen mit dem Fortschritt. Alle tot → Beute: 1–2 Gegenstände aus
  freigeschalteten Rezepten (ohne Recycling/Fässer/nh-), 70 % aus der Item-Gruppe des Themas, Qualität bis legendär,
  per lootfly.deliver. Headless ohne Nomad: Beute erst Zahnräder/Brenner-Greifarme, später mehr; Droiden-, Drohnen-,
  Späher- und Fahrzeug-Überfälle kommen.
- Test-Falle: Erste Termine werden bei Tick 0 geplant – ein später per Remote gesetzter Zeitraffer gilt erst danach.

## Schiffskampf verfeinert (2026-12-01, Skill /refine)
- Fehler (committet): ohne Robot Army Absturz bei Tick 0 (allies.units_of filterte fehlende Untergruppe
  nh-ally-droids); Schilde ließen tödliche Treffer durch (shields.on_damaged: jetzt ganz abgefangen, wenn der Schild
  reicht; Leben danach ≤ Trefferschaden, da Factorio den Schaden nicht kappt und das Leben davor unbekannt ist).
- **Wehrlos = Plündern + Abzug** (User-Entscheidung zu „keine Geschütze mehr“): Spielerschiff ohne Munitions-/
  Lasertürme (3 s nach Kampfbeginn) → Hive nimmt config.PLUNDER_SHARE (20 %) jeder Sorte aus dem Hub, Enterer
  verschwinden, Angreifer zieht ab. Stationen bleiben, legen die Beute in entry.loot (zurück beim Sieg) und greifen
  die Force PLUNDER_SPARE (10 min) nicht an (entry.spare). Headless: Kreuzer gegen 12 Gatlings → Eisen 1000 → 800,
  Schiff bleibt (vorher Hub von Enterern zerstört).
- Hive-Hub-Zähigkeit je Klasse (config.HUB_TOUGHNESS, Schaden ÷ 1 … 4, Stationen 3), Leben vor tödlichem Treffer
  in storage.nh_hub_hp. Headless: Fregatte fällt nach ~25 s und erst nach ihren Geschützen (vorher 15 s mit allen).
- Hive-Schilde wirken (vorher Deko in 71 Entwürfen): starten voll, laden HIVE_SHIELD_REGEN (1 MJ/s) solange Strom
  (Kraftwerk zerstört → Schilde weg), fangen auch Treffer am Hive-Hub ab, Kreise orange/grau für alle sichtbar,
  Ausfall wird dem Gegner gemeldet (shields.on_hive_fail).
- Zielwerkzeug: Raketen/Kanonen immer, Streufeuer zu AIM_SPRAY (30 %) auf markierte Ziele. Mörser trifft Hive-Hubs.
- Kampf-Fenster jede Sekunde neu (combat.after_tick = gui.tick, ohne control.lua), im Gefecht Lage:
  Feind-Hub-Balken (Tooltip Panzerung), Geschütze beider Seiten + eigene Verluste (f.start_turrets), Feind-Schilde,
  Abzug, nächste Enterwelle, Countdown bis Feuer frei (combat.fight_info).
- Alarm/Pin jede Sekunde je verbundenem Spieler nachgeholt (combat.alerts, f.pinned) – auch für spät Beitretende.
- combat.on_damaged bricht ohne laufenden Kampf sofort ab; Randpunkt-Rechnung als edge(); hive_alive entfernt.
- Im Spiel prüfen: Kampf-Fenster (Lage, Flackern beim Neuaufbau?), orange Hive-Schildkreise, Plünder-Meldung mit
  Item-Symbolen, Zielwerkzeug mit Raketen. Balance der Hive-Schilde/Zähigkeit per /balance nachmessen.
- Headless-Test dieser Sitzung: Scratchpad ctest, Port 34221, ohne Nomad.

## Gefechtsleiste (User, 2026-12-02: „Minibar, die alle verfügbaren Geschütze anzeigt“)
- scripts/battle-bar.lua, jede Sekunde aus gui.tick: solange ein Schiff der Force kämpft (auch in der Vorwarnung),
  Fenster nh_battle_bar oben in der Mitte (verschiebbar, Platz je Spieler gemerkt), je Kampf eine Zeile „Schiff gegen
  Gegner“ + Lage (Feuer frei in n s / Gegner-Geschütze, Hub %) + Knöpfe Zielen/Ansehen. Darunter ein Feld je
  Geschützart (auch Mod-Türme): Anzahl, Farbe grau = alle bereit, gelb = teils, rot = keiner (Munition aus
  config.AMMO_SHOTS/Kategorie bzw. Strom für eine Laser-Salve), Balken Munitions-/Ladestand, Tooltip mit Munition,
  Stärke (combat.power_of), Takt. Flammenwerfer grau „nur gegen Enterer“. Neu gebaut nur bei geänderter
  Zusammensetzung, sonst Werte in place (kein Tooltip-Flackern). Remote battle_bar(force) für Tests.
- Headless (ctest): 8 Gatlings (2 ohne Munition → gelb), 3 Laser, Rakete, Flammenwerfer; Laser/Rakete werden im
  Kampf rot, als Strom/Munition ausgehen. Aussehen nur im Spiel prüfbar.
- **Feuern per Klick + Abklingzeit** (User, 2026-12-02: „schalte das automatische Schießen ab“, „später freischaltbar
  mit Hive-Daten Autozielen“, „der Gegner muss auch eine Abklingzeit bekommen“): Abklingzeit je Geschützart für
  beide Seiten (config.COOLDOWN: Gatling/Schrot 3 s, Rakete/Kanone 4 s; Laser/Mörser/Railgun LASER_/MORTAR_/
  RAIL_EVERY), Salve = Takt/FIRE_TICKS Magazine (Feuerkraft gleich). Zustand storage.nh_fire[platform][name] =
  {ready_at, queued, auto, every} (combat.group, may_fire einmal je Salve). Hive feuert automatisch, Arten versetzt
  (zufälliger Start, je Kampf neu). Spieler: nur per Klick in der Gefechtsleiste (Feld = Salve dieser Art, wartet
  sonst bis nachgeladen; „Feuer!“ = alle), Forschung nh-auto-targeting (config.AUTO_TECH, nach Hive-Analyse +
  Militär 2, 200 × rot/grün/Hive-Wissenschaft) schaltet die Automatik frei, Rechtsklick je Art an/aus (Feld
  „gedrückt“ = Automatik an). Balken unter dem Feld = Nachladen (grün bereit), Munition im Tooltip.
- Headless: ohne Forschung feuert das Spielerschiff nicht (Hive bleibt heil, plündert nach 45 s); mit Forschung
  gegen dieselbe Fregatte Sieg nach ~65 s, Munitionsverbrauch ~1 Magazin/s je Gatling wie vorher.
- **Ein Geschoss je Turm** (User, 2026-12-02: „10 Raketentürme = 10 Raketen“): Raketen, Kanonen, Laser/Plasma/Tesla,
  Mörser, Railgun feuern je Turm und Salve genau ein Geschoss. Es trägt den Salvenschaden: nh-salvo-<rocket|
  explosive-rocket|cannon-projectile …> (prototypes/projectiles.lua, Schaden ×4 = COOLDOWN 240/60), Laserblitze
  120 statt 3 × 40, Energie LASER_ENERGY je Blitz. Stärkere Türme (power_of) laden schneller nach (Takt ÷ Stärke,
  auf ganze Sekunden) statt mehr Geschosse. Gatling/Schrot bleiben Streufeuer (Kugeln × Salve × Stärke).
  Headless: 10 Raketentürme → 10 Raketen je 4 s, 3 Laser → 3 Blitze je 3 s, 1 Hive-Raketenturm → 1 Rakete.
- Rückmeldung „schießt nicht, wechselt nicht sichtbar“: Klick feuert jetzt sofort (combat.fire ruft volley für das
  Schiff, sonst bis zu 1 s Verzögerung ohne sichtbare Änderung). Raketen/Granaten fliegen als Grafik-Geschoss
  nh-fx-rocket / nh-fx-cannon-projectile vom Turm zum Rand Richtung Gegner. Remote fire(platform, names) für Tests.
  Headless: je Klick 10 nh-fx-rocket vom Spielerschiff, 10 nh-salvo-rocket beim Gegner.
- **Waffe wählen, Ziel anklicken; Kampf langsamer** (User, 2026-12-02): Linksklick auf ein Feld der Leiste wählt die
  Waffe (Feld gedrückt, nochmal = abwählen), „Alle Waffen“ wählt alle; Ansicht springt zum Feindschiff, Werkzeug
  nh-fire-control (prototypes/projectiles.lua) in die Hand. Klick auf ein Gebäude des Feindschiffs → combat.fire(own,
  names, target): Salve genau dorthin (decided["@"..name], auch Railgun/Mörser), lädt sie noch nach, feuert sie
  danach (Fliegtext „feuert in n s“); roter Kreis am Ziel. Rechtsklick mit dem Werkzeug = abwählen; Werkzeug weg
  oder Kampf vorbei = Auswahl weg (ps.sel). Rechtsklick auf ein Feld bleibt Automatik an/aus.
  config.COMBAT_PACE = 2: alle Abklingzeiten ×2 bei gleicher Salve (Gatling 6 s, Rakete 8 s, Laser 6 s, Mörser 8 s,
  Railgun 10 s) für beide Seiten → Kämpfe etwa doppelt so lang. Fix: Hive-Arten starten jetzt wirklich versetzt.
  Headless: je Klick 10 Raketen aufs gewählte Hive-Geschütz, es fällt; alle 8 s eine Salve.
- Rückmeldungen am Mauszeiger (Waffe gewählt → „Ziel anklicken“, „Feuer! (n)“, „feuert in n s“, „Feuer frei in n s“,
  „keine Munition/kein Strom“); „Zielen“ (Kampf-Fenster) = alle Waffen wählen (bar.select_against), aus der Leiste
  entfernt. Leisten-Signatur mit VERSION (alte Leiste aus Spielständen wird neu gebaut).
- **Beschuss immer von vorne** (User: „von hinten getroffen ist nicht cool“): config.FIGHT_SIDE = "north" für beide
  Schiffe (Plattformen fliegen nach Norden); nil = alte Zufallsrichtung.
- **Kamera bei Waffenwahl** (User): bar.select setzt die Fernansicht immer auf den Hub des Feindschiffs, Zoom 0,6.
- **Schiffsnamen** (User: „cooler klingen“, Stil „Mischung“): scripts/ship-names.lua, deutscher Titel nach Klasse
  (Späher, Korvette, Fregatte, Zerstörer, Kreuzer; feste Arten Plünderer/Mauerbrecher/Kriegsschiff) + Hive-Name aus
  Silben (Vex'Karath, Ath'Skarn), je Spiel ohne Wiederholung (storage.nh_ship_names). ships.spawn nimmt opts.title
  statt opts.name: Wachstation, Kolonieschiff, Landungsschiff. Bestehende Schiffe behalten ihren alten Namen.
- Absturz behoben (committet): Invasionstrupps wählten die fliegende Silo-Rakete als Ziel (kein Leben) →
  nearest_structure nur is_entity_with_health, attack-Befehl per pcall mit attack_area als Rückfall.
- Absturz behoben: roter Zielkreis wurde nach der sofortigen Salve gezeichnet (Ziel schon zerstört) → vorher zeichnen.
- **Ziele einzeln** (User: „jedes Gebäude, das man anzielt, einzeln als Ziel“): Klick = genau das Gebäude unter der
  Maus (daneben: nächstes in 2 Feldern), Rahmen = jedes Gebäude darin (max. 30), Salve reihum verteilt
  (combat.fire(..., targets), forced(decided, name)). Remote fire(platform, names, entity) für Tests.
- **Ruckeln beim Schießen** (User): Messung per remote profile(true) → Log „[nh-prof]“ (combat, damaged, regroup,
  sites, invasions, movers). Kreuzer gegen 20 Gatlings + 10 Raketen + 6 Laser: Kampf-Tick 0,5–2 ms (einmalig ~5 ms
  beim ersten Ziel-/Größen-Erfassen), Schadens-Handler ~25 µs je Treffer, Invasionen/Wachstum < 0,1 ms.
  Gegenmittel: rollendes Feuer (Spur + Geschosse je Turm um 0–40 Ticks versetzt, storage.nh_launch, combat.on_tick
  aus control.lua), Streufeuer nur noch Kugeln einer Sekunde je Salve mit ×3 Schaden (SPRAY_SALVO in
  prototypes/projectiles.lua) → ein Drittel der Kugeln.
- **Railgun-Stottern** (User): rail_shot suchte jedes Feld der Linie einzeln ab (100+ Suchen je Schuss) → eine Suche
  über den achsenparallelen Streifen; Railgun-Schüsse laufen im rollenden Feuer (later, rail = true).
- **Schüsse teilen sich auf** (User): Zielliste eines Klicks gilt für alle Waffenarten, Zähler list.cursor an der
  Liste selbst → jeder Schuss (auch über Arten und Salven hinweg) geht ans nächste noch stehende Ziel.
  Headless: 3 Raketentürme (je 1500 Leben) gewählt, eine Salve aus 10 Raketen → alle drei zerstört.
- **Lags bei Kampfbeginn/Railgun auf großen Schiffen** (User): gemessen mit Schiff 160 × 160, 4800 Gebäude:
  Ziele sammeln 14 ms (alle 10 s), Ausdehnung über alle Felder 25 ms (Kampfbeginn, jede Minute, Railgun braucht sie),
  Enterwelle (shape: alle Felder) ~40 ms → Spitzen 44–58 ms. Jetzt: box_of über Chunks + Randstreifen (2,6 ms, 5 min
  gemerkt), targets nur Geschütze/Spawner + Mauern per Typ-Filter + Vorrat von 40 zufälligen Gebäuden (1–4 ms je
  10 s), Enterer suchen Zufallspunkte auf Fundament in der Ausdehnung (keine Feldliste mehr im Spielstand).
  Ergebnis: einmalig ~8 ms bei Kampfbeginn, sonst 1–3,5 ms je Sekunde. chart_all bei Waffenwahl nur beim ersten Mal.
  Messpunkte „[nh-prof] targets/box“ in combat.lua (nur mit profile).
- **Wegsuche und 5-Sekunden-Ruckler** (User, 2026-12-02: „weitere Optimierungen beim Pathfinding und Lags“): gemessen
  per `factorio --benchmark` (ganze Tick-Zeit inkl. pathFinder/commander, Skript scratchpad ctest\bench.ps1, Spielstand
  bench.zip: 8700 Gebäude, 2 Kasernen mit 50 Truppen, 4 Invasionen). Engine-Wegsuche war nie das Problem (≤ 0,6 ms),
  sondern ein Skript-Tick alle 5 s mit 13–19 ms: regroup suchte für jeden freien Trupp sofort ein Ziel (je ~1 ms,
  400 Gebäude in Lua geprüft), dazu invasions.tick (veh.depot_tick suchte Depots auf der ganzen Oberfläche, ~1 ms
  je Vorposten), alles im selben Tick wie sites und die Kasernen-Wache.
  Jetzt: Zielsuche Stichprobe 80 statt 400, erster Suchring 16; regroup bildet nur die Trupps, inv.dispatch (jede
  Sekunde aus control.lua) schickt höchstens 4 je Sekunde los; 5-s-Aufgaben versetzt (Phase 0 regroup, 120 sites,
  180 invasions, 240 Kasernen-Scan/Wache); Depots nur im Vorposten-Gebiet (depot_tick area); Nester je Trupp alle
  15 s; Munition je Turm-Name gemerkt. Wegsuche: movers gibt nur bei neuem Ziel einen Befehl (vorher alle 30 Ticks
  je Enterer), eigene Truppen erneuern gescheiterte Befehle höchstens alle 5 s (may_retry).
  Ergebnis: Spitzen 19,7 → 4 ms, Schnitt 0,32 → 0,30 ms; Invasion zerstört gleich viel, Truppen kämpfen.
- **Runde 2 (User: „findest du noch mehr?“)**, gemessen auf einer Karte mit 7800 Chunks: jede Suche über einen ganzen
  Planeten kostet dort 11–15 ms (auf größeren Karten mehr). Behoben:
  - Kasernen-Suche und Droiden-Übernahme (allies) suchten alle 5 s jeden Planeten ab (~25 ms auf Nauvis) → Bau-Ereignisse
    (on_built_entity, script_raised_built/revive, on_space_platform_built_entity, on_robot_built_entity mit
    power.on_robot_built zusammen; Filter Kaserne + type unit), volle Suche nur einmal nach Versionswechsel
    (s.scanned, in on_configuration_changed geleert) und bei fill_barracks; Droiden-Rückfall alle 10 min.
    Kasernen anderer Mods per create_entity ohne raise_built werden erst nach dem nächsten Versionswechsel erkannt.
  - Radar-Zählung für die Kolonie-Entdeckung 30 min gemerkt (storage.nh_radar_count).
  - Invasionsstart: anchors_of holte alle Gebäude (47 ms bei 45 000) → Stichprobe aus surface.get_random_chunk
    (20 Anker, 2 ms), Rückfall mit limit 500.
  - Spinnen-Wachen in Hive-Basen suchten ohne Ziel alle 5 s bis 10 000 Felder weit (bis 225 ms je regroup) → Suche
    nur im Umkreis der Leine (nearest_target max), ohne Fund 15 s Pause (s.search_at).
  - sites.tick (8 Orte ~8 ms): Munition nur im Gefecht (site.alerted), zerstört-Prüfung sonst alle 30 s, Bodenabwehr
    ruhiger Orte alle 15 s, Depots nur im Basisgebiet → ~1,3 ms. Headless: Basis zerstört 4 Geschütze am Rand weiter.
  - Nicht lösbar: Hive-Schiff erzeugen kostet 85–140 ms (apply_starter_pack, Engine) + ~45 µs je Fundamentfeld
    (set_tiles, auch ohne correct_tiles) → ein Hänger je ankommendem Schiff (alle 15–40 min).

## Missionen über Plätze, Händler, Schilde, Spezialmunition (User, 2026-12-03)
- **Plätze 1–3 nur für Missionen**: Kolonien sind jetzt Missionen „Kolonie zerstören“ (missions.TYPES.kolonie:
  Wachstation, Basis), sofort sichtbar für Forces mit dem Planeten, bauen weiter Schiffe/Invasionen bis zerstört,
  nicht abbrechbar. Invasionen gehen auf die echten Planeten.
- **Ketten** (config.MISSION.chain, ab Stufe 2: 1/2/3 Abschnitte 45/35/20): sites.open_at, sites.next_leg – nächster
  Platz erst nach dem Abschluss, möglichst anderer Planet; Endbelohnung × (1 + 0,5 je weiterem Abschnitt).
  /nh-mission [art] [stufe] [planet] [kette:n].
- **Leiste am Boden** (scripts/slot-bar.lua, gui.top, aus windows.tick): „Mission abbrechen“ (2 Klicks) bzw.
  „Planetenoberfläche löschen“; dieselben Knöpfe im Missions-Fenster (+ Abschnitt „Erledigte Plätze“).
  Abbrechen (sites.abort): keine Belohnung, Schiffe/Basis weg, Racheschiff über threat.revenge (3 min Vorlauf).
  Löschen (sites.wipe) erst, wenn niemand körperlich unten ist; fertige Plätze ohne Spieler-Sachen räumt
  cleanup_tick selbst ab. Fulgora-Ruinen (fulgoran-ruin-*) gehören dem Spieler und zählen nicht (Fix committet).
- **Händler**: 3 große Gebäude (verschiedene Untergruppen) + Sonderware (config.TRADER.specials: Hive-Waffen,
  Kaserne, Schilde, Nomad-Adern/-Antriebe/-Böden …) + Ausrüstung + Massenware (20–50 Kleinzeug, Böden, Munition),
  Preisdeckel je Fortschritt, markup 1,6. Kauf kommt per Landekapsel (prototypes/trader.lua). Knopf „Händler
  fortschicken“ → Rückkehr in 55–65 min (Anzeige im Kampf-Fenster).
- **Waffen**: alle 46 Geschütze headless geprüft, Puls-Laser = Salvenfeuer (3 × 50 auf 3 Ziele). Plündern erst,
  wenn kein Schiff der Force am Ort mehr Geschütze hat.
- **Schildblase** (shields.intercept): Geschosse enden am Blasenrand, Schild zahlt beim Abschuss (Schaden je
  Geschoss aus mod-data nh-proj-damage; Streukugeln/Fehlschüsse nur SHIELD_LOOSE_SHARE 0,35).
- **Spezialmunition** (prototypes/ammo-shots.lua): Kugeln/Schrot nh-shot-a-<munition> mit echten Effekten,
  Raketen/Granaten echtes Geschoss (Salven-Kopie), Artillerie echtes Geschoss; mod-data nh-ammo-shots.
- Generator: Schilde ab Korvette (SHIELD_PAIRS), neu erzeugt; Generator jetzt bei Sitzung nomad-hive-a0.
- Headless-Test dieser Sitzung: Scratchpad bbtest, Port 34226.
- **Endloses Wachstum** (User, 2026-12-03: „langsamer bauen, aber nicht aufhören, bis man ihn besiegt“): Mütter und
  Kolonien ohne Obergrenze (growth: g.endless = role ~= "mission"), Abstand config.GROWTH.endless: 10 min × (1 + 0,06
  je Bauteil), höchstens 40 min, je Stärke-Stufe 5 % schneller; alle 4 Bauteile 5 Baudrohnen mehr. Missionen gedeckelt.
  Headless (Zeitraffer 60 ≈ 25 Spielstunden): Kolonie 31 Bauteile, 340 → 1538 Gebäude, Sperrzone 70 → 95.

## Generator: echtere Schiffe mit Charakter (User, 2026-12-03)
- User: „mehr echtere Schiffe, die Sinn machen“ (gewählt: klare Bereiche + funktionierende Fabrik + schönere Rümpfe),
  „mehr Gebäude, Schiffe sollen Charakter haben“, „mehr Schilde“, „Kernreaktoren beim Spawnen 1000 °C“. Basen unverändert.
- shipgen.py: make_hull2 = Grundform ohne Zufallsbeulen/-löcher + gespiegelte Ausleger + **Maschinensektion**
  (power_section, genau für die Kraftwerks-Module, place_power(target_v)) + **Triebwerkssektion** am Heck.
  Klassen-Längen um die Sektionen gekürzt; Korvette jetzt Dampf (power dampf), Fregatte/Korvette etwas breiter.
- Triebwerke (place_engines, ENGINES je Klasse 1/1/1/2/2 Paare): je Triebwerk zwei Chemiewerke (thruster-fuel /
  thruster-oxidizer) mit echten Rohren (Anschlüsse aus den 2.1-Prototypen, gespiegelt mit getauschtem Rezept).
- Munition: je Munitionsgeschütz ein Greifarm (turret_feeds), Band (lay_belt, Wegsuche nur linke Hälfte, gespiegelt)
  von der Munitionsstraße (ammo_factory: Sammler → Brecher → Ofen → Assembler, waagerecht/senkrecht, kurz ohne Ofen)
  oder aus Hub/Frachtbucht (hub_feeder), bis zu 3 Bänder; Greifarme ohne Band werden wieder entfernt.
- Charakter-Gruppen (CLUSTERS, ROLE_CLUSTERS): Kommandobrücke/Signalmast, Drohnendeck, Munitionslager,
  Waffenschmiede, Railgun-Werk, Energiebank, Forschungsdeck, Uran-Aufbereitung, Brutkammer, Recycling;
  Kennzeichen je Rolle + 1–2 zufällige; Solar-Schiffe nur sparsame. Vorschau zeigt sie als Pillen (_groups).
- Schilde ab Korvette mindestens ein Paar (sonst neuer Grundriss); Schnitt 2/4/4/6. Hive-Waffen nh-hive-gatling/
  nh-hive-laser in den Familien sturm/laser ab Stufe 4 (selten).
- Entwürfe haben `recipes = {"u,v,rezept", …}`; ships.build (hive-ships.lua) setzt sie nach dem Bau (schaltet sie
  für die Hive-Force frei). hive-power.setup setzt Reaktoren/Wärmerohre/-tauscher auf 1000 °C (bleibt, nichts verbraucht).
- Diagnose: shipgen.FAILS zählt verworfene Versuche je Zeile in generate().
- Headless (Scratchpad rt, Port 34222): alle 200 Schiffe vollständig, 532/532 Triebwerke bekommen Treibstoff und
  Oxidator über die Rohre, 1064/1064 Chemiewerke mit Rezept, 300/300 Reaktoren 1000 °C, 1349/1349 Geschütz-Greifarme
  mit Band. Gebäude je Schiff etwa doppelt (Kreuzer ~480), Erzeugen 90–215 ms (vorher 85–140).
- Im Spiel prüfen: Aussehen der neuen Rümpfe, Kampf-Balance (Geschützzahl gleich, Schilde mehr), Lags beim Ankommen.

## Satelliten-Silo, Tipps & Tricks, Schild-Netz (User, 2026-12-03)
- Startrampe ist jetzt ein **kleines Raketensilo** (nh-satellite-launcher, Name „Satelliten-Silo“): weiter eine Kiste
  (Skript liest das Inventar), 3x3, Bilder des echten Silos auf 1/3 verkleinert (Schatten, Loch, Türen zu, Sockel,
  Front), Icon Silo + lila Satellit.
- **Tipps & Tricks** (prototypes/tips.lua, locale/*/tips.cfg): Kategorie „Nomad Hive“, 17 Einträge (Einführung,
  Bedienung, Entdeckung, Schiffskampf, Waffen, Beute, Angriffe nach Forschung, Überfälle/Invasionen, Mütter,
  Missionen, Landen, Bodenbasen, Truppen, Schilde, Satellit, Auto-Zielen, Händler). Factorio kann Tipps nicht per
  Skript freischalten → Auslöser per Daten (Spielzeit, Forschung, erster getöteter nh-soldier/nh-drone).
  Neue Systeme bekommen hier einen Eintrag.
- Factoriopedia/Tooltips: Beschreibungen für Fahrzeug-/Droiden-Truppen, Hive-Roboport/-Baudrohne/-Lager, Kaserne
  aktualisiert; Satelliten-Forschungen zeigen ihre Wirkung (effect „nothing“ mit Text).
- **Schild-Netz-Fenster** (scripts/shield-net.lua) statt Schilde-Reiter: Knopf über der Titelleiste des Hub-Fensters,
  rechts bündig über Stromnetz/Pinnadel (gui.relative top; rechts außen war er beim User unsichtbar; in die Titelleiste
  selbst kann eine Mod nichts setzen; Factorio startet ohne Steam nicht mit Grafik → kein GUI-Screenshot möglich), Fenster je
  Schiff wie das Stromnetz-Fenster: Balken (Schilde, Schild-Akkus, Laden, Verbrauch, Vanilla-Stil
  electric_*_progressbar mit Text im Balken), Graph (blau Laden / rot Verbrauch je Zeitabschnitt) mit Zeitraum-
  Knöpfen 5s/1m/10m/1h, Listen Verbrauch/Speicher, jeder Generator einzeln. Aufbau nur bei geänderter
  Zusammensetzung, Werte jede Sekunde in place. Hive-Fenster hat nur noch Missionen und Satelliten.
- Fix (committet): deutsche Texte der Gefechtsleiste standen unter [item-name] → Unknown key.
- Im Spiel prüfen: Silo-Grafik, Lage des Schild-Knopfs am Hub, Schild-Netz-Fenster, Tipps-Fenster.

## Mod-Einstellungen „Spielweise“ (User, 2026-12-03: „jeder soll so spielen können, wie er will“)
- settings.lua, alle runtime-global (im laufenden Spiel änderbar), gelesen über config.opt("<name>"):
  nh-ship-attacks (Startkampf, Forschungs-Angriffe, eigene Fertigung), nh-invasions (aus → normales Schiff),
  nh-raids, nh-missions (Missionen + neue Kolonien), nh-trader, nh-boarding, nh-base-growth, nh-biters-fight,
  nh-manual-fire (aus → Auto-Zielen ohne Forschung), nh-victory, nh-frequency (0,25–4, teilt Abstände über
  config.often: eigene Fertigung, Überfälle, Missionen, Kolonien), nh-strength (−2…+3 Stufen über config.tier, auch
  Überfall-Größe). nh-time-scale ans Ende (Test). Remote set_option(name, value) für Tests.
- Headless: alles aus + Feuern per Klick aus → Korvette vom eigenen Schiff automatisch besiegt, keine Überfälle;
  Überfälle wieder an → kommen.
- Fix (committet): roter Sperrzonen-Kreis war für alle sichtbar und verriet die Lage der Basis in der Fernansicht →
  sichtbar nur für Forces, die die Basis-Mitte kartiert haben (zone_tick in sites.tick).

## Satellit 3.0: überall hinschicken (User, 2026-12-03)
- User: „Satelliten, die man überall hinsenden kann; dauert, wenn weit weg, kostet Treibstoff (mehr für längere
  Strecken). Wird ein Planet gelöscht, ist der Satellit weg (Hive räumt auf). Logik-Anschluss zum Automatisieren.“
  Entscheidungen: Ziel per Fenster + Logik, Treibstoff Raketentreibstoff ODER Triebwerks-Treibstoff + Oxidator,
  **keine Lebensdauer** (Forschung nh-sat-life entfernt). Abschuss bleibt: Wachstation eines Hive-Orts nach
  SAT_SHOT_DOWN, solange sie lebt.
- Silo (Kiste, 10 Plätze, Logik-Anschluss) startet von überall (Schiff auch unterwegs). Zwei unsichtbare Tanks
  nh-silo-port-fuel/-oxidizer in den unteren Ecken (Rohr von unten), vom Skript alle 5 s gesetzt/entfernt
  (storage.nh_silos, keine Bau-Ereignisse nötig – Silos gibt es nur auf Plattformen). Flüssigkeit über Fluid-Segment.
- Ziele: alle freigeschalteten Planeten (auch Plätze, Mütter). Entfernung = Sternenkarten-Abstand × SAT_KM (1000),
  Kosten SAT_FUEL (2 + 1 Raketentreibstoff bzw. 200 + 50 Flüssigkeit je 1000 km), Reisezeit SAT_TRAVEL
  (60 s + 11 s je 1000 km, ÷ SAT_TRAVEL_MULT nach Antrieb; User: Nauvis → Aquilo mindestens 5 min). Flüge storage.nh_sat_flights, Ankunft in sats.move.
- Logik: Orts-Signal (Typ space-location, größter Wert) = Ziel, S > 0 = Start; Ort mit Satellit/Flug → kein Start.
- Silo-Fenster (gui.relative am container_gui, name-Filter): Vorrat, Hinweis, je Ziel km/Kosten/Zeit oder
  „unterwegs“/„vor Ort“ + Starten/Steuern; neu gebaut nur bei geänderter Signatur, Countdown in place.
- Oberfläche weg (Platz zurückgesetzt) → Auge ungültig → Meldung sat-cleared. Remote sat_launch(force, target).
- Headless: Flüssigkeits-Start Nauvis → Vulkanus (13 700 km, 900 je Flüssigkeit), Doppelstart abgelehnt, Nauvis 1
  erreicht und nach delete_surface verloren, Logik-Start nach Aquilo, Anschlüsse verschwinden mit dem Silo.
- Im Spiel prüfen: Silo-Fenster rechts am Silo, Rohranschlüsse unten (Lage/Optik), Logik-Anschluss-Grafik.

## Unknown-key-Suche (2026-12-03, committet)
- Prüfweg: statische Schlüssel im Lua-Code gegen locale/de|en, zusammengesetzte Schlüssel je Wertebereich, dazu
  headless Dump aller nh-Prototypen (localised_name/-description) gegen eigene + Vanilla- + Mod-Zip-Texte.
- Behoben: Platznamen in /nh-hive-unlock, Forschungsnamen in Angriffsmeldungen (prototype.localised_name),
  Missionstitel-Rückfall mission-generic-title, Namen für Hilfs-Objekte (data-final-fixes: Geschosse, Strahlen,
  Satelliten-Auge, Silo-Anschlüsse, Kapseln, Kraftwerkskern), Munitionsart nh-mortar, Rezeptkategorie, Untergruppen.
- Tastenbelegungen stehen richtig unter [controls] (Laufzeit meldet custom-input-name, das Spiel nutzt controls).

## Satelliten-Forschungen + Clusterbombe (User, 2026-12-03, nicht committet)
- User: „weitere Satellitenforschungen: schneller, weniger Treibstoff; ein Upgrade, dass man eine Clusterbombe pro
  Satellit mitnehmen kann – teurer, später freigeschaltet“.
- Antrieb jetzt 5 Stufen, gemeint ist die Reise zum Zielplaneten (User): Reisezeit −33/50/67/75/80 % (×1,5 … ×5),
  nebenbei Steuern bis 220 Felder/s, neu nh-sat-fuel-1..3 (Treibstoff
  −20/35/50 %, config.SAT_FUEL_MULT). Alle mit Hive-Wissenschaft.
- **Satellit mit Clusterbombe** (User: „Einmal-Ding pro Satellit; Clusterbombe von Nomad (Orbitalkanone) + Satellit =
  Satellit mit Bombe“): Item nh-recon-satellite-bomb, Forschung nh-sat-cluster-bomb (Antrieb 2 + Militär 4 + mit Nomad
  dessen ncs-orbital-cluster-shell; 1500 × rot … gelb, militär, Weltraum, Hive). Rezept mit Nomad: Satellit + Orbital-
  Clusterbombe (data-updates.lua, Nomad legt sie erst dort an); ohne Nomad: Satellit + 40 Clustergranaten + 200
  Sprengstoff + 1 Rakete. Silo-Fenster „Mit Bombe starten“, Logik: S + B > 0. Kein Nachschub. Abwurf einmal:
  „Bombe abwerfen“ (Silo-/Hive-Fenster) → Fernansicht + Zielwerkzeug nh-sat-bomb-target im Live-Radius;
  nh-sat-cluster-shell (Radius 8, 1000 + 20 Sprengsätze nh-sat-bomblet je 500, Radius 5). Danach normaler Satellit.
  Remote sat_launch(force, target, bomb), sat_bomb(force, location, x, y). Tipp nh-tip-sat-bomb.
- Headless (mit und ohne Nomad): Rezept je nachdem richtig, Start mit Bombe und per Logik (S + B), Abwurf zerstört
  12 Geschütze in einem 4x3-Block, zweiter Abwurf abgelehnt.

## Grafiken aus CMA Graphics (User, 2026-12-03, nicht committet)
- Wie bei Nomad: „CMA Graphics (CC0 machine sprites)“ 0.3.0 von trentmkelly (CC0, keine Abhängigkeit, Bilder kopiert
  nach graphics/cma/, Herkunft in graphics/cma/README.txt; Zip liegt in Downloads\cma-graphics_0.3.0.zip).
  Größentabellen prototypes/cma-sprites/<name>.lua, Helfer prototypes/cma.lua (cma.machine(name, {variant, direction,
  size, glow})). Beim Veröffentlichen Namensnennung im Portal/README (nicht Pflicht, aber wie bei Nomad).
- Vom User gewählt: Schildgenerator = Field Emitter Mk2 (Norden, blaues Leuchten, EEI animation + continuous_animation),
  Schild-Akku = Capacitor Bank Mk1, Schild-Kondensator = Capacitor Bank Mk3 auf 3x3 (Laden vorwärts, Entladen
  rückwärts), Satelliten-Silo = Orbital Receiver Mk2 auf 3x3 (stehendes Bild, Kiste), Truppen-Kaserne = Logistics
  Hub Mk1 auf 4x4 (User: „besserer Kasernen-Sprite“; Luke läuft und Leuchten blau beim Ausbilden; Research Array
  verworfen, Robot-Army-Droidenfabrik verworfen: gleiches Bild wie Robot Army, Bildherkunft unklar). Icons = CMA-Icons (Silo mit lila Satellit).
- Geprüft: Icons im echten Spiel gerendert (qol-Export), Spiel lädt mit Grafik ohne Fehler. Aussehen der Gebäude
  (Größe, Schatten, Animation) im Spiel prüfen.

## Schildblase als eigene Grafik (User, 2026-12-03, nicht committet)
- Freie Schild-Grafiken im Netz waren nur CC-BY-Zauber-Optik bzw. Shield Generators (ohne Lizenz, Vanilla-Beacons) →
  selbst erzeugt: tools/gfx/shield_bubble.py (nur Pillow) schreibt graphics/shield/bubble.png (16 Bilder Waben-
  Schimmer), ripple.png (12, Treffer-Welle), collapse.png (16, Ausfall: Waben zerfallen). Weiß, Farbe per tint.
- Animationen nh-shield-bubble/-ripple/-collapse (prototypes/shield.lua). shields.draw: eine Blase je Generator bleibt
  stehen (storage.nh_bubbles), Farbe/Lebenszeit jede Sekunde nachgeführt (blau/rot eigene, orange/grau Hive).
  Welle in take() (alle Abfang-Wege, höchstens alle 6 Ticks je Generator), Zerfall bei Ausfall (shields.collapse).
- Headless: Blasen im Kampf, verschwinden danach, ~27 Wellen, Zerfall beim Ausfall; Spiel mit Grafik lädt fehlerfrei.
  Aussehen (Helligkeit, Größe der Welle, Ebene air-object) im Spiel prüfen.
- **Überlast** (User, 2026-12-03: „Schild, das von zu viel Schaden überladen wird und eine Weile down geht“):
  config.SHIELD_OVERLOAD {limit 0,6, cool 0,12, down 15}. take() addiert die abgefangene Energie als g.heat, charge
  kühlt je Sekunde um cool × Speicher; über limit × Speicher → shields.overload: 15 s aus (g.down_until), Speicher bleibt,
  Zerfall-Animation, Blase blinkt (blink_interval), Meldung shield-overloaded bzw. hive-shield-overloaded an den Gegner.
  Neustart (try_restart) erst nach Ablauf und ab SHIELD_RESTART. Schild-Netz-Fenster zeigt „überlastet, wieder an in
  n s“ bzw. „Last n %“. Gilt für Hive-Schilde genauso (Salven bündeln lohnt sich). Tipp und Beschreibung ergänzt.
  Headless: 3000 Schaden auf einmal → aus (5 MJ übrig), nach 15 s wieder an; 9 × 400 über 9 s → bleibt an.

## Qualität bei unseren Gebäuden (User, 2026-12-03, nicht committet)
- Achtung 2.1: get_item_count(name)/remove{name} ohne Qualität sehen nur „normal“ → immer get_contents() durchgehen
  bzw. quality mitgeben. Behoben im Silo (Qualitäts-Satelliten/-Treibstoff wurden nie gestartet) und in der Kaserne
  (Qualitäts-Truppen blieben im Ausgang stecken).
- Das Spiel macht selbst: Leben aller Gebäude/Einheiten, Akku-Speicher (legendär 300 MJ), Kasernen-Tempo.
- config.QUALITY_BONUS 0,3 je Stufe: Schildgenerator Speicher × und +1 Feld Radius (shields.gen_capacity/gen_radius,
  Blase wächst mit), Schiffskampf-Geschütze mehr Geschosse je Salve ohne Mehrverbrauch (combat.quality_of: Streufeuer,
  Raketen/Kanonen, Laser/Puls, Railgun, Artillerie, Scharfschützen-Schaden), Silo −8 % Treibstoff je Stufe,
  Satellit +10 % Reisetempo und 30 % längere Abschuss-Frist je Stufe (beste Qualität wird zuerst gestartet,
  Treibstoff schlechteste zuerst), Kaserne: Besatzungs-Schlüssel „item@qualität“, Einheit mit gleicher Qualität
  (auch Einsteigen/Aussteigen). Tipp nh-tip-quality (Auslöser Forschung quality-module), Beschreibungen ergänzt.
- Headless: legendärer Satellit + seltener Treibstoff startet (legendäres Silo 10 statt 16), Schilde 20 + 50 MJ,
  2 legendäre Soldaten (375 Leben), legendärer Raketenturm ~2,6 Raketen je Salve.
- Fix: GUI-Elemente dürfen nicht wie LuaGuiElement-Eigenschaften heißen („name“, „state“, „caption“ …) →
  „Invalid name … contains a property or method with the same name“ (Schild-Netz: name → title, state → gen_state).

## Rückmeldungen 2026-12-03 (Spiel-Test des Users) und Plan
- Behoben + committet: Geschütze greifen Hive-Gebäude an (scripts/turret-assist.lua: Factorio-Geschütze schießen nur auf
  militärische Ziele → alle 2 s bekommen untätige Spieler-Geschütze um Hive-Basen/Vorposten das nächste Hive-Gebäude als
  shooting_target), Hive-Fenster-Reiter sofort gefüllt (on_gui_selected_tab_changed), Fahrzeug-Truppen erst mit der
  Forschung des Fahrzeugs (mod-data nh-ally-vehicle-tech, allies.sync_vehicle_recipes).
- Umgesetzt (nicht committet): Droiden direkt aus Robot-Army-Zutaten in der Kaserne, Auto braucht rote Munition (feste
  Munitionswahl je Kategorie), Hive-Wissenschaft 25 Pakete je Hive-Daten (alle Forschungen ≈ 1 000 Daten statt 2 490),
  Lava-/Ammoniakbecken beim Händler 10–20 Stück à 160 + 25 % Hive-Anteil, Satellit zum eigenen Standort 10 s / 1 Treibstoff.
- Reihenfolge laut User: 1 Außenposten-Knopf (selbst Missionen erzeugen: leicht/mittel/schwer, zufällige Schiffe +
  Bodenbasis, jede 10. ein Boss, an Fortschritt angepasst, gemütlicher Anfang), 2 Hub-Fenster aufräumen (Landen neben
  Notlandung + Landeplatz wählen, Kampf-Fenster kompakt – auf 1920er-Bildschirmen sieht man nur ~50 % des Hubs, Schild-
  Knopf näher am Stromnetz-Knopf, wenn das Schaltungsnetz offen ist), 3 Kaserne-Upgrades (Tempo, Modulplätze 1–4,
  Produktivität, bis 25 % Qualitäts-Chance), dann Vulkanus-Balance (Zerstörer früh zu stark), mehr Hive-Waffen (Fund),
  Tresor-Restzeit + Knopf „Beute in den Hub“, Lufttruppen (vorher passende Mods suchen).
- Offen ohne Wahl: Truppen-Leiste mit Knopf je einzelner Truppenart, „Halten“ = Position, neuer Befehl „Stopp“, kleinere
  Kollision eigener Einheiten an eigenen Gebäuden, Wegfindung. Höhenfehler vieler Gebäude („einen Block höher als die
  Textur“) und Silo „4x4 statt 3x4“: Screenshot vom User nötig. Satellit hat die Mission „wieder direkt gefunden“.

## Außenposten suchen (User, 2026-12-03, nicht committet)
- Hive-Fenster, Reiter Missionen, Abschnitt „Außenposten suchen“: Knöpfe Leicht/Mittel/Schwer (tags win_outpost) →
  sites.open_outpost(force, diff, prefer): freier Platz an einem freigeschalteten Planeten, bevorzugt am Planeten des
  Spielers; immer nur einer gleichzeitig (sites.outpost_running); jeder 10. (storage.nh_outpost_req.n) ist „boss“.
  Stufe = progress.tier + config.OUTPOST.tier_add (−1/0/+1/+1) + Planeten-Aufschlag. Basis: leicht/mittel Kolonie-Basen,
  schwer/Boss Missions-Basen (storage.nh_base_role während open_at → generated/BASE_DISTANCE). Geschütze zusätzlich ×
  OUTPOST.keep (0,6/0,85/1/1), End-Beute × OUTPOST.reward (0,5/0,8/1,2/2,5). site.outpost; zählt nicht zu max_open.
- Missions-Arten missions.TYPES op-leicht-/op-mittel-/op-schwer-(flotte|basis), op-boss (Station + Zerstörer, 2 Lager,
  Halten + Basis, Flaggschiff-Kreuzer). Titel outpost-title, Texte locale/*/missions.cfg, Tipp nh-tip-outposts.
  Remote open_outpost(force, diff, planet), outpost_state().
- Headless: 11 Anforderungen über alle Planeten, 10. = Boss, zweite gleichzeitige → busy, Stufe 0 → nur 2 Geschütze.

## Hub-Fenster aufgeräumt (User, 2026-12-03, nicht committet, GUI im Spiel prüfen)
- Unten am Hub: eigene Leiste (thud-land.lua, PANEL_VERSION 2) links bündig mit top_margin −40 in Thuds Reihe
  „Step out / Emergency landing“ geschoben (fremde GUI ist für Mods nicht erreichbar). Knöpfe „Landeplatz“ und „Landen“.
  Landeplatz: Fernansicht auf den Planeten darunter + Werkzeug nh-landing-site (prototypes/landing-site.lua), Klick →
  remote thud.set_landing_site (headless geprüft), grüner Kreis, zurück; Rechtsklick bricht ab.
- Kampf-Fenster (gui.lua) standardmäßig eingeklappt: schmale Leiste mit Hive-Kern-Knopf (Zahl = Gegner, rot im Gefecht,
  Tooltip mit Namen), Schild-Netz- und Satelliten-Knopf; aufgeklappt mit Einklapp-Knopf, Breite 260–340.
  storage.nh_combat_open je Spieler.
- Schild-Knopf oben: Anker-Leiste nicht mehr dehnbar (ANCHOR_VERSION 3) → so breit wie das Hub-Fenster, Knopf über
  dessen rechtem Rand statt über den Seitenleisten (Annahme nach Thuds Kommentar, im Spiel prüfen).
- Nachbesserung (User): Landen-Leiste v5 nach Screenshots: Leisten unten am Hub stehen NEBENEINANDER (Thuds zuerst) → unsere ohne Versatz, left_margin 4. Davor v3:
  Englisch) und top_margin −34 → wandert mit Thuds Knöpfen mit (PANEL_VERSION 3). Schild-Netz-Fenster: Größe − / +
  (SIZES 1–5, storage s.size) und Anpinnen (s.pinned: nicht player.opened, bleibt bei E/Esc/Hub zu). Außenposten zeigen
  ihre Belohnung (End-Beute, Bonus-Gebäude, Phasen-Beute) erst nach Erhalt (win-outpost-reward-hidden).
- Offen: User möchte Thuds „Step out onto the deck“ mit Nomads Raumanzug verbinden – Rückfrage gestellt.
- Missions-Leiste oben (slot-bar.lua) nur noch für die angepinnte Mission (Pinnadel-Knopf in der Missionskarte,
  storage.nh_mission_pin), überall sichtbar, mit Phase + Zielen der aktiven Phase, Schließen-Knopf löst sie.
- Fix committet: Vulkanus-Würmer („Zerstörer“) auf Plätzen kamen über territory_settings der Planeten-Kopien → entfernt,
  bestehende Oberflächen per sites.clear_all_demolishers (on_configuration_changed). Wunsch: ab Fortschritt
  config.SLOT_WORMS_TIER (7, Kryo = „nach Aquilo“) bekommen neu angelegte Plätze die Reviere ihres Planeten zurück
  (sites.maybe_worms in build_base; headless 37 Reviere). Remote progress_tier(force, fresh) für Tests.
- Zähler zerstörter Außenposten je Schwierigkeit (storage.nh_outpost_req.done), im Abschnitt „Außenposten suchen“.
- Variante A (Nomad-Mod, nicht committet): Thuds „Step out onto the deck“ → Nomad tauscht die normale Figur gegen den
  Raumanzug (spacesuit.lua adopt_pending, Raumanzug erforscht + Aussteigen erlaubt). Nur im Spiel prüfbar.

## Kaserne-Upgrades (User, 2026-12-04, nicht committet)
- prototypes/barracks-upgrades.lua (data-final-fixes, nach allen Truppen-Rezepten), alle mit Hive-Wissenschaft:
  nh-ally-speed-1..4 (+25 % je Stufe, Skript schiebt crafting_progress jede Sekunde nach), nh-ally-modules-1..4
  (Kasernen-Stufen nh-ally-barracks-m1..m4 mit 1–4 Modulplätzen, gleiches Item; allies.sync_barracks tauscht alle
  Kasernen der Force per fast_replace – Rezept, Module, Inhalt, Nummer, Besatzung, Truppen bleiben; auch beim Bauen),
  nh-ally-productivity-1..5 (+10 % change-recipe-productivity auf alle Ausbildungs-Rezepte), nh-ally-quality-1..5
  (+5 % je Stufe: Aufwertung wird vorgemerkt (b.q_up, max 5) und beim Aussteigen/Einsteigen angewandt – der Ausgang
  hat nur einen Platz, Umtauschen dort verlor Stücke). Ausbildungs-Rezepte erlauben jetzt Produktivität und Qualität.
  allies.BARRACKS_NAMES/IS_BARRACKS für alle Namen (Bau-/Klon-Filter in control.lua).
- Headless: Kaserne nach Modul-Forschung 2 → -m2 mit 2 Plätzen, Rezept und Magazine bleiben; Tempo 4: 3 → 6 Soldaten
  je Minute; Seltenheit 5: 4 von 24 „ungewöhnlich“.
- Bonusproduktion: (überholt, Tempo ist jetzt local_effect – das Spiel füllt den Bonus-Balken selbst). Headless (Tempo 4, Ersatz jede Sekunde): ohne Produktivität 22, mit +50 % 32 Soldaten in 2 min.
- Plätze (Nauvis 1 … Aquilo 3) jetzt in der Originalfarbe des Planeten (User: „derselbe Planet“) mit Nummer unten rechts
  (signal_n), auch im Verbindungs-Icon; Sternenkarte ungetönt. Per qol-Export im Spiel gerendert geprüft.

## Mehr Hive-Waffen (User, 2026-12-04: „mach alle, mach sie noch ein bisschen spezieller“, nicht committet)
- prototypes/hive-weapons.lua, rot, nur Fund: Schwarmwerfer nh-hive-rocket (doppelte Feuerrate, halber Verbrauch, +8),
  Glutspeier nh-hive-flamer (Brennstoffkern: scripts/hive-weapons.lua füllt alle 5 s Leichtöl nach, ×1,5, +6),
  Erdbrecher nh-hive-mortar (lädt alle 15 s eine Mauerbrecher-Granate nach bis 5, schneller, +10, Icon mit Granate),
  Lanze nh-hive-railgun (halber Verbrauch, ×1,5, +12), Sturmspule nh-hive-tesla (eigene chain-active-trigger-Kopie
  nh-hive-chain-*, doppelte Sprünge, ×1,5, +4), Schildkern nh-hive-shield (shields.GEN_NAMES: ×2 Speicher, +4 Radius,
  lädt 1 MJ/s ohne Akkus, Überlast 90 %). Selbstversorger über Bau-/Klon-Ereignisse (control.lua) + rescan bei
  Versionswechsel, Takt phase 60.
- Fundorte: Tresore (Werft +Schwarmwerfer, Labor +Schildkern, Depot +Glutspeier, Bunker +Sturmspule), Phasen-Beute
  (Artillerie Erdbrecher, Schild Schildkern, Kraftwerk Sturmspule, Bunker-Flaggschiff Lanze), Boss-Außenposten 2
  zufällige, schwere 35 % eine (config.HIVE_WEAPONS/HIVE_WEAPON_DROPS, config.random_hive_weapon), Kreuzer-Wracks 15 %,
  Händler (Schwarmwerfer, Glutspeier, Sturmspule, Schildkern). Schiffskampf: alle Hive-Waffen Stärke ×2 (HIVE_POWER).
- Headless: alle Prototypen, Glutspeier 100 Leichtöl, Erdbrecher lädt nach, Schildkern 40 MJ + Selbstladung,
  Tesla-Kette vorhanden. Icons per qol-Export geprüft.
- Auto-Zielen (User, 2026-12-04: „erst später, alle 3 Space-Age-Anfänger-Wissenschaften“): nh-auto-targeting braucht
  Metallurgie-, Elektromagnetik- und Agrar-Wissenschaft (Voraussetzung + Zutat), 500 × rot/grün/blau/Weltraum/3 Planeten/
  Hive. Achtung 2.1: Wissenschaftspakete sind in data.raw nicht mehr unter `tool`.
- Qualität der Hive-Waffen (User, 2026-12-04: „früh schon Chancen auf legendär, nur nicht so groß“): Funde würfeln
  Qualität nach Fortschritt (config.HIVE_WEAPON_QUALITY, hive_weapon_quality/hive_quality_loot): legendär Stufe 0 ~1 %,
  4 ~7 %, 8 ~13 %; Boss +3 Stufen. Gilt für Tresore (site.tier), Missions-Beute (scaled_loot), Außenposten-Funde,
  Kreuzer-Wracks; Händler würfelt schon selbst. Erdbrecher lädt je Stufe 20 % schneller, Glutspeier hält 30 % mehr Öl.
  Remote roll_hive_quality(tier, bonus) für Tests.
- Tresor-Restzeit + „Beute in den Hub“ (User, 2026-12-04): Text über dem Tresor (vault_label, alle 5 s: „wird
  eingenommen – noch n s“ / „umkämpft“ / „Truppen heranbringen“), Missions-Fenster „noch m:ss“ + „niemand am Tresor“,
  angepinnte Leiste „noch n s“. Eingenommener Tresor: Knopf „Beute in den Hub“ am Kisten-Fenster (scripts/vault-gui.lua,
  gui.relative container_gui) und im Missions-Fenster → missions.vault_empty: lootfly.deliver (orbit_first), Tresor
  verschwindet. Remote vault_send(force, slot). Headless: Countdown 40→10 s, Beute (mit Qualität) im Hub.

## Truppen: Höchstzahl, Wieder-Einsteigen, Evakuierung, Festhängen (User, 2026-12-04, committet)
- User: „Truppen bleiben unten und blockieren die Höchstzahl“. config.ALLIES.per_force 150 → 300. Besatzung, die wegen
  der Höchstzahl nicht aussteigen kann: einmal Meldung ally-limit (mit gps), Kaserne roter Status ally-limit-status.
- Abheben (allies.on_cloned, Boden → Plattform): eigene Truppen im Umkreis ALLIES.recall (150) steigen wieder ein, soweit
  Platz ist (erst die der Kaserne, dann solche ohne lebende Kaserne), Meldung ally-reboarded.
- Platz-Oberfläche wird gelöscht (wipe_now, recycle, open_at, rebuild_old): allies.evacuate holt Truppen und Besatzungen
  von Bodenkasernen in Kasernen eigener Schiffe im Orbit dieses Ortes, der Rest geht verloren (ally-evacuated/ally-lost).
  sites.occupied zählt Einheiten (type unit) nicht mehr → zurückgelassene Truppen halten Plätze nicht fest.
- **Festhängen am gelandeten Schiff** (OFFEN Punkt 1): Kaserne auf T.H.U.D-Boden (Kollisionsebene thud_platform_floor)
  → Rampe (ramp_point: nächster begehbarer Punkt 3 Felder außerhalb des Schiffsbodens, kein Wasser). User: „Rampe nur
  ohne Tor“ – exit_decided prüft einmal je Kaserne per surface.request_path (1 x 1 Feld, can_open_gates) einen Weg von
  der Kaserne zur Rampe (Ergebnis über on_script_path_request_finished → allies.on_path; bis dahin Status „Sucht einen
  Ausgang“, Besatzung bleibt an Bord). Weg da → aussteigen/sammeln/einsteigen neben der Kaserne, durch Tor/Lücke;
  kein Weg → an der Rampe (allies.barracks_exit; Aussteigen nie zurück auf den Schiffsboden). Headless: Schiff mit Tor
  50 innen ausgestiegen, 50/50 durchs Tor am Ziel und wieder eingestiegen; Schiff ohne Tor 50 an der Rampe, 50/50. Fahrzeug-Truppen nh-av-* haben
  höchstens 1 x 1 Feld Kollision (Einheiten drehen ihre Box nicht; Panzer 1,8 x 2,6 kam durch keinen Gang). Einheiten
  mit Befehl „wander“ gelten als untätig (idle) und bekommen ihren Auftrag neu; Angriff = compound go_to + attack_area.
  Remote ally_order nimmt auch Oberflächen-Namen. Headless: Schiff mit geschlossenem Mauerring und Assembler-Reihen
  gelandet → je 25 Soldaten/Droiden/Autos/Panzer 180 Felder weit am Ziel (vorher Panzer 0/25), Einsteigen 100/100.
- **Tore** (User 2026-12-04: „Truppen sollen nicht durch Mauern/Rohre glitchen, Pathfinding muss durchs Tor“): Factorio
  öffnet Tore nicht für Einheiten, die Wegsuche sieht sie als Mauer. allies.go: vor jedem Laufbefehl öffnen sich Tore
  der Force in 30 Feldern für 7 s (request_to_open; scheitert der erste Weg, plant der nächste mit offenen Toren),
  allies.tick hält Tore in 6 Feldern um laufende Truppen offen. Headless: durch Mauern und Rohre kommt keine Truppe
  (auch Panzer mit 1 x 1 nicht – Mauer-/Rohrbox 0,58); Mauerring mit Tor (beide Ausrichtungen) 50/50 raus und mit
  „Wache“ 50/50 wieder rein, Ring ohne Tor 0/50.
- Remote ally_debug(force). Headless (Scratchpad et, Port 34227): Landen 25 → Abheben 0 unten/25 an Bord; bei 300
  bleibt die Besatzung an Bord; Platz mit 50 Truppen gelöscht → 25 in die Orbit-Kaserne, 25 verloren.

## Flughafen + Kasernen-Kapazität (User, 2026-12-04, committet, im Spiel ungetestet)
- User: „Aircraft (mods.factorio.com/mod/Aircraft-space-age, MeteorSwarm, MIT) mit neuem Gebäude Airport, 2–3 Flugzeuge
  je Gebäude, am Anfang 1, per Forschung mehr; Kasernen-Upgrade für Kapazität“. Gewählt: fliegende Truppen, Bild
  Signal Mast Mk2 (CMA, 6x6, quadratisch über tools/gfx/cma_square.py). info.json: „? Aircraft-space-age“.
- Flugzeuge = Autos ohne Kollisionsebene (Aircraft: gunship, jet, flying-fortress + -carbon-fiber; cargo-plane bewusst nicht (User: „macht keinen Sinn“, NO_COMBAT in hive-vehicles);
  AircraftRealism-„-flying“ übersprungen). hive-vehicles: Hive-Flugzeuge nh-v-* fliegen (Ebene nh_drone, Tempo 0,18–0,3).
  ally-vehicles: eigene Flugzeug-Truppen nh-aa-<flugzeug>, Untergruppe nh-ally-aircraft, Kategorie nh-ally-airfield,
  60 s; Freischaltung über Forschung nh-ally-airport + Forschung des Flugzeugs (sync_vehicle_recipes).
- prototypes/airport.lua (data-final-fixes, nur wenn es Flugzeuge gibt): nh-ally-airport (Kopie der Kaserne, 6x6, 1 MW,
  3000 Leben), Rezept 100 Stahl/200 Beton/40 rote Chips/2 Radar, Forschung nach Kaserne + gunship-Forschung, Tipp
  nh-tip-airport. Skript: Flughafen ist eine „Kaserne“ (BARRACKS_NAMES, Besatzung, T.H.U.D, Leiste), allies.fits:
  Flugzeuge nur in Flughäfen, sonst nur Kasernen (Abheben, Evakuieren, fill). Kein Umrüsten auf -m1..m4.
- Kapazität allies.capacity(e): Kaserne 25 + 5 je nh-ally-capacity-1..5 (bis 50), Flughafen 1 + nh-ally-airport-slots-1..2
  (bis 3), config.ALLIES capacity/capacity_step/airport. Forschungen in barracks-upgrades.lua (Hive-Wissenschaft).
- Truppen-Leiste: Art „air“, eigene Reihe „Flugzeuge“.
- **Zwei Waffen** (User: „Zwei Waffen per Skript“): Einheit hat nur das MG (bei Flugzeugen feste panzerbrechende
  Munition, höchstens 10 Schuss/s – vorher zufällig Uran mit 20/s, ein Geschütz in 1 s weg). Zweitwaffe per
  scripts/air-weapons.lua (mod-data nh-air-weapons aus hive-vehicles.second_weapon: Kanone > Napalm > Raketen, feste
  Munition): Gunship Rakete alle 1,5 s, Jet Napalm-Strom alle 3 s, Fortress Sprenggranate alle 3 s aufs nächste
  Feindziel in Reichweite. Erfasst in allies spawn / veh.spawn (air.track), Takt aus allies.tick.
  Headless: je Flugzeug 3 Hive-Geschütze zerstört, Schaden MG + Explosion (Raketen/Kanone) bzw. Feuer (Napalm).
- **Begrenzte Munition** (User: „zurück müssen, um nachzuladen“, nur eigene Flugzeuge): config.AIR_AMMO (MG 200 Schuss,
  Raketen 12, Napalm 6, Granaten 8). MG-Verbrauch geschätzt: jede Sekunde mit Feind in MG-Reichweite 60/Takt Schuss.
  MG leer oder (Zweitwaffe leer und MG < 50 %) → u.rearm (Wache/Befehle ruhen), Flug zum Flughafen mit distraction none
  (fehlt er: nächster eigener, sonst stehen bleiben), dort je Sekunde 2 Magazine + 1 Zweitwaffen-Munition aus dem
  Eingang (jede Munition der Kategorie). Leer → Status ally-airport-no-ammo (rot). Voll (Zweitwaffe: soweit da) → alter
  Befehl weiter. Flugzeug-Rezepte enthalten deshalb auch 10 Zweitwaffen-Munition (nur Rezept-Zutaten passen in den
  Eingang). Remote ally_air(force). Achtung 2.1: Kategorie über LuaItemPrototype.ammo_category, AmmoType hat keine.
  Headless: Gunship schießt leer (~20 s), fliegt zurück, wartet rot, lädt nach Einfüllen in ~9 s, greift wieder an,
  zweite Runde ebenso.
- Headless (Aircraft 2.3.5 aus GitHub gezippt, nur Test): 8 Flugzeug-Rezepte, Flughafen 1 → 3, Kaserne 25 → 50,
  Flugzeuge nicht in die Kaserne (8 Rezepte vor dem Cargo-Ausschluss), 3 Flugzeuge fliegen 80 Felder über einen Wassergraben und zerstören 2 Hive-Geschütze,
  steigen wieder in den Flughafen ein. Ohne Aircraft lädt alles ohne Flughafen. Im Spiel prüfen: Aussehen Flughafen/
  Flugzeuge (rote/blaue Tönung, Schatten), Leiste.

## Munitionslager am Flughafen (User, 2026-12-04, committet, im Spiel ungetestet)
- User: „Aircraft bringt Spezialmunition mit – integriert?“ → Lücken: Flughafen-Eingang nahm nur Rezept-Zutaten, MG
  immer panzerbrechend. Jetzt Kiste nh-airport-ammo (prototypes/airport.lua, 12 Plätze, ohne Kollision, unzerstörbar,
  nicht abbaubar) in der Ecke unten links (airport.position + (−2,5; 2,5)); air.chest_of legt sie an (übernimmt eine
  geklonte bei T.H.U.D), depot_tick je Sekunde, Flughafen weg → Inhalt auf den Boden. Greifarme liefern hinein
  (drop_target ist die Kiste, nicht der Flughafen – headless geprüft).
- Nachladen erst aus dem Lager, dann aus dem Eingang. Geladene Munition zählt: a.mg_mult = Schaden der Munition /
  panzerbrechend (nur ≥ 1, Uran 2,4); air.on_damaged (control.lua) setzt Zusatzschaden für MG-Treffer (Schadensarten
  der panzerbrechenden Munition – Bob's teilt in physical + bob-pierce). Zweitwaffe verschießt Geschoss/Strahl der
  geladenen Munition (a.sec_item, z. B. Explosivrakete). Napalm im Schiffskampf bewusst nicht (Flammenwerfer).
- Headless: Uran-MG 2,4-facher Schaden, Explosivraketen fliegen, Abriss → Inhalt am Boden.

## Zerstörtrupp gegen Fernbeschuss, MG schwächer (User, 2026-12-04, committet, im Spiel ungetestet)
- User: „Artillerie-Schiff + Langstrecken-Artillerie → vom Außenposten oder Hive ein Zerstörtrupp (Flugzeug und alles)
  gegen den Angreifer“. scripts/counter-strike.lua, counter.on_damaged aus on_entity_damaged (control.lua): Hive-Gebäude
  getroffen, Verursacher artillery-turret/-wagon oder weiter als COUNTER.min_range (60) → je Oberfläche höchstens alle
  3 min ein Trupp aus der Basis (Hive-Ort: site.base_at, Stärke sites.bonus + nh-strength) bzw. dem nächsten gelandeten
  Invasions-Vorposten (Stärke 1): Flugzeuge (veh.pick_air, mod-data air), Fahrzeuge, Soldaten, Drohnen (config.COUNTER),
  jeder einzeln compound go_to → attack Schütze → attack_area. 5 min nicht in die Wellen von sites.defend
  (storage.nh_counter_units). Meldung counter-strike mit gps + Alarm an die Force des Schützen. Remote
  counter_strike(entity, x, y). Tipp im Eintrag nh-tip-ground-bases.
- Headless (Außenposten „mittel“ auf Nauvis 2, Artillerie 150 Felder entfernt, echtes artillery-projectile): Trupp
  14 Einheiten (1 Flugzeug), Flugzeug nach ~8 s am Geschütz, Bodentruppen nach ~55 s, Artillerie verliert Leben.
- Flugzeug-MG (Hive und eigene): damage_modifier 0,5 (User: „MG bisschen zu stark“).
- Achtung Locale: Mehrzeilige Tipps nur mit wörtlichem 
 in EINER Zeile (Python-Heredocs haben echte Umbrüche erzeugt →
  „Unexpected character“ beim Laden).

## B behoben: Truppen-Ausgang am Boden, Hive-Drohnen (2026-12-04)
- B2 Truppen an eigenen Gebäuden: dichte Fabrik (1600 Gebäude, Assembler-Reihen, Greifarme, Bänder, Rohre) ist kein
  Problem (50/50 Soldaten, Panzer). Hängen blieb man nur, wenn der Ausstiegspunkt südlich der Kaserne eine geschlossene
  Tasche ist (0/50). allies.ground_exit: Flutfüllung über Felder (Kollisionsebenen der Soldaten, Tore offen) ab dem
  Ausstiegspunkt; erreicht sie 24 Felder Abstand oder 400 Felder, ist die Seite offen, sonst Osten/Westen/Norden
  (b.side_exit, barracks_exit liefert ihn). Neu geprüft alle 10 min. Headless: Tasche unter der Kaserne → 50/50.
- B3 Drohnen: (1) Todes-Geister – das Lager wurde nur alle 30 s aufgefüllt, bis dahin hatten die Drohnen kein Material
  → jetzt alle 5 s, Wiederaufbau in ~5 s. Kasernen (nh-barracks) und Kraftwerkskerne haben kein Item und werden bewusst
  nicht wieder aufgebaut. (2) Fundament auf dem Ammoniak-Ozean/Lava: Das Fundament-Item darf nur auf Wasser
  (tile_condition), Drohnen schwebten ewig darüber. Eisplattform ginge, trägt aber keine „meltable“-Gebäude (Roboport).
  config.robot_foundation(boden): Geister nur, wo erlaubt, sonst setzt growth das Fundament sofort selbst; assist räumt
  alte unmögliche Geister sofort ab. Headless Aquilo: 440 Felder Fundament, keine hängenden Geister/Drohnen.
- Flugzeuge: Lager leer, Magazin aber mindestens halb voll → wieder los (vorher ewig gewartet).
- B1 (Gebäude „einen Block höher“) braucht weiter einen Screenshot.

## Satelliten-Knopf oben (User, 2026-12-04, committet, GUI im Spiel prüfen)
- „Satelliten-Knopf nicht im Missionsmenü, sondern oben neben dem Hive-Knopf“: windows.lua ohne Reiter, zwei Fenster
  (WINDOWS: missions = nh_main, satellites = nh_sat_win), Knopf nh_top_sat (Satelliten-Icon, tags v2) rechts neben
  nh_top_main, nur wenn nh-recon-satellite erforscht ist oder Satelliten fliegen. Knopf oben = an/aus, Knöpfe im
  Kampf-Fenster öffnen. Altes Reiter-Fenster wird beim ersten Takt geschlossen. windows.open(player, 2) = Satelliten.
- Texte: „schleifen“ → „zerstören“ (User verstand es nicht), Tipps nennen die Knöpfe oben links.

## Hive-Reparatur gebremst, Depot-Panzerung, Halten mit Zielpunkt (User, 2026-12-04)
- „Der Hive repariert extrem schnell“ (committet): Lager der Hive-Drohnen bekommt nur noch, was die Geister gerade
  brauchen (Überschuss wird entfernt). Wiederaufbau zerstörter Gebäude erst nach config.GROWTH.rebuild.delay (2 min),
  je Basis höchstens eines alle rebuild.every (20 s); Bauteil-Geister des wachsenden Moduls sofort. assist setzt
  Todes-Geister nicht mehr selbst. Reparaturtürme: Start 10 Pakete, im Gefecht +2 je Minute bis 10 (GROWTH.repair,
  vorher 20 alle 5 s). Headless: vorher alles nach 10 s wieder da, jetzt erstes Gebäude nach ~2 min, dann alle 20 s.
- „Fahrzeugdepot geht mit 150 Soldaten kaum kaputt“ (committet): flache Panzerung physical decrease 10 schluckte
  Soldaten-Kugeln (4 Schaden) fast ganz → decrease 1 (Depot), Hive-Kaserne/Späher-Träger 5/3 → 1.
  Headless: 50 Soldaten zerstören das Depot (3000 Leben) in < 10 s.
- „Halten mit Standort“ (committet): Halten ist jetzt ein Klick-Befehl wie Angriff – Punkt anklicken, Truppen
  gehen verteilt hin (ohne Ablenkung) und halten dort (hold_tick). Headless: 50 Soldaten am Punkt, laufen einem
  Feind 45 Felder weiter nicht nach.

## Händler nach Siegen + Knopf am Hub (User, 2026-12-04, committet)
- Händler kommt zusätzlich nach jeder abgeschlossenen Mission (auch Kolonie, Kette erst am Ende) und jedem 2. Außenposten
  (config.TRADER.outposts_per_visit, Zähler storage.nh_outpost_req.trader): missions.finish setzt storage.nh_trader_call,
  trader.tick holt ihn nach call_delay (30 s) ab – an den Ort des Sieges, wenn dort ein Spielerschiff steht, sonst zu
  einem beliebigen Schiff; ist er schon da/aus/zerstört, verfällt der Ruf. Meldung trader-called. Remote trader_call(ort).
  Ziel = echter Planet des Platzes (Vulkanus 2 → Vulkanus, User), Schiff dort oder noch am Platz zählt als „vor Ort“.
  Headless nicht prüfbar (Händler nur für Forces mit Spielern) – im Spiel prüfen.
- Kampf-Leiste am Hub (eingeklappt): Münz-Knopf „Handeln mit …“, wenn der Händler am selben Ort ist (nicht im Kampf).
- Schild-Knopf oben am Hub entfernt (User: doppelt) – nur noch links in der Kampf-Leiste; refresh_anchor räumt alte weg.
- Erster Besuch sonst 90–150 min nach Spielstart, braucht ein Schiff mit Hub an einem normalen Ort (Tipp ergänzt).

## Spielstart-Einstellung (User, 2026-12-04, committet)
- Startup-Einstellung nh-start (settings.lua, Auswahl): nomad (Standard, Nomad-Mutterschiff; ohne Nomad normaler Start
  + Hinweis start-no-nomad), vanilla (normaler Absturz-Start; mit Nomad remote disable_auto_player_setup + Absturzstelle
  wieder an – Nomads Regeln bleiben), colonizer (IN ARBEIT: Flotte config.START_FLEET im Orbit von Nauvis: Mutterschiff,
  Artillerieschiff, 2 Landeschiffe, Zerstörer). scripts/start.lua, nur bei neuem Spiel (on_init bei Tick 0).
- Kolonisator: Mutterschiff mit Nomad = Nomads Schiff (create_mothership), sonst Platzhalter; übrige 4 Schiffe sind
  Platzhalter (Fundament w × h + Hub, Starterpaket). Ohne Nomad setzt start.tick Spieler 1 s nach Erstellen aufs
  Mutterschiff. TODO: echte Entwürfe (Feld design in START_FLEET, ships.build braucht dann einen force-Parameter).
- Einstellung nh-mothership-game-over (runtime-global, Standard aus): Hub des Mutterschiffs stirbt (on_entity_died, Typ
  space-platform-hub) → Meldung mothership-lost + set_game_state verloren; bei mehreren Teams nur dieses Team (Zuschauer).
  Mutterschiff = Kolonisator-Flotte[1] bzw. Nomads Schiff (remote create_mothership nur, wenn die Force Schiffe hat),
  gemerkt mit Name (T.H.U.D-Abheben = neue Plattform). Achtung: Spieler-Hubs nehmen keinen Schiffskampf-Schaden – sterben
  nur durch Enterer/Asteroiden. Headless: Landeschiff zerstört → nichts, Mutterschiff → Spiel beendet (Server: weiterspielen).
- **Hubs abschießbar** (User, 2026-12-04: „Leben ×5, dafür immer abschießbar“): data-updates.lua max_health aller
  space-platform-hub ×5 (5000 → 25 000), config.HIVE_HUB_DAMAGE 2: Hive-Hubs nehmen im Kampf doppelten Schaden (User: „doppelt, nicht 5x“ –
  halten 2,5-mal so lange wie früher). Spieler-Hubs nicht mehr geschützt (Salven, Railgun, Mörser, Zielliste), eigene Schilde fangen am Hub ab.
  Wehrlos (keine Geschütze) bleibt Plündern + Abzug. Headless: Hub fällt → Kampf endet ohne Fehler, Hive bleibt.
- Schilde halten doppelt so viel (User: „Schilde fallen zu schnell“): SHIELD_JOULES 5000 → 2500 J je Schadenspunkt
  (gilt für Spieler- und Hive-Schilde; Generator 20 MJ = 8000 statt 4000 Schaden, Überlast ab 4800 statt 2400 auf einmal).
- Händler nach Siegen fliegt jetzt immer zum Planeten des Sieges, auch ohne Spielerschiff dort.
- Headless: Kolonisator ohne Nomad 5 Schiffe (Fundament 1200/480/256/256/720), mit Nomad Mutterschiff = Nomad-Schiff.
  Spieler-Teil (aufs Schiff setzen, Vanilla-Start mit Nomad) nur im Spiel prüfbar.

## >>> OFFEN (Stand 2026-12-04, vom User zum Merken) <<<
1. ~~Kollision der eigenen Truppen~~ → behoben 2026-12-04 (Ausgang am Schiffsrand, kleinere Fahrzeug-Box, siehe
   „Truppen: Höchstzahl …“). Im Spiel prüfen, ob es auch bei eigenen Gebäuden am Boden (ohne Schiff) reicht.
2. ~~Kasernen-Seltenheit wirkt nicht / nicht angezeigt~~ → behoben 2026-12-04: Tempo und Qualität sind jetzt echte
   Effekte (LuaEntity.local_effect, Prototyp uses_local_effects; allies.apply_effects: +0,25 Tempo bzw. +0,05 Qualität
   je Stufe, Qualitätsmodul 1 = 0,01). Steht im Gebäude-Info, Spiel rechnet Bonusproduktion/Qualität selbst; Skript-
   Umweg (crafting_progress, b.q_up) entfernt. Headless: effects {quality 0,25, speed 1}, 8 von 28 „ungewöhnlich“.
3. ~~Lufttruppen~~ → Flughafen mit Aircraft (2026-12-04, siehe oben). Vulkanus-Gelände: Aircraft sperrt Flugzeuge
   dort (Druck), unsere Flugzeug-Truppen haben keine Ortsbedingung.
4. ~~Truppen-Leiste: Knopf je Truppenart, Halten, Stopp~~ → gebaut 2026-12-04 (committet, GUI im Spiel prüfen):
   Auswahl über das Ausbildungs-Item (allies.type_key; Besatzung und Einheiten gleich), allies.groups liefert je Art
   {type, kind, units, garrison}, Leiste: Kopf mit Kasernen + „Alle (n)“, darunter je Art ein Knopf (Icon, Zahl
   draußen, „+n“ an Bord) in Reihen nach Gruppe (Soldaten/Drohnen, Fahrzeuge, Droiden; höchstens 6 je Reihe),
   8 Befehle in 2 Reihen. Halten = Position: kein Verfolgen, Feind in Reichweite (attack_parameters.range) →
   attack ohne Ablenkung, abgedrängt → zurück (hold_tick). Stopp = altes Halten (stehen, wehrt sich, verfolgt kurz,
   kehrt zurück); Angriff/Patrouille/Folgen enden jetzt in „stop“. Remote ally_groups(force, surface), ally_order mit
   sel. Headless: nur Panzer gewählt → nur sie fahren; Halten bleibt bei fernen Hive-Geschützen stehen, Stopp läuft hin
   und zerstört sie; Halten zerstört ein Geschütz in Reichweite ohne Bewegung.
5. ~~Silo/Kaserne wirken nicht quadratisch~~ → behoben 2026-12-04: Die Bodenplatten der CMA-Bilder sind breiter als
   tief (Kaserne füllte nur 4 x 2,9 Felder, Silo 3 x 2,4). tools/gfx/cma_square.py streckt jedes benutzte CMA-Bild
   senkrecht, bis die Bodenplatte (Zeilen ≥ 85 % der größten Breite) quadratisch ist, und legt sie genau auf die
   Grundfläche (Masten/Antenne ragen nach oben); schreibt *-sq-hr-*.png + prototypes/cma-sprites/square.lua, cma.machine
   nimmt sie automatisch (opts.square = false = Original). Kaserne 4x4, Silo 3x3 bleiben. Vorschau per Pillow geprüft,
   im Spiel ansehen. Erster Versuch (ganzen Inhalt quadratisch stauchen) verworfen: Silo-Platte wurde flacher.
6. ~~Satellit findet Mission „wieder direkt“~~ → User 2026-12-04: kein Problem, gestrichen. Vulkanus-Balance (Zerstörer früh) ebenfalls gestrichen.
7. ~~Im Spiel prüfen~~ → User 2026-12-04 „das ist ok“: Kasernen-Upgrades/Umrüsten, Hive-Waffen, Tresor-Text/Knopf,
   Platz-Icons, Raumanzug bei Thud „Step out“, angepinnte Mission, Außenposten-Zähler, Flughafen/Flugzeuge, Truppen-
   Leiste (Halten/Stopp), Kaserne/Silo quadratisch, Landen-Leiste/Landeplatz/Schild-Netz, Zielmarkierung, Flugzeug-Rezepte.
8. Veröffentlichung: Zip ohne test-ships/ und tools/, Beschreibung, Bild, Portal-Seite, Namensnennung CMA Graphics.

## Hive-Labore + Bodenbeute beim Löschen (User, 2026-12-04, nicht committet)
- scripts/hive-labs.lua: build_base setzt je Basis-Art Labore/Biolabore (config.HIVE_LABS: Chance leicht 15 %, mittel 60 %,
  schwer 85 %, Boss/Mutter immer, Mission 60 %, Kolonie 50 %; Außenposten-Schwierigkeit über storage.nh_lab_kind aus
  open_outpost). Basen mit eigenen Generator-Laboren (Mission Forschungslabor) füllen davon mindestens own_min statt neue.
  Inhalt (User: „alle möglichen, in jeglicher Qualität“): 2–4 zufällige Sorten aus lab_inputs (auch Mod-/Hive-Pakete),
  je Sorte Qualität über config.hive_weapon_quality (Boss/Mutter +3, schwer +1), Menge 20–60 × amount_mult.
  Labor stirbt → Pakete fallen heraus (lootbar, control.lua on_entity_died Filter type lab), Geist weg
  (on_post_entity_died). Basis zerstört → labs.release: übrige Hive-Labore sterben und schütten aus.
- lootfly.salvage: vor jedem Löschen einer Platz-Oberfläche (delete_site_surface in hive-sites: wipe_now, recycle,
  open_at, rebuild_old) werden alle Gegenstände am Boden eingesammelt → Schiff am Ort/Planeten (orbit_first, nie Ziele
  auf der sterbenden Oberfläche), sonst wartet es im Orbit; Meldung salvage-hub/-waiting. Tipp nh-tip-ground-bases ergänzt.
- Headless (Scratchpad lt, Port 34233, ohne Nomad): schwerer Außenposten 2 Labore, Biolabor in Werft-Mission, Pakete
  aller Art normal … legendär; Labor zerstört → Haufen am Boden, kein Geist; Mission abgebrochen → Pakete + 77 Eisen im Hub.

## Hive-Entwicklung (User, 2026-12-04: „Schildgeneratoren des Hives brauchen Upgrades über Zeit, Mini-Skilltree, Chat-Meldung“, nicht committet)
- scripts/hive-skills.lua, ein Baum für die ganze Hive (storage.nh_skills.levels). 4 Äste, 9 Knoten à 3 Stufen (27):
  Schilde (shield-cap +30 % Speicher, shield-radius +2 Felder ab cap 1, shield-regen +50 % Laden und +0,1 Überlast-
  Grenze ab cap 2), Waffen (fire: Hive-Abklingzeit im Schiffskampf −8 %, ground: +15 % Geschützschaden der Basen per
  force.set_turret_attack_modifier ab fire 1), Panzerung (armor: Hive-Hub-Schaden ÷ (1 + 0,2 je Stufe), garrison: +2
  Einheiten je Abwehrwelle, Wellen −5 % Abstand ab armor 1), Fertigung (shipyard: Bauzeit/Pause eigener Fertigung
  −10 %, drones: Wachstum −10 % ab shipyard 1). Höhere Stufe eines Folgeknotens braucht die nächste Stufe des Vorgängers.
- Start, sobald eine Force entdeckt und der Startkampf vorbei ist; erste Stufe nach 45–75 min, dann alle 55–85 min
  (config.HIVE_SKILLS, Häufigkeit + Zeitraffer gelten), Wahl zufällig, Äste mit wenig Stufen bevorzugt; jedes besiegte
  Hive-Schiff −8 min (skills.on_defeat in combat). Meldung hive-skill-learned (Icon, Name + römische Stufe, Wirkung) +
  Forschungs-Ton an alle entdeckten Forces. Hive-Fenster (Missionen) Abschnitt „Hive-Entwicklung“ (4 Spalten, Tooltip
  jetzt/nächste Stufe). Einstellung nh-hive-skills (aus = keine Wirkung, keine neuen Stufen). Tipp nh-tip-evolution.
  Test: /nh-hive-skill [knoten|next], Remote hive_skill(id), hive_skills().
- skills.ships setzt hive-sites (require zur Laufzeit nicht erlaubt). Headless (Nomad, Zeitraffer 60): Stufen kommen
  von selbst im Takt, 27 per Befehl → Schild 20 → 38 MJ, Radius 12 → 18, Abklingzeit ×0,76, Boden +45 %; aus → alles
  zurück; Kampf voll entwickelter Fregatte ohne Fehler. Balance (Hive wird über ~30 h deutlich zäher) per /balance prüfen.
- Achtung Werkzeug: Python-Heredocs über die Bash wandeln `\n` in echte Umbrüche → Ersetzungen mit \n per Skriptdatei.
- **Tipps & Tricks sichtbar** (User, 2026-12-04: „sehe nur Nomadzeug“, committet): `dependencies` heißt in Factorio
  „erst zeigen, wenn die Abhängigkeit als gelesen markiert ist“, dazu Auslöser → Kategorie blieb leer. Jetzt alle
  Einträge starting_status = "unlocked" ohne Auslöser/Abhängigkeit (wie Nomad), Namen nh-tips-* (statt nh-tip-*),
  damit alte Spielstände die gesperrt gespeicherten Einträge nicht behalten. Neue Tipps genauso anlegen.
- **„Einheiten kommen von Thud“** (User, 2026-12-04, geprüft per prototypes.get_history): Thud (fremde Mod, Autorin
  Klaudia) entfernt in data-final-fixes (data/conditions/strip.lua) die surface_conditions aller `car` (Flugzeuge,
  Auto, Panzer, Bob-Panzer) und einiger Gebäude → Factorio zeigt Thud als letzten Ändernden. Unsere nh-v-/nh-av-/
  nh-aa-Einheiten tragen korrekt „nomad-hive“ und werden von Thud nicht angefasst. Von unserer Seite nicht änderbar
  (jede eigene Änderung macht uns zum letzten Ändernden).

## Weitere Einstellungen (User, 2026-12-04, nicht committet)
- Startup: nh-shields-start (Schildgenerator/-Akku ab Start, günstig, ohne Hive-Daten; Forschung per Skript erforscht,
  control.lua shields_start), nh-hive-science (aus = data-final-fixes nimmt das Hive-Paket aus allen Forschungen).
- Runtime-global: nh-grace-hours (Schonfrist: config.opt liefert für ship-attacks/invasions/raids false, solange
  game.tick < Stunden; Meldung grace-over in inv.early_tick), nh-loot (Hive-Kerne/-Daten × Faktor in lootfly.normalize,
  Liste trägt `scaled`, deshalb über Beute-Listen nur ipairs), nh-troop-limit (config.troop_limit statt ALLIES.per_force),
  nh-trader-hive-weapons (Sonderware nh-hive-* außer Kern/Daten).
- Runtime-per-user nh-messages (all/important/alarms): alle force.print/game.print laufen über config.tell(target, msg,
  opts); Stufe aus dem Schlüssel (config.lua MSG_ALARM/MSG_INFO, Rest „wichtig“). Neue Meldungen: config.tell benutzen.
- Headless: Beute ×2, Schonfrist blockiert Forschungs-Angriff, Höchstzahl 77, Hive-Paket aus 0 Forschungen, Schilde ab Start.
- Landeplatz-Knopf am Hub wie Thuds „Choose site“ (thud-land.lua: Vorschau-Blaupause nh-landing-preview-blueprint mit
  Thuds Vorschau-Teilen, blueprint_anchor nachgebaut, on_pre_build → thud.set_landing_site). Headless geprüft, Maus im Spiel.

## Angriff mit Zielmarkierung (User, 2026-12-04: „Angreifen wie im Weltraum – Gebäude markieren“, nicht committet)
- Truppen-Leiste „Angriff“ legt das Werkzeug nh-troop-attack (selection-tool, mode enemy, prototypes/allies.lua) in die
  Hand. bar.on_selected (ally-bar.lua, aus on_player_selected_area/alt in control.lua): Klick = Ziel unter der Maus
  (sonst nächstes in 2 Feldern), Rahmen = alle feindlichen Ziele darin (Gebäude vor Einheiten, max. 30), roter Kreis je
  Ziel; ins Leere = Gebiet angreifen wie bisher. Umschalt (alt) = anhängen, Werkzeug bleibt; Rechtsklick/Q = fertig.
- allies.order(..., targets): Wegpunkte {x, y, target}, jede Einheit beginnt bei einem anderen Ziel (Verteilung) und
  arbeitet die übrigen ab; Befehl attack mit distraction by_damage (nur zurückschießen). Nach dem letzten Ziel „Stopp“.
  Remote ally_order(force, surface, kind, pos, queue, sel, targets).
- Headless (Scratchpad at, Port 34230): 50 Soldaten zerstören markierte A+B, C/D 50 Felder daneben bleiben; angehängt
  C → fällt, D bleibt. Werkzeug/Rahmen/Karte nur im Spiel prüfbar.
- Flugzeug-Rezepte im Flughafen (User, 2026-12-04: „komisch, dass man schon ein Flugzeug braucht“): Zutaten des
  Original-Rezepts des Flugzeugs (ally-vehicles.lua original_recipe, nur reine Item-Rezepte, kein Recycling) statt
  Flugzeug + 10 Stahl, dazu MG- und Zweitwaffen-Munition; Zeit max(60, Original + 30) s. Rückfall ohne Rezept: wie
  bisher. Headless: alle 6 nh-aa-* (z. B. Gunship 64 E-Motoren, 200 Stahl, 400 Eisen, 40 Chips, 5 MPs, 5 Raketenwerfer
  + 20 Magazine + 10 Raketen). Fahrzeuge der Kaserne (User: „Auto und Panzer auch") ebenso, Zeit max(40, Original + 20) s.

## Fraktions-Missionen mit ERM (User, 2026-12-04: „ERM als Missionsgegner, Missionen droppen die Beute der Fraktion“, nicht committet)
- `scripts/erm-missions.lua` (Sitzung claude-8d): optionale Missionsgegner aus Enemy Race Manager. Nur wenn
  `enemyracemanager` + Rasse aktiv (script.active_mods); ohne ERM gibt es die Arten nicht (headless geprüft).
- Arten `erm-zerg` (5 Phasen: Nester, Kolonien, Halten, Brutstätten, Lager), `erm-toss` (Pylonen, Kanonen + Lager,
  Nexus, Lager), `erm-redarmy` (Geschütze, Halten + Lager, Fabriken, Lager). Zufällig mit erm.CHANCE 0,35 statt einer
  Hive-Mission, per Befehl `/nh-mission erm-zerg` bzw. Remote open_mission("erm-zerg", stufe, planet).
- Platz ohne Hive: keine Wachstation, statt Basis ein Lager der Rasse unter ihrer Force (`site.foe`, `site.foe_race`),
  echte ERM-Gebäude `<force>--<name>--<stufe>`, Stufe 1–5 = 1 + Missions-Stufe/2; vor jedem create_entity
  `skip_roll_quality` (sonst würfelt ERM neu). Pseudo-Eintrag `config.SHIPS["erm-<rasse>"]` (class base, role "erm",
  mission, foe, loot) – damit greifen Titel, Lagebericht, Fenster und Endbeute ohne Sonderwege.
- Beute: Fraktions-Items `enemy_erm_zerg--larva_egg`, `enemy_erm_toss--crystal`, `enemy_erm_redarmy--organ` (Phasen +
  Ende, skaliert wie Hive-Kerne); keine Hive-Grundbeute (MISSION.loot), Bonus-Gebäude bleiben. Die ERM-Forschungen
  schaltet ERM selbst frei (Bau von Biokammer/EM-Anlage), nicht das Item.
- Hooks: hive-sites (found/open_at/build_station/build_base/check_destroyed/defend/status), missions (foe-Force,
  erm.expand für Namen ohne Stufe, Lager als camps, Beute-Faktor, keine Grundbeute), windows/slot-bar (Ziel-Text
  `<k>-<label>` für alle Ziele mit label, z. B. base-erm). Texte locale/*/erm.cfg.
- Headless (G:\nh-ermtest, C: war voll): Zerg 5/5 Phasen, 72 Larven-Eier + Bonus bei der Figur; Protoss fertig;
  ohne ERM normale Missionen. Offen: Wellen erreichten die Figur in 12 s noch nicht (Laufweg), im Spiel ansehen.
- Gemerkt für später (nur Factorio 2.0): jungle-raiders, robot-enemies als weitere Gegner, sobald es 2.1 gibt.
- **Steuerung mit ERM** (User, 2026-12-04: „Nomad bleibt versteckt, solange ERM installiert ist, unsere Einheiten an
  ERM anpassen“): `erm_unit_control` (Pflicht von ERM) steuert jede Einheit, auch unsere (alle Truppen sind type
  "unit"). Mit ihm ist die Truppen-Leiste versteckt (ally-bar: bar.tick, allies.uc_active). Nomad Hive merkt sich
  seine eigenen Befehle (allies: order/go → remember → u.sig, Nachladeflüge über air.remember); hat eine Truppe
  einen fremden Befehl, ist sie übernommen (u.uc): kein Bewachen, Heimholen, keine alten Leisten-Befehle mehr. Neue
  Truppen bewachen ihre Kaserne, bis der Spieler sie übernimmt. Headless: übernommene Truppe bleibt am Ziel (auch bei
  Beißern an der Kaserne), nicht übernommene geht heim; ohne ERM unverändert. Nicht in ERMs Armee angemeldet
  (army_units_register): ERM zählt nur selbst gebaute Einheiten, Anmelden würde seine Bevölkerung verfälschen.
  Ohne Leiste fehlen Einsteigen/Aussteigen und das Angriffs-Werkzeug (im Spiel prüfen, ob das stört).
- ally-bar: holds_tool/disarm waren lokale Funktionen nach bar.tick (dort nil) → vorab deklariert.
- ERM-Mods am 2026-12-04 per Hardlink aus Downloads in den echten Mod-Ordner installiert und aktiviert
  (Sicherung mod-list.backup-vor-erm-2026-12-04.json); volle Mod-Liste (39) lädt headless.
- **ERM-Beute und -Händler** (User, 2026-12-04: „Baue das so ein mit dem Loot“): erm.PLAYABLE/erm.extra_loot – beim
  Öffnen einer Fraktions-Mission (missions.bonus) 2 spielbare Einheiten-Arten der Rasse (je nach Stufe, Menge wächst),
  dazu das Fabrikgebäude (Zerg Brutstätte, Protoss Nexus) mit 15 % je Stufe, ab Stufe 4 sicher. RedArmy hat keine
  spielbaren Einheiten → Terraner-Ausrüstung (Marine, Firebat, Bunker, Panzer, Goliath, Kaserne; nur mit erm_terran).
  Steht im Fenster als Belohnung. Händler: config.TRADER.specials um ERM-Ware ergänzt (Brutstätte, Nexus, Zergling,
  Hydralisk, Ultralisk, Zealot, Dragoon, Archon, Terraner-Kaserne/Bunker/Marine/Panzer); Feld `pay` = Anteil in
  Fraktions-Items statt Hive-Beute (TRADER.pay_value 60 je Item). ERM-Items (^enemy_erm_, ^erm_) aus dem normalen
  Sortiment genommen (ihre Rezepte sind früh frei und fluteten es: 198 Angebote in 80 Besuchen → 38 Sonderware).
- **Händler: 8 Waren + Sonderangebot** (User, 2026-12-04): TRADER.slots = 4 große Gebäude + 2 Sonderware +
  1 Ausrüstung + 1 Massenware; fehlende Plätze (früh kaum Gebäude-Rezepte) werden mit Sonderware/Ausrüstung/Massenware
  aufgefüllt. Ein Angebot je Besuch ist Sonderangebot (TRADER.sale 30–50 % auf alle Kosten, o.sale/o.was): goldener
  Warenname, „Sonderangebot −X %“ vor dem Preis, alter Preis im Tooltip. Headless 30 Besuche: immer 8 Waren, genau
  1 Sale. ERM-Items mit `--controllable--` (auch player--controllable--*) ebenfalls aus dem normalen Sortiment.
- **Fraktions-Überfälle statt ERM auf der Hauptkarte** (User, 2026-12-04: „Fraktionen auf der Hauptkarte ist too
  much, vielleicht Invasionen von jeder Fraktion“): Nauvis bleibt bei Beißern (ERM-Einstellung nauvis-enemy = enemy),
  ERMs interplanetare Überfälle (bauten auch Basen) sind in settings-final-fixes.lua fest aus (hidden + forced_value).
  Stattdessen ist ein Teil der Nomad-Hive-Überfälle (invasions.early_tick) ein Trupp einer ERM-Rasse: erm.RAID
  (chance 0.4, units 4 + 2 je Fortschritt, Stufe 1 + Fortschritt/2), Meldung erm-raid-<rasse>, abgewehrt →
  Zufallsbeute + Fraktions-Item (5 + 3 je Fortschritt). Test-Auslöser: remote raid_now(force, race|"hive"|nil).
  ERM-Einheiten werden einzeln befehligt (erm.order): Gruppen der ERM-Forces blieben headless mit Angriffsbefehl
  stehen. Gilt auch für die Wellen der Fraktions-Missionen (erm.defend).
- **Fehler behoben:** ships.is_target_force (und allies ship_force_ok/adopt_one) zählte enemy_erm_* als Spieler-Force
  → Fraktions-Trupps griffen sich gegenseitig an, ERM-Rassen hätten Hive-Überfälle bekommen. Jetzt sind alle Forces
  „enemy…“ ausgenommen. Headless: alle drei Rassen laufen zur Basis und zerstören Gebäude, Beute kommt; ohne ERM
  weiter Hive-Kapseln.
- **Schiffskampf schneller** (User, 2026-12-04: „zu langsam, Hive-Schiffe nur 2,5× Leben, wir machen normalen
  Schaden“): HUB_TOUGHNESS (scout 1 … cruiser 4) aus → jeder Hive-Hub hält 2,5× (Leben ×5, Schaden ×2); vorher ein
  Kreuzer effektiv 10×. Nur die Hive-Entwicklung „Panzerung“ (+20 % je Stufe) wirkt noch. Tooltip im Kampffenster
  zeigt jetzt „hält X-mal so viel aus“. Headless im Kampf: Späher und Kreuzer verlieren je 1000 Schaden 2000 Leben.
- Bugtest 2026-12-04 mit der echten Mod-Liste (44 Mods): keine Skriptfehler; Fraktions-Überfälle kommen an (je 4
  Einheiten, von Geschützen und Kasernen-Truppen sofort besiegt), Missionen öffnen, Händler 8 Waren + 1 Sale.
- **OFFEN – ERM-Fraktionsbeute nützlich machen oder entfernen** (User, 2026-12-04: „das Zeug nützlich machen oder
  entfernen“). Befund: Larven-Ei/Kristall/Organ nutzen erst ab Biokammer bzw. EM-Anlage (Vermehren, Nährstoffe,
  Beißer-Ei, Militär/Uran +10 %, Promethium +20 %); Produktivität 1–5 nur über ERM-Bosse. Ei und Kristall verderben
  nach 30 min und lassen feindliche Einheiten schlüpfen (Organ → Verderbnis) – Missions-/Überfallbeute (z. B. 40–70
  Eier) schlüpft sonst in Basis/Hub. Ideen: Verderben entschärfen (data-final-fixes, harmlos oder länger), Umtausch
  beim Händler gegen Hive-Kerne/-Daten, frühe Missionen weniger Fraktionsbeute und mehr spielbare Einheiten.
- **Feste Hub-Knopfleiste** (User, 2026-12-04: „Deck / Emergency landing / Landeplatz / Landen sollen sich nicht mehr
  bewegen, wenn ich das Schaltungsnetz ausfahre“): Leisten am Hub-Fenster (relative GUI) wandern mit, weil das
  Fenster wächst und neu zentriert. Jetzt eine Leiste im Bildschirm (thud-land.lua DOCK „nh_hub_dock“): Griff zum
  Verschieben, Platz je Spieler in storage.nh_dock_loc, Standard unten mittig. Thuds „thud-landing-panel“ wird
  ausgeblendet; seine Knöpfe sind mit denselben Namen nachgebaut (Thud prüft Klicks nur am Namen), Zustand/Tooltip
  jede Sekunde von seinen versteckten Knöpfen kopiert. Schließt mit dem Hub-Fenster (on_gui_closed). Headless nur
  Ladetest (GUI braucht Spieler) – im Spiel prüfen.
- **Nomad-Steuerung hat Vorrang vor ERM** (User, 2026-12-04: „Nomad-Unit-Controller soll ERM überschreiben“): Die
  Truppen-Leiste ist auch mit erm_unit_control wieder sichtbar (Ausblenden aus ally-bar entfernt). Wer zuletzt
  befiehlt, gewinnt: ERM-Befehl → u.uc (Nomad lässt die Truppe in Ruhe, auch ein laufender Leisten-Befehl endet –
  diese Prüfung in run_orders fehlte bis dahin, ein früherer Edit war fehlgeschlagen); Leisten-Befehl (allies.order)
  → u.uc gelöscht, laufender Befehl als eigener gemerkt. Headless: ERM-Befehl → Nomad-Befehl → ERM-Befehl, die
  Truppe folgt jeweils dem letzten.
- **Flughafen bis 5 Plätze** (User, 2026-12-05): Forschung „Flughafen: Stellplätze“ 4 Stufen statt 2 (400/1000/1600/
  2400 Pakete, Stufe 4 mit Utility), cap_of airport max level 4 → 1 + 4 = 5 Flugzeuge.
- **Flugzeuge: Heilen beim Nachladen, danach zurück zum letzten Befehl** (User, 2026-12-05): Am Flughafen +10 % Leben
  je Sekunde (AIR_AMMO.heal), los erst bei voller Munition und vollem Leben. Befehl vor dem Nachladen in a.resume
  gemerkt (vorher allies.taken_over geprüft, über air.taken_over): Leisten-Befehl (u.order) macht run_orders weiter,
  ERM-Befehl (u.uc) wird wieder gesetzt, sonst Wache wie vorher. Test-Remote ally_air_drain (Munition auf 0).
  Headless (volle Mod-Liste, Flying Fortress): 30 % → 100 % in ~12 s, danach zurück zum alten Ziel (100,0).
