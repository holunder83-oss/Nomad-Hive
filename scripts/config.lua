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
      loot = {{name = "steel-plate", count = 50}, {name = "advanced-circuit", count = 20}}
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
      loot = {{name = "steel-plate", count = 100}, {name = "explosives", count = 50}, {name = "nh-breaker-shell", count = 20}}
    }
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
  HIVE_AMMO = {bullet = "firearm-magazine", rocket = "rocket", ["nh-mortar"] = "nh-breaker-shell", railgun = "railgun-ammo"},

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
  PIN_DISTANCE = 40
}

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
        loot = {{name = "steel-plate", count = 100}}
      }
    end
  end
end

return config
