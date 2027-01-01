-- Zahlen von Nomad Hive an einer Stelle.
local config = {
  FORCE = "nomad-hive",
  -- Zivilschiffe (scripts/civil.lua, Bauplan Stufe 1): eigene Force mit Waffenruhe zu allen Spielern, Hive feindlich.
  CIVIL_FORCE = "nh-civil",
  TERRAN_FORCE = "nh-terran",  -- verbündete Terraner-Basen (scripts/terran-base.lua)
  -- Kopfgeldjäger (Bauplan Stufe 2): eigene Force, jagen Forces mit schlechtem Ruf bei Zivilen.
  BOUNTY_FORCE = "nh-bounty",

  -- Kleiner Kampf am Start: so lange nach dem ersten bewaffneten Schiff im Orbit kommt der Spaeher.
  START_DELAY = 3 * 60 * 60,
  START_MIN_TURRETS = 2,

  -- Hive-Schiffe (eigene Plattformen der Hive). Eigene Platzhalter: Fundament + Geschuetze + Hangar
  -- in lokalen Koordinaten (u quer, v nach unten), unter den Hub gesetzt. Blaupausen-Schiffe: `blueprint`.
  -- attacker = greift von selbst an; sonst (Stationen) startet der Spieler den Kampf per Knopf.
  -- boarding = Enterer waehrend des Kampfs: Drohnen von allen Seiten, Soldaten per Enterkapsel.
  SHIPS = {
    scout = {
      attacker = true,
      duration = 6 * 60 * 60,
      -- Fundament rund um den Hub, Geschuetze und Hangar an den Ecken (von jeder Seite angreifbar).
      tiles = {u = {-8, 8}, v = {-8, 8}},
      turrets = {{name = "gun-turret", u = -6, v = -6}, {name = "gun-turret", u = 6, v = -6}, {name = "gun-turret", u = -6, v = 6}},
      hangars = {{name = "nh-hangar", u = 6, v = 6}},
      boarding = {every = 25 * 60, drones = 2, soldiers = 1},
      -- Anteil der Salven, die jedes Hive-Geschuetz abgibt (Startkampf soll schaffbar sein).
      fire_rate = 0.4,
      loot = {{name = "nh-hive-core", count = 2}, {name = "nh-ship-salvage", count = 2}}
    },
    -- Pluenderer (mittel): 6 Gatlings, 1 Raketenturm, Hangar.
    raider = {
      attacker = true,
      duration = 8 * 60 * 60,
      tiles = {u = {-12, 12}, v = {-12, 12}},
      turrets = {{name = "gun-turret", u = -9, v = -9}, {name = "gun-turret", u = 9, v = -9}, {name = "gun-turret", u = -9, v = 9},
        {name = "gun-turret", u = 0, v = -9}, {name = "gun-turret", u = -9, v = 0}, {name = "gun-turret", u = 9, v = 0},
        {name = "rocket-turret", u = 0, v = 9}},
      hangars = {{name = "nh-hangar", u = 9, v = 9}},
      boarding = {every = 25 * 60, drones = 3, soldiers = 2},
      fire_rate = 0.7,
      loot = {{name = "nh-hive-core", count = 6}, {name = "nh-ship-salvage", count = 3}, {name = "rocket", count = 20}}
    },
    -- Kriegsschiff (schwer): Gatlings, Raketen, Moerser, Railgun, zwei Hangars.
    warship = {
      attacker = true,
      duration = 12 * 60 * 60,
      tiles = {u = {-16, 16}, v = {-16, 16}},
      turrets = {{name = "gun-turret", u = -13, v = -13}, {name = "gun-turret", u = 13, v = -13},
        {name = "gun-turret", u = -13, v = 13}, {name = "gun-turret", u = 13, v = 13},
        {name = "gun-turret", u = 0, v = -13}, {name = "gun-turret", u = 0, v = 13},
        {name = "gun-turret", u = -13, v = 0}, {name = "gun-turret", u = 13, v = 0},
        {name = "rocket-turret", u = -7, v = -11}, {name = "rocket-turret", u = 7, v = 11},
        {name = "nh-breaker-mortar", u = 7, v = -11}, {name = "nh-breaker-mortar", u = -7, v = 11},
        {name = "railgun-turret", u = -9, v = -6}},
      hangars = {{name = "nh-hangar", u = 9, v = -6}, {name = "nh-hangar", u = 9, v = 6}},
      boarding = {every = 20 * 60, drones = 5, soldiers = 3},
      fire_rate = 1,
      loot = {{name = "nh-hive-core", count = 20}, {name = "processing-unit", count = 50}, {name = "nh-ship-salvage", count = 5}}
    },
    -- Mauerbrecher: 2 Moerser gegen eingemauerte Schiffe, 2 Gatlings.
    breaker = {
      attacker = true,
      duration = 8 * 60 * 60,
      tiles = {u = {-10, 10}, v = {-10, 10}},
      turrets = {{name = "nh-breaker-mortar", u = -7, v = -7}, {name = "nh-breaker-mortar", u = 7, v = 7},
        {name = "gun-turret", u = 7, v = -7}, {name = "gun-turret", u = -7, v = 7}},
      hangars = {},
      boarding = {every = 30 * 60, drones = 0, soldiers = 2},
      fire_rate = 0.7,
      loot = {{name = "nh-hive-core", count = 5}, {name = "explosives", count = 50}, {name = "nh-breaker-shell", count = 20}}
    }
  },

  -- Angriffe nach Forschung (Wunsch des Users): Forschung -> Staerke (Stufe in TIERS) und Vorlauf in Minuten.
  -- Jeder bereits erlebte Angriff macht kuenftige um TIER_STEP_EVERY eine Stufe staerker (ausser `fixed`).
  -- Nur Forschungen des Spielers (nicht per Skript, z. B. Nomads Startforschung), einmal pro Force.
  -- Je Stufe eine Liste: das erste, was es gibt, zählt. "class:<klasse>" = zufälliger Generator-Entwurf dieser
  -- Klasse (scripts/ship-designs.lua), sonst die festen Platzhalter.
  TIERS = {{"class:scout", "scout"}, {"class:corvette", "raider"}, {"class:frigate", "breaker"},
    {"class:destroyer", "warship"}, {"class:cruiser", "warship"},
    -- Late Game (User 2026-12-07: „late game sollen die Schiffe größer sein“): Schlachtschiff und Dreadnought
    {"class:battleship", "class:cruiser", "warship"}, {"class:dreadnought", "class:battleship", "class:cruiser", "warship"}},
  -- Klassen der Generator-Schiffe, klein → groß (Index = Stufe in TIERS)
  CLASSES = {"scout", "corvette", "frigate", "destroyer", "cruiser", "battleship", "dreadnought"},
  CLASS_INDEX = {scout = 1, corvette = 2, frigate = 3, destroyer = 4, cruiser = 5, battleship = 6, dreadnought = 7},
  TIER_STEP_EVERY = 4,
  TRIGGERS = require("scripts.triggers"),

  -- Schiffskampf: alle FIRE_TICKS feuert jedes Geschuetz eine Salve (verbraucht 1 Munition beim Spieler,
  -- die Hive hat unbegrenzt). Geschosse kommen von oben, START_DISTANCE Felder ueber dem Ziel-Schiff.
  FIRE_TICKS = 60,
  START_DISTANCE = 30,
  -- Länge der Mündungsspur je Schuss (Felder ab Turm, combat trace).
  TRACE_REACH = 6, TRACE_REACH_ENEMY = 14,
  -- Gatling: Anteil der Kugeln, die auf ein Geschuetz/einen Hangar zielen (Rest: irgendein Gebaeude),
  -- Streuung um den Zielpunkt (Felder), zusaetzliche Startentfernung fuer zeitversetzte Ankunft (Dauerfeuer).
  MILITARY_CHANCE = 0.4,
  SPREAD = 4.2,  -- 2026-12-05 (User: „alle eine größere Streuung“): 1,5 → 2,5; „noch zu genau“: → 3,5; 2026-12-10 → 4,2
  STAGGER = 25,
  SHOT_SPEED = 1.2,
  -- Treffsicherheit im All (User, 2026-12-03: „nicht 100 % treffsicher, nur etwa 70 %“), beide Seiten:
  -- Einzelgeschosse (Raketen, Kanonen, Laser/Plasma/Tesla) und Railgun gehen mit 1 − HIT_CHANCE daneben, MISS_DISTANCE
  -- Felder neben das Ziel (ins Leere oder auf ein anderes Gebäude). Streufeuer und Mörser streuen ohnehin.
  -- 2026-12-05 (User: „alle eine größere Streuung“): 0,7 → 0,6; Laser jetzt auch, aber genauer (LASER_HIT_CHANCE).
  -- 2026-12-05 (User: „mit weniger genau meinte ich nicht, dass Schüsse einfach nicht treffen, sondern dass sie nicht
  -- genau sind“): keine feste Fehlschuss-Chance mehr (1 = aus), nur noch Zielungenauigkeit (AIM_WOBBLE).
  HIT_CHANCE = 1,
  LASER_HIT_CHANCE = 1,
  -- Zielungenauigkeit (User, 2026-12-05: „Schiffskampf noch zu genau“): jeder Schuss zielt um den Zielpunkt herum,
  -- Abstand normalverteilt (Rayleigh) mit Streumaß AIM_WOBBLE Felder: die meisten nah dran, wenige weit daneben
  -- (~ 2,5 × AIM_WOBBLE höchstens). Liegt der Punkt nicht mehr auf dem Gebäude, fliegt der Schuss frei weiter und
  -- trifft, was im Weg steht (oder nichts). Gilt auch für Schusslinien und Railgun (quer zur Schussrichtung).
  AIM_WOBBLE = 2.4,  -- User 2026-12-10: „Linien so lassen, Schüsse ungenauer“ (vorher 1,6)
  AIM_WOBBLE_LASER = 1.3,  -- vorher 0,9
  -- Tesla-Kettenblitz: Schaden am Ziel, Sprünge auf weitere Gebäude (Anzahl, Schaden, Reichweite), Strahl-Dauer
  -- speed: Tesla-Kugel fliegt (User 2026-12-09), langsamer als Laser, damit man sie sieht
  TESLA = {damage = 120, bounces = 3, bounce_damage = 35, jump = 8, duration = 40, stun = 240, speed = 0.7, travel = 6},
  -- Waffen-Rollen (scripts/combat.lua): Punktabwehr je Gatling (Chance, höchstens), Flak je Schrot-Turm gegen
  -- Enterdrohnen (Enterkapseln × flak_pods), Kanonen-Durchschlag (Schaden, Reichweite hinter dem Ziel),
  -- Raketen-Fläche (prototypes/projectiles.lua), Plasma zieht plasma_shield-mal so viel Schildenergie ab.
  -- Enterkapseln der Gegner (User 2026-12-06: „Landen die Gegner auch in Landekapseln? Sollen außerhalb des Schiffs
  -- landen, außer Late-Game-Gegner“): per Einheiten je Kapsel, Landung am Rand des Schiffs (edge Felder bis zum
  -- leeren Raum, Seite zum Angreifer); ab Fortschritt deep_tier des Opfers überall (auch am Hub).
  ENEMY_POD = {per = 4, edge = 3, deep_tier = 6},
  WEAPONS = {pd_per = 0.06, pd_max = 0.5, flak_per = 0.12, flak_max = 0.7, flak_pods = 0.5,
    pierce_damage = 400, pierce_reach = 4, plasma_shield = 3,
    -- Scharfschütze (Takt, Schaden Stufe 1; +50 % je Stufe), Artillerie (Takt, Streuung, Tempo der Granate),
    -- Dauerstrahl (Treffer, Abstand in Ticks, Schaden je Treffer, ×beam_hub gegen Hubs), Thermo (Treffer, Brand)
    sniper_every = 360, sniper_damage = 600,
    artillery_every = 600, artillery_spread = 4.5, artillery_speed = 1,
    beam_hits = 6, beam_gap = 20, beam_damage = 45, beam_hub = 2,
    thermal_damage = 120, burn_ticks = 5, burn_radius = 2.5, burn_damage = 25,
    -- Puls-Laser: Schüsse je Salve, Abstand (Ticks); Schaden je Schuss in prototypes/projectiles.lua (nh-pulse-bolt 50)
    pulse_shots = 3, pulse_gap = 6,
    -- Raketensalve (User 2026-12-06: „bei Raketen soll man merken, dass Raketen da sind“): Raketen je Turm und Salve
    -- (je mit 1/burst des Salvenschadens, prototypes/projectiles.lua nh-burst-*), Abstand in Ticks
    rocket_burst = 4, rocket_gap = 6,
    -- Flammenwerfer (Feuerschiffe, „viel Feuer“): Treffer im Umkreis, Brände (Anzahl, Sekunden Nachbrennen),
    -- Flüssigkeit je Salve (Spieler), Abstand des Bodenfeuers
    flame_damage = 70, flame_radius = 3, flame_fires = 5, flame_burn = 6, flame_fluid = 20,
    flame_speed = 0.6},  -- Feuerball nh-fx-flame (Felder je Tick)
  MISS_DISTANCE = {4, 10},
  -- Munition -> Geschoss und Anzahl pro Salve.
  AMMO_SHOTS = {
    ["firearm-magazine"] = {projectile = "nh-shot-firearm", count = 10, spray = true},
    ["piercing-rounds-magazine"] = {projectile = "nh-shot-piercing", count = 10, spray = true},
    ["uranium-rounds-magazine"] = {projectile = "nh-shot-uranium", count = 10, spray = true},
    ["rocket"] = {projectile = "rocket", count = 1},
    ["explosive-rocket"] = {projectile = "explosive-rocket", count = 1},
    ["nh-breaker-shell"] = {projectile = "nh-mortar-shell", count = 1, mortar = true},
    ["railgun-ammo"] = {count = 1, rail = true}
  },
  -- Munition anderer Mods nach Kategorie (sonst default): so schießen auch fremde Geschütze im Schiffskampf.
  AMMO_BY_CATEGORY = {
    bullet = {projectile = "nh-shot-piercing", count = 10, spray = true},
    ["shotgun-shell"] = {projectile = "nh-shot-piercing", count = 6, spray = true},
    rocket = {projectile = "rocket", count = 1},
    ["cannon-shell"] = {projectile = "cannon-projectile", count = 1},  -- echte Kanonengranate (sichtbar)
    railgun = {count = 1, rail = true},
    default = {projectile = "nh-shot-piercing", count = 5, spray = true}
  },
  -- Railgun: alle RAIL_EVERY Ticks ein Schuss (1 Munition), RAIL_DAMAGE an allem auf der Linie, zielt auf Markierung.
  RAIL_EVERY = 300,
  RAIL_DAMAGE = 1000,
  -- Durchschlag nimmt ab (User 2026-12-10: „Railgun mega OP, stark aber nicht so übertrieben“): jedes getroffene
  -- Gebäude schwächt den Schuss auf RAIL_FALLOFF, nach RAIL_MAX_HITS Gebäuden ist er verbraucht (vorher 1200 an
  -- allem auf der Linie, quer durchs Schiff 10–18k je Schuss; jetzt höchstens ~3,4k).
  RAIL_FALLOFF = 0.7,
  RAIL_MAX_HITS = 7,
  -- Abklingzeit je Munitionsart (Ticks) für beide Seiten (User, 2026-12-02). Salve = Takt / FIRE_TICKS Magazine,
  -- damit die Feuerkraft gleich bleibt. Laser/Mörser/Railgun: LASER_/MORTAR_/RAIL_EVERY.
  COOLDOWN = {bullet = 180, ["shotgun-shell"] = 180, rocket = 240, ["cannon-shell"] = 240, flame = 180, default = 180},
  -- Forschung, die das automatische Feuern der Spieler-Schiffe freischaltet (vorher nur per Klick in der Leiste).
  AUTO_TECH = "nh-auto-targeting",
  -- Auto-Feuer (scripts/auto-fire.lua, User 2026-12-10): Feuerart und Ziel je Kampflinie, Stufe = erforschte
  -- Feuerleitung (techs). mode_level/aim_level: ab welcher Stufe wählbar. aim_share = Anteil der Linien, die auf
  -- das Vorrang-Ziel gelegt werden (Rest wie bisher: Geschütze/Hub).
  AUTO_FIRE = {
    techs = {"nh-fire-control-1", "nh-fire-control-2", "nh-fire-control-3"},
    modes = {"auto", "off", "focus", "broadside", "sweep", "zone", "mixed"},
    mode_level = {auto = 0, off = 0, focus = 0, broadside = 0, sweep = 1, zone = 2, mixed = 3},
    aims = {"any", "turrets", "shields", "power", "barracks", "hub"},
    aim_level = {any = 0, turrets = 1, shields = 1, power = 2, barracks = 2, hub = 3},
    aim_share = 0.75,
  },
  -- Tempo des Schiffskampfs: alle Abklingzeiten × COMBAT_PACE bei gleicher Salvengröße (2 = Kämpfe doppelt so lang).
  COMBAT_PACE = 2,
  -- Munitionskosten im Schiffskampf (User 2026-12-10: „extreme Munitionskosten, halbieren“): Magazine, Granaten,
  -- Raketen und Flammenwerfer-Flüssigkeit der Spieler × COMBAT_AMMO_COST (Bruchteile per Zufall gerundet).
  COMBAT_AMMO_COST = 0.5,  -- Rückfall; es gilt die Einstellung nh-combat-ammo-cost (Prozent), s. config.ammo_cost()
  -- Richtung, aus der jedes Schiff im Schiffskampf beschossen wird ("north" = von vorne; nil = zufällig je Kampf).
  FIGHT_SIDE = "north",
  -- Lasertuerme: alle LASER_EVERY Ticks eine Salve aus LASER_SHOTS Blitzen, kostet LASER_ENERGY Joule
  -- aus dem Speicher des Turms (Hive: frei). Mit dem Zielwerkzeug markierte Ziele haben Vorrang.
  LASER_EVERY = 180,
  LASER_SHOTS = 3,
  LASER_ENERGY = 500000,
  LASER_SPEED = 1.5,
  -- Munition der Hive nach Munitionsart.
  HIVE_AMMO = {bullet = "firearm-magazine", rocket = "rocket", ["nh-mortar"] = "nh-breaker-shell", railgun = "railgun-ammo",
    ["cannon-shell"] = "cannon-shell", ["shotgun-shell"] = "shotgun-shell"},  -- Kanonen-/Schrot-Türme aus Mods

  -- Schilde: SHIELD_JOULES Energie je abgefangenem Schadenspunkt, Speicher je Generator SHIELD_CAP (+25 % je
  -- Stufe Schildkapazitaet), Radius SHIELD_RADIUS (+2 je Stufe Schildreichweite). Ausgefallener Schild startet
  -- wieder ab SHIELD_RESTART seines Speichers.
  -- Schildblase: Geschosse ohne festes Ziel (Streufeuer, Fehlschüsse) kosten den Schild nur diesen Anteil
  SHIELD_LOOSE_SHARE = 0.35,
  SHIELD_JOULES = 2500,  -- vorher 5000 (User, 2026-12-04: „Schilde fallen zu schnell“) → halten doppelt so viel aus
  SHIELD_CAP = 20000000,
  SHIELD_RADIUS = 12,
  SHIELD_RESTART = 0.2,  -- User 2026-12-10: „popt wieder auf nach über 20 % Ladung“
  -- Nachladen eines Generators aus Schild-Akku/-Kondensator: höchstens dieser Anteil seines Speichers je Sekunde
  -- (User 2026-12-10: „Generatoren verlieren keine Ladung“ – vorher füllten die Akkus jeden Generator jede Sekunde
  -- ganz auf). 0,02 = leer → voll in 50 s, Neustart (20 %) nach 10 s; deckt bei 20 MJ ~160 Schaden/s.
  SHIELD_REFILL = 0.02,
  SHIELD_REFILL_IDLE = 5,  -- außerhalb des Kampfs × 5 (10 % je Sekunde)
  -- Überlast (User, 2026-12-03: „zu viel Schaden auf einmal → Schild geht für eine Weile down“): jeder Treffer heizt
  -- den Generator um die abgefangene Energie auf, je Sekunde kühlt er um cool × Speicher ab. Über limit × Speicher
  -- bricht der Schild für down Sekunden zusammen (Speicher bleibt), danach wieder an (mit SHIELD_RESTART-Regel).
  -- Qualität unserer Gebäude (User, 2026-12-03): +30 % je Stufe wie im Grundspiel (legendär = Stufe 5 → ×2,5).
  -- Schildgenerator: Speicher × und +1 Feld Radius je Stufe; Geschütze im Schiffskampf: Geschosse je Salve ×
  -- (ohne Mehrverbrauch); Satelliten-Silo: Treibstoff −8 % je Stufe; Satellit: Reise schneller, schwerer abzuschießen.
  QUALITY_BONUS = 0.3,
  SHIELD_OVERLOAD = {limit = 0.6, cool = 0.12, down = 15,  -- Ausfallzeit in s; Forschung nh-shield-reboot-1..10 je −down_step bis down_min
    -- (User, 2026-12-05: „am Anfang 15 s, am Schluss 5 s, 10 Upgrade-Forschungen“). Hive: 3 Stufen je Schildregeneration.
    down_step = 1, down_min = 5, down_levels = 10,
    -- Kettenreaktion bremsen (User 2026-12-10): Nachbarn eines gekippten Generators heizen sich time s lang nur × heat auf
    relief = {time = 2.5, heat = 0.4},
    -- Qualität des Generators (User 2026-12-06): je Stufe Grenze × (1 + quality_limit), Ausfall −1 s bis quality_min
    quality_limit = 0.1, quality_min = 3,
    -- Viele Generatoren (User, 2026-12-05: „je mehr Generatoren, desto weniger Kurzschluss-Schaden verträgt der
    -- einzelne“): Grenze × ref / Anzahl auf dem Schiff (bis ref volle Grenze), höchstens bis min_factor herunter.
    -- Forschung „Schildverbund“ (nh-shield-grid-1..3) bzw. Hive-Entwicklung „Schildverbund“ (User: „erhöhbar mit
    -- Forschung, für Hive und mich“): je Stufe grid_ref Generatoren mehr ohne Abzug und grid_min mehr Untergrenze.
    ref = 4, min_factor = 0.3, grid_ref = 2, grid_min = 0.1},

  -- Mauerbrecher-Moerser: alle MORTAR_EVERY Ticks eine Granate (1 Munition), zielt auf eine Mauer des Gegners
  -- (sonst irgendein Ziel), schlaegt bis MORTAR_SPREAD Felder daneben ein. Schaden im Radius: Mauern/Tore viel.
  MORTAR_EVERY = 240,
  MORTAR_SPREAD = 5,
  MORTAR_RADIUS = 3,
  MORTAR_WALL_DAMAGE = 300,
  MORTAR_OTHER_DAMAGE = 30,
  MORTAR_SPEED = 0.6,

  -- Enterer: Drohnen erscheinen so weit ausserhalb des Spielerschiffs, Angriffsradius um den Hub.
  DRONE_DISTANCE = 25,
  -- Fraktions-Brut (combat.brood): alle `every` Ticks landen bis zu `wave` Einheiten auf dem Gegner-Schiff,
  -- `per_nest` je lebendem Nest/Fabrik des Fraktions-Schiffs (dazu, was an dessen Deck schon gespawnt ist).
  FACTION_BROOD = {every = 10 * 60, wave = 12, per_nest = 2},
  -- Bedrohung (scripts/menace.lua, User 2026-12-06): Punkte aus Trigger-Forschungen (je `trigger`) und verbrauchten
  -- Hive-Paketen (je `packs` einer), Stufe 0..max. Wirkung je `*_every` Stufen eine Stufe mehr:
  -- Hive-Angriffe +1 Schiffsklasse, Hive-Orte +1 Stärke, ERM-Stufe +1, Einheiten-Band +1, Brut je Nest +1,
  -- Festung eine Missions-Stufe früher; Entwicklung skill_speed schneller je Stufe, Welle +wave_per, ERM-Geschütze
  -- +gun_power Feuerkraft je Stufe.
  -- Bedrohung (User 2026-12-11: „anpassen, wie viel es braucht, dass der Hive auflevelt, passend zu den Packs, am Anfang
  -- weniger pro Stufe als am Schluss“): 18 Trigger-Forschungen × trigger = 6 Stufen, Hive-Pakete 6 Stufen über
  -- pack_steps (verbrauchte Pakete insgesamt; alle Forschungen zusammen ≈ 121 000, Abstände 10k → 33k wachsend,
  -- Anfang ruhiger: Fortschritt 3 ≈ Stufe 3, Fortschritt 4 ≈ 6).
  MENACE = {trigger = 1 / 3, pack_steps = {10000, 24000, 40000, 58000, 82000, 115000}, max = 12, hive_tier_every = 3, skill_speed = 0.04, site_every = 4,
    erm_level_every = 3, band_every = 4, brood_every = 4, wave_per = 1, gun_power = 0.06, fortress_every = 4},
  -- Qualität bei Fraktions-Gebäuden (hive-ships.build): Chance je Geschütz/Nest = base + per_tier × Stufe (0–8),
  -- Qualität dann wie bei Hive-Waffen (config.hive_weapon_quality) – auf Stufe 8 etwa jedes dritte.
  FACTION_QUALITY = {base = 0.04, per_tier = 0.035},
  -- Zusätzliche ERM-Stufe der Gebäude großer Fraktions-Schiffe (mehr Leben; Kampftest 2026-12-07)
  FACTION_SHIP_LEVEL = {frigate = 2, destroyer = 2, cruiser = 1, battleship = 3, dreadnought = 2},
  -- Hive-Schiffe (User 2026-12-07): jedes Gebäude auf einer Hive-Plattform mit `chance` in Qualität; Schiffsklasse bis
  -- `low_until` (Späher–Zerstörer) nur `low`, darüber gleich wahrscheinlich jede aus `high`.
  HIVE_SHIP_QUALITY = {chance = 0.1, low_until = 4, low = {"uncommon", "rare"},
    high = {"uncommon", "rare", "epic", "legendary"}},
  ATTACK_RADIUS = 100,

  -- Bewegung im All (Felder pro Tick, Halteabstand vor dem Ziel, Suchradius).
  DRONE_STEP = 0.1,
  SOLDIER_STEP = 0.05,
  DRONE_STOP = 12,
  SOLDIER_STOP = 10,
  MOVER_SEARCH = 100,

  -- Vorwarnung vor automatischen Kaempfen; Sichtweite der Anheftung unter der Minikarte (Felder).
  WARNING_TICKS = 10 * 60,
  PIN_DISTANCE = 40,
  -- Schiffskampf verfeinert (2026-12-01):
  -- Spielerschiff ohne Geschütze (Munitions-/Lasertürme): Hive hört auf, nimmt PLUNDER_SHARE jeder Sorte aus dem
  -- Hub, holt ihre Enterer zurück und zieht ab (Stationen bleiben, greifen diese Force PLUNDER_SPARE Ticks nicht an).
  PLUNDER_SHARE = 0.2,
  PLUNDER_SPARE = 10 * 60 * 60,
  -- Zähigkeit der Hive-Hubs je Klasse: Schaden am Hub wird durch diesen Wert geteilt (Hub-Prototyp hat 5000 Leben).
  -- Hub-Leben ×5 (data-updates.lua). Hive-Hubs bekommen im Kampf doppelten Schaden (User, 2026-12-04: „doppelt, nicht
  -- 5x“) – sie halten also 2,5-mal so lange wie vor der Änderung.
  HUB_HP_MULT = 5,
  HIVE_HUB_DAMAGE = 2,
  -- KI-Hubs nehmen erst Schaden, wenn höchstens dieser Anteil ihrer Schildgeneratoren aktiv ist; darunter linear bis
  -- vollen Schaden bei 0 % (User 2026-12-08: „Hub erst bei 50 % Schildstärke Leben verlieren“, spannender als 1−Anteil)
  -- Wehrlos (keine Geschütze mehr auf dem Schiff): keine Sperre, voller Schaden (combat.hub_damage_share)
  HUB_SHIELD_GATE = 0.5,
  -- Notprotokoll (scripts/emergency.lua, User 2026-12-08: „mehr Varianten, z. B. Lösegeld zahlen, um zu fliehen“; dann
  -- „erst unter 30 % Hub-Leben, Verstärkung bei 60 %, nur 1 Event je Schiff, 65 % Chance“): je Schiff mit `chance` ein
  -- Ereignis (Gewichte), ausgelöst unter `at` Hub-Leben (eigene Schwelle je Variante). Passt die Variante dann nicht
  -- (Flucht/Lösegeld/Kapitulation/Notruf nur einzeln bzw. letztes Schiff, Stationen fliehen nicht), eine passende.
  -- Zerstörte Schiffe explodieren (scripts/ship-death.lua, User 2026-12-08): Kettenexplosion vom Hub nach außen über
  -- seconds, alle every Ticks ein Ring, je Schritt höchstens booms eigene Explosionen (Leistung), final Knalle am Hub,
  -- linger Ticks später ist die Plattform weg. Einstellung nh-ship-explosions.
  -- Verfolgung (scripts/pursuit.lua, User 2026-12-08): flieht ein Spielerschiff aus dem Kampf, folgt der Angreifer mit
  -- chance (Amok rage_chance, Kopfgeldjäger bounty_chance), taucht delay s nach der Ankunft am neuen Ort auf, bleibt
  -- dort mindestens stay min; ist das Schiff give_up min unterwegs, verliert er die Spur. Einstellung nh-pursuit.
  PURSUIT = {chance = 0.5, rage_chance = 0.9, bounty_chance = 0.8, delay = {20, 45}, stay = 10, give_up = 15},
  SHIP_DEATH = {seconds = 4, every = 6, booms = 10, final = 8, linger = 90},
  EMERGENCY = {
    chance = 0.65,
    at = 0.3,
    weights = {recharge = 3, boarding = 3, escape = 3, ransom = 3, reinforce = 2, berserk = 3, surrender = 2},
    recharge = {share = 0.75, at = 0.6},                              -- Schilde sofort wieder an, mindestens 75 % geladen
    boarding = {drones = 6, soldiers = 6, per_class = 2, at = 0.6},   -- Soldaten + per_class je Klassenstufe
    escape = {seconds = 40},                                -- weg nach n s (ohne Beute), außer Hub fällt / Triebwerke zerstört
    ransom = {seconds = 30, loot = 1.5},                    -- Angebot Beute × loot für freien Abzug; ablehnen = Letztes Gefecht
    -- nur noch per Remote emergency("scuttle") (User 2026-12-17: „komisch, dass sich Schiffe selbst zerstören“)
    scuttle = {seconds = 25, hits = 14, damage = 400},      -- nicht rechtzeitig besiegt: Druckwelle, keine Beute, kein Wrack
    reinforce = {seconds = 45, down = 2, at = 0.6},                   -- Notruf: Schiff 2 Klassen kleiner kommt nach n s
    berserk = {seconds = 40, mult = 0.6},                   -- Letztes Gefecht: Nachladen × mult
    surrender = {loot = 1.5},                               -- Kapitulation: Sieg, Beute × loot, Wrack sicher
  },
  -- Zähigkeit je Klasse aus (User, 2026-12-04: „Schiffskampf zu langsam – Hive-Schiffe nur 2,5× Leben, wir machen
  -- normalen Schaden“): vorher scout 1 … cruiser 4, ein Kreuzer hielt damit effektiv 10×. Jetzt alle 2,5×
  -- (HUB_HP_MULT / HIVE_HUB_DAMAGE); nur die Hive-Entwicklung „Panzerung“ (skills.hub_armor) wirkt noch.
  HUB_TOUGHNESS = {},
  -- Hive-Schilde: Generatoren der Hive laden ohne Akkus HIVE_SHIELD_REGEN J/s, solange sie Strom haben.
  HIVE_SHIELD_REGEN = 1000000,
  -- Schilde am Boden (Spieler-Generatoren, ohne Schild-Akkus): J/s je Generator, solange er Strom hat
  SHIELD_GROUND_REGEN = 1000000,
  -- Hive-Kraftwerke am Boden: Leistung je Kern × HIVE_GROUND_POWER (Basen haben viel mehr Strom-Geschütze als Schiffe)
  HIVE_GROUND_POWER = 10,
  -- Hive-Schiffe mit Schild-Akkus (User 2026-12-09: „Treffer leeren den Schildstromspeicher, bis er verbraucht ist“):
  -- Generatoren zahlen aus den Akkus (wie beim Spieler), Akkus starten voll und laden je Sekunde nur so viel nach
  -- (× Hive-Entwicklung Schildregeneration). HIVE_SHIELD_REGEN gilt nur noch für Schiffe ohne Akkus.
  -- Nutzbar nur HIVE_SHIELD_STORE der Akku-Größe (volle 50/500 MJ hielten bei 2500 J je Schadenspunkt ~500 000 Schaden
  -- je Kreuzer; gemessen zog ein Dreadnought ~500 Schaden/s ab). Im Kampf kein Nachladen der Akkus, danach Stromnetz.
  -- 2026-12-10: 0,1 → 0,04, seit der Generator 1 Akku je Generator setzt (Speicher Kreuzer ~1060 → ~2550 MJ); so bleibt
  -- die Reserve von Zerstörer/Kreuzer gleich (~100 MJ), kleine Schiffe haben erstmals eine.
  HIVE_SHIELD_STORE = 0.04,
  -- Schild-Versorgung (User 2026-12-10: „mindestens so viele Akkus wie Generatoren, damit es 100 % effizient läuft;
  -- Kondensatoren 3 Generatoren“): Wirkungsgrad = Summe der Werte je Akku / Schildgeneratoren (höchstens 1). Darunter
  -- kommt nur dieser Anteil der Akku-Energie in den Generatoren an, der Rest ist Verlust. ai: auch für Hive/Zivil
  -- (der Generator setzt seit 2026-12-10 genug Akkus/Kondensatoren: shipgen.ensure_shield_supply).
  SHIELD_SUPPLY = {["nh-shield-battery"] = 1, ["nh-shield-capacitor"] = 3, ai = true},
  -- Fraktions-Abwehr im Schiffskampf (User 2026-12-10: „Schilde für Fraktionen, Protoss-Schilde gehen im All nicht“):
  -- Protoss-Gebäude der Liste sind Schild-Emitter (ohne Strom/Akkus, laden sich selbst um regen W; Speicher cap ×
  -- Schildspeicher, Radius + radius); Zerg-Gebäude heilen im Kampf zerg_heal × max. Leben je Sekunde. Die Rote Armee
  -- hat echte Schildgeneratoren (Generator factiongen). Gebäude erkannt am Namen "<prefix><art>--<stufe>".
  -- Enterer: je stehende Hive-Kaserne auf dem angreifenden Schiff so viele Soldaten mehr je Enter-Welle
  -- (User 2026-12-10, Kasernen setzt der Generator nach Klasse und Rolle).
  BOARDING_PER_BARRACKS = 1,
  -- Verhalten je Rolle der Hive-Schiffe (User 2026-12-10: „Thematisierung: Verhalten je Rolle“): tactics = Gewichte
  -- der Feuer-Taktik (scripts/lanes.lua), aim = bevorzugte Ziele mit Anteil aim_share (turrets = Geschütze, shields =
  -- Schildgeneratoren und Mauern, power = Akkus/Kraftwerk, hub = Hub), shield_charge = W, mit denen die Schild-Akkus
  -- im Kampf nachladen (sonst HIVE_SHIELD_CHARGE = 0). Verband: Rolle des Flaggschiffs.
  ROLE_BEHAVIOR = {
    jaeger = {tactics = {broadside = 3, pincer = 2, mixed = 1}, aim = "turrets", aim_share = 0.85},
    belagerer = {tactics = {focus = 3, front = 2}, aim = "shields", aim_share = 0.6},
    traeger = {tactics = {mixed = 2, pincer = 2}, aim = "power", aim_share = 0.5},
    festung = {tactics = {front = 3, focus = 1}, aim = "turrets", aim_share = 0.7, shield_charge = 500000},
    laser = {tactics = {broadside = 2, mixed = 1}, aim = "shields", aim_share = 0.5},
    railgun = {tactics = {focus = 3, front = 1}, aim = "hub", aim_share = 0.5},
  },
  FACTION_DEFENSE = {
    toss_prefix = "enemy_erm_toss--",
    toss = {pylon = {cap = 1, radius = 0, regen = 150000}, shield_battery = {cap = 2, radius = 6, regen = 300000},
      nexus = {cap = 3, radius = 10, regen = 600000}},
    zerg_prefix = "enemy_erm_zerg--", zerg_heal = 0.01,
  },
  -- Nachladen im Kampf (User 2026-12-10: „nur so viel, wie der Spieler überschüssigen Strom hat, aber mit Obergrenze,
  -- die mit Akkus und Kondensatoren steigt, bis zu einem Höchstwert; Forschung erhöht langsam“): Schild-Akkus der
  -- Spieler laden im Kampf (wie immer nur aus Überschuss) höchstens rate[name] W je Akku zusammen, nie mehr als max W
  -- je Schiff. Forschung nh-shield-charge-1..levels: je Stufe rate × (1 + rate_step), max + max_step.
  -- 2500 J = 1 Schadenspunkt → 0,05 MW = 20 Schaden/s. Außerhalb des Kampfs laden sie normal (2 / 10 MW).
  SHIELD_FIGHT_CHARGE = {rate = {["nh-shield-battery"] = 50000, ["nh-shield-capacitor"] = 150000}, max = 1000000,
    levels = 5, rate_step = 0.2, max_step = 500000},
  HIVE_SHIELD_CHARGE = {["nh-shield-battery"] = 0, ["nh-shield-capacitor"] = 0},
  -- Schilde überladen (User, 2026-12-05: „Knopf Schilde überladen, eigene Schilde anklicken, ein paar Sekunden
  -- überladen“): time Sekunden lang kostet jeder abgefangene Schadenspunkt nur cost × Energie und es gibt keine
  -- Überlast; startet einen überlasteten Schild sofort neu. Danach cooldown Sekunden Pause je Generator.
  SHIELD_OVERCHARGE = {time = 6, cooldown = 40, cost = 0.35},
  -- Schwere Hive-Schüsse (Railgun, Kanone, Mörser) kündigen sich warn Sekunden vorher mit einer blinkenden roten
  -- Linie an (User: Vorschlag 3 „Ankündigen, dann reagieren“).
  HEAVY_WARN = 4,
  -- Welche Kanonen warnen (User 2026-12-10: „für leichte Kanonen keine Warnungen, nur für echt große“). Railgun und
  -- Mörser warnen immer; leichte/Doppel-Kanone (w93-lcannon/-dcannon) nicht.
  HEAVY_WARN_CANNONS = {["w93-hcannon-turret"] = true, ["w93-hcannon-turret2"] = true,
    ["erm_terran--siege-tank-turret"] = true},
  -- Deckkraft der Schildblasen im Kampf (0–1; User 2026-12-06: „durchsichtiger, man erkennt darunter wenig“)
  SHIELD_BUBBLE_ALPHA = 0.3,
  -- Schildbrecher (User 2026-12-06: „Tesla großer, Laser kleiner Bonus gegen Schilde, vielleicht noch mehr Waffen“):
  -- je Schadensart zieht ein Schadenspunkt so viel-mal Schildenergie ab. Plasma = WEAPONS.plasma_shield.
  SHIELD_BREAK = {["nh-plasma"] = 3, electric = 2.5, laser = 1.4, fire = 1.2},
  -- Hive-Entwicklung (scripts/hive-skills.lua): erste Stufe nach `first`, dann alle `every` Minuten (Häufigkeit und
  -- Zeitraffer gelten); jedes verlorene Hive-Schiff bringt die nächste `defeat` Minuten näher. 27 Stufen ≈ 30 h.
  -- decode: Hive-Daten je Knoten, um ihn im Hive-Fenster sichtbar zu machen (Baum ist sonst verdeckt)
  HIVE_SKILLS = {first = {45, 75}, every = {55, 85}, defeat = 8, decode = 5,
    -- Waffenforschung der Hive (Schaden im Schiffskampf je Schadensart, 4 × 10 Stufen à +10 %, scripts/combat-bonus.lua):
    -- eigene Uhr in Minuten (User 2026-12-10: „4–5 h pro Stufe“, Bedrohung beschleunigt); catch_up: Gewicht
    -- +catch_up je 1,0 Rückstand zu den Spielern.
    arms = {first = {240, 300}, every = {240, 300}, catch_up = 3}},
  -- Zielwerkzeug: Raketen/Kanonen nehmen markierte Ziele immer zuerst, Streufeuer zu diesem Anteil.
  AIM_SPRAY = 0.3,

  -- Landesperrzone um eine Hive-Basis: weitestes Gebäude + NO_LAND_MARGIN Felder (nur weiche Landungen).
  NO_LAND_MARGIN = 30,

  -- Hive-Orte (nh-hive-<planet>): Art der Wachstation im Orbit und der Basis am Boden.
  -- Je Art eine Liste: die erste vorhandene zählt (Generator-Klasse, sonst Platzhalter).
  SITES = {
    nauvis   = {station = {"class:corvette", "scout"}, base = {"raider"}, tier_bonus = 0},
    vulcanus = {station = {"class:frigate", "raider"}, base = {"warship"}, tier_bonus = 1},
    gleba    = {station = {"class:destroyer", "raider"}, base = {"class:destroyer", "warship"}, tier_bonus = 1,
                prod_bonus = 0},
    fulgora  = {station = {"class:destroyer", "warship"}, base = {"warship"}, tier_bonus = 2},
    aquilo   = {station = {"class:cruiser", "warship"}, base = {"warship"}, tier_bonus = 3},
    prime    = {station = {"class:cruiser", "warship"}, base = {"class:cruiser", "warship"}, tier_bonus = 4,
                prod_bonus = 3},
    default  = {station = {"raider"}, base = {"warship"}, tier_bonus = 1}
  },
  -- Hives, die Schiffe bauen, vom schwaechsten zum staerksten (tier_bonus in SITES: Stufen extra je Hive).
  HIVE_ORDER = {"nauvis", "vulcanus", "gleba", "fulgora", "aquilo", "prime"},
  -- Eigene Fertigung der Hives (Minuten, Zeitraffer gilt): erste nach `first`, Bauzeit `prep`, danach Pause `pause`.
  -- `faster`: je Stufe tier_bonus des Hives 10 % kuerzere Pausen. `age_step`: alle 3 h aktiv +1 Stufe.
  IDLE = {first = {20, 40}, prep = {15, 25}, pause = {25, 40}, faster = 0.1, age_step = 3 * 60 * 60 * 60,
    age_max = 3},  -- höchstens +3 Stufen durch das Alter (sonst nach einem Tag nur noch Riesenschiffe),
  -- Eigene Truppen des Spielers (scripts/allies.lua): Einheiten je Kaserne (am Boden aktiv, im All Besatzung)
  -- und je Force, Wachradius um die Kaserne, ab dieser Entfernung (Felder) geht eine Einheit ohne Feind heim.
  -- capacity/capacity_step: Kaserne 25, +5 je Stufe nh-ally-capacity-n; airport: Flugzeuge je Flughafen (+airport_step je Stufe
  -- nh-ally-airport-slots-1..airport_levels; User 2026-12-05: höchstens 25).
  -- Schiffsstatus-Sender (scripts/ship-status.lua): virtuelle Signale je Zustand. Symbole statt Buchstaben (User:
  -- „gibt es diese Buchstaben nicht schon mit Bedeutung?“ – Buchstaben sind Standard vieler Gebäude, z. B. A Akku,
  -- L/T/C Bahnhof, X/Y/Z/T Roboterhangar).
  SHIP_STATUS = {signals = {L = "signal-map-marker", S = "signal-star", K = "signal-weapon", E = "signal-skull",
    B = "signal-alarm"}},
  ALLIES = {capacity = 25, capacity_step = 5, airport = 1, airport_step = 4, airport_levels = 6, per_force = 450, guard = 80, home_radius = 12, recall = 150,
    -- Gelandete Truppen ohne Befehl (User 2026-12-17: „wenn etwas in der Nähe ist sofort angreifen, sonst bewachen“):
    -- greifen das nächste Feindziel bis `range` Felder um sich an, höchstens `leash` Felder von der Landestelle weg
    strike = {range = 120, push = 200, biters = 80, leash = 350},  -- push: nach einem Kampf weiter suchen; Beißer und Nester nur bis `biters`
    -- Ausfall beim Entern (scripts/allies.lua): Feind-Einheit bis `range` Felder → Besatzung steigt aus; `calm` s
    -- ohne Feind → wieder einsteigen.
    sortie = {range = 80, calm = 5},
    -- Enterkapseln (User 2026-12-06): je Schiff count Abwurfstationen (+count_step je Stufe nh-ally-pod-count-n, bis 6),
    -- jede startet eine Kapsel und lädt cooldown s nach; Ladeplätze je Kapsel load (+load_step je nh-ally-pod-load-n);
    -- Platzbedarf je Truppenart (weight, sonst 1). Flugzeuge dürfen mit (nur beim Entern).
    pod = {count = 1, count_step = 1, count_levels = 5, cooldown = 60, load = 10, load_step = 5, load_levels = 5,
      weight = {vehicle = 4, air = 5}}},
  -- Einsatzzentrale (User 2026-12-14, scripts/command-center.lua): Truppenplätze capacity + capacity_step je Stufe
  -- nh-command-capacity-1..capacity_levels; pods Startrampen, jede lädt cooldown s nach; Treibstoff je Kapsel am
  -- eigenen Planeten fuel_near, sonst fuel_far; fetch_radius: Truppen in diesem Umkreis holbar; Ladung je Kapsel wie
  -- beim Schiff (ALLIES.pod). Notkapsel ohne Treibstoff/Zentrale kommt nach emergency s, kostenlos.
  COMMAND_CENTER = {capacity = 30, capacity_step = 10, capacity_levels = 3, pods = 3, cooldown = 60,
    fuel = "nh-pod-fuel", fuel_near = 1, fuel_far = 5, fetch_radius = 150, emergency = 180,
    zone = 60,          -- aufgezogene Landezone: höchstens so viele Felder zu jeder Seite
    local_radius = 60},  -- eigener Planet: ab so vielen Feldern gilt eine Landestelle als Einsatz
  -- Munition eigener Flugzeuge (User, 2026-12-04: „begrenzte Munition, zurück zum Nachladen“): MG-Schuss und Zweitwaffe
  -- je Kategorie; leer → zurück zum Flughafen, dort je Sekunde `mg_per_second` Magazine (10 Schuss) und
  -- `sec_per_second` Zweitwaffen-Munition aus dem Eingang des Flughafens.
  -- heal: Anteil der Lebenspunkte je Sekunde am Flughafen (User, 2026-12-05: „beim Nachladen heilen“)
  AIR_AMMO = {mg = 200, rocket = 12, flamethrower = 6, ["cannon-shell"] = 8, mg_per_second = 2, sec_per_second = 1,
    dock = 10, heal = 0.1},
  -- Abwehr der Hive-Basis am Boden: beobachtet Sperrzone + `watch` Felder; alle `every` Ticks eine Welle aus
  -- `wave` + `per_tier` * tier_bonus neuen Einheiten (x1,5 näher als Sperrzone + `close`), höchstens `max_units`.
  DEFENCE = {watch = 200, every = 60 * 60, wave = 4, per_tier = 2, close = 40, max_units = 120},  -- 2026-12-11: 80 → 120 (User: Truppenmax für alle Seiten höher)
  -- Boss-Abwehr der Mütter (User 2026-12-11: „haben die Hives genug Truppen?“ – Gleba schickte ~9 Einheiten je Minute,
  -- gegen 50 Panzer nie mehr als 16 zugleich): Wellen alle `every` Ticks, × wave_mult, höchstens max_units lebend,
  -- Kasernen im Ring und Fahrzeug-Wachen je Mutter. Stärke-Stufe mit Bedrohung (sites.bonus).
  MOTHER_DEFENCE = {every = 30 * 60, wave_mult = 3, max_units = {gleba = 150, prime = 375},  -- 2026-12-11: 100/250
    barracks = {gleba = 6, prime = 12}, garrison = {gleba = 8, prime = 16},
    -- Qualität aller Gebäude der Mutter-Basis (Liste = je Gebäude gewürfelt)
    quality = {gleba = {"normal", "uncommon"}, prime = {"rare", "epic"}},
    -- Ausfall: ab `min` feindlichen Truppen/Fahrzeugen im Umkreis Wellen × mult, `often`-mal so oft, Obergrenze × cap
    siege = {min = 12, mult = 2, often = 2, cap = 1.5}},
  -- Invasionen (scripts/invasions.lua): Vorlauf x prep_factor; jede `every_nth` eigene Fertigung eines Hives wird
  -- eine Invasion seines Planeten (ab `min_buildings` Gebaeuden der Force dort). Arten je tier_bonus des Hives.
  INVASION = {
    prep_factor = 1.5, every_nth = 3, min_buildings = 20,
    kinds = {[0] = {"pods"}, [1] = {"pods", "crash"}, [2] = {"pods", "crash", "landing"}},
    pods = 4, pods_per_tier = 2, pod_units = {4, 6}, pod_distance = {40, 70},
    -- Mengen wachsen durchs Spiel (User 2026-12-10: „viel mehr Einheiten, durchs Spiel wachsende Mengen“): Faktor
    -- 1 + per_tier × Fortschritt (0–8) + per_menace × Bedrohung (0–12), höchstens max. Wirkt auf Kapselzahl,
    -- Überlebende, Vorposten-Wellen und deren Obergrenze, Fahrzeuge (halb), Überfälle; Kapseln höchstens max_pods.
    scale = {per_tier = 0.35, per_menace = 0.1, max = 5, max_pods = 30},
    ship_distance = {40, 80},         -- Abstand des Landeplatzes zu deinen Gebaeuden (+ Schiffsgroesse)
    land_wait = 45 * 60,              -- bis das Schiff unten ist (T.H.U.D-Abstieg)
    survivors = 6, wave = 2, wave_every = 90 * 60, max_units = 60,  -- 2026-12-11: 40
    biters_fight = true,              -- Beißer und Hive bekämpfen sich (User)
    nest_alert = 60, nest_guard = 40, -- Trupp näher als nest_alert an einem Nest → Beißer im Umkreis nest_guard greifen an
    stuck_ticks = 20 * 60,            -- Trupp 20 s ohne Bewegung und ohne Kampf = festgefahren, neues Ziel
    squad = 3,                        -- Einheiten je Trupp, wenn sie sich neue Ziele suchen
    search = {16, 40, 120, 300, 1000, 3000, 10000},  -- Suchradien nach Zielen, nacheinander (klein = schnell)
    crash_loot = {{name = "nh-hive-core", count = 5}},
    landing_loot = {{name = "nh-hive-core", count = 12}}
  },
  -- Hive-Fahrzeuge (scripts/hive-vehicles.lua): Stärke-Bänder je tier_bonus (Anteil der nach Stärke sortierten
  -- Liste), Spinnen ab spider_min_bonus. Chance je Kapsel auf eine Fahrzeugkapsel, Fahrzeuge je Vorposten-Landung
  -- (zusätzlich), Chance je Vorposten-Welle, Wachen je Basis (+ tier_bonus), Abstand der Spinnen zum Ziel.
  -- Zerstörtrupp gegen Fernbeschuss (User, 2026-12-04: „Artillerie-Schiff mit Langstrecken-Artillerie → vom Außenposten
  -- oder Hive ein Zerstörtrupp, Flugzeug und alles, der den Angreifer angreift“): Hive-Gebäude getroffen von Artillerie
  -- oder aus mehr als `min_range` Feldern → Trupp aus der Basis/dem Vorposten gegen den Schützen. Je Oberfläche höchstens
  -- alle `cooldown` Ticks. Größe: Grundwert + je Stärke-Stufe (tier_bonus).
  COUNTER = {min_range = 60, cooldown = 3 * 60 * 60, soldiers = 4, soldiers_per_tier = 2, drones = 2, drones_per_tier = 1,
    vehicles = 1, vehicles_per_tier = 1, aircraft = 1, aircraft_per_two_tiers = 1, max_bonus = 4},
  VEHICLES = {
    bands = {[0] = {0, 0.4}, [1] = {0, 0.6}, [2] = {0.2, 0.85}, [3] = {0.4, 1}, [4] = {0.6, 1}},
    spider_min_bonus = 2,
    pod_chance = {[0] = 0.1, [1] = 0.2, [2] = 0.3, [3] = 0.4, [4] = 0.5},
    outpost = 1, wave_chance = 0.35, garrison = 2, spider_keep = 14,
    depot_every = 3 * 3600, depot_max = 3  -- Depot: alle 3 min ein Fahrzeug (Zeitraffer), höchstens 3 (+ Bonus/2) je Depot
  },
  -- Wachstum der Hive-Basen (scripts/hive-growth.lua), Minuten mit Zeitraffer: erstes Bauteil nach `first`, dann
  -- alle `every` (−10 % je tier_bonus); höchstens max + max_per_tier × tier_bonus Bauteile; Ring `step` weiter
  -- außen, wenn kein Platz; Bauteil nach `give_up` Ticks aufgeben; Drohnen im ersten Roboport.
  GROWTH = {first = 3 * 3600, every = 6 * 3600, max = 4, max_per_tier = 3, step = 8, give_up = 10 * 3600, bots = 20,
    assist = 90 * 60,
    -- Wiederaufbau zerstörter Gebäude (User, 2026-12-04: „der Hive repariert extrem schnell“): erst `delay` nach der
    -- Zerstörung, dann je Basis höchstens ein Gebäude alle `every` (Ticks, ohne Zeitraffer).
    -- cap (User 2026-12-05): eine Basis baut insgesamt höchstens cap × ihre Gebäude nach, dann gibt sie auf.
    rebuild = {delay = 120 * 60, every = 20 * 60, cap = 0.5},
    -- Reparaturtürme (Repair Turret) der Hive: Start-Pakete, im Gefecht alle `every` Ticks `refill` dazu, höchstens `max`.
    repair = {start = 10, refill = 2, every = 60 * 60, max = 10},
    -- Mütter/Kolonien wachsen ohne Ende (User, 2026-12-03): Abstand every × (1 + per_module × Bauteile), höchstens
    -- max_every (Ticks, Zeitraffer gilt), je Stärke-Stufe 5 % schneller.
    endless = {every = 10 * 3600, per_module = 0.06, max_every = 40 * 3600}},
  -- Mutter-Hives (User, 2026-11-29): nur diese beiden gibt es fest. Sie gründen Kolonien auf den übrigen
  -- Hive-Orten (nh-hive-<planet>, auch Nauvis). prod_bonus: Stufen extra für ihre Schiffe (sonst tier_bonus).
  MOTHERS = {"gleba", "prime"},
  -- Mütter wachen gestaffelt auf (User, 2026-12-01: „der Aquilo-Hive soll später aufwachen“, auch mit Nomad):
  -- Minuten nach der Entdeckung der Force, dazu eine Fortschrittsstufe (scripts/progress.lua: 6 = drei Planetenpakete).
  MOTHER_WAKE = {gleba = {after = 60, tier = 0}, prime = {after = 180, tier = 6}},
  -- Überfälle mit Zufallsbeute (User, 2026-12-01: „Invasionen am Anfang mit Zufallsbeute; die Beute höchstens so weit,
  -- wie man selbst geforscht hat, außer Seltenheit, die bis legendär“): kleine Kapsel-Trupps auf den Planeten mit den
  -- meisten Gebäuden, ab Spielbeginn (auch vor der Entdeckung) das ganze Spiel lang. Je Fortschrittsstufe
  -- (scripts/progress.lua) `pods_per_tier` Kapseln mehr. Beute: `loot_kinds` zufällige Gegenstände aus Rezepten, die die
  -- Force freigeschaltet hat (Gebäude 1–`building_max`, sonst bis `stack_part` eines Stapels), Qualität nach `quality`.
  -- Abstand (User: „gesunder Abstand, vielleicht ein paar Trigger-Techs“): regulär alle `every` Minuten, dazu nach
  -- `trigger_techs` (selbst erforscht) einer in `trigger_delay` Minuten – nie näher als `min_gap` am letzten.
  -- Themen (User: „möglichst viel Variation, themenbasiert“): je Überfall eines aus RAID_THEMES ab seiner Stufe.
  -- first_vanilla (User 2026-12-14): normaler Absturz-Start ohne Schiff → erster Überfall später, auch Auslöser-
  -- Forschungen ziehen ihn nicht davor; bei Fortschritt 0 dort keine mittleren Beißer (invasions.vanilla_start).
  EARLY_RAID = {first = {20, 30}, first_vanilla = {45, 60}, every = {45, 75}, min_gap = 20, trigger_delay = {3, 6},
    trigger_techs = {"military", "automation-2", "logistics-2", "oil-processing", "military-2", "advanced-circuit",
      "electric-energy-distribution-1", "military-3", "space-platform", "rocket-silo"},
    pods = {1, 2}, pods_per_tier = 0.5,  -- Einheiten je Kapsel: INVASION.scale
    min_buildings = 300,  -- User 2026-12-14: „20 ist ja nichts“ (600 verworfen) (Maschinen, Öfen, Bohrer, Geschütze …, keine Bänder)
    loot_kinds = {2, 3}, building_max = 6, stack_part = 0.25, theme_loot = 0.7,
    -- Qualität der Zufallsbeute ab Fortschrittsstufe from (User 2027-01-01, Meldung KirroYellow: am Anfang zu gut);
    -- gilt für alles über inv.early_loot: Überfälle, Flugzeug-Wracks, Funde, Zivilschiffe, Wanderer-Angebote
    quality = {
      {from = 0, {"normal", 75}, {"uncommon", 20}, {"rare", 5}},
      {from = 2, {"normal", 60}, {"uncommon", 25}, {"rare", 11}, {"epic", 4}},
      {from = 5, {"normal", 50}, {"uncommon", 25}, {"rare", 14}, {"epic", 8}, {"legendary", 3}}}},
  -- Abstürzende Hive-Flugzeuge (scripts/plane-crash.lua, User 2026-12-14). Minuten: first/every (Häufigkeit und Zeitraffer
  -- gelten), smoke, start.tell; Felder: distance (zur Figur bzw. zu Gebäuden), path/height (Flugbahn), enemy_gap (zu
  -- Beißernestern). flight = Ticks. transport/armed/core_chance/survivor_chance = Anteile; core_tier = ab Fortschritts-
  -- stufe, rolls = Beute-Würfe. Bewaffnung (User: „mit mehr Fortschritt plötzlich mal ein Raketenturm“): guns = Auswahl
  -- je Geschütz ab Stufe tier (weight = Gewicht, ammo = {ab Stufe, Munition}, count = Stück, gap = Mindestabstand zu
  -- Gebäuden, damit es die Basis nicht erreicht), gun_count = {ab Stufe, Anzahl}.
  PLANES = {first = {12, 22}, every = {40, 80}, max_open = 6, distance = {45, 90}, enemy_gap = 50,
    flight = 210, path = 95, height = 15, smoke = 12, logs = 8,
    transport = 0.35, armed = 0.35, survivor_chance = 0.5, survivors = 2,
    rolls = {fighter = 1, transport = 2, scout = 1}, core_tier = 2, core_chance = 0.15,
    guns = {
      {name = "gun-turret", tier = 0, weight = 5, count = {10, 25}, gap = 26,
        ammo = {{0, "firearm-magazine"}, {3, "piercing-rounds-magazine"}, {7, "uranium-rounds-magazine"}}},
      {name = "rocket-turret", tier = 4, weight = 3, count = {5, 12}, gap = 44,
        ammo = {{4, "rocket"}, {7, "explosive-rocket"}}}},
    gun_count = {fighter = {{0, 1}, {6, 2}}, transport = {{0, 1}, {4, 2}, {7, 3}}},
    -- Startwrack: Abstand vom Startpunkt (near = Ausweich-Abstand auf Inselkarten), Meldung nach tell Minuten
    start = {distance = {150, 250}, near = {70, 150}, tell = 2, until_tick = 60 * 3600,
      loot = {{name = "gun-turret", count = 4}, {name = "firearm-magazine", count = 100},
        {name = "steel-plate", count = 30}}}},
  -- infantry = Hive-Soldaten, drones = Hive-Drohnen, vehicles = Fahrzeuge im Stil `style` (scripts/hive-vehicles.lua:
  -- leicht, panzer, flammen, droiden = Robot Army). Fehlt der Stil (Mod nicht da), fällt das Thema aus.
  -- loot = Item-Gruppe, aus der die Beute meist stammt (Rest beliebig aus den freigeschalteten Rezepten).
  RAID_THEMES = {
    {name = "scouts", min_tier = 0, weight = 10, infantry = {2, 3}, drones = {0, 1}, loot = "intermediate-products"},
    {name = "swarm", min_tier = 1, weight = 7, drones = {3, 5}, loot = "logistics"},
    {name = "droids", min_tier = 1, weight = 8, style = "droiden", vehicles = {2, 3}, loot = "combat"},
    {name = "convoy", min_tier = 2, weight = 7, style = "leicht", vehicles = {1, 2}, infantry = {1, 2}, loot = "logistics"},
    {name = "flames", min_tier = 2, weight = 6, style = "flammen", vehicles = {1, 2}, infantry = {1, 2}, loot = "production"},
    {name = "armor", min_tier = 4, weight = 6, style = "panzer", vehicles = {2, 3}, drones = {1, 2}, loot = "combat"}
  },
  -- Kolonien: erste 2–3 h nach dem Auftauchen der Mutter, danach 4–6 h Pause (Minuten, Zeitraffer gilt),
  -- Kolonieschiff steht `travel` im Orbit des Ziels (abfangbar), zerstörte Kolonie-Plätze sind `cooldown` gesperrt.
  -- Start klein (seed/station), wachsen mit den Baudrohnen. Entdecken: alle `scan_every` je versteckter Kolonie
  -- base_chance + per_radar × Radare der Force auf dem Planeten (höchstens max_chance); Satellit dort = sicher.
  COLONY = {first = {120, 180}, again = {240, 360}, travel = 10 * 3600, cooldown = 6 * 60 * 3600,
    max_per_planet = 2,  -- höchstens 2 Kolonien je Planet: ein Platz bleibt für Missionen
    seed = {"class:scout", "scout"}, station = {"class:scout", "scout"}, ship = {"class:corvette", "raider"},
    scan_every = 5 * 3600, base_chance = 0.02, per_radar = 0.03, max_chance = 0.6,
    -- Kolonien werden mit dem Alter stärker (Bauplan Stufe 6, User 2026-12-05): alle age_every Minuten (Zeitraffer gilt)
    -- +1 Stärke-Stufe bis age_max – wirkt auf Wachstum, Abwehr, Gegenschläge, Fahrzeug-Depots, Invasionen und Schiffe.
    -- Kolonieschiffe: je ship_grow gegründeten Kolonien eine Klasse größer (config.TIERS), höchstens ship_max.
    age_every = 120, age_max = 3, ship_grow = 2, ship_max = 4},
  -- Missionen (Hive-Signal Alpha … Zeta): solange eine Mutter lebt, öffnet sich alle `every` Minuten (Zeitraffer
  -- gilt; erste nach `first`) ein freier Platz mit einem Hive-Vorposten (seed/station), sichtbar für alle.
  -- Zerstört → Beute (BASE_LOOT + loot), Ort weg, nach `cooldown` wieder frei. Höchstens `max_open` gleichzeitig.
  -- Plätze für Kolonien und Missionen: je Planet 3 („<planet>-1“ … „-3“ → Ort nh-hive-<planet>-<n>).
  SLOTS = {"nauvis-1", "nauvis-2", "nauvis-3", "vulcanus-1", "vulcanus-2", "vulcanus-3", "gleba-1", "gleba-2", "gleba-3",
    "fulgora-1", "fulgora-2", "fulgora-3", "aquilo-1", "aquilo-2", "aquilo-3",
    -- ERM-Heimatwelten (User 2026-12-08), nur mit aktiver Rasse (Liste wird unten gefiltert)
    "char-1", "char-2", "char-3", "earth-1", "earth-2", "earth-3", "aiur-1", "aiur-2", "aiur-3"},
  -- Plätze an ERM-Heimatwelten: Missionen und Außenposten dort immer gegen diese Rasse (Bosse bleiben Hive).
  HOME_RACE = {char = "zerg", earth = "redarmy", aiur = "toss"},
  -- Reisen zu den (versteckten) Hive-Orten nur über das Fenster: Dauer des Sprungs, Heimatplanet abweichend vom
  -- Gelände (Haupt-Hive liegt hinter Aquilo).
  JUMP_TICKS = 20 * 60,
  HOME = {prime = "aquilo"},
  -- Gelände der Missions-Orte und des Haupt-Hives (für generierte Basen je Planet, prototypes/hive-planets.lua).
  LOOK = {prime = "vulcanus", char = "vulcanus", earth = "nauvis", aiur = "nauvis"},  -- auch je Planet (Plätze)
  -- Außenposten (User, 2026-12-03: „Knopf Außenposten suchen – leicht/mittel/schwer, jede 10. ein Bosskampf, an den
  -- Fortschritt angepasst, gemütlicher Anfang“): selbst angeforderte Missionen. tier_add = Stufe relativ zum
  -- Fortschritt der Force, base_role = welche Basen (Kolonie-Basen klein, Missions-Basen größer), reward = Faktor auf
  -- die End-Beute. Immer nur einer gleichzeitig.
  SLOT_WORMS_TIER = 7,  -- ab diesem Fortschritt (Kryo = Aquilo) haben neue Vulkanus-Plätze wieder Würmer

  OUTPOST = {boss_every = 10,
    tier_add = {leicht = -1, mittel = 0, schwer = 1, boss = 1},
    -- Basen: eigene Außenposten-Basen des Generators (role "outpost", Feld outpost = Schwierigkeit); fehlen sie,
    -- diese Rollen als Rückfall
    base_role = {leicht = "colony", mittel = "colony", schwer = "mission", boss = "mission"},
    reward = {leicht = 0.65, mittel = 0.95, schwer = 1.4, boss = 2.5},  -- 2026-12-11 Balance: leicht 0,5, schwer 1,2; 2026-12-17: mittel 0,8
    keep = {leicht = 0.6, mittel = 0.85, schwer = 1, boss = 1}},  -- Anteil Geschütze (× Stufen-Wert)

  -- Leichte Bodeneinsätze ohne Schiff (scripts/ground-ops.lua, docs/plan-einsatzzentrale.md Teil C). Paare {Grundwert,
  -- je Missions-Stufe}; Gegner × size[Größe] (1 = leicht, 2 = verstärkt, Anteil big_share ab dem zweiten Einsatz).
  -- Ziel: mit 15–20 einfachen Soldaten zu schaffen, schwächer als ein Außenposten derselben Stufe.
  GROUND_OPS = {offers = 3, offer_time = {60, 120}, refill = 15, big_share = 0.35,  -- Minuten
    size = {1, 1.4},
    kind = {lager = 0.85, gefangene = 0.75},  -- mit Kaserne (Nachschub im ersten Kampf): weniger Geschütze/Wachen
    guns = {3, 0.35}, guards = {4, 0.4}, piercing_from = 5,
    unit_shift = 3,  -- Einheiten so viele Stufen schwächer als bei normalen Missionen
    wave = {first = 25 * 60, every = 40 * 60, units = {3, 0.35}, edge = 65}, max_units = 30,
    hold = {absturz = 2, dorf = 3, gefangene = 1.5}, near = 45,  -- Minuten, Umkreis um die Mitte
    distance = {150, 320}, landing = 95, radius = 55, watch = 75, clear_biters = 130, tries = 3,
    cooldown = 10 * 3600,  -- Platz nach Ende/Abbruch
    expire = {visited = 30, unvisited = 120},  -- Minuten, die ein Einsatz ohne Leute vor Ort offen bleibt
    phase_loot = {{"firearm-magazine", 40}},
    wreck_vault = {{"nh-ship-salvage", 2}, {"nh-ally-soldier", 2}}, cells_vault = {{"nh-ally-soldier", 6}},
    village_rep = 4,
    reward = {size = {1, 1.5}, ammo = {60, 15}, soldiers = {2, 0.5}, rolls = {2, 3}, budget = 250, min_value = 5, starter_tier = 2, starter_share = 0.6, budget_exp = 1.6,
      quality = 0.25, cores = {1, 2}, core_tier = 4}},

  -- Siedlungen (scripts/towns.lua, docs/plan-siedlungen.md): Anteil der Missionen, die eine besetzte Stadt sind
  -- (Hive-Missionen bzw. Fraktions-Missionen), Ruf fürs Befreien.
  -- defend (Stufe 3, „Stadt verteidigen“): share = Anteil der Siedlungs-Missionen; Welle alle every Sekunden aus
  -- 1–dirs Richtungen, Einheiten base + per_tier × Stufe; fail_share = darunter gefallen (keine Belohnung, Ruf fail_rep).
  -- terran_share: so viele dieser Siedlungs-Missionen werden mit der Terraner-Mod eine Terraner-Basis (User 2026-12-17).
  TOWN = {chance = 0.2, faction_chance = 0.25, terran_share = 0.4, rep = 10,
    defend = {share = 0.5, every = 35, dirs = 3, base = 10, per_tier = 3, max = 50, fail_share = 0.4, fail_rep = -15,
      ammo = {"firearm-magazine", "piercing-rounds-magazine"}, rockets = "rocket", ammo_count = 40}},
  -- Terraner-Basis (scripts/terran-base.lua): Besatzung garrison + garrison_per_tier × Stufe, je Welle bildet jede
  -- Kaserne train Einheiten nach (höchstens max_units); faction_share = Größe der ERM-Wellen gegen Hive-Wellen,
  -- last = letzte Welle × last.
  -- Ohne Hilfe soll die Basis auf jeder Stufe nach etwa 3–4 min fallen (User 2026-12-17: „sonst ist Hilfe sinnlos“):
  -- Die Wellen wachsen von ramp[1] auf ramp[2] × (base + per_tier × Stufe) × power[Angreifer], ausgebildet wird nur bis
  -- Welle train_waves (danach auch keine Reparatur mehr), höchstens `alive` Angreifer zugleich, je Welle tier_up Stufen
  -- stärkere Arten. Tötet keine Spieler-Force Gegner (unter help_share der Wellen), wächst jede Welle nach train_waves
  -- zusätzlich × alone und bringt eine Stufe stärkere Arten; last = Faktor der letzten Welle. Gemessen headless, je Angreifer und Stufe.
  TERRAN_DEFENCE = {camp_far = 60, garrison = 8, garrison_per_tier = 2, train = 2, train_waves = 4, max_units = 40, rockets = 30, shells = 20,
    base = 10, per_tier = 3, ramp = {0.5, 0.95}, ramp_waves = 6, alive = 130, tier_up = {0.45, 0.3, 0.3}, quality = {{4, "uncommon"}, {6, "rare"}, {8, "epic"}}, help_share = 0.15, alone = 2.4, last = 1.6,
    power = {hive = {1.5, 0.75, 0.4}, zerg = {1.5, 1, 0.25}, toss = {1.5, 0.8, 0.18}, redarmy = {1.5, 0.8, 0.25}},  -- Stufe 0, 4, 8 (dazwischen linear)
    repair = 0.01},  -- alle 5 s dieser Anteil Leben für beschädigte Gebäude, solange die Kommandozentrale steht
  -- Zwischenfälle in Missionen (scripts/mission-events.lua, User 2026-12-07: „Missionen sollen spannend sein“).
  -- count: {ab Missions-Stufe, Anzahl}; weights/from_tier je Art; Zeiten in Minuten (Zeitraffer gilt).
  -- Missions-Länge (User 2026-12-07: „längere mit doppelter Belohnung und kürzere“): Gewichte, Beute-Faktor am Ende;
  -- kurz = bis zu `drop` Nebenphasen (nur Halten/Lager/Begleitschiffe) fallen weg, lang = `extra` Zusatzphasen.
  MISSION_LENGTH = {weights = {short = 25, normal = 50, long = 25}, reward = {short = 0.6, normal = 1, long = 2},
    drop = 2, extra = {1, 2}, extra_loot = {{"nh-hive-core", 6}}},
  -- Der Wanderer (scripts/wanderer.lua, User 2026-12-07): seltenes Gigaschiff mit Elite-Missionen. Minuten (Zeitraffer).
  -- Angebote: Stufe = Fortschritt + tier_add, Preis Hive-Daten price[1] + price[2] × Stufe (kostenlos unter Fortschritt
  -- free_below), Belohnung Hive-Waffe (Qualität + weapon_bonus) + Kerne cores[1] + cores[2] × Stufe + goods Würfe.
  -- Elite-Missionen sind immer lang und haben einen Zwischenfall mehr. Angegriffen → after_attack.
  -- Immer dasselbe Schiff (User 2026-12-08, Generator WANDERER_FIXED, „überladen“) und gebufft: alle Gebäude in
  -- Qualität quality, Hub-Zähigkeit toughness (Schaden am Hub geteilt). Besiegt (User: „Loot ist insane, aber das
  -- weiß niemand“ – nirgends angezeigt): kill_* Beute, goods Würfe aus dem Beute-Pool in goods_quality; danach
  -- kommt er erst nach after_kill wieder (User: „spawnt wieder, aber nach langer Zeit“).
  WANDERER = {force = "nh-wanderer", first = {45, 90}, every = {240, 360}, after_attack = {600, 900}, stay = {15, 20},
    offers = {2, 3}, tier_add = {1, 2}, price = {2, 2}, free_below = 2, weapon_bonus = 1, cores = {10, 4}, goods = 3,
    extra_events = 1, quality = "legendary", toughness = 3, after_kill = {1200, 1800},
    kill_cores = 600, kill_data = 250, kill_weapons = 8, kill_salvage = 60, kill_goods = 12, kill_goods_quality = "legendary"},
  MISSION_EVENTS = {
    count = {{0, 1}, {4, 2}},
    weights = {reinforce = 30, escape = 25, fuse = 20, prisoners = 20, blitz = 25},
    from_tier = {reinforce = 1, escape = 2, fuse = 2, prisoners = 0, blitz = 0},
    reinforce = {minutes = {6, 9}, ships = {"class:destroyer", "class:frigate"}},
    escape = {minutes = {3, 5}, ships = {"class:corvette", "class:scout"}, weapon = 0.5,
      loot = {{"nh-hive-data", 20}, {"nh-hive-core", 8}, {"nh-ship-salvage", 4}}},
    fuse = {minutes = {7, 10}},
    prisoners = {soldiers = {4, 8}, data = 10},
    blitz = {minutes_per_phase = 7, factor = 0.5, extra = {{"nh-ship-salvage", 6}}},
  },
  -- Eigene Beute je Missions-Art (User 2026-12-07: Beute getrennt vom Generator), zusätzlich zu MISSION.loot.
  -- Missions-Arten ohne Eintrag nehmen weiter `loot` des Entwurfs (Fraktions-Basen).
  MISSION_TYPE_LOOT = {
    werft = {{name = "low-density-structure", count = 50}, {name = "processing-unit", count = 30}},
    artillerie = {{name = "explosives", count = 150}, {name = "artillery-shell", count = 10}},
    labor = {{name = "nh-hive-data", count = 40}, {name = "processing-unit", count = 20}},
    depot = {{name = "engine-unit", count = 60}, {name = "steel-plate", count = 300}},
    brut = {{name = "nh-hive-core", count = 30}},
    schild = {{name = "battery", count = 150}, {name = "accumulator", count = 20}},
    kraftwerk = {{name = "uranium-fuel-cell", count = 20}, {name = "steel-plate", count = 200}},
    schmelze = {{name = "steel-plate", count = 400}, {name = "copper-plate", count = 400}},
    horchposten = {{name = "nh-hive-data", count = 30}, {name = "radar", count = 10}},
    bunker = {{name = "nh-hive-core", count = 20}, {name = "low-density-structure", count = 20}},
    startrampe = {{name = "low-density-structure", count = 40}, {name = "rocket-fuel", count = 40}},
    gefaengnis = {{name = "nh-hive-data", count = 20}, {name = "nh-hive-core", count = 10}},
    stadt = {{name = "nh-hive-core", count = 15}, {name = "nh-ship-salvage", count = 8}, {name = "nh-ally-soldier", count = 6}},
    schutz = {{name = "nh-hive-core", count = 12}, {name = "nh-ship-salvage", count = 12}, {name = "nh-ally-soldier", count = 8}},
  },

  MISSION = {first = {20, 40}, every = {90, 150}, max_open = 2, cooldown = 2 * 60 * 3600,
    -- Ketten über mehrere Planeten (User, 2026-12-03): Länge {Abschnitte, Gewicht} ab Stufe min_tier; Endbelohnung
    -- × (1 + chain_bonus je weiterem Abschnitt). Abbrechen: Platz nach abort_cooldown Minuten wieder frei, Racheschiff
    -- nach revenge.prep Minuten, Stufe tier_base + Missions-Stufe × tier_per (Leiter config.TIERS).
    chain = {min_tier = 2, weights = {{1, 45}, {2, 35}, {3, 20}}}, chain_bonus = 0.5,
    abort_cooldown = 20, revenge = {prep = 3, tier_base = 1, tier_per = 0.6},
    -- Schwierigkeit und Belohnung nach Fortschritt (User, 2026-12-01): Stufe = höchster Fortschritt der Forces, die den
    -- Planeten haben (scripts/progress.lua, 0–8) + Aufschlag je Planet. Je Stufe (Index Stufe + 1): stärkste Schiffs-
    -- klasse der Missions-Schiffe (Wachstation darunter = Schiff dieser Klasse statt eigener Station), Anteil der
    -- Geschütze, die stehen bleiben, Faktor auf Hive-Beute, Bonus-Gebäude (Arten, Stück, beste Qualität).
    scale = {
      planet_add = {nauvis = 0, vulcanus = 0, gleba = 0, fulgora = 1, aquilo = 1, char = 1, earth = 1, aiur = 1},
      class_cap = {"scout", "scout", "corvette", "corvette", "frigate", "frigate", "destroyer", "cruiser", "battleship"},
      keep_turrets = {0.25, 0.35, 0.5, 0.6, 0.75, 0.9, 1, 1, 1},
      reward = {0.4, 0.5, 0.6, 0.75, 0.9, 1, 1.15, 1.3, 1.5},
      bonus_kinds = {{1, 1}, {1, 1}, {1, 2}, {1, 2}, {1, 3}, {2, 3}, {2, 3}, {2, 3}, {3, 3}},
      bonus_count = {{1, 1}, {1, 1}, {1, 2}, {2, 2}, {2, 3}, {2, 3}, {2, 3}, {3, 4}, {3, 4}},
      quality_max = {"uncommon", "uncommon", "rare", "rare", "epic", "epic", "legendary", "legendary", "legendary"}
    },
    seed = {"class:frigate", "breaker", "raider"}, station = {"class:corvette", "scout"}, loot = {{name = "nh-hive-data", count = 20}},
    -- Bonus-Beute je Mission (User, 2026-11-30): `kinds` verschiedene Gebäude aus `pool` (Gewicht), je `count` Stück,
    -- jedes in zufälliger Qualität (Gewichte; nur Qualitäten, die es gibt). Beim Öffnen gewürfelt, im Fenster sichtbar.
    bonus = {
      kinds = {1, 3}, count = {2, 3},
      quality = {{"normal", 40}, {"uncommon", 28}, {"rare", 18}, {"epic", 10}, {"legendary", 4}},
      pool = {
        {"small-electric-pole", 10}, {"medium-electric-pole", 9}, {"big-electric-pole", 7}, {"substation", 6},
        {"steel-furnace", 8}, {"electric-furnace", 6}, {"electric-mining-drill", 8}, {"assembling-machine-2", 8},
        {"assembling-machine-3", 5}, {"solar-panel", 8}, {"accumulator", 7}, {"radar", 7}, {"lab", 5},
        {"chemical-plant", 6}, {"oil-refinery", 4}, {"centrifuge", 3}, {"beacon", 4}, {"roboport", 4},
        {"gun-turret", 8}, {"laser-turret", 5}, {"flamethrower-turret", 4}, {"rocket-turret", 3},
        {"tesla-turret", 2}, {"big-mining-drill", 3}, {"foundry", 2}, {"electromagnetic-plant", 2},
        {"recycler", 2}, {"cryogenic-plant", 1}, {"railgun-turret", 1}
      }
    }},
  -- Balance 2026-11-30 (/balance): vorher 30 Kerne / 60 Kerne + 20 Daten – eine Mission brachte mehr Hive-Beute,
  -- als alle Verbraucher brauchten. Hive-Wissenschaft (prototypes/hive-science.lua) ist jetzt der große Verbraucher.
  STATION_LOOT = {{name = "nh-hive-core", count = 8}},  -- Wachstation besiegt
  -- Abstand der Hive-Basis vom Startpunkt (0, 0) der Oberfläche (User: „Scouten nützt nichts, alles spawnt am
  -- Spawnpoint“): zufällige Richtung, Felder je Rolle. Gefunden wird sie per Erkundung, Radar oder Satellit.
  BASE_DISTANCE = {colony = {200, 500}, mission = {250, 600}, outpost = {220, 550}, mother = {450, 900}},
  BASE_LOOT = {{name = "nh-hive-core", count = 15}, {name = "nh-hive-data", count = 25}},  -- Basis zerstört
  -- Hive-Kerne je besiegtem Angriffsschiff nach Klasse (zusätzlich zur Beute des Entwurfs; die Generator-Entwürfe
  -- haben selbst keine Kerne). Nicht für Stationen und Missions-Schiffe – die haben eigene Beute.
  CLASS_LOOT = {scout = 2, corvette = 4, frigate = 7, destroyer = 11, cruiser = 16, battleship = 24, dreadnought = 34},
  -- Hive-Waffen als Fund (User, 2026-12-04): Gewichte für Zufallsfunde (Boss-/schwere Außenposten, Kreuzer-Wracks)
  HIVE_WEAPONS = {{"nh-hive-gatling", 10}, {"nh-hive-laser", 8}, {"nh-hive-rocket", 8}, {"nh-hive-flamer", 7},
    {"nh-hive-mortar", 6}, {"nh-hive-tesla", 5}, {"nh-hive-railgun", 4}, {"nh-hive-shield", 4}},
  HIVE_WEAPON_DROPS = {boss = {count = 2, chance = 1}, schwer = {count = 1, chance = 0.35}, cruiser = 0.15},
  -- Qualität der Funde (User, 2026-12-04: „schon früh Chancen auf legendär, nur nicht so groß“): Gewicht = Grund +
  -- je Fortschrittsstufe (0–8). Stufe 0: legendär ~1 %, Stufe 8: ~12 %. Boss-Funde würfeln 3 Stufen besser.
  HIVE_WEAPON_QUALITY = {{"normal", 60, -6}, {"uncommon", 25, 0}, {"rare", 8, 2}, {"epic", 3, 2}, {"legendary", 1, 1.2}},
  HIVE_WEAPON_BOSS = 3,
  -- Beute-Lager (scripts/loot-tab.lua): diese Sorten fliegen weiter direkt in den Hub (Automatik, Hive-Wissenschaft).
  -- Alle Beute geht ins Lager (User 2026-12-06: „alles, was Beute ist“), auch Hive-Kerne/-Daten; Händler und
  -- Entschlüsseln zahlen auch aus dem Lager. `direct`: Sorten, die trotzdem in den Hub gehen (leer).
  LOOT_TAB = {direct = {}},
  -- Bergung am Boden (scripts/salvage.lua, User 2026-12-05): zerstörte Hive-Gebäude auf Planeten lassen mit `chance`
  -- eine Bergungskiste liegen: Gebäude selbst mit `keep`, sonst `share` der Bauteile; Inhalt nur wenn `contents`.
  -- Kisten im Umkreis `merge` werden zusammengelegt.
  GROUND_SALVAGE = {chance = 0.6, keep = 0.1, share = {0.2, 0.45}, contents = false, hive_weapon = 0, merge = 4},
  -- Wracks (scripts/wrecks.lua, User 2026-12-05): besiegte Hive-Schiffe werden mit `chance` zum Wrack und explodieren
  -- nach `seconds` (boom_seconds Kettenexplosionen). Bergung: `parallel` Drohnen gleichzeitig (+1 je Forschung
  -- nh-salvage-drones-1..4, User 2026-12-10: 1 bis 5), Dauer base_ticks +
  -- ticks_per_tile × Fläche (höchstens max_ticks). Ausbeute (scripts/salvage.lua): Inhalt immer; Gebäude selbst mit
  -- `keep` × (0,25 + 0,75 × Leben), sonst `share` der Bauteile; Hive-Waffen mit `hive_weapon`. max_marks = Markierungen.
  WRECK = {chance = 0.1, seconds = 60, warn_seconds = 15, boom_seconds = 3, parallel = 1, base_ticks = 60,
    ticks_per_tile = 15, max_ticks = 8 * 60, keep = 0.6, share = {0.4, 0.7}, hive_weapon = 0.35, damaged = 0.5,
    max_queue = 80, max_marks = 60,
    -- Wrack nur, wenn beim Sieg noch mehr als dieser Anteil der Gebäude steht (User 2026-12-05: „wenn noch mehr als
    -- 50 % aller Gebäude stehen, kann es ein Wrack geben“) – gezielt den Hub knacken lohnt sich
    min_standing = 0.5,
    -- Beute-Kisten (User 2026-12-07: „Kisten sollen, wenn sie den Kampf überstehen, guten Loot haben, den man mit der
    -- Wrack-Funktion bergen kann“): jede stehende Kiste mit `chance` gefüllt, `rolls` Würfe aus dem Beute-Pool
    -- (Qualität nach Fortschritt), höchstens `max` Kisten je Wrack; Stückzahl sonstiger Ware = Anteil `stack` eines Stapels.
    chests = {chance = 0.6, rolls = {1, 2}, max = 8, stack = {0.2, 0.5}},
    -- Chance nach Zustand (User 2026-12-05: „prozentbasiert“): knapp über min_standing `chance`, ganz heil
    -- `chance_max`, dazwischen linear (config.wreck_chance)
    chance_max = 0.8},
  -- Hive-Labore (scripts/hive-labs.lua, User 2026-12-04): Chance und Anzahl je Basis-Art (Außenposten leicht/mittel/
  -- schwer/boss, Missionen, Kolonien, Mütter), Pakete aller Art in gewürfelter Qualität. amount = je Sorte (× amount_mult,
  -- Biolabor × biolab_mult), kinds = Sorten je Labor. Biolabor: Chance + biolab_late ab biolab_tier.
  HIVE_LABS = {
    chance = {leicht = 0.15, mittel = 0.6, schwer = 0.85, boss = 1, mission = 0.6, colony = 0.5, mother = 1},
    count = {leicht = {1, 1}, mittel = {1, 2}, schwer = {1, 2}, boss = {2, 3}, mission = {1, 2}, colony = {1, 1},
      mother = {2, 4}},
    amount = {20, 60}, kinds = {2, 4},
    amount_mult = {leicht = 0.5, mittel = 1, schwer = 1.5, boss = 2.5, mission = 1, colony = 1, mother = 2},
    biolab_chance = {leicht = 0, mittel = 0.1, schwer = 0.2, boss = 0.5, mission = 0.2, colony = 0.1, mother = 0.5},
    biolab_tier = 5, biolab_late = 0.2, biolab_mult = 1.5,
    quality_bonus = {boss = 3, mother = 3, schwer = 1},  -- Qualität wie Hive-Waffen-Funde (+ Stufen)
    own_min = 2}, -- Basen mit eigenen Laboren (Forschungslabor): so viele davon mindestens gefüllt
  -- Händler (scripts/trader.lua, User 2026-12-03): Zeiten in Minuten (Zeitraffer gilt), Aufenthalt mindestens
  -- min_stay Ticks. Angebote: Gebäude aus freigeschalteten Rezepten (Rohwert ≥ min_value), Budget je Angebot
  -- budget × (1 + Fortschritt)^budget_exp Rohwert, Qualität {name, Gewicht, + je Fortschrittsstufe},
  -- Preis = Rohwert × qmult × markup, ab split_at in zwei Waren, gute Qualität zum Teil in Hive-Kernen/-Daten.
  -- Ladung des Hive-Zerstörer-Starts (User 2026-12-10) im Hub; was nicht passt, kommt in die Figur des ersten Spielers
  -- (scripts/start.lua). Unbekannte Namen (fehlende Mods) werden übersprungen.
  -- Freigeschaltet beim Hive-Zerstörer-Start (User 2026-12-10): Rezept-Kategorien (Gießerei, Brecher) und einzelne Rezepte;
  -- dazu alles, was auf dem Schiff eingestellt ist (scripts/start-ship.lua unlock).
  START_UNLOCK = {
    -- techs: alle Rezepte dieser Forschungen (Gießerei: Schmelzen + Gießen; die Kategorie „metallurgy“ allein brächte in
    -- 2.1 auch Turbo-Bänder, Großbohrer, Wolframstahl mit)
    destroyer = {techs = {"foundry"}, categories = {"crushing"}, recipes = {"nh-ally-barracks", "nh-ally-soldier"}},
  },
  -- Inhalt einzelner Kisten beim Hive-Zerstörer-Start (User 2026-12-10: „die gelbe Kiste oben links soll mit 1000 roter
  -- Munition starten“): Lage relativ zum Hub (wie in der Blaupause), Gebäude-Name, Inhalt.
  START_CHESTS = {
    destroyer = {
      {at = {-19.5, -18.5}, name = "storage-chest", items = {{"piercing-rounds-magazine", 1000}}},
    },
  },
  -- Geschütze geladen beim Hive-Zerstörer-Start (User 2026-12-10: „mein Schiff schießt nicht“ – die 39 Geschütze
  -- starteten leer, die Greifarme füllten sie nur langsam aus der Kiste): je Munitions-Geschütz diese Munition.
  START_TURRET_AMMO = {destroyer = {name = "piercing-rounds-magazine", count = 10}},
  -- Roboter direkt in den Robohangars des Schiffs statt im Hub (User 2026-12-11), auf alle Hangars verteilt
  START_ROBOTS = {destroyer = {{"logistic-robot", 50}}},
  START_ITEMS = {
    destroyer = {
      {"fast-transport-belt", 1000}, {"fast-underground-belt", 100}, {"fast-splitter", 100},
      {"express-transport-belt", 200}, {"express-underground-belt", 50}, {"express-splitter", 50},
      {"fast-inserter", 100}, {"long-handed-inserter", 100}, {"bulk-inserter", 50},
      {"space-platform-foundation", 200}, {"solar-panel", 20},
      {"assembling-machine-3", 20}, {"assembling-machine-2", 50}, {"chemical-plant", 20}, {"oil-refinery", 3},
      {"pumpjack", 10}, {"electric-mining-drill", 50}, {"steel-furnace", 100}, {"burner-mining-drill", 10},
      {"storage-chest", 5}, {"requester-chest", 5}, {"passive-provider-chest", 5},
      {"roboport", 2}, {"construction-robot", 50}, {"radar", 2},
      {"repair-pack", 200}, {"stone-wall", 10},
    },
  },
  -- Kolonisator-Start (scripts/start.lua, in Arbeit): Flotte im Orbit von Nauvis. design = Entwurf aus config.SHIPS, sobald
  -- es eigene Startschiffe gibt; bis dahin Platzhalter (Fundament w × h um den Hub). Plattform-Namen sind feste Texte.
  START_FLEET = {
    {kind = "mother", name = "Mutterschiff", mother = true, w = 40, h = 30},
    {kind = "artillery", name = "Artillerieschiff", w = 24, h = 20},
    {kind = "lander", name = "Landeschiff 1", w = 16, h = 16},
    {kind = "lander", name = "Landeschiff 2", w = 16, h = 16},
    {kind = "destroyer", name = "Zerstörer", w = 30, h = 24},
  },
  -- Zivilschiffe (Bauplan docs/plan-zivil-intel.md Stufe 1, User 2026-12-05): kommen selten zu einem Ort mit einem
  -- Spielerschiff im Orbit (Schiff erzeugen kostet 90–215 ms), bleiben `stay` Minuten, melden sich per Funk.
  -- Kämpfen nur, wenn sie angegriffen werden; Hive-Schiffe greifen sie immer an. `first`/`every` in Minuten
  -- (Zeitraffer gilt), `max` gleichzeitig. classes: kleine Entwürfe (Platzhalter, bis der Generator eigene liefert).
  -- cargo: Ladung (Stapel-Anteil je Sorte, Sorten aus freigeschalteten Rezepten) als Beute beim Abschuss.
  CIVIL = {first = {15, 25}, every = {20, 40}, stay = {5, 10}, max = 1,
    classes = {"class:scout", "class:corvette"},
    kinds = {"freighter", "liner", "explorer", "salvager"},
    cargo = {kinds = {2, 4}, stack_part = {0.2, 0.6}},
    -- Aufträge (Stufe 2): an Planeten mit Hive-Plätzen bietet ein Zivilschiff `jobs` Aufträge an; Stufe = Fortschritt
    -- + tier_spread; Bezahlung = Ladung-Würfe (`pay` Würfe), kommt zur Missions-Beute dazu.
    jobs = {1, 3}, tier_spread = {-1, 1}, pay = 2,
    -- Aufträge als Verträge (User 2026-12-07): Sonderziel je Auftraggeber (eigene Phase vor dem Finale) und Frist ab
    -- Annahme (Minuten, Zeitraffer). Pünktlich → Ruf ontime_rep, zu spät → Bezahlung × late_pay, Ruf late_rep.
    job = {deadline = {60, 120}, ontime_rep = 5, late_rep = -5, late_pay = 0.5,
      goals = {freighter = "cargo", liner = "crew", explorer = "data", salvager = "wreck"},
      cargo = {{"nh-ship-salvage", 8}}, crew = {4, 1}, data = {3, 1}},
    -- Rettung: Hive-Angreifer besiegt, während er ein Zivilschiff angriff → Ladung × Anteil stehender Gebäude, unter
    -- rescue_min nichts (User: „Beute nach Restleben, unter 30 % weniger/keine“).
    rescue_min = 0.3,
    -- Sonderhandel (User 2026-12-07: „Zivilschiffe sollten ab und zu spezielle Handel haben“): mit `chance` hat ein
    -- Zivilschiff ein Angebot je Force, passend zur Art (Frachter Restposten −sale, Linienschiff Söldner gegen Kerne,
    -- Forschungsschiff Sternenkarte = Spur gegen Hive-Daten, Bergungsschiff Hive-Waffe aus einem Wrack); mit `wanted`
    -- stattdessen ein Gesuch (sie brauchen Ware, zahlen mit Ladung + Hive-Daten + Ruf).
    deal = {chance = 0.4, wanted = 0.25, sale = 0.5, sale_size = 1.5, mercs = {6, 14}, merc_core = 0.5,
      chart_data = {4, 8}, wreck_core = {8, 16}, wanted_value = 300, wanted_rep = 4, extra = {1, 2},
      wanted_pay = 2, wanted_data = 1}},  -- Gesuch zahlt Ladung bis 2× Warenwert (Qualität × Stufe+1) + 1 Daten je 3 Stufen
  -- Flottenkämpfe (scripts/fleet.lua, User 2026-12-05): Größe {Schiffe, Gewicht}; ab Klasse heavy_class (4 =
  -- Zerstörer) heavy_extra mehr, Boss/Missionen extra; Begleiter bis escort_below Klassen kleiner; Abstand zwischen den
  -- Schiffen gap (Felder, eher groß), mindestens min_gap.
  -- 2026-12-07 (User: „1 großes Schiff, das Kompanie hat von 2–4 kleineren; im Late Game große Schiffe miteinander“):
  -- Flaggschiff + `escorts` Begleiter {Anzahl, Gewicht}, je 1 bis escort_below Klassen kleiner, Klassen gemischt (jede
  -- erst einmal, dann wieder von vorn). Späher fliegen allein. Ab Klasse late_class (6 = Schlachtschiff) zusätzlich
  -- `late_partners` große Schiffe (Klasse late_below kleiner bis gleich groß). Boss/Missionen/schwer: extra Begleiter,
  -- insgesamt höchstens `max` Schiffe.
  FLEET = {escorts = {{0, 25}, {2, 35}, {3, 25}, {4, 15}}, escort_below = 3,
    late_class = 6, late_partners = {{1, 45}, {2, 40}, {3, 15}}, late_below = 2,
    heavy_extra = {0, 1}, boss_extra = {1, 2}, mission_extra = {0, 1}, max = 7, gap = {10, 70}, min_gap = 6},
  -- Raumstationen (scripts/fleet.lua spawn_station, User 2026-12-06): statt der Wachstation über Müttern (groß),
  -- Kolonien (klein/mittel) und Missionen ab Stufe mission_from (klein, ab mission_medium mittel).
  STATION = {mother = {"large"}, colony = {"small", "medium"}, mission_from = 5, mission = {"small"},
    mission_medium = 7,
    -- ERM-Festungen (Fraktions-Missionen, Orbit-Phase): ab fortress_from klein, ab mission_medium mittel, ab
    -- fortress_large groß
    fortress_from = 5, fortress_large = 8},
  -- Hive-Schwarm (scripts/swarm.lua, Stufe 5): Frist in Stunden (Einstellung nh-swarm-hours), Warnungen (min vorher),
  -- Vorwarnung beim Rufen (s), Einheiten, Abstand zu den Zielen, Angriffsdauer (s), Wartezeit aufs Abheben (s).
  -- Assimilierte Hive-Truppen (scripts/hive-troops.lua): Anteil eigener Einheiten, Chance auf die höchste Stufe
  -- Beute-Pool (scripts/loot-pool.lua, User 2026-12-06: „kein Schrott, mehr Gebäude“): Mindest-Rohwert für Gebäude
  -- und sonstige Waren, Anteil Gebäude je Wurf, Stückzahl Gebäude, ausdrücklich ausgeschlossene Sorten.
  -- Rohstoffe, Zwischenprodukte und Munition dürfen wieder (User 2026-12-06, mit dem Beute-Lager gut zu sortieren):
  -- min_item 0; Schrott bleiben nur billige Gebäude, alte Handwaffen/Rüstung (junk), Böden, Verderbliches.
  LOOT_POOL = {min_building = 20, min_item = 0, building_count = {2, 6},  -- Anteile: Einstellungen nh-loot-…
    barrel_count = {20, 100},  -- gefüllte Fässer (User 2026-12-06)
    -- weniger als min_kinds Sorten (Spielbeginn) → dazu diese Start-Ware
    min_kinds = 8, starter = {"assembling-machine-1", "electric-mining-drill", "lab", "gun-turret", "radar",
      "steam-engine", "medium-electric-pole", "fast-inserter", "long-handed-inserter", "splitter", "stone-wall",
      "piercing-rounds-magazine", "steel-plate", "electronic-circuit", "automation-science-pack"},
    junk = {["pistol"] = true, ["light-armor"] = true, ["shotgun"] = true, ["landfill"] = true, ["raw-fish"] = true,
      ["iron-chest"] = true, ["wooden-chest"] = true, ["stone-furnace"] = true, ["burner-mining-drill"] = true,
      ["burner-inserter"] = true, ["small-electric-pole"] = true, ["pipe"] = true, ["pipe-to-ground"] = true,
      ["transport-belt"] = true, ["inserter"] = true, ["boiler"] = true, ["offshore-pump"] = true,
      ["empty-barrel"] = true, ["barrel"] = true, ["rail"] = true}},
  -- Sammel-Reparatur (scripts/mass-repair.lua): Gebäude zugleich je Forschungsstufe, Lebenspunkte je Sekunde
  MASS_REPAIR = {count = {3, 6, 12}, heal = 60},
  -- Reparaturknopf (scripts/ship-repair.lua): Sofort-Zuschlag auf alle Kosten, ein Reparaturset je pack_hp Lebenspunkte
  SHIP_REPAIR = {surcharge = 0.25, pack = "repair-pack", pack_hp = 300},
  HIVE_TROOPS = {own = 0.2, top_band = 0.8},
  SWARM = {after = 10, warn = {60, 10, 1}, call_delay = {30, 60}, units = 30, ring = {20, 40}, duration = 25,
    evac_wait = 12},
  -- Funde auf Plätzen (scripts/finds.lua, Stufe 4): Anzahl je Mission, Abstand hinter der Sperrzone (margin + bis
  -- spread Felder), Arten mit Gewicht. Dorf: Angebote am Markt, Belagerung (Chance, Trupp, Zeit, Ruf bei Rettung).
  -- Absturz: Überlebende (Soldaten-Items). Lager: Chance auf Wachen. Brutstätte: alle brood_every min ein Geschütz
  -- mehr bis brood_max. Erz: Radius, Menge je Feld. Funkbake: Figur bis beacon_range Felder → Spur.
  -- Stelle (User 2026-12-08: „viel zu nahe, sollen random auftauchen und an random Orten“): beliebige Richtung,
  -- Abstand margin + spread[1..2] Felder hinter der Sperrzone; jeder Fund taucht erst appear Minuten (zufällig) nach
  -- dem Öffnen auf.
  FINDS = {count = {1, 3}, margin = 60, spread = {60, 700}, appear = {0, 40},
    kinds = {{"village", 20}, {"crash", 20}, {"camp", 20}, {"brood", 12}, {"ore", 14}, {"beacon", 14}, {"smuggler", 10}},
    village_offers = 4, siege_chance = 0.4, siege_units = 8, siege_time = 5 * 3600, siege_trigger = 120, village_rep = 8,
    survivors = {3, 8}, camp_guard = 0.5, brood_every = 8, brood_max = 12,
    ore_radius = 7, ore_amount = {20000, 60000}, beacon_range = 8, land_search = 80,
    -- Schwarzmarkt der Piraten (Schmuggler-Versteck): Preise in Hive-Kernen/-Daten × price je Ruf-Stufe
    -- (Ware wie beim Händler, Stufe + quality_up, Budget × size, Preis × markup × price[Ruf-Stufe])
    pirates = {offers = 4, quality_up = 3, size = 1.5, markup = 1.5, weapon_chance = 0.6, weapon = {18, 30}, mercs = 6,
      mercs_price = 8, price = {hated = 0.6, bad = 0.8, neutral = 1.2, good = 1.6}}},
  -- Spurenbuch (scripts/intel.lua, Stufe 3): Chancen je Quelle, Händlerpreis einer Spur, gemerkte Einträge je Force.
  INTEL = {radio = 0.25, wreck = 0.5, scan = 0.5, trader_price = {name = "nh-hive-data", count = 10}, keep = 30},
  -- Erster Auftrag (Stufe 2, User 2026-12-05: „von Anfang an verfügbar, Belohnung Silo + ein paar Satelliten“):
  -- erscheint `delay` Minuten nach Spielbeginn im Hive-Fenster, Mission Stufe `tier` auf dem Planeten des Spielers.
  FIRST_JOB = {delay = 3, tier = 0, reward = {{name = "nh-satellite-launcher", count = 1}, {name = "nh-recon-satellite", count = 3}}},
  -- Ruf bei Zivilen (scripts/reputation.lua): −100 … +100. kill/rescue je Schiff, recover_per_hour Richtung 0.
  -- Händlerpreise: bei −100 × (1 + price_bad), bei +100 × (1 − price_good). Ab bounty_below Kopfgeldjäger alle
  -- bounty_every Minuten (Zeitraffer gilt), Klasse nach Fortschritt (bounty_class: ab Stufe), bleiben bounty_stay min.
  REPUTATION = {min = -100, max = 100, kill = -30, rescue = 15, recover_per_hour = 6, bounty_below = -40,
    price_bad = 0.5, price_good = 0.1, bounty_every = {30, 50}, bounty_first = {5, 10}, bounty_stay = 20,
    bounty_class = {{0, {"class:bounty-frigate", "class:frigate"}}, {3, {"class:bounty-destroyer", "class:destroyer"}},
      {6, {"class:bounty-cruiser", "class:cruiser"}}}, bounty_loot = 3,
    -- Kopfgeldjäger überarbeitet (User 2026-12-07: „sollten auch bei gutem Karma kommen, einfach viel seltener“):
    -- Abstand je Ruf-Stufe (Minuten), frühestens bounty_after Minuten nach Spielbeginn; bei neutralem/gutem Ruf hat die
    -- Hive das Kopfgeld ausgesetzt. Freikaufen: Hive-Kerne cores + per_tier × Fortschritt, bei „hated“ × hated.
    bounty_by_level = {hated = {30, 50}, bad = {60, 90}, neutral = {120, 180}, good = {240, 360}}, bounty_after = 60,
    bounty_buyout = {cores = 5, per_tier = 3, hated = 1.5}},
  TRADER = {
    title = "Händler",
    first = {90, 150}, every = {180, 240}, stay = 60, min_stay = 5 * 3600, warn = 5,
    offers = 6, min_value = 4, max_count = 10, budget = 400, budget_exp = 1.5, markup = 1.6, split_at = 1500,
    -- Aufbau je Besuch (User, 2026-12-04: „8 Waren pro Besuch mit einem Sale-Angebot“): slots.big große Gebäude +
    -- slots.special Sonderware + 1 Ausrüstung + 1 Massenware; eine davon ist ein Sonderangebot (sale: Rabatt min–max).
    slots = {big = 4, special = 2}, gear_count = {2, 8}, sale = {0.3, 0.5},
    -- „Händler fortschicken“: Rückkehr nach so vielen Minuten (User, 2026-12-03: „ungefähr 60 min“)
    recall = {55, 65},
    -- Zusätzlich nach jeder Mission und jedem `outposts_per_visit`. Außenposten (User, 2026-12-04), nach `call_delay` s
    outposts_per_visit = 2, call_delay = 30,
    -- Preisdeckel je Angebot = Budget × max_over (Rohwert), Sonderware darf × special_over darüber
    max_over = 4, special_over = 2,
    bulk_count = {bulk = {20, 50}, tiles = {100, 300}, ammo = {100, 400}},
    -- Sonderware (User: „gern Nomad-Böden, Waffen oder Kasernen – kreativ, gut, eher teuer“): nur, was es gibt.
    -- count = Menge, value = Rohwert je Stück (sonst aus dem Rezept), hive = Mindestanteil Hive-Beute,
    -- min_tier = ab Fortschritt, normal = ohne Qualität (Einheiten/Adern).
    specials = {
      {name = "nh-hive-gatling", count = {1, 2}, value = 3000, hive = 0.5, weight = 8, min_tier = 2},
      {name = "nh-hive-laser", count = {1, 2}, value = 4000, hive = 0.5, weight = 6, min_tier = 3},
      {name = "nh-hive-rocket", count = {1, 1}, value = 5000, hive = 0.5, weight = 4, min_tier = 4},
      {name = "nh-hive-flamer", count = {1, 1}, value = 4000, hive = 0.5, weight = 4, min_tier = 3},
      {name = "nh-hive-tesla", count = {1, 1}, value = 7000, hive = 0.5, weight = 3, min_tier = 6},
      {name = "nh-hive-shield", count = {1, 1}, value = 6000, hive = 0.5, weight = 3, min_tier = 4},
      {name = "nh-ally-barracks", count = {1, 1}, weight = 10},
      {name = "nh-shield-generator", count = {1, 2}, weight = 10, min_tier = 2},
      {name = "nh-shield-capacitor", count = {1, 1}, weight = 6, min_tier = 3},
      {name = "nh-breaker-mortar", count = {2, 4}, weight = 8},
      {name = "nh-ally-soldier", count = {10, 20}, weight = 6, normal = true},
      {name = "nh-ad-terminator", count = {4, 8}, weight = 4, normal = true, min_tier = 3},
      {name = "nh-av-tank", count = {2, 3}, weight = 5, normal = true, min_tier = 2},
      {name = "ncs-jump-drive", count = {1, 1}, value = 6000, weight = 4, min_tier = 4},
      {name = "ncs-promethium-thruster", count = {1, 2}, value = 3000, weight = 4, min_tier = 6},
      {name = "ncs-large-cargo-bay", count = {2, 4}, weight = 8, min_tier = 4},
      {name = "ncs-orbital-cannon", count = {1, 1}, value = 5000, weight = 4, min_tier = 4},
      {name = "ncs-matter-recombinator", count = {1, 2}, weight = 5, min_tier = 4},
      {name = "ncs-uranium-vein", count = {1, 1}, value = 4000, weight = 4, normal = true, min_tier = 3},
      {name = "ncs-tungsten-vein", count = {1, 1}, value = 4000, weight = 4, normal = true, min_tier = 4},
      {name = "ncs-calcite-vein", count = {1, 1}, value = 3000, weight = 4, normal = true, min_tier = 4},
      {name = "ncs-scrap-vein", count = {1, 1}, value = 3000, weight = 4, normal = true, min_tier = 4},
      {name = "ncs-lithium-source", count = {1, 1}, value = 4000, weight = 3, normal = true, min_tier = 6},
      {name = "ncs-fluorine-source", count = {1, 1}, value = 4000, weight = 3, normal = true, min_tier = 6},
      {name = "ncs-oil-source", count = {1, 1}, value = 3000, weight = 4, normal = true, min_tier = 3},
      {name = "ncs-promethium-foundation", count = {50, 100}, value = 60, weight = 4, min_tier = 7},
      {name = "ncs-bio-foundation", count = {100, 200}, weight = 5, min_tier = 5},
      {name = "ncs-jellynut-foundation", count = {100, 200}, weight = 4, min_tier = 5},
      -- Becken (User, 2026-12-03: „voll cool, aber extrem gut – etwas teurer“): weniger Stück, deutlich teurer
      {name = "ncs-lava-pool", count = {10, 20}, value = 160, hive = 0.25, weight = 4, min_tier = 4},
      {name = "ncs-ammonia-pool", count = {10, 20}, value = 160, hive = 0.25, weight = 4, min_tier = 6},
      -- ERM (User, 2026-12-04: spielbare ERM-Gebäude/-Einheiten auch beim Händler). Anteil `hive` wird mit dem
      -- Fraktions-Item (`pay`) statt Hive-Kernen bezahlt; Zerg (keine Eier mehr als Beute) und Terraner → Hive-Beute.
      {name = "enemy_erm_zerg--controllable--hatchery", count = {1, 1}, value = 6000, hive = 0.4,
        weight = 4, min_tier = 3},
      {name = "enemy_erm_zerg--controllable--zergling", count = {10, 20}, value = 60, hive = 0.3,
        weight = 4, normal = true, min_tier = 1},
      {name = "enemy_erm_zerg--controllable--hydralisk", count = {5, 10}, value = 150, hive = 0.3,
        weight = 3, normal = true, min_tier = 2},
      {name = "enemy_erm_zerg--controllable--ultralisk", count = {1, 3}, value = 900, hive = 0.3,
        weight = 2, normal = true, min_tier = 5},
      {name = "enemy_erm_toss--controllable--nexus", count = {1, 1}, value = 6000, hive = 0.4,
        pay = "enemy_erm_toss--crystal", weight = 4, min_tier = 3},
      {name = "enemy_erm_toss--controllable--zealot", count = {5, 10}, value = 150, hive = 0.3,
        pay = "enemy_erm_toss--crystal", weight = 4, normal = true, min_tier = 1},
      {name = "enemy_erm_toss--controllable--dragoon", count = {3, 6}, value = 250, hive = 0.3,
        pay = "enemy_erm_toss--crystal", weight = 3, normal = true, min_tier = 2},
      {name = "enemy_erm_toss--controllable--archon", count = {1, 3}, value = 900, hive = 0.3,
        pay = "enemy_erm_toss--crystal", weight = 2, normal = true, min_tier = 5},
      {name = "erm_terran--barrack", count = {1, 1}, value = 3000, weight = 3, min_tier = 2},
      {name = "erm_terran--bunker-turret--mk1", count = {2, 4}, value = 600, weight = 4, min_tier = 1},
      {name = "erm_terran--marine--mk1", count = {10, 20}, value = 60, weight = 4, normal = true, min_tier = 1},
      {name = "erm_terran--siege_tank", count = {2, 3}, value = 800, weight = 2, normal = true, min_tier = 4},
    },
    -- Rohwert eines Fraktions-Items (Bezahlung der ERM-Sonderware)
    pay_value = {["enemy_erm_toss--crystal"] = 60, ["enemy_erm_redarmy--organ"] = 60},
    -- Protoss-Kristalle (User, 2026-12-05): einmal je Besuch `count` Kristalle einsetzen → alle Waren um `off` günstiger.
    crystal = {item = "enemy_erm_toss--crystal", count = 20, off = 0.2},
    -- Organe der Roten Armee (User, 2026-12-05: „Händler kauft sie ab für Zeug, das er sonst verlangt – Währung“):
    -- je Besuch eine zufällige Zahlungsware, Rohwert `value` je Organ; verkauft wird in Schritten von `step`.
    organ = {item = "enemy_erm_redarmy--organ", value = 100, step = 10},  -- User 2026-12-05: „mehr wert“ (40 → 100)
    quality = {{"uncommon", 40, -2}, {"rare", 32, 0}, {"epic", 18, 2}, {"legendary", 6, 1.5}},
    qmult = {normal = 1, uncommon = 2.5, rare = 5, epic = 10, legendary = 25},
    core_value = 150, data_value = 120, max_hive = 40, loot_cores = 30,
    currencies = {"iron-plate", "copper-plate", "steel-plate", "plastic-bar", "electronic-circuit", "advanced-circuit",
      "processing-unit", "engine-unit", "electric-engine-unit", "battery", "low-density-structure", "rocket-fuel",
      "tungsten-plate", "holmium-plate", "superconductor", "carbon-fiber", "supercapacitor", "lithium-plate",
      "quantum-processor"}
  },

  -- Aufklärungssatellit (User, 2026-12-03: überall hinschicken, Reisezeit und Treibstoff nach Entfernung, keine
  -- Lebensdauer): Scan bis zur Ortung der Kolonien (mit Zeitraffer), Zeit bis zum Abschuss über einem Hive-Ort mit
  -- lebender Station. Entfernung = Abstand auf der Sternenkarte × SAT_KM.
  SAT_SCAN = 5 * 60 * 60,
  SAT_SHOT_DOWN = 2 * 60 * 60,
  SAT_SPEED = {20, 40, 70, 110, 160, 220},  -- Felder je Sekunde beim Steuern, je Stufe Antrieb (0–5)
  SAT_TRAVEL_MULT = {1, 1.5, 2, 3, 4, 5},    -- Reisetempo je Stufe Antrieb (0–5)
  SAT_FUEL_MULT = {1, 0.8, 0.65, 0.5},       -- Treibstoff je Start, je Stufe Treibstoff-Effizienz (0–3)
  SAT_BOMB = {fall = 60},                     -- Clusterbombe: Abwurf-Höhe (Felder nördlich, sichtbarer Fall)
  SAT_KM = 1000,                  -- km je Einheit der Sternenkarte
  SAT_TRAVEL = {base = 60, per_1000km = 11, here = 10},  -- Sekunden Reisezeit (÷ SAT_TRAVEL_MULT); Nauvis → Aquilo ~5 min (User)
  SAT_FUEL = {rocket = {base = 2, per_1000km = 1}, fluid = {base = 200, per_1000km = 50}},  -- je Start
  SAT_SIGNAL_BONUS = 0.1          -- Signalanalyse: +10 % Entdeckungs-Chance je Stufe (Kolonien)
}

-- Spielweise aus den Mod-Einstellungen (settings.lua): config.opt("invasions") usw.; fehlt die Einstellung
-- (z. B. sehr alter Stand), gilt der Standard.
local OPT_DEFAULT = {frequency = 1, strength = 0, ["grace-hours"] = 0, loot = 1, ["troop-limit"] = 450,
  ["loot-goods"] = 1, ["loot-buildings"] = 50, ["loot-barrels"] = 15, ["loot-packed"] = false, ["loot-exclude"] = "",
  ["loot-quality"] = "progress", ["loot-q-normal"] = 50, ["loot-q-uncommon"] = 25, ["loot-q-rare"] = 14,
  ["loot-q-epic"] = 8, ["loot-q-legendary"] = 3}
-- Schonfrist (Einstellung nh-grace-hours): so lange ab Spielstart keine Schiffs-Angriffe, Invasionen, Überfälle.
local GRACE_BLOCKS = {["ship-attacks"] = true, invasions = true, raids = true}
function config.in_grace()
  local s = settings.global["nh-grace-hours"]
  return s ~= nil and game.tick < s.value * 216000
end
-- Munitionskosten im Schiffskampf als Faktor (Einstellung nh-combat-ammo-cost in Prozent, 50 = halb)
function config.ammo_cost()
  local s = settings.global["nh-combat-ammo-cost"]
  if s then return s.value / 100 end
  return config.COMBAT_AMMO_COST or 1
end

-- Text-Schlüssel für „Beute fliegt in den Hub“: mit Beute-Lager (Einstellung nh-loot-tab) die Fassung „<key>-tab“
-- (User 2026-12-10: „Chatnachricht wenn Loot kommt sagt noch Hub statt Loot-Tab“).
function config.loot_key(key)
  return config.opt("loot-tab") and key .. "-tab" or key
end

function config.opt(name)
  if GRACE_BLOCKS[name] and config.in_grace() then return false end
  local s = settings.global["nh-" .. name]
  if s == nil then
    if OPT_DEFAULT[name] ~= nil then return OPT_DEFAULT[name] end
    return true
  end
  return s.value
end

-- Abstände zwischen Hive-Ereignissen (eigene Fertigung, Überfälle, Missionen, Kolonien) nach der Einstellung
-- „Häufigkeit“: 2 = doppelt so oft. Vorlauf/Bauzeit bleibt.
function config.often(ticks)
  return math.max(60, math.floor(ticks / math.max(0.05, config.opt("frequency"))))
end

-- Stufe eines Hive-Schiffs mit der Einstellung „Stärke der Hive“ (−2 … +3), begrenzt auf die Leiter.
-- Dürfen Drohnen auf diesem Boden Fundament legen? (OFFEN B3, 2026-12-04): Das Fundament-Item erlaubt nur Wasser,
-- nicht Ammoniak-Ozean/Lava – mit Fundament-Geistern dort schwebten die Hive-Drohnen ewig. Eisplattform ginge auf dem
-- Ozean, trägt aber keine „schmelzbaren“ Gebäude (Roboport). Dort legt das Skript das Fundament selbst.
local ROBOT_FOUNDATION = {}
function config.robot_foundation(under)
  local v = ROBOT_FOUNDATION[under]
  if v == nil then
    v = false
    local it = prototypes.item["foundation"]
    local r = it and it.place_as_tile_result
    for _, tc in pairs(r and r.tile_condition or {}) do
      if (type(tc) == "string" and tc or tc.name) == under then v = true break end
    end
    if r and not r.tile_condition then v = true end
    ROBOT_FOUNDATION[under] = v
  end
  return v
end

function config.tier(t)
  return math.max(1, math.min(t + config.opt("strength"), #config.TIERS))
end

-- Wartezeiten durch den Zeitraffer der Einstellung `nh-time-scale` teilen (Test: z. B. 60 = 60-mal schneller).
-- Zufälliger Entwurf, dessen Feld `field` den Wert `value` hat (true = gesetzt), z. B. pick_design("civil",
-- "freighter") – Sonder-Schiffe aus tools/shipgen/specialgen.py. nil, wenn es keinen gibt.
local by_field = {}
function config.pick_design(field, value)
  local key = field .. "=" .. tostring(value)
  local l = by_field[key]
  if not l then
    l = {}
    for name, def in pairs(config.SHIPS) do
      if def[field] ~= nil and (value == true or def[field] == value) then l[#l + 1] = name end
    end
    table.sort(l)
    by_field[key] = l
  end
  return #l > 0 and l[math.random(#l)] or nil
end

-- Alters-Bonus einer Kolonie (Stufe 6): nur lebende Kolonien (nicht Mütter, nicht Missionen). Liest storage direkt,
-- damit auch Module ohne hive-sites (invasions) ihn nutzen können.
function config.colony_age_bonus(parent)
  local site = parent and storage.nh_sites and storage.nh_sites[parent]
  if not (site and site.founded_at and not site.destroyed and (site.role or "colony") == "colony") then return 0 end
  for _, m in pairs(config.MOTHERS) do if m == parent then return 0 end end
  local c = config.COLONY
  return math.min(c.age_max, math.floor((game.tick - site.founded_at) / config.ticks(c.age_every * 3600)))
end

function config.ticks(t)
  local scale = settings.global["nh-time-scale"] and settings.global["nh-time-scale"].value or 1
  return math.max(60, math.floor(t / scale))
end

-- Schiffsentwuerfe aus dem Generator (tools/shipgen, andere Sitzung): ueberschreiben Platzhalter gleichen Namens.
local ok_designs, designs = pcall(require, "scripts.ship-designs")
if ok_designs and type(designs) == "table" then
  for name, def in pairs(designs) do config.SHIPS[name] = def end
end

-- Basen und Wachstums-Bauteile aus dem Generator (tools/shipgen, andere Sitzung), Datei scripts/base-designs.lua:
-- class = "base" (planet, role = "mother" | "colony" | "mission") oder class = "module" (weight, size).
-- Fehlt die Datei, gibt es nur die festen Entwürfe.
local ok_bases, bases = pcall(require, "scripts.base-designs")
if ok_bases and type(bases) == "table" then
  for name, def in pairs(bases) do config.SHIPS[name] = def end
end

-- Schiffe in alten Spielständen können Entwürfe tragen, die ein neuer Generator-Lauf umbenannt hat
-- („battleship-gabel-belagerer-02“): Werte und Beute dann von einem Entwurf derselben Klasse (immer derselbe).
local class_default
setmetatable(config.SHIPS, {__index = function(ships, name)
  local cls = type(name) == "string" and name:match("^(%a+)%-%a+%-%a+%-%d+$")
  if not cls or not (config.CLASS_INDEX and config.CLASS_INDEX[cls]) then return nil end
  if not class_default then
    class_default = {}
    for key, def in pairs(ships) do
      local c = def.class
      if c and not def.faction and key:match("^(%a+)%-") == c and (not class_default[c] or key < class_default[c]) then
        class_default[c] = key
      end
    end
  end
  return class_default[cls] and rawget(ships, class_default[cls]) or nil
end})

-- Generator-Entwürfe speichern ihre Gebäude gepackt (`ents`, Liste von Text-Stücken, spart bei 400 Entwürfen viel
-- Speicher und Ladezeit): "name,u,v,richtung[,alt[,m]]" je Gebäude, ';' dazwischen. Erst bei Bedarf entpackt
-- (def.entities, bleibt danach im Entwurf). Gibt den Entwurf zurück.
function config.unpack(def)
  if not def or def.entities or not def.ents then return def end
  local text = type(def.ents) == "table" and table.concat(def.ents) or def.ents
  local out = {}
  for rec in string.gmatch(text, "[^;]+") do
    local f = {}
    for part in string.gmatch(rec .. ",", "([^,]*),") do f[#f + 1] = part end
    out[#out + 1] = {name = f[1], u = tonumber(f[2]), v = tonumber(f[3]), direction = tonumber(f[4]) or 0,
      alt = (f[5] and f[5] ~= "") and f[5] or nil, mod = f[6] == "m" or nil}
  end
  def.entities = out
  return def
end

-- Eintrag oder Liste auflösen: erster vorhandener Name; "class:<k>" = zufälliger Entwurf dieser Klasse.
-- Nur zur Laufzeit aufrufen (math.random).
local by_class
function config.resolve(entry)
  if entry == nil then return nil end
  if type(entry) == "table" then
    for _, e in ipairs(entry) do
      local r = config.resolve(e)
      if r then return r end
    end
    return nil
  end
  local cls = entry:match("^class:(.+)$")
  if not cls then return config.SHIPS[entry] and entry or nil end
  if not by_class then
    by_class = {}
    for name, def in pairs(config.SHIPS) do
      -- Fraktions-Schiffe (ERM) nur über faction-ships.pick, nie als Hive-Schiff einer Klasse
      if def.class and def.class ~= "base" and def.class ~= "module" and not def.faction then
        by_class[def.class] = by_class[def.class] or {}
        table.insert(by_class[def.class], name)
      end
    end
    for _, l in pairs(by_class) do table.sort(l) end
  end
  local l = by_class[cls]
  return l and #l > 0 and l[math.random(#l)] or nil
end

-- Anzeigename eines Ortes: localised_name des Prototyps (z. B. Plätze „Nauvis 1“ = nh-slot mit Planetenname),
-- sonst der übliche Locale-Schlüssel. Vorher stand bei den Plätzen „Unknown key: space-location-name.nh-hive-…“.
function config.loc_name(location)
  local proto = location and prototypes.space_location[location]
  if proto then return proto.localised_name end
  return {"space-location-name." .. tostring(location)}
end

-- Qualität eines Hive-Waffen-Funds nach Fortschrittsstufe `tier` (+ `bonus`).
config.HIVE_WEAPON_SET = {}
for _, w in pairs(config.HIVE_WEAPONS) do config.HIVE_WEAPON_SET[w[1]] = true end
function config.hive_weapon_quality(tier, bonus)
  local t = math.max(0, math.min(8, (tier or 4) + (bonus or 0)))
  local total, list = 0, {}
  for _, q in pairs(config.HIVE_WEAPON_QUALITY) do
    local w = math.max(1, q[2] + q[3] * t)
    if prototypes.quality[q[1]] then list[#list + 1] = {q[1], w}; total = total + w end
  end
  local r = math.random() * total
  for _, q in pairs(list) do
    r = r - q[2]
    if r <= 0 then return q[1] end
  end
  return "normal"
end

-- Qualität von Zufallsbeute (Einstellung nh-loot-quality): progress = nach Fortschritt (early: EARLY_RAID.quality,
-- sonst wie Hive-Waffen), full = von Anfang an bis legendär, none = nur normal, custom = eigene Anteile.
-- Hive-Waffen selbst bleiben bei config.hive_weapon_quality.
function config.loot_quality(tier, early)
  local mode = config.opt("loot-quality")
  if mode == "none" then return "normal" end
  local steps, list = config.EARLY_RAID.quality, nil
  if mode == "custom" then
    list = {}
    for _, q in ipairs{"normal", "uncommon", "rare", "epic", "legendary"} do
      list[#list + 1] = {q, config.opt("loot-q-" .. q)}
    end
  elseif mode == "full" then
    list = steps[#steps]
  elseif early then
    list = steps[1]
    for _, w in ipairs(steps) do if (tier or 0) >= w.from then list = w end end
  else
    return config.hive_weapon_quality(tier)
  end
  local total = 0
  for _, q in ipairs(list) do if prototypes.quality[q[1]] then total = total + q[2] end end
  local r = math.random() * total
  for _, q in ipairs(list) do
    if prototypes.quality[q[1]] and q[2] > 0 then
      r = r - q[2]
      if r <= 0 then return q[1] end
    end
  end
  return "normal"
end

-- Beute der Missions-Art eines Basis-Entwurfs (MISSION_TYPE_LOOT, sonst `loot` des Entwurfs).
function config.mission_loot(def)
  if not def then return {} end
  return def.mission and config.MISSION_TYPE_LOOT[def.mission] or def.loot or {}
end

-- Qualität eines Gebäudes auf einem Hive-Schiff der Klassenstufe `tier` (1–7), sonst nil (= normal).
function config.hive_ship_quality(tier)
  local cfg = config.HIVE_SHIP_QUALITY
  if math.random() >= cfg.chance then return nil end
  local list = {}
  for _, q in pairs((tier or 1) <= cfg.low_until and cfg.low or cfg.high) do
    if prototypes.quality[q] then list[#list + 1] = q end
  end
  return list[1] and list[math.random(#list)] or nil
end

-- Beuteliste: Hive-Waffen ohne Qualität einzeln mit gewürfelter Qualität ({name, count} oder {name =, count =}).
function config.hive_quality_loot(list, tier, bonus)
  local out = {}
  for _, it in pairs(list or {}) do
    local name, count, q = it.name or it[1], it.count or it[2], it.quality or it[3]
    if config.HIVE_WEAPON_SET[name] and not q then
      for _ = 1, count do out[#out + 1] = {name = name, count = 1, quality = config.hive_weapon_quality(tier, bonus)} end
    else
      out[#out + 1] = it
    end
  end
  return out
end

-- Zufällige Hive-Waffe nach HIVE_WEAPONS (nur vorhandene Prototypen).
function config.random_hive_weapon()
  local total, list = 0, {}
  for _, w in pairs(config.HIVE_WEAPONS) do
    if prototypes.item[w[1]] then list[#list + 1] = w; total = total + w[2] end
  end
  if total == 0 then return nil end
  local r = math.random() * total
  for _, w in pairs(list) do
    r = r - w[2]
    if r <= 0 then return w[1] end
  end
  return list[#list][1]
end

-- Truppen-Höchstzahl je Force (Einstellung nh-troop-limit, sonst ALLIES.per_force).
function config.troop_limit()
  local s = settings.global["nh-troop-limit"]
  return s and s.value or config.ALLIES.per_force
end

-- Inventare eines Schiffs zum Bezahlen (User 2026-12-11: „alles auch aus den Kisten möglich“): Hub zuerst, dann alle
-- Kisten (auch Logistik-Kisten) der Force auf der Plattform, außer eigenen nh-Gebäuden (Satelliten-Silo …).
function config.ship_inventories(platform)
  local invs = {}
  if not (platform and platform.valid and platform.hub and platform.hub.valid) then return invs end
  invs[1] = platform.hub.get_inventory(defines.inventory.hub_main)
  for _, e in pairs(platform.surface.find_entities_filtered{type = {"container", "logistic-container"},
      force = platform.force}) do
    if e.name:sub(1, 3) ~= "nh-" then
      local inv = e.get_inventory(defines.inventory.chest)
      if inv and inv.valid then invs[#invs + 1] = inv end
    end
  end
  return invs
end

-- Einsatzzentrale, selbst mitfliegen (scripts/command-ride.lua, docs/plan-einsatzzentrale.md)
-- Normaler Absturz-Start ohne Schiff: Start „vanilla“ oder „nomad“ ohne die Mod Nomad (scripts/start.lua).
function config.vanilla_start()
  local st = storage.nh_start
  return st ~= nil and (st.mode == "vanilla" or st.no_nomad == true)
end

config.COMMAND_RIDE = {
  near = 24,          -- so nah (Felder) muss man körperlich an der Zentrale stehen
  board_reach = 6,    -- Einsteigen in eine gelandete Kapsel
  far = 30,           -- ist die nächste Kapsel weiter weg, darf man eine neue anfordern
  camera_lead = 18,   -- Kamera höchstens so weit von der Landestelle, während die Kapsel anfliegt
  zoom = 0.8, zoom_min = 0.45, zoom_max = 1.6,
  home_near = 100,    -- am eigenen Planeten so nah an einer Zentrale: wieder zu Hause, kein Rufen mehr
  grace = 120,        -- Ticks ohne Rückmeldung der Kapsel, dann setzt das Skript den Spieler selbst ab
}

-- Beute-Menge (Einstellung nh-loot): Hive-Kerne und Hive-Daten × Faktor, zufällig gerundet (loot-fly normalize).
config.LOOT_SCALED = {["nh-hive-core"] = true, ["nh-hive-data"] = true}
function config.loot_count(name, count)
  if not config.LOOT_SCALED[name] then return count end
  local x = count * config.opt("loot")
  local n = math.floor(x)
  if math.random() < x - n then n = n + 1 end
  return n
end

-- Meldungen im Chat (Einstellung nh-messages je Spieler): "all", "important" (ohne INFO) oder "alarms" (nur ALARM).
-- Schlüssel ohne Eintrag gelten als wichtig; Einträge mit "-" am Ende sind Präfixe.
-- User 2026-12-10: „nur notwendige Sachen als Chat, momentan sehr überwältigend“ → Grundeinstellung "important",
-- alles, was die Gefechtsleiste, Wrack-Leiste oder ein Fenster schon zeigt, ist Info.
local MSG_ALARM = {"fight-warning", "threat-minute", "invasion-pods", "invasion-landing",
  "invasion-crash", "early-raid", "ship-arrived", "hive-defends", "mothership-lost", "trader-attacked",
  "counter-strike", "sat-in-danger", "shield-failed", "civil-under-attack", "bounty-arrived-", "wanderer-arrived", "wanderer-attacked", "find-village-siege",
  "swarm-warn", "swarm-arrived", "swarm-called", "emergency-", "pursuit-start", "pursuit-arrive", "hive-sortie"}
local MSG_INFO = {"threat-reminder", "threat-waiting", "sat-launched", "sat-launched-bomb", "sat-arrived", "jump-started",
  "jump-done", "trader-bought", "trader-crystal-done", "trader-organ-sold", "vault-sent-", "ally-landed", "ally-reboarded", "ally-evacuated", "ally-adopted-droids",
  "hive-skill-learned", "slot-wipe-later", "mission-briefing", "mission-chain-info", "trader-leaving", "trader-called",
  "salvage-", "hive-no-land", "hive-shield-overloaded", "hive-shield-failed", "power-lost", "sat-bomb-dropped",
  "colony-ship-stopped", "civil-left", "civil-fled", "job-accepted", "find-found", "deal-done-", "bounty-bought", "wanderer-left", "wanderer-taken",
  -- Kampf (steht in der Gefechtsleiste)
  "fight-started", "fight-started-lanes", "fight-won", "fight-withdrew", "fight-plundered-", "emergency-hub-open",
  "emergency-hub-closed", "emergency-recharge", "emergency-escape-stopped", "pursuit-lost", "ally-sortie", "ally-limit",
  -- Wracks (Wrack-Leiste)
  "wreck-start", "wreck-warning", "wreck-empty", "wreck-gone",
  -- Nebensachen
  "win-course-arrived", "gd-launched-chat", "gd-pod-return", "gd-pod-waiting", "cc-launched-chat", "cc-pod-return", "cc-evacuated", "intel-empty", "sat-no-hive",
  "sat-hive-destroyed", "hive-skill-learned-hidden", "menace-up-factions", "colony-stronger", "early-raid-loot",
  "slot-wiped", "hive-rebuild-gave-up", "threat-idle-started", "invasion-cleared", "erm-destroyed", "hive-gone",
  "find-brood-destroyed", "mission-chain-", "loot-waiting", "civil-rescued"}
local function msg_set(list)
  local exact, prefix = {}, {}
  for _, k in pairs(list) do
    if k:sub(-1) == "-" then prefix[#prefix + 1] = "nomad-hive." .. k else exact["nomad-hive." .. k] = true end
  end
  return function(key)
    if exact[key] then return true end
    for _, p in pairs(prefix) do if key:sub(1, #p) == p then return true end end
    return false
  end
end
local is_alarm, is_info = msg_set(MSG_ALARM), msg_set(MSG_INFO)
local level_cache = {}
function config.msg_level(msg)
  local key = type(msg) == "table" and type(msg[1]) == "string" and msg[1] or ""
  local l = level_cache[key]
  if not l then
    l = is_info(key) and "info" or is_alarm(key) and "alarm" or "important"  -- Info zuerst: genaue Info-Einträge vor Alarm-Präfixen
    level_cache[key] = l
  end
  return l
end

-- Statt force.print/game.print: druckt nur bei Spielern, die diese Art Meldung sehen wollen.
-- `target` = LuaForce oder game; `opts` wie bei LuaPlayer.print.
-- Funk-Fenster (Zivilschiffe, Kopfgeldjäger, Wanderer) oben rechts statt in der Mitte (User 2026-12-07). `width` =
-- feste Breite des Rahmens in GUI-Pixeln (ohne Skalierung), damit die Lage vor dem ersten Zeichnen stimmt.
function config.place_radio(player, frame, width)
  local sc = player.display_scale or 1
  frame.style.width = width
  frame.location = {x = math.max(0, math.floor(player.display_resolution.width - (width + 12) * sc)),
    y = math.floor(12 * sc)}
end

function config.tell(target, msg, opts)
  if not target then return end
  local players = (target == game) and game.connected_players or target.connected_players
  local level = config.msg_level(msg)
  if storage.nh_msglog then log("[nh-msg] " .. level .. " " .. tostring(type(msg) == "table" and msg[1] or msg)) end
  for _, p in pairs(players) do
    local s = p.mod_settings["nh-messages"]
    local want = s and s.value or "all"
    if level == "alarm" or want == "all" or (want == "important" and level == "important") then
      if opts then p.print(msg, opts) else p.print(msg) end
    end
  end
end

-- Vom Skript gesteuerte Seite im Schiffskampf (Hive oder Zivil): feuert von selbst, Munition frei, Hub als Ziel.
function config.is_ai(force)
  return force and (force.name == config.FORCE or force.name == config.CIVIL_FORCE or force.name == config.BOUNTY_FORCE
    or force.name == "nh-wanderer") or false
end

-- Wrack-Chance bei `intact` (Anteil stehender Gebäude, 0..1; nil = unbekannt → Grundchance). 0 bei zu viel Schaden.
function config.wreck_chance(intact)
  local c = config.WRECK
  if not intact then return c.chance end
  if intact <= c.min_standing then return 0 end
  local k = (intact - c.min_standing) / (1 - c.min_standing)
  return c.chance + (c.chance_max - c.chance) * math.min(1, k)
end

-- Plätze ohne Ort (Planet der Rasse fehlt, z. B. ohne ERM) aus der Liste nehmen; im Daten-Teil gibt es keine Prototypen.
if prototypes and prototypes.space_location then
  local kept = {}
  for _, s in ipairs(config.SLOTS) do
    if prototypes.space_location["nh-hive-" .. s] then kept[#kept + 1] = s end
  end
  config.SLOTS = kept
end

return config
