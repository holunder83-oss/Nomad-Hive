-- Eigene Truppen des Spielers (User, 2026-11-30). Stufe 1: Kaserne + Verteidigung daheim.
-- Die Kaserne (Assembler nh-ally-barracks) stellt Ausbildungs-Items her; jede Sekunde wird daraus die Einheit
-- neben der Kaserne. Einheiten bewachen ihre Kaserne: Hive-Feinde (alles Militaerische) und angreifende Beisser
-- (nur Einheiten, keine Nester) im Umkreis `guard` werden angegriffen, danach geht es heim.
local config = require("scripts.config")

local allies = {}

local UNIT_OF = {["nh-ally-soldier"] = "nh-ally-soldier", ["nh-ally-drone"] = "nh-ally-drone"}
local HIVE_TYPES = {"unit", "unit-spawner", "turret", "ammo-turret", "electric-turret", "fluid-turret", "car",
  "spider-vehicle", "artillery-turret", "electric-energy-interface"}
local BITER_TYPES = {"unit"}

local function cfg() return config.ALLIES end

local function state()
  storage.nh_allies = storage.nh_allies or {}
  local s = storage.nh_allies
  s.barracks = s.barracks or {}   -- unit_number -> {entity, units = {[unit_number] = true}}
  s.units = s.units or {}         -- unit_number -> {entity, home = position, barracks = unit_number}
  return s
end

local function count_force(s, force)
  local n = 0
  for _, u in pairs(s.units) do
    if u.entity.valid and u.entity.force == force then n = n + 1 end
  end
  return n
end

-- Kasernen auf allen Boden-Oberflaechen finden (keine Ereignisse noetig, auch fuer Blaupausen/Drohnenbau).
local function rescan(s)
  for _, surface in pairs(game.surfaces) do
    if not surface.platform then
      for _, b in pairs(surface.find_entities_filtered{name = "nh-ally-barracks"}) do
        if not s.barracks[b.unit_number] then s.barracks[b.unit_number] = {entity = b, units = {}} end
      end
    end
  end
  for id, b in pairs(s.barracks) do
    if not b.entity.valid then s.barracks[id] = nil end
  end
  for id, u in pairs(s.units) do
    if not u.entity.valid then
      if u.barracks and s.barracks[u.barracks] then s.barracks[u.barracks].units[id] = nil end
      s.units[id] = nil
    end
  end
end

-- Fertige Ausbildungs-Items der Kaserne zu Einheiten machen (solange Platz im Kontingent ist).
local function release(s, id, b)
  local e = b.entity
  local out = e.get_output_inventory()
  if not out or out.is_empty() then return end
  local c = cfg()
  for item, unit in pairs(UNIT_OF) do
    local have = out.get_item_count(item)
    while have > 0 do
      if table_size(b.units) >= c.per_barracks or count_force(s, e.force) >= c.per_force then return end
      local spot = {e.position.x, e.position.y + 3}
      local pos = e.surface.find_non_colliding_position(unit, spot, 10, 0.5)
      if not pos then return end
      local ent = e.surface.create_entity{name = unit, position = pos, force = e.force}
      if not ent then return end
      out.remove{name = item, count = 1}
      have = have - 1
      s.units[ent.unit_number] = {entity = ent, home = spot, barracks = id}
      b.units[ent.unit_number] = true
    end
  end
end

local function dist2(a, b)
  local dx, dy = a.x - b.x, a.y - b.y
  return dx * dx + dy * dy
end

-- Naechste Bedrohung um `pos` (User: „Truppen greifen immer zuerst Truppen an“): erst Einheiten und Fahrzeuge
-- der Hive oder angreifende Beisser, erst wenn keine da sind Hive-Gebaeude (Geschuetze, Kasernen ...).
local TROOP_TYPES = {"unit", "car", "spider-vehicle"}
local function threat_near(surface, force, pos, radius)
  local best, bd
  local function consider(list)
    for _, t in pairs(list) do
      if t.valid and t.force ~= force and not t.force.get_cease_fire(force) then
        local d = dist2(t.position, pos)
        if not bd or d < bd then best, bd = t, d end
      end
    end
  end
  local hive = game.forces[config.FORCE]
  if hive then
    consider(surface.find_entities_filtered{position = pos, radius = radius, force = hive, type = TROOP_TYPES,
      limit = 50})
  end
  local enemy = game.forces["enemy"]
  if enemy and enemy ~= force then
    consider(surface.find_entities_filtered{position = pos, radius = radius, force = enemy, type = BITER_TYPES,
      limit = 50})
  end
  if best or not hive then return best end
  consider(surface.find_entities_filtered{position = pos, radius = radius, force = hive, type = HIVE_TYPES,
    is_military_target = true, limit = 50})
  return best
end

-- Jede Kaserne: Bedrohung suchen, ihre Einheiten hinschicken bzw. heimholen.
local function guard(s, b)
  local e = b.entity
  local c = cfg()
  local target = threat_near(e.surface, e.force, e.position, c.guard)
  for id in pairs(b.units) do
    local u = s.units[id]
    local ent = u and u.entity
    if ent and ent.valid and not u.order then
      local cmd = ent.commandable
      if target then
        if u.target ~= target or not cmd.has_command then
          u.target = target
          cmd.set_command{type = defines.command.attack_area, destination = target.position, radius = 16,
            distraction = defines.distraction.by_enemy}
        end
      else
        u.target = nil
        if dist2(ent.position, {x = u.home[1], y = u.home[2]}) > c.home_radius ^ 2 and not cmd.has_command then
          cmd.set_command{type = defines.command.go_to_location, destination = u.home, radius = 4,
            distraction = defines.distraction.by_enemy}
        end
      end
    end
  end
end

-- Aus control.lua jede Sekunde.
function allies.tick(tick)
  local s = state()
  if tick % 300 == 0 then rescan(s) end
  for id, b in pairs(s.barracks) do
    if b.entity.valid then
      release(s, id, b)
      if tick % 300 == 0 then guard(s, b) end
    end
  end
end

-- Fuer Tests: Anzahl Kasernen/Einheiten.
function allies.status()
  local s = state()
  local units = 0
  for _, u in pairs(s.units) do if u.entity.valid then units = units + 1 end end
  return {barracks = table_size(s.barracks), units = units}
end

return allies
