-- Flottenkämpfe (User 2026-12-05): Gegner (Hive und Fraktionen) kommen als Verband – mehrere Schiffe auf EINER
-- Plattform, verbunden durch durchsichtige Felder (nh-fleet-link; ohne Verbindung zum Hub fielen Teile ab).
-- Das erste Schiff (Flaggschiff) steht am echten Hub, jedes weitere bekommt einen Ersatz-Hub (nh-fleet-hub).
-- Flaggschiff + 2–4 kleinere Begleiter, im Late Game dazu große Partner (config.FLEET). Abstände zufällig, eher groß.
-- Der Kampf (scripts/combat.lua fleet_tick) zählt jedes Schiff einzeln: fällt ein Hub, ist nur dieses Schiff erledigt
-- (Beute je Schiff), der Kampf endet mit dem letzten.
-- entry.fleet = {members = {{kind, at = {x, y}, r, hub (LuaEntity), real = true|nil, down = tick|nil}}}

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local factions = require("scripts.faction-ships")

local fleet = {}

local CLASS_INDEX = config.CLASS_INDEX

local function weighted(list)
  local total = 0
  for _, e in pairs(list) do total = total + e[2] end
  local r = math.random() * total
  for _, e in pairs(list) do
    r = r - e[2]
    if r <= 0 then return e[1] end
  end
  return list[1][1]
end

local function class_of(kind)
  local def = config.SHIPS[kind] or {}
  return CLASS_INDEX[def.size_class or def.class or ""] or 2
end

-- Wie viele Schiffe insgesamt (mit dem Flaggschiff)? opts: heavy (schwerer Angriff), boss, mission.
-- User 2026-12-07: Flaggschiff + 2–4 kleinere Begleiter, im Late Game dazu weitere große Schiffe.
function fleet.size(kind, opts)
  if not config.opt("fleets") then return 1 end
  local c = config.FLEET
  local top = class_of(kind)
  local n = 1
  if top > 1 then n = n + weighted(c.escorts) end
  if top >= c.late_class then n = n + weighted(c.late_partners) end
  if top > 1 and opts.heavy then n = n + math.random(c.heavy_extra[1], c.heavy_extra[2]) end
  if top > 1 and opts.boss then n = n + math.random(c.boss_extra[1], c.boss_extra[2]) end
  if top > 1 and opts.mission then n = n + math.random(c.mission_extra[1], c.mission_extra[2]) end
  return math.min(n, c.max)
end

-- Ein Schiff der Klasse t (Fraktionen bleiben unter sich, ihre Leiter endet beim Kreuzer).
local function ship_of(def, t)
  if def.faction then return factions.pick(def.faction, t) end
  return config.resolve(config.TIERS[t])
end

-- Begleiter zum Flaggschiff `kind`, `n` Stück: im Late Game zuerst die großen Partner, dann kleinere Begleiter
-- (1 bis escort_below Klassen kleiner). Die Klassen werden gemischt gezogen, jede erst einmal, dann wieder von vorn
-- (User: „kommen immer die gleichen Klassen“).
function fleet.escorts(kind, n)
  local c = config.FLEET
  local def = config.SHIPS[kind] or {}
  local top = class_of(kind)
  local out = {}
  local partners = 0
  if top >= c.late_class then
    partners = math.min(n, weighted(c.late_partners))
    for _ = 1, partners do out[#out + 1] = ship_of(def, math.random(top - c.late_below, top)) end
  end
  local lo, hi = math.max(1, top - c.escort_below), math.max(1, top - 1)
  local bag = {}
  for _ = partners + 1, n do
    if #bag == 0 then
      for t = lo, hi do bag[#bag + 1] = t end
    end
    local t = table.remove(bag, math.random(#bag))
    out[#out + 1] = ship_of(def, t)
  end
  return out
end

local function overlaps(placed, at, r)
  for _, p in pairs(placed) do
    local need = p.r + r + config.FLEET.min_gap
    if (p.at.x - at.x) ^ 2 + (p.at.y - at.y) ^ 2 < need * need then return true end
  end
  return false
end

-- Verbindung: zwei Felder breiter Streifen von a nach b, nur über leerem All.
local function link(surface, a, b)
  local tiles, seen = {}, {}
  local dx, dy = b.x - a.x, b.y - a.y
  local steps = math.ceil(math.max(math.abs(dx), math.abs(dy)))
  for i = 0, steps do
    local x, y = math.floor(a.x + dx * i / steps), math.floor(a.y + dy * i / steps)
    for _, o in pairs{{0, 0}, {1, 0}, {0, 1}, {1, 1}} do
      local k = (x + o[1]) .. "," .. (y + o[2])
      if not seen[k] then
        seen[k] = true
        if surface.get_tile(x + o[1], y + o[2]).name == "empty-space" then
          tiles[#tiles + 1] = {name = "nh-fleet-link", position = {x + o[1], y + o[2]}}
        end
      end
    end
  end
  if #tiles > 0 then surface.set_tiles(tiles, true, false, true, false) end
end

-- Weitere `n - 1` Schiffe an die frisch gebaute Plattform hängen.
function fleet.extend(platform, n)
  local entry = ships.get(platform)
  if not (entry and n and n > 1) then return 0 end
  local surface = platform.surface
  local main = config.SHIPS[entry.kind]
  local members = {{kind = entry.kind, at = {x = 0, y = 0}, r = ships.extent(main), hub = platform.hub, real = true}}
  local c = config.FLEET
  for _, kind in ipairs(fleet.escorts(entry.kind, n - 1)) do
    local def = kind and config.SHIPS[kind]
    if def then
      local r = ships.extent(def)
      local at, anchor
      for _ = 1, 30 do
        anchor = members[math.random(#members)]
        local a = math.random() * 2 * math.pi
        -- eher großer Abstand: Wurzel zieht die Zufallszahl nach oben
        local gap = c.gap[1] + (c.gap[2] - c.gap[1]) * math.sqrt(math.random())
        local d = anchor.r + r + gap
        local cand = {x = math.floor(anchor.at.x + math.cos(a) * d), y = math.floor(anchor.at.y + math.sin(a) * d)}
        if not overlaps(members, cand, r) then at = cand break end
      end
      if at then
        local bopts = ships.faction_opts(def) or {}  -- Fraktion: Qualität und ERM-Stufe wie Einzelschiffe
        bopts.force = platform.force
        -- Verbindung ZUERST: Fundament ohne Verbindung zum Hub verwirft die Plattform sofort (Schiffe ohne Boden)
        link(surface, anchor.at, at)
        ships.build(surface, def, at, bopts)
        local hub = surface.create_entity{name = "nh-fleet-hub", position = at, force = platform.force}
        members[#members + 1] = {kind = kind, at = at, r = r, hub = hub}
      end
    end
  end
  if #members > 1 then entry.fleet = {members = members} end
  for _, f in pairs(game.forces) do
    if #f.players > 0 then f.chart_all(surface) end
  end
  return #members
end

-- Raumstation (User 2026-12-06: „eigenes Ding, nicht zusammengesteckte Schiffe“): eigene Entwürfe aus
-- tools/shipgen/stationgen.py (Ring, Stern, Spindel, Gitter; class "station", station = small|medium|large). Jede
-- Kapsel (def.pods: u, v, r, role) bekommt einen Ersatz-Hub; im Kampf fällt jede Kapsel einzeln (Gebäude im Umkreis r
-- gehen hoch), die Station ist besiegt, wenn Kern und alle Kapseln gefallen sind (combat fleet_tick, wie ein Verband).
local CORE_R = 12
function fleet.station_pods(platform)
  local entry = ships.get(platform)
  local def = entry and config.SHIPS[entry.kind]
  if not (def and def.pods and #def.pods > 0) then return 0 end
  local surface = platform.surface
  local members = {{kind = entry.kind, at = {x = 0, y = 0}, r = CORE_R, hub = platform.hub, real = true}}
  for _, p in pairs(def.pods) do
    local at = {x = p.u, y = p.v}
    local hub = surface.create_entity{name = "nh-fleet-hub", position = at, force = platform.force}
    if hub then
      members[#members + 1] = {kind = entry.kind, at = at, r = p.r, hub = hub, pod = true, role = p.role}
    end
  end
  if #members > 1 then entry.fleet = {members = members, station = true} end
  return #members - 1
end

-- Stations-Entwurf: Größe small|medium|large, `race` = ERM-Rasse (Festung, factiongen-Stil) oder nil (Hive)
function fleet.station_kind(size, race)
  local list = {}
  for name, def in pairs(config.SHIPS) do
    if def.class == "station" and def.pods and def.station == size and def.faction == race then list[#list + 1] = name end
  end
  table.sort(list)
  return #list > 0 and list[math.random(#list)] or nil
end

-- Raumstation erzeugen: Größe small|medium|large (Entwurf zufällig), wie ships.spawn; opts.race = ERM-Festung
function fleet.spawn_station(size, location, target_force, opts)
  local kind = fleet.station_kind(size, opts and opts.race)
  if not kind then return nil end
  local platform = ships.spawn(kind, location, target_force, opts)
  if platform then fleet.station_pods(platform) end
  return platform
end

-- Wie ships.spawn, aber als Verband. fopts: heavy, boss, mission (Größe), size (fest).
function fleet.spawn(kind, location, target_force, opts, fopts)
  local platform = ships.spawn(kind, location, target_force, opts)
  if platform then
    local n = (fopts and fopts.size) or fleet.size(kind, fopts or {})
    if n > 1 then fleet.extend(platform, n) end
  end
  return platform
end

-- Noch kämpfende Schiffe / alle (Gefechtsleiste)
function fleet.count(entry)
  if not (entry and entry.fleet) then return nil end
  local alive = 0
  for _, m in pairs(entry.fleet.members) do if not m.down then alive = alive + 1 end end
  return alive, #entry.fleet.members
end

return fleet
