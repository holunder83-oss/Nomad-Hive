-- Hive-Orte (nh-hive-<planet>): oben eine Wachstation (Hive-Plattform, greift Ankömmlinge an, bleibt bis besiegt),
-- unten die Hive-Basis auf dem Boden (Produktionsort). Aufbau aus config.SITES.
-- Aufgedeckt: Nauvis-Hive nach dem ersten gewonnenen Weltraumkampf, die anderen per Aufklärungssatellit.
-- Zerstört ist zerstört: Basis ohne Geschütze und Spawner = zerstört, Beute, und sobald niemand der Force mehr
-- dort ist, verschwindet der Ort von der Sternenkarte.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local veh = require("scripts.hive-vehicles")
local growth = require("scripts.hive-growth")

local sites = {}

local function data()
  storage.nh_sites = storage.nh_sites or {}
  return storage.nh_sites
end

function sites.get(parent) return data()[parent] end
function sites.location(parent) return "nh-hive-" .. parent end
function sites.parent_of(location) return location and location:match("^nh%-hive%-(.+)$") end

-- Erste vorhandene Schiffsart aus einer Liste (oder ein einzelner Name).
local function pick(list)
  if type(list) == "string" then list = {list} end
  for _, kind in pairs(list or {}) do
    if config.SHIPS[kind] then return kind end
  end
end

local function def_of(parent)
  return config.SITES[parent] or config.SITES.default
end

local function build_station(parent, site)
  if site.station_spawned then return end  -- besiegt ist besiegt, nicht neu bauen
  local kind = pick(def_of(parent).station)
  if not kind then log("[nomad-hive] Hive-Station: keine Art für " .. parent) return end
  site.station = ships.spawn(kind, sites.location(parent), nil,
    {station = true, name = "Hive-Station " .. parent, loot = config.STATION_LOOT})
  site.station_spawned = site.station ~= nil
end

local function build_base(parent, site)
  if site.base_built then return end
  local planet = game.planets[sites.location(parent)]
  if not planet then return end
  local kind = pick(def_of(parent).base)
  local def = kind and config.SHIPS[kind]
  if not def then log("[nomad-hive] Hive-Basis: keine Art für " .. parent) return end
  local surface = planet.surface or planet.create_surface()
  local at = def_of(parent).base_position or {x = 0, y = 0}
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
  ships.build(surface, def, at)
  -- Kasernen im Ring um die Basis (Soldaten und Drohnen gegen Landungen): 2 + tier_bonus.
  local bonus = def_of(parent).tier_bonus or 0
  local count = 2 + bonus
  local ring = clear - 6
  for i = 1, count do
    local a = (i - 0.5) / count * 2 * math.pi
    local pos = surface.find_non_colliding_position("nh-barracks", {at.x + math.cos(a) * ring, at.y + math.sin(a) * ring}, 12, 1)
    if pos then surface.create_entity{name = "nh-barracks", position = pos, force = config.FORCE} end
  end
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
  for k = 1, vcfg.garrison + bonus do
    local a = (k + 0.25) / (vcfg.garrison + bonus) * 2 * math.pi
    veh.spawn(surface, {x = at.x + math.cos(a) * (ring + 8), y = at.y + math.sin(a) * (ring + 8)}, veh.pick(bonus),
      at, site.no_land + config.DEFENCE.watch)
  end
  site.zone = rendering.draw_circle{surface = surface, target = at, radius = site.no_land,
    color = {r = 0.8, g = 0.1, b = 0.1, a = 0.6}, width = 6, filled = false, draw_on_ground = true}
  growth.init(surface, site, bonus)
end

-- Hive-Ort aufbauen. Mehrfach aufrufbar, baut nur, was fehlt.
function sites.ensure(parent)
  if not game.planets[sites.location(parent)] then return end
  local site = data()[parent] or {}
  data()[parent] = site
  if site.destroyed then return end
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
  if force.is_space_location_unlocked(location) then return false end
  force.unlock_space_location(location)
  sites.ensure(parent)
  force.print({"nomad-hive.hive-revealed", {"space-location-name." .. location}})
  force.play_sound{path = "utility/new_objective"}
  return true
end

-- Erster gewonnener Weltraumkampf deckt den Nauvis-Hive auf.
function sites.on_won(force)
  if not ships.is_target_force(force) then return end
  storage.nh_first_win = storage.nh_first_win or {}
  if storage.nh_first_win[force.index] then return end
  storage.nh_first_win[force.index] = true
  sites.reveal(force, "nauvis")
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
          if d < radius then
            if d < 1 then dx, dy, d = 1, 0, 1 end
            local scale = (radius + 4) / d
            local new = {x = at.x + dx * scale, y = at.y + dy * scale}
            local set_ok = pcall(remote.call, "thud", "set_landing_site", p, new)
            if set_ok then force.print({"nomad-hive.hive-no-land", p.name, {"space-location-name." .. location}}) end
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
  local surface = site.surface
  if not (surface and surface.valid) then return end
  local left = surface.count_entities_filtered{type = DEFENDER_TYPES, force = config.FORCE}
    + surface.count_entities_filtered{name = {"nh-barracks", "nh-hangar"}, force = config.FORCE}
  if left > 0 then return end
  site.destroyed = true
  site.lock_pending = true
  growth.shutdown(surface)
  if site.zone and site.zone.valid then site.zone.destroy() end
  for _, item in pairs(config.BASE_LOOT) do
    surface.spill_item_stack{position = site.base_at, stack = item, enable_looted = true, allow_belts = false}
  end
  local location = sites.location(parent)
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) then
      force.print({"nomad-hive.hive-destroyed", {"space-location-name." .. location}})
      force.play_sound{path = "utility/game_won"}
    end
  end
  if parent == "prime" then sites.victory() end
end

-- Haupt-Hive zerstört: Sieg (weiterspielen geht).
function sites.victory()
  if storage.nh_victory then return end
  storage.nh_victory = true
  game.print({"nomad-hive.hive-victory"})
  game.set_win_ending_info{title = {"nomad-hive.victory-title"}, message = {"nomad-hive.victory-message"}}
  game.set_game_state{game_finished = true, player_won = true, can_continue = true}
end

-- Entdeckung von Aquilo deckt den Haupt-Hive auf.
function sites.on_research_finished(event)
  local tech = event.research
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
      if busy then
        open = true
      else
        force.lock_space_location(location)
        force.print({"nomad-hive.hive-gone", {"space-location-name." .. location}})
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
  local surface, at = site.surface, site.base_at
  local cfg = config.DEFENCE
  local watch = (site.no_land or 60) + cfg.watch
  local area = {{at.x - watch, at.y - watch}, {at.x + watch, at.y + watch}}
  local target, best
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) then
      for _, e in pairs(surface.find_entities_filtered{area = area, force = force}) do
        if e.valid and e.prototype.is_military_target ~= false and e.type ~= "electric-pole" then
          local dx, dy = e.position.x - at.x, e.position.y - at.y
          local d = dx * dx + dy * dy
          if not best or d < best then target, best = e, d end
        end
      end
    end
  end
  if not target then site.alerted = nil return end
  if not site.alerted then
    site.alerted = true
    target.force.print({"nomad-hive.hive-defends", {"space-location-name." .. sites.location(parent)}})
    target.force.play_sound{path = "utility/alert_destroyed"}
  end
  if site.next_wave and game.tick < site.next_wave then return end
  local bonus = def_of(parent).tier_bonus or 0
  site.next_wave = game.tick + math.floor(cfg.every * (1 - 0.1 * bonus))
  -- Neue Einheiten aus den Kasernen.
  local close = math.sqrt(best) < (site.no_land or 60) + cfg.close
  local extra = math.floor((cfg.wave + cfg.per_tier * bonus) * (close and 1.5 or 1))
  local barracks = surface.find_entities_filtered{name = "nh-barracks", force = config.FORCE}
  local alive = surface.count_entities_filtered{type = "unit", force = config.FORCE}
  extra = math.max(0, math.min(extra, cfg.max_units - alive))
  local units = {}
  if #barracks > 0 then
    for i = 1, extra do
      local b = barracks[(i - 1) % #barracks + 1]
      local name = (i % 3 == 0) and "nh-drone" or "nh-soldier"
      local pos = surface.find_non_colliding_position(name, b.position, 8, 0.5)
      local u = pos and surface.create_entity{name = name, position = pos, force = config.FORCE}
      if u then units[#units + 1] = u end
    end
  end
  -- Einheiten, die schon um die Basis stehen (aus den Kasernen von selbst), gehen mit.
  local home = (site.no_land or 60)
  for _, u in pairs(surface.find_entities_filtered{type = "unit", force = config.FORCE,
    area = {{at.x - home, at.y - home}, {at.x + home, at.y + home}}}) do
    units[#units + 1] = u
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

-- Alle 5 s: Landeplätze, Abwehr, Munition der Basis, Zerstörung, Sperren.
function sites.tick()
  for parent, site in pairs(data()) do
    guard_landing(parent, site)
    defend(parent, site)
    if site.surface and site.surface.valid then growth.tick(site.surface, site) end
    check_destroyed(parent, site)
    try_lock(parent, site)
    local surface = site.surface
    if surface and surface.valid and not site.destroyed then
      for _, t in pairs(surface.find_entities_filtered{type = "ammo-turret", force = config.FORCE}) do
        local categories = t.prototype.attack_parameters.ammo_categories
        local ammo = categories and config.HIVE_AMMO[categories[1]]
        if ammo and t.get_item_count(ammo) < 10 then t.insert{name = ammo, count = 10} end
      end
    end
  end
end

-- Lebt der Hive dieses Planeten noch (auch wenn noch nicht aufgedeckt)? Kaputt ist kaputt.
function sites.alive(parent)
  if not prototypes.space_location[sites.location(parent)] then return false end
  local site = data()[parent]
  return not (site and site.destroyed)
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
      site.surface.count_entities_filtered{force = config.FORCE} or 0,
    base_kind = site.base_kind,
    no_land = site.no_land,
    destroyed = site.destroyed or false,
    growth = growth.status(site)
  }
end

return sites
