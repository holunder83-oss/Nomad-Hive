-- Aufklärungssatelliten (prototypes/satellite.lua): Eine Satelliten-Startrampe auf einer Plattform, die an einem
-- Planeten hält, setzt einen Satelliten aus (einer je Force und Ort). Er gibt dauerhafte Live-Sicht (verstecktes
-- Radar auf der Oberfläche), ortet nach config.SAT_SCAN den Hive dieses Planeten und meldet Hive-Schiffe im System.
-- Nach config.SAT_LIFE fällt er aus (Warnung vorher). Über einem Hive-Ort mit lebender Station wird er abgeschossen.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local sites = require("scripts.hive-sites")

local sats = {}

-- Lebensdauer eines Satelliten der Force: Grundwert + je erforschter Stufe „Satelliten-Lebensdauer“ (1–4).
function sats.life(force)
  local life = config.SAT_LIFE
  for level = 1, 4 do
    local t = force.technologies["nh-sat-life-" .. level]
    if t and t.researched then life = life + config.SAT_LIFE_STEP end
  end
  return life
end

local LAUNCHER, ITEM = "nh-satellite-launcher", "nh-recon-satellite"
local TOOL = "nh-satellite-control"

-- Stufe einer Forschungsreihe (0 = nichts erforscht).
local function level(force, name, max)
  local l = 0
  for i = 1, max do
    local t = force.technologies[name .. "-" .. i]
    if t and t.researched then l = i end
  end
  return l
end

-- Auge passend zu den Forschungen der Force.
local function eye_name(force)
  return "nh-satellite-eye-" .. (1 + level(force, "nh-sat-optics", 3)) .. "-" .. (1 + level(force, "nh-sat-scan", 2))
end
local function speed(force) return config.SAT_SPEED[1 + level(force, "nh-sat-drive", 3)] end
function sats.signal_bonus(force) return level(force, "nh-sat-signal", 2) * config.SAT_SIGNAL_BONUS end

local function data()
  storage.nh_sats = storage.nh_sats or {}
  return storage.nh_sats
end

local function key(force, location) return force.index .. "|" .. location end

local function loc_name(location) return config.loc_name(location) end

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
  -- Auge: auf Planeten bei (0, 0), über einem Hive-Ort genau über der Basis (unzerstörbar, kein militärisches Ziel).
  local pos = {x = 0, y = 0}
  local site = parent and sites.get(parent)
  if site and site.base_at then pos = {x = site.base_at.x, y = site.base_at.y} end
  surface.request_to_generate_chunks(pos, 4)
  local eye = surface.create_entity{name = eye_name(force), position = pos, force = force}
  if not eye then return false end
  eye.destructible = false
  local s = {
    force = force.index, location = location, eye = eye, launched = game.tick,
    ends_at = game.tick + sats.life(force),
    scan_at = not parent and game.tick + config.ticks(config.SAT_SCAN) or nil,
    shoot_at = parent and sites.station_alive(parent) and game.tick + config.SAT_SHOT_DOWN or nil
  }
  data()[key(force, location)] = s
  -- Sofort aufdecken (das Radar allein deckt nur fertig erzeugte Chunks und erst nach und nach auf).
  force.chart(surface, {{pos.x - 160, pos.y - 160}, {pos.x + 160, pos.y + 160}})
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

-- Auge an eine neue Stelle setzen (neu erzeugen; Radare lassen sich nicht zuverlässig teleportieren).
local function place_eye(s, pos, name)
  local old = s.eye
  local surface = old.surface
  local force = old.force
  surface.request_to_generate_chunks(pos, 2)
  local eye = surface.create_entity{name = name or old.name, position = pos, force = force}
  if not eye then return false end
  eye.destructible = false
  old.destroy()
  s.eye = eye
  return true
end

-- Jede Sekunde: gesteuerte Satelliten fliegen ein Stück zum Ziel (Antrieb-Forschung = schneller).
function sats.move()
  for _, s in pairs(data()) do
    if s.dest and s.eye and s.eye.valid then
      local p = s.eye.position
      local dx, dy = s.dest.x - p.x, s.dest.y - p.y
      local d = math.sqrt(dx * dx + dy * dy)
      local step = speed(s.eye.force)
      if d <= step then
        place_eye(s, s.dest)
        s.dest = nil
      else
        place_eye(s, {x = p.x + dx / d * step, y = p.y + dy / d * step})
      end
    end
  end
end

-- Steuer-Werkzeug: Klick/Ziehen auf der Karte → der Satellit über diesem Planeten fliegt dorthin.
function sats.on_selected(event)
  if event.item ~= TOOL then return false end
  local player = game.get_player(event.player_index)
  local surface = event.surface
  local planet = surface and surface.planet and surface.planet.name or (surface and surface.name)
  local s = player and planet and data()[key(player.force, planet)]
  if not (s and s.eye and s.eye.valid) then
    if player then player.print({"nomad-hive.sat-no-satellite"}) end
    return true
  end
  local a = event.area
  s.dest = {x = (a.left_top.x + a.right_bottom.x) / 2, y = (a.left_top.y + a.right_bottom.y) / 2}
  player.print({"nomad-hive.sat-moving", loc_name(s.location),
    string.format("%d, %d", math.floor(s.dest.x), math.floor(s.dest.y))})
  return true
end

-- Knopf im Kampf-Fenster: Fernansicht über dem Satelliten, Steuer-Werkzeug in die Hand.
function sats.take_control(player, location)
  local s = data()[key(player.force, location)]
  if not (s and s.eye and s.eye.valid) then return end
  player.set_controller{type = defines.controllers.remote, surface = s.eye.surface, position = s.eye.position}
  player.clear_cursor()
  if player.cursor_stack then player.cursor_stack.set_stack{name = TOOL} end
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
    -- Forschung „Satelliten-Lebensdauer“ wirkt auch auf Satelliten, die schon oben sind.
    if force and s.launched then
      local ends = s.launched + sats.life(force)
      if ends > s.ends_at then
        s.ends_at = ends
        if game.tick < ends - config.SAT_WARN then s.warned = nil end
      end
    end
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
      local want = eye_name(force)
      if s.eye.name ~= want then place_eye(s, s.eye.position, want) end
      -- Live-Radius aus der Optik-Stufe im Namen (nh-satellite-eye-<optik>-<scan>, prototypes/satellite.lua).
      local optic = tonumber(s.eye.name:match("^nh%-satellite%-eye%-(%d)")) or 1
      local live = 32 * ({3, 4, 6, 8})[optic] + 16
      local p = s.eye.position
      s.eye.surface.request_to_generate_chunks(p, math.ceil(live / 32))
      force.chart(s.eye.surface, {{p.x - live, p.y - live}, {p.x + live, p.y + live}})
      if not s.warned and game.tick >= s.ends_at - config.SAT_WARN then
        s.warned = true
        force.print({"nomad-hive.sat-failing", loc_name(s.location), tostring(math.ceil(config.SAT_WARN / 3600))})
      end
      if s.scan_at and game.tick >= s.scan_at then
        s.scan_at = nil
        if sites.reveal_planet(force, s.location) == 0 then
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
        if p and p.valid and not entry.trader and p.space_location and p.space_location.name == s.location then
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
