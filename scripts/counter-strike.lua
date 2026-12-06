-- Zerstörtrupp gegen Fernbeschuss (User, 2026-12-04: „Wenn ein Spieler ein Artillerie-Schiff macht und Long-Range-
-- Artillerie, soll vom Außenposten oder Hive ein Zerstörtrupp spawnen (Flugzeug und alles), um den Angreifer
-- anzugreifen“). Ein Hive-Gebäude wird von Artillerie oder aus mehr als COUNTER.min_range Feldern getroffen → aus der
-- nächsten Hive-Basis (Hive-Ort) bzw. dem Vorposten (Invasion) auf dieser Oberfläche startet ein Trupp aus Flugzeugen,
-- Fahrzeugen, Soldaten und Drohnen gegen den Schützen. Je Oberfläche höchstens alle COUNTER.cooldown.
local config = require("scripts.config")
local troops = require("scripts.hive-troops")
local veh = require("scripts.hive-vehicles")
local sites = require("scripts.hive-sites")

local counter = {}

local ARTILLERY = {["artillery-turret"] = true, ["artillery-wagon"] = true}

local function state()
  storage.nh_counter = storage.nh_counter or {}
  return storage.nh_counter
end

-- Woher kommt der Trupp? Hive-Ort: Basis-Mitte; sonst der nächste Invasions-Vorposten. Gibt Position, Stärke.
local function origin(surface, near)
  local parent = surface.name:match("^nh%-hive%-(.+)$")
  if parent then
    local site = sites.get(parent)
    if site and site.base_at and not site.destroyed then return site.base_at, sites.bonus(parent) end
  end
  local best, bd
  for _, o in pairs(storage.nh_outposts or {}) do
    if o.surface == surface and o.landed and o.at then
      local dx, dy = o.at.x - near.x, o.at.y - near.y
      local d = dx * dx + dy * dy
      if not bd or d < bd then best, bd = o, d end
    end
  end
  if best then return best.at, 1 end
end

local function spawn_unit(surface, name, pos)
  local p = surface.find_non_colliding_position(name, pos, 30, 1)
  return p and surface.create_entity{name = name, position = p, force = config.FORCE}
end

-- Trupp losschicken: jeder für sich (Flugzeuge sind schneller als Soldaten), erst zum Schützen, ihn angreifen,
-- dann alles in der Umgebung.
local function send(units, shooter)
  local tp = shooter.position
  for _, u in pairs(units) do
    if u.valid and u.commandable then
      local cmds = {
        {type = defines.command.go_to_location, destination = tp, radius = 12, distraction = defines.distraction.by_enemy},
        {type = defines.command.attack, target = shooter, distraction = defines.distraction.by_enemy},
        {type = defines.command.attack_area, destination = tp, radius = 30, distraction = defines.distraction.by_enemy},
      }
      pcall(function()
        u.commandable.set_command{type = defines.command.compound, structure_type = defines.compound_command.return_last,
          commands = cmds}
      end)
    end
  end
end

-- Trupp für einen Schützen aufstellen. Gibt die Zahl der Einheiten zurück (0 = kein Ursprung).
function counter.strike(surface, shooter, hit_pos)
  local from, bonus = origin(surface, hit_pos)
  if not from then return 0 end
  local C = config.COUNTER
  -- Einstellung „Stärke der Hive“ (nh-strength) gilt mit
  bonus = math.min(C.max_bonus, math.max(0, bonus + (config.opt("strength") or 0)))
  local units = {}
  local function add(e) if e and e.valid then units[#units + 1] = e end end
  for _ = 1, C.aircraft + math.floor(bonus / 2) * C.aircraft_per_two_tiers do
    local v = veh.pick_air(bonus)
    if v then add((veh.spawn(surface, from, v))) end
  end
  for _ = 1, C.vehicles + bonus * C.vehicles_per_tier do
    local e, is_unit = veh.spawn(surface, from, veh.pick(bonus))
    if is_unit then add(e) end
  end
  for _ = 1, C.soldiers + bonus * C.soldiers_per_tier do add(spawn_unit(surface, troops.pick(nil, "soldier"), from)) end
  for _ = 1, C.drones + bonus * C.drones_per_tier do add(spawn_unit(surface, troops.pick(nil, "drone"), from)) end
  send(units, shooter)
  -- 5 min lang nicht von der Bodenabwehr (sites.defend) in deren Welle holen lassen
  storage.nh_counter_units = storage.nh_counter_units or {}
  local until_ = game.tick + 5 * 3600
  for id, t in pairs(storage.nh_counter_units) do if t < game.tick then storage.nh_counter_units[id] = nil end end
  for _, u in pairs(units) do storage.nh_counter_units[u.unit_number] = until_ end
  local f = shooter.force
  if f and f.valid then
    config.tell(f, {"nomad-hive.counter-strike", #units, string.format("[gps=%d,%d,%s]", shooter.position.x,
      shooter.position.y, surface.name)})
    f.play_sound{path = "utility/alert_destroyed"}
  end
  return #units
end

-- Aus on_entity_damaged (control.lua). Schnell raus, wenn es kein Fernbeschuss auf die Hive ist.
function counter.on_damaged(event)
  local cause = event.cause
  if not (cause and cause.valid) then return end
  local ent = event.entity
  if not (ent.valid and ent.force.name == config.FORCE) or cause.force.name == config.FORCE then return end
  local far = ARTILLERY[cause.type]
  if not far then
    local dx, dy = cause.position.x - ent.position.x, cause.position.y - ent.position.y
    far = dx * dx + dy * dy > config.COUNTER.min_range ^ 2
  end
  if not far then return end
  local surface = ent.surface
  local s = state()
  local at = s[surface.index]
  if at and game.tick < at then return end
  s[surface.index] = game.tick + config.COUNTER.cooldown
  counter.strike(surface, cause, ent.position)
end

return counter
