-- Assimilierte Hive-Truppen (User 2026-12-06: „Hive braucht Zugang zu mehr Waffen, von jeder Fraktion“, „20 % Hive,
-- 80 % andere Truppen, absolut zufällig“). Jede Hive-Bodeneinheit wird hier gewürfelt:
--   own (20 %)  eigene Soldaten/Drohnen (2:1)
--   sonst       zufällige Fraktion (Beißer oder aktive ERM-Rasse, gleich wahrscheinlich), daraus zufällige Einheit.
-- Stufe (band 1–3) aus der Fortschrittsstufe (0–2/3–5/6–8) + Bedrohung (menace.bands); mit top_band die höchste
-- erreichte, sonst eine zufällige darunter. ERM-Einheiten in Stufe 1/3/5 + Bedrohung (menace.erm_levels).
-- Gilt für Basis-Wellen, Kasernen (on_entity_spawned), Invasionen, Überfälle, Gegenschläge, Funde, Schwarm, Arena.
-- Nicht beim Entern im Schiffskampf (dort Hive-Soldaten/Fraktions-Brut wie bisher).
local config = require("scripts.config")
local erm = require("scripts.erm-missions")
local progress = require("scripts.progress")
local menace = require("scripts.menace")

local troops = {}

troops.BITERS = {{"small-biter", "small-spitter", "medium-biter"},
  {"medium-biter", "medium-spitter", "big-biter", "big-spitter"},
  {"big-biter", "big-spitter", "behemoth-biter", "behemoth-spitter"}}
troops.EASY_BITERS = {"small-biter", "small-spitter"}  -- erste Überfälle im Vanilla-Start
local ERM_LEVEL = {1, 3, 5}
local RACES = {"zerg", "toss", "redarmy"}

local function C() return config.HIVE_TROOPS end

-- Höchste Fortschrittsstufe der Spieler-Forces
local function player_tier()
  local list = {}
  for _, f in pairs(game.forces) do
    if #f.players > 0 then list[#list + 1] = f end
  end
  return progress.max(list)
end

function troops.band_of(tier)
  return math.max(1, math.min(3, 1 + math.floor((tier or 0) / 3) + menace.bands()))
end

-- Name einer zufälligen fremden Einheit der Stufe band (ohne eigene). easy = nur kleine Beißer/Spucker
function troops.foreign(band, easy)
  local sources = {"biters"}
  for _, r in pairs(RACES) do if erm.active(r) then sources[#sources + 1] = r end end
  local src = sources[math.random(#sources)]
  if src == "biters" then
    local pool = easy and troops.EASY_BITERS or troops.BITERS[band]
    return pool[math.random(#pool)]
  end
  local pool = erm.RACES[src].units[band]
  return erm.name(src, pool[math.random(#pool)], math.min(10, ERM_LEVEL[band] + menace.erm_levels()))
end

function troops.own()
  return math.random() < 1 / 3 and "nh-drone" or "nh-soldier"
end

-- Eine Hive-Einheit würfeln. tier = Fortschrittsstufe 0–8 (nil = höchste der Spieler), kind "drone"/"soldier"
-- für die eigenen (nil = 2:1).
function troops.pick(tier, kind, easy)
  if not config.opt("hive-assimilate") or math.random() < C().own then
    if kind == "drone" then return "nh-drone" elseif kind == "soldier" then return "nh-soldier" end
    return troops.own()
  end
  local top = troops.band_of(tier or player_tier())
  local band = (top == 1 or math.random() < C().top_band) and top or math.random(1, top - 1)
  local name = troops.foreign(band, easy)
  if name and prototypes.entity[name] then return name end
  return troops.own()
end

-- Einheit erzeugen (sucht freien Platz für den gewürfelten Prototyp)
function troops.spawn(surface, pos, tier, kind, radius, force)
  local name = troops.pick(tier, kind)
  local p = surface.find_non_colliding_position(name, pos, radius or 10, 0.5)
  if not p then return end
  local ok, u = pcall(surface.create_entity, {name = name, position = p, force = force or config.FORCE})
  if ok and u and u.valid then return u end
end

-- Kasernen der Hive-Basen spawnen von selbst nh-soldier/nh-drone → hier tauschen (80 %).
function troops.on_spawned(event)
  local s, u = event.spawner, event.entity
  if not (s and s.valid and u and u.valid and s.name == "nh-barracks") then return end
  if u.force.name ~= config.FORCE then return end
  local name = troops.pick(nil, u.name == "nh-drone" and "drone" or "soldier")
  if name == u.name then return end
  local surface, pos = u.surface, u.position
  local p = surface.find_non_colliding_position(name, pos, 8, 0.5)
  if not p then return end
  local ok, n = pcall(surface.create_entity, {name = name, position = p, force = u.force})
  if ok and n and n.valid then u.destroy() end
end

return troops
