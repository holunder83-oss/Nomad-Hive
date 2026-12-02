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

-- Punkt `dist` Felder hinter dem Rand von `platform` auf der Seite, wo der Gegner steht; quer dazu bei x bzw. y.
local function edge(f, platform, x, y, dist)
  local box = box_of(f, platform)
  local side = f.side and f.side[platform.index] or "north"
  if side == "north" then return x, box.top - dist
  elseif side == "south" then return x, box.bottom + dist
  elseif side == "west" then return box.left - dist, y
  else return box.right + dist, y end
end

local TURRETS = {"ammo-turret", "electric-turret"}

-- Kann das Schiff noch zurückschießen? (Flammenwerfer zählen nicht, sie wirken im Fernkampf nicht.)
local function armed(platform)
  return platform.surface.count_entities_filtered{type = TURRETS, force = platform.force} > 0
end

-- Zähigkeit eines Hive-Hubs: Schaden am Hub wird dadurch geteilt (config.HUB_TOUGHNESS je Klasse).
function combat.toughness(entry)
  if not entry then return 1 end
  local def = config.SHIPS[entry.kind] or {}
  return config.HUB_TOUGHNESS[entry.station and "station" or (def.class or "")] or 1
end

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

-- Stärke eines Turms im Schiffskampf (User: „viele Geschütze und Mod-Elemente sind noch nicht eingebaut“): bisher
-- schoss jeder Turm seiner Kategorie gleich. Jetzt Feuerrate und Schadensbonus gegen den Vanilla-Turm derselben
-- Kategorie (gun-turret, rocket-turret, laser-turret …), begrenzt auf 0,5–5. Z. B. Heavy Gun ×3, W93-Gatling ×4,
-- Bob-Laser 5 ×5, Hive-Gatling/-Laser ×2. Mörser, Railgun und Tesla bleiben bei 1 (eigener Takt).
local POWER_REF = {bullet = {6, 1}, rocket = {120, 1}, ["cannon-shell"] = {120, 1}, ["shotgun-shell"] = {40, 1},
  laser = {40, 2}}
local power_cache = {}
local function power_of(entity)
  local name = entity.name
  local p = power_cache[name]
  if p then return p end
  p = 1
  local ap = entity.prototype.attack_parameters
  local cat = ap and ap.ammo_categories and ap.ammo_categories[1]
  local ref = cat and POWER_REF[cat]
  if ref and ap.cooldown and ap.cooldown > 0 then
    p = (ref[1] / ap.cooldown) * ((ap.damage_modifier or 1) / ref[2])
    p = math.max(0.5, math.min(5, p))
  end
  power_cache[name] = p
  return p
end
combat.power_of = power_of

-- Zufällig gerundet: 1,4 → meist 1, manchmal 2 (im Mittel 1,4).
local function scaled(n, factor)
  local x = n * factor
  local whole = math.floor(x)
  if math.random() < x - whole then whole = whole + 1 end
  return whole
end

-- ===== Sichtbarkeit (User: „Animationen sind sehr wichtig, damit man sieht, was was tut“) =====
-- Auf dem schießenden Schiff: Mündungsfeuer am Turm und eine Leuchtspur vom Turm zum Rand Richtung Gegner,
-- je Waffenart in eigener Farbe/Stärke. Auf dem Zielschiff kommt das passende Geschoss an.
local TRACE = {
  bullet = {color = {r = 1, g = 0.85, b = 0.3, a = 0.8}, width = 1.5, ttl = 5, muzzle = "explosion-gunshot"},
  ["shotgun-shell"] = {color = {r = 1, g = 0.8, b = 0.35, a = 0.7}, width = 1.2, ttl = 5, lines = 3,
    muzzle = "explosion-gunshot"},
  ["cannon-shell"] = {color = {r = 1, g = 0.55, b = 0.15, a = 0.9}, width = 4, ttl = 8, muzzle = "explosion"},
  rocket = {color = {r = 1, g = 0.4, b = 0.15, a = 0.9}, width = 3, ttl = 12, muzzle = "explosion"},
  ["nh-mortar"] = {color = {r = 0.9, g = 0.7, b = 0.4, a = 0.6}, width = 2, ttl = 10, muzzle = "explosion"},
  railgun = {color = {r = 0.6, g = 0.85, b = 1, a = 1}, width = 6, ttl = 15, muzzle = "big-explosion"},
  laser = {color = {r = 1, g = 0.2, b = 0.2, a = 0.9}, width = 3, ttl = 6},
  plasma = {color = {r = 0.8, g = 0.35, b = 1, a = 1}, width = 7, ttl = 10},
  tesla = {color = {r = 0.45, g = 0.85, b = 1, a = 1}, width = 2, ttl = 8, lines = 2}
}

-- Art eines Turms für Spur und Geschoss.
local kind_cache = {}
local function kind_of(turret)
  local name = turret.name
  local k = kind_cache[name]
  if k then return k end
  if turret.type == "electric-turret" then
    k = name:find("plasma") and "plasma" or ((name:find("tesla") or name:find("beam")) and "tesla" or "laser")
  else
    local ap = turret.prototype.attack_parameters
    k = ap and ap.ammo_categories and ap.ammo_categories[1] or "bullet"
    if not TRACE[k] then k = "bullet" end
  end
  kind_cache[name] = k
  return k
end

local BOLT = {laser = "nh-laser-bolt", plasma = "nh-plasma-bolt", tesla = "nh-tesla-bolt"}

-- Startpunkt eines Geschosses beim Ziel: aus der Richtung, aus der der Gegner angreift (vorher immer Norden).
local function incoming(f, target, p)
  local side = f.side and f.side[target.index] or "north"
  local d, j = config.START_DISTANCE, math.random(-4, 4)
  if side == "north" then return {p.x + j, p.y - d}
  elseif side == "south" then return {p.x + j, p.y + d}
  elseif side == "west" then return {p.x - d, p.y + j}
  else return {p.x + d, p.y + j} end
end

local function trace(f, shooter, turret, kind)
  local t = TRACE[kind]
  if not (t and turret.valid) then return end
  local surface = shooter.surface
  local tp = turret.position
  local side = f.side and f.side[shooter.index] or "north"
  if t.muzzle then
    -- Mündungsfeuer zeigt zum Gegner (gerichtete Explosionen brauchen ein Ziel).
    local v = ({north = {0, -2}, south = {0, 2}, west = {-2, 0}, east = {2, 0}})[side]
    surface.create_entity{name = t.muzzle, position = tp, target = {tp.x + v[1], tp.y + v[2]}}
  end
  local d = config.START_DISTANCE
  for _ = 1, t.lines or 1 do
    local j = math.random(-3, 3)
    local tx, ty = edge(f, shooter, tp.x + j, tp.y + j, d)
    local to = {tx, ty}
    rendering.draw_line{color = t.color, width = t.width, from = tp, to = to, surface = surface, time_to_live = t.ttl}
  end
  if kind == "laser" or kind == "plasma" or kind == "tesla" then
    rendering.draw_light{sprite = "utility/light_small", target = tp, surface = surface, color = t.color,
      scale = kind == "plasma" and 2 or 1, intensity = 1, time_to_live = t.ttl}
  end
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
      trace(f, shooter, turret, "railgun")
      rail_shot(f, shooter, target, list)
      shot = nil
    end
    if shot and (rate >= 1 or math.random() < rate) then
      if not is_hive then
        if stack.count > 1 then stack.count = stack.count - 1 else stack.clear() end
      end
      local count = shot.mortar and shot.count or scaled(shot.count, power_of(turret))
      if count > 0 then trace(f, shooter, turret, kind_of(turret)) end
      for _ = 1, count do
        -- Moerser zielen auf eine Mauer (wenn es welche gibt). Markierte Ziele (Zielwerkzeug): Raketen/Kanonen
        -- immer zuerst, Streufeuer zu AIM_SPRAY.
        local victim
        if shot.mortar then
          victim = #list.walls > 0 and list.walls[math.random(1, #list.walls)] or random_target(list)
        elseif not shot.spray or math.random() < config.AIM_SPRAY then
          victim = aimed(f, target)
        end
        if not (victim and victim.valid) then victim = random_target(list) end
        if victim then
          local p = victim.position
          if shot.mortar then
            -- Granate im Bogen ueber Mauern hinweg, ungenau.
            local s = config.MORTAR_SPREAD
            local tx, ty = p.x + (math.random() * 2 - 1) * s, p.y + (math.random() * 2 - 1) * s
            local sx, sy = edge(f, target, tx, ty, config.START_DISTANCE)
            target.surface.create_entity{name = is_hive and "nh-mortar-shell-hive" or "nh-mortar-shell",
              force = shooter.force, position = {sx, sy}, target = {tx, ty}, speed = config.MORTAR_SPEED}
          elseif shot.spray then
            -- Spray and pray: waagerecht aus der Richtung des Feindschiffs auf einen Punkt mit Streuung,
            -- zeitversetzt; trifft das erste Gebaeude im Weg (Mauern!) oder fliegt ins Leere.
            local s = config.SPREAD
            local tx, ty = p.x + (math.random() * 2 - 1) * s, p.y + (math.random() * 2 - 1) * s
            local start = config.START_DISTANCE + math.random() * config.STAGGER
            local sx, sy = edge(f, target, tx + math.random(-2, 2), ty + math.random(-2, 2), start + 1)
            local dist = math.sqrt((tx - sx) ^ 2 + (ty - sy) ^ 2)
            target.surface.create_entity{name = shot.projectile, force = shooter.force,
              position = {sx, sy}, target = {tx, ty}, direction_only = true,
              speed = config.SHOT_SPEED, max_range = dist + 20}
          else
            target.surface.create_entity{name = shot.projectile, force = shooter.force,
              position = incoming(f, target, p),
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
  local per_bolt = config.LASER_ENERGY / config.LASER_SHOTS
  for _, turret in pairs(shooter.surface.find_entities_filtered{type = "electric-turret", force = shooter.force}) do
    -- Stärkere Türme feuern mehr Blitze (je Blitz ein Drittel der Energie); begrenzt durch ihren Speicher.
    local bolts = scaled(config.LASER_SHOTS, power_of(turret))
    if not is_hive then
      bolts = math.min(bolts, math.floor(turret.energy / per_bolt))
      if bolts > 0 then turret.energy = turret.energy - bolts * per_bolt end
    end
    if bolts > 0 then
      local kind = kind_of(turret)
      trace(f, shooter, turret, kind)
      for _ = 1, bolts do
        local victim = aimed(f, target) or random_target(list)
        if victim then
          local p = victim.position
          target.surface.create_entity{name = BOLT[kind] or "nh-laser-bolt", force = shooter.force,
            position = incoming(f, target, p),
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
    side = {[a.index] = side, [b.index] = OPPOSITE[side]},
    -- Geschütze zu Beginn (Kampf-Fenster: „n verloren“)
    start_turrets = {[a.index] = a.surface.count_entities_filtered{type = TURRETS, force = a.force},
      [b.index] = b.surface.count_entities_filtered{type = TURRETS, force = b.force}}}
  fights()[k] = f
  for _, p in pairs{a, b} do
    local enemy = p == a and b or a
    if p.force.name ~= config.FORCE and enemy.hub and delay and delay > 0 then
      p.force.print({"nomad-hive.fight-warning", enemy.name, p.name, math.floor(delay / 60)})
    end
  end
  combat.alerts(f)
  if not (delay and delay > 0) then announce(f) end
end

-- Alarm + Pin unter der Minikarte für jeden verbundenen Spieler der beteiligten Forces, einmal je Spieler und
-- Kampf; läuft jede Sekunde, damit auch Spieler, die mitten im Kampf beitreten, beides bekommen.
function combat.alerts(f)
  f.pinned = f.pinned or {}
  f.pins = f.pins or {}
  for _, p in pairs{f.a, f.b} do
    local enemy = p == f.a and f.b or f.a
    if p.valid and enemy.valid and p.force.name ~= config.FORCE and enemy.hub then
      for _, player in pairs(p.force.connected_players) do
        local key = player.index .. ":" .. enemy.index
        if not f.pinned[key] then
          f.pinned[key] = true
          player.add_custom_alert(enemy.hub, ALERT_ICON, {"nomad-hive.alert", enemy.name}, true)
          -- Feindschiff im Pin-Fenster unter der Minikarte anheften (bis zum Ende des Kampfs).
          local ok, pin = pcall(player.add_pin, {entity = enemy.hub, label = enemy.name,
            preview_distance = config.PIN_DISTANCE, always_visible = true})
          if ok and pin then f.pins[#f.pins + 1] = pin end
        end
      end
    end
  end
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

-- Spielerschiff wehrlos (User, 2026-12-01: „Plündern + Abzug“ statt Schiff verlieren): Die Hive nimmt
-- PLUNDER_SHARE jeder Sorte aus dem Hub, holt ihre Enterer zurück und zieht ab. Stationen bleiben, behalten die
-- Beute (zurück, wenn man sie besiegt) und lassen die Force PLUNDER_SPARE in Ruhe.
local function plunder(k, f, hive_side, other, entry)
  local taken = {}
  local inv = other.hub and other.hub.valid and other.hub.get_inventory(defines.inventory.hub_main)
  if inv then
    for _, it in pairs(inv.get_contents()) do
      local n = math.floor(it.count * config.PLUNDER_SHARE)
      if n > 0 then
        local removed = inv.remove{name = it.name, quality = it.quality, count = n}
        if removed > 0 then taken[#taken + 1] = {name = it.name, quality = it.quality, count = removed} end
      end
    end
  end
  -- Enterer gehen mit der Beute zurück an Bord.
  for _, u in pairs(other.surface.find_entities_filtered{type = "unit", force = hive_side.force}) do u.destroy() end
  table.sort(taken, function(x, y) return x.count > y.count end)
  local parts = {}
  for i = 1, math.min(8, #taken) do
    local it = taken[i]
    parts[#parts + 1] = string.format("[item=%s,quality=%s]×%d", it.name, it.quality or "normal", it.count)
  end
  local list = #parts > 0 and table.concat(parts, " ") or {"nomad-hive.fight-plundered-nothing"}
  if entry.station then
    entry.loot = entry.loot or {}
    for _, it in pairs(taken) do entry.loot[#entry.loot + 1] = it end
    entry.spare = entry.spare or {}
    entry.spare[other.force.name] = game.tick + config.PLUNDER_SPARE
  end
  end_fight(k, f, nil)
  other.force.print({entry.station and "nomad-hive.fight-plundered-station" or "nomad-hive.fight-plundered",
    other.name, hive_side.name, list})
  if not entry.station then ships.remove(hive_side) end
end

-- Spieler-Hubs nehmen keinen Schaden durch Schiffskampf-Beschuss (Geschosse ohne Verursacher), sonst ginge mit
-- einem Treffer das ganze Schiff verloren (in Nomad das Mutterschiff). Enterer (mit Verursacher) schon.
-- Hive-Hubs nehmen Schaden: fällt der Hub, ist das Hive-Schiff besiegt (Wunsch des Users).
function combat.on_damaged(event)
  -- Läuft bei jedem Schaden im ganzen Spiel: ohne laufenden Kampf gibt es hier nichts zu tun.
  local all = storage.fights
  if not all or next(all) == nil then return end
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
    -- Hive-Hub: erst ein Hive-Schild (Beschuss ohne Verursacher), dann Zähigkeit je Klasse. Bei 0 bleibt er mit 1
    -- stehen und das Schiff gilt als besiegt (combat.tick). Leben vor einem tödlichen Treffer: zuletzt gemerkt.
    storage.nh_hub_hp = storage.nh_hub_hp or {}
    local id = hub.unit_number
    local dmg = event.final_damage_amount
    local before = event.final_health > 0 and event.final_health + dmg or (storage.nh_hub_hp[id] or hub.max_health)
    if not (event.cause or storage.nh_direct) and event.force and event.force ~= hub.force then
      dmg = shields.absorb_at(hub, dmg)
    end
    local after = before - dmg / combat.toughness(ships.get(platform))
    if after <= 0 then
      after = 1
      storage.nh_hub_down = storage.nh_hub_down or {}
      storage.nh_hub_down[platform.index] = true
    end
    hub.health = after
    storage.nh_hub_hp[id] = after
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
        if ships.is_target_force(force) and not force.get_cease_fire(hp.force)
          and not (entry.spare and (entry.spare[force.name] or 0) > game.tick) then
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
    for _, p in pairs{f.a, f.b} do
      if p.valid then
        -- Hive-Schilde laden nur im Kampf (eigener Takt, ohne Akkus), die Spieler-Schilde oben immer.
        if p.force.name == config.FORCE then shields.charge(p) end
        shields.draw(p)
      end
    end
    combat.alerts(f)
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
            if hive_side.hub then (storage.nh_hub_hp or {})[hive_side.hub.unit_number] = nil end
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
          elseif other.force.name ~= config.FORCE and game.tick >= f.starts_at + config.FIRE_TICKS * 3
            and not armed(other) then
            -- Spielerschiff kann nicht mehr zurückschießen: plündern und abziehen statt es zu zerstören.
            plunder(k, f, hive_side, other, entry)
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
  -- Kampf-Fenster am Hub live nachführen (gui.lua hängt sich hier ein, require-Kreis vermeiden).
  if combat.after_tick then combat.after_tick() end
end

-- Hive-Schild ausgefallen: dem Gegner im Kampf melden (die Hive selbst hat keine Spieler).
shields.on_hive_fail = function(surface, position)
  local platform = surface.platform
  if not platform then return end
  local gps = string.format("[gps=%d,%d,%s]", math.floor(position.x), math.floor(position.y), surface.name)
  for _, f in pairs(fights()) do
    local other = (f.a == platform and f.b) or (f.b == platform and f.a)
    if other and other.valid then other.force.print({"nomad-hive.hive-shield-failed", platform.name, gps}) end
  end
end

-- Lage eines Kampfs aus Sicht von `own` gegen `enemy` (Kampf-Fenster).
function combat.fight_info(own, enemy)
  local f = combat.fight_of(own, enemy)
  if not (f and own.valid and enemy.valid) then return end
  local info = {starts_in = math.max(0, math.ceil((f.starts_at - game.tick) / 60))}
  local hub = enemy.hub
  if hub and hub.valid then info.hub = hub.health / hub.max_health end
  local entry = ships.get(enemy)
  info.toughness = combat.toughness(entry)
  info.turrets = enemy.surface.count_entities_filtered{type = TURRETS, force = enemy.force}
  info.own_turrets = own.surface.count_entities_filtered{type = TURRETS, force = own.force}
  local start = f.start_turrets and f.start_turrets[own.index] or info.own_turrets
  info.lost = math.max(0, start - info.own_turrets)
  if entry and entry.ends_at then info.withdraw = math.max(0, math.ceil((entry.ends_at - game.tick) / 60)) end
  local def = entry and config.SHIPS[entry.kind] and config.SHIPS[entry.kind].boarding
  if def then info.boarding = math.max(0, math.ceil((f.next_boarding - game.tick) / 60)) end
  local gens = shields.generator_list(enemy)
  if #gens > 0 then
    info.shields_up, info.shields_down = 0, 0
    for _, g in pairs(gens) do
      if g.failed or not g.powered or g.buf <= 0 then info.shields_down = info.shields_down + 1
      else info.shields_up = info.shields_up + 1 end
    end
  end
  return info
end

return combat
