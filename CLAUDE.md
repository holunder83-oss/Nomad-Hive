# Nomad Hive – Factorio-Zusatz-Mod

Ausführliche Entstehungsgeschichte (Testergebnisse, alte Zwischenstände): `git log -p -- CLAUDE.md`.

## Projekt
- Factorio **2.1** mit Space Age. Interner Name `nomad-hive`, Prototyp-Präfix `nh-`, Force `nomad-hive`.
- Ordner `Desktop\Nomad Hive`, Junction `%APPDATA%\Factorio\mods\nomad-hive`. Version 1.0.0, nicht veröffentlicht.
- Abhängigkeiten: `Thud` (Pflicht, fester Bestandteil), `+ nomad` (User 2026-12-14: Erweiterung für Nomad, sehr empfohlen, aber nicht Pflicht; auch ohne spielbar), optional AAI-Fahrzeuge,
  Robot Army, Heavy Gun Turret, Scattergun Turret, Bob's Warfare (+ boblibrary), Repair Turret, Shield Generators
  (braucht migratus-orchestrus), Aircraft-space-age, Enemy Race Manager (ERM).
- API-Doku lokal: `Factorio\doc-html\runtime-api.json`.
- `test-ships/` = Space-Warfare-Blaupausen (studla_2, **ohne Lizenz**): nur lokal, nie veröffentlichen/zippen/pushen
  (`.gitignore`). Seit 2026-12-11 (User, vor 1.0) lädt die Mod sie nicht mehr (Block in config.lua entfernt);
  config.resolve nimmt Generator-Klassen, sonst Platzhalter.
- Grafiken: CMA Graphics 0.3.0 (CC0, graphics/cma/, Herkunft README.txt) → Namensnennung beim Veröffentlichen.
  Eigene Grafiken per Python/Pillow in tools/gfx/ (Schildblase, cma_square.py für quadratische CMA-Bilder,
  cma_rod.py: Schildgenerator als hoher Tesla-Turm, cma.machine{rod = true}).

## Arbeitsweise
- Wie bei Nomad: eine Stufe auf einmal, danach sagen, was im Spiel zu testen ist (mit fertigen Befehlen).
- Bugfixes sofort committen, Features erst nach Rückmeldung. Andere Claude-Sitzungen arbeiten parallel → nur eigene
  Hunks committen (ggf. `git hash-object` + `git update-index --cacheinfo`).
- Generator (seit 2026-12-05 mehr Vielfalt: Gruppen Schaltraum/Werkstatt/Schmelze/Nachschub/Werft, Bänder/Greifarme/
  Kisten nach Stufe, TIER_PARTS; Schilde decken jedes Feld des Rumpfs ab: cover_shields setzt Generator-Paare gierig
  vor den Geschützen, Radius 11 statt 12 als Rand; seit 2026-12-06 Balance, User: „Leiter beheben, indem wir die
  Schiffe besser bauen, nicht Kanonen wegnehmen“ → Angriffsschiffe bekommen ein DPS-Budget je Klasse CLASS_DPS
  75/145/275/520/980 × ROLE_DPS, verteilt nach TURRET_DPS (Werte wie combat.lua, gemessen mit balance.py), Fläche
  höchstens AREA_SLACK × bisher, Mauerbrecher außerhalb des Budgets; Basen/Stationen/Sonder-Rollen weiter nach Fläche) (`tools/shipgen/`, erzeugt scripts/ship-designs.lua, scripts/base-designs.lua, locale/*/ship-designs.cfg)
  gehört der Generator-Sitzung. `python tools/shipgen/shipgen.py`, Vorschau `preview.py` (Artifact „Hive-Werft“).
  Seit 2026-12-05 (User: „alle möglichen Sachen generieren“) zusätzlich: `specialgen.py` Sonder-Schiffe mit eigenen
  Klassen (civil, trader, bounty-frigate/-destroyer/-cruiser, colony-2..4, landing-2..4; Feld size_class = Hive-Größe
  für Zähigkeit/Kerne/Verbände) und Rollen-Decks (Frachtraum, Passagier-, Mess-, Bergungs-, Handels-, Kolonie-,
  Landedeck; ROLE_ONLY = nie Zufalls-Extra), Felder civil=<art>/trader/bounty/colony_ship/landing_ship; `findgen.py`
  Fund-Anlagen (role find-village/-crash/-camp/-smuggler/-brood); Fraktionen verdoppelt (36 Schiffe je Rasse, 7 Basen
  je Größe). Mod wählt über config.pick_design(feld, wert) bzw. "class:<klasse>", Ersatz bleibt als Rückfall.
  Seit 2026-12-07 (User: „alles bauen“): basegen.py baut je Mission (Art × Gelände) MISSION_VARIANTS 3 Basen (Schlüssel
  base-mission-<art>-<planet>[-2|-3], weitere mit Neben-Charakter, eigenem Decknamen und Wachstation mission-…-<n>,
  eigener Zufall) und Außenposten-Basen role "outpost", Feld outpost = leicht/mittel/schwer/boss (SPEC op-*, 3/3/3/2 je
  Gelände). Mod: open_outpost setzt nh_base_role "outpost" (generated filtert nach nh_outpost_diff, Rückfall
  OUTPOST.base_role), Missions-Außenlager (camps) nehmen auch leichte Außenposten.
  Missions-Beute je Art macht die Mod (User 2026-12-07: „Beute getrennt vom Generator“): config.MISSION_TYPE_LOOT,
  config.mission_loot(def) (Rückfall def.loot, z. B. Fraktions-Basen); basegen schreibt keine Missions-Beute mehr.
  Vorschau (preview.py) zeigt auch Fraktions-Missionen (Phasen aus erm-missions.lua, + Orbit-Ziel in Phase 1) und
  liest die Beute aus config.lua. Protoss-Basen haben immer einen Nexus (kleine hatten nur ein Tor → Phase leer).
  Überholung 2026-12-07 (User: „alles vollständig, Missionen spannend, Fraktionen stark genug, alles thematisiert“):
  Zwischenfälle (scripts/mission-events.lua, config.MISSION_EVENTS, Einstellung nh-mission-events, Locale
  mission-events.cfg): je Hive-/Fraktions-Mission 1 (ab Stufe 4: 2) aus reinforce (Phase zu langsam → Verband),
  escape (Fluchtschiff mit Beute, Uhr), fuse (Tresor-Selbstzerstörer), prisoners (zweiter Tresor style "prison" mit
  nh-ally-soldier, freiwillig), blitz (Mission in der Zeit → Zusatzbeute). Kill-Ziele mit countdown/launch
  (Startrampe). Fenster: Abschnitt „Zwischenfälle“. Remote mission_event(parent, kind). Neue Missions-Arten
  startrampe (Raketensilos, Countdown 12 min) und gefaengnis (Wachen, Zellen = Soldaten, Rückeroberung halten).
  Generator: KILL_TARGETS-Prüfung je Missions-Basis (sonst neu würfeln), Pflicht-Gebäude `must`, Planeten-Gebäude
  PLANET_BUILDINGS (Aquilo Heiztürme, Fulgora Blitzsammler/-ableiter, Gleba Landwirtschaftstürme, Vulkanus große
  Bohrer) in allen Basen, Funde 12/12/12/8/8. Fraktionen (Kampftest: Fregatten/Kreuzer verloren alle gegen die
  Referenzflotte, die Hive-Schiffe gewannen): GUN_PAIRS je Stufe, größere Kreuzer, neue Klassen battleship/dreadnought
  (4/3 je Rasse), Mod: ships.faction_opts (ERM-Stufe + config.FACTION_SHIP_LEVEL, auch für Verbands-Begleiter, die
  vorher keine Bedrohungs-Stufe bekamen), factions.pick bis Klasse 7. FACTION_SHIP_LEVEL frigate/destroyer +2, cruiser +1,
  battleship +3, dreadnought +2 (Kampftest danach: Fraktionen gewinnen 5/6 je Klasse gegen die Referenzflotte).
- **Siedlungen** (Dörfer/Städte, User 2026-12-07): Bauplan `docs/plan-siedlungen.md`. Stufe 1 gebaut: Häuser
  tools/gfx/houses.py → graphics/town/ + prototypes/town-sprites.lua, prototypes/town.lua (nh-town-<art>-<bewohner>),
  tools/shipgen/settlementgen.py (role "settlement", Feld settlement = dorf/stadt/grossstadt, defense-Plätze,
  Kacheln r/c, Stadtmauer mit Toren an Hauptstraßen). Die Mod baut sie noch nicht (Stufe 2, füllt dann die
  defense-Plätze je Bewohner; Tore der Fraktionen → nh-faction-gate-<rasse>). Stufe 2 gebaut: scripts/towns.lua
  (towns.build über def.town in hive-sites build_base, Größe nach Missions-Stufe 0–2/3–5/6–8, Straßen/Platz als
  Kacheln auch über Wasser, Markt unzerstörbar bis befreit), Missionen "stadt" (config.SHIPS["mission-stadt"],
  20 % der Hive-Missionen) und "erm-<rasse>-stadt" (25 % der Fraktions-Missionen; erm race_of kennt "-stadt"),
  am Ende towns.liberate (Häuser → nh-civil, Ruf +TOWN.rep). Remote open_mission("stadt"|"erm-zerg-stadt", stufe, planet).
  Stufe 3 (User 2026-12-07): Missions-Art "schutz" (config.SHIPS["mission-schutz"], town "civil", Hälfte der
  Stadt-Missionen, TOWN.defend.share): Ziel k="defend" (towns.defend_step: Uhr nur bei Anwesenheit, Welle alle
  TOWN.defend.every s aus Lagern/Rand, Häuser zählen, unter fail_share gefallen → keine Belohnung, Ruf fail_rep;
  sonst Belohnung × Anteil), Phase 3 Belagerungslager. Belebt: towns.populate (Zivil nh-town-citizen-1..6 = Figuren
  in bunter Kleidung, besetzt = Streifen der Besatzer, wander), liberate entfernt Besatzer-Einheiten. Großstädte
  26–32 Verteidigungsplätze (Stadt 13–16), schwerere Geschütze. Häuser neu gezeichnet (houses.py: Ziegel, Fachwerk,
  Läden, Gauben, Marktstand), Mauer-Ring mit 8er-Nachbarn (keine Diagonal-Lücken), Tönung je Bewohner leichter.
- Sonderhandel der Zivilschiffe (User 2026-12-07): config.CIVIL.deal, civil.deal_for/deal_buy (Kontakt-Fenster
  „Handeln“), Bausteine trader.api; Arten sale/mercs/chart/wreck je Schiffsart, sonst Gesuch (wanted). Remote
  civil_deals(force, fresh)/civil_deal_buy(index, oberfläche, force, i). Seit 2026-12-07 (User: „mehr als eine Option,
  keine Ablehnfunktion“): civil.deals_for = Liste (jedes Schiff ≥ 1 Angebot, mit has_deal Art-Angebot + deal.extra),
  je Angebot/Auftrag Annehmen + Ablehnen (d.declined, job.declined[force]); Bezahlung jede Qualität aus Hub, Figur,
  Beute-Lager, Fehlermeldung nennt die fehlende Ware (deal-missing). Funk-Fenster (Zivil, Kopfgeld, Wanderer) oben
  rechts: config.place_radio(player, frame, breite).
- Kopfgeldjäger überarbeitet (User 2026-12-07: „auch bei gutem Karma, nur viel seltener“): REPUTATION.bounty_by_level
  (hated 30–50, bad 60–90, neutral 120–180, good 240–360 min, frühestens bounty_after 60 min), Auftraggeber
  entry.bounty_by civil (schlechter Ruf) / hive; Funk-Fenster nh_bounty mit Freikaufen (Hive-Kerne bounty_buyout,
  aus Hub/Beute-Lager, ends_at → zieht ab). Remote spawn_bounty(force, by)/bounty_buy(index, oberfläche).
- Schmuggler = Schwarzmarkt der Piraten (finds.lua stock_black, FINDS.pirates): neutraler Markt mit Händler-Ware
  (trader.api, Stufe + quality_up), Hive-Waffe, Söldner; Preis × markup × Ruf-Faktor (schlecht billiger), bei
  schlechtem Ruf doppelt so häufig, Lager von Piraten-Geschützen (Force nh-bounty, jetzt auch ohne frühere Jäger).
  Remote find_reveal(platz, force, art) erzwingt die Art.
- Missions-Länge (User 2026-12-07): config.MISSION_LENGTH, missions.start → roll_length: kurz (bis 2 Nebenphasen
  weg, Beute ×0,6), lang (1–2 Zusatzphasen extra-flagship/-hold/-camps vor dem Finale, Beute ×2). Eigene Liste in
  m.custom (Phasen mit key), überall missions.phases(m)/missions.phase_key(m, idx) statt TYPES[m.type][i].
  Nicht für Kolonien, Außenposten, Städte. Fenster: Schild [kurz]/[lang].
- Aufträge = Verträge (User 2026-12-07): CIVIL.job, Sonderziel je Auftraggeber (goals: Frachter cargo, Linienschiff crew,
  Forschungsschiff data (+ Spur), Bergungsschiff wreck = Orbit-Schiff mit wreck_sure) als Phase job-<ziel> vor dem
  Finale (missions add_goal/make_custom), Frist ab Annahme (job.deadline, site.job.due über intel pin.job →
  sites.open_job_at(…, job) → sites.job_pending). Pünktlich Ruf +5, zu spät Bezahlung × 0,5, Ruf −5
  (missions.on_job_done in civil.lua). Fenster: Frist + Sonderziel auf der Einsatz-Karte und im Funk-Fenster.
- Verworfen (User 2026-12-09): „Signal anpeilen“ mit Hive-Daten, Decoder für Hive-Daten – nicht mehr vorschlagen.
- Wanderer (scripts/wanderer.lua, specialgen class "wanderer"): seit 2026-12-08 echte Entwürfe (3 Stück, ~7–10k Felder,
  ~2000 Gebäude, 60–90 Geschütze, 12 Fusionsreaktoren, Bau 0,6 s). Generator-Fixes dafür: cover_shields erlaubt ab
  7000 Feldern Felder/180 Generator-Paare (vorher 20 → jeder Versuch scheiterte, Lauf hing Stunden), Wanderer-Bewaffnung
  „artillerie“ statt nicht vorhandener Familie „railgun“. Kraftwerks-Abwandlungen (power_layouts, User 2026-12-08:
  „klein bleiben, aber nicht immer dasselbe Layout“): kern 6, dampf/fusion je 4, gleiche Grundfläche, je Schiff eine.
  Generator-Lauf dauert ~25 min, Ausgabe mitschreiben (python -u … > log).
  Seit 2026-12-08 (User: „immer das gleiche Schiff“, gewählt per Artifact „Wanderer-Auswahl“ Nr. 10): genau ein
  Entwurf wanderer-wanderer-rochen-01 (specialgen WANDERER_FIXED Rochen/gemischt/Seed fest, dann overdrive: innerer
  Geschützring, mehr Schilde/Akkus/Hangars/Decks, 1871 → 2027 Gebäude). Mod: alle Gebäude legendär (WANDERER.quality,
  ships.build opts.quality), Hub-Zähigkeit 3 (entry.toughness), kein Lösegeld/keine Flucht. Beute riesig, aber
  geheim (User: „das weiß niemand“, kein Text nennt sie): 600 Kerne, 250 Daten, 8 legendäre Hive-Waffen, 60
  Bergungsgut, 12 legendäre Beute-Pool-Würfe. Abgeschossen → wieder nach after_kill 20–30 h (storage killed-Flag).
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
- Einheiten: `vision_distance` höchstens 100, sonst Ladefehler (Meldung 2026-12-13, Fahrzeuge fremder Mods mit 160 Reichweite,
  wohl „More Artillery“) → hive-vehicles.lua deckelt.
- Icons fremder Prototypen (Stahlkiste, Figur, Flüssigkeiten) nie als `x.icon` lesen: andere Mods ersetzen es durch `icons` →
  Ladefehler „Key "icon" not found“ (Meldung 2027-01-01) → `require("prototypes.first-icon")(x)`. Planeten ausgenommen (Space Age selbst kann es nicht).
- Mod-Einstellungen anderer Mods sind nicht schreibbar (→ Remote set_option/set_time_scale).
- ERM Terran: Todes-Auslöser der Asteroiden ("emtrn-asae", Schaden an Einheiten im Umkreis) entfernt unsere
  data-final-fixes (User 2026-12-10): ERM prüft unit.valid nicht → Absturz im Flottenkampf mit Enterern an Deck.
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
- run.ps1-Marker ist case-insensitiv → eigenes Endwort (TESTENDE). Leistung: remote profile(true) → Log „[nh-prof]“
  (scripts/prof.lua: prof.timed(label, fn, ...) summiert je Teil, alle 10 s Summe + Aufrufe; Teile c:/v:/b:/s:/vh:),
  ganze Ticks per `factorio --benchmark`. Hive-Orte laufen auf 5 Sekunden verteilt (sites.tick(slot)), Gefechtsleiste
  schreibt nur Geändertes (ps.cells), fight_info zählt Gebäude/Geschütze alle 3 s (INFO_EVERY).
- Viele Remote-Befehle (`nomad-hive`) für Tests: spawn_ship (auch "class:<klasse>"), engage, open_mission(kind, tier,
  planet), open_outpost, invade, raid_now, ally_order, fill_barracks, sat_launch, sat_bomb, trader_call, hive_skill,
  set_option, progress_tier, fire, battle_bar … Befehle /nh-ship, /nh-mission, /nh-threat, /nh-skip, /nh-hive-skill.
- Balance-Arena (scripts/arena.lua, User 2026-12-06): /nh-arena alle|ring [n] [stufe 1–3] | <a> <b> [n] [stufe] | stop,
  eigene Oberfläche nh-arena (gepflastert, Fernsicht), Seiten hive/allies/biters/zerg/toss/redarmy, Anzeigetafel
  nh_arena, Ergebnis Chat + Log „[nh-arena]“. Remote arena/arena_all/arena_ffa/arena_stop/arena_status. Sicht: Zuschauer-Force
  nh-arena-eye (unzerstörbare Radare, befreundet, teilt Karte, Waffenruhe) – Fernsicht zeigt sonst nur Eigenes (schwarz).
- Vorführung (scripts/showcase.lua, User 2026-12-09: „nur am Bildschirm sitzen und Szenarien beobachten“): /nh-show [n|liste|weiter|stop], 13 Szenen (Duell+Wrack, Notprotokoll Letztes Gefecht, Verband, Station, Fraktions-Festung, Wanderer gegen Verband, Zivil-Überfall, Landekapseln je Rasse auf Bühne nh-show, Arena, Ringkampf, Hive-/Fraktions-Mission, Stadt), Kamera per Fernsicht, Leiste oben (nh_show). Schaltet Zufalls-Ereignisse ab (QUIET) und stellt sie zurück; räumt neue Plattformen (Oberflächen-Schnappschuss), Missionen (sites.abort ohne Force = kein Racheschiff), Truppen, Radare (Force nh-show-eye) ab. Hubs anfangs gesperrt (lock_hub), sonst zu schnell vorbei. Nur Test-Spielstände. Remote show(n)/show_next/show_stop/show_status(detail).
- Assimilierte Hive-Truppen (scripts/hive-troops.lua, User 2026-12-06: „20 % Hive, 80 % andere Truppen, absolut
  random“): troops.pick(tier, kind) für alle Hive-Bodentruppen (Basis-Wellen, Kasernen per on_entity_spawned,
  Invasionen, Überfälle, Gegenschläge, Funde, Schwarm, Arena), fremd = Beißer oder aktive ERM-Rasse gleich oft,
  Stufe aus Fortschritt + menace.bands (80 % höchste), ERM-Stufe 1/3/5 + menace.erm_levels. Nicht beim Entern.
  Einstellung nh-hive-assimilate, config.HIVE_TROOPS. Gemessen: ERM-Einheiten unter Hive-Flagge gleich stark (Spiegel).
- Beute-Pool (scripts/loot-pool.lua, User 2026-12-06: „kein Schrott, mehr Gebäude“): Rohwert über Rezepte (auch
  Händler), Gebäude ab 20 (Rohstoffe/Munition seit User 2026-12-06 wieder erlaubt: min_item 0), keine
  Böden/Verderbliches/ERM-Wirtschaft, Liste junk (billige Gebäude, Pistole/Schrotflinte/leichte Rüstung); gefüllte Fässer
  (User: „lustig, große Anzahl“) mit barrel_share 15 % je Wurf, 20–100 Stück, jede Sorte unabhängig von der Forschung; je Wurf 50 % Gebäude
  (2–6 Stück). Genutzt von Überfällen/Funden/Zivil-Ladung (early_loot), Bergungsgut, Zerg-Gebäuden, Wrack-Bauteilen
  (Schrott-Zutaten fallen weg). Feste Platten/Stahl-Beute in Missionen und Schiffen → Bergungsgut. Spielbeginn:
  LOOT_POOL.starter. Remote test_loot("raid"|"salvage"|"zerg").
- Hub-Leiste (User 2026-12-06): kein ausklappbares Kampf-Fenster mehr; schmale Knopfleiste, Kern-Knopf klappt das
  Menü „Schiffe am Ort“ daneben auf (Ansehen/Angreifen/Handeln, Hive-Fertigungen). Lage im Kampf nur in der
  Gefechtsleiste, dort blauer Balken fürs eigene Schiff (Hub-Leben, Schilde, Speicher; own_row/own_update).
- Hive-Fenster (User 2026-12-06 „Missionen und Aufträge sind dasselbe“; 2026-12-10 „verklumpt“ → aufgeteilt): Reiter
  Einsätze (Angebote) | Außenposten | Laufende Einsätze (Spurenbuch nur offene Spuren + Erklärung + „Satellit schicken“
  = sats.send aus einem Silo der Force, darunter Missionskarten) | Plätze (ohne Test-Knöpfe) | Hive | Verlauf. Früher:
  Einsätze: Angebote (erster Auftrag, Aufträge der Zivilschiffe, Außenposten anfordern) + laufende Einsätze mit
  Herkunfts-Schild (sites.status origin: job/outpost/signal; site.origin = "job" in open_job_at). Außenposten beliebig
  viele (nur freie Plätze), MISSION.max_open gilt nur für Hive-Signale. Plätze: erledigte Plätze + Test-Knöpfe.
  Zivilschiffe bringen Aufträge erst nach dem ersten Auftrag (civil.first_done; missions finish setzt nh_first_job
  state "done", abgebrochen → wieder angeboten). Remote first_job/first_job_done.
  Hinfliegen (Karte und angepinnte Leiste, slotbar.course/send): vorübergehender Halt, ausgegraut am Ort; bei Ankunft
  platform.paused = true (storage.nh_course_hold, User: bleibt dort, auch wenn der Flugplan woanders hin will).
  Remote test_course(index, ort).
- Beute-Lager: Linksklick = Stapel in die Hand (cursor), Strg = in den Hub, Umschalt = alles; mit etwas in der Hand
  klicken bzw. Knopf = zurück ins Lager (nicht Blaupausen/Rüstung mit Inhalt). Überall einsetzbar (User): Linksklick (nh-troops-click) auf
  ein eigenes Gebäude außer Reichweite legt den Stapel per insert hinein. Fernsicht/Karte: echte Stapel verschwinden
  dort (keine Figur) → nur cursor_ghost als Symbol, Klick füllt direkt aus dem Lager, versehentliche Geister
  (on_built_entity, Filter entity-ghost) weg. Remote test_loot_add/test_loot_hand.
  Größe je Spieler (User 2026-12-08: „selbst wählbar, am besten Rand ziehen“ – Factorio kann Fenster nicht am Rand
  ziehen): Knöpfe in der Titelleiste Spalten/Zeilen ±1 (Umschalt ±5), ui.cols/ui.rows/ui.location; Hinweis bricht um.
- Sammel-Reparatur nh-mass-repair-1..3 (scripts/mass-repair.lua): 3/6/12 Gebäude zugleich, 60 HP/s, Reparaturpacks
  aus Hub/Figur an Bord, Liste über on_entity_damaged. Wiederaufbau-Nachschub (scripts/rebuild-supply.lua): fehlt
  ein Teil für Geister im Hub → aus Figuren an Bord, dann Logistiknetz der Plattform in den Hub.
- Schildgenerator-Qualität je Stufe: +30 % Speicher, +1 Radius, +10 % Überlast-Grenze, −1 s Ausfall (bis 3 s).
  Schild-Neustart-Forschung: Menge 300 × Stufe^1,6, ab Stufe 6 mit Hive-Paketen.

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
- Je Planet drei Plätze `nh-hive-<planet>-<1..3>` („Nauvis-Sektor Alpha/Beta/Gamma“, User 2026-12-10; Originalfarbe + Nummer), **nur für Missionen**
  (auch „Kolonie zerstören“, Kolonien bauen Schiffe/Invasionen). Invasionen treffen nur echte Planeten.
  Seit 2026-12-08 (User) auch an den ERM-Heimatwelten Char/Erde/Aiur (nur mit aktiver Rasse; config.SLOTS wird nach
  vorhandenen Orten gefiltert): Spalte über dem Planeten (column_above), Gegner-Autoplace entfernt, Missionen und
  Außenposten dort immer gegen die Rasse (config.HOME_RACE, sites.home_race; Bosse Hive), Gelände für Hive-Basen
  config.LOOK (Char → Vulkanus, Erde/Aiur → Nauvis), planet_add +1.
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
- **Bosskämpfe der Mütter** (überarbeitet 2026-12-11, User: „Hives noch viel zu schwach“, „groß, Gleba nicht riesig,
  Aquilo schon“): je Mutter EIN fester Entwurf (basegen MOTHER_FIXED, eigener Zufall; `python tools/shipgen/mothergen.py
  vorschlag [n]` bzw. `eintragen gleba=<i> prime=<i>` ohne vollen Generator-Lauf). Gleba „Biowerk“ (Stern, Deko
  Biokammern/Landwirtschaftstürme/Labore, MOTHER_DECO), Haupt-Hive „Bollwerk“ (Kuppel). Fusion statt Kernkraft (Atom-
  Kettenreaktion sprengte die Basis). Zwei Ringe: innere Basis mit Wall, Todeszone (gap 14/16, Fundament im Wasser),
  Außenring (OUTER_RING: Band 10, innen 1, außen 2 Lagen Mauer über 8er-Nachbarn, Geschütze 24/65 Paare, Anteil
  Strom-Geschütze mit Umspannwerk-Kette + Speichen über die Todeszone), Schildring am inneren Wall (Shield-Generators-
  Mod), Fernkampf-Reihe am inneren Wall (MOTHER_INNER_LONG). Mod: config.MOTHER_DEFENCE (Wellen 30 s × 3, Kasernen
  6/12, Fahrzeug-Wachen 8/16, max_units 100/250, Qualität Gleba normal/ungewöhnlich, Haupt-Hive legendär, Ausfall
  ab 12 Feinden: Wellen ×2, doppelt so oft, Meldung hive-sortie). Kegel-Geschütze (Railgun 72°, Scattergun-Mod,
  Bobs Plasma) in Hive-Basen am Boden als Rundum-Fassung `nh-360-<name>` (prototypes/hive-360.lua, Bergung = Original,
  Missions-Kill-Ziele zählen sie mit). Kampftest Gleba gegen 100 Bob-Panzer 2 + 100 Soldaten + Flugzeuge auf einem
  Haufen (Einheiten greifen je 5 s das nächste Geschütz an): Gleba gewinnt knapp mit 14 von 128 Geschützen. Haupt-Hive
  noch nicht gegen eine Armee getestet. Remote sat_place(force, ort) = unzerstörbarer Satellit (Tests/Vorführung).
- Schilde am Boden (User 2026-12-11: „funktionieren am Boden noch nicht“): shields.lua wirkte nur auf Plattformen.
  Jetzt: Basis-Bereich angemeldet (hive-sites lay_base → shields.watch_area, alte Basen per Migration), gebaute
  Generatoren einzeln (on_built → note_built), storage.nh_gshield; ground_tick (combat.tick) lädt aus eigenem Strom
  (Hive HIVE_SHIELD_REGEN, Spieler SHIELD_GROUND_REGEN) und zeichnet Blasen; combat.on_damaged → on_ground_damaged
  fängt jeden Feind-Schaden (auch mit Verursacher) unter einer Blase. Strom am Boden: Kerne gaben höchstens 100 MW ab
  (power-core output_flow_limit) → Haupt-Hive-Netz dauerhaft leer, Schilde und Plasma-Geschütze liefen nie; jetzt
  100 GW Grenze und Bodenleistung × HIVE_GROUND_POWER 10. Bisherige Boss-Kampftests liefen mit diesem Fehler.
- Feinschliff 2026-12-11 (User): Railguns in Hive-Basen 120° statt rundum (hive-360 WIDE, nach außen gedreht);
  Truppen-Maximum +50 % für alle Seiten (nh-troop-limit 450/max 1500, DEFENCE 120, Mütter 150/375, Vorposten 60,
  ERM-Wellen 90); Haupt-Hive-Qualität selten/episch (Test: 200 Panzer 3 + 200 Fahrzeuge + 50 Flugzeuge verlieren in
  140 s, 208/331 Geschütze bleiben – User: „so lassen, bedenke Artillerie“). Amphibien-Fahrzeuge nh-ally-wade-1/2
  (prototypes/ally-wading.lua: Kopien nh-av-<auto>-wade1/2 ohne player-Ebene, eigene Ebenen nh_wade_2/nh_wade_void auf
  den Böden; allies wade_name beim Erzeugen, sync_wade tauscht draußen beim Erforschen). Satelliten werden nicht mehr
  abgeschossen. Remote ally_adopt(force, oberfläche) meldet Skript-Einheiten als Truppen an (Tests/Vorführung).
- **Bedrohung** (scripts/menace.lua, User 2026-12-06: „je mehr Hive-Wissenschaft erforscht, desto schwerer“, Hive und
  Fraktionen gemeinsam): Punkte je Force aus Trigger-Forschungen (je 1/3, 18 Stück = 6 Stufen, auch Nauvis-Trigger
  Erweiterte Ölverarbeitung/Raketensilo) und verbrauchten Hive-Paketen über wachsende Schwellen MENACE.pack_steps
  10k/24k/40k/58k/82k/115k = 6 Stufen (User 2026-12-11: „passend zu den Packs“, dann „Anfang ruhiger“; alle
  Forschungen ≈ 121 000 Pakete), Stufe 0–12 (config.MENACE). Wirkt: Hive-Angriffe
  +1 Klasse je 3 (threat prod_bonus), Skilltree schneller, sites.bonus, ERM-Stufe (erm.level, faction-ships
  brood_unit, hive-ships bopts.level), Brut/Welle (combat brood), ERM-Feuerkraft (quality_of), Festungen früher
  (missions.fortress_size). Anzeige Hive-Fenster Reiter Hive, Remote menace(points). Kapseln je Rasse (drop-pods
  rec.style, combat enemy_pods race=def.faction): Zerg-Brutkokon (tools/gfx/cocoon.py, graphics/pods/, platzt auf,
  Kriechfleck, Flak trifft leichter), Protoss Warp-Kreis (nicht abschießbar, Gruppen −1), Rote Armee rot getönt. Fraktions-Überfälle (invasions
  early_tick) fallen ebenso aus dem Orbit: inv.erm_pods, Handler "erm-raid" (raid.landed je Kapsel, Einheiten in
  raid.units, erm.order), erm.raid_names; ohne Landestelle Rückfall raid_spawn.
- Hive-Entwicklung: Skilltree (4 Äste, 30 Stufen) wächst über Zeit, Chat-Meldung, abschaltbar.
  Verdeckt (User 2026-12-05): je Force storage.nh_skill_known; Knoten erst sichtbar nach Entschlüsseln im Hive-Fenster
  (config.HIVE_SKILLS.decode = 5 Hive-Daten aus Inventar/Hub), sonst nur „hat sich weiterentwickelt“ (hive-skill-learned-hidden).
- Hive-Fenster (windows.lua) mit Reitern (User 2026-12-05 „aufräumen“): Missionen | Aufträge & Außenposten (+ Test-Knöpfe)
  | Hive (Mütter, Kolonien, Kolonieschiffe, Fertigung, Entwicklung) | Verlauf; Reiter gemerkt in state(player).hive_tab.
- Hive-Labore in Basen mit Paketen aller Art/Qualität; beim Löschen einer Platz-Oberfläche wird Bodenbeute geborgen.
- Beißer und Hive bekämpfen sich. Vulkanus-Würmer auf Plätzen erst ab Fortschritt 7.

### Angriffe
- Forschungs-Angriffe (Gießerei, Mech-Rüstung, Kernkraft, Biolabor, Fusion …) mit Vorlauf und Chat „Ein neues
  Hive-Schiff beginnt mit der Fertigung“; eigene Fertigung der Hives (immer nur ein Schiff je Hive/Force, 20–40 min).
- Startkampf: kleiner Späher, den das Startschiff schafft. Bewusst: Kernkraft Stufe 2, spätere Weltraum-Auslöser Stufe 1.
- Invasionen: Landekapseln, Absturz, weiche Landung → Vorposten mit Wellen. Ziele militärisch zuerst, sonst Gebäude.
- Überfälle mit Zufallsbeute (themenbasiert, Qualität bis legendär, nur selbst Erforschtes) alle 45–75 min, auch
  ERM-Fraktionstrupps (ERM selbst bleibt von der Hauptkarte fern: Nauvis = Beißer, ERM-Überfälle aus).
  Seit 2026-12-14 (User: „20 ist ja nichts“): erst ab EARLY_RAID.min_buildings 300 Gebäuden auf dem Planeten (Maschinen,
  Öfen, Bohrer, Geschütze …, keine Bänder; Auslöser-Forschung kündigt vorher nichts an), gilt auch vor der Entdeckung.
  Seit 2027-01-01 (User, Meldung KirroYellow): Qualität der Zufallsbeute (inv.early_loot) wächst mit dem Fortschritt (Stufe
  0–1 höchstens selten, 2–4 episch, ab 5 legendär, EARLY_RAID.quality); verpackte Ware fremder Mods (Paletten, Kisten,
  Stapel) nie im Beute-Pool (pool.is_packed: „n Y → X“ und „X → n Y“).
  Einstellungen „Beute: …“ (User 2027-01-01: „einstellbar, was für Loot und wie oft, Seltenheit“): nh-loot-goods (Menge),
  -buildings/-barrels (Anteile %), -materials/-combat/-modules/-science/-packed (Sorten), -exclude (Namen, * erlaubt),
  -quality progress/full/none/custom + nh-loot-q-<qualität>. Lesen: lootpool.allowed/scale/…_share, config.loot_quality.
  pool.good bleibt frei von Einstellungen (wird zwischengespeichert → sonst Desync). Hive-Waffen nicht betroffen.
  Vanilla-Start: erster frühestens nach 45 min, bei Fortschritt 0 keine mittleren Beißer (invasions vanilla_start).

- Abstürzende Hive-Flugzeuge (User 2026-12-14, scripts/plane-crash.lua, config.PLANES, Einstellung nh-plane-crashes,
  Bilder tools/gfx/planes.py): erster nach 12–22 min, dann alle 40–80 min, höchstens 6 ungeplünderte Wracks, 35 %
  bewaffnet (erster und Schonfrist nie). Bordgeschütze nach Fortschritt (guns/gun_count, Raketenturm ab 4), Absturz dann
  so weit weg (gap), dass sie die Basis nicht erreichen. Vanilla-Start: Späher-Wrack mit Logbuch. Remote
  plane_crash(force, kind, armed)/plane_start_wreck/plane_status.
  Fallen: add_chart_tag text nimmt keine LocalisedStrings (pcall verschluckt es); invert im Entity-Filter dreht auch force um.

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
  Gatling/Schrot meist Breitseite, sonst Fokus durch Geschütz/Hub, alle 25–45 s neu; seit 2026-12-08 (User: „sollen sich
  dem Kampf anpassen“) gegen Verbände/Stationen Rahmen des einzelnen Schiffs (combat member_box) statt des ganzen
  Verbands, sofort neu gezogen, wenn das Fokus-Ziel oder das Schiff fällt, außer angekündigt (warned_until);
  Vergleich gleicher Spielstand Wanderer gegen Verband: Schaden am Verband 12 198 → 43 765); Hive-Linien rot „!“ für den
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
- 2026-12-06 (User): Linien-Schüsse brauchen eine Kollisionsbox (Vanilla-Rakete/-Laser haben keine → flogen durch);
  ammo-shots.lua gibt sie allen Kampf-Geschossen. Zerstörte Spieler-Gebäude im Kampf bekommen einen Geist
  (combat.on_died_rebuild, Spieler-Forces haben create_ghost_on_entity_death aus). Gefechtsleiste: Entern-Knopf je Gegner
  (allies.board, storage.nh_boarders, nach dem Kampf / vor ships.remove zurück in die Kaserne), Einklappen (ps.folded,
  neuer Gegner klappt auf), Lage-Text bricht um. Kampflinien-Fenster: Scrollen, Auto-Linien je Art
  (g.auto_lanes, User 2026-12-07: nur die Linie zu Kampfbeginn; Auto-Feuer = Rechtsklick in der Gefechtsleiste). > 5 Geschützarten in
  einer Ziehung = Bündel (l.bundle, ein dicker Balken). Hive-Daten ins Beute-Lager (Händler/Entschlüsseln zahlen daraus).
- 2026-12-06 (User, zweite Runde): ALLE Beute ins Beute-Lager (LOOT_TAB.direct leer, auch Hive-Kerne; Hive-Labor-Pakete und
  Boden-Bergung per loottab.drop direkt, sonst Kiste). Enterkapseln (scripts/pod-window.lua, storage.nh_pods, Hub-Knopf
  wie Kampflinien): Anzahl je Einheitenart je Kapsel, Rest = Verteidigung; Gefechtsleiste Kapsel wählen → nh-board-tool,
  Klick = Landestelle (allies.board opts counts/at/all). Fahrzeuge (nh-av-) und Flugzeuge (nh-aa-, nur beim Entern) fliegen
  mit; je Kampf ALLIES.pod.count Kapseln (+nh-ally-pod-count-1..4), je Kapsel load Ladeplätze (+5 je nh-ally-pod-load-1..5),
  Platzbedarf Fahrzeug 4, Flugzeug 5, sonst 1; storage.nh_pods_used["own:enemy"]. Entern-Knopf = alle übrigen Kapseln. In Kapseln eingeteilte Truppen steigen beim Ausfall nicht aus (allies sortie_free), nur der Rest; Kapseln nehmen nach der Kaserne auch Ausgestiegene von Deck mit.
  Echte Kapsel (scripts/drop-pods.lua, Bilder prototypes/drop-pod.lua aus den Frachtkapsel-Grafiken, nur rendering):
  hebt an der Kaserne ab, fliegt ans Ziel, setzt auf, öffnet, Truppen steigen einzeln aus (Handler pods.handlers.board in
  allies; Kampf vorbei vor dem Aussteigen → zurück in die Kaserne). Gedacht auch für Abwürfe aus dem Orbit (rec.high).
  Kapseln starten nacheinander (delay, eigene Flugbahn). Kapsel-Abwurfstation nh-pod-station (prototypes/pod-station.lua,
  2×2, dunkles Frachtraum-Bild; scripts/pod-stations.lua): muss an Hub/Frachtraum/Station grenzen (Bauprüfung, sonst
  zurück ins Inventar/Hub), je Schiff 1 + nh-ally-pod-count-1..5 (bis 6); jede Station = eine Kapsel, dann 60 s
  Nachladen (storage.nh_pod_ready). Forschung nh-pod-station schaltet sie frei. Gefechtsleiste Haken „Auto-Linien aus“
  (ps.hide_auto, lanes apply_vis): blendet eigene Auto- und Hive-Linien je Spieler aus, Warnung schwerer Schüsse bleibt.
- Bodenabwurf (User 2026-12-06, scripts/ground-drop.lua): Hub-Knopf nur über einem Planeten (Station + Besatzung) →
  Planetenansicht + Leiste (Kapsel-Vorlagen oder „Alle“), nh-board-tool auf dem Planeten = Landestelle, nur kartiert
  (sonst überall, auch in Hive-Basen). allies.board(own, nil, {ground, at, counts|all}): Kapsel aus dem Orbit (high),
  Truppen-Höchstzahl gilt, Einheiten → s.units (barracks = Kaserne an Bord, Platz bleibt belegt, u.pod), guard bewacht
  die Landestelle. Gelandete Kapsel = Entität nh-ground-pod (1500 HP, storage.nh_ground_pods). Entscheidungen: Schiff
  fliegt weg → Truppen bleiben unten; Zurückholen kostenlos per Kapsel, solange sie steht, sonst keine Rettung.
  Stufe B (allies run_orders/ground_pods_tick): „Einsteigen“ → zur eigenen Kapsel (u.pod, sonst nächste der Force),
  hinein (pod.inside, Kasernenplatz über sortie_out reserviert); 2 s niemand mehr unterwegs + ein Schiff der Force mit
  Kaserne über dem Planeten → Kapsel hebt ab (drop-pods "return", landet an der Station, Insassen in die Besatzung);
  sonst warten (Meldung). Kapsel zerstört → Insassen verloren, ohne Kapsel kein Einsteigen (Meldung). Stufe C: Hive-
  Invasions- und Überfall-Kapseln = dieselbe Kapsel (invasions drop_pods → drop-pods "hive-pod", land_pod beim Öffnen;
  altes Projektil nh-drop-pod nur noch für alte Spielstände). Remote ground_open/ground_drop/ground_pods/ground_recall. Schildblasen Deckkraft SHIELD_BUBBLE_ALPHA 0,3. Schuss-Sounds je
  Geschütz (prototypes/combat-sounds.lua: nh-shot-<geschütz> aus attack_parameters.sound, sonst nh-shot-kind-<art>),
  Schildtreffer mit Sound. Schildbrecher config.SHIELD_BREAK je Schadensart (Plasma 3, Tesla/elektrisch 2,5, Laser 1,4,
  Feuer 1,2).
- Grafik-Test (Screenshots echter Böden/GUI): factorio.exe mit SteamAppId=427520, --load-game, game.take_screenshot
  (show_gui); Freeplay-Intro im Test abschalten (set_skip_intro), sonst pausiert das Spiel.
- ERM-Knöpfe der Verknüpfungsleiste: bleiben benutzbar (User 2026-12-06: gemeint war nur der Sichtbarkeits-Haken, den
  Mods nicht setzen können; die frühere Sperre per set_shortcut_available hebt scripts/erm-shortcuts.lua wieder auf).
  Einstellung nh-fight-lanes aus = alter Kampf (FIGHT_SIDE). Stabiler Stand davor: tools/backup/kampf-frontal-2026-12-05/.
  Linien-Vorlage je Schiff: Knopf in der Hub-Leiste links unter dem Satelliten-Knopf (gui.lua → battlebar.add_tpl_button)
  ab Auto-Zielen; nicht in der Gefechtsleiste, nicht oben am Rand (User).
- Schadens-Forschung im Schiffskampf (scripts/combat-bonus.lua, User 2026-12-10): Skript-Geschosse bekommen den
  Vanilla-Bonus nicht (headless geprüft, auch nicht mit source = Turm; fremde Oberfläche als source verboten) → Faktor je
  Force und Schadensart (Spieler: get_ammo_damage_modifier bullet/rocket/laser/tesla/flamethrower × Turm-Bonus gun-/
  laser-/flamethrower-turret; Hive: Knoten dmg-kinetic/-explosive/-energy/-thermal, je 10 Stufen à +10 %, eigene Uhr
  HIVE_SKILLS.arms 4–5 h je Stufe (User), bevorzugt Arten mit Rückstand zu den Spielern), in storage.nh_dmg_bonus (neu bei Forschung,
  Hive-Stufe, jede Minute). Wirkt in shields.on_damaged (Treffer), shields.direct_damage (Skript-Schaden), KI-Hub-Zweig.
  Remote damage_bonus(force). Munitionskosten im Kampf: Einstellung nh-combat-ammo-cost (%, Standard 50).
- Streuung (2026-12-05, User): keine Fehlschuss-Chance (HIT_CHANCE 1, „nicht genau statt nicht treffen“), nur Zielungenauigkeit AIM_WOBBLE 1,6 (Laser 0,9, Rayleigh, auch Railgun), SPREAD 3,5 (Streufeuer).
- **Feuern per Klick**: Waffe in der Gefechtsleiste wählen, Ziele anklicken/einrahmen; Abklingzeit je Waffenart für
  beide Seiten (COMBAT_PACE 2). Auto-Zielen per Forschung (braucht die 3 Space-Age-Planetenpakete) oder Einstellung.
  Gezogene Linie feuert immer, auch ohne Auto-Zielen (User 2026-12-10); Auto-Zielen = Linien werden automatisch gezogen.
  Linienarten als Forschungen (User 2026-12-10/11): Breitseite von Anfang an, nh-lanes-focus/-alternate (Militär 2 + Weltraum) und
  -zone/-sweep (+ Chemie, + Weltraum), je 50 Hive-Pakete (+ Hive-Analyse), parallel, keine Kette (lanes.TECH/lanes.unlocked); Breitseite/Schwenk mind. 16 Felder lang.
- Ein Geschoss je Turm (Raketen, Kanonen, Laser …), Gatling/Schrot Streufeuer; Stärke je Turm (power_of) und Qualität
  wirken. Animationen wichtig (Spuren, sichtbare Geschosse). Flammenwerfer nur gegen Enterer. Spezialmunition echt.
- Gebäude-Qualität auf Hive-Schiffen (User 2026-12-07): jedes Gebäude mit 10 % in Qualität (ships.build, nur Hive-Force
  auf Plattformen, nicht Fraktionen/Basen; config.HIVE_SHIP_QUALITY, config.hive_ship_quality), Klasse 1–4 (Späher bis
  Zerstörer) nur ungewöhnlich/selten, ab Kreuzer gleich verteilt bis legendär. Wirkt im Kampf (quality_of) und beim Bergen.
- Hubs: Leben ×5, immer abschießbar; Hive-Hubs nehmen doppelten Schaden (hält 2,5×). Hive-Schiff fällt mit seinem Hub.
  KI-Hubs (User 2026-12-08: „Hub erst bei 50 % Schildstärke“): unverwundbar, solange ≥ HUB_SHIELD_GATE 0,5 der
  Generatoren SEINES Schiffs aktiv sind (Verband: Generatoren im Quadrat des Schiffs, Stationskern: alle), darunter
  linear bis voll bei 0 % (combat.hub_cover/hub_damage_share, shields.hub_cover merkt die Höchstzahl). Wehrlos (keine
  Geschütze mehr, combat.hub_armed) = keine Sperre, voller Schaden (User: „Wehrlose Schiffe verlieren Leben“).
  Gemessen Wanderer gegen Verband: Hub erst nach ~2,5 min angreifbar, fällt dann in ~40 s (vorher Sperre bis zum
  letzten Generator; Zwischenstand 1−Anteil war zu leicht: Wanderer nach 64 s tot).
  Hub offen (User 2026-12-08: „1 und 2, bei 2 mehr Varianten, Lösegeld bezahlen um zu fliehen“): Gefechtsleiste
  Schwellen-Balken je Gegner (info.gate, blau/rot), Meldung + Ton + „HUB OFFEN“ am Hub. **Notprotokoll**
  (scripts/emergency.lua, config.EMERGENCY, Einstellung nh-emergency, nur gegen Spieler-Forces; User: „erst unter 30 %
  Hub-Leben, Verstärkung bei 60 %, nur 1 Event je Schiff, 65 % Chance“): je Schiff/Hub zu Kampfbeginn mit chance 0,65
  EIN Ereignis gewürfelt (rec.pending), ausgelöst unter at Hub-Leben (recharge/boarding/reinforce 0,6, sonst 0,3): recharge/boarding/escape (Triebwerke zerstören stoppt)/ransom (Funk-Fenster nh_ransom,
  ablehnen = berserk)/scuttle (seit 2026-12-17 nicht mehr gewürfelt, User: „komisch“; nur Remote; Druckwelle, entry.scuttled bzw. m.scuttled = keine Beute/Wrack)/reinforce/berserk
  (storage.nh_rage, may_fire)/surrender (wreck_sure, Beute ×1,5). Flucht/Lösegeld/Kapitulation/Notruf nur einzeln
  bzw. letztes Schiff, Stationen nie fliehen. Remote emergency(art) erzwingt, emergency_status, emergency_answer,
  test_player_ship(art, ort) = Schiff der Spieler-Force für Tests.
  Besiegte Schiffe explodieren (scripts/ship-death.lua, User 2026-12-08, config.SHIP_DEATH, Einstellung
  nh-ship-explosions): death.ship statt ships.remove im Sieg-Zweig (Kämpfe der Plattform enden, raus aus ships.data),
  Verbands-Schiff death.area in fleet_tick; Gebäude nach Abstand zum Hub sortiert, in 4 s ringweise zerstört,
  höchstens 10 Explosionen je Schritt, Schlussknall, 1,5 s später ships.remove. Remote ship_dying.
  Verfolgung (scripts/pursuit.lua, User 2026-12-08, config.PURSUIT, Einstellung nh-pursuit): flieht ein Spielerschiff
  aus dem Kampf (fight-left), folgt der Angreifer mit 50 % (Amok 90 %, Kopfgeld 80 %; nicht Stationen/Zivil/Händler/
  Wanderer, nicht bei Flucht/Lösegeld/Kapitulation/Selbstzerstörung), springt 20–45 s nach der Ankunft per
  space_location hinterher (engage_all greift an), bleibt ≥ 10 min; zurück zum alten Ort = Ende, 15 min unterwegs =
  Spur verloren. Remote pursuit_status/pursuit_always.
  Kernreaktoren Leben ×3 (data-updates, alle Forces, User).
- Flammenwerfer im Schiffskampf = Feuerball nh-fx-flame mit Spur nh-flame-trail statt Strahl (User 2026-12-13, nur im
  Space; Strahlen endeten im leeren All und zündeten dort Bodenfeuer). real-fire.lua entfernt den echten Strahl jeden
  Tick (stream_scan); Hive-Türme haben keine Flüssigkeit → Ersatz-Effekte. Treffender Ball nh-flame-shot
  (Kollision mit allem, auch Bändern/Drohnen: hit_collision_mask, Standard lässt sie aus; fireball_tick verfolgt ihn, storage.nh_fireballs) endet am Rand der ersten aktiven
  Schildblase (shields.bubble_on_path/pay, Flammen nh-shield-flame, DoT zahlt der Generator), sonst flame_hit. Dadurch
  ¾ weniger Schaden am Rumpf – Schadenswerte bewusst NICHT erhöht (User: „warum Feuerschaden verdoppeln?“).
  create-fire aller Streams hat tile_collision_mask empty_space (data-final-fixes).
- Wehrlos (keine Geschütze) → Hive plündert 20 % und zieht ab. Mauerbrecher-Mörser gegen Mauern, Railgun durchschlägt.
- Schilde (Akku, Kondensator, Generator; 2500 J je Schadenspunkt), Blase fängt Geschosse am Rand ab, **Überlast** bei
  zu viel Schaden auf einmal (8 s aus, User: „15 s zu lange“). Hive-Schilde wirken genauso.
  **Schilde überladen** (Knopf Gefechtsleiste → nh-overcharge-tool, eigene Generatoren anklicken; config.SHIELD_OVERCHARGE:
  6 s Treffer × 0,35 Energie, keine Überlast, Notstart; 40 s Pause). Schwere Hive-Schüsse (Railgun/Kanone/Mörser)
  blinken HEAVY_WARN = 4 s vorher rot auf ihrer Linie (combat warn_heavy, Linie bleibt bis zum Schuss). Blasen je Generator
  von blau (voll) nach rot (leer), ausgefallen fast durchsichtig, eigene wie Hive-Schilde. Hive-Kraftwerke echt angeordnet; zerstört →
  Strom/Schilde weg.
- Enterer: Drohnen von allen Seiten, Soldaten auf dem Fundament (abschaltbar). Hive-Soldaten und Fraktions-Brut kommen
  per Landekapsel (combat enemy_pods → drop-pods Handler "enemy-board", ENEMY_POD.per je Kapsel): Abheben am Angreifer-
  Hub, Landung am Rand des Opfers auf der Seite zum Angreifer, ab Fortschritt ENEMY_POD.deep_tier (6) überall (User:
  „außerhalb des Schiffs, außer Late-Game-Gegner“). Flak schießt Kapseln sichtbar im Anflug ab (rec.shot).

### Beute und Wirtschaft
- Hive-Kerne (je Klasse) → Hive-Daten → Hive-Wissenschaft (25 Pakete je Daten, abschaltbar); Beute fliegt sichtbar in
  den Hub (sonst Landeplatz, Figur, wartet im Orbit).
- **Hive-Waffen nur als Fund** (Tresore, Phasen-Beute, Boss, Kreuzer-Wracks, Händler), Qualität nach Fortschritt.
- Missionen mehrphasig (Orbit, Töten, Lager, Halten, Tresor einnehmen, Basis), Ketten ab Stufe 2, Bonus-Gebäude in
  Qualität, Händler danach. Außenposten selbst anfordern (leicht/mittel/schwer, jeder 10. Boss).
- Balance 2026-12-11 (User): Außenposten-Beute OUTPOST.reward leicht 0,5 → 0,65, schwer 1,2 → 1,4 (lohnten je Aufwand
  weniger als Missionen, Flotten-Varianten am wenigsten). Erledigt 2026-12-17 (siehe dort): Schlachtschiff/Dreadnought
  erreichen ihr DPS-Budget nicht (Median 1141/1846 statt ~1650/2700) → AREA_SLACK für beide auf 2,0.
- Händler: 8 Waren (4 Gebäude, 2 Sonderware, Ausrüstung, Massenware) + 1 Sonderangebot, Lieferung per Kapsel.
- ERM-Fraktionsbeute (2026-12-05): Zerg → Platzhalter `nh-faction-building`, beim Zustellen (lootfly.expanders) ein
  zufälliges Gebäude in zufälliger Qualität, mit 35 % ein noch gesperrtes (jedes, auch späte; Rekombinator-/Recycling-
  Rezepte zählen nicht).
  Protoss-Kristalle: einmal je Besuch 20 einsetzen → alle Waren −20 %. Organe: Händler kauft sie gegen eine je Besuch
  zufällige Zahlungsware. Kristalle/Organe verderben nicht mehr (data-final-fixes).
  Schiffe: statt Gebäude „Bergungsgut“ `nh-ship-salvage` (lootfly.expanders): je Stück zufällige Ware aus schon
  freigeschalteten Rezepten in zufälliger Qualität.
- Wracks (scripts/wrecks.lua, 2026-12-05): besiegtes Hive-Schiff (nicht Händler) wird ein Wrack nur, wenn > 50 % der Gebäude stehen (WRECK.min_standing), Chance linear 10 % → 80 % bei ganz heil (config.wreck_chance; Gefechtsleiste „Schiff n % intakt“ + Chance), explodiert
  nach 60 s (User). Raus aus ships.data, Geschütze/Nester disabled_by_script, nichts markiert (User 2026-12-07:
  „Loot versteckt“; Qualität zeigt der Alt-Modus). Wrack-Leiste oben → „Bergen“ → `nh-salvage-tool`; 3 Drohnen parallel. config.WRECK, nh-wrecks,
  Remote wrecks/wreck_mark/wreck_always. Beute-Kisten (User 2026-12-07: „Kisten sollen guten Loot haben, nicht Deko“): bei
  wrecks.start bis WRECK.chests.max 8 stehende Kisten mit 60 % gefüllt (Beute-Pool, Qualität nach Fortschritt), ohne
  Markierung, Greifarme im Wrack aus; Generator setzt keine Deko-Kisten/-Kombinatoren mehr, Munitionslager 3 statt 7 Kisten.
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
- Treffer-Verteilung (User 2026-12-10: „warum explodieren manchmal alle Schildgeneratoren gleichzeitig?“): Treffer am
  Gebäude zahlt der NÄCHSTE aktive Generator (vorher der vollste → alle leerten/heizten gleichmäßig und kippten zusammen);
  kippt einer, heizen sich Nachbarn mit berührender Blase SHIELD_OVERLOAD.relief 2,5 s nur × 0,4 auf (Kettenreaktion).
  Geschosse fängt weiter die erste Blase auf der Flugbahn (intercept).
- Überlast-Ausfall 15 s, Forschung nh-shield-reboot-1..10 je −1 s bis 5 s (ab Stufe 6 mit Planetenpaketen); Hive: 3 Stufen
  je Schildregeneration (shields.down_time).
- Satellit: Silo (Kiste) auf Plattformen, zu jedem freigeschalteten Ort schickbar (Treibstoff/Reisezeit nach
  Entfernung, Logik-Anschluss), Live-Sicht + Sektor-Scan, von Hand steuerbar, keine Lebensdauer, seit 2026-12-11 (User) nicht mehr
  abschießbar (Hive-Orte räumen ihn nur beim Zurücksetzen), Upgrades (Optik, Antrieb, Scan, Signal, Treibstoff, Clusterbombe einmal je Satellit).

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

- **Einsatzzentrale** (User 2026-12-14: „Missionen vor dem Schiff“, Bauplan docs/plan-einsatzzentrale.md): Gebäude
  `nh-command-center` (8×8, nur Planeten, 30–60 Truppenplätze, 3 Rampen mit 60 s Nachladen, Treibstoff `nh-pod-fuel` 1 am
  eigenen/5 zu anderen Planeten; Forschung nur Rot/Grün/Militär, Reichweite später). scripts/command-center.lua (cc:
  Fenster, Start, Rückflug, Notkapsel nach 3 min ohne Treibstoff/Zentrale), command-ride.lua (selbst mitfliegen: Figur
  wartet auf nh-ride-limbo, Kamera folgt), ground-ops.lua (Bodeneinsätze lager/absturz/dorf/gefangene auf den Hive-Plätzen,
  site.ground_op: keine Orbit-Phase, kein Schiff, kein Verrat, 3 Angebote je Planet, eines zugleich). Schiffe und Zentrale
  laden über allies.send_pods. Kapsel wartet beim „Einsteigen“, solange noch jemand näher kommt (CC_HOLD 30 s); Befehl mit
  Ablenkung by_damage (by_enemy: sie schossen endlos auf übrige Mauern). Beim Räumen eines Bodeneinsatzes kommen Leichen-
  und Kisten-Inhalt ins Beute-Lager. Remote cc_status/cc_launch/cc_fill/cc_call_pod/cc_troops, ground_op_offers/_accept/
  _status/_test(force, planet, art, stufe, größe), ride_status/ride_board.
  Automatisch (User 2026-12-17: „sollte ein Rezept bekommen wie die Kaserne“): assembling-machine, bildet Bodentruppen selbst
  aus → Besatzung; Treibstoff = Brennstoff-Fach (eigene fuel-category), Brenner hält das Skript voll (kein Verbrauch, kein Strom).
  Eigener Planet (User 2026-12-17: „Nauvis kann überall auf Nauvis und Nauvis 1–3“): Abwurf überall, wo kartiert; weiter als
  local_radius 60 von der Zentrale gilt als Einsatz (allies.dropped: bewachen die Landestelle, „Einsteigen“ → Kapsel heim,
  leere Kapsel verschwindet nach 1 min).
  Massenbelagerung (User 2026-12-17): Leiste „Alle Zentralen“ (cc.launch_wing) startet alle Zentralen des Planeten mit allen
  bereiten Rampen; Fläche aufziehen = Landezone (zone 60). Truppen im Einsatz belegen keinen Platz (allies occupied),
  die Zentrale bildet sofort nach; Grenze draußen nh-troop-limit, Rückkehrer ohne Platz steigen daneben aus. Remote cc_launch_all.
  Nachschub (User 2026-12-17): Schalter im Fenster und in der Leiste, volle Kapseln starten von selbst zur letzten Landestelle
  (storage.nh_cc[id].supply/last, supply_step); endet mit dem Einsatz oder bei „Einsteigen“ dort (cc.on_recall, sonst flögen
  Rückkehrer gleich wieder hin). Nachschub-Kapseln gefallener Trupps verschwinden nach 1 min (spent). Remote cc_supply.
  Gelandete Truppen ohne Befehl (User 2026-12-17: „wenn etwas in der Nähe ist sofort angreifen, sonst bewachen“): allies
  field_guard, ALLIES.strike range 120 (Beißer/Nester 80) um die Truppe, nach einem Kampf push 200, leash 350 um die Landestelle; wer nichts sieht, schließt zur Front auf;
  Baudrohnen zählen nicht als Ziel. Kampftest Werft Stufe 0/3 und leichter Außenposten: 450–600 Soldaten gewinnen ohne Befehl
  (vorher standen sie untätig oder verloren alle).
  Mit echter Ausbildung gemessen (5 Zentralen, 150 Soldaten bzw. 30 Fahrzeuge Erststart + Nachschub): Soldaten schaffen
  Werft Stufe 0 in ~11 min, verlieren Stufe 3; 60 Autos schaffen beide in ~2 min, Panzer ähnlich. Nachschub in Wellen statt
  einzelner Kapseln half nicht. Eisen je Stück: Soldat 67, Auto 247, Panzer 788.
- **Truppen der Fraktionen** (User 2026-12-17: „Protoss-, Zerg- und Terraner-Truppen“, „durch Baupläne, die man in Raids
  der jeweiligen Fraktion findet“): Tabelle scripts/race-troops.lua (Stufe, Ladeplätze, Kosten, Leben/Schaden),
  prototypes/race-troops.lua (Einheit/Item/Rezept nh-ar-<erm-einheit>, Forschung nh-plan-<key>, gesperrt (enabled = false) bis zum Bauplan-Fund, kostet dann Pakete nach Stufe (COST)),
  scripts/race-plans.lua (Platzhalter nh-race-plan-<rasse> in Beutelisten → fehlender Bauplan, bei Ankunft Forschung freigegeben (t.enabled, storage.nh_race_plans); alles
  bekannt → Fraktionsbeute). Mission 40 % (ab ERM-Stufe 4: 65 %; User: „nicht jede“), abgewehrter Überfall 35 %, Wrack 15 % (Hive-Schiff 5 %). Terraner-Pläne bei der
  Roten Armee (ohne Rote Armee: ERM-Forschung der Einheit). Zerg kosten Larveneier (jetzt Beute, verderben nicht),
  Protoss Kristalle, Terraner das ERM-Rezept. Eigene Kopien statt ERM-Einheiten: ERM löscht Originale über seinem
  Armee-Limit (~30, Effekt empop-i), Leben/Schaden auf Panzer-Maß je Ladeplatz (Kampftest Werft 0/3: 1–2 min).
  Remote test_loot("plan").
- **Terraner-Basis verteidigen** (User 2026-12-17, nur mit erm_terran): scripts/terran-base.lua, Arten "terraner" (Hive greift an)
  und "erm-<rasse>-terran"; 40 % der Siedlungs-Missionen (TOWN.terran_share), config.TERRAN_DEFENCE. Ablauf wie "schutz"
  (k = "defend", towns.defend_step), Basis zur Laufzeit gebaut (kein Generator), Force nh-terran (Freund der Spieler,
  Feind von Hive/ERM). Wellen kommen über vier Wege (auf Aquilo/Fulgora Fundament), letzte Welle größer. Beute wie Rote Armee
  + Bauplan (Terraner-Pläne gibt es dadurch auch ohne Rote Armee). Kommandozentrale mit raise_built bauen, sonst stürzt
  ERM bei ihrer Zerstörung ab. Remote/Befehl
  /nh-mission terran <stufe> [planet] = zufälliger Angreifer.
  Verfeinert 2026-12-17 (User-Wahl): Wellen angekündigt (terran.announce: Kartenmarken, Bodenkreise, Fenster; Chat nur erste
  und letzte), Reparatur 1 % je 5 s bei stehender Zentrale, Basis gefallen = Mission sofort vorbei, Überlebende laufen über
  (allies.join, u.joined, Landekapsel mit own = 0), Landeplatz bis an die Mauer + Schiffsgröße (site.land_near), Symbole
  nh-mission-terran-<gegner>, Blitzableiter auf Fulgora. Nicht gewählt: Version ohne Schiff (Bodeneinsatz).
  Überarbeitet 2026-12-17 (User: „sollten die Basen nicht immer fallen, wenn der Spieler nicht hilft?“): ohne Hilfe fällt sie
  auf jeder Stufe nach etwa 3,5–5 von 6 min, mit passender Truppe hält sie. terran.supported: ab Welle 5 nur noch
  Ausbildung/Reparatur und normale Wellen, wenn Spieler-Forces ≥ help_share der Angreifer selbst töten, sonst × alone je
  Welle + stärkere Arten. Nur Wellen-Einheiten greifen an (site.wave_units; vorher schickte towns.push die Lager-Wachen
  mit); die Belagerungslager entstehen erst nach der Verteidigung (missions check „camps“, camp_far). Kein Eigenbeschuss (friendly_fire aus, terran.on_damaged für Spieler-Panzer; Belagerungspanzer machten 3× so viel
  Schaden an der Basis wie der Gegner). Drei Grundrisse LAYOUTS ring/fort/okta, Füllung props, Qualität nach Stufe, keine Gefangenen.
- Balance 2026-12-17 (User): Panzer 2/3 mindestens 1,125/1,375 × normaler Panzer (ERM vervierfacht nur diesen),
  Außenposten mittel 0,95, Schlachtschiff/Dreadnought erreichen ihr DPS-Budget: nicht die
  Fläche war die Grenze, sondern der Platz am Rumpfrand → shipgen top_up füllt weiter innen auf, dann schwere Kanonen/
  Scharfschützen. Nur diese Klassen neu bauen: `shipgen.py --only battleship,dreadnought` (Rest bleibt unverändert).
- **Außenposten suchen** (User 2026-12-17): anfangs nur Nauvis, dann auch selbst erforschte Planeten (sites.explored/
  outpost_slots). Mit Nomad sind Vulkanus/Fulgora/Gleba ab Start per Skript erforscht → zählen erst nach dem ersten Besuch
  mit einem Schiff (storage.nh_visited) oder eigener Forschung (nh_explored). Gilt nur für selbst gesuchte Außenposten.
  Beim Vanilla-Start bis zum ersten eigenen Schiff (sites.ground_only, gemerkt) ohne Schiffe: site.no_ships, missions strip_orbit, auch kein Racheschiff.

### Spielweise
- Viele Einstellungen (Angriffe, Invasionen, Überfälle, Missionen, Händler, Enterer, Wachstum, Feuern per Klick,
  Sieg, Häufigkeit, Stärke, Schonfrist, Beute-Faktor, Truppen-Höchstzahl, Schilde ab Start …), „jeder soll so spielen
  können, wie er will“. Start: Nomad / Vanilla / Kolonisator-Flotte / Hive-Zerstörer; optional Game Over beim Verlust des Mutterschiffs.
  Hive-Zerstörer (User 2026-12-10, nh-start "destroyer"): Blaupause des Users (Hive Destroyer.txt → scripts/start-ship-
  blueprints.lua, bei Änderung neu einfügen) als echte Gebäude (scripts/start-ship.lua: Fundament per set_tiles,
  build_blueprint + revive, Versatz über ein einmaliges Gebäude gemessen; Gebäude fehlender Mods vorher aus dem JSON),
  alle Lagertanks voll (Segment-Filter, sonst Triebwerks-Anschluss-Filter, sonst gemeinsame Flüssigkeit der Maschinen
  im Rohrnetz). Mit Nomad: dessen Schiffs-Start aus, Zerstörer = Mutterschiff. Remote test_start_ship(key).
  Startladung config.START_ITEMS.destroyer in den Hub, START_CHESTS (gelbe Kiste oben links: 1000 rote Munition); freigeschaltet (START_UNLOCK, startship.unlock): Forschung
  foundry, alle Brecher-Rezepte, Kaserne + Soldat, alle auf dem Schiff eingestellten Rezepte; Forschung gilt als
  erforscht, wenn alle ihre Rezepte dabei sind (Kategorie „metallurgy“ allein brächte Turbo-Bänder/Wolfram mit).
  Hardcore (User 2026-12-14: „Startschiff“ statt Mutterschiff, bei Vanilla das erste Schiff, links in der Karte
  erkennbar): Einstellung nh-mothership-game-over (Name bleibt), start.lua remember/mark/on_landed: auch der gelandete
  Hub (cargo-landing-pad) zählt; Herz-Symbol im Plattform-Namen, solange sie an ist. Remote start_ship(force).
- T.H.U.D von Anfang an (nh-early-thud). Feste Hub-Leiste im Bildschirm (Deck, Notlandung, Landeplatz, Landen).
  Schwimmfundament (User 2026-12-05): Forschung nh-thud-pontoons → unser „Landeplatz wählen“ (thud-land.lua pave) legt
  vor set_landing_site Fundament auf water_tile-Felder (Ammoniak: ice-platform, sonst foundation/landfill); Vorschau-
  Kachel nh-landing-preview-wet. Thud selbst prüft nur water_tile, hat keine Ereignisse → Thuds Platzwahl/Notlandung ohne.

### Abhängigkeiten in Nomad
- Nomad 1.1.4 (2026-12-05, wegen Nomad Hive): Schiffs-Quellen höherer Qualität haben mehr Ergiebigkeit, +30 % pro Stufe
  (legendär 250 %), `scripts/sources.lua` in Nomad.

## Offen
- Kolonisator-Start: vorerst 3 Hive-Zerstörer (User 2026-12-11, „in Arbeit“ bleibt im Namen; start.lua baut den Zerstörer-Start dreimal, „Hive Destroyer 1..3“, Nomads Schiffs-Start aus). Echte Entwürfe zurückgestellt (User 2026-12-09: „Flotte noch weg lassen“), nicht von selbst anfangen. ships.build kann opts.force schon.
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
  seit 2026-12-08 (User: „viel zu nahe, random auftauchen, random Orte“) beliebige Richtung, FINDS.spread 60–700 Felder
  hinter Sperrzone+margin, jeder erst nach f.at (FINDS.appear 0–40 min) entdeckbar,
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
  Fraktionen über factions.pick; Abstand gap 10–70 (Wurzel → eher groß). Seit 2026-12-07 (User: „1 großes Schiff mit 2–4 kleineren,
  im Late Game große Schiffe miteinander“): Flaggschiff + FLEET.escorts (0/2/3/4) Begleiter 1–3 Klassen kleiner, Klassen
  gemischt (fleet.escorts, jede erst einmal); Späher allein; ab late_class 6 dazu 1–3 große Partner (Klasse −2 bis
  gleich), max 7. Neue Klassen battleship (Stufe 6, ~58×80) und dreadnought (Stufe 7, ~72×93) im Generator (eigene
  Zufallsquelle, alte Entwürfe unverändert), config.TIERS 7 Stufen, config.CLASSES/CLASS_INDEX. Später Verband kostet
  beim Erzeugen bis ~1 s (alles in einem Tick). Genutzt in threat (Angriffe) und missions
  (Orbit-Ziele mit label; Wachstation allein). combat: Ersatz-Hub-Schaden wie Hive-Hub → storage.nh_fleet_down;
  fleet_tick: gefallener Hub → Schiff im Umkreis m.r zerlegt, Beute je Schiff (ship_loot), echter Hub wird
  unverwundbar; Sieg erst mit dem letzten (dann nh_hub_down). Gefechtsleiste „Verband n/m“. Einstellung nh-fleets,
  Remote spawn_fleet/fleet_status.
- Raumstationen (User 2026-12-06: „eigenes Ding, nicht zusammengesteckte Schiffe“): tools/shipgen/stationgen.py,
  eigene Bauformen ring/stern/spindel/gitter, Kapseln mit Aufgaben (geschuetz/hangar/kraftwerk/schild/dock/labor),
  Solarflügel, ohne Triebwerke, Mauern am ganzen Rand (Geschütz-Kapseln doppelt, Solarflügel ohne; Ersatz-Hub-Platz
  als occ -1); 24 Entwürfe class "station", station = small|medium|large, Feld pods {u, v, r, role}.
  fleet.spawn_station(size, …) + station_pods: Ersatz-Hub je Kapsel, Kampf wie Verband (Kapsel fällt einzeln, Beute
  erst mit der ganzen Station: m.pod). hive-sites build_station: Mütter groß, Kolonien klein/mittel, Missionen ab
  Stufe 5 klein (ab 7 auch mittel), sonst Wachstation; config.STATION, Einstellung nh-stations, Remote
  spawn_station(größe|entwurf|"rasse:größe"). ERM-Festungen im All (User 2026-12-06): stationgen.build_factions,
  je Rasse 9 (s/m/l) aus echten ERM-Gebäuden, Stil FACTION_STYLE (Zerg: Stern/Ring ohne Mauern, Herz hive; Protoss:
  Ring/Spindel, Mauern an Geschütz-Kapseln, Pylone, Herz nexus; Rote Armee: Gitter/Spindel/Ring, doppelte Mauern,
  Solarflügel, Herz lab), class "station" + faction. fleet.station_kind(size, race); missions: Orbit-Ziel label
  "faction" ab Stufe STATION.fortress_from 5 (klein, ab 7 mittel, ab 8 groß) statt des Fraktions-Schiffs. Test mit ERM:
  ERM-Zips + Abhängigkeiten (erm_unit_control, advanced_target_priorities, factorio-world, *_economy) in Test-Mods
  kopieren. Waffen-Charakter: Leitwaffe LEAD 0,8 der Fläche, Feuerkraft × ARMAMENT 1,4 (Platz begrenzt: im
  Schnitt +15–30 % Geschütze), neue Familie "feuer" (flamethrower-turret, nie neben Rohren/noflu, kein Munitionsband).
  Kampf: fluid-turret feuert jetzt im Schiffskampf (combat flame_volley: Strahl nh-flame-stream, Treffer im Umkreis,
  Bodenfeuer nur auf Fundament, Nachbrennen; Spieler zahlen flame_fluid aus dem Turm; KI-Linien Breitseite).
  Raketen: Salve aus rocket_burst 4 einzelnen Raketen nh-burst-* (je ¼ Schaden, eigener Splitter), rocket_gap 6 Ticks.
  Grafik-Test: take_screenshot mit fremder surface stürzte ab → set_controller remote auf die Oberfläche.
- Eigene Flotte (scripts/own-fleet.lua, User 2026-12-10: „verbündete Flotten“ → Variante 1): Hub-Knopf (Fundament,
  ab 2 Schiffen) → Fenster: Führungsschiff nimmt eigene Schiffe am selben Ort auf. Begleiter paused, jeden Tick auf
  space_connection/distance/speed bzw. space_location des Führungsschiffs gesetzt (headless geprüft: gleichzeitig
  an). Führungsschiff weg (auch scheduled_for_deletion > 0; 0 = nicht vorgemerkt!) → Verband aufgelöst. Liste links
  zeigt die Schiffe weiter einzeln (nicht änderbar). storage.nh_own_fleet, Remote own_fleet_join/leave/status.
  Hub-Leiste: Knöpfe 44 px (gui.lua BUTTON_SIZE). Nomads Raumanzug (ncs-spacesuit) immer ab Start erforscht
  (control.lua START_TECHS).
- Später (nur 2.0): jungle-raiders, robot-enemies als Gegner.
- **Veröffentlichung:** `python tools/build.py` baut dist/nomad-hive_<version>.zip aus dem committeten Stand (git archive
  HEAD, ohne tools/, docs/, CLAUDE.md, test-ships/; bricht ab bei Verweisen auf test-ships). Release-Test 2026-12-11
  mit dem Zip: nur Thud sowie Nomad + Bob/Heavy Gun/Scattergun/Aircraft fehlerfrei. Changelog 1.0.0 neu geschrieben,
  Portal-Text docs/portal-description.md (Namensnennung CMA Graphics). Noch offen: Hochladen, Bilder.
  Space Warfare ist seit 2026-12-11 aus der Mod entfernt.
