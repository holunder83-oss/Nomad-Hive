-- Hive-Schiffe: eigene Plattformen der Hive-Force, gebaut aus Platzhalter-Aufbau oder Blaupause.

local config = require("scripts.config")

local ships = {}

local function hive()
  return game.forces[config.FORCE]
end

function ships.data()
  storage.hive_ships = storage.hive_ships or {}
  storage.first_seen = storage.first_seen or {}
  storage.start_fight = storage.start_fight or {}
  return storage.hive_ships
end

function ships.get(platform)
  return platform and platform.valid and ships.data()[platform.index]
end

ships.TURRET_TYPES = {"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret"}

-- Gegner der Hive: jede Force ausser Hive, Beissern und neutral (auch ohne Spieler, z. B. Team-Mods).
function ships.is_target_force(force)
  return force.valid and force.name ~= config.FORCE and force.name ~= "enemy" and force.name ~= "neutral"
end

-- Aufbau auf die Flaeche der Hive-Plattform setzen.
local function build(surface, def)
  local force = hive()
  local tiles, parts = {}, {}
  if def.blueprint then
    local inventory = game.create_inventory(1)
    local stack = inventory[1]
    stack.import_stack(def.blueprint)
    for _, t in pairs(stack.get_blueprint_tiles() or {}) do
      tiles[#tiles + 1] = {name = t.name, position = t.position}
    end
    for _, b in pairs(stack.get_blueprint_entities() or {}) do
      if b.name ~= "space-platform-hub" then parts[#parts + 1] = b end
    end
    inventory.destroy()
  else
    for u = def.tiles.u[1], def.tiles.u[2] - 1 do
      for v = def.tiles.v[1], def.tiles.v[2] - 1 do
        tiles[#tiles + 1] = {name = "space-platform-foundation", position = {u, v}}
      end
    end
    for _, list in pairs{def.turrets or {}, def.hangars or {}} do
      for _, p in pairs(list) do parts[#parts + 1] = {name = p.name, position = {p.u, p.v}} end
    end
  end
  surface.set_tiles(tiles, true, false, true, false)
  for _, p in pairs(parts) do
    pcall(surface.create_entity, {name = p.name, position = p.position, direction = p.direction,
      quality = p.quality, force = force, raise_built = false})
  end
  if def.blueprint then
    for _, h in pairs(def.hangars or {}) do
      local pos = surface.find_non_colliding_position(h.name, {0, 0}, 30, 1)
      if pos then surface.create_entity{name = h.name, position = pos, force = force} end
    end
  end
  -- Munition, damit man die Art im Geschuetz sieht (gefeuert wird per Skript, unbegrenzt).
  for _, t in pairs(surface.find_entities_filtered{type = "ammo-turret", force = force}) do
    local categories = t.prototype.attack_parameters.ammo_categories
    local ammo = categories and config.HIVE_AMMO[categories[1]]
    if ammo then t.insert{name = ammo, count = 10} end
  end
end

-- Hive-Schiff `kind` am Ort `location` erzeugen. `target_force`: wen es angreifen soll (Meldung).
function ships.spawn(kind, location, target_force)
  local def = config.SHIPS[kind]
  if not def then return end
  local force = hive()
  local planet = prototypes.space_location[location] and game.planets[location] and location or "nauvis"
  local platform = force.create_space_platform{name = "Hive " .. kind, planet = planet,
    starter_pack = "space-platform-starter-pack"}
  if not platform then return end
  platform.apply_starter_pack()
  platform.space_location = location
  platform.paused = true
  build(platform.surface, def)
  ships.data()[platform.index] = {
    platform = platform, kind = kind, attacker = def.attacker,
    ends_at = def.duration and game.tick + def.duration
  }
  -- Spieler sollen das Schiff in der Fernansicht sehen.
  for _, f in pairs(game.forces) do
    if #f.players > 0 then f.chart_all(platform.surface) end
  end
  if target_force then target_force.print({"nomad-hive.ship-arrived", platform.name, location}) end
  return platform
end

-- Hive-Schiff entfernen (besiegt oder abgezogen).
function ships.remove(platform)
  if not (platform and platform.valid) then return end
  ships.data()[platform.index] = nil
  local surface = platform.surface
  platform.destroy()
  -- Falls die Plattform noch steht (destroy wirkt verzoegert), Flaeche direkt loeschen.
  if platform.valid and surface and surface.valid then
    local ok, err = pcall(game.delete_surface, surface)
    if not ok then log("[nomad-hive] Hive-Schiff nicht geloescht: " .. tostring(err)) end
  end
end

-- Abgelaufene Angreifer ziehen ab (nur wenn nicht im Kampf, siehe combat).
function ships.expired(entry)
  return entry.ends_at and game.tick >= entry.ends_at
end

local function turret_count(platform)
  return platform.surface.count_entities_filtered{type = ships.TURRET_TYPES, force = platform.force}
end

-- Kleiner Kampf am Start: einmal pro Force, kurz nachdem ihr erstes bewaffnetes Schiff im Orbit steht.
function ships.check_start()
  ships.data()
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) and not storage.start_fight[force.index] then
      for _, platform in pairs(force.platforms) do
        if platform.valid and platform.hub and platform.space_location
          and turret_count(platform) >= config.START_MIN_TURRETS then
          local seen = storage.first_seen[platform.index]
          if not seen then
            storage.first_seen[platform.index] = game.tick
          elseif game.tick - seen >= config.START_DELAY then
            if ships.spawn("scout", platform.space_location.name, force) then
              storage.start_fight[force.index] = true
              break
            end
          end
        end
      end
    end
  end
end

return ships
