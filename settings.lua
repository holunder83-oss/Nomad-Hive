data:extend{
  {
    -- Spielstart (User, 2026-12-04): Nomad-Mutterschiff, normaler Factorio-Start oder Kolonisator-Flotte (in Arbeit).
    -- scripts/start.lua, gilt nur für neue Spiele.
    type = "string-setting",
    name = "nh-start",
    setting_type = "startup",
    default_value = "destroyer",
    allowed_values = {"nomad", "vanilla", "colonizer", "destroyer"},  -- destroyer: Hive-Zerstörer (scripts/start-ship.lua)
    order = "a"
  },
  {
    -- Zeitraffer zum Testen: teilt alle Wartezeiten der Hive (Startkampf, Vorlauf, Verweildauer).
    type = "double-setting",
    name = "nh-time-scale",
    setting_type = "runtime-global",
    default_value = 1,
    minimum_value = 0.1,
    maximum_value = 600,
    order = "z"
  },
  {
    -- T.H.U.D von Anfang an (User, 2026-12-01): Trägheitsdämpfer früh und günstig, damit man die Hive-Orte
    -- (Nauvis 1–3 usw.) schon im frühen Spiel weich anfliegen, landen und wieder abheben kann.
    type = "bool-setting",
    name = "nh-early-thud",
    setting_type = "startup",
    default_value = true,
    order = "b"
  },
  {
    -- Schilde von Anfang an (User, 2026-12-04): Schildgenerator und Schild-Akku ab Spielstart baubar, günstiges
    -- Rezept ohne Hive-Daten (prototypes/shield.lua); die Forschung erforscht das Skript (control.lua).
    -- Upgrades und der große Kondensator bleiben Forschungen.
    type = "bool-setting",
    name = "nh-shields-start",
    setting_type = "startup",
    default_value = false,
    order = "b2"
  },
  {
    -- Hive-Wissenschaft nötig (User, 2026-12-04): aus = alle Nomad-Hive-Upgrades nur mit normaler Wissenschaft
    -- (data-final-fixes.lua nimmt das Hive-Paket aus allen Forschungen).
    type = "bool-setting",
    name = "nh-hive-science",
    setting_type = "startup",
    default_value = true,
    order = "b3"
  }
}

-- Spielweise (User, 2026-12-03: „Mod-Einstellungen, damit jeder so spielen kann, wie er will“). Alle runtime-global:
-- jederzeit im laufenden Spiel änderbar. Gelesen über config.opt("<name ohne nh->").
local function flag(name, order, default)
  return {type = "bool-setting", name = "nh-" .. name, setting_type = "runtime-global",
    default_value = default ~= false, order = "c" .. order}
end
data:extend{
  flag("ship-attacks", "a"),
  flag("invasions", "b"),
  flag("raids", "c"),
  flag("missions", "d"),
  flag("trader", "e"),
  flag("boarding", "f"),
  flag("base-growth", "g"),
  flag("biters-fight", "h"),
  flag("manual-fire", "i"),
  flag("fight-lanes", "i2"),  -- Schusslinien je Geschütz im Schiffskampf (scripts/lanes.lua); aus = alles von vorne
  flag("victory", "j"),
  flag("mothership-game-over", "k", false),
  flag("hive-skills", "l"),
  -- Einstellungen 2026-12-04 (User): Händler bietet Hive-Waffen an, Schonfrist, Beute-Menge, Truppen-Höchstzahl
  flag("trader-hive-weapons", "m"),
  flag("wrecks", "m2"),  -- besiegte Hive-Schiffe bleiben als Wrack zum Ausschlachten (scripts/wrecks.lua)
  flag("emergency", "m3"),  -- Notprotokoll: KI-Schiffe reagieren, wenn ihr Hub offen ist (scripts/emergency.lua)
  flag("ship-explosions", "m4"),  -- besiegte Schiffe explodieren in einer Kettenexplosion (scripts/ship-death.lua)
  flag("real-fire", "m5"),  -- Geschütze feuern im Schiffskampf echt auf ein Scheinziel (scripts/real-fire.lua)
  flag("pursuit", "m6"),  -- Angreifer verfolgen Schiffe, die aus dem Kampf fliehen (scripts/pursuit.lua)
  flag("civil-ships", "e2"),  -- Zivilschiffe kommen vorbei (scripts/civil.lua)
  flag("wanderer", "e2a"),  -- der Wanderer: seltenes Gigaschiff mit Elite-Missionen (scripts/wanderer.lua)
  flag("civil-missions", "e3"),  -- Missionen nur als Auftrag von Zivilschiffen (aus = wie früher von selbst)
  flag("finds", "e4"),  -- Funde auf Hive-Plätzen (scripts/finds.lua)
  flag("plane-crashes", "e4c"),  -- abstürzende Hive-Flugzeuge und Startwrack (scripts/plane-crash.lua)
  flag("mission-events", "e4b"),  -- Zwischenfälle in Missionen (scripts/mission-events.lua)
  flag("fleets", "e8"),  -- Gegner kommen als Verband mehrerer Schiffe (scripts/fleet.lua)
  flag("stations", "e9"),
  flag("hive-assimilate", "e9b"),  -- Hive-Truppen zu 80 % aus fremden Einheiten (scripts/hive-troops.lua)  -- Wachstationen mit angebauten Modulen (scripts/fleet.lua station)
  flag("swarm", "e5"),  -- Hive-Schwarm räumt Plätze nach Ablauf (scripts/swarm.lua); aus = stilles Aufräumen
  flag("swarm-salvage", "e6", false),  -- Bodenbeute beim Schwarm trotzdem bergen
  {type = "double-setting", name = "nh-swarm-hours", setting_type = "runtime-global", default_value = 10,
    minimum_value = 0.25, maximum_value = 100, order = "ce7"},
  flag("ground-salvage", "m3"),  -- zerstörte Hive-Gebäude am Boden hinterlassen Bergungskisten (scripts/salvage.lua)
  flag("loot-tab", "m4"),  -- Beute ins endlose Beute-Lager statt in den Hub (scripts/loot-tab.lua)
  flag("ship-repair", "m5"),  -- Reparaturknopf in der Hub-Leiste (scripts/ship-repair.lua)
  {type = "int-setting", name = "nh-repair-cost", setting_type = "runtime-global", default_value = 100,
    minimum_value = 0, maximum_value = 300, order = "cm6"},
  -- Munitionskosten im Schiffskampf in Prozent (User 2026-12-10), gelesen über config.ammo_cost()
  {type = "int-setting", name = "nh-combat-ammo-cost", setting_type = "runtime-global", default_value = 50,
    minimum_value = 0, maximum_value = 200, order = "cm7"},
  {type = "double-setting", name = "nh-grace-hours", setting_type = "runtime-global", default_value = 0,
    minimum_value = 0, maximum_value = 24, order = "d-c"},
  {type = "double-setting", name = "nh-loot", setting_type = "runtime-global", default_value = 1,
    minimum_value = 0.25, maximum_value = 5, order = "d-d"},
  {type = "int-setting", name = "nh-troop-limit", setting_type = "runtime-global", default_value = 450,
    minimum_value = 50, maximum_value = 1500, order = "d-e"},
  {type = "double-setting", name = "nh-frequency", setting_type = "runtime-global", default_value = 1,
    minimum_value = 0.25, maximum_value = 4, order = "d-a"},
  {type = "int-setting", name = "nh-strength", setting_type = "runtime-global", default_value = 0,
    minimum_value = -2, maximum_value = 3, order = "d-b"}
}

-- Zufallsbeute (User 2027-01-01: „einstellbar, was für Loot man bekommen kann und wie oft, Seltenheit und so weiter“):
-- Sorten und Anteile liest scripts/loot-pool.lua, die Qualität config.loot_quality.
local function percent(name, order, default)
  return {type = "int-setting", name = "nh-loot-" .. name, setting_type = "runtime-global", default_value = default,
    minimum_value = 0, maximum_value = 100, order = "e-" .. order}
end
local function kind(name, order, default)
  return {type = "bool-setting", name = "nh-loot-" .. name, setting_type = "runtime-global", default_value = default,
    order = "e-" .. order}
end
data:extend{
  {type = "double-setting", name = "nh-loot-goods", setting_type = "runtime-global", default_value = 1,
    minimum_value = 0.1, maximum_value = 10, order = "e-a"},
  percent("buildings", "b", 50),
  percent("barrels", "c", 15),
  kind("materials", "d", true),
  kind("combat", "e", true),
  kind("modules", "f", true),
  kind("science", "g", true),
  kind("packed", "h", false),
  {type = "string-setting", name = "nh-loot-exclude", setting_type = "runtime-global", default_value = "",
    allow_blank = true, order = "e-i"},
  {type = "string-setting", name = "nh-loot-quality", setting_type = "runtime-global", default_value = "progress",
    allowed_values = {"progress", "full", "none", "custom"}, order = "e-j"},
  percent("q-normal", "k1", 50),
  percent("q-uncommon", "k2", 25),
  percent("q-rare", "k3", 14),
  percent("q-epic", "k4", 8),
  percent("q-legendary", "k5", 3)
}

-- Meldungen im Chat je Spieler (User, 2026-12-04): alle, nur wichtige oder nur Alarme (config.tell).
data:extend{{type = "string-setting", name = "nh-messages", setting_type = "runtime-per-user", default_value = "important",
  allowed_values = {"all", "important", "alarms"}, order = "a"}}
