-- Geschütze gegen Hive-Gebäude (User, 2026-12-03: „meine Geschütztürme schießen nicht auf seine Gebäude bei einer
-- Mission“). Factorio-Geschütze greifen von selbst nur militärische Ziele an (Geschütze, Einheiten, Kasernen) –
-- Mauern, Fabriken, Kraftwerke, Masten, Roboports und Radare der Hive ignorieren sie. Alle 2 s bekommen Geschütze
-- der Spieler um Hive-Basen (Missionen, Kolonien, Mütter) und Invasions-Vorposten, die gerade kein Ziel haben, das
-- nächste Hive-Gebäude in Reichweite als shooting_target. Militärische Ziele wählt das Spiel weiter selbst zuerst.

local config = require("scripts.config")
local sites = require("scripts.hive-sites")

local assist = {}

local TYPES = {"ammo-turret", "electric-turret", "fluid-turret"}
local PER_AREA = 80        -- höchstens so viele Geschütze je Gebiet und Durchlauf
local AROUND_BASE = 250    -- Suchradius um eine Basis über die Sperrzone hinaus (Außenposten liegen weiter draußen)

local range_cache = {}
local function range_of(turret)
  local r = range_cache[turret.name]
  if r then return r end
  local ap = turret.prototype.attack_parameters
  r = ap and ap.range or 18
  range_cache[turret.name] = r
  return r
end

local function areas()
  local out = {}
  for _, parent in pairs(sites.list()) do
    local site = sites.get(parent)
    if site and site.base_at and site.surface and site.surface.valid and not site.destroyed then
      out[#out + 1] = {surface = site.surface, at = site.base_at, r = (site.no_land or 60) + AROUND_BASE}
    end
  end
  for _, o in pairs(storage.nh_outposts or {}) do
    if o.surface and o.surface.valid and o.at then
      out[#out + 1] = {surface = o.surface, at = o.at, r = (o.radius or 30) + 80}
    end
  end
  return out
end

local function best_target(turret, hive)
  local range = range_of(turret)
  local p = turret.position
  local best, bd
  for _, e in pairs(turret.surface.find_entities_filtered{position = p, radius = range, force = hive}) do
    if e.valid and e.is_entity_with_health and e.destructible and e.type ~= "unit" then
      local dx, dy = e.position.x - p.x, e.position.y - p.y
      local d = dx * dx + dy * dy
      if not bd or d < bd then best, bd = e, d end
    end
  end
  return best
end

-- Leistung (2026-12-06, je Basis ~0,2–0,5 ms): nur Geschütze der Spieler-Forces suchen; ein Gebiet ohne eigene
-- Geschütze wird IDLE Ticks lang übersprungen (storage.nh_assist_idle).
local IDLE = 1800
local function player_forces(hive)
  local out = {}
  for _, f in pairs(game.forces) do
    if f ~= hive and f.name ~= "enemy" and f.name ~= "neutral" and not config.is_ai(f) and f.is_enemy(hive) then
      out[#out + 1] = f
    end
  end
  return out
end

function assist.tick()
  local hive = game.forces[config.FORCE]
  if not hive then return end
  local forces = player_forces(hive)
  if #forces == 0 then return end
  storage.nh_assist_idle = storage.nh_assist_idle or {}
  local idle = storage.nh_assist_idle
  for _, a in pairs(areas()) do
    local key = a.surface.index .. ":" .. math.floor(a.at.x) .. ":" .. math.floor(a.at.y)
    if (idle[key] or 0) > game.tick then goto next_area end
    local list = a.surface.find_entities_filtered{type = TYPES, force = forces,
      area = {{a.at.x - a.r, a.at.y - a.r}, {a.at.x + a.r, a.at.y + a.r}}}
    if #list == 0 then idle[key] = game.tick + IDLE else idle[key] = nil end
    local n = 0
    for _, t in pairs(list) do
      if t.valid and t.force ~= hive and t.force.is_enemy(hive) then
        local cur = t.shooting_target
        if not (cur and cur.valid) then
          local e = best_target(t, hive)
          if e then pcall(function() t.shooting_target = e end) end
        end
        n = n + 1
        if n >= PER_AREA then break end
      end
    end
    ::next_area::
  end
end

return assist
