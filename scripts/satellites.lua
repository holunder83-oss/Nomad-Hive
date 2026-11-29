-- Aufklärungssatelliten (prototypes/satellite.lua): Eine Satelliten-Startrampe auf einer Plattform, die an einem
-- Planeten hält, setzt einen Satelliten aus (einer je Force und Ort). Er gibt dauerhafte Live-Sicht (verstecktes
-- Radar auf der Oberfläche), ortet nach config.SAT_SCAN den Hive dieses Planeten und meldet Hive-Schiffe im System.
-- Nach config.SAT_LIFE fällt er aus (Warnung vorher). Über einem Hive-Ort mit lebender Station wird er abgeschossen.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local sites = require("scripts.hive-sites")

local sats = {}

local LAUNCHER, ITEM, EYE = "nh-satellite-launcher", "nh-recon-satellite", "nh-satellite-eye"

local function data()
  storage.nh_sats = storage.nh_sats or {}
  return storage.nh_sats
end

local function key(force, location) return force.index .. "|" .. location end

local function loc_name(location) return {"space-location-name." .. location} end

-- Lebender Satellit der Force an diesem Ort?
function sats.get(force, location)
  local s = data()[key(force, location)]
  return s
end

local function deploy(force, platform, location)
  local planet = game.planets[location]
  if not planet then return false end
  local surface = planet.surface or planet.create_surface()
  local parent = sites.parent_of(location)
  -- Auge: auf Planeten bei (0, 0), über einem Hive-Ort neben der Sperrzone (sonst schießt die Basis darauf).
  local pos = {x = 0, y = 0}
  local site = parent and sites.get(parent)
  if site and site.base_at then pos = {x = site.base_at.x + (site.no_land or 60) + 20, y = site.base_at.y} end
  -- Das Radar deckt nur erzeugte Chunks auf: ganzen Bereich erzeugen lassen (im Hintergrund).
  surface.request_to_generate_chunks(pos, config.SAT_RADIUS_CHUNKS)
  local eye = surface.create_entity{name = EYE, position = pos, force = force}
  if not eye then return false end
  eye.destructible = false
  local s = {
    force = force.index, location = location, eye = eye, launched = game.tick,
    ends_at = game.tick + config.SAT_LIFE,
    scan_at = not parent and game.tick + config.ticks(config.SAT_SCAN) or nil,
    shoot_at = parent and sites.station_alive(parent) and game.tick + config.SAT_SHOT_DOWN or nil
  }
  data()[key(force, location)] = s
  force.print({"nomad-hive.sat-launched", platform.name, loc_name(location)})
  if s.shoot_at then force.print({"nomad-hive.sat-in-danger", loc_name(location), tostring(config.SAT_SHOT_DOWN / 3600)}) end
  return true
end

local function lose(k, s, message)
  data()[k] = nil
  if s.eye and s.eye.valid then s.eye.destroy() end
  local force = game.forces[s.force]
  if force and message then
    force.print({message, loc_name(s.location)})
    force.play_sound{path = "utility/alert_destroyed"}
  end
end

-- Alle 5 s: Startrampen aussetzen lassen, Scan, Abschuss, Verschleiß.
function sats.tick()
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) then
      for _, platform in pairs(force.platforms) do
        local location = platform.valid and platform.space_location and platform.space_location.name
        if location and game.planets[location] and not data()[key(force, location)] then
          for _, launcher in pairs(platform.surface.find_entities_filtered{name = LAUNCHER, force = force}) do
            local inv = launcher.get_inventory(defines.inventory.chest)
            if inv and inv.get_item_count(ITEM) > 0 and deploy(force, platform, location) then
              inv.remove{name = ITEM, count = 1}
              break
            end
          end
        end
      end
    end
  end

  for k, s in pairs(data()) do
    local force = game.forces[s.force]
    if not (force and s.eye and s.eye.valid) then
      lose(k, s, nil)
    elseif s.shoot_at and game.tick >= s.shoot_at then
      local parent = sites.parent_of(s.location)
      if parent and sites.station_alive(parent) then
        lose(k, s, "nomad-hive.sat-shot-down")
      else
        s.shoot_at = nil
      end
    elseif game.tick >= s.ends_at then
      lose(k, s, "nomad-hive.sat-failed")
    else
      if not s.warned and game.tick >= s.ends_at - config.SAT_WARN then
        s.warned = true
        force.print({"nomad-hive.sat-failing", loc_name(s.location), tostring(math.ceil(config.SAT_WARN / 3600))})
      end
      if s.scan_at and game.tick >= s.scan_at then
        s.scan_at = nil
        if not sites.reveal(force, s.location) then
          local site = sites.get(s.location)
          if not (prototypes.space_location[sites.location(s.location)]) then
            force.print({"nomad-hive.sat-no-hive", loc_name(s.location)})
          elseif site and site.destroyed then
            force.print({"nomad-hive.sat-hive-destroyed", loc_name(s.location)})
          end
        end
      end
    end
  end
end

-- Für das Kampf-Fenster: Satelliten der Force mit Ort, Restzeit (Stunden) und Hive-Schiffen am Ort.
function sats.report(force)
  local list = {}
  for _, s in pairs(data()) do
    if s.force == force.index and s.eye and s.eye.valid then
      local hive_ships = {}
      for _, entry in pairs(ships.data()) do
        local p = entry.platform
        if p and p.valid and p.space_location and p.space_location.name == s.location then
          hive_ships[#hive_ships + 1] = p.name
        end
      end
      list[#list + 1] = {location = s.location, hours = math.max(0, (s.ends_at - game.tick) / 216000),
        scanning = s.scan_at ~= nil, ships = hive_ships, danger = s.shoot_at ~= nil}
    end
  end
  table.sort(list, function(a, b) return a.location < b.location end)
  return list
end

-- Zum Test.
function sats.status(force)
  local out = {}
  for _, s in pairs(data()) do
    if s.force == force.index then out[s.location] = {valid = s.eye and s.eye.valid, scan = s.scan_at, shoot = s.shoot_at} end
  end
  return out
end

return sats
