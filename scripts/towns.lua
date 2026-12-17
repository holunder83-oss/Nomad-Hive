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
local troops = require("scripts.hive-troops")
local terran = require("scripts.terran-base")

local towns = {}

-- Hive-Mission „Besetzte Stadt“: Platzhalter-Entwurf, den hive-sites.generated wie jede Missions-Basis wählt
-- (Missions-Art "stadt"); den Grundriss sucht towns.build nach Missions-Stufe aus.
config.SHIPS["mission-stadt"] = {class = "base", role = "mission", mission = "stadt", town = "hive"}
-- Stufe 3: zivile Stadt unter Belagerung („Stadt verteidigen“, Missions-Art "schutz")
config.SHIPS["mission-schutz"] = {class = "base", role = "mission", mission = "schutz", town = "civil"}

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
-- Großstädte (User 2026-12-07: „große Städte mehr bewaffnen“): mehr Plätze im Generator, schwerere Geschütze.
local function defenders(owner, tier, lvl, size)
  local big = size == "grossstadt"
  if owner == "hive" or owner == "civil" then
    local list = {"gun-turret", "gun-turret", "rocket-turret"}
    if owner == "hive" then
      list[#list + 1] = "nh-barracks"
      if tier >= 4 and prototypes.entity["nh-hive-gatling"] then list[#list + 1] = "nh-hive-gatling" end
      if big then
        for _, n in pairs{"nh-hive-gatling", "nh-hive-rocket", "nh-barracks"} do
          if prototypes.entity[n] then list[#list + 1] = n end
        end
      end
    elseif big then
      list[#list + 1] = "rocket-turret"
    end
    return list
  end
  if big then lvl = lvl + 1 end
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
  local list = defenders(owner, tier, lvl or 1, src.settlement)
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
  -- Zivile Verteidiger bekommen Munition (keine Versorgung im Kampf: was drin ist, zählt)
  if owner == "civil" then
    local D = config.TOWN.defend
    local ammo = tier >= 4 and D.ammo[2] or D.ammo[1]
    for _, t in pairs(surface.find_entities_filtered{force = force, type = "ammo-turret", position = at,
      radius = ships.extent(def) + 2}) do
      pcall(t.insert, {name = t.name == "rocket-turret" and D.rockets or ammo, count = D.ammo_count})
    end
  end
  -- Markt der Bewohner: unzerstörbar, solange besetzt (öffnet beim Befreien, towns.liberate)
  for _, m in pairs(surface.find_entities_filtered{name = "market", position = at, radius = 4}) do
    m.destructible = owner == "civil"
    m.minable_flag = false
  end
  local R = ships.extent(def)
  site.town_r = R
  site.town_size = src.settlement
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
  towns.populate(site)
  return true, guns
end

-- Leben in den Gassen (User 2026-12-07: „Sind die Städte belebt?“): Zivil = Stadtbewohner, besetzt = Streifen der
-- Besatzer (Hive-Truppen bzw. Einheiten der Rasse). Alle laufen per wander-Befehl um den Marktplatz.
local SIZE_F = {dorf = 1, stadt = 2, grossstadt = 3.5}
function towns.populate(site)
  local s, at, owner = site.surface, site.base_at, site.town_owner
  if not (s and s.valid and at and owner) then return 0 end
  local R = site.town_r or site.no_land or 40
  local f = SIZE_F[site.town_size or "stadt"] or 2
  local force, names, count = force_of(owner), nil, 0
  if not force then return 0 end
  local tier = site.tier or 0
  local lvl = owner ~= "hive" and owner ~= "civil" and erm.level(site) or nil
  if owner == "civil" then
    count = math.floor(10 * f)
  elseif owner == "hive" then
    count = math.floor((4 + tier) * f)
  else
    count = math.floor((6 + 3 * (lvl or 1)) * f)
  end
  local made = 0
  for i = 1, count do
    local name
    if owner == "civil" then name = "nh-town-citizen-" .. math.random(6)
    elseif owner == "hive" then name = troops.pick(tier, (i % 3 == 0) and "drone" or "soldier")
    else name = factions.brood_unit(owner, math.min(5, lvl or 1)) end
    local a, d = math.random() * 2 * math.pi, math.random() * (R - 8)
    local pos = name and prototypes.entity[name] and s.find_non_colliding_position(name,
      {at.x + math.cos(a) * d, at.y + math.sin(a) * d}, 8, 0.5)
    local ok, u = pcall(s.create_entity, {name = name or "", position = pos or at, force = force})
    if ok and u and u.valid then
      made = made + 1
      pcall(u.commandable.set_command, {type = defines.command.wander, radius = R * 0.7,
        distraction = owner == "civil" and defines.distraction.none or defines.distraction.by_enemy})
    end
  end
  return made
end

-- Häuser einer Siedlung zählen (Rathaus zählt fünffach, Wachtürme nicht).
function towns.count_houses(site)
  local s = site.surface
  if not (s and s.valid and site.base_at and site.town_owner) then return 0 end
  if site.town_owner == "terran" then return terran.count(site) end
  local r = site.no_land or 80
  local n = 0
  for _, e in pairs(s.find_entities_filtered{position = site.base_at, radius = r, type = "simple-entity-with-force"}) do
    local kind = e.name:match("^nh%-town%-(%a+)%-" .. site.town_owner .. "$")
    if kind and kind ~= "tower" then n = n + (kind == "hall" and 5 or 1) end
  end
  return n
end

-- Ziel „defend“ (Missions-Art "schutz"): solange eigene Leute am Ort sind, läuft die Uhr und die Hive schickt
-- alle TOWN.defend.every Sekunden eine Welle aus 1–dirs Richtungen (aus den Belagerungslagern, sonst vom Rand).
-- Fällt der Anteil stehender Häuser unter fail_share, ist die Stadt gefallen. Aufruf alle 5 s; true = vorbei.
function towns.defend_step(site, o, obj, here)
  local D = config.TOWN.defend
  o.houses0 = o.houses0 or math.max(1, towns.count_houses(site))
  o.houses = towns.count_houses(site)
  o.need = o.need or config.ticks(obj.minutes * 3600)
  if o.houses / o.houses0 < D.fail_share then
    o.failed = true
    terran.unmark(o)
    return true
  end
  if site.town_owner == "terran" then terran.leash(site) end  -- auch ohne Spieler am Ort
  o.idle = not here
  if not here then return false end
  local ally = site.town_owner == "terran"
  if ally and not o.gates then terran.announce(site, o, math.random(1, D.dirs)) end
  if ally and terran.supported(site, o.waves or 0) then terran.repair(site) end
  o.have = (o.have or 0) + 300
  if not o.over then o.wave_in = (o.wave_in or 10) - 5 end
  if o.have % 600 == 0 then
    towns.push(site)
  end
  if not o.over and o.wave_in <= 0 then
    o.wave_in = D.every
    o.waves = (o.waves or 0) + 1
    -- Terraner-Basis: Nachschub vor jeder Welle, die letzte (keine weitere passt mehr in die Zeit) ist eine große
    if ally then
      terran.resupply(site, o.waves)
      if not o.warned and not terran.supported(site, o.waves) then
        o.warned = true
        for _, f in pairs(game.forces) do
          if terran.is_player(f) and #f.connected_players > 0 then
            config.tell(f, {"nomad-hive.terran-needs-help", config.loc_name(site.surface.name)})
          end
        end
      end
    end
    towns.wave(site, o.waves, ally and o.gates, o.final)
    local step = D.every * 60
    if ally and o.final then
      o.wave_in = nil  -- das war die letzte
      o.over = true
      terran.unmark(o)
    elseif ally then
      terran.announce(site, o, math.random(1, D.dirs), o.have + 2 * step >= o.need)
    end
  end
  return o.have >= o.need
end

-- Platz für eine Siedlung, die angegriffen wird: rundum Land, sonst kommen die Wellen nicht hin (Insel). Bis zu 4
-- Stellen (je Stelle ~150 ms) in `range` um die Kartenmitte, je 17 Proben bis 130 Felder weit; die trockenste gewinnt.
function towns.dry_spot(surface, at, range)
  local best, share
  for try = 1, 4 do
    local p = at
    if try > 1 then
      local a, d = math.random() * 2 * math.pi, math.random(range[1], range[2])
      p = {x = math.floor(math.cos(a) * d), y = math.floor(math.sin(a) * d)}
    end
    local probes = {p}
    for i = 0, 7 do
      local a = i * math.pi / 4
      for _, d in pairs{60, 130} do probes[#probes + 1] = {x = p.x + math.cos(a) * d, y = p.y + math.sin(a) * d} end
    end
    for _, q in pairs(probes) do surface.request_to_generate_chunks(q, 0) end
    surface.force_generate_chunk_requests()
    local dry = 0
    for _, q in pairs(probes) do
      local t = surface.get_tile(q.x, q.y)
      if t.valid and not t.collides_with("water_tile") then dry = dry + 1 end
    end
    if not share or dry > share then best, share = p, dry end
    if dry >= #probes - 3 then break end
  end
  return best
end

-- Eine Welle auf die Stadt: Hive-Bodentruppen (troops.pick) aus mehreren Richtungen, Ziel der Marktplatz.
-- gates (Terraner-Basis): angekündigte Wege, je Weg ein Trupp
function towns.wave(site, n, gates, final)
  local s, at = site.surface, site.base_at
  if not (s and s.valid and at) then return 0 end
  local D = config.TOWN.defend
  local tier = site.tier or 0
  local count = math.min(D.max, D.base + D.per_tier * tier + math.floor((n or 1) / 2))
  local race = site.town_owner == "terran" and site.foe_race and erm.RACES[site.foe_race] and site.foe_race
  local mine  -- Terraner-Basis: Einheiten der Wellen gemerkt, nur sie greifen an (Wachen der Lager bleiben dort)
  if site.town_owner == "terran" then
    mine = terran.wave_units(site)
    count = terran.wave_size(site, n or 1, #mine, final)
    tier = tier + math.floor(((n or 1) - 1) * terran.by_tier(site, config.TERRAN_DEFENCE.tier_up))
    if not terran.supported(site, n or 1) then tier = tier + n - config.TERRAN_DEFENCE.train_waves end
  end
  local from = {}
  for _, c in pairs(site.mission and site.mission.camps or {}) do from[#from + 1] = {x = c.x, y = c.y} end
  local R = (site.no_land or 60)
  local dirs = gates and #gates or math.random(1, D.dirs)
  local spawned = 0
  for d = 1, dirs do
    local p = from[math.random(math.max(1, #from))]
    if gates then
      p = terran.gate(site, gates[d])
    elseif not p or math.random() < 0.4 then
      local a = math.random() * 2 * math.pi
      for k = 0, 11 do  -- nicht im Wasser sammeln
        local b = a + k * math.pi / 6
        p = {x = at.x + math.cos(b) * (R + 25), y = at.y + math.sin(b) * (R + 25)}
        local t = s.get_tile(p.x, p.y)
        if t.valid and not t.collides_with("water_tile") then break end
      end
    end
    local units = {}
    if race then
      for _, u in pairs(erm.raid_spawn(s, race, tier, p, math.ceil(count / dirs))) do
        spawned = spawned + 1
        if mine then mine[#mine + 1] = u end
        erm.order(u, {position = {x = at.x + math.random(-20, 20), y = at.y + math.random(-20, 20)}})
      end
    end
    for i = 1, race and 0 or math.ceil(count / dirs) do
      local u = troops.spawn(s, p, tier, (i % 3 == 0) and "drone" or "soldier", 16)
      if u then units[#units + 1] = u spawned = spawned + 1 end
    end
    for _, u in pairs(units) do
      if mine then mine[#mine + 1] = u end
      -- einzeln: Gruppen blieben an der Sammelstelle stehen (2026-12-17)
      erm.order(u, {position = {x = at.x + math.random(-20, 20), y = at.y + math.random(-20, 20)}})
    end
  end
  return spawned
end

-- Wer nichts mehr zu tun hat (kein Weg gefunden, Ziel gefallen), greift das nächste stehende Gebäude an.
function towns.push(site)
  local s, at = site.surface, site.base_at
  if not (s and s.valid and at) then return end
  local owner = site.town_owner == "terran" and config.TERRAN_FORCE or config.CIVIL_FORCE
  local targets = {}
  for _, e in pairs(s.find_entities_filtered{force = owner, position = at, radius = site.no_land or 60,
    type = {"simple-entity-with-force", "radar", "assembling-machine", "turret", "ammo-turret"}}) do
    if e.destructible then targets[#targets + 1] = e.position end
  end
  if #targets == 0 then return end
  local busy = {[defines.command.attack] = true, [defines.command.attack_area] = true, [defines.command.go_to_location] = true}
  for _, u in pairs(site.town_owner == "terran" and terran.wave_units(site) or s.find_entities_filtered{type = "unit",
    force = config.FORCE, position = at, radius = (site.no_land or 60) + 250}) do
    local c = u.commandable
    local cmd = c and c.command
    if c and not c.parent_group and not (cmd and busy[cmd.type]) then
      local best, bd
      for _, p in pairs(targets) do
        local d = (p.x - u.position.x) ^ 2 + (p.y - u.position.y) ^ 2
        if not bd or d < bd then best, bd = p, d end
      end
      erm.order(u, {position = best})
    end
  end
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
  -- Übrige Besatzer ziehen ab (Einheiten der alten Force in der Stadt), die Bewohner kehren zurück
  local old = force_of(owner)
  if old then
    for _, u in pairs(s.find_entities_filtered{area = area, type = "unit", force = old}) do u.destroy() end
  end
  site.town_owner = "civil"
  towns.populate(site)
  return n
end

return towns
