-- Siedlungen auf Missions-Plätzen (Bauplan docs/plan-siedlungen.md, Stufe 2, User 2026-12-07).
--
-- Grundrisse aus dem Generator (tools/shipgen/settlementgen.py, role "settlement", Feld settlement =
-- dorf/stadt/grossstadt): Häuser heißen nh-town-<art>-civil, hier bekommt jedes die Endung des Bewohners
-- (hive/zerg/toss/redarmy/civil) und dessen Force. Straßen (r) werden Steinpflaster, der Platz (c) Beton.
-- Die Verteidigungsplätze (`defense`, 3x3) füllt towns.build je Bewohner: Hive = Geschütze und Kasernen,
-- Fraktionen = ERM-Geschütze der Rasse, Zivil = Geschütze. Tore der Fraktionen werden Fraktions-Tore.
--
-- Missionen: "stadt" (Hive-besetzt, scripts/missions.lua) und "erm-<rasse>-stadt" (scripts/erm-missions.lua).
-- Am Ende wird die Stadt befreit (towns.liberate): übrige Häuser werden zivil, der Markt öffnet, Ruf steigt.
local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local erm = require("scripts.erm-missions")
local factions = require("scripts.faction-ships")

local towns = {}

-- Hive-Mission „Besetzte Stadt“: Platzhalter-Entwurf, den hive-sites.generated wie jede Missions-Basis wählt
-- (Missions-Art "stadt"); den Grundriss sucht towns.build nach Missions-Stufe aus.
config.SHIPS["mission-stadt"] = {class = "base", role = "mission", mission = "stadt", town = "hive"}

-- Größe nach Missions-Stufe
local function size_of(tier)
  tier = tier or 0
  return tier <= 2 and "dorf" or (tier <= 5 and "stadt" or "grossstadt")
end

function towns.pick(tier)
  local want = size_of(tier)
  local list = {}
  for name, def in pairs(config.SHIPS) do
    if def.class == "base" and def.role == "settlement" and def.settlement == want then list[#list + 1] = name end
  end
  table.sort(list)
  return #list > 0 and list[math.random(#list)] or nil
end

-- Verteidigung je Bewohner und Stufe: Liste von Gebäude-Namen, reihum auf die Plätze verteilt.
local function defenders(owner, tier, lvl)
  if owner == "hive" or owner == "civil" then
    local list = {"gun-turret", "gun-turret", "rocket-turret"}
    if owner == "hive" then
      list[#list + 1] = "nh-barracks"
      if tier >= 4 and prototypes.entity["nh-hive-gatling"] then list[#list + 1] = "nh-hive-gatling" end
    end
    return list
  end
  local bases = ({zerg = {"sunken_colony", "spore_colony"}, toss = {"cannon", "acid-cannon"},
    redarmy = {"gun-turret", "rocket-turret"}})[owner] or {}
  local out = {}
  for _, b in pairs(bases) do
    local n = erm.name(owner, b, lvl)
    if n and prototypes.entity[n] then out[#out + 1] = n end
  end
  return out
end

local function force_of(owner)
  if owner == "hive" then return game.forces[config.FORCE] end
  if owner == "civil" then return game.forces[config.CIVIL_FORCE] end
  local r = erm.RACES[owner]
  return r and game.forces[r.force]
end

-- Stadt `kind` für `owner` bei `at` bauen. `lay` = sites.lay_base. Setzt die Felder, die hive-sites für eine Basis
-- erwartet (wie factions.build_base). false = kein Grundriss.
function towns.build(surface, site, at, lay, owner)
  local kind = site.town_kind or towns.pick(site.tier)
  local src = kind and config.SHIPS[kind]
  local force = force_of(owner)
  if not (src and force) then return false end
  config.unpack(src)
  local tier = site.tier or 0
  local lvl = owner ~= "hive" and owner ~= "civil" and erm.level(site) or nil
  local gate = owner ~= "hive" and owner ~= "civil" and prototypes.entity["nh-faction-gate-" .. owner] and
    ("nh-faction-gate-" .. owner) or "gate"
  local ents = {}
  for _, e in pairs(src.entities) do
    local name = e.name:gsub("%-civil$", "-" .. owner)
    if name == "gate" then name = gate end
    ents[#ents + 1] = {name = name, u = e.u, v = e.v, direction = e.direction}
  end
  -- Verteidigung auf die Plätze
  local list = defenders(owner, tier, lvl or 1)
  local guns = 0
  for i, d in ipairs(src.defense or {}) do
    local u, v = d:match("^(-?%d+),(-?%d+)")
    if u and #list > 0 then
      ents[#ents + 1] = {name = list[(i - 1) % #list + 1], u = tonumber(u), v = tonumber(v), direction = 0}
      guns = guns + 1
    end
  end
  local def = {class = "base", role = "settlement", tile_rows = src.tile_rows, entities = ents}
  lay(surface, def, at, {force = force, level = lvl, tier = tier})
  -- Straßen und Platz pflastern, auch über Wasser (lay_base füllt nur Bauflächen '#' mit Fundament)
  local rows = src.tile_rows
  local tiles = {}
  local road = prototypes.tile["stone-path"] and "stone-path"
  local plaza = prototypes.tile["concrete"] and "concrete" or road
  for r, text in ipairs(rows and rows.rows or {}) do
    for col = 1, #text do
      local ch = text:sub(col, col)
      local name = (ch == "r" and road) or (ch == "c" and plaza) or nil
      if name then
        local x, y = at.x + rows.u0 + col - 1, at.y + rows.v0 + r - 1
        tiles[#tiles + 1] = {name = name, position = {x, y}}
      end
    end
  end
  if #tiles > 0 then surface.set_tiles(tiles, true, false, true, false) end
  -- Markt der Bewohner: unzerstörbar, solange besetzt (öffnet beim Befreien, towns.liberate)
  for _, m in pairs(surface.find_entities_filtered{name = "market", position = at, radius = 4}) do
    m.destructible = false
    m.minable_flag = false
  end
  -- Wachen in den Gassen: Fraktionen ihre Einheiten, Hive über die Kasernen (Wellen wie bei jeder Hive-Basis)
  local R = ships.extent(def)
  if lvl then
    local r = erm.RACES[owner]
    for _ = 1, 6 + 3 * lvl do
      local name = factions.brood_unit(owner, math.min(5, lvl))
      local pos = name and surface.find_non_colliding_position(name,
        {at.x + math.random(-R + 6, R - 6), at.y + math.random(-R + 6, R - 6)}, 10, 1)
      if pos then pcall(surface.create_entity, {name = name, position = pos, force = r.force}) end
    end
  end
  site.surface = surface
  site.base_built = true
  site.base_at = at
  site.town_kind = kind
  site.town_owner = owner
  if lvl then site.foe = force end
  site.no_land = math.ceil(R + config.NO_LAND_MARGIN)
  site.zone = rendering.draw_circle{surface = surface, target = at, radius = site.no_land,
    color = {r = 0.8, g = 0.4, b = 0.1, a = 0.6}, width = 6, filled = false, draw_on_ground = true, visible = false}
  site.zone_seen = nil
  return true, guns
end

-- Mission geschafft: übrige Häuser der Besatzer werden zivil (gleiche Stelle, gleicher Anteil Leben), Markt zivil.
function towns.liberate(site)
  local s = site.surface
  local owner = site.town_owner
  if not (s and s.valid and owner and owner ~= "civil" and site.base_at) then return 0 end
  local civil = game.forces[config.CIVIL_FORCE]
  if not civil then return 0 end
  local r = (site.no_land or 80)
  local area = {{site.base_at.x - r, site.base_at.y - r}, {site.base_at.x + r, site.base_at.y + r}}
  local n = 0
  for _, e in pairs(s.find_entities_filtered{area = area, type = "simple-entity-with-force"}) do
    local base = e.valid and e.name:match("^(nh%-town%-%a+)%-" .. owner .. "$")
    if base and prototypes.entity[base .. "-civil"] then
      local pos, ratio = e.position, e.get_health_ratio() or 1
      e.destroy()
      local c = s.create_entity{name = base .. "-civil", position = pos, force = civil}
      if c then
        c.health = c.max_health * ratio
        n = n + 1
      end
    end
  end
  for _, m in pairs(s.find_entities_filtered{area = area, name = "market"}) do
    if m.valid and m.force ~= civil then m.force = civil m.destructible = true end
  end
  site.town_owner = "civil"
  return n
end

return towns
