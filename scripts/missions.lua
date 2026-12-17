-- Mehrstufige Missionen (User, 2026-11-30: „Missionen dürfen mehr als einen Schiffs- und einen Landkampf haben“).
-- Eine Mission (Hive-Signal auf einem Platz, Basis aus dem Generator mit `mission = <art>`) läuft in Phasen. Jede
-- Phase hat Ziele, die alle erfüllt sein müssen; danach kommt die nächste Phase (Meldung, Phasen-Beute).
-- Ziele:
--   orbit  Hive-Schiffe im Orbit besiegen. "@station" = eigene Wachstation (steht schon), "@type" = Wachstation einer
--          anderen Mission gleicher Art, sonst Liste für config.resolve ("class:frigate"). `delay` Minuten nach
--          Phasenbeginn (Zeitraffer gilt), dann als Station (bleibt bis besiegt).
--   kill   alle Gebäude mit diesen Namen in der Hauptbasis zerstören (Fortschritt x/y; einmal erfüllt bleibt erfüllt,
--          auch wenn die Baudrohnen nachbauen).
--   camps  Außenposten rund um die Basis (beim Öffnen gebaut, kleine Kolonie-Basen des Geländes) ausschalten.
--   hold   Minuten mit eigenen Leuten/gelandetem Hub auf dem Boden des Orts aushalten (die Basis schickt Wellen).
--   base   Basis ganz zerstören (alle Geschütze, Kasernen, Hangars, Depots, auch die der Außenposten).
--   seize  Hive-Tresor in der Basis einnehmen (User, 2026-11-30: Hive-Waffen nur als Fund): eigene Leute (Truppen,
--          Figur, besetzte Fahrzeuge) in SEIZE.near Feldern, keine Hive-Einheit/kein Geschütz in SEIZE.clear
--          Feldern → Fortschritt; nach `seconds` gehört der Tresor (Inhalt `vault`) dem Spieler. Zählt immer.
-- Ziele am Boden zählen auch vor ihrer Phase (wer früher zerstört, ist schneller). Ist alles erfüllt: Missions-Beute
-- (config.MISSION.loot + Entwurf `loot`), Ort wird gesperrt, nach der Sperrzeit wieder frei.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local lootfly = require("scripts.loot-fly")
local erm = require("scripts.erm-missions")
local factions = require("scripts.faction-ships")
local fleet = require("scripts.fleet")
local menace = require("scripts.menace")
local mevents = require("scripts.mission-events")
local towns = require("scripts.towns")
local terran = require("scripts.terran-base")
local reputation = require("scripts.reputation")

local missions = {}
missions.sites = nil  -- von hive-sites gesetzt (lay_base, location, Rückruf ohne Kreis-require)

local DEFENDERS = {"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret"}
local SEIZE = {near = 10, clear = 14, seconds = 45}
local TROOPS = {"unit", "character", "car", "spider-vehicle"}
local SPAWNERS = {"nh-barracks", "nh-hangar", "nh-vehicle-depot"}

-- Phasen je Missions-Art. Phasen-Namen/Texte: Locale [nomad-hive-mphase] <art>-<n>, Ziele [nomad-hive-mobj].
-- loot = Beute beim Abschluss der Phase (in den Hub eines eigenen Schiffs im Orbit, sonst auf den Boden).
missions.TYPES = {
  werft = {
    icon = "item/cargo-bay",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "kill", label = "halls", names = {"assembling-machine-3", "chemical-plant"}}, {k = "camps", n = 1},
      loot = {{"low-density-structure", 20}}},
    {{k = "seize", label = "plans", vault = {{"nh-hive-gatling", 2}, {"nh-hive-rocket", 1}, {"nh-hive-data", 15}}}},
    {{k = "base"}},
    {{k = "orbit", label = "hull", ships = {"class:frigate", "@type"}, delay = 2}, loot = {{"nh-hive-core", 8}}},
  },
  artillerie = {
    icon = "item/artillery-shell",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "kill", label = "guns", names = {"nh-breaker-mortar", "railgun-turret"}},
      loot = {{"explosives", 50}, {"nh-breaker-shell", 40}, {"nh-hive-mortar", 1}}},
    {{k = "hold", minutes = 3}, loot = {{"nh-hive-core", 6}}},
    {{k = "base"}},
  },
  labor = {
    icon = "item/lab",
    {{k = "orbit", ships = {"@station"}}, {k = "orbit", label = "escort", ships = {"@type", "class:corvette"}, delay = 4}},
    {{k = "kill", label = "labs", names = {"lab"}}, loot = {{"nh-hive-data", 15}}},
    {{k = "seize", label = "archive", vault = {{"nh-hive-data", 30}, {"nh-hive-laser", 1}, {"nh-hive-shield", 1}}}},
    {{k = "base"}},
    {{k = "orbit", label = "flee", ships = {"class:corvette"}, delay = 1}, loot = {{"nh-hive-data", 20}}},
  },
  depot = {
    icon = "item/tank",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "camps", n = 2}, loot = {{"engine-unit", 20}}},
    {{k = "kill", label = "depots", names = {"nh-vehicle-depot"}}, loot = {{"nh-ship-salvage", 3}}},
    {{k = "seize", label = "armory", vault = {{"nh-hive-gatling", 3}, {"nh-hive-laser", 1}, {"nh-hive-flamer", 1}}}},
    {{k = "base"}},
  },
  brut = {
    icon = "entity/nh-barracks",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "hold", minutes = 4}, loot = {{"nh-hive-core", 6}}},
    {{k = "kill", label = "brood", names = {"nh-barracks", "nh-hangar"}}},
    {{k = "base"}},
  },
  schild = {
    icon = "item/nh-shield-generator",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "kill", label = "power", names = {"steam-turbine", "steam-engine", "fusion-generator"}},
      loot = {{"battery", 50}}},
    {{k = "kill", label = "shields", names = {"nh-shield-generator", "shield-generators-generator",
      "shield-generators-generator-advanced", "shield-generators-generator-elite", "shield-generators-generator-ultimate"},
      loot = {{"nh-hive-data", 20}, {"nh-shield-battery", 4}, {"nh-hive-shield", 1}}}},
    {{k = "base"}},
  },
  kraftwerk = {
    icon = "item/nuclear-reactor",
    {{k = "orbit", ships = {"@station"}}, {k = "orbit", label = "escort", ships = {"class:corvette"}, delay = 3}},
    {{k = "kill", label = "reactors", names = {"nuclear-reactor", "fusion-reactor", "boiler"}},
      loot = {{"uranium-fuel-cell", 10}, {"nh-hive-core", 5}, {"nh-hive-tesla", 1}}},
    {{k = "base"}},
  },
  schmelze = {
    icon = "item/electric-furnace",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "camps", n = 2}, loot = {{"nh-ship-salvage", 4}}},
    {{k = "kill", label = "furnaces", names = {"electric-furnace"}}, loot = {{"nh-ship-salvage", 3}, {"nh-hive-core", 4}}},
    {{k = "base"}},
  },
  horchposten = {
    icon = "item/radar",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "kill", label = "radars", names = {"radar"}}, loot = {{"nh-hive-data", 15}}},
    {{k = "base"}},
    {{k = "orbit", label = "alarm", ships = {"@type", "class:frigate"}, delay = 2},
      {k = "orbit", label = "alarm", ships = {"class:corvette"}, delay = 3}, loot = {{"nh-hive-core", 10}}},
  },
  -- Kolonie der Hive (User, 2026-12-03: „Kolonie erscheint als Mission, schickt Angriffe, bis man sie zerstört“)
  -- Außenposten (selbst angefordert, sites.open_outpost): je Schwierigkeit eine Flotten- und eine Boden-Variante
  ["op-leicht-flotte"] = {icon = "item/gun-turret", outpost = "leicht",
    {{k = "orbit", ships = {"@station"}}, {k = "orbit", label = "escort", ships = {"class:scout"}}},
    {{k = "base"}}},
  ["op-leicht-basis"] = {icon = "item/stone-wall", outpost = "leicht",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "camps", n = 1}, {k = "base"}}},
  ["op-mittel-flotte"] = {icon = "item/gun-turret", outpost = "mittel",
    {{k = "orbit", ships = {"@station"}}, {k = "orbit", label = "escort", ships = {"class:corvette"}, count = 2}},
    {{k = "base"}}},
  ["op-mittel-basis"] = {icon = "item/stone-wall", outpost = "mittel",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "hold", minutes = 2}, {k = "camps", n = 1}},
    {{k = "base"}}},
  ["op-schwer-flotte"] = {icon = "item/rocket-turret", outpost = "schwer",
    {{k = "orbit", ships = {"@station"}}, {k = "orbit", label = "escort", ships = {"class:frigate"}, count = 2}},
    {{k = "camps", n = 1}},
    {{k = "base"}},
    {{k = "orbit", label = "alarm", ships = {"class:frigate"}, delay = 1}}},
  ["op-schwer-basis"] = {icon = "item/rocket-turret", outpost = "schwer",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "camps", n = 2}, {k = "hold", minutes = 3}},
    {{k = "base"}}},
  ["op-boss"] = {icon = "item/nh-hive-core", outpost = "boss",
    {{k = "orbit", ships = {"@station"}}, {k = "orbit", label = "escort", ships = {"class:destroyer"}}},
    {{k = "camps", n = 2}},
    {{k = "hold", minutes = 3}, {k = "base"}},
    {{k = "orbit", label = "flagship", ships = {"class:dreadnought"}, delay = 2},  -- größte erlaubte Klasse
      loot = {{"nh-hive-core", 10}, {"nh-hive-data", 20}}}},
  kolonie = {
    icon = "item/nh-hive-core",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "base"}},
  },
  -- Neu 2026-12-07 (User: „Missionen sollen spannend sein“). Startrampe: Silos mit Countdown (`countdown` Minuten
  -- ab Phasenbeginn, sonst startet `launch` in den Orbit, scripts/mission-events.lua).
  startrampe = {
    icon = "item/rocket-silo",
    {{k = "orbit", ships = {"@station"}}},
    {{k = "kill", label = "silos", names = {"rocket-silo"}, countdown = 12, launch = {"class:destroyer", "class:frigate"}},
      {k = "camps", n = 1}, loot = {{"rocket-fuel", 40}, {"nh-hive-core", 4}}},
    {{k = "seize", label = "launchcodes", vault = {{"nh-hive-data", 25}, {"nh-hive-rocket", 1}, {"nh-hive-railgun", 1}}}},
    {{k = "base"}},
  },
  -- Gefangenenlager: Wachen ausschalten, Zellen öffnen (befreite Soldaten), Rückeroberung abwehren
  gefaengnis = {
    icon = "item/nh-ally-soldier",
    {{k = "orbit", ships = {"@station"}}, {k = "orbit", label = "escort", ships = {"class:corvette"}, delay = 3}},
    {{k = "kill", label = "guards", names = {"nh-barracks", "radar"}}, loot = {{"nh-hive-core", 6}}},
    {{k = "seize", label = "cells", vault = {{"nh-ally-soldier", 12}, {"nh-hive-data", 15}, {"nh-hive-gatling", 1}}}},
    {{k = "hold", minutes = 3}, loot = {{"nh-ally-soldier", 6}, {"nh-hive-core", 6}}},
    {{k = "base"}},
  },
  -- Von der Hive besetzte Stadt (Siedlungen, scripts/towns.lua): Wachtürme, Rathaus einnehmen, Besatzer vertreiben;
  -- danach wird die Stadt befreit (Häuser zivil, Markt).
  stadt = {
    icon = "item/nh-ally-soldier", town = true,
    {{k = "orbit", ships = {"@station"}}},
    {{k = "kill", label = "town-towers", names = {"nh-town-tower-hive"}}, loot = {{"nh-hive-core", 4}}},
    {{k = "seize", label = "townhall", offset = {0, -3}, vault = {{"nh-hive-data", 20}, {"nh-ship-salvage", 4}, {"nh-hive-gatling", 1}}}},
    {{k = "base", label = "town"}, loot = {{"nh-ally-soldier", 4}}},
  },
  -- Zivile Stadt unter Belagerung (Siedlungen Stufe 3): Wachstation, Wellen abwehren (Häuser zählen), Lager zerstören
  schutz = {
    icon = "item/nh-ally-soldier", town = true,
    {{k = "orbit", ships = {"@station"}}},
    {{k = "defend", label = "town", minutes = 6}, loot = {{"nh-hive-core", 4}}},
    {{k = "camps", label = "siege", n = 2}, loot = {{"nh-hive-core", 4}}},
  },
  bunker = {
    icon = "item/stone-wall",
    {{k = "orbit", ships = {"@station"}}, {k = "orbit", label = "escort", ships = {"@type", "class:corvette"}, delay = 5}},
    {{k = "hold", minutes = 3}, {k = "camps", n = 1}},
    {{k = "seize", label = "command", vault = {{"nh-hive-laser", 2}, {"nh-hive-tesla", 1}, {"nh-hive-data", 25}}}},
    {{k = "base"}},
    {{k = "orbit", label = "flagship", ships = {"class:destroyer", "class:frigate"}, delay = 2},
      loot = {{"low-density-structure", 30}, {"nh-hive-core", 12}, {"nh-hive-railgun", 1}}},
  },
}
-- Leichte Bodeneinsätze ohne Schiff (scripts/ground-ops.lua, User 2026-12-14): keine Orbit-Ziele, keine Station.
-- ground = true: kein Zwischenfall, keine Länge, eigene Belohnung; hold.near = nur Leute in diesem Umkreis zählen.
missions.ground = nil  -- scripts/ground-ops.lua setzt sich hier ein (kein Kreis-require)
local GO = config.GROUND_OPS
missions.TYPES["boden-lager"] = {icon = "item/gun-turret", ground = true,
  {{k = "kill", label = "go-guns", names = {"gun-turret"}}, loot = GO.phase_loot},
  {{k = "kill", label = "go-barracks", names = {"nh-barracks"}}},
}
missions.TYPES["boden-absturz"] = {icon = "item/nh-ship-salvage", ground = true,
  {{k = "kill", label = "go-guns", names = {"gun-turret"}}, loot = GO.phase_loot},
  {{k = "hold", label = "go-wreck", minutes = GO.hold.absturz, near = GO.near}},
  {{k = "seize", label = "go-wreck", style = "cargo", offset = {6, 10}, vault = GO.wreck_vault}},
}
missions.TYPES["boden-dorf"] = {icon = "item/coin", ground = true,
  {{k = "kill", label = "go-siege", names = {"gun-turret"}}, loot = GO.phase_loot},
  {{k = "hold", label = "go-village", minutes = GO.hold.dorf, near = GO.near}},
}
missions.TYPES["boden-gefangene"] = {icon = "item/nh-ally-soldier", ground = true,
  {{k = "kill", label = "go-guards", names = {"gun-turret", "nh-barracks"}}, loot = GO.phase_loot},
  {{k = "seize", label = "go-cells", style = "prison", offset = {0, 7}, vault = GO.cells_vault}},
  {{k = "hold", label = "go-cells", minutes = GO.hold.gefangene, near = GO.near}},
}
-- Fraktions-Missionen (ERM, scripts/erm-missions.lua), nur wenn die Rasse aktiv ist.
for k, v in pairs(erm.TYPES) do missions.TYPES[k] = v end
for k, v in pairs(terran.TYPES) do missions.TYPES[k] = v end

-- Phasen einer laufenden Mission: eigene Liste (Missions-Länge kurz/lang, m.custom) oder die der Art.
function missions.phases(m)
  return m and (m.custom or missions.TYPES[m.type])
end

-- Locale-Schlüssel einer Phase (Zusatzphasen langer Missionen haben eigene: extra-<art>)
function missions.phase_key(m, idx)
  local ph = missions.phases(m)[idx]
  return ph and ph.key or (m.type .. "-" .. idx)
end

local function copy_deep(t)
  if type(t) ~= "table" then return t end
  local out = {}
  for k, v in pairs(t) do out[k] = copy_deep(v) end
  return out
end

-- Zusatzphasen für lange Missionen (Locale [nomad-hive-mphase] extra-<art>)
local EXTRA = {
  flagship = function(site)
    local race = site.foe_race
    return {{k = "orbit", label = race and "faction" or "flagship", delay = 2,
      ships = race and {"faction:" .. race} or {"class:destroyer", "class:frigate"}}}
  end,
  hold = function() return {{k = "hold", minutes = 4}} end,
  camps = function() return {{k = "camps", label = "extra", n = 2}} end,
}
local EXTRA_KINDS = {"flagship", "hold", "camps"}

-- Nebenphase (darf bei kurzen Missionen wegfallen): nur Halten, Lager oder nachkommende Schiffe
local function side_phase(phase)
  for _, obj in ipairs(phase) do
    if not (obj.k == "hold" or obj.k == "camps" or (obj.k == "orbit" and obj.ships and obj.ships[1] ~= "@station")) then
      return false
    end
  end
  return #phase > 0
end

-- Eigene Phasenliste (Kopie der Art, Phasen mit key), falls noch keine
local function make_custom(m)
  if m.custom then return m.custom end
  local base = missions.TYPES[m.type]
  local list = {}
  for idx, ph in ipairs(base) do
    local copy = copy_deep(ph)
    copy.key = m.type .. "-" .. idx
    list[#list + 1] = copy
  end
  for k, v in pairs(base) do if type(k) ~= "number" then list[k] = v end end
  m.custom = list
  return list
end

-- Sonderziel eines Auftrags (scripts/civil.lua, site.job.goal): eigene Phase vor dem Finale.
--   cargo  Frachter: Frachtkiste einnehmen   crew  Linienschiff: Crew aus Zellen befreien (eigene Soldaten)
--   data   Forschungsschiff: Forschungsdaten einnehmen (+ Spur)   wreck  Bergungsschiff: Schiff im Orbit wird sicher
--          zum Wrack, wenn es noch zu mehr als der Hälfte steht
local function add_goal(site)
  local goal = site.job and site.job.goal
  if not goal then return end
  local J, t = config.CIVIL.job, site.tier or 0
  local ph
  if goal == "cargo" then
    ph = {{k = "seize", label = "cargo", style = "cargo", offset = {-16, 12}, vault = J.cargo}}
  elseif goal == "crew" then
    ph = {{k = "seize", label = "crew", style = "prison", offset = {16, 12},
      vault = {{"nh-ally-soldier", J.crew[1] + J.crew[2] * t}}}}
  elseif goal == "data" then
    ph = {{k = "seize", label = "data", style = "data", offset = {0, -18},
      vault = {{"nh-hive-data", J.data[1] + J.data[2] * t}}}}
  elseif goal == "wreck" then
    ph = {{k = "orbit", label = "wreck", wreck = true, delay = 1, ships = site.foe_race and {"faction:" .. site.foe_race}
      or {"class:destroyer", "class:frigate"}}}
  end
  if not ph then return end
  ph.key = "job-" .. goal
  local list = make_custom(site.mission)
  table.insert(list, #list, ph)
end

-- Außenposten beim Vanilla-Start (User 2026-12-17: „keine Schiffe“): Ziele im Orbit streichen, leere Phasen fallen weg,
-- ihre Beute bekommt die letzte Phase.
local function strip_orbit(m)
  local list = make_custom(m)
  local loot = {}
  for idx = #list, 1, -1 do
    local ph = list[idx]
    for i = #ph, 1, -1 do if ph[i].k == "orbit" then table.remove(ph, i) end end
    if #ph == 0 then
      for _, it in pairs(ph.loot or {}) do loot[#loot + 1] = it end
      table.remove(list, idx)
    end
  end
  if #list == 0 then list[1] = {{k = "base"}, key = m.type .. "-1"} end
  if #loot > 0 then
    local last = list[#list]
    last.loot = last.loot or {}
    for _, it in pairs(loot) do table.insert(last.loot, it) end
  end
end

-- Länge würfeln und ggf. eigene Phasenliste bauen. Nicht für Kolonien, Außenposten und Städte.
local function roll_length(site, kind)
  local base = missions.TYPES[kind]
  if kind == "kolonie" or base.outpost or base.town or base.ground then return "normal" end
  local L = config.MISSION_LENGTH
  local elite = site.job and site.job.elite  -- Wanderer: immer lang
  local total = 0
  for _, w in pairs(L.weights) do total = total + w end
  local r, len = math.random() * total, "normal"
  for _, name in ipairs{"short", "normal", "long"} do
    r = r - (L.weights[name] or 0)
    if r <= 0 then len = name break end
  end
  if elite then len = "long" end
  if len == "normal" then return len end
  local list = {}
  for idx, ph in ipairs(base) do
    local copy = copy_deep(ph)
    copy.key = kind .. "-" .. idx
    list[#list + 1] = copy
  end
  for k, v in pairs(base) do if type(k) ~= "number" then list[k] = v end end
  if len == "short" then
    local dropped = 0
    for idx = #list, 2, -1 do
      if dropped < L.drop and side_phase(list[idx]) and #list > 2 then
        table.remove(list, idx)
        dropped = dropped + 1
      end
    end
    if dropped == 0 then return "normal" end
  else
    local n = math.random(L.extra[1], L.extra[2])
    local pool = {table.unpack(EXTRA_KINDS)}
    for _ = 1, n do
      local i = math.random(#pool)
      local what = table.remove(pool, i)
      local ph = EXTRA[what](site)
      ph.key = "extra-" .. what
      ph.loot = L.extra_loot
      -- vor der letzten Phase einschieben (das Finale bleibt das Finale)
      table.insert(list, #list, ph)
    end
  end
  site.mission.custom = list
  return len
end

-- Gegner-Force eines Platzes: Fraktions-Missionen die der Rasse, sonst die Hive.
local function foe(site) return site.foe or config.FORCE end

local function location(parent) return "nh-hive-" .. parent end

local function forces()
  local out = {}
  for _, f in pairs(game.forces) do if ships.is_target_force(f) then out[#out + 1] = f end end
  return out
end

local function tell(msg, sound)
  for _, f in pairs(forces()) do
    config.tell(f, msg)
    if sound then f.play_sound{path = sound} end
  end
end

-- Name der Mission (Locale aus dem Generator) für Meldungen.
local function title(site)
  local t = site.mission and missions.TYPES[site.mission.type]
  if t and t.ground then return {"nomad-hive-mission." .. site.mission.type} end
  if t and t.outpost then return {"nomad-hive.outpost-title", {"nomad-hive.outpost-diff-" .. t.outpost}} end
  if site.mission and site.mission.type == "kolonie" then return {"nomad-hive.mission-colony-title"} end
  local def = site.base_kind and config.SHIPS[site.base_kind]
  if not (def and def.mission) then return {"nomad-hive.mission-generic-title"} end  -- Rückfall-Basis ohne Missionsname
  return {"nomad-hive-mission." .. site.base_kind}
end
missions.title = title

-- Beute (User: „soll in den Hub fliegen“, „wie hebt man sie auf, wenn der Spieler nicht da ist?“):
--   Schiff im Orbit → gelandeter T.H.U.D-Hub → Figur am Boden → sonst wartet sie im Orbit (scripts/loot-fly.lua).
-- Stufen-Werte einer Mission (config.MISSION.scale, Zeile Stufe + 1); nil bei Missionen aus älteren Versionen
-- (ohne Stufe → wie bisher, volle Stärke und Belohnung).
local CLASSES = config.CLASSES
local CLASS_INDEX = config.CLASS_INDEX
function missions.scale(site)
  local tier = site and site.tier
  if not tier then return nil end
  local sc = config.MISSION.scale
  local i = math.max(1, math.min(tier + 1, #sc.reward))
  return {tier = tier, cap = sc.class_cap[i], keep = sc.keep_turrets[i], reward = sc.reward[i],
    kinds = sc.bonus_kinds[i], count = sc.bonus_count[i], quality_max = sc.quality_max[i]}
end

-- Hive-Beute (Kerne, Daten) mit dem Stufen-Faktor; mindestens 1.
local HIVE_LOOT = {["nh-hive-core"] = true, ["nh-hive-data"] = true}
function missions.scaled_loot(site, list)
  list = config.hive_quality_loot(list, site and site.tier)
  local sc = missions.scale(site)
  if not sc then return list end
  local out = {}
  for _, it in pairs(list or {}) do
    local name, count = it.name or it[1], it.count or it[2]
    if HIVE_LOOT[name] or erm.is_loot(name) then count = math.max(1, math.floor(count * sc.reward + 0.5)) end
    out[#out + 1] = {name = name, count = count, quality = it.quality or it[3]}
  end
  return out
end

local function deliver(parent, site, list)
  list = missions.scaled_loot(site, list)
  if site.ground_op and missions.ground then return missions.ground.deliver(site, list) end
  local planet = missions.sites and missions.sites.planet_of(parent)
  local where = lootfly.deliver(site.surface, site.base_at or {x = 0, y = 0}, location(parent), planet, list,
    ships.is_target_force, {orbit_first = true})
  if where == "waiting" then tell({"nomad-hive.loot-waiting", config.loc_name(location(parent))}) end
  return where
end

-- Gewichtete Wahl aus {{wert, gewicht}, ...}; `ok(wert)` filtert.
local function weighted(list, ok)
  local total, pool = 0, {}
  for _, e in pairs(list) do
    if ok(e[1]) then pool[#pool + 1] = e; total = total + e[2] end
  end
  if total <= 0 then return nil end
  local r = math.random() * total
  for _, e in ipairs(pool) do
    r = r - e[2]
    if r <= 0 then return e[1] end
  end
  return pool[#pool][1]
end

-- Bonus-Gebäude der Mission (config.MISSION.bonus): beim ersten Aufruf gewürfelt und gemerkt (auch für alte
-- Spielstände, deren Mission vor dieser Version geöffnet wurde).
function missions.bonus(site)
  local m = site and site.mission
  if not m or site.ground_op then return {} end
  if m.bonus then return m.bonus end
  local b = config.MISSION.bonus
  local out, taken = {}, {}
  -- Nach Fortschritt (User: „am Anfang vielleicht nur 1 Stück, danach mehr“): Arten, Stück und beste Qualität je Stufe.
  local sc = missions.scale(site)
  local kinds = sc and sc.kinds or b and b.kinds
  local count = sc and sc.count or b and b.count
  local QORDER = {normal = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5}
  local qmax = sc and QORDER[sc.quality_max] or 5
  if b then
    for _ = 1, math.random(kinds[1], kinds[2]) do
      local name = weighted(b.pool, function(n) return prototypes.item[n] and not taken[n] end)
      if not name then break end
      taken[name] = true
      local quality = weighted(b.quality, function(q) return prototypes.quality[q] ~= nil and (QORDER[q] or 1) <= qmax end)
      out[#out + 1] = {name = name, count = math.random(count[1], count[2]), quality = quality}
    end
  end
  -- Fraktions-Mission (ERM): spielbare Einheiten/Gebäude der Rasse dazu
  if site.town_owner == "terran" then  -- Terraner-Basis: Beute der Verteidigten
    for _, it in pairs(terran.loot(site)) do out[#out + 1] = it end
  elseif site.foe_race then
    for _, it in pairs(erm.extra_loot(site)) do out[#out + 1] = it end
  end
  m.bonus = out
  return out
end

-- Schiffsart für ein orbit-Ziel.
local function ship_kind(site, list)
  local sc = missions.scale(site)
  local cap = sc and CLASS_INDEX[sc.cap] or 5
  for _, e in ipairs(list) do
    if e == "@station" then return nil end
    local cls = type(e) == "string" and e:match("^class:(.+)$")
    local race = type(e) == "string" and e:match("^faction:(.+)$")
    if race then
      -- Fraktions-Schiff (ERM), Klasse nach Missions-Stufe
      local r = factions.pick(race, cap)
      if r then return r end
    elseif e == "@type" and cap < CLASS_INDEX.destroyer then
      -- Fremde Wachstationen sind stark (etwa Kreuzer): früh stattdessen ein Schiff der erlaubten Klasse.
      local r = config.resolve("class:" .. CLASSES[cap])
      if r then return r end
    elseif cls and CLASS_INDEX[cls] and CLASS_INDEX[cls] > cap then
      local r = config.resolve("class:" .. CLASSES[cap])
      if r then return r end
    elseif e == "@type" then
      local pool = {}
      local own = config.SHIPS[site.base_kind] and config.SHIPS[site.base_kind].station
      for name, def in pairs(config.SHIPS) do
        if def.class == "mission" and def.mission == site.mission.type and name ~= own then pool[#pool + 1] = name end
      end
      table.sort(pool)
      if #pool > 0 then return pool[math.random(#pool)] end
    else
      local r = config.resolve(e)
      if r then return r end
    end
  end
end

-- Größe der ERM-Festung nach Missions-Stufe (nil = noch keine, dann ein Fraktions-Schiff)
function missions.fortress_size(site)
  local t = (site and site.tier or 0) + menace.fortress_shift()
  local c = config.STATION
  if t < c.fortress_from then return nil end
  if t >= c.fortress_large then return "large" end
  if t >= c.mission_medium then return "medium" end
  return "small"
end

-- Gebäude mit diesen Namen in der Hauptbasis (ohne Außenposten).
local function count_in_base(site, names)
  local s = site.surface
  if not (s and s.valid and site.base_at) then return 0 end
  local r = (site.no_land or 60)
  local present = {}
  if site.foe then names = erm.expand(names) end  -- ERM-Gebäude gibt es je Stufe (…--1 bis …--5)
  for _, n in pairs(names) do
    if prototypes.entity[n] then present[#present + 1] = n end
    if prototypes.entity["nh-360-" .. n] then present[#present + 1] = "nh-360-" .. n end  -- Hive-Rundum-Fassung
  end
  if #present == 0 then return 0 end
  return s.count_entities_filtered{name = present, force = foe(site),
    area = {{site.base_at.x - r, site.base_at.y - r}, {site.base_at.x + r, site.base_at.y + r}}}
end

local function camp_alive(site, camp)
  local s = site.surface
  if not (s and s.valid) then return false end
  local r = camp.r
  local area = {{camp.x - r, camp.y - r}, {camp.x + r, camp.y + r}}
  if site.foe then
    return s.count_entities_filtered{type = {"unit-spawner", "turret"}, force = site.foe, area = area} > 0
  end
  return s.count_entities_filtered{type = DEFENDERS, force = config.FORCE, area = area}
    + s.count_entities_filtered{name = SPAWNERS, force = config.FORCE, area = area} > 0
end

-- Eigene Leute am Boden des Orts? (Figur, gelandeter T.H.U.D-Hub oder Gebäude in der Nähe der Basis)
-- near (nur Bodeneinsätze): Einheiten/Figuren höchstens so weit von der Mitte
local function present(site, near)
  local s = site.surface
  if not (s and s.valid) then return false end
  if near then
    for _, f in pairs(forces()) do
      if s.count_entities_filtered{force = f, type = {"character", "unit"}, position = site.base_at, radius = near,
        limit = 1} > 0 then return true end
    end
    return false
  end
  for _, f in pairs(forces()) do
    if s.count_entities_filtered{force = f, type = {"character", "unit"}, limit = 1} > 0 then return true end
    if prototypes.entity["thud-landed-hub"] and s.count_entities_filtered{force = f, name = "thud-landed-hub", limit = 1} > 0 then
      return true
    end
  end
  return false
end

-- Außenposten bauen: kleine Kolonie-Basen des Geländes im Ring um die Basis.
local function build_camps(parent, site, n)
  site.mission.camps = site.mission.camps or {}
  -- Terraner-Basis: Lager weiter weg und schräg zwischen den vier Wegen
  local terran_far = site.town_owner == "terran" and config.TERRAN_DEFENCE.camp_far
  local function first_angle()
    if terran_far then return (math.random(0, 3) + 0.5) * math.pi / 2 end
    return math.random() * 2 * math.pi
  end
  local function ready(at)
    if not terran_far then return end
    site.surface.request_to_generate_chunks(at, 2)
    site.surface.force_generate_chunk_requests()
  end
  if site.foe then
    -- Fraktions-Mission: kleine Lager der Rasse im Ring um das Hauptlager
    local a0 = first_angle()
    for i = 1, n do
      local a = a0 + (i - 1) / n * 2 * math.pi
      local d = (site.no_land or 60) + 50 + (terran_far or 0)
      local at = {x = math.floor(site.base_at.x + math.cos(a) * d), y = math.floor(site.base_at.y + math.sin(a) * d)}
      ready(at)
      local r = factions.build_camp(site, at, missions.sites.lay_base) or erm.build_camp(site, at)
      if r then
        table.insert(site.mission.camps, {x = at.x, y = at.y, r = r, kind = site.base_kind})
        for _, f in pairs(forces()) do
          if f.is_space_location_unlocked(location(parent)) then
            pcall(f.add_chart_tag, site.surface, {position = at, icon = {type = "virtual", name = "signal-red"},
              text = "!"})
          end
        end
      end
    end
    return
  end
  local look = config.LOOK[parent] or config.LOOK[missions.sites.planet_of(parent)] or missions.sites.planet_of(parent)
  local pool = {}
  for name, def in pairs(config.SHIPS) do
    -- kleine Basen: Kolonien und leichte Außenposten (Generator 2026-12-07)
    if def.class == "base" and (def.role == "colony" or (def.role == "outpost" and def.outpost == "leicht"))
      and (not def.planet or def.planet == look) then pool[#pool + 1] = name end
  end
  table.sort(pool)
  site.mission.camps = site.mission.camps or {}
  if #pool == 0 then return end
  local a0 = first_angle()
  for i = 1, n do
    local kind = pool[math.random(#pool)]
    local def = config.SHIPS[kind]
    local ext = ships.extent(def)
    local d = (site.no_land or 60) + 60 + ext + (terran_far or 0)
    local a = a0 + (i - 1) / n * 2 * math.pi
    local at = {x = math.floor(site.base_at.x + math.cos(a) * d), y = math.floor(site.base_at.y + math.sin(a) * d)}
    ready(at)
    local ok, err = pcall(missions.sites.lay_base, site.surface, def, at)
    if ok then
      local c = site.surface.find_non_colliding_position("nh-barracks", at, ext + 8, 1)
      if c then site.surface.create_entity{name = "nh-barracks", position = c, force = config.FORCE} end
      table.insert(site.mission.camps, {x = at.x, y = at.y, r = ext + 6, kind = kind})
      for _, f in pairs(forces()) do
        if f.is_space_location_unlocked(location(parent)) then
          pcall(f.add_chart_tag, site.surface, {position = at, icon = {type = "virtual", name = "signal-red"},
            text = "Hive"})
        end
      end
    else
      log("[nomad-hive] Außenposten nicht gebaut: " .. tostring(err))
    end
  end
end

-- Hive-Tresor in die Basis stellen (Inhalt = vault des Ziels), auf der Karte markieren.
-- `offset` ({dx, dy}, sonst unter der Mitte), `style` "prison" = Gefangenen-Tresor (Zwischenfall, eigene Texte).
local VAULT_ICON = {prison = "nh-ally-soldier", cargo = "nh-ship-salvage", data = "nh-hive-data"}
local VAULT_TEXT = {prison = "Gefangene", cargo = "Fracht", data = "Forschungsdaten"}
local function place_vault(parent, site, obj, o, offset, style)
  local s = site.surface
  if not (s and s.valid and site.base_at) then return end
  local at = {site.base_at.x + (offset and offset[1] or 0), site.base_at.y + (offset and offset[2] or 7)}
  local pos = s.find_non_colliding_position("nh-hive-vault", at, 30, 1)
  local v = pos and s.create_entity{name = "nh-hive-vault", position = pos, force = config.FORCE}
  if not v then return end
  v.destructible = false
  v.minable_flag = false
  local inv = v.get_inventory(defines.inventory.chest)
  for _, it in pairs(obj.vault or {}) do
    if prototypes.item[it[1]] then
      for _, e in pairs(config.hive_quality_loot({it}, site.tier)) do
        inv.insert{name = e.name or e[1], count = e.count or e[2], quality = e.quality or "normal"}
      end
    end
  end
  o.vault, o.have = v, 0
  for _, f in pairs(forces()) do
    if f.is_space_location_unlocked(location(parent)) then
      local ok, tag = pcall(f.add_chart_tag, s, {position = v.position,
        icon = {type = "item", name = VAULT_ICON[style or ""] or "nh-hive-gatling"},
        text = VAULT_TEXT[style or ""] or "Hive-Tresor"})
      if ok then o.tag = tag end
    end
  end
end

-- Restzeit über dem Tresor (User, 2026-12-04): Text jede Prüfung neu (5 s), läuft von selbst ab.
local function vault_label(o, text, color)
  if o.label_obj and o.label_obj.valid then o.label_obj.destroy() end
  o.label_obj = nil
  local v = o.vault
  if not (v and v.valid and text) then return end
  o.label_obj = rendering.draw_text{text = text, surface = v.surface, target = {entity = v, offset = {0, -2.6}},
    color = color, scale = 1.6, alignment = "center", vertical_alignment = "middle", time_to_live = 330,
    use_rich_text = true}
end

-- Einnehmen: eigene Leute nah dran, keine Hive-Verteidiger in der Nähe.
local function seize_step(site, o, style)
  local v = o.vault
  local L = style == "prison" and "nomad-hive.prison-label-" or "nomad-hive.vault-label-"
  if not (v and v.valid) then return true end
  local left = math.max(0, SEIZE.seconds * 60 - (o.have or 0))
  local s, p = v.surface, v.position
  local mine
  for _, f in pairs(forces()) do
    for _, e in pairs(s.find_entities_filtered{position = p, radius = SEIZE.near, force = f, type = TROOPS, limit = 20}) do
      if (e.type ~= "car" and e.type ~= "spider-vehicle") or e.get_driver() or e.get_passenger() then mine = f break end
    end
    if mine then break end
  end
  o.contested = nil
  o.idle = not mine
  if not mine then
    vault_label(o, {L .. "idle", math.ceil(left / 60), SEIZE.near}, {r = 0.85, g = 0.85, b = 0.85})
    return false
  end
  local foes = s.count_entities_filtered{position = p, radius = SEIZE.clear, force = foe(site),
    type = {"unit", "ammo-turret", "electric-turret", "fluid-turret", "car", "spider-vehicle"}, limit = 1}
  if foes > 0 then
    o.contested = true
    vault_label(o, {L .. "contested", math.ceil(left / 60)}, {r = 1, g = 0.35, b = 0.3})
    return false
  end
  o.have = (o.have or 0) + 300
  left = math.max(0, SEIZE.seconds * 60 - o.have)
  if o.have < SEIZE.seconds * 60 then
    vault_label(o, {L .. "taking", math.ceil(left / 60)}, {r = 1, g = 0.85, b = 0.3})
    return false
  end
  vault_label(o, nil)
  v.force = mine
  v.destructible = true
  v.minable_flag = false
  if style ~= "prison" then  -- Gefangene: eigene Meldung (scripts/mission-events.lua)
    config.tell(mine, {"nomad-hive.mission-vault-taken", string.format("[gps=%d,%d,%s]", p.x, p.y, s.name)})
    mine.play_sound{path = "utility/research_completed"}
  end
  if o.tag and o.tag.valid then o.tag.destroy() end
  return true
end

-- Ziele der aktuellen Phase anlegen (Zeitpunkte, Zählstände).
local function begin_phase(parent, site)
  local m = site.mission
  local phase = missions.phases(m)[m.phase]
  if not phase then return end
  m.state[m.phase] = m.state[m.phase] or {}
  local st = m.state[m.phase]
  st.started = game.tick
  for i, obj in ipairs(phase) do
    local o = st[i] or {}
    st[i] = o
    if obj.k == "orbit" then
      if obj.ships[1] == "@station" then
        o.platforms = {site.station}
        o.spawned = true
      else
        o.spawn_at = game.tick + config.ticks((obj.delay or 0) * 3600)
        o.platforms = {}
      end
    elseif obj.k == "kill" then
      o.total = o.total or math.max(m.kill_totals[obj.label or i] or 0, count_in_base(site, obj.names))
      if o.total == 0 then o.done = true end
    elseif obj.k == "hold" then
      o.have = o.have or 0
    end
  end
  mevents.on_phase(parent, site, m.phase)  -- Zwischenfälle und Countdowns dieser Phase
end

-- Mission starten (nach dem Gründen des Orts). def.mission = Art.
-- Früh weniger Geschütze (config.MISSION.scale.keep_turrets): zufällig entfernen (ohne Todes-Geister, die Drohnen
-- bauen sie also nicht nach). Kasernen, Hangars und Depots bleiben – sie zählen fürs „Basis zerstört“.
local DEFENDERS = {"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret"}
local function thin_defences(site)
  if site.ground_op then return end  -- Stärke kommt aus config.GROUND_OPS
  if site.foe then return end  -- Fraktions-Lager wachsen schon mit der Stufe (erm.build)
  local sc = missions.scale(site)
  -- Außenposten: leichte/mittlere noch weniger Geschütze (gemütlicher Anfang)
  local keep = sc and sc.keep * (site.outpost and config.OUTPOST.keep[site.outpost] or 1)
  if not (sc and keep < 1 and site.surface and site.surface.valid) then return end
  local list = site.surface.find_entities_filtered{force = config.FORCE, type = DEFENDERS}
  local keep_min = 2
  local removed = 0
  for i = #list, 1, -1 do
    if #list - removed > keep_min and math.random() > keep then
      list[i].destroy()
      removed = removed + 1
    end
  end
  site.thinned = removed
  -- Wachstum im selben Verhältnis begrenzen (sonst bauen die Drohnen die Basis in kurzer Zeit wieder voll).
  if site.growth then site.growth.max = math.floor(site.growth.max * keep) end
end

-- `kind`: Missions-Art erzwingen (Kolonien: "kolonie"), sonst die des Generator-Entwurfs.
function missions.start(parent, site, kind)
  local def = config.SHIPS[site.base_kind or ""]
  kind = kind or (def and def.mission)
  if not (kind and missions.TYPES[kind]) or site.mission then return end
  site.mission = {type = kind, phase = 1, state = {}, started = game.tick, kill_totals = {}}
  site.mission.length = roll_length(site, kind)
  add_goal(site)
  if site.no_ships then strip_orbit(site.mission) end
  if kind ~= "kolonie" then missions.bonus(site) end
  -- Zählstände der Gebäude-Ziele beim Öffnen merken (die Drohnen bauen nach, das Ziel bleibt die Anfangszahl).
  for _, phase in ipairs(missions.phases(site.mission)) do
    for i, obj in ipairs(phase) do
      if obj.k == "kill" then site.mission.kill_totals[obj.label or i] = count_in_base(site, obj.names) end
    end
  end
  local n = 0
  for _, phase in ipairs(missions.phases(site.mission)) do
    for _, obj in ipairs(phase) do if obj.k == "camps" then n = n + obj.n end end
  end
  -- Terraner-Basis: Lager erst nach der Verteidigung (evaluate „camps“), sonst mischten sich ihre Wachen in die Wellen ein
  if n > 0 and site.surface and site.surface.valid and site.town_owner ~= "terran" then build_camps(parent, site, n) end
  -- Tresore gleich beim Öffnen (Ziel zählt schon vor seiner Phase).
  for idx, phase in ipairs(missions.phases(site.mission)) do
    for i, obj in ipairs(phase) do
      if obj.k == "seize" then
        site.mission.state[idx] = site.mission.state[idx] or {}
        site.mission.state[idx][i] = site.mission.state[idx][i] or {}
        place_vault(parent, site, obj, site.mission.state[idx][i], obj.offset, obj.style)
      end
    end
  end
  thin_defences(site)
  mevents.roll(parent, site)  -- Zwischenfälle (Verstärkung, Fluchtschiff, Selbstzerstörung, Gefangene, Blitzangriff)
  begin_phase(parent, site)
end

-- Erfüllt? (aktualisiert Zählstände für das Fenster)
local function check(parent, site, obj, o, active)
  if o.done then return true end
  local m = site.mission
  if obj.k == "orbit" then
    if not active then return false end
    if not o.spawned then
      if game.tick < (o.spawn_at or 0) then return false end
      o.spawned = true
      local count = obj.count or 1
      for _ = 1, count do
        local kind = ship_kind(site, obj.ships)
        -- Begleit-/Alarm-/Flaggschiffe kommen als Verband (scripts/fleet.lua), die Wachstation allein
        local op = missions.TYPES[m.type] and missions.TYPES[m.type].outpost
        -- ERM-Festung im All (User 2026-12-06) statt des Fraktions-Schiffs ab höherer Missions-Stufe
        local race = obj.label == "faction" and kind and config.SHIPS[kind] and config.SHIPS[kind].faction
        local fsize = race and config.opt("stations") and missions.fortress_size(site)
        local p = fsize and fleet.spawn_station(fsize, location(parent), nil,
          {station = true, title = factions.title(kind) or "Wachstation", loot = {}, race = race})
        p = p or (kind and fleet.spawn(kind, location(parent), nil,
          {station = true, title = factions.title(kind) or "Wachstation", loot = {}},
          {size = (not obj.label or obj.wreck) and 1 or nil, mission = true, boss = op == "boss"}))
        o.platforms = o.platforms or {}  -- Ziel kam erst nach Phasenbeginn dazu (älterer Spielstand)
        if p then o.platforms[#o.platforms + 1] = p end
        -- Auftrag eines Bergungsschiffs: dieses Schiff wird sicher zum Wrack (wrecks.start)
        local e = p and obj.wreck and ships.get(p)
        if e then e.wreck_sure = true end
      end
      if #o.platforms > 0 then
        tell({"nomad-hive.mission-ships-arrived", title(site), config.loc_name(location(parent))},
          "utility/alert_destroyed")
      end
    end
    for _, p in pairs(o.platforms or {}) do
      if p and p.valid and ships.data()[p.index] then return false end
    end
    o.done = true
  elseif obj.k == "kill" then
    o.left = count_in_base(site, obj.names)
    if o.left == 0 or site.destroyed then o.done = true end
  elseif obj.k == "camps" then
    if site.town_owner == "terran" and not m.camps then
      if not active then return false end
      build_camps(parent, site, obj.n)
    end
    local alive = 0
    for _, c in pairs(m.camps or {}) do if camp_alive(site, c) then alive = alive + 1 end end
    o.alive = alive
    o.total = #(m.camps or {})
    if alive == 0 or site.destroyed then o.done = true end
  elseif obj.k == "hold" then
    if not active then return false end
    if present(site, obj.near) then o.have = (o.have or 0) + 300 end
    if o.have >= config.ticks(obj.minutes * 3600) then o.done = true end
  elseif obj.k == "base" then
    if site.destroyed then o.done = true end
  elseif obj.k == "seize" then
    if seize_step(site, o, site.ground_op and obj.style or nil) then
      o.done = true
      if site.ground_op and missions.ground then missions.ground.on_seized(parent, site, obj, o) end
    end
  elseif obj.k == "defend" then
    if not active then return false end
    if towns.defend_step(site, o, obj, present(site)) then
      o.done = true
      if o.failed then
        m.town_fell = true
        tell({site.town_owner == "terran" and "nomad-hive.terran-fell" or "nomad-hive.town-fell", title(site)}, "utility/game_lost")
      else
        m.town_share = o.houses / o.houses0
      end
    end
  end
  return o.done == true
end

-- Belohnung am Ende einer Kette: Grundbeute × (1 + chain_bonus × weitere Abschnitte).
local function chain_loot(site, list)
  local legs = site.chain and site.chain.legs or 1
  if legs <= 1 then return list end
  local f = 1 + config.MISSION.chain_bonus * (legs - 1)
  local out = {}
  for _, it in pairs(list) do
    local name, count = it.name or it[1], it.count or it[2]
    out[#out + 1] = {name = name, count = math.ceil(count * f), quality = it.quality or it[3]}
  end
  return out
end

local function finish(parent, site)
  local m = site.mission
  if site.ground_op and missions.ground then return missions.ground.finish(parent, site) end
  m.done = game.tick
  -- Erster Auftrag erfüllt (scripts/civil.lua): erst danach kommen Zivilschiffe mit weiteren Aufträgen
  for _, fj in pairs(storage.nh_first_job or {}) do
    if fj.state == "taken" and fj.slot == parent then fj.state = "done" fj.done = game.tick end
  end
  local def = config.SHIPS[site.base_kind] or {}
  local list = {}
  local chain = site.chain
  local more = chain and chain.leg < chain.legs
  if m.type == "kolonie" then
    list = {}  -- Kolonie: Beute kam schon mit der zerstörten Basis (BASE_LOOT)
  elseif more then
    -- Abschnitt einer Kette: die Spur führt weiter (Belohnung erst am Ende)
    local nxt = missions.sites and missions.sites.next_leg(parent, site)
    if nxt then
      tell({"nomad-hive.mission-leg-done", title(site), chain.leg, chain.legs,
        config.loc_name(location(nxt))}, "utility/new_objective")
    else
      more = false  -- kein freier Platz mehr: Kette endet hier mit voller Belohnung
    end
  end
  mevents.close(site, more)  -- offene Zwischenfälle abschließen (Fluchtschiff entkommt, Blitz nur am Ende)
  if site.town_owner and site.town_owner ~= "civil" and site.town_owner ~= "terran" then  -- Siedlung befreit: Häuser zivil, Markt, Ruf
    local n = towns.liberate(site)
    tell({"nomad-hive.town-liberated", title(site), n}, "utility/research_completed")
    for _, f in pairs(game.forces) do
      if ships.is_target_force(f) and f.is_space_location_unlocked(location(parent)) then reputation.add(f, config.TOWN.rep) end
    end
  end
  if site.town_owner == "terran" and not m.town_fell then terran.thank(site) end  -- Überlebende laufen über
  -- Stadt verteidigt: Ruf nach Anteil stehender Häuser, gefallen → Ruf weg, keine Belohnung
  if m.town_fell or m.town_share then
    for _, f in pairs(game.forces) do
      if site.town_owner ~= "terran" and ships.is_target_force(f) and f.is_space_location_unlocked(location(parent)) then
        reputation.add(f, m.town_fell and config.TOWN.defend.fail_rep or math.floor(config.TOWN.rep * 1.5 * m.town_share + 0.5))
      end
    end
    if m.town_share then
      tell({site.town_owner == "terran" and "nomad-hive.terran-saved" or "nomad-hive.town-saved", title(site), math.floor(m.town_share * 100 + 0.5)}, "utility/research_completed")
    end
  end
  if not more and m.type ~= "kolonie" and not m.town_fell then
    -- Fraktions-Missionen: keine Hive-Grundbeute, nur die der Fraktion (def.loot) und die Bonus-Gebäude
    if not site.foe then
      for _, it in pairs(chain_loot(site, config.MISSION.loot)) do list[#list + 1] = it end
    end
    for _, it in pairs(chain_loot(site, config.mission_loot(def))) do list[#list + 1] = it end
    local lf = config.MISSION_LENGTH.reward[m.length or "normal"] or 1
    if lf ~= 1 then  -- Missions-Länge: lang doppelt, kurz weniger
      for _, it in pairs(list) do
        local n = it.count or it[2]
        n = math.max(1, math.floor(n * lf + 0.5))
        if it.count then it.count = n else it[2] = n end
      end
    end
    if m.town_share then  -- verteidigte Stadt: Belohnung nach Anteil stehender Häuser
      for _, it in pairs(list) do
        local n = it.count or it[2]
        n = math.max(1, math.floor(n * m.town_share + 0.5))
        if it.count then it.count = n else it[2] = n end
      end
    end
    for _, it in pairs(missions.bonus(site)) do
      if site.town_owner == "terran" and m.town_share then  -- Dank der Terraner nach stehenden Gebäuden
        it = {name = it.name, count = math.max(1, math.floor(it.count * m.town_share + 0.5)), quality = it.quality}
      end
      list[#list + 1] = it
    end
    local op = missions.TYPES[m.type].outpost
    if op then
      -- Zähler zerstörter Außenposten (User, 2026-12-03), je Schwierigkeit
      storage.nh_outpost_req = storage.nh_outpost_req or {n = 0}
      local req = storage.nh_outpost_req
      req.done = req.done or {}
      req.done[op] = (req.done[op] or 0) + 1
    end
    if op then  -- Außenposten: Beute nach Schwierigkeit
      local f = config.OUTPOST.reward[op] or 1
      for _, it in pairs(list) do
        local n = it.count or it[2]
        n = math.max(1, math.floor(n * f + 0.5))
        if it.count then it.count = n else it[2] = n end
      end
    end
    -- Hive-Waffen als Zufallsfund (Boss sicher 2, schwer 35 % eine; nicht mit der Schwierigkeit skaliert)
    local drop = op and config.HIVE_WEAPON_DROPS[op]
    if drop and math.random() < drop.chance then
      for _ = 1, drop.count do
        local w = config.random_hive_weapon()
        if w then
          list[#list + 1] = {name = w, count = 1,
            quality = config.hive_weapon_quality(site.tier, op == "boss" and config.HIVE_WEAPON_BOSS or 0)}
        end
      end
    end
    -- Bezahlung des Auftraggebers (Zivil-Auftrag / erster Auftrag, scripts/civil.lua)
    local late = site.job and site.job.due and game.tick > site.job.due
    for _, it in pairs(site.extra_loot or (chain and chain.extra_loot) or {}) do
      if late then  -- Frist verpasst: nur ein Teil der Bezahlung
        local n = math.max(1, math.floor((it.count or it[2]) * config.CIVIL.job.late_pay + 0.5))
        it = {name = it.name or it[1], count = n, quality = it.quality or it[3]}
      end
      list[#list + 1] = it
    end
    if site.job and missions.on_job_done then pcall(missions.on_job_done, parent, site, not late) end
    mevents.on_finish(site, list)  -- Blitzangriff: Zusatzbeute
    deliver(parent, site, list)
    tell({config.loot_key("nomad-hive.mission-complete"), title(site)}, "utility/game_won")
  elseif m.type == "kolonie" then
    tell({"nomad-hive.colony-mission-done", config.loc_name(location(parent))}, "utility/game_won")
  end
  -- Händler kommt nach jeder Mission und jedem 2. Außenposten (User, 2026-12-04); scripts/trader.lua holt den Ruf ab
  if not more then
    local op = missions.TYPES[m.type] and missions.TYPES[m.type].outpost
    local call = not op
    if op then
      storage.nh_outpost_req = storage.nh_outpost_req or {n = 0}
      local req = storage.nh_outpost_req
      req.trader = (req.trader or 0) + 1
      call = req.trader % config.TRADER.outposts_per_visit == 0
    end
    -- an den echten Planeten (User: „Vulkanus 2 besiegt → Händler nach Vulkanus“), nicht an den Platz
    local planet = missions.sites and missions.sites.planet_of(parent)
    if planet and not prototypes.space_location[planet] then planet = nil end
    if call then storage.nh_trader_call = {location = planet or location(parent), slot = location(parent), tick = game.tick} end
  end
  site.lock_pending = true
  site.free_at = game.tick + config.ticks(config.MISSION.cooldown)
  if m.type == "kolonie" or more then return end
  storage.nh_mission_log = storage.nh_mission_log or {}
  table.insert(storage.nh_mission_log, 1, {kind = site.base_kind, type = m.type, parent = parent, done = game.tick,
    took = game.tick - ((chain and chain.started) or m.started or game.tick), loot = list,
    outpost = missions.TYPES[m.type].outpost,
    legs = chain and chain.legs})
  while #storage.nh_mission_log > 12 do table.remove(storage.nh_mission_log) end
end

-- Beute in den Hub (User, 2026-12-04): Inhalt eines eingenommenen Tresors fliegt in den Hub eines eigenen Schiffs im
-- Orbit, sonst zum gelandeten T.H.U.D-Hub/Landeplatz, zur Figur oder wartet im Orbit. Der leere Tresor verschwindet.
function missions.vault_send(player, vault)
  if not (vault and vault.valid and vault.name == "nh-hive-vault") then return end
  if vault.force ~= player.force then
    player.create_local_flying_text{text = {"nomad-hive.vault-not-yours"}, create_at_cursor = true}
    return
  end
  if player.opened == vault then player.opened = nil end
  return missions.vault_empty(player.force, vault)
end

function missions.vault_empty(force, vault)
  if not (force and vault and vault.valid and vault.force == force) then return end
  local inv = vault.get_inventory(defines.inventory.chest)
  local items = {}
  for _, it in pairs(inv.get_contents()) do items[#items + 1] = {name = it.name, count = it.count, quality = it.quality} end
  if #items == 0 then return end
  local parent = vault.surface.name:match("^nh%-hive%-(.+)$")
  local planet = parent and missions.sites and missions.sites.planet_of(parent)
  local where = lootfly.deliver(vault.surface, vault.position, parent and location(parent), planet, items,
    function(f) return f == force end, {orbit_first = true, force = force})
  inv.clear()
  local pos, surface = vault.position, vault.surface
  vault.destroy()
  surface.create_entity{name = "medium-explosion", position = pos}
  config.tell(force, {"nomad-hive.vault-sent-" .. (where or "ground")})
  return where
end

-- Alle 5 s (aus sites.tick) je Missions-Ort.
function missions.tick(parent, site)
  local m = site.mission
  if not m or m.done then return end
  local phases = missions.phases(m)
  mevents.tick(parent, site)
  if m.done then return end
  -- Ziele aller Phasen prüfen (Boden zählt auch vorher), die aktuelle entscheidet.
  for idx, phase in ipairs(phases) do
    m.state[idx] = m.state[idx] or {}
    for i, obj in ipairs(phase) do
      m.state[idx][i] = m.state[idx][i] or {}
      if idx >= m.phase and not (site.ground_op and obj.k == "seize") and obj.k ~= "orbit" and obj.k ~= "hold" and obj.k ~= "defend" then check(parent, site, obj, m.state[idx][i], false) end
    end
  end
  local phase = phases[m.phase]
  local all = true
  for i, obj in ipairs(phase) do
    if not check(parent, site, obj, m.state[m.phase][i], true) then all = false end
  end
  if not all then return end
  if m.town_fell and site.town_owner == "terran" then  -- Terraner-Basis gefallen: Mission vorbei, keine Beute
    finish(parent, site)
    return
  end
  deliver(parent, site, phase.loot)
  tell({"nomad-hive.mission-phase-done", title(site), {"nomad-hive-mphase." .. missions.phase_key(m, m.phase)}},
    "utility/new_objective")
  m.phase = m.phase + 1
  if m.phase > #phases then
    finish(parent, site)
    return
  end
  begin_phase(parent, site)
  tell({"nomad-hive.mission-phase-start", title(site), m.phase, #phases,
    {"nomad-hive-mphase." .. missions.phase_key(m, m.phase)}, {"nomad-hive-mphase-text." .. missions.phase_key(m, m.phase)}})
end

-- Für das Fenster: Phasen mit Zielen und Fortschritt.
function missions.status(site)
  local m = site and site.mission
  if not m then return nil end
  local phases = missions.phases(m)
  local out = {type = m.type, icon = phases.icon, phase = m.phase, count = #phases, done = m.done, started = m.started,
    length = m.length,
    phases = {}, bonus = m.type ~= "kolonie" and missions.bonus(site) or {}, chain = site.chain,
    ground = phases.ground, aborted = m.aborted, outpost = phases.outpost, events = mevents.status(site)}
  for idx, phase in ipairs(phases) do
    local st = m.state[idx] or {}
    local p = {key = missions.phase_key(m, idx), state = (m.done or idx < m.phase) and "done" or (idx == m.phase and "active" or "todo"),
      loot = phase.loot, objectives = {}}
    for i, obj in ipairs(phase) do
      local o = st[i] or {}
      local e = {k = obj.k, label = obj.label, done = o.done or p.state == "done"}
      if obj.k == "orbit" then
        local alive = 0
        for _, pl in pairs(o.platforms or {}) do if pl and pl.valid and ships.data()[pl.index] then alive = alive + 1 end end
        e.alive = alive
        e.eta = (not o.spawned and o.spawn_at) and math.max(0, o.spawn_at - game.tick) or nil
        e.station = obj.ships[1] == "@station"
      elseif obj.k == "kill" then
        e.total = o.total or m.kill_totals[obj.label or i] or 0
        e.left = o.left or e.total
        e.names = obj.names
        e.countdown = mevents.countdown(o)
        e.launched = o.launched
      elseif obj.k == "camps" then
        e.total = o.total or m.camps and #m.camps or obj.n
        e.alive = o.alive or e.total
      elseif obj.k == "hold" then
        e.have = o.have or 0
        e.need = config.ticks(obj.minutes * 3600)
      elseif obj.k == "defend" then
        e.have = o.have or 0
        e.need = o.need or config.ticks(obj.minutes * 3600)
        e.houses, e.houses0 = o.houses, o.houses0
        e.idle, e.failed, e.wave_in = o.idle, o.failed, o.wave_in
        e.from, e.final = o.gates and o.wave_in and o.from or nil, o.final
      elseif obj.k == "seize" then
        e.have = o.have or 0
        e.need = SEIZE.seconds * 60
        e.contested = o.contested
        e.idle = o.idle
        e.lost = o.lost  -- Selbstzerstörung (Zwischenfall): Tresor gesprengt
        e.vault = obj.vault
        -- Eingenommen und noch etwas drin → Knopf „Beute in den Hub“
        local v = o.vault
        e.vault_ready = o.done and v and v.valid and v.force.name ~= config.FORCE
          and not v.get_inventory(defines.inventory.chest).is_empty() or nil
      end
      p.objectives[#p.objectives + 1] = e
    end
    out.phases[idx] = p
  end
  return out
end

-- Abgeschlossene Missionen (neueste zuerst).
function missions.log() return storage.nh_mission_log or {} end

-- Für scripts/mission-events.lua
missions.ship_kind = ship_kind
missions.place_vault = place_vault
missions.seize_step = seize_step
missions.deliver = deliver
missions.tell = tell
missions.SEIZE = SEIZE
mevents.M = missions

return missions
