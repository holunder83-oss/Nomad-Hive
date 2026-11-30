-- Eigene Truppen des Spielers (User, 2026-11-30). Kaserne, Verteidigung daheim, Besatzung fuer Landungen.
-- Die Kaserne (Assembler nh-ally-barracks) stellt Ausbildungs-Items her; am Boden wird daraus jede Sekunde die
-- Einheit neben der Kaserne, auf Plattformen die Besatzung (steigt bei der T.H.U.D-Landung aus). Einheiten bewachen ihre Kaserne: Hive-Feinde (alles Militaerische) und angreifende Beisser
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

-- Kasernen auf allen Oberflaechen finden, auch auf Plattformen (keine Bau-Ereignisse noetig).
local function rescan(s)
  for _, surface in pairs(game.surfaces) do
    for _, b in pairs(surface.find_entities_filtered{name = "nh-ally-barracks"}) do
      if not s.barracks[b.unit_number] then s.barracks[b.unit_number] = {entity = b, units = {}, garrison = {}} end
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

local function garrison_count(b)
  local n = 0
  for _, c in pairs(b.garrison or {}) do n = n + c end
  return n
end

-- Eine Einheit neben der Kaserne erzeugen (Wache um `home`). Gibt false, wenn kein Platz ist.
local function spawn(s, id, b, unit, radius)
  local e = b.entity
  local home = {e.position.x, e.position.y + 3}
  local pos = e.surface.find_non_colliding_position(unit, home, radius, 0.5)
  if not pos then return false end
  local ent = e.surface.create_entity{name = unit, position = pos, force = e.force}
  if not ent then return false end
  s.units[ent.unit_number] = {entity = ent, home = home, barracks = id}
  b.units[ent.unit_number] = true
  return true
end

-- Jede Sekunde: Im All (User: „keine Truppen im All“) wandern fertige Items in die Besatzung der Kaserne
-- (hoechstens `capacity`, voll → Kaserne stockt). Am Boden steigt zuerst die Besatzung aus (nach einer
-- T.H.U.D-Landung), dann werden neue Items zu Einheiten – solange Kaserne und Force Platz haben.
local function release(s, id, b)
  local e = b.entity
  local c = cfg()
  b.garrison = b.garrison or {}
  local out = e.get_output_inventory()
  if e.surface.platform then
    if out and not out.is_empty() then
      for item in pairs(UNIT_OF) do
        local have = out.get_item_count(item)
        local room = c.capacity - garrison_count(b)
        local n = math.min(have, room)
        if n > 0 then
          out.remove{name = item, count = n}
          b.garrison[item] = (b.garrison[item] or 0) + n
        end
      end
    end
    local n = garrison_count(b)
    e.custom_status = {diode = n >= c.capacity and defines.entity_status_diode.yellow or defines.entity_status_diode.green,
      label = {"nomad-hive.ally-garrison", n, c.capacity}}
    return
  end
  local landed = garrison_count(b) > 0
  for item, unit in pairs(UNIT_OF) do
    while (b.garrison[item] or 0) > 0 and count_force(s, e.force) < c.per_force do
      if not spawn(s, id, b, unit, 25) then break end
      b.garrison[item] = b.garrison[item] - 1
    end
    if b.garrison[item] == 0 then b.garrison[item] = nil end
  end
  if landed and garrison_count(b) == 0 then
    e.force.print({"nomad-hive.ally-landed", table_size(b.units),
      string.format("[gps=%d,%d,%s]", e.position.x, e.position.y, e.surface.name)})
  end
  if out and not out.is_empty() then
    for item, unit in pairs(UNIT_OF) do
      local have = out.get_item_count(item)
      while have > 0 and table_size(b.units) < c.capacity and count_force(s, e.force) < c.per_force do
        if not spawn(s, id, b, unit, 10) then break end
        out.remove{name = item, count = 1}
        have = have - 1
      end
    end
  end
  local n = table_size(b.units)
  e.custom_status = {diode = n >= c.capacity and defines.entity_status_diode.yellow or defines.entity_status_diode.green,
    label = {"nomad-hive.ally-active", n, c.capacity}}
end

-- T.H.U.D-Landung/-Start kopiert die Kaserne (on_entity_cloned): Besatzung geht mit auf die Kopie.
function allies.on_cloned(event)
  local src, dst = event.source, event.destination
  if not (dst and dst.valid and dst.name == "nh-ally-barracks") then return end
  local s = state()
  local old = src and src.valid and s.barracks[src.unit_number]
  local entry = {entity = dst, units = {}, garrison = {}}
  if old then
    entry.garrison = old.garrison or {}
    old.garrison = {}
  end
  s.barracks[dst.unit_number] = entry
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
  local garrison = 0
  for _, b in pairs(s.barracks) do garrison = garrison + garrison_count(b) end
  return {barracks = table_size(s.barracks), units = units, garrison = garrison}
end

return allies
