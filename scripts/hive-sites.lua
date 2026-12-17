-- Hive-Orte (nh-hive-<planet>): oben eine Wachstation (Hive-Plattform, greift Ankömmlinge an, bleibt bis besiegt),
-- unten die Hive-Basis auf dem Boden (Produktionsort). Aufbau aus config.SITES.
-- Zwei Mütter (config.MOTHERS: Gleba-Hive, Haupt-Hive), aufgedeckt mit der Entdeckung von Gleba bzw. Aquilo;
-- zerstört = für immer. Die Mütter gründen Kolonien auf den übrigen Orten (Kolonieschiff, abfangbar), die klein
-- anfangen, wachsen und versteckt sind (Radar/Satellit finden sie). Zerstörte Kolonie: Beute, Ort weg, nach
-- einer Sperrzeit kann dort wieder eine entstehen. Beide Mütter zerstört = Sieg.

local prof = require("scripts.prof")
local config = require("scripts.config")
local troops = require("scripts.hive-troops")
local ships = require("scripts.hive-ships")
local veh = require("scripts.hive-vehicles")
local growth = require("scripts.hive-growth")
local travel = require("scripts.hive-travel")
local missions = require("scripts.missions")
local mevents = require("scripts.mission-events")
local towns = require("scripts.towns")
local terran = require("scripts.terran-base")
local lootfly = require("scripts.loot-fly")
local progress = require("scripts.progress")
local allies = require("scripts.allies")
terran.join_troops = allies.join
local skills = require("scripts.hive-skills")
local labs = require("scripts.hive-labs")
local erm = require("scripts.erm-missions")
local factions = require("scripts.faction-ships")
local fleet = require("scripts.fleet")
local menace = require("scripts.menace")
local shields = require("scripts.shields")
skills.ships = ships

local sites = {}

-- Oberfläche eines Hive-Orts löschen: Bodenbeute in den Hub (lootfly.salvage), Truppen evakuieren, dann weg.
local function delete_site_surface(parent, surface)
  if not (surface and surface.valid) then return true end
  -- Hive-Schwarm (scripts/swarm.lua): Bodenbeute bleibt liegen, außer Einstellung nh-swarm-salvage
  local st = storage.nh_sites and storage.nh_sites[parent]
  if st and st.ground_op and sites.ground then
    sites.ground.salvage(st, surface)  -- Bodeneinsatz: direkt ins Beute-Lager (es gibt vielleicht noch kein Schiff)
  elseif not (st and st.swarm_no_salvage) then lootfly.salvage(surface, "nh-hive-" .. parent, config.HOME[parent] or parent:match("^(.+)%-%d+$") or parent, ships.is_target_force) end
  allies.evacuate(surface)
  return pcall(game.delete_surface, surface)
end

local function data()
  storage.nh_sites = storage.nh_sites or {}
  return storage.nh_sites
end

function sites.get(parent) return data()[parent] end
function sites.location(parent) return "nh-hive-" .. parent end
function sites.parent_of(location) return location and location:match("^nh%-hive%-(.+)$") end

-- Erste vorhandene Schiffsart aus einer Liste (oder ein einzelner Name).
local function pick(list) return config.resolve(list) end

local function def_of(parent)
  return config.SITES[parent] or config.SITES[sites.planet_of(parent)] or config.SITES.default
end

-- Stärke-Stufe eines Hive-Orts (tier_bonus der Basis)
function sites.bonus(parent)
  return (def_of(parent).tier_bonus or 0) + config.colony_age_bonus(parent) + menace.site_bonus()
end

function sites.is_mother(parent)
  for _, m in pairs(config.MOTHERS) do if m == parent then return true end end
  return false
end

-- Planet eines Platzes („nauvis-2“ → „nauvis“), sonst der Ort selbst (Mütter: „gleba“, „prime“).
function sites.planet_of(parent) return parent and (parent:match("^(.+)%-%d+$") or parent) end
-- Plätze an ERM-Heimatwelten (config.HOME_RACE): Missions-Art der Rasse ("erm-zerg" …), sonst nil.
function sites.home_race(parent)
  local race = config.HOME_RACE[sites.planet_of(parent) or ""]
  local kind = race and "erm-" .. race
  return kind and erm.is_kind(kind) and kind or nil
end

-- Rolle eines Platzes steht im Eintrag (Kolonie oder Mission); Mütter sind fest.
function sites.is_mission(parent)
  local s = storage.nh_sites and storage.nh_sites[parent]
  return s ~= nil and s.role == "mission"
end

-- Generierte Basis passend zu Rolle und Gelände (class = "base"), zufällig; nil, wenn es keine gibt.
local function generated(parent)
  local role = storage.nh_base_role  -- Außenposten: Basis-Sorte nach Schwierigkeit
    or (sites.is_mother(parent) and "mother" or (sites.is_mission(parent) and "mission" or "colony"))
  local look = config.LOOK[parent] or config.LOOK[sites.planet_of(parent)] or sites.planet_of(parent)
  local hits = {}
  local want = role == "mission" and storage.nh_mission_want or nil  -- Befehl/Test: bestimmte Missions-Art
  local diff = role == "outpost" and storage.nh_outpost_diff or nil  -- Außenposten: Basis der Schwierigkeit
  for name, def in pairs(config.SHIPS) do
    if def.class == "base" and (def.role or "colony") == role and (not def.planet or def.planet == look)
      and (not want or def.mission == want) and (not diff or def.outpost == diff)
      and (not def.town or def.mission == want) then  -- Siedlungen nur gewollt (config.TOWN.chance)
      hits[#hits + 1] = name
    end
  end
  table.sort(hits)
  -- Ohne eigene Außenposten-Basen (älterer Generator-Stand): wie früher Kolonie- bzw. Missions-Basen
  if #hits == 0 and role == "outpost" then
    storage.nh_base_role = config.OUTPOST.base_role[diff or "mittel"]
    local r = generated(parent)
    storage.nh_base_role = "outpost"
    return r
  end
  if #hits > 0 then return hits[math.random(#hits)] end
end

-- Start-Aufbau: Mütter groß (SITES), Missionen und Kolonien klein (wachsen mit den Drohnen).
local function seed_of(parent, what)
  if what == "base" then
    local g = generated(parent)
    if g then return {g} end
  end
  if sites.is_mother(parent) then return def_of(parent)[what] end
  if sites.is_mission(parent) then return config.MISSION[what == "base" and "seed" or "station"] end
  return config.COLONY[what == "base" and "seed" or "station"]
end

-- Basis-Art eines Orts: einmal gewählt, dann fest (Missionen brauchen sie schon für ihre eigene Wachstation).
local function base_kind_of(parent, site)
  site.base_pick = site.base_pick or pick(seed_of(parent, "base"))
  return site.base_pick
end

local function build_station(parent, site)
  if storage.nh_no_ships then site.no_ships = true end  -- open_outpost beim Vanilla-Start
  if site.no_ships then return end
  if site.station_spawned then return end  -- besiegt ist besiegt, nicht neu bauen
  if site.foe_race then return end  -- Fraktions-Mission (ERM): keine Hive-Wachstation
  local kind
  local bdef = sites.is_mission(parent) and config.SHIPS[base_kind_of(parent, site) or ""]
  if bdef and bdef.station and config.SHIPS[bdef.station] then kind = bdef.station end  -- eigene Wachstation
  -- Früh (Missions-Stufe) statt der starken eigenen Wachstation ein Schiff der erlaubten Klasse.
  local sc = sites.is_mission(parent) and missions.scale(site)
  if sc and ({scout = 1, corvette = 2, frigate = 3})[sc.cap] then kind = pick("class:" .. sc.cap) or kind end
  kind = kind or pick(seed_of(parent, "station"))
  if not kind then log("[nomad-hive] Hive-Station: keine Art für " .. parent) return end
  local loot = sc and missions.scaled_loot(site, config.STATION_LOOT) or config.STATION_LOOT
  -- Raumstation (eigene Bauform, scripts/fleet.lua) statt der Wachstation: Mütter groß, Kolonien klein/mittel,
  -- Missionen erst ab höherer Stufe
  local size
  if config.opt("stations") then
    local c = config.STATION
    local list
    if sites.is_mother(parent) then list = c.mother
    elseif sites.is_mission(parent) then
      local tier = site.tier or 0
      if tier >= c.mission_medium then list = {"small", "medium"} elseif tier >= c.mission_from then list = c.mission end
    else list = c.colony end
    size = list and list[math.random(#list)]
  end
  local opts = {station = true, title = "Wachstation", loot = loot}
  site.station = size and fleet.spawn_station(size, sites.location(parent), nil, opts)
    or ships.spawn(kind, sites.location(parent), nil, opts)
  site.station_spawned = site.station ~= nil
end

-- Basis-Entwurf `def` bei `at` auf den Boden setzen: Chunks erzeugen, Bäume/Felsen/Klippen räumen, Fundament nur
-- dort, wo der Boden nicht trägt (Wasser, Lava, Ozean), dann bauen. Auch für Außenposten der Missionen.
-- `opts` wie bei ships.build (force, level, tier: Fraktions-Basen).
function sites.lay_base(surface, def, at, opts)
  local clear = ships.extent(def) + 10
  surface.request_to_generate_chunks(at, math.ceil(clear / 32) + 1)
  surface.force_generate_chunk_requests()
  local area = {{at.x - clear, at.y - clear}, {at.x + clear, at.y + clear}}
  for _, e in pairs(surface.find_entities_filtered{area = area, force = "neutral"}) do
    if e.valid and e.type ~= "resource" then e.destroy() end
  end
  for _, e in pairs(surface.find_entities_filtered{area = area, type = "cliff"}) do
    if e.valid then e.destroy() end
  end
  if def.class == "base" then
    local tiles = {}
    local rows = def.tile_rows
    if rows and prototypes.tile["foundation"] then
      for r, text in ipairs(rows.rows or {}) do
        for col = 1, #text do
          if text:sub(col, col) == "#" then
            local x, y = at.x + (rows.u0 or 0) + col - 1, at.y + (rows.v0 or 0) + r - 1
            local t = surface.get_tile(x, y)
            if t.valid and t.collides_with("water_tile") then tiles[#tiles + 1] = {name = "foundation", position = {x, y}} end
          end
        end
      end
    end
    if #tiles > 0 then surface.set_tiles(tiles, true, false, true, false) end
    local copy = {}
    for k, v in pairs(def) do copy[k] = v end
    copy.tile_rows, copy.tiles, copy.tile_list = nil, nil, nil
    ships.build(surface, copy, at, opts)
  else
    ships.build(surface, def, at, opts)
  end
  shields.watch_area(surface, area)  -- Schildgeneratoren der Basis wirken am Boden
end

local function target_forces_now()
  local out = {}
  for _, f in pairs(game.forces) do if ships.is_target_force(f) then out[#out + 1] = f end end
  return out
end

local function build_base(parent, site)
  if site.base_built then return end
  local planet = game.planets[sites.location(parent)]
  if not planet then return end
  local kind = base_kind_of(parent, site)
  local def = kind and config.SHIPS[kind]
  if not def then log("[nomad-hive] Hive-Basis: keine Art für " .. parent) return end
  local surface = planet.surface or planet.create_surface()
  sites.maybe_worms(parent, surface)
  local at = def_of(parent).base_position
  if not at then
    -- Irgendwo im Gelände, nicht am Startpunkt: erst suchen (Erkundung, Radar, Satellit).
    local role = storage.nh_base_role or (sites.is_mother(parent) and "mother" or (sites.is_mission(parent) and "mission" or "colony"))
    local range = config.BASE_DISTANCE[role]
    local a, d = math.random() * 2 * math.pi, math.random(range[1], range[2])
    at = {x = math.floor(math.cos(a) * d), y = math.floor(math.sin(a) * d)}
    if def.town == "civil" then at = towns.dry_spot(surface, at, range) end
  end
  if def.town == "terran" and terran.build(surface, site, at, sites.lay_base) then  -- Terraner-Basis verteidigen
    site.base_kind = kind
    return
  end
  if def.town and def.town ~= "terran" then
    -- Siedlung (scripts/towns.lua): Hive-besetzt ("hive") oder von einer Rasse ("race")
    local owner = def.town == "race" and site.foe_race or def.town
    if towns.build(surface, site, at, sites.lay_base, owner) then
      site.base_kind = kind
      return
    end
  end
  if site.foe_race then
    -- Fraktions-Mission (ERM): Lager der Rasse statt Hive-Basis (keine Kasernen, Labore, Fahrzeuge, Wachstum).
    -- Generator-Basis (scripts/faction-ships.lua), sonst der Ring zur Laufzeit.
    if not factions.build_base(surface, site, at, sites.lay_base) then erm.build(surface, site, at) end
    site.base_kind = kind
    return
  end
  local clear = ships.extent(def) + 10
  -- Mütter: alle Gebäude in hoher Qualität (User 2026-12-11), config.MOTHER_DEFENCE.quality
  local mq = sites.is_mother(parent) and config.MOTHER_DEFENCE.quality[parent]
  sites.lay_base(surface, def, at, mq and {quality = mq} or nil)
  -- Kasernen im Ring um die Basis (Soldaten und Drohnen gegen Landungen): 2 + tier_bonus.
  local bonus = def_of(parent).tier_bonus or 0
  local md = sites.is_mother(parent) and config.MOTHER_DEFENCE
  local count = md and md.barracks[parent] or (2 + bonus)
  local ring = clear - 6
  for i = 1, count do
    local a = (i - 0.5) / count * 2 * math.pi
    -- Im Wasser (Gleba-Sumpf, Basis auf Fundament) fand sich kein Platz → keine Kasernen, keine Wellen: weiter
    -- außen nach Land suchen, sonst Fundament unter die Kaserne legen.
    local pos
    for out = 0, 40, 8 do
      pos = surface.find_non_colliding_position("nh-barracks",
        {at.x + math.cos(a) * (ring + out), at.y + math.sin(a) * (ring + out)}, 6, 1)
      if pos then break end
    end
    if not pos and prototypes.tile["foundation"] then
      pos = {x = math.floor(at.x + math.cos(a) * ring) + 0.5, y = math.floor(at.y + math.sin(a) * ring) + 0.5}
      local pad = {}
      for dx = -5, 5 do
        for dy = -5, 5 do pad[#pad + 1] = {name = "foundation", position = {pos.x + dx, pos.y + dy}} end
      end
      surface.set_tiles(pad, true, false, true, false)
      pos = surface.find_non_colliding_position("nh-barracks", pos, 6, 1)
    end
    if pos then surface.create_entity{name = "nh-barracks", position = pos, force = config.FORCE} end
  end
  -- Hive-Labore mit Wissenschaftspaketen (Außenposten: Schwierigkeit aus open_outpost)
  local lab_kind = storage.nh_lab_kind or (sites.is_mother(parent) and "mother")
    or (site.role == "mission" and "mission") or "colony"
  labs.place(surface, at, clear, lab_kind, site.tier or progress.max(target_forces_now()))
  site.surface = surface
  site.base_built = true
  site.base_at = at
  site.base_kind = kind
  -- Landesperrzone nach Größe der Basis: weitestes Hive-Gebäude + Abstand.
  local reach = 0
  for _, e in pairs(surface.find_entities_filtered{force = config.FORCE}) do
    local dx, dy = e.position.x - at.x, e.position.y - at.y
    reach = math.max(reach, math.sqrt(dx * dx + dy * dy))
  end
  site.no_land = math.ceil(reach + config.NO_LAND_MARGIN)
  -- Fahrzeug-Wachen: Einheiten stehen um die Basis (gehen mit den Wellen mit), Spinnen an der Leine.
  local vcfg = config.VEHICLES
  site.vehicles = def.vehicles  -- Fahrzeug-Stil der Basis (Generator: leicht, panzer, flammen, droiden, spinnen)
  local guards = md and md.garrison[parent] or (vcfg.garrison + bonus)
  for k = 1, guards do
    local a = (k + 0.25) / guards * 2 * math.pi
    veh.spawn(surface, {x = at.x + math.cos(a) * (ring + 8), y = at.y + math.sin(a) * (ring + 8)},
      veh.pick(bonus, site.vehicles),
      at, site.no_land + config.DEFENCE.watch)
  end
  -- Erst unsichtbar: sichtbar nur für Forces, die die Mitte der Basis kartiert haben (zone_tick). Vorher verriet der
  -- Kreis in der Fernansicht die Lage der Basis (User, 2026-12-03: „sah die Basis manchmal auch ohne Satellit“).
  site.zone = rendering.draw_circle{surface = surface, target = at, radius = site.no_land,
    color = {r = 0.8, g = 0.1, b = 0.1, a = 0.6}, width = 6, filled = false, draw_on_ground = true, visible = false}
  site.zone_seen = nil
  growth.init(surface, site, bonus)
end

-- Hive-Ort aufbauen. Mehrfach aufrufbar, baut nur, was fehlt.
function sites.ensure(parent)
  if not game.planets[sites.location(parent)] then return end
  local site = data()[parent] or {}
  data()[parent] = site
  if site.destroyed then return end
  site.founded = true
  site.founded_at = site.founded_at or game.tick
  build_station(parent, site)
  build_base(parent, site)
  return site
end

-- Hive-Ort für `force` aufdecken (Sternenkarte) und aufbauen. Gibt true zurück, wenn er neu aufgedeckt wurde.
function sites.reveal(force, parent)
  local location = sites.location(parent)
  if not prototypes.space_location[location] then return false end
  local site = data()[parent]
  if site and site.destroyed then return false end
  -- Kolonien gibt es nur, wo eine gegründet wurde.
  if not sites.is_mother(parent) and not (site and site.founded) then return false end
  if force.is_space_location_unlocked(location) then return false end
  force.unlock_space_location(location)
  sites.ensure(parent)
  config.tell(force, {"nomad-hive.hive-revealed", config.loc_name(location)})
  force.play_sound{path = "utility/new_objective"}
  return true
end

-- Früher: erster Sieg deckt den Nauvis-Hive auf. Jetzt gibt es dort nur noch Kolonien (Radar/Satellit).
function sites.on_won(force) end

-- Halbe Größe eines Schiffs (weiteste Platte vom Hub), je Ort eine Minute gemerkt
local function ship_reach(site, p)
  site.reach = site.reach or {}
  local c = site.reach[p.index]
  if c and c.at > game.tick - 3600 then return c.r end
  local h, r = p.hub and p.hub.valid and p.hub.position or {x = 0, y = 0}, 10
  for _, t in pairs(p.surface.find_tiles_filtered{name = "space-platform-foundation"}) do
    r = math.max(r, math.abs(t.position.x - h.x), math.abs(t.position.y - h.y))
  end
  site.reach[p.index] = {r = r, at = game.tick}
  return r
end

-- Weiche Landungen: Landeplatz in der Sperrzone auf ihren Rand schieben (Notlandungen dürfen überall hin,
-- sie kosten ja die Triebwerke).
local function guard_landing(parent, site)
  if not (site.no_land and not site.destroyed and remote.interfaces["thud"]
    and remote.interfaces["thud"].get_landing_site) then return end
  local location = sites.location(parent)
  local at, radius = site.base_at, site.no_land
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) then
      for _, p in pairs(force.get_space_platforms(location)) do
        local ok, pos = pcall(remote.call, "thud", "get_landing_site", p, location)
        if ok and pos then
          local dx, dy = pos.x - at.x, pos.y - at.y
          local d = math.sqrt(dx * dx + dy * dy)
          local limit = radius
          if site.land_near and d < radius then limit = math.min(radius, site.land_near + ship_reach(site, p)) end
          if d < limit then
            if d < 1 then dx, dy, d = 1, 0, 1 end
            local scale = (limit + 4) / d
            local new = {x = at.x + dx * scale, y = at.y + dy * scale}
            local set_ok = pcall(remote.call, "thud", "set_landing_site", p, new)
            if set_ok then config.tell(force, {site.land_near and "nomad-hive.terran-no-land" or "nomad-hive.hive-no-land", p.name, config.loc_name(location)}) end
          end
        end
      end
    end
  end
end

local DEFENDER_TYPES = {"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret"}

-- Basis zerstört? (keine Hive-Geschütze und keine Kaserne/Hangar mehr am Boden)
local function check_destroyed(parent, site)
  if site.destroyed or not site.base_built then return end
  if site.ground_op then return end  -- Bodeneinsatz: endet mit seinen Phasen (scripts/ground-ops.lua)
  -- Verteidigung (Stadt, Terraner-Basis): gefallene Belagerungslager sind nicht die Basis, erst die Mission beenden
  if (site.town_owner == "civil" or site.town_owner == "terran") and site.mission and not site.mission.done then return end
  local surface = site.surface
  if not (surface and surface.valid) then return end
  local left
  if site.foe then
    left = erm.left(site)  -- Fraktions-Mission: Gebäude der Rasse
  else
    left = surface.count_entities_filtered{type = DEFENDER_TYPES, force = config.FORCE}
      + surface.count_entities_filtered{name = {"nh-barracks", "nh-hangar", "nh-vehicle-depot"}, force = config.FORCE}
  end
  if left > 0 then return end
  site.destroyed = true
  site.lock_pending = true
  growth.shutdown(surface)
  -- übrige Hive-Labore schütten ihre Pakete aus – ins Beute-Lager der Force, die am Boden ist
  local winner
  for _, ch in pairs(surface.find_entities_filtered{type = {"character", "cargo-landing-pad"}}) do
    if not config.is_ai(ch.force) and ch.force.name ~= "enemy" and ch.force.name ~= "neutral" then winner = ch.force break end
  end
  labs.release(surface, winner)
  if site.zone and site.zone.valid then site.zone.destroy() end
  local location = sites.location(parent)
  -- Beute fliegt aus der Basis in den gelandeten Hub (sonst Schiff im Orbit, Figur, wartet im Orbit).
  local loot = {}
  for _, item in pairs(site.foe and erm.base_loot(site) or config.BASE_LOOT) do loot[#loot + 1] = item end
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) then
      config.tell(force, site.foe and {"nomad-hive.erm-destroyed", {"nomad-hive.erm-race-" .. site.foe_race},
        config.loc_name(location)} or {"nomad-hive.hive-destroyed", config.loc_name(location)})
      force.play_sound{path = "utility/game_won"}
    end
  end
  if sites.is_mother(parent) then
    local left
    for _, m in pairs(config.MOTHERS) do
      local s = data()[m]
      if not (s and s.destroyed) then left = m end
    end
    if not left then sites.victory()
    else
      -- Sieg-Text sagte früher immer „Haupt-Hive zerstört“, auch wenn Gleba zuletzt fiel: jetzt nennt die erste
      -- gefallene Mutter die zweite, der Sieg beide.
      for _, force in pairs(game.forces) do
        if ships.is_target_force(force) then
          config.tell(force, {"nomad-hive.mother-one-left", config.loc_name(sites.location(left))})
        end
      end
    end
  elseif site.mission then
    -- Mehrstufige Mission (scripts/missions.lua): Beute und Sperre erst, wenn alle Phasen erledigt sind.
    site.lock_pending = nil
  elseif sites.is_mission(parent) then
    -- Grundbeute jeder Mission + die eigene der Missions-Art (config.MISSION_TYPE_LOOT)
    local def = site.base_kind and config.SHIPS[site.base_kind]
    for _, list in pairs{config.MISSION.loot, config.mission_loot(def)} do
      for _, item in pairs(list) do loot[#loot + 1] = item end
    end
    site.free_at = game.tick + config.ticks(config.MISSION.cooldown)
  else
    site.free_at = game.tick + config.ticks(config.COLONY.cooldown)
  end
  if sites.is_mission(parent) then loot = missions.scaled_loot(site, loot) end
  lootfly.deliver(surface, site.base_at, location, config.HOME[parent] or sites.planet_of(parent), loot, ships.is_target_force)
end

-- Beide Mütter zerstört: Sieg (weiterspielen geht).
function sites.victory()
  if storage.nh_victory then return end
  storage.nh_victory = true
  config.tell(game, {"nomad-hive.hive-victory"})
  if not config.opt("victory") then return end
  game.set_win_ending_info{title = {"nomad-hive.victory-title"}, message = {"nomad-hive.victory-message"}}
  game.set_game_state{game_finished = true, player_won = true, can_continue = true}
end

-- Planeten, an denen eine Force schon war (je Force-Index), dazu selbst erforschte (nicht per Skript).
local function visited_of(force)
  storage.nh_visited = storage.nh_visited or {}
  local v = storage.nh_visited[force.index]
  if not v then
    v = {}
    storage.nh_visited[force.index] = v
  end
  return v
end

local function note_visits(force)
  local v = visited_of(force)
  storage.nh_visit_scan = storage.nh_visit_scan or {}
  local scan = not storage.nh_visit_scan[force.index]  -- einmal je Force: alte Spielstände mit Basis, aber ohne Schiff dort
  storage.nh_visit_scan[force.index] = true
  for _, parent in ipairs(config.SLOTS) do
    local planet = sites.planet_of(parent)
    if not v[planet] then
      local s = game.surfaces[planet]
      if #force.get_space_platforms(planet) > 0
        or (scan and s and s.count_entities_filtered{force = force, limit = 1} > 0) then v[planet] = true end
    end
  end
end

-- Vanilla-Start und noch nie ein eigenes Schiff: Außenposten ohne Schiffe (User 2026-12-17: „sobald man ein Schiff hat,
-- kommen auch Schiffe“). Einmal gehabt bleibt gemerkt (ein mit T.H.U.D gelandetes Schiff hat keine Plattform mehr).
function sites.ground_only(force)
  if not config.vanilla_start() then return false end
  storage.nh_had_ship = storage.nh_had_ship or {}
  if storage.nh_had_ship[force.index] then return false end
  for _, p in pairs(force.platforms) do
    if p.valid and p.hub and p.hub.valid then
      storage.nh_had_ship[force.index] = true
      return false
    end
  end
  return true
end

-- Außenposten erst nur an Nauvis, dann auch an selbst erforschten Planeten (User 2026-12-17). Nomad erforscht Vulkanus,
-- Fulgora und Gleba schon beim Start per Skript: Dort zählt der Planet ab dem ersten Besuch mit einem Schiff.
function sites.explored(force, planet)
  if not force.is_space_location_unlocked(planet) then return false end
  if planet == "nauvis" or not script.active_mods["nomad"] then return true end
  local own = storage.nh_explored and storage.nh_explored[force.index]
  return (own and own[planet]) or visited_of(force)[planet] or false
end

-- Entdeckung von Aquilo deckt den Haupt-Hive auf.
function sites.on_research_finished(event)
  local tech = event.research
  if tech and not event.by_script and ships.is_target_force(tech.force) then
    for _, ef in pairs(tech.prototype.effects or {}) do
      if ef.type == "unlock-space-location" then
        storage.nh_explored = storage.nh_explored or {}
        local own = storage.nh_explored[tech.force.index] or {}
        storage.nh_explored[tech.force.index] = own
        own[ef.space_location] = true
      end
    end
  end
  if tech and tech.name == "planet-discovery-gleba" and ships.is_target_force(tech.force) then
    sites.reveal(tech.force, "gleba")
  end
  if tech and tech.name == "planet-discovery-aquilo" and ships.is_target_force(tech.force) then
    sites.reveal(tech.force, "prime")
  end
end

-- Ort sperren, sobald niemand einer Force mehr dort ist (kein Schiff im Orbit, keine Figur, kein gelandeter Hub).
local function try_lock(parent, site)
  if not site.lock_pending then return end
  local location = sites.location(parent)
  local surface = site.surface
  local open = false
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) and force.is_space_location_unlocked(location) then
      local busy = #force.get_space_platforms(location) > 0
      if not busy and surface and surface.valid then
        busy = surface.count_entities_filtered{force = force, type = "character"} > 0
          or surface.count_entities_filtered{force = force, name = "thud-landed-hub"} > 0
      end
      -- Bodeneinsatz: auch eigene Truppen und besetzte Kapseln halten den Ort offen
      if not busy and site.ground_op and sites.ground then busy = sites.ground.busy(site) end
      if busy then
        open = true
      else
        force.lock_space_location(location)
        config.tell(force, {"nomad-hive.hive-gone", config.loc_name(location)})
      end
    end
  end
  if not open then site.lock_pending = nil end
end

-- Abwehr am Boden (Wunsch des Users: „wehrt sich mit allen Mitteln“): Steht etwas einer Gegner-Force im
-- Umkreis der Basis (gelandeter Hub, Figur, Gebäude), schickt die Basis Wellen aus Soldaten und Drohnen –
-- die Einheiten um die Basis plus neue aus den Kasernen. Je stärker der Hive und je näher der Gegner, desto mehr.
local function defend(parent, site)
  if site.destroyed or not (site.base_built and site.surface and site.surface.valid) then return end
  if site.ground_op then return sites.ground and sites.ground.defend(parent, site) end  -- eigene, kleine Wellen
  local surface, at = site.surface, site.base_at
  local cfg = config.DEFENCE
  local watch = (site.no_land or 60) + cfg.watch
  local area = {{at.x - watch, at.y - watch}, {at.x + watch, at.y + watch}}
  -- Truppen zuerst (User, 2026-11-30): gelandete Einheiten, Figuren, besetzte Fahrzeuge vor Gebäuden.
  local target, best, troop, tbest
  local troops_seen = 0  -- Mütter: Belagerung erkennen (Ausfall)
  local TROOP = {unit = true, character = true, car = true, ["spider-vehicle"] = true}
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) then
      for _, e in pairs(surface.find_entities_filtered{area = area, force = force, limit = 300}) do
        if e.valid and e.prototype.is_military_target ~= false and e.type ~= "electric-pole" then
          local dx, dy = e.position.x - at.x, e.position.y - at.y
          local d = dx * dx + dy * dy
          if TROOP[e.type] and ((e.type ~= "car" and e.type ~= "spider-vehicle") or e.get_driver() or e.get_passenger()) then
            troops_seen = troops_seen + 1
            if not tbest or d < tbest then troop, tbest = e, d end
          elseif not best or d < best then
            target, best = e, d
          end
        end
      end
    end
  end
  if troop then target, best = troop, tbest end
  if not target then site.alerted = nil return end
  if site.foe_race then return erm.defend(parent, site, target, best) end  -- Fraktions-Mission: Wellen der Rasse
  if not site.alerted then
    site.alerted = true
    config.tell(target.force, {"nomad-hive.hive-defends", config.loc_name(sites.location(parent))})
    target.force.play_sound{path = "utility/alert_destroyed"}
  end
  if site.next_wave and game.tick < site.next_wave then return end
  -- Mütter: Boss-Abwehr (config.MOTHER_DEFENCE), Stärke mit Bedrohung
  local md = sites.is_mother(parent) and config.MOTHER_DEFENCE
  local bonus = md and sites.bonus(parent) or (def_of(parent).tier_bonus or 0)
  -- Ausfall (User 2026-12-11): steht ein großer Haufen vor der Mutter, alle Wellen doppelt so groß und doppelt so oft,
  -- dazu jede Hive-Einheit der Oberfläche (Fahrzeug-Wachen, Nachzügler) gegen ihn
  local siege = md and troops_seen >= md.siege.min
  if siege and not site.siege then
    site.siege = true
    config.tell(target.force, {"nomad-hive.hive-sortie", config.loc_name(sites.location(parent))})
  elseif not siege then site.siege = nil end
  site.next_wave = game.tick + math.floor((md and md.every or cfg.every) * math.max(0.4, 1 - 0.1 * bonus)
    * skills.wave_every_mult() / (siege and md.siege.often or 1))
  -- Neue Einheiten aus den Kasernen.
  local close = math.sqrt(best) < (site.no_land or 60) + cfg.close
  local extra = math.floor((cfg.wave + cfg.per_tier * bonus + skills.wave_add()) * (close and 1.5 or 1)
    * (md and md.wave_mult or 1) * (siege and md.siege.mult or 1))
  local barracks = surface.find_entities_filtered{name = "nh-barracks", force = config.FORCE}
  local alive = surface.count_entities_filtered{type = "unit", force = config.FORCE}
  extra = math.max(0, math.min(extra, (md and md.max_units[parent] * (siege and md.siege.cap or 1) or cfg.max_units) - alive))
  local units = {}
  if #barracks > 0 then
    for i = 1, extra do
      local b = barracks[(i - 1) % #barracks + 1]
      local name = troops.pick(site.tier, (i % 3 == 0) and "drone" or "soldier")
      local pos = surface.find_non_colliding_position(name, b.position, 8, 0.5)
      local u = pos and surface.create_entity{name = name, position = pos, force = config.FORCE}
      if u then units[#units + 1] = u end
    end
  end
  -- Einheiten, die schon um die Basis stehen (aus den Kasernen von selbst), gehen mit.
  local home = (site.no_land or 60) + (siege and cfg.watch or 0)
  for _, u in pairs(surface.find_entities_filtered{type = "unit", force = config.FORCE,
    area = {{at.x - home, at.y - home}, {at.x + home, at.y + home}}}) do
    -- Zerstörtrupps (scripts/counter-strike.lua) laufen schon allein zum Schützen – nicht in die langsame Gruppe holen
    local busy = storage.nh_counter_units and storage.nh_counter_units[u.unit_number]
    if not (busy and busy > game.tick) then units[#units + 1] = u end
  end
  if #units == 0 then return end
  local group = surface.create_unit_group{position = units[1].position, force = config.FORCE}
  for _, u in pairs(units) do
    if u.valid then pcall(group.add_member, u) end
  end
  group.set_command{type = defines.command.attack_area, destination = target.position, radius = 30,
    distraction = defines.distraction.by_anything}
  group.start_moving()
end

-- Alte Spielstände nachziehen (einmal je Mod-Version): Felder, die frühere Versionen noch nicht kannten.
-- Einmalig: Hive-Orte, die noch mit alten Entwürfen (Space Warfare, Platzhalter) gebaut wurden, mit den
-- Generator-Basen neu aufbauen (User: „die alten Hives sind immer noch drin“). Oberfläche löschen geht erst zum
-- Tick-Ende, deshalb wird im nächsten Durchlauf neu gebaut.
local function rebuild_old()
  storage.nh_rebuild = storage.nh_rebuild or {}
  if not storage.nh_rebuild_done then
    storage.nh_rebuild_done = true
    for parent, site in pairs(data()) do
      local def = site.base_kind and config.SHIPS[site.base_kind]
      if site.base_built and not site.destroyed and not (def and def.class == "base") then
        if site.station and site.station.valid then ships.remove(site.station) end
        local planet = game.planets[sites.location(parent)]
        data()[parent] = nil
        if planet and planet.surface then delete_site_surface(parent, planet.surface) end
        storage.nh_rebuild[parent] = true
      end
    end
  end
  for parent in pairs(storage.nh_rebuild) do
    local planet = game.planets[sites.location(parent)]
    if planet and not planet.surface then
      storage.nh_rebuild[parent] = nil
      sites.ensure(parent)
    end
  end
end

local function migrate()
  -- Alte Orte (Hive je Planet, Hive-Signale) gibt es nicht mehr: Einträge und Kolonieschiffe dorthin aufräumen.
  for parent in pairs(data()) do
    if not prototypes.space_location[sites.location(parent)] then data()[parent] = nil end
  end
  if storage.nh_colony then
    for i, cs in pairs(storage.nh_colony.ships or {}) do
      if not prototypes.space_location[sites.location(cs.parent)] then storage.nh_colony.ships[i] = nil end
    end
  end
  rebuild_old()
  -- Schilde am Boden (2026-12-11): schon gebaute Basen einmal anmelden
  if not storage.nh_gshield_migrated then
    storage.nh_gshield_migrated = true
    for _, site in pairs(data()) do
      local s, at = site.surface, site.base_at
      if site.base_built and s and s.valid and at then
        shields.watch_area(s, {{at.x - 200, at.y - 200}, {at.x + 200, at.y + 200}})
      end
    end
  end
  local version = script.active_mods["nomad-hive"]
  if storage.nh_migrated == version then return end
  storage.nh_migrated = version
  for parent, site in pairs(data()) do
    -- Vor den Kolonien gab es feste Hives überall: wer stand, gilt als gegründet.
    if site.base_built and site.founded == nil then site.founded = true end
    if site.surface and site.surface.valid and site.base_built and not site.growth and not site.destroyed
      and not site.town_owner then  -- Siedlungen wachsen nicht
      growth.init(site.surface, site, (def_of(parent).tier_bonus or 0))
    end
  end
  storage.nh_colony = storage.nh_colony or {mothers = {}, ships = {}, seen = {}}
  storage.nh_colony.mothers = storage.nh_colony.mothers or {}
  storage.nh_colony.ships = storage.nh_colony.ships or {}
end

-- Alle 5 s: Landeplätze, Abwehr, Munition der Basis, Zerstörung, Sperren, Kolonien.
local AMMO_OF = {}  -- Turm-Name → Munition (Prototypen ändern sich zur Laufzeit nicht)

-- Leistung (User, 2026-12-02): Mit acht Hive-Orten kostete dieser Durchlauf ~8 ms alle 5 s. Solange niemand die
-- Basis angreift (defend findet kein Ziel, site.alerted leer), schießen ihre Geschütze nicht und sie kann nicht
-- Landesperrzone nur den Forces zeigen, die die Basis-Mitte kartiert haben (Satellit, Radar, eigene Leute dort).
local function zone_tick(site)
  local z = site.zone
  if not (z and z.valid and site.base_at and site.surface and site.surface.valid) then return end
  local chunk = {math.floor(site.base_at.x / 32), math.floor(site.base_at.y / 32)}
  local seen, key = {}, {}
  for _, f in pairs(game.forces) do
    if ships.is_target_force(f) and f.is_chunk_charted(site.surface, chunk) then
      seen[#seen + 1] = f
      key[#key + 1] = f.index
    end
  end
  local k = table.concat(key, ",")
  if site.zone_seen == k then return end
  site.zone_seen = k
  if #seen == 0 then
    z.visible = false
  else
    z.forces = seen
    z.visible = true
  end
end

-- fallen: Munition dann nicht auffüllen, „zerstört?“ nur alle 30 s prüfen, Depots nur im Gebiet der Basis suchen.
-- Fester Takt-Platz 0..4 eines Orts (aus dem Namen, für alle Spieler gleich)
local SLOTS = 5
local slot_cache = {}
local function slot_of(parent)
  local v = slot_cache[parent]
  if not v then
    v = 0
    for i = 1, #parent do v = v + parent:byte(i) * i end
    v = v % SLOTS
    slot_cache[parent] = v
  end
  return v
end

-- Leistung (2026-12-06): Die Orte laufen auf SLOTS Sekunden verteilt (control.lua ruft jede Sekunde mit dem Platz
-- 0..4); jeder Ort kommt weiter genau alle 5 s dran. Ohne `slot` alle auf einmal (alter Ablauf).
function sites.tick(slot)
  if not slot or slot == 0 then
    prof.timed("s:travel", travel.tick)
    prof.timed("s:skills", skills.tick)
    migrate()
    prof.timed("s:colony", sites.colony_tick)
    prof.timed("s:pending", lootfly.pending_tick, ships.is_target_force)
  end
  for parent, site in pairs(data()) do
    if slot and slot_of(parent) ~= slot then goto next_site end
    prof.timed("s:zone", zone_tick, site)
    prof.timed("s:guard", guard_landing, parent, site)
    -- ruhige Basis: nur alle 15 s nach Angreifern sehen, im Gefecht alle 5 s
    if site.alerted or (site.defend_at or 0) <= game.tick then
      site.defend_at = game.tick + 900
      prof.timed("s:defend", defend, parent, site)
    end
    local surface = site.surface
    local valid = surface and surface.valid
    if valid then
      -- Kolonie älter geworden → stärker (Stufe 6): Wachstum schneller, Meldung an alle, die sie kennen
      local age = config.colony_age_bonus(parent)
      if age > (site.age_bonus or 0) then
        site.age_bonus = age
        if site.growth then
          local base = def_of(parent).tier_bonus or 0
          site.growth.bonus = base + age
          site.growth.max = math.max(site.growth.max or 0, config.GROWTH.max + config.GROWTH.max_per_tier * (base + age))
        end
        for _, f in pairs(target_forces_now()) do
          if f.is_space_location_unlocked(sites.location(parent)) then
            config.tell(f, {"nomad-hive.colony-stronger", config.loc_name(sites.location(parent)), age})
          end
        end
      end
      prof.timed("s:growth", growth.tick, surface, site)
    end
    if valid and site.base_built and not site.destroyed then
      local at, r = site.base_at or {x = 0, y = 0}, (site.no_land or 60) + 20
      prof.timed("s:depot", veh.depot_tick, surface, sites.bonus(parent), site.base_at,
        (site.no_land or 60) + config.DEFENCE.watch, site.vehicles, {{at.x - r, at.y - r}, {at.x + r, at.y + r}})
    end
    if site.alerted or (site.check_at or 0) <= game.tick then
      site.check_at = game.tick + 1800
      prof.timed("s:check", check_destroyed, parent, site)
    end
    if site.role == "mission" then
      -- Offene Missionen aus älteren Versionen bekommen ihre Phasen nachträglich.
      if not site.mission and not site.destroyed and site.base_built then missions.start(parent, site) end
      if site.mission then prof.timed("s:missions", missions.tick, parent, site) end
    end
    prof.timed("s:lock", try_lock, parent, site)
    if valid and site.alerted and not site.destroyed then
      for _, t in pairs(surface.find_entities_filtered{type = "ammo-turret", force = config.FORCE}) do
        local ammo = AMMO_OF[t.name]
        if ammo == nil then
          local categories = t.prototype.attack_parameters.ammo_categories
          ammo = categories and config.HIVE_AMMO[categories[1]] or false
          AMMO_OF[t.name] = ammo
        end
        if ammo and t.get_item_count(ammo) < 10 then t.insert{name = ammo, count = 10} end
      end
      -- Reparaturtürme (Repair Turret) bekommen Reparaturpakete nach.
      if prototypes.entity["repair-turret"] then
        for _, r in pairs(surface.find_entities_filtered{name = "repair-turret", force = config.FORCE}) do
          -- langsam (config.GROWTH.repair): sonst reparierte die Hive im Gefecht fast sofort alles
          local rp = config.GROWTH.repair
          local have = r.get_item_count("repair-pack")
          if game.tick % rp.every < 300 and have < rp.max then
            pcall(r.insert, {name = "repair-pack", count = math.min(rp.refill, rp.max - have)})
          end
        end
      end
    end
    ::next_site::
  end
end
-- Lebt der Hive dieses Orts (auch unentdeckt)? Mütter von Anfang an bis zur Zerstörung, Kolonien ab Gründung.
function sites.alive(parent)
  if not prototypes.space_location[sites.location(parent)] then return false end
  local site = data()[parent]
  if sites.is_mother(parent) then return not (site and site.destroyed) end
  return site ~= nil and site.founded == true and not site.destroyed
end

-- Erste lebende Kolonie auf einem Planeten (für Angriffe).
function sites.colony_at(planet)
  for _, parent in ipairs(config.SLOTS) do
    if sites.planet_of(parent) == planet and sites.alive(parent) and not sites.is_mission(parent) then return parent end
  end
end

-- Alle Hives, die Schiffe bauen: lebende Mütter und Kolonien (Missionen nicht).
-- Wache Mütter (gestaffeltes Aufwachen, colonize_tick).
function sites.awake(m)
  local st = storage.nh_colony
  return st ~= nil and st.mothers ~= nil and st.mothers[m] ~= nil
end

function sites.producers()
  local out = {}
  for _, m in pairs(config.MOTHERS) do if sites.alive(m) and sites.awake(m) then out[#out + 1] = m end end
  for _, parent in ipairs(config.SLOTS) do
    if sites.alive(parent) and not sites.is_mission(parent) then out[#out + 1] = parent end
  end
  return out
end

-- Satellit über einem Planeten: alle Kolonien dort aufdecken. Gibt die Anzahl zurück.
function sites.reveal_planet(force, planet)
  local n = 0
  for _, parent in ipairs(config.SLOTS) do
    if sites.planet_of(parent) == planet and sites.alive(parent) and sites.reveal(force, parent) then n = n + 1 end
  end
  return n
end

-- Lebende Mütter.
function sites.mothers()
  local out = {}
  for _, m in pairs(config.MOTHERS) do if sites.alive(m) then out[#out + 1] = m end end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- Kolonien

local function colony_state()
  storage.nh_colony = storage.nh_colony or {mothers = {}, ships = {}, seen = {}}
  return storage.nh_colony
end

local function rand_minutes(range) return config.ticks(math.random(range[1], range[2]) * 3600) end

-- Ist an einem Platz noch etwas eines Spielers am Boden? Figur, gelandeter T.H.U.D-Hub, Gebäude (Truppen nicht). (Schiffe im
-- Orbit zählen nicht – das Neuanlegen der Oberfläche trifft sie nicht; sonst blockierten geparkte Schiffe Plätze.)
-- (User: „man wird plötzlich nach Nauvis zurückgeschickt“ – das Löschen einer Oberfläche schiebt alle Spieler dort
-- nach Nauvis). Solche Plätze werden weder neu belegt noch zurückgesetzt; Trümmer (neutral) zählen nicht.
-- Gelände-Gebäude, die das Spiel selbst dem Spieler gibt (Fulgora: Blitzableiter-Ruinen), zählen nicht.
local WORLD_OWNED
local function world_owned()
  if not WORLD_OWNED then
    WORLD_OWNED = {}
    for name in pairs(prototypes.entity) do
      if name:find("^fulgoran%-ruin") then WORLD_OWNED[#WORLD_OWNED + 1] = name end
    end
  end
  return WORLD_OWNED
end

local function occupied(parent)
  local location = sites.location(parent)
  local planet = game.planets[location]
  local surface = planet and planet.surface
  for _, f in pairs(game.forces) do
    if ships.is_target_force(f) and surface and surface.valid then
      local n = surface.count_entities_filtered{force = f}
      if n > 0 and #world_owned() > 0 then n = n - surface.count_entities_filtered{force = f, name = world_owned()} end
      -- Eigene Truppen halten den Platz nicht fest (User 2026-12-04): beim Zurücksetzen werden sie evakuiert
      if n > 0 then n = n - surface.count_entities_filtered{force = f, type = "unit"} end
      if n > 0 then return true end
    end
  end
  if surface and surface.valid then
    for _, player in pairs(game.players) do
      if player.surface == surface or player.physical_surface == surface then return true end
    end
  end
  return false
end
sites.occupied = occupied

-- Freie Kolonie-Plätze: Hive-Orte, die keine Mutter sind, keine lebende Kolonie haben und nicht gesperrt sind.
local function free_slots()
  local out = {}
  for _, parent in ipairs(config.SLOTS) do
    if prototypes.space_location[sites.location(parent)] then
      local site = data()[parent]
      local busy = false
      for _, cs in pairs(colony_state().ships) do if cs.parent == parent then busy = true end end
      if site and site.mission and not site.mission.done then busy = true end  -- Mission läuft noch (Endphase)
      if not busy and site and site.lock_pending then busy = true end
      if not busy and site and site.ground_op then busy = true end  -- Bodeneinsatz: frei erst nach recycle
      -- für eine Spur reserviert (scripts/intel.lua): wartet auf den Satelliten
      if not busy and storage.nh_intel_reserved and storage.nh_intel_reserved[parent] then busy = true end
      if not busy and not (site and (site.founded and not site.destroyed)) and not (site and site.free_at
        and game.tick < site.free_at) and not occupied(parent) then
        out[#out + 1] = parent
      end
    end
  end
  return out
end
sites.free_slots = free_slots

-- Gesperrter, zerstörter Kolonie-Platz nach der Sperrzeit wieder frei: alte Oberfläche weg, Eintrag weg.
local function recycle(parent, site)
  if site.lock_pending or not site.free_at or game.tick < site.free_at then return end
  if occupied(parent) then return end  -- später nochmal (Spieler-Sachen bleiben erhalten)
  if site.ground_op and sites.ground and sites.ground.busy(site) then return end  -- eigene Truppen noch unten
  local planet = game.planets[sites.location(parent)]
  if planet and planet.surface then delete_site_surface(parent, planet.surface) end
  data()[parent] = nil
end

local function target_forces()
  local out = {}
  for _, f in pairs(game.forces) do if ships.is_target_force(f) then out[#out + 1] = f end end
  return out
end

-- Ist jemand körperlich unten? Spieler (Figur, Fernansicht zählt nicht), Figuren, gelandete T.H.U.D-Hubs. Solange,
-- wird die Oberfläche nicht gelöscht (game.delete_surface schöbe die Spieler nach Nauvis).
local function people_on(surface)
  if not (surface and surface.valid) then return false end
  for _, player in pairs(game.players) do
    if player.physical_surface == surface then return true end
  end
  for _, f in pairs(game.forces) do
    if ships.is_target_force(f) then
      if surface.count_entities_filtered{force = f, type = "character", limit = 1} > 0 then return true end
      if prototypes.entity["thud-landed-hub"]
        and surface.count_entities_filtered{force = f, name = "thud-landed-hub", limit = 1} > 0 then return true end
    end
  end
  return false
end

-- Platz „fertig“: Basis zerstört, Mission erledigt oder abgebrochen.
local function finished(site)
  return site and (site.destroyed or (site.mission and site.mission.done)) and true or false
end
sites.finished = finished

-- Oberfläche eines Platzes löschen (Eintrag bleibt bis zur Sperrzeit). Gibt true zurück, wenn gelöscht.
local function wipe_now(parent, site)
  local planet = game.planets[sites.location(parent)]
  local surface = planet and planet.surface
  if surface and people_on(surface) then return false end
  -- Bodeneinsatz: erst, wenn auch keine Truppen und keine besetzten Kapseln mehr da sind (ground_clear: Knopf
  -- „Truppen aufgeben“ – dann zählen nur noch Leute in Kapseln)
  if surface and site.ground_op and sites.ground and sites.ground.busy(site, site.ground_clear) then return false end
  if site.station and site.station.valid then ships.remove(site.station) end
  if surface then
    growth.shutdown(surface)
    local ok, err = delete_site_surface(parent, surface)
    if not ok then log("[nomad-hive] Oberfläche " .. parent .. " nicht gelöscht: " .. tostring(err)) return false end
  end
  site.surface = nil
  site.wipe = nil
  site.wiped = true
  site.lock_pending = true
  return true
end

-- Knopf „Planetenoberfläche löschen“ (User, 2026-12-03): erst nach dem Sieg (oder Abbruch). Steht noch jemand unten,
-- geschieht es, sobald alle abgehoben sind. Gibt "done", "later" oder einen Grund zurück.
function sites.wipe(parent, force)
  local site = data()[parent]
  if not site then return "none" end
  if not finished(site) then return "running" end
  if site.wiped then return "done" end
  site.wipe = true
  if wipe_now(parent, site) then
    if force then config.tell(force, {"nomad-hive.slot-wiped", config.loc_name(sites.location(parent))}) end
    return "done"
  end
  if force then config.tell(force, {"nomad-hive.slot-wipe-later", config.loc_name(sites.location(parent))}) end
  return "later"
end

-- Knopf „Mission abbrechen“ (User, 2026-12-03: „Hive rächt sich“): Mission endet ohne Belohnung, Wachschiffe und
-- Basis verschwinden mit der Oberfläche (sobald niemand mehr unten ist), die Hive schickt ein Racheschiff.
-- Kolonien lassen sich nicht abbrechen (die muss man zerstören). Gibt "ok" oder einen Grund zurück.
-- opts.swarm: der Hive-Schwarm beendet die Mission (scripts/swarm.lua) – kein Racheschiff, eigene Meldung.
function sites.abort(parent, force, opts)
  local site = data()[parent]
  local m = site and site.mission
  if not m or site.role ~= "mission" then return "none" end
  if finished(site) then return "finished" end
  m.done = game.tick
  m.aborted = true
  site.destroyed = true
  site.chain = nil
  site.free_at = game.tick + config.ticks(site.ground_op and config.GROUND_OPS.cooldown or config.MISSION.abort_cooldown * 3600)
  -- Missions-Schiffe im Orbit ziehen ab
  for _, st in pairs(m.state or {}) do
    for _, o in ipairs(st) do
      for _, p in pairs(o.platforms or {}) do if p and p.valid then ships.remove(p) end end
    end
  end
  if site.zone and site.zone.valid then site.zone.destroy() end
  if site.surface and site.surface.valid then growth.shutdown(site.surface) end
  site.wipe = true
  wipe_now(parent, site)
  local name = missions.title(site)
  for _, f in pairs(target_forces()) do
    if f.is_space_location_unlocked(sites.location(parent)) then
      config.tell(f, {site.ground_op and (opts and opts.expired and "nomad-hive.ground-op-expired" or "nomad-hive.ground-op-aborted")
        or opts and opts.swarm and "nomad-hive.swarm-mission-failed" or "nomad-hive.mission-aborted", name,
        config.loc_name(sites.location(parent))})
    end
  end
  if sites.on_abort and force and not (opts and opts.swarm) and not site.ground_op and not site.no_ships then
    sites.on_abort(force, site.tier or 0, parent)
  end
  return "ok"
end

-- Alle 5 s: Oberflächen fertiger Plätze aufräumen (User: „1–3 nur da, wenn wirklich gebraucht“). Ausdrücklich
-- bestellt (Knopf/Abbruch) → sobald niemand unten ist; sonst automatisch, wenn auch keine Spieler-Sachen unten stehen.
local function cleanup_tick()
  for parent, site in pairs(data()) do
    if not sites.is_mother(parent) and finished(site) and not site.wiped then
      if site.wipe then
        if wipe_now(parent, site) then
          for _, f in pairs(target_forces()) do
            if f.is_space_location_unlocked(sites.location(parent)) then
              config.tell(f, {"nomad-hive.slot-wiped", config.loc_name(sites.location(parent))})
            end
          end
        end
      elseif not site.lock_pending and not occupied(parent)
        and not (config.opt("swarm") and site.role == "mission") then  -- sonst räumt der Schwarm (scripts/swarm.lua)
        wipe_now(parent, site)
        site.lock_pending = nil
      end
    end
  end
end

local function found(parent, mother, role, tier, erm_kind)
  storage.nh_sites = storage.nh_sites or {}
  storage.nh_sites[parent] = storage.nh_sites[parent] or {}
  storage.nh_sites[parent].role = role or "colony"
  storage.nh_sites[parent].tier = tier  -- Missionen: Stufe nach Fortschritt (missions.scale)
  if erm_kind then  -- Fraktions-Mission (ERM): Basis-Art und Rasse vor dem Aufbau festlegen
    storage.nh_sites[parent].base_pick = erm_kind
    storage.nh_sites[parent].foe_race = config.SHIPS[erm_kind].foe
  end
  local site = sites.ensure(parent)
  if site then site.mother = mother end
  -- Kolonie = Mission „Kolonie zerstören“ (User, 2026-12-03): sichtbar für alle mit dem Planeten (reveal_missions)
  if site and (role or "colony") == "colony" then missions.start(parent, site, "kolonie") end
  return site
end

local function forces()
  local out = {}
  for _, f in pairs(game.forces) do if ships.is_target_force(f) then out[#out + 1] = f end end
  return out
end

-- Satellit der Force über dem Planeten? (storage von scripts/satellites.lua)
local function has_satellite(force, parent)
  for _, loc in pairs{sites.planet_of(parent), sites.location(parent)} do
    local s = storage.nh_sats and storage.nh_sats[force.index .. "|" .. loc]
    if s and s.eye and s.eye.valid then return true end
  end
  return false
end

local function radar_chance(force, planet)
  local cfg = config.COLONY
  local surface = game.surfaces[sites.planet_of(planet)]
  -- Zählung über den ganzen Planeten ist teuer (~15 ms auf großen Karten): 30 min gemerkt (Leistung, 2026-12-02).
  local radars = 0
  if surface and surface.valid then
    storage.nh_radar_count = storage.nh_radar_count or {}
    local k = surface.index .. "|" .. force.index
    local rc = storage.nh_radar_count[k]
    if not rc or game.tick >= rc.until_tick then
      rc = {n = surface.count_entities_filtered{type = "radar", force = force}, until_tick = game.tick + 30 * 3600}
      storage.nh_radar_count[k] = rc
    end
    radars = rc.n
  end
  local bonus = 0
  for i = 1, 2 do
    local t = force.technologies["nh-sat-signal-" .. i]
    if t and t.researched then bonus = bonus + config.SAT_SIGNAL_BONUS end
  end
  return math.min(cfg.max_chance + bonus, cfg.base_chance + radars * cfg.per_radar + bonus)
end

-- Entdeckt die Force etwas am Planeten? Satellit sicher, sonst Radar-Würfel.
local function spots(force, planet)
  if has_satellite(force, planet) then return true end
  return math.random() < radar_chance(force, planet)
end

local function colonize_tick()
  local st = colony_state()
  local cfg = config.COLONY
  -- Mütter: wach, sobald eine Force sie kennt; dann Kolonieschiffe in Abständen.
  for _, m in pairs(sites.mothers()) do
    local ms = st.mothers[m]
    if not ms then
      for _, f in pairs(forces()) do
        -- Mütter wachen gestaffelt auf (config.MOTHER_WAKE): Minuten nach der Entdeckung der Force (Nomad: Start,
        -- sonst erster Abflug) und ab einer Fortschrittsstufe – der Haupt-Hive deutlich später als die Gleba-Mutter.
        if ships.discovered(f) then
          st.discovered_at = st.discovered_at or {}
          st.discovered_at[f.index] = st.discovered_at[f.index] or game.tick
          local wake = config.MOTHER_WAKE[m] or {after = 0, tier = 0}
          if game.tick >= st.discovered_at[f.index] + config.ticks(wake.after * 3600)
            and progress.tier(f) >= (wake.tier or 0) then
            ms = {next_at = game.tick + rand_minutes(cfg.first), woke = game.tick}
            st.mothers[m] = ms
            break
          end
        end
      end
    end
    if ms and game.tick >= ms.next_at and not config.opt("missions") then
      ms.next_at = game.tick + config.often(rand_minutes(cfg.again))  -- Missionen/Kolonien aus
    elseif ms and game.tick >= ms.next_at then
      ms.next_at = game.tick + config.often(rand_minutes(cfg.again))
      -- Je Planet bleibt mindestens ein Platz für Missionen frei (User sah keine Missionen: Kolonien belegten alles).
      local per_planet = {}
      for _, m2 in pairs(config.SLOTS) do
        local s2 = data()[m2]
        if s2 and s2.founded and not s2.destroyed and s2.role ~= "mission" then
          local pl = sites.planet_of(m2)
          per_planet[pl] = (per_planet[pl] or 0) + 1
        end
      end
      for _, cs2 in pairs(st.ships) do
        local pl = sites.planet_of(cs2.parent)
        per_planet[pl] = (per_planet[pl] or 0) + 1
      end
      local slots = {}
      for _, m2 in pairs(free_slots()) do
        if (per_planet[sites.planet_of(m2)] or 0) < config.COLONY.max_per_planet then slots[#slots + 1] = m2 end
      end
      if #slots > 0 then
        local parent = slots[math.random(#slots)]
        -- je ship_grow gegründeten Kolonien eine Klasse größer (Stufe 6)
        local grown = math.min(cfg.ship_max, 2 + math.floor((st.founded_count or 0) / cfg.ship_grow))
        local kind = pick({"class:colony-" .. grown, config.TIERS[grown]}) or pick(cfg.ship)
        local p = kind and ships.spawn(kind, sites.location(parent), nil, {invader = true, title = "Kolonieschiff"})
        if p then
          st.ships[p.index] = {platform = p, parent = parent, mother = m, land_at = game.tick + config.ticks(cfg.travel),
            told = {}}
        end
      end
    end
  end
  -- Kolonieschiffe: abgefangen → keine Kolonie; Zeit um → Kolonie gründen.
  for index, cs in pairs(st.ships) do
    if not (cs.platform and cs.platform.valid) then
      st.ships[index] = nil
      for _, f in pairs(forces()) do
        if cs.told[f.index] then config.tell(f, {"nomad-hive.colony-ship-stopped", config.loc_name(sites.location(cs.parent))}) end
      end
    elseif game.tick >= cs.land_at then
      st.ships[index] = nil
      ships.remove(cs.platform)
      found(cs.parent, cs.mother, "colony")
      st.founded_count = (st.founded_count or 0) + 1
    end
  end
end

-- Missionen: solange eine Mutter lebt, in Abständen einen freien Platz öffnen (für alle sichtbar).
-- Offene Missionen sichtbar machen, sobald eine Force ihren Planeten freigeschaltet hat (auch Missionen, die vorher
-- ohne Freischaltung geöffnet wurden – User sah keine Missionen, zwei unsichtbare blockierten die Höchstzahl).
-- (ohne Bodeneinsätze: die gehören der Force, die sie angenommen hat, und zählen nicht zu den Hive-Signalen)
local function running_mission(site)
  return site and site.founded and site.role == "mission" and not site.ground_op and not (site.mission and site.mission.done)
    and not (site.destroyed and not site.mission)
end
-- Laufende Kolonie (Mission „Kolonie zerstören“)
local function running_colony(site)
  return site and site.founded and site.role ~= "mission" and not site.destroyed
end

local function reveal_missions()
  for _, m in pairs(config.SLOTS) do
    local site = data()[m]
    -- Kolonien aus älteren Versionen (versteckt, ohne Mission) bekommen ihre Mission nachträglich
    if running_colony(site) and not site.mission and site.base_built then missions.start(m, site, "kolonie") end
    if running_colony(site) then
      local location = sites.location(m)
      for _, f in pairs(forces()) do
        if f.is_space_location_unlocked(sites.planet_of(m)) and not f.is_space_location_unlocked(location) then
          f.unlock_space_location(location)
          sites.chart_landing(f, m)
          config.tell(f, {"nomad-hive.colony-mission-opened", config.loc_name(location)})
          f.play_sound{path = "utility/new_objective"}
        end
      end
    end
    if running_mission(site) then
      local location = sites.location(m)
      for _, f in pairs(forces()) do
        if f.is_space_location_unlocked(sites.planet_of(m)) and not f.is_space_location_unlocked(location) then
          f.unlock_space_location(location)
          sites.chart_landing(f, m)
          config.tell(f, {"nomad-hive.mission-opened", config.loc_name(location)})
          local def = site.base_kind and config.SHIPS[site.base_kind]
          if def and def.mission then
            config.tell(f, {"nomad-hive.mission-briefing", {"nomad-hive-mission." .. site.base_kind},
              {"nomad-hive-mission-text." .. site.base_kind}})
          end
          f.play_sound{path = "utility/new_objective"}
        end
      end
    end
  end
end

local function mission_tick(forced)
  local st = colony_state()
  reveal_missions()
  if #sites.mothers() == 0 then return end
  if not config.opt("missions") and not forced then return end
  -- Missionen per Zivilschiff (Bauplan Stufe 2): dann kommen sie nur als Auftrag (scripts/civil.lua)
  if not forced and config.opt("civil-missions") and config.opt("civil-ships") then return end
  -- Erst wenn eine Mutter aufgedeckt (wach) ist – sonst kämen Missionen schon im frühen Spiel ohne Raumfahrt.
  if next(st.mothers) == nil and not forced then return end
  local cfg = config.MISSION
  st.mission_at = st.mission_at or (game.tick + config.often(rand_minutes(cfg.first)))
  if game.tick < st.mission_at then return end
  st.mission_at = game.tick + config.often(rand_minutes(cfg.every))
  local open, free = 0, {}
  for _, m in pairs(config.SLOTS) do
    local site = data()[m]
    -- Nur Missionen, die eine Force sieht, zählen zur Höchstzahl.
    if site and site.founded and not site.destroyed and site.role == "mission" and not site.outpost and not site.ground_op
      and site.origin ~= "job" and not site.extra_loot then
      for _, f in pairs(forces()) do
        if f.is_space_location_unlocked(sites.location(m)) then open = open + 1 break end
      end
    end
  end
  -- Nur an Planeten, die eine Force schon freigeschaltet hat (User: „nur in Planeten, die man freigeschaltet hat“).
  local function reachable(m)
    for _, f in pairs(forces()) do
      if f.is_space_location_unlocked(sites.planet_of(m)) then return true end
    end
    return false
  end
  local want = storage.nh_mission_force or {}
  for _, m in pairs(free_slots()) do
    if reachable(m) and (not want.planet or sites.planet_of(m) == want.planet) then free[#free + 1] = m end
  end
  if open >= cfg.max_open or #free == 0 then return end
  local m = free[math.random(#free)]
  -- Stufe: bester Fortschritt der Forces, die den Planeten haben, + Aufschlag des Planeten (config.MISSION.scale).
  local seeing = {}
  for _, f in pairs(forces()) do
    if f.is_space_location_unlocked(sites.planet_of(m)) then seeing[#seeing + 1] = f end
  end
  local tier = progress.max(seeing) + (cfg.scale.planet_add[sites.planet_of(m)] or 0)
  if want.tier then tier = want.tier end
  tier = math.max(0, math.min(8, tier))
  -- Kette über mehrere Planeten (User, 2026-12-03: „Vulkanus 1 → Gleba 3 → Fulgora 2“): Länge nach Gewicht, ab
  -- chain.min_tier; nie länger als Planeten erreichbar sind. Die weiteren Plätze erscheinen erst nacheinander.
  local legs = 1
  if want.legs then
    legs = want.legs
  elseif tier >= cfg.chain.min_tier then
    local total = 0
    for _, w in pairs(cfg.chain.weights) do total = total + w[2] end
    local r = math.random() * total
    for _, w in pairs(cfg.chain.weights) do
      r = r - w[2]
      if r <= 0 then legs = w[1] break end
    end
  end
  local planets = {}
  for _, slot in pairs(config.SLOTS) do if reachable(slot) then planets[sites.planet_of(slot)] = true end end
  local np = 0
  for _ in pairs(planets) do np = np + 1 end
  legs = math.max(1, math.min(legs, np))
  sites.open_at(m, tier, legs > 1 and {legs = legs, leg = 1, planets = {sites.planet_of(m)}, started = game.tick} or nil)
end

-- Mission auf Platz `m` öffnen: alte Oberfläche weg, Basis gründen, Phasen starten, für Forces mit dem Planeten
-- freischalten. `chain`: Kette, zu der dieser Abschnitt gehört (sonst nil).
function sites.open_at(m, tier, chain, kind)
  if data()[m] then
    local planet = game.planets[sites.location(m)]
    if planet and planet.surface then delete_site_surface(m, planet.surface) end
    data()[m] = nil
  end
  -- Fraktions-Mission (ERM): per Befehl gewünscht oder zufällig (Hive und jede Rasse gleich oft, factions.roll)
  local town_want
  if not kind and not storage.nh_base_role then
    local want = storage.nh_mission_want
    if want and erm.is_kind(want) then kind = want elseif not want then kind = sites.home_race(m) or factions.roll() end
    -- Siedlungen (scripts/towns.lua): manche Missionen sind besetzte Städte
    if not want and kind and config.SHIPS[kind .. "-stadt"] and math.random() < config.TOWN.faction_chance then
      local t = math.random() < config.TOWN.terran_share and terran.kind(config.SHIPS[kind].foe)
      kind = t or kind .. "-stadt"
    elseif not want and not kind and math.random() < config.TOWN.chance then
      town_want = true
      storage.nh_mission_want = math.random() < config.TOWN.defend.share and "schutz" or "stadt"
      if terran.ACTIVE and math.random() < config.TOWN.terran_share then storage.nh_mission_want = "terraner" end
    end
  end
  local site = found(m, nil, "mission", tier, kind and erm.is_kind(kind) and kind or nil)
  if town_want then storage.nh_mission_want = nil end
  if not site then return end
  site.chain = chain
  -- Funde abseits der Basis (scripts/finds.lua über control.lua, Bauplan Stufe 4)
  if sites.on_opened then pcall(sites.on_opened, m, site) end
  -- Fraktions-Außenposten (open_outpost): Schwierigkeit kommt aus der Anforderung
  local op = kind and missions.TYPES[kind] and missions.TYPES[kind].outpost
    or (kind and erm.is_kind(kind) and storage.nh_outpost_diff) or nil
  site.outpost = op
  site.job = sites.job_pending
  missions.start(m, site, kind)
  local def = site.base_kind and config.SHIPS[site.base_kind]
  for _, f in pairs(forces()) do
    if f.is_space_location_unlocked(sites.planet_of(m)) then sites.chart_landing(f, m) end
    if op and f.is_space_location_unlocked(sites.planet_of(m)) then
      f.unlock_space_location(sites.location(m))
      config.tell(f, {"nomad-hive.outpost-opened", {"nomad-hive.outpost-diff-" .. op}, config.loc_name(sites.location(m)),
        site.tier or 0})
      f.play_sound{path = "utility/new_objective"}
    elseif f.is_space_location_unlocked(sites.planet_of(m)) then
      f.unlock_space_location(sites.location(m))
      config.tell(f, {"nomad-hive.mission-opened", config.loc_name(sites.location(m))})
      if def and def.mission then  -- Generator-Mission: Name und Lagebericht
        config.tell(f, {"nomad-hive.mission-briefing", {"nomad-hive-mission." .. site.base_kind},
          {"nomad-hive-mission-text." .. site.base_kind}})
      end
      if chain then config.tell(f, {"nomad-hive.mission-chain-info", chain.leg, chain.legs}) end
      f.play_sound{path = "utility/new_objective"}
    end
  end
  return site
end

-- Landezone (User 2026-12-06: „Landen geht nicht ohne Satellit“): Hive-Plätze sind unkartiert, in schwarzem Gebiet
-- lässt sich kein Landeplatz wählen. Beim Öffnen eines Einsatzes wird für jede Force mit dem Planeten ein Feld
-- LANDING_PATCH groß direkt vor der Sperrzone kartiert (auf der Seite zur Kartenmitte). Mehr zeigt der Satellit.
local LANDING_PATCH = 96
function sites.chart_landing(force, m)
  local site = data()[m]
  local surface = site and site.surface
  if not (surface and surface.valid and site.base_at) then return end
  if site.ground_op and site.landing_patch then  -- Bodeneinsatz: Landezone steht schon fest (auf festem Boden)
    local c, h = site.landing_patch, LANDING_PATCH / 2
    force.chart(surface, {{c.x - h, c.y - h}, {c.x + h, c.y + h}})
    return c
  end
  local at = site.base_at
  local d = math.sqrt(at.x * at.x + at.y * at.y)
  local ux, uy = d > 1 and -at.x / d or 1, d > 1 and -at.y / d or 0
  local r = (site.land_near or site.no_land or 60) + LANDING_PATCH / 2 + 8
  local c = {x = at.x + ux * r, y = at.y + uy * r}
  local h = LANDING_PATCH / 2
  force.chart(surface, {{c.x - h, c.y - h}, {c.x + h, c.y + h}})
  site.landing_patch = c
  return c
end

-- Leichter Bodeneinsatz (scripts/ground-ops.lua) auf dem freien Platz `m`: nur Eintrag und Oberfläche – keine Station,
-- keine Basis, keine Freischaltung; Aufbau und Phasen macht ground-ops. nil + "later", wenn dort noch eine alte
-- Oberfläche steht (sie wird gelöscht, gleich nochmal versuchen).
function sites.open_ground(m, tier)
  local planet = game.planets[sites.location(m)]
  if not planet then return nil, "no-slot" end
  if planet.surface then
    if not occupied(m) then
      delete_site_surface(m, planet.surface)
      data()[m] = nil
    end
    return nil, "later"
  end
  local site = {role = "mission", tier = tier, ground_op = true, origin = "ground", founded = true,
    founded_at = game.tick, station_spawned = true,
    swarm = {phase = "off"}}  -- der Hive-Schwarm lässt Bodeneinsätze in Ruhe (scripts/swarm.lua prüft site.swarm)
  data()[m] = site
  site.surface = planet.create_surface()
  return site
end

-- Freier Platz für einen Auftrag/eine Spur: am Planeten `planet`, sonst an irgendeinem, den `force` erreicht.
function sites.pick_slot(force, planet)
  local near, any = {}, {}
  for _, m in pairs(free_slots()) do
    if force.is_space_location_unlocked(sites.planet_of(m)) then
      any[#any + 1] = m
      if sites.planet_of(m) == planet then near[#near + 1] = m end
    end
  end
  local list = #near > 0 and near or any
  if #list == 0 then return nil end
  return list[math.random(#list)]
end

-- Mission auf Platz `m` öffnen; `extra` = Bezahlung zusätzlich zur Beute. Gibt die Site zurück.
function sites.open_job_at(m, tier, extra, job)
  sites.job_pending = job  -- Vertrag (Sonderziel, Frist) für missions.start
  local site = sites.open_at(m, math.max(0, math.min(8, tier or 0)))
  sites.job_pending = nil
  if site then
    site.extra_loot = extra
    site.origin = "job"
  end
  return site
end

-- Auftrag sofort öffnen (erster Auftrag): Platz wählen und Mission starten. Gibt den Platz zurück.
function sites.open_job(force, planet, tier, extra, job)
  local m = sites.pick_slot(force, planet)
  if not m then return nil, "no-slot" end
  if not sites.open_job_at(m, tier, extra, job) then return nil, "failed" end
  return m
end

-- Freie Plätze an einem Planeten (Anzeige „Annehmen“ möglich?)
function sites.free_job_slots(force)
  local n = 0
  for _, m in pairs(free_slots()) do
    if force.is_space_location_unlocked(sites.planet_of(m)) then n = n + 1 end
  end
  return n
end

-- Nächster Abschnitt einer Kette (missions.finish): freier, erreichbarer Platz, möglichst auf einem Planeten, auf dem
-- die Kette noch nicht war. Gibt den neuen Platz zurück (nil = keiner frei, Kette endet).
function sites.next_leg(parent, site)
  local chain = site.chain
  local function reachable(m)
    for _, f in pairs(forces()) do
      if f.is_space_location_unlocked(sites.planet_of(m)) then return true end
    end
    return false
  end
  local fresh, any = {}, {}
  local been = {}
  for _, pl in pairs(chain.planets or {}) do been[pl] = true end
  for _, m in pairs(free_slots()) do
    if m ~= parent and reachable(m) then
      any[#any + 1] = m
      if not been[sites.planet_of(m)] then fresh[#fresh + 1] = m end
    end
  end
  local list = #fresh > 0 and fresh or any
  if #list == 0 then return nil end
  local m = list[math.random(#list)]
  local planets = {}
  for _, pl in pairs(chain.planets or {}) do planets[#planets + 1] = pl end
  planets[#planets + 1] = sites.planet_of(m)
  local new = sites.open_at(m, site.tier, {legs = chain.legs, leg = chain.leg + 1, planets = planets,
    started = chain.started})
  return new and m or nil
end

-- Befehl /nh-mission: sofort ein Hive-Signal öffnen (auch vor dem Erwachen der Mütter). Gibt den Ort zurück.
-- `kind` (optional): Missions-Art (werft, labor, …).
sites.open_mission = function(kind, tier, planet, legs)
  if kind == "terran" then kind = terran.random_kind() end  -- zufälliger Angreifer
  local st = colony_state()
  local before = {}
  for _, m in pairs(config.SLOTS) do before[m] = data()[m] and data()[m].founded and not data()[m].destroyed end
  st.mission_at = game.tick
  local open = config.MISSION.max_open
  config.MISSION.max_open = 99  -- Befehl darf über die Höchstzahl hinaus
  storage.nh_mission_want = kind ~= "" and kind or nil
  storage.nh_mission_force = {tier = tier, planet = planet, legs = legs}  -- Befehl: Stufe, Planet, Kettenlänge
  local ok, err = pcall(mission_tick, true)
  storage.nh_mission_want = nil
  storage.nh_mission_force = nil
  config.MISSION.max_open = open
  if not ok then error(err) end
  for _, m in pairs(config.SLOTS) do
    local s = data()[m]
    if s and s.founded and not s.destroyed and not before[m] then return m end
  end
end

-- Außenposten suchen (Knopf im Missions-Fenster): selbst angeforderte Mission der Schwierigkeit `diff`
-- (leicht/mittel/schwer), jede OUTPOST.boss_every-te ein Bosskampf. Platz bevorzugt am Planeten `prefer`, sonst an
-- einem freigeschalteten Planeten. Stufe = Fortschritt der Force + tier_add (+ Aufschlag des Planeten).
-- Gibt Platz und Schwierigkeit zurück, sonst nil und Grund ("busy" / "no-slot").
function sites.outpost_running()
  for _, m in pairs(config.SLOTS) do
    local s = data()[m]
    if s and s.outpost and running_mission(s) then return m end
  end
end

function sites.outpost_state()
  local st = storage.nh_outpost_req or {n = 0}
  local every = config.OUTPOST.boss_every
  local done, total = st.done or {}, 0
  for _, n in pairs(done) do total = total + n end
  return {n = st.n, boss_in = every - (st.n % every), running = sites.outpost_running(), done = done, total = total}
end

-- Plätze, an denen gerade ein Außenposten entstehen kann
function sites.outpost_slots(force)
  note_visits(force)
  local out = {}
  for _, m in pairs(free_slots()) do
    if sites.explored(force, sites.planet_of(m)) then out[#out + 1] = m end
  end
  return out
end

function sites.open_outpost(force, diff, prefer)
  local cfg = config.OUTPOST
  if not cfg.tier_add[diff] or diff == "boss" then return nil, "bad" end
  -- beliebig viele gleichzeitig (User 2026-12-06: „Limit aufheben“), begrenzt nur durch freie Plätze
  local free, near = sites.outpost_slots(force), {}
  for _, m in pairs(free) do
    if sites.planet_of(m) == prefer then near[#near + 1] = m end
  end
  local list = #near > 0 and near or free
  if #list == 0 then return nil, "no-slot" end
  local m = list[math.random(#list)]
  storage.nh_outpost_req = storage.nh_outpost_req or {n = 0}
  local req = storage.nh_outpost_req
  req.n = req.n + 1
  local d = (req.n % cfg.boss_every == 0) and "boss" or diff
  local tier = progress.tier(force) + cfg.tier_add[d] + (config.MISSION.scale.planet_add[sites.planet_of(m)] or 0)
  tier = math.max(0, math.min(8, tier))
  local variants = {}
  for name, t in pairs(missions.TYPES) do if t.outpost == d then variants[#variants + 1] = name end end
  table.sort(variants)
  -- Gegner-Seite zufällig: Hive oder eine Fraktion (ERM) mit Fraktions-Schiff und -Lager; Bosse bleiben Hive
  local kind = variants[math.random(#variants)]
  local foe = d ~= "boss" and (sites.home_race(m) or factions.roll())
  if foe then kind = foe end
  storage.nh_base_role = "outpost"  -- Basis der Schwierigkeit (generated, sonst cfg.base_role)
  storage.nh_lab_kind = d
  storage.nh_outpost_diff = d
  -- Vanilla-Start ohne eigenes Schiff (User 2026-12-17): keine Schiffe, nur die Basis am Boden (missions.start streicht die Orbit-Ziele)
  storage.nh_no_ships = sites.ground_only(force) or nil
  local ok, site = pcall(sites.open_at, m, tier, nil, kind)
  storage.nh_base_role = nil
  storage.nh_lab_kind = nil
  storage.nh_outpost_diff = nil
  storage.nh_no_ships = nil
  if not ok then error(site) end
  if not site then return nil, "no-slot" end
  return m, d
end

-- Alle scan_every: Radare/Satelliten suchen versteckte Kolonien und Kolonieschiffe.
local function scan_tick()
  local st = colony_state()
  for _, f in pairs(forces()) do
    for _, parent in ipairs(config.SLOTS) do
      if sites.alive(parent) and not sites.is_mission(parent)
        and not f.is_space_location_unlocked(sites.location(parent)) and spots(f, parent) then
        sites.reveal(f, parent)
      end
    end
    for _, cs in pairs(st.ships) do
      if not cs.told[f.index] and spots(f, cs.parent) then
        cs.told[f.index] = true
        config.tell(f, {"nomad-hive.colony-ship-spotted", config.loc_name(sites.location(cs.parent)),
          tostring(math.max(1, math.ceil((cs.land_at - game.tick) / 3600)))})
        f.play_sound{path = "utility/alert_destroyed"}
      end
    end
  end
end

-- Mütter aufdecken: Entdeckung des Planeten erforscht (Gleba bzw. Aquilo). Mit Nomad sind die schon zu Beginn
-- erforscht – dann erst, wenn ein Schiff der Force einmal an dem Planeten war.
local MOTHER_TRIGGER = {gleba = {tech = "planet-discovery-gleba", planet = "gleba"},
  prime = {tech = "planet-discovery-aquilo", planet = "aquilo"}}
local function mother_reveal_tick()
  for _, f in pairs(forces()) do
    note_visits(f)
    sites.ground_only(f)  -- merkt sich das erste Schiff
    local visited = visited_of(f)
    for m, trig in pairs(MOTHER_TRIGGER) do
      if not visited[trig.planet] and #f.get_space_platforms(trig.planet) > 0 then visited[trig.planet] = true end
      local tech = f.technologies[trig.tech]
      if tech and tech.researched and (visited[trig.planet] or not script.active_mods["nomad"])
        and not f.is_space_location_unlocked(sites.location(m)) then
        sites.reveal(f, m)
      end
    end
  end
end

function sites.colony_tick()
  if game.tick % 1800 < 300 then mother_reveal_tick() end
  colonize_tick()
  mission_tick()
  cleanup_tick()
  for parent, site in pairs(data()) do
    if site.destroyed and not sites.is_mother(parent) then recycle(parent, site) end
  end
  local st = colony_state()
  st.next_scan = st.next_scan or (game.tick + config.COLONY.scan_every)
  if game.tick >= st.next_scan then
    st.next_scan = game.tick + config.COLONY.scan_every
    scan_tick()
  end
end

-- Test: Kolonie sofort gründen lassen (Kolonieschiff überspringen).
function sites.found_colony(parent, mother) return found(parent, mother or "gleba") ~= nil end
function sites.colony_status()
  local st = colony_state()
  local out = {mothers = {}, ships = {}}
  for m, ms in pairs(st.mothers) do out.mothers[m] = math.max(0, ms.next_at - game.tick) end
  for _, cs in pairs(st.ships) do out.ships[#out.ships + 1] = {parent = cs.parent, rest = cs.land_at - game.tick} end
  return out
end

-- Bodeneinsatz beendet, aber noch Truppen unten: Platz trotzdem räumen (Knopf; die Truppen gehen verloren)
function sites.clear_ground(parent, force)
  local site = data()[parent]
  if not (site and site.ground_op and finished(site)) then return "none" end
  site.ground_clear = true
  return sites.wipe(parent, force)
end

-- Station dieses Orts noch da?
function sites.station_alive(parent)
  local site = data()[parent]
  return site and site.station and site.station.valid or false
end

-- Zum Test: Stand eines Orts.
function sites.status(parent)
  local site = data()[parent]
  if not site then return nil end
  return {
    station = site.station and site.station.valid or false,
    base = site.surface and site.surface.valid and
      (site.foe and erm.left(site) or site.surface.count_entities_filtered{force = config.FORCE}) or 0,
    base_kind = site.base_kind,
    mission = site.base_kind and config.SHIPS[site.base_kind] and config.SHIPS[site.base_kind].mission
      and site.base_kind or nil,
    vehicles = site.vehicles,
    progress = missions.status(site),
    no_land = site.land_near or site.no_land,
    destroyed = site.destroyed or false,
    growth = growth.status(site),
    no_ships = site.no_ships,
    role = sites.is_mother(parent) and "mother" or site.role or "colony",
    founded_at = site.founded_at,
    tier = site.tier,
    base_at = site.base_at,
    surface = site.surface,
    chain = site.chain,
    wipe = site.wipe,
    wiped = site.wiped,
    swarm_at = site.swarm_at,
    -- Herkunft (User 2026-12-06 „Missionen und Aufträge dasselbe“): job = Auftrag eines Zivilschiffs, outpost =
    -- selbst angefordert, sonst Hive-Signal (von selbst)
    ground = site.ground_op and (site.ground or {}) or nil,  -- Bodeneinsatz: Belohnung, Force (scripts/ground-ops.lua)
    origin = site.origin or (site.outpost and "outpost") or (site.extra_loot and "job") or "signal",
    job = site.job,
  }
end

-- Vulkanus-Würmer („Zerstörer“) von Hive-Orten entfernen (User, 2026-12-03: „der erste leichte Außenposten ist
-- umwühlt von Zerstörern“). Die Kopien der Planeten hatten die Revier-Einstellungen (territory_settings) noch;
-- neue Oberflächen haben sie nicht mehr (prototypes/hive-planets.lua), bestehende werden hier bereinigt.
function sites.clear_demolishers(surface)
  if not (surface and surface.valid) then return 0 end
  local n = 0
  pcall(function()
    local mgs = surface.map_gen_settings
    if mgs.territory_settings then
      mgs.territory_settings = nil
      surface.map_gen_settings = mgs
    end
  end)
  pcall(function()
    for _, t in pairs(surface.get_territories()) do
      for _, u in pairs(t.get_segmented_units()) do if u.valid then u.destroy() n = n + 1 end end
      t.destroy()
    end
    for _, u in pairs(surface.get_segmented_units()) do
      if u.valid and u.force.name ~= config.FORCE then u.destroy() n = n + 1 end
    end
  end)
  return n
end

-- Würmer wieder erlaubt, sobald eine Force mit dem Planeten Aquilo erreicht hat (User, 2026-12-03: „Außenposten
-- nach Aquilo dürfen wieder Würmer haben“): Fortschritt ≥ config.SLOT_WORMS_TIER (7 = Kryo-Wissenschaft). Dann
-- bekommt ein neu angelegter Platz die Revier-Einstellungen seines Planeten zurück (nur Vulkanus hat welche).
function sites.maybe_worms(parent, surface)
  if not sites.planet_of(parent) or sites.is_mother(parent) then return end
  local seeing = {}
  for _, f in pairs(forces()) do
    if f.is_space_location_unlocked(sites.planet_of(parent)) then seeing[#seeing + 1] = f end
  end
  if progress.max(seeing) < config.SLOT_WORMS_TIER then return end
  pcall(function()
    local proto = prototypes.space_location[sites.planet_of(parent)]
    local ts = proto and proto.map_gen_settings and proto.map_gen_settings.territory_settings
    if not ts then return end
    local mgs = surface.map_gen_settings
    mgs.territory_settings = ts
    surface.map_gen_settings = mgs
  end)
end

function sites.clear_all_demolishers()
  for _, surface in pairs(game.surfaces) do
    if surface.name:match("^nh%-hive%-") then sites.clear_demolishers(surface) end
  end
end

-- Für das Missions-Fenster: alle Hive-Orte (Mütter und Plätze) mit Eintrag.
function sites.list()
  local out = {}
  for _, m in pairs(config.MOTHERS) do out[#out + 1] = m end
  for _, s in ipairs(config.SLOTS) do out[#out + 1] = s end
  return out
end

-- Gesichtete Kolonieschiffe einer Force: {parent, rest_ticks}.
function sites.spotted_ships(force)
  local out = {}
  for _, cs in pairs((storage.nh_colony or {}).ships or {}) do
    if cs.told and cs.told[force.index] then out[#out + 1] = {parent = cs.parent, rest = cs.land_at - game.tick} end
  end
  return out
end

-- Nächstes Hive-Signal (Ticks bis dahin) und offene Missionen, für das Fenster.
function sites.mission_overview()
  local st = colony_state()
  local open = 0
  for _, m in pairs(config.SLOTS) do
    local s = data()[m]
    if running_mission(s) and not s.outpost then
      for _, f in pairs(forces()) do
        if f.is_space_location_unlocked(sites.location(m)) then open = open + 1 break end
      end
    end
  end
  return {open = open, max = config.MISSION.max_open,
    next_in = (#sites.mothers() > 0 and next(st.mothers) ~= nil and st.mission_at) and math.max(0, st.mission_at - game.tick) or nil}
end

-- Test: aktuelle Phase einer Mission sofort als erfüllt markieren (Ziele erledigt, Basis gilt bei "base" als zerstört).
-- Test: Zwischenfall `kind` (reinforce/escape/fuse/prisoners/blitz) zur laufenden Mission auf `parent`.
function sites.debug_mission_event(parent, kind)
  local ev, err = mevents.add(parent, data()[parent], kind)
  return ev and {kind = ev.kind, phase = ev.phase, minutes = ev.minutes} or err
end

function sites.debug_finish_phase(parent)
  local site = data()[parent]
  local m = site and site.mission
  if not m or m.done then return false end
  for _, o in ipairs(m.state[m.phase] or {}) do o.done = true end
  for _, obj in ipairs(missions.phases(m)[m.phase] or {}) do
    if obj.k == "base" and site.surface and site.surface.valid then
      for _, e in pairs(site.surface.find_entities_filtered{force = site.foe or config.FORCE}) do
        if e.valid and e.type ~= "unit" and not e.name:find("^nh%-town") and e.name ~= "market" then e.destroy() end  -- Häuser bleiben (Befreiung)
      end
    end
  end
  missions.tick(parent, site)
  return true
end

missions.sites = sites
return sites
