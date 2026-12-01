-- Schiffskampf zwischen zwei Plattformen am selben Ort (wie Space Warfare, eigene Umsetzung):
-- Jedes Geschuetz feuert pro Salve, das Skript erzeugt die Geschosse ueber dem Ziel auf der anderen Flaeche.
-- Dazu Enterer: Drohnen von allen Seiten und Soldaten per Enterkapsel auf dem Spielerschiff.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local movers = require("scripts.movers")
local shields = require("scripts.shields")
local lootfly = require("scripts.loot-fly")

local combat = {}

local function fights()
  storage.fights = storage.fights or {}
  return storage.fights
end

local function key(a, b)
  if a.index > b.index then a, b = b, a end
  return a.index .. "-" .. b.index
end

local function location(platform)
  return platform.valid and platform.space_location and platform.space_location.name
end

function combat.fight_of(a, b)
  return fights()[key(a, b)]
end

function combat.in_fight(platform)
  for _, f in pairs(fights()) do
    if f.a == platform or f.b == platform then return true end
  end
  return false
end

-- Ziele auf einer Plattform (alles mit Lebenspunkten ausser dem Hub), alle 10 s neu gesammelt.
local function targets(f, platform)
  f.targets = f.targets or {}
  local list = f.targets[platform.index]
  if list and game.tick < (list.until_tick or 0) then return list end
  list = {until_tick = game.tick + 600, military = {}, walls = {}}
  for _, e in pairs(platform.surface.find_entities_filtered{force = platform.force}) do
    -- Hubs sind kein Ziel – außer bei Hive-Schiffen: die sind erst besiegt, wenn ihr Hub fällt (User).
    local hive_hub = e.type == "space-platform-hub" and platform.force.name == config.FORCE
    if e.valid and e.is_entity_with_health and (e.type ~= "space-platform-hub" or hive_hub) and e.type ~= "unit" then
      list[#list + 1] = e
      if e.type == "wall" or e.type == "gate" then list.walls[#list.walls + 1] = e end
      if e.type == "ammo-turret" or e.type == "electric-turret" or e.type == "fluid-turret"
        or e.type == "unit-spawner" then
        list.military[#list.military + 1] = e
      end
    end
  end
  f.targets[platform.index] = list
  return list
end

-- Meist ein Geschuetz oder Hangar (MILITARY_CHANCE), sonst irgendein Gebaeude.
local function random_target(list)
  local pool = (#list.military > 0 and math.random() < config.MILITARY_CHANCE) and list.military or list
  for _ = 1, 8 do
    local e = pool[math.random(1, #pool)]
    if e and e.valid then return e end
  end
end

-- Ausdehnung einer Plattform (Felder ausser leerem Raum), pro Kampf eine Minute gemerkt.
local function box_of(f, platform)
  f.boxes = f.boxes or {}
  local b = f.boxes[platform.index]
  if b and game.tick < b.until_tick then return b end
  b = {left = 0, right = 0, top = 0, bottom = 0, until_tick = game.tick + 3600}
  local first = true
  for _, tile in pairs(platform.surface.find_tiles_filtered{name = "empty-space", invert = true}) do
    local p = tile.position
    if first then b.left, b.right, b.top, b.bottom, first = p.x, p.x, p.y, p.y, false
    else
      if p.x < b.left then b.left = p.x elseif p.x > b.right then b.right = p.x end
      if p.y < b.top then b.top = p.y elseif p.y > b.bottom then b.bottom = p.y end
    end
  end
  f.boxes[platform.index] = b
  return b
end

local SIDES = {"north", "south", "west", "east"}
local OPPOSITE = {north = "south", south = "north", west = "east", east = "west"}

local aimed

-- Railgun: ein durchschlagender Schuss in gerader Linie aus der Richtung des Feindschiffs auf ein markiertes
-- Ziel (sonst ein Geschuetz/Hangar), trifft alles auf der Linie (auch durch Mauern), Hubs ausgenommen.
local function rail_shot(f, shooter, target, list)
  local victim = aimed(f, target) or random_target(list)
  if not victim then return end
  local box = box_of(f, target)
  local side = f.side and f.side[target.index] or "north"
  local p = victim.position
  local sx, sy, ex, ey
  if side == "north" then sx, sy, ex, ey = p.x, box.top - config.START_DISTANCE, p.x, box.bottom + 5
  elseif side == "south" then sx, sy, ex, ey = p.x, box.bottom + config.START_DISTANCE, p.x, box.top - 5
  elseif side == "west" then sx, sy, ex, ey = box.left - config.START_DISTANCE, p.y, box.right + 5, p.y
  else sx, sy, ex, ey = box.right + config.START_DISTANCE, p.y, box.left - 5, p.y end
  local surface = target.surface
  rendering.draw_line{color = {r = 0.6, g = 0.85, b = 1, a = 0.9}, width = 6, from = {sx, sy}, to = {ex, ey},
    surface = surface, time_to_live = 15}
  local hit = {}
  local steps = math.floor(math.sqrt((ex - sx) ^ 2 + (ey - sy) ^ 2))
  for i = 0, steps do
    local x, y = sx + (ex - sx) * i / steps, sy + (ey - sy) * i / steps
    for _, e in pairs(surface.find_entities_filtered{position = {x, y}, radius = 0.8, force = target.force}) do
      if e.valid and e.unit_number and not hit[e.unit_number] and e.is_entity_with_health
        and (e.type ~= "space-platform-hub" or e.force.name == config.FORCE) then
        hit[e.unit_number] = true
        shields.direct_damage(e, shields.absorb_at(e, config.RAIL_DAMAGE), shooter.force, "physical")
      end
    end
  end
  surface.create_entity{name = "big-explosion", position = p}
end

-- Eine Salve aller Munitions-Geschuetze von `shooter` auf `target`.
local laser_volley
-- Munition, die nicht in config.AMMO_SHOTS steht (andere Mods), nach ihrer Kategorie behandeln.
local guessed = {}
local function shot_of(name)
  local known = config.AMMO_SHOTS[name]
  if known then return known end
  if guessed[name] ~= nil then return guessed[name] or nil end
  local item = prototypes.item[name]
  local cat = item and item.ammo_category and item.ammo_category.name
  local shot = cat and config.AMMO_BY_CATEGORY[cat] or (cat and config.AMMO_BY_CATEGORY.default) or false
  guessed[name] = shot
  return shot or nil
end

local function volley(f, shooter, target)
  local list = targets(f, target)
  if #list == 0 then return end
  laser_volley(f, shooter, target, list)
  local is_hive = shooter.force.name == config.FORCE
  local entry = is_hive and ships.get(shooter)
  local rate = entry and config.SHIPS[entry.kind].fire_rate or 1
  for _, turret in pairs(shooter.surface.find_entities_filtered{type = "ammo-turret", force = shooter.force}) do
    local inventory = turret.get_inventory(defines.inventory.turret_ammo)
    local stack = inventory and inventory[1]
    local shot = stack and stack.valid_for_read and shot_of(stack.name)
    -- Moerser und Railguns feuern seltener.
    if shot and shot.mortar and game.tick % config.MORTAR_EVERY >= config.FIRE_TICKS then shot = nil end
    if shot and shot.rail and game.tick % config.RAIL_EVERY >= config.FIRE_TICKS then shot = nil end
    if shot and shot.rail and (rate >= 1 or math.random() < rate) then
      if not is_hive then
        if stack.count > 1 then stack.count = stack.count - 1 else stack.clear() end
      end
      rail_shot(f, shooter, target, list)
      shot = nil
    end
    if shot and (rate >= 1 or math.random() < rate) then
      if not is_hive then
        if stack.count > 1 then stack.count = stack.count - 1 else stack.clear() end
      end
      local tp = turret.position
      shooter.surface.create_entity{name = "explosion-gunshot", position = tp, target = {tp.x, tp.y - 2}}
      for _ = 1, shot.count do
        -- Moerser zielen auf eine Mauer (wenn es welche gibt), alle anderen wie gehabt.
        local victim = shot.mortar and #list.walls > 0 and list.walls[math.random(1, #list.walls)] or random_target(list)
        if victim and not victim.valid then victim = random_target(list) end
        if victim then
          local p = victim.position
          if shot.mortar then
            -- Granate im Bogen ueber Mauern hinweg, ungenau.
            local s = config.MORTAR_SPREAD
            local tx, ty = p.x + (math.random() * 2 - 1) * s, p.y + (math.random() * 2 - 1) * s
            local box = box_of(f, target)
            local side = f.side and f.side[target.index] or "north"
            local sx, sy
            if side == "north" then sx, sy = tx, box.top - config.START_DISTANCE
            elseif side == "south" then sx, sy = tx, box.bottom + config.START_DISTANCE
            elseif side == "west" then sx, sy = box.left - config.START_DISTANCE, ty
            else sx, sy = box.right + config.START_DISTANCE, ty end
            target.surface.create_entity{name = is_hive and "nh-mortar-shell-hive" or "nh-mortar-shell",
              force = shooter.force, position = {sx, sy}, target = {tx, ty}, speed = config.MORTAR_SPEED}
          elseif shot.spray then
            -- Spray and pray: waagerecht aus der Richtung des Feindschiffs auf einen Punkt mit Streuung,
            -- zeitversetzt; trifft das erste Gebaeude im Weg (Mauern!) oder fliegt ins Leere.
            local box = box_of(f, target)
            local side = f.side and f.side[target.index] or "north"
            local s = config.SPREAD
            local tx, ty = p.x + (math.random() * 2 - 1) * s, p.y + (math.random() * 2 - 1) * s
            local start = config.START_DISTANCE + math.random() * config.STAGGER
            local sx, sy
            if side == "north" then sx, sy = tx + math.random(-2, 2), box.top - start
            elseif side == "south" then sx, sy = tx + math.random(-2, 2), box.bottom + 1 + start
            elseif side == "west" then sx, sy = box.left - start, ty + math.random(-2, 2)
            else sx, sy = box.right + 1 + start, ty + math.random(-2, 2) end
            local dist = math.sqrt((tx - sx) ^ 2 + (ty - sy) ^ 2)
            target.surface.create_entity{name = shot.projectile, force = shooter.force,
              position = {sx, sy}, target = {tx, ty}, direction_only = true,
              speed = config.SHOT_SPEED, max_range = dist + 20}
          else
            target.surface.create_entity{name = shot.projectile, force = shooter.force,
              position = {p.x + math.random(-4, 4), p.y - config.START_DISTANCE},
              target = victim, speed = config.SHOT_SPEED, max_range = config.START_DISTANCE * 3}
          end
        end
      end
    end
  end
end

local ALERT_ICON = {type = "item", name = "gun-turret"}

local function announce(f)
  f.announced = true
  for _, p in pairs{f.a, f.b} do
    if p.valid and p.force.name ~= config.FORCE then
      local side = f.side and f.side[p.index] or "north"
      p.force.print({"nomad-hive.fight-started", p.name, (p == f.a and f.b or f.a).name, {"nomad-hive.dir-" .. side}})
    end
  end
end

-- Markierte Ziele (Zielwerkzeug), nur noch gueltige; leer = keine Markierung mehr.
aimed = function(f, platform)
  local aim = f.aim and f.aim[platform.index]
  if not aim then return end
  for i = #aim, 1, -1 do
    if not aim[i].valid then table.remove(aim, i) end
  end
  if #aim == 0 then f.aim[platform.index] = nil return end
  return aim[math.random(1, #aim)]
end

-- Laser-Salven: alle LASER_EVERY Ticks, kostet Strom aus dem Turm-Speicher (Hive: frei).
laser_volley = function(f, shooter, target, list)
  if game.tick % config.LASER_EVERY >= config.FIRE_TICKS then return end
  local is_hive = shooter.force.name == config.FORCE
  for _, turret in pairs(shooter.surface.find_entities_filtered{type = "electric-turret", force = shooter.force}) do
    if is_hive or turret.energy >= config.LASER_ENERGY then
      if not is_hive then turret.energy = turret.energy - config.LASER_ENERGY end
      for _ = 1, config.LASER_SHOTS do
        local victim = aimed(f, target) or random_target(list)
        if victim then
          local p = victim.position
          target.surface.create_entity{name = "nh-laser-bolt", force = shooter.force,
            position = {p.x + math.random(-4, 4), p.y - config.START_DISTANCE},
            target = victim, speed = config.LASER_SPEED, max_range = config.START_DISTANCE * 3}
        end
      end
    end
  end
end

-- Zielwerkzeug: markierte Gebaeude auf dem Feindschiff `surface` werden Ziele der Laser von `player`s Schiff.
function combat.set_aim(player, surface, entities)
  local enemy = surface.platform
  if not enemy then return 0 end
  for _, f in pairs(fights()) do
    local own = (f.a == enemy and f.b) or (f.b == enemy and f.a)
    if own and own.valid and own.force == player.force then
      local list = {}
      for _, e in pairs(entities) do
        if e.valid and e.force == enemy.force and e.is_entity_with_health and e.type ~= "unit" then
          list[#list + 1] = e
          rendering.draw_circle{color = {r = 1, g = 0.1, b = 0.1}, radius = 1.2, width = 3, target = e,
            surface = surface, forces = {player.force}, time_to_live = 60 * 60}
        end
      end
      f.aim = f.aim or {}
      f.aim[enemy.index] = #list > 0 and list or nil
      return #list
    end
  end
  return -1
end

-- Kampf beginnen: Angreifer mit Vorwarnung `delay` (Meldung + Alarm unter der Minikarte), per Knopf sofort.
function combat.engage(a, b, delay)
  if not (a.valid and b.valid) or a.force == b.force then return end
  if location(a) == nil or location(a) ~= location(b) then return end
  local k = key(a, b)
  if fights()[k] then return end
  local starts_at = game.tick + (delay or 0)
  -- Richtung, aus der jede Seite beschossen wird: zufaellig pro Kampf, aber gegenueber (liegt b im Osten von a,
  -- trifft a der Beschuss von Osten und b der Beschuss von Westen).
  local side = SIDES[math.random(1, 4)]
  local f = {a = a, b = b, location = location(a), starts_at = starts_at, next_boarding = starts_at + 10 * 60,
    side = {[a.index] = side, [b.index] = OPPOSITE[side]}}
  fights()[k] = f
  for _, p in pairs{a, b} do
    local enemy = p == a and b or a
    if p.force.name ~= config.FORCE and enemy.hub then
      if delay and delay > 0 then
        p.force.print({"nomad-hive.fight-warning", enemy.name, p.name, math.floor(delay / 60)})
      end
      f.pins = f.pins or {}
      for _, player in pairs(p.force.players) do
        player.add_custom_alert(enemy.hub, ALERT_ICON, {"nomad-hive.alert", enemy.name}, true)
        -- Feindschiff im Pin-Fenster unter der Minikarte anheften (bis zum Ende des Kampfs).
        local ok, pin = pcall(player.add_pin, {entity = enemy.hub, label = enemy.name,
          preview_distance = config.PIN_DISTANCE, always_visible = true})
        if ok and pin then f.pins[#f.pins + 1] = pin end
      end
    end
  end
  if not (delay and delay > 0) then announce(f) end
end

-- Ausdehnung einer Plattform und ihre Fundament-Felder (fuer Enterer).
local function shape(surface)
  local box, cells = nil, {}
  for _, tile in pairs(surface.find_tiles_filtered{name = "empty-space", invert = true}) do
    local p = tile.position
    cells[#cells + 1] = p
    if not box then box = {left = p.x, right = p.x, top = p.y, bottom = p.y}
    else
      if p.x < box.left then box.left = p.x elseif p.x > box.right then box.right = p.x end
      if p.y < box.top then box.top = p.y elseif p.y > box.bottom then box.bottom = p.y end
    end
  end
  return box, cells
end

local function attack(unit, hub)
  unit.commandable.set_command{type = defines.command.attack_area, destination = hub.position,
    radius = config.ATTACK_RADIUS, distraction = defines.distraction.by_anything}
  movers.add(unit)
end

-- Enterer auf `victim`: Drohnen von allen Seiten, Soldaten per Enterkapsel auf dem Fundament.
local function board(f, victim, def)
  local surface = victim.surface
  if not f.shape or game.tick >= (f.shape.until_tick or 0) then
    local box, cells = shape(surface)
    f.shape = {box = box, cells = cells, until_tick = game.tick + 3600}
  end
  local box, cells = f.shape.box, f.shape.cells
  if not box then return end
  local hive = game.forces[config.FORCE]
  local cx, cy = (box.left + box.right) / 2, (box.top + box.bottom) / 2
  local radius = math.max(box.right - box.left, box.bottom - box.top) / 2 + config.DRONE_DISTANCE
  -- Drohnen nur, solange auf dem Hive-Schiff ein Hangar steht.
  local drones = f.hangar_alive and (def.drones or 0) or 0
  for _ = 1, drones do
    local angle = math.random() * 2 * math.pi
    local drone = surface.create_entity{name = "nh-drone", force = hive,
      position = {cx + math.cos(angle) * radius, cy + math.sin(angle) * radius}}
    if drone then attack(drone, victim.hub) end
  end
  for _ = 1, def.soldiers or 0 do
    local cell = cells[math.random(1, #cells)]
    local pos = surface.find_non_colliding_position("nh-soldier", {cell.x + 0.5, cell.y + 0.5}, 6, 0.5)
    if pos then
      surface.create_entity{name = "explosion", position = pos}
      local soldier = surface.create_entity{name = "nh-soldier", force = hive, position = pos}
      if soldier then attack(soldier, victim.hub) end
    end
  end
end

local function hive_alive(platform)
  return platform.surface.count_entities_filtered{type = {"ammo-turret", "electric-turret", "unit-spawner"}, force = platform.force} > 0
end

local function end_fight(k, f, message)
  fights()[k] = nil
  for _, pin in pairs(f.pins or {}) do
    if pin.valid then pin.destroy() end
  end
  for _, p in pairs{f.a, f.b} do
    if p.valid and p.force.name ~= config.FORCE then
      if message then p.force.print({message, p.name}) end
      local enemy = p == f.a and f.b or f.a
      if enemy.valid and enemy.hub then
        for _, player in pairs(p.force.players) do player.remove_alert{entity = enemy.hub} end
      end
    end
  end
end

-- Spieler-Hubs nehmen keinen Schaden durch Schiffskampf-Beschuss (Geschosse ohne Verursacher), sonst ginge mit
-- einem Treffer das ganze Schiff verloren (in Nomad das Mutterschiff). Enterer (mit Verursacher) schon.
-- Hive-Hubs nehmen Schaden: fällt der Hub, ist das Hive-Schiff besiegt (Wunsch des Users).
function combat.on_damaged(event)
  local entity = event.entity
  if entity and entity.valid and entity.type ~= "space-platform-hub" then
    shields.on_damaged(event, combat.in_fight)
    return
  end
  local hub = entity
  if not (hub and hub.valid) then return end
  local platform = hub.surface.platform
  if not platform then return end
  if hub.force.name == config.FORCE then
    -- Hive-Hub: nimmt Schaden; bei 0 bleibt er mit 1 stehen und das Schiff gilt als besiegt (combat.tick).
    if event.final_health <= 0 then
      hub.health = 1
      storage.nh_hub_down = storage.nh_hub_down or {}
      storage.nh_hub_down[platform.index] = true
    end
    return
  end
  if event.cause then return end
  if event.force and event.force ~= hub.force and combat.in_fight(platform) then
    hub.health = hub.health + event.final_damage_amount
  end
end

-- Alle FIRE_TICKS: Angreifer suchen sich Gegner, Salven, Enterer, Sieg/Ende.
function combat.tick()
  -- Angreifer greifen jedes feindliche Spielerschiff am selben Ort an.
  for index, entry in pairs(ships.data()) do
    local hp = entry.platform
    if not (hp and hp.valid) then
      ships.data()[index] = nil
    elseif entry.attacker and location(hp) then
      for _, force in pairs(game.forces) do
        if ships.is_target_force(force) and not force.get_cease_fire(hp.force) then
          for _, p in pairs(force.get_space_platforms(hp.space_location)) do
            if p.valid and p.hub then combat.engage(hp, p, config.WARNING_TICKS) end
          end
        end
      end
    end
  end

  -- Schilde aller Schiffe laden (immer, damit sie bereit sind), Kreise im Gefecht zeigen.
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) then
      for _, p in pairs(force.platforms) do shields.charge(p) end
    end
  end
  for _, f in pairs(fights()) do
    if f.a.valid then shields.draw(f.a) end
    if f.b.valid then shields.draw(f.b) end
  end

  for k, f in pairs(fights()) do
    local a, b = f.a, f.b
    if not (a.valid and b.valid and a.hub and b.hub) then
      end_fight(k, f, nil)
    elseif location(a) ~= f.location or location(b) ~= f.location then
      end_fight(k, f, "nomad-hive.fight-left")
    elseif game.tick >= f.starts_at then
      if not f.announced then announce(f) end
      volley(f, a, b)
      volley(f, b, a)
      for _, pair in pairs{{a, b}, {b, a}} do
        local hive_side, other = pair[1], pair[2]
        local entry = ships.get(hive_side)
        if entry and fights()[k] then
          if ships.expired(entry) then
            -- Zeit abgelaufen: Die Hive zieht auch mitten im Kampf ab (kein endloses Belagern).
            end_fight(k, f, "nomad-hive.fight-withdrew")
            ships.remove(hive_side)
          elseif storage.nh_hub_down and storage.nh_hub_down[hive_side.index] then
            storage.nh_hub_down[hive_side.index] = nil
            -- Beute fliegt aus der Richtung des Gegners in den Hub (User: „wie bei Space Warfare“).
            local loot = {}
            for _, item in pairs(entry.loot or {}) do loot[#loot + 1] = item end
            for _, item in pairs(config.SHIPS[entry.kind].loot or {}) do loot[#loot + 1] = item end
            -- Hive-Kerne nach Klasse (Angreifer/Invasoren; Stationen haben eigene Beute)
            local cores = not entry.station and config.CLASS_LOOT[config.SHIPS[entry.kind].class or ""]
            if cores then loot[#loot + 1] = {name = "nh-hive-core", count = cores} end
            lootfly.send(other.hub, loot, nil, f.side and f.side[other.index])
            end_fight(k, f, "nomad-hive.fight-won")
            ships.remove(hive_side)
            if combat.on_won then combat.on_won(other.force, entry) end
          else
            local def = config.SHIPS[entry.kind].boarding
            if def and game.tick >= f.next_boarding and other.force.name ~= config.FORCE then
              f.next_boarding = game.tick + def.every
              f.hangar_alive = hive_side.surface.count_entities_filtered{name = "nh-hangar"} > 0
              board(f, other, def)
            end
          end
        end
      end
    end
  end

  -- Abgelaufene Angreifer ohne Kampf ziehen ab.
  for _, entry in pairs(ships.data()) do
    if entry.platform.valid and ships.expired(entry) and not combat.in_fight(entry.platform) then
      ships.remove(entry.platform)
    end
  end
end

return combat
