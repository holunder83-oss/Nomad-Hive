-- Zahlen von Nomad Hive an einer Stelle.
local config = {
  FORCE = "nomad-hive",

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
      loot = {{name = "nh-hive-core", count = 2}, {name = "steel-plate", count = 50}}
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
      loot = {{name = "nh-hive-core", count = 6}, {name = "steel-plate", count = 100}, {name = "rocket", count = 20}}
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
      loot = {{name = "nh-hive-core", count = 20}, {name = "processing-unit", count = 50}, {name = "steel-plate", count = 200}}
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
    {"class:destroyer", "warship"}, {"class:cruiser", "warship"}},
  TIER_STEP_EVERY = 4,
  TRIGGERS = {
    -- klein, 5 min
    ["metallurgic-science-pack"] = {tier = 1, prep = 5},
    ["electromagnetic-science-pack"] = {tier = 1, prep = 5},
    ["agricultural-science-pack"] = {tier = 1, prep = 5},
    ["asteroid-reprocessing"] = {tier = 1, prep = 5},
    ["artillery"] = {tier = 1, prep = 5},
    ["planet-discovery-vulcanus"] = {tier = 1, prep = 5},
    ["planet-discovery-fulgora"] = {tier = 1, prep = 5},
    ["planet-discovery-gleba"] = {tier = 1, prep = 5},
    -- Giesserei: einfacher Kampf (User), bleibt leicht
    ["foundry"] = {tier = 1, prep = 10, fixed = true},
    -- mittel, 20 min
    ["mech-armor"] = {tier = 2, prep = 20},
    ["nuclear-power"] = {tier = 2, prep = 20, invasion = "pods"},
    ["biolab"] = {tier = 3, prep = 20, invasion = "crash"},
    ["cryogenic-science-pack"] = {tier = 3, prep = 20},
    -- schwer, 30 min
    ["fusion-reactor"] = {tier = 4, prep = 30, invasion = "landing"},
    ["railgun"] = {tier = 4, prep = 30},
    ["promethium-science-pack"] = {tier = 4, prep = 30}
  },

  -- Schiffskampf: alle FIRE_TICKS feuert jedes Geschuetz eine Salve (verbraucht 1 Munition beim Spieler,
  -- die Hive hat unbegrenzt). Geschosse kommen von oben, START_DISTANCE Felder ueber dem Ziel-Schiff.
  FIRE_TICKS = 60,
  START_DISTANCE = 30,
  -- Gatling: Anteil der Kugeln, die auf ein Geschuetz/einen Hangar zielen (Rest: irgendein Gebaeude),
  -- Streuung um den Zielpunkt (Felder), zusaetzliche Startentfernung fuer zeitversetzte Ankunft (Dauerfeuer).
  MILITARY_CHANCE = 0.4,
  SPREAD = 1.5,
  STAGGER = 25,
  SHOT_SPEED = 1.2,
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
  RAIL_DAMAGE = 1200,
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
  SHIELD_JOULES = 5000,
  SHIELD_CAP = 20000000,
  SHIELD_RADIUS = 12,
  SHIELD_RESTART = 0.25,

  -- Mauerbrecher-Moerser: alle MORTAR_EVERY Ticks eine Granate (1 Munition), zielt auf eine Mauer des Gegners
  -- (sonst irgendein Ziel), schlaegt bis MORTAR_SPREAD Felder daneben ein. Schaden im Radius: Mauern/Tore viel.
  MORTAR_EVERY = 240,
  MORTAR_SPREAD = 4,
  MORTAR_RADIUS = 3,
  MORTAR_WALL_DAMAGE = 300,
  MORTAR_OTHER_DAMAGE = 30,
  MORTAR_SPEED = 0.6,

  -- Enterer: Drohnen erscheinen so weit ausserhalb des Spielerschiffs, Angriffsradius um den Hub.
  DRONE_DISTANCE = 25,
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
  HUB_TOUGHNESS = {scout = 1, corvette = 1.5, frigate = 2, destroyer = 3, cruiser = 4, mission = 3, station = 3},
  -- Hive-Schilde: Generatoren der Hive laden ohne Akkus HIVE_SHIELD_REGEN J/s, solange sie Strom haben.
  HIVE_SHIELD_REGEN = 1000000,
  -- Zielwerkzeug: Raketen/Kanonen nehmen markierte Ziele immer zuerst, Streufeuer zu diesem Anteil.
  AIM_SPRAY = 0.3,

  -- Landesperrzone um eine Hive-Basis: weitestes Gebäude + NO_LAND_MARGIN Felder (nur weiche Landungen).
  NO_LAND_MARGIN = 30,

  -- Hive-Orte (nh-hive-<planet>): Art der Wachstation im Orbit und der Basis am Boden. Zum Test: SW-Gunship.
  -- Je Art eine Liste: die erste vorhandene zählt (Space-Warfare-Schiffe nur lokal, sonst Platzhalter).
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
  ALLIES = {capacity = 25, per_force = 150, guard = 80, home_radius = 12},
  -- Abwehr der Hive-Basis am Boden: beobachtet Sperrzone + `watch` Felder; alle `every` Ticks eine Welle aus
  -- `wave` + `per_tier` * tier_bonus neuen Einheiten (x1,5 näher als Sperrzone + `close`), höchstens `max_units`.
  DEFENCE = {watch = 200, every = 60 * 60, wave = 4, per_tier = 2, close = 40, max_units = 80},
  -- Invasionen (scripts/invasions.lua): Vorlauf x prep_factor; jede `every_nth` eigene Fertigung eines Hives wird
  -- eine Invasion seines Planeten (ab `min_buildings` Gebaeuden der Force dort). Arten je tier_bonus des Hives.
  INVASION = {
    prep_factor = 1.5, every_nth = 3, min_buildings = 20,
    kinds = {[0] = {"pods"}, [1] = {"pods", "crash"}, [2] = {"pods", "crash", "landing"}},
    pods = 4, pods_per_tier = 2, pod_units = {3, 5}, pod_distance = {40, 70},
    ship_distance = {40, 80},         -- Abstand des Landeplatzes zu deinen Gebaeuden (+ Schiffsgroesse)
    land_wait = 45 * 60,              -- bis das Schiff unten ist (T.H.U.D-Abstieg)
    survivors = 6, wave = 2, wave_every = 90 * 60, max_units = 40,
    biters_fight = true,              -- Beißer und Hive bekämpfen sich (User)
    nest_alert = 60, nest_guard = 40, -- Trupp näher als nest_alert an einem Nest → Beißer im Umkreis nest_guard greifen an
    stuck_ticks = 20 * 60,            -- Trupp 20 s ohne Bewegung und ohne Kampf = festgefahren, neues Ziel
    squad = 3,                        -- Einheiten je Trupp, wenn sie sich neue Ziele suchen
    search = {40, 120, 300, 1000, 3000, 10000},  -- Suchradien nach Zielen, nacheinander (klein = schnell)
    crash_loot = {{name = "nh-hive-core", count = 5}},
    landing_loot = {{name = "nh-hive-core", count = 12}}
  },
  -- Hive-Fahrzeuge (scripts/hive-vehicles.lua): Stärke-Bänder je tier_bonus (Anteil der nach Stärke sortierten
  -- Liste), Spinnen ab spider_min_bonus. Chance je Kapsel auf eine Fahrzeugkapsel, Fahrzeuge je Vorposten-Landung
  -- (zusätzlich), Chance je Vorposten-Welle, Wachen je Basis (+ tier_bonus), Abstand der Spinnen zum Ziel.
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
    assist = 90 * 60},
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
  EARLY_RAID = {first = {20, 30}, every = {45, 75}, min_gap = 20, trigger_delay = {3, 6},
    trigger_techs = {"military", "automation-2", "logistics-2", "oil-processing", "military-2", "advanced-circuit",
      "electric-energy-distribution-1", "military-3", "space-platform", "rocket-silo"},
    pods = {1, 2}, pods_per_tier = 0.5, units_per_tier = 0.3,
    min_buildings = 20, loot_kinds = {1, 2}, building_max = 4, stack_part = 0.25, theme_loot = 0.7,
    quality = {{"normal", 50}, {"uncommon", 25}, {"rare", 14}, {"epic", 8}, {"legendary", 3}}},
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
    scan_every = 5 * 3600, base_chance = 0.02, per_radar = 0.03, max_chance = 0.6},
  -- Missionen (Hive-Signal Alpha … Zeta): solange eine Mutter lebt, öffnet sich alle `every` Minuten (Zeitraffer
  -- gilt; erste nach `first`) ein freier Platz mit einem Hive-Vorposten (seed/station), sichtbar für alle.
  -- Zerstört → Beute (BASE_LOOT + loot), Ort weg, nach `cooldown` wieder frei. Höchstens `max_open` gleichzeitig.
  -- Plätze für Kolonien und Missionen: je Planet 3 („<planet>-1“ … „-3“ → Ort nh-hive-<planet>-<n>).
  SLOTS = {"nauvis-1", "nauvis-2", "nauvis-3", "vulcanus-1", "vulcanus-2", "vulcanus-3", "gleba-1", "gleba-2", "gleba-3",
    "fulgora-1", "fulgora-2", "fulgora-3", "aquilo-1", "aquilo-2", "aquilo-3"},
  -- Reisen zu den (versteckten) Hive-Orten nur über das Fenster: Dauer des Sprungs, Heimatplanet abweichend vom
  -- Gelände (Haupt-Hive liegt hinter Aquilo).
  JUMP_TICKS = 20 * 60,
  HOME = {prime = "aquilo"},
  -- Gelände der Missions-Orte und des Haupt-Hives (für generierte Basen je Planet, prototypes/hive-planets.lua).
  LOOK = {prime = "vulcanus"},
  MISSION = {first = {20, 40}, every = {90, 150}, max_open = 2, cooldown = 2 * 60 * 3600,
    -- Schwierigkeit und Belohnung nach Fortschritt (User, 2026-12-01): Stufe = höchster Fortschritt der Forces, die den
    -- Planeten haben (scripts/progress.lua, 0–8) + Aufschlag je Planet. Je Stufe (Index Stufe + 1): stärkste Schiffs-
    -- klasse der Missions-Schiffe (Wachstation darunter = Schiff dieser Klasse statt eigener Station), Anteil der
    -- Geschütze, die stehen bleiben, Faktor auf Hive-Beute, Bonus-Gebäude (Arten, Stück, beste Qualität).
    scale = {
      planet_add = {nauvis = 0, vulcanus = 0, gleba = 0, fulgora = 1, aquilo = 1},
      class_cap = {"scout", "scout", "corvette", "corvette", "frigate", "frigate", "destroyer", "cruiser", "cruiser"},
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
  BASE_DISTANCE = {colony = {200, 500}, mission = {250, 600}, mother = {450, 900}},
  BASE_LOOT = {{name = "nh-hive-core", count = 15}, {name = "nh-hive-data", count = 25}},  -- Basis zerstört
  -- Hive-Kerne je besiegtem Angriffsschiff nach Klasse (zusätzlich zur Beute des Entwurfs; die Generator-Entwürfe
  -- haben selbst keine Kerne). Nicht für Stationen und Missions-Schiffe – die haben eigene Beute.
  CLASS_LOOT = {scout = 2, corvette = 4, frigate = 7, destroyer = 11, cruiser = 16},

  -- Aufklärungssatellit: Lebensdauer (Spielzeit, ohne Zeitraffer), Warnung davor, Scan bis zur Ortung des Hives
  -- (mit Zeitraffer), Zeit bis zum Abschuss über einem Hive-Ort mit lebender Station.
  SAT_LIFE = 20 * 60 * 60 * 60,      -- Grund-Lebensdauer; je Stufe „Satelliten-Lebensdauer“ (1–4) + SAT_LIFE_STEP
  SAT_LIFE_STEP = 20 * 60 * 60 * 60, -- → höchstens 100 h
  SAT_WARN = 30 * 60 * 60,
  SAT_SCAN = 5 * 60 * 60,
  SAT_SHOT_DOWN = 2 * 60 * 60,
  SAT_SPEED = {20, 40, 70, 110},  -- Felder je Sekunde beim Steuern, je Stufe Antrieb (0–3)
  SAT_SIGNAL_BONUS = 0.1          -- Signalanalyse: +10 % Entdeckungs-Chance je Stufe (Kolonien)
}

-- Wartezeiten durch den Zeitraffer der Einstellung `nh-time-scale` teilen (Test: z. B. 60 = 60-mal schneller).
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

-- Nur lokal zum Testen: Schiffe aus Space Warfare (ohne Lizenz, nie veroeffentlichen).
-- Fehlt der Ordner test-ships, gibt es diese Arten einfach nicht.
local ok, sw = pcall(require, "test-ships.sw-ships")
if ok and type(sw) == "table" then
  for name, ship in pairs(sw) do
    if ship.bp_string and ship.bp_string ~= "" then
      config.SHIPS["sw-" .. string.lower(name)] = {
        attacker = true,
        duration = 10 * 60 * 60,
        blueprint = ship.bp_string,
        hangars = {{name = "nh-hangar"}},
        boarding = {every = 20 * 60, drones = 3, soldiers = 2},
        loot = {{name = "nh-hive-core", count = 4}, {name = "steel-plate", count = 100}}
      }
    end
  end
end

-- Space-Warfare-Schiffe (nur lokal) verlaengern die Stufenleiter der Angriffe nach oben.
-- (Space-Warfare-Schiffe werden nicht mehr automatisch benutzt; mit /nh-ship sw-<name> weiter testbar.)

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
      if def.class and def.class ~= "base" and def.class ~= "module" then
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

return config
