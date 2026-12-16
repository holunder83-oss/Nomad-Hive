-- Abstürzende Hive-Flugzeuge (User 2026-12-14: „Bau das Wrack, und dass manchmal kleinere Flugzeuge abstürzen können,
-- die Wracks geben. Manchmal noch ein bisschen bewaffnet“). Zahlen: config.PLANES, Einstellung nh-plane-crashes.
--   Startwrack  beim normalen Absturz-Start (invasions.vanilla_start) liegt ein rauchender Späher etwas abseits: Beute
--               und ein Logbuch, das die Hive vorstellt.
--   Absturz     ab und zu trudelt ein Jäger oder Transporter brennend heran und schlägt in der Nähe auf (nie auf
--               Gebäude). Wrack mit Beute und kurzem Logbuch; manchmal schießen noch Bordgeschütze (wenig Munition, ab Weltraum auch Raketen),
--               beim Transporter auch Überlebende. Der erste Absturz und alle in der Schonfrist: unbewaffnet.
-- storage.nh_planes = {next = {[force] = tick}, count = {[force] = n}, flying = {rec}, wrecks = {w}, start = …}
local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local inv = require("scripts.invasions")
local troops = require("scripts.hive-troops")
local progress = require("scripts.progress")
local loottab = require("scripts.loot-tab")

local planes = {}
local LOG_FRAME = "nh_plane_log"
-- Richtung, in die die Nase des gemalten Wracks zeigt (tools/gfx/planes.py), in Grad ab Norden
local ANGLE = {fighter = {62, -50}, transport = {68, -58}}
local WRECK_NAMES = {}
for _, n in pairs{"fighter-1", "fighter-2", "transport-1", "transport-2", "scout"} do
  WRECK_NAMES[#WRECK_NAMES + 1] = "nh-plane-wreck-" .. n
end

local function data()
  storage.nh_planes = storage.nh_planes or {next = {}, count = {}, flying = {}, wrecks = {}}
  return storage.nh_planes
end

local function minutes(r) return config.often(config.ticks(math.random(r[1], r[2]) * 3600)) end
local function gps(pos, surface)
  return string.format("[gps=%d,%d,%s]", math.floor(pos.x), math.floor(pos.y), surface.name)
end

-- Planetenboden, auf dem Abstürze passieren dürfen (keine Plattform, kein Hive-Platz, keine Arena)
local function ground(surface)
  return surface and surface.valid and not surface.platform and surface.planet
    and not surface.planet.name:find("^nh%-") and true or false
end

-- Wo? Bei einer Figur der Force (man soll es sehen), sonst am Planeten mit den meisten Gebäuden.
local function pick_surface(force)
  local list = {}
  for _, p in pairs(force.connected_players) do
    local c = p.character
    if c and c.valid and ground(c.surface) then list[#list + 1] = c end
  end
  if #list > 0 then
    local c = list[math.random(#list)]
    return c.surface, c.position
  end
  local planet = inv.target_planet(force)
  local s = planet and game.surfaces[planet]
  if ground(s) then return s end
end

-- Steht etwas der Force (außer Figuren und Fahrzeugen) im Umkreis?
-- (zwei Zählungen: invert im Filter dreht auch die Force um)
local MOBILE = {"character", "car", "spider-vehicle", "unit", "combat-robot", "construction-robot", "logistic-robot"}
local function near_base(surface, force, at, gap)
  local all = surface.count_entities_filtered{position = at, radius = gap, force = force}
  return all > 0 and all > surface.count_entities_filtered{position = at, radius = gap, force = force, type = MOBILE}
end

-- Höchster Eintrag {ab Stufe, Wert}, der für die Stufe gilt
local function by_tier(list, tier)
  local v
  for _, s in ipairs(list) do if tier >= s[1] then v = s[2] end end
  return v
end

-- Geschütze, die es auf dieser Fortschrittsstufe gibt; dazu ihr größter Mindestabstand zur Basis
local function arsenal(tier)
  local list, gap = {}, 0
  for _, g in pairs(config.PLANES.guns) do
    if tier >= g.tier and prototypes.entity[g.name] then
      for _ = 1, g.weight do list[#list + 1] = g end
      gap = math.max(gap, g.gap)
    end
  end
  return list, gap
end

-- Freie Stelle im Abstand dist um pos: erzeugter Boden, kein Wasser, keine Gebäude der Force, keine Nester in der Nähe
local function free_spot(surface, force, pos, dist, radius, tries, generate, gap)
  for _ = 1, tries do
    local a, d = math.random() * 2 * math.pi, math.random(dist[1], dist[2])
    local at = {x = math.floor(pos.x + math.cos(a) * d), y = math.floor(pos.y + math.sin(a) * d)}
    local area = {{at.x - radius, at.y - radius}, {at.x + radius, at.y + radius}}
    if generate then
      surface.request_to_generate_chunks(at, 2)
      surface.force_generate_chunk_requests()
    end
    if surface.is_chunk_generated({math.floor(at.x / 32), math.floor(at.y / 32)})
      and surface.count_tiles_filtered{area = area, collision_mask = "water_tile"} == 0
      and surface.count_entities_filtered{area = area, force = force, limit = 1} == 0
      and not (gap and near_base(surface, force, at, gap))
      and surface.count_entities_filtered{position = at, radius = config.PLANES.enemy_gap, force = "enemy",
        type = {"unit-spawner", "turret"}, limit = 1} == 0 then
      return at
    end
  end
end

-- ===== Wrack =====

local function clear_ground(surface, at, r)
  for _, e in pairs(surface.find_entities_filtered{position = at, radius = r, type = {"tree", "simple-entity", "cliff"}}) do
    if e.valid and e.force.name == "neutral" then
      if e.type == "tree" then e.die() else e.destroy() end
    end
  end
end

local function fill(chest, items)
  local i = chest.get_inventory(defines.inventory.chest)
  for _, it in pairs(items) do
    if prototypes.item[it.name] then pcall(i.insert, {name = it.name, count = it.count, quality = it.quality}) end
  end
end

local function loot(force, kind, start)
  local C = config.PLANES
  local out = {}
  if start then for _, it in pairs(C.start.loot) do out[#out + 1] = it end end
  for _ = 1, C.rolls[kind] do
    for _, it in pairs(inv.early_loot(force, kind == "fighter" and "combat" or nil)) do out[#out + 1] = it end
  end
  if progress.tier(force) >= C.core_tier and math.random() < C.core_chance then
    out[#out + 1] = {name = "nh-hive-core", count = 1}
  end
  return loottab.resolve(force, out)
end

-- Bordgeschütze (wenig Munition) und Überlebende neben dem Wrack
local function arm(surface, at, force, kind)
  local C, tier = config.PLANES, progress.tier(force)
  local guns, units = 0, 0
  local list = arsenal(tier)
  for _ = 1, by_tier(C.gun_count[kind], tier) do
    local gun = list[math.random(#list)]
    local a = math.random() * 2 * math.pi
    local p = surface.find_non_colliding_position(gun.name, {at.x + math.cos(a) * 4, at.y + math.sin(a) * 3.5}, 6, 0.5)
    local g = p and surface.create_entity{name = gun.name, position = p, force = config.FORCE}
    if g then
      g.insert{name = by_tier(gun.ammo, tier), count = math.random(gun.count[1], gun.count[2])}
      guns = guns + 1
    end
  end
  if kind == "transport" and math.random() < C.survivor_chance then
    for _ = 1, C.survivors + math.floor(tier / 2) do
      local name = troops.pick(tier, "soldier", tier == 0)
      local p = surface.find_non_colliding_position(name, at, 12, 0.5)
      local u = p and surface.create_entity{name = name, position = p, force = config.FORCE}
      if u and u.commandable then
        units = units + 1
        u.commandable.set_command{type = defines.command.wander, radius = 8, distraction = defines.distraction.by_enemy}
      end
    end
  end
  return guns, units
end

-- Wrack hinstellen. opts: armed, start (Startwrack). Gibt den Eintrag zurück.
local function place_wreck(force, surface, at, kind, variant, opts)
  local C = config.PLANES
  local name = "nh-plane-wreck-" .. (kind == "scout" and "scout" or kind .. "-" .. variant)
  clear_ground(surface, at, kind == "scout" and 9 or 6)
  local p = surface.find_non_colliding_position(name, at, 12, 0.5)
  local e = p and surface.create_entity{name = name, position = p, force = "neutral"}
  if not e then return end
  fill(e, loot(force, kind, opts.start))
  -- Flammen am Rand, damit das Wrack zu sehen bleibt
  local big = kind == "scout"
  for k = 1, big and 4 or 2 do
    local a = (k + math.random() * 0.6) * (big and 1.57 or 3.14)
    surface.create_entity{name = "nh-plane-fire", force = "neutral",
      position = {p.x + math.cos(a) * (big and 4.2 or 2.4), p.y + math.sin(a) * (big and 2.8 or 1.5)}}
  end
  local guns, units = 0, 0
  if opts.armed then guns, units = arm(surface, p, force, kind) end
  local w = {entity = e, force = force.index, at = {x = p.x, y = p.y}, surface = surface, kind = kind, start = opts.start,
    log = opts.start and "start" or tostring(math.random(C.logs)), guns = guns, units = units,
    smoke_until = game.tick + C.smoke * 3600}
  local list = data().wrecks
  list[#list + 1] = w
  return w
end

-- ===== Anflug =====

-- Flugzeug abstürzen lassen. opts: kind, armed (nil = würfeln). true, wenn es fliegt.
function planes.launch(force, opts)
  opts = opts or {}
  local C, d = config.PLANES, data()
  local surface, near = pick_surface(force)
  if not surface then return false, "no-surface" end
  local n = d.count[force.index] or 0
  local armed = opts.armed
  if armed == nil then armed = n > 0 and not config.in_grace() and math.random() < C.armed end
  local at
  if armed then
    -- so weit weg, dass die Bordgeschütze die Basis nicht erreichen; sonst kommt die Maschine unbewaffnet
    local _, gap = arsenal(progress.tier(force))
    local from = near or inv.landing_site(force, surface, 7, C.distance)
    for k = 0, 5 do  -- große Basis: schrittweise weiter außen suchen
      if at or not from then break end
      at = free_spot(surface, force, from, {C.distance[1] + k * 30, C.distance[2] + gap + k * 30}, 7, 10, nil, gap)
    end
    if not at then armed = false end
  end
  if not at and near then at = free_spot(surface, force, near, C.distance, 7, 30) end
  if not at then at = inv.landing_site(force, surface, 7, C.distance) end
  if not at then return false, "no-site" end
  local kind = opts.kind or (math.random() < C.transport and "transport" or "fighter")
  if not ANGLE[kind] then kind = "fighter" end
  local variant = math.random(2)
  local deg = ANGLE[kind][variant] + math.random(-12, 12)
  d.count[force.index] = n + 1
  d.flying[#d.flying + 1] = {force = force.index, surface = surface, at = {x = at.x, y = at.y}, kind = kind,
    variant = variant, armed = armed, start = game.tick, dir = math.rad(deg), phase = math.random() * 6}
  return true
end

local function impact(rec)
  local surface, at = rec.surface, rec.at
  local force = game.forces[rec.force]
  if not force then return end
  -- inzwischen dort gebaut? Dann verglüht die Maschine knapp darüber (nie auf Gebäude stürzen)
  if surface.count_entities_filtered{position = at, radius = 6, force = force, limit = 1} > 0 then
    surface.create_entity{name = "big-explosion", position = at}
    return
  end
  surface.create_entity{name = "massive-explosion", position = at}
  surface.create_entity{name = "medium-scorchmark-tintable", position = at, force = "neutral"}
  surface.play_sound{path = "nh-pod-impact", position = at}
  local w = place_wreck(force, surface, at, rec.kind, rec.variant, {armed = rec.armed})
  if not w then return end
  force.chart(surface, {{at.x - 20, at.y - 20}, {at.x + 20, at.y + 20}})
  local key = (w.guns + w.units) > 0 and "nomad-hive.plane-crash-armed" or "nomad-hive.plane-crash"
  config.tell(force, {key, {"nomad-hive.plane-" .. rec.kind}, gps(w.at, surface)})
end

local function drop(rec)
  for _, k in pairs{"body", "shadow", "light"} do
    if rec[k] and rec[k].valid then rec[k].destroy() end
  end
end

-- Ein Tick Flug: gerade Bahn am Boden, Höhe sinkt immer schneller, die Maschine trudelt; Rauchfahne
local function step(rec)
  local C, surface = config.PLANES, rec.surface
  local t = game.tick - rec.start
  local k = t / C.flight
  if k >= 1 then
    drop(rec)
    impact(rec)
    return true
  end
  local dx, dy = math.sin(rec.dir), -math.cos(rec.dir)
  local left = C.path * (1 - k)
  local gx, gy = rec.at.x - dx * left, rec.at.y - dy * left
  local alt = C.height * (1 - k ^ 1.8)
  local roll = math.sin(t * 0.11 + rec.phase)
  local pos = {gx + roll * 0.5, gy - alt}
  local o = (rec.dir + roll * 0.16) / (2 * math.pi) % 1
  if not rec.body then
    local s = "nh-plane-" .. rec.kind
    rec.shadow = rendering.draw_sprite{sprite = s .. "-shadow", surface = surface, target = {gx + alt * 0.6, gy + alt * 0.1},
      orientation = o, render_layer = "air-object"}
    rec.body = rendering.draw_sprite{sprite = s, surface = surface, target = pos, orientation = o, render_layer = "air-object"}
    rec.light = rendering.draw_light{sprite = "utility/light_medium", surface = surface, target = pos, scale = 1.6,
      intensity = 0.8, color = {r = 1, g = 0.5, b = 0.2}}
  elseif rec.body.valid and rec.shadow.valid and rec.light.valid then
    rec.body.target, rec.body.orientation = pos, o
    rec.shadow.target, rec.shadow.orientation = {gx + alt * 0.6, gy + alt * 0.1}, o
    rec.light.target = pos
  end
  if t % 2 == 0 then surface.create_trivial_smoke{name = "nh-plane-smoke", position = {pos[1] - dx, pos[2] - dy}} end
  if t % 45 == 5 then surface.create_entity{name = "explosion", position = pos} end
  if t % 70 == 0 then surface.play_sound{path = "nh-pod-jet", position = pos} end
  return false
end

function planes.on_tick()
  local d = storage.nh_planes
  if not d then return end
  for i = #d.flying, 1, -1 do
    local rec = d.flying[i]
    if not (rec.surface and rec.surface.valid) or step(rec) then table.remove(d.flying, i) end
  end
  if game.tick % 6 == 0 then
    for _, w in pairs(d.wrecks) do
      if game.tick < w.smoke_until and w.entity.valid then
        w.surface.create_trivial_smoke{name = "nh-plane-smoke",
          position = {w.at.x + math.random(-12, 12) / 10, w.at.y - 0.5 + math.random(-6, 6) / 10}}
      end
    end
  end
end

-- ===== Ablauf (alle 5 s) =====

-- Startwrack: je Spielstand einmal, nur in der ersten Stunde eines neuen Spiels mit Absturz-Start
local function start_tick(d, force)
  local S = config.PLANES.start
  if d.start == nil then
    local surface = game.surfaces.nauvis
    if not surface or not inv.vanilla_start() or game.tick > S.until_tick then d.start = false return end
    d.start_tries = (d.start_tries or 0) + 1
    -- je Durchlauf nur eine Stelle prüfen (Karte erzeugen kostet), nach vielen Versuchen näher heran
    local at = free_spot(surface, force, force.get_spawn_position(surface), d.start_tries > 12 and S.near or S.distance,
      10, 1, true)
    if at then
      local w = place_wreck(force, surface, at, "scout", 1, {start = true})
      d.start = w and {at = w.at} or false
    elseif d.start_tries > 30 then
      d.start = false
    end
  elseif d.start and not d.start.told and game.tick >= S.tell * 3600 then
    d.start.told = true
    local at, surface = d.start.at, game.surfaces.nauvis
    force.chart(surface, {{at.x - 24, at.y - 24}, {at.x + 24, at.y + 24}})
    config.tell(force, {"nomad-hive.plane-start", gps(at, surface)})
  end
end

function planes.tick()
  local d = data()
  local C = config.PLANES
  if config.opt("plane-crashes") then
    for _, force in pairs(game.forces) do
      if ships.is_target_force(force) and #force.connected_players > 0 then
        start_tick(d, force)
        local at = d.next[force.index]
        if not at then
          d.next[force.index] = game.tick + minutes(C.first)
        elseif game.tick >= at then
          d.next[force.index] = game.tick + minutes(C.every)
          local open = 0
          for _, w in pairs(d.wrecks) do if w.force == force.index then open = open + 1 end end
          if open < C.max_open then planes.launch(force) end
        end
      end
    end
  end
  for i = #d.wrecks, 1, -1 do
    local w = d.wrecks[i]
    local force = game.forces[w.force]
    local chest = w.entity.valid and w.entity.get_inventory(defines.inventory.chest)
    if not (chest and force) or chest.is_empty() then
      -- geplündert oder abgebaut: keine Markierung mehr (das leere Wrack bleibt als Deko, abbaubar)
      if w.tag and w.tag.valid then w.tag.destroy() end
      table.remove(d.wrecks, i)
    elseif not w.tagged and (not w.start or (d.start and d.start.told)) then
      -- geht erst, wenn die Stelle kartiert ist; nur einmal (löscht der Spieler sie, bleibt sie weg)
      local ok, tag = pcall(force.add_chart_tag, w.surface, {position = w.at,
        icon = {type = "entity", name = w.entity.name}})  -- text nimmt keine übersetzbaren Texte → nur Symbol
      if ok and tag then w.tag, w.tagged = tag, true end
    end
  end
end

-- ===== Logbuch (rechts neben dem geöffneten Wrack) =====

function planes.on_opened(event)
  local e = event.entity
  if not (e and e.valid and e.name:find("^nh%-plane%-wreck")) then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  local old = player.gui.relative[LOG_FRAME]
  if old then old.destroy() end
  local entry
  for _, w in pairs(data().wrecks) do if w.entity == e then entry = w end end
  if not entry then return end
  local frame = player.gui.relative.add{type = "frame", name = LOG_FRAME, direction = "vertical",
    caption = {"nomad-hive.plane-log-title"},
    anchor = {gui = defines.relative_gui_type.container_gui, position = defines.relative_gui_position.right,
      names = WRECK_NAMES}}
  local inner = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  local label = inner.add{type = "label", caption = {"nomad-hive.plane-log-" .. entry.log}}
  label.style.single_line = false
  label.style.maximal_width = 340
end

-- ===== Test (Remote) =====

function planes.start_wreck(force)
  local d, s = data(), game.surfaces.nauvis
  local at = free_spot(s, force, force.get_spawn_position(s), config.PLANES.start.distance, 10, 20, true)
  local w = at and place_wreck(force, s, at, "scout", 1, {start = true})
  if w then d.start = {at = w.at} end
  return w and w.at
end

function planes.status()
  local d = data()
  local out = {flying = #d.flying, start = d.start, next = d.next, wrecks = {}}
  local rec = d.flying[1]
  if rec and rec.body and rec.body.valid then out.pos = rec.body.target.position end  -- für Testbilder
  for _, w in pairs(d.wrecks) do
    if w.entity.valid then
      out.wrecks[#out.wrecks + 1] = {name = w.entity.name, at = w.at, guns = w.guns, units = w.units, log = w.log,
        tag = w.tag and w.tag.valid or false, items = w.entity.get_inventory(defines.inventory.chest).get_contents()}
    end
  end
  return out
end

return planes
