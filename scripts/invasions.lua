-- Invasionen (Wunsch des Users): Die Hive greift Planeten an, auf denen die Force baut. Drei Arten:
--   pods    – Landekapseln fallen vom Himmel, heraus kommen Soldaten und Drohnen.
--   crash   – ein Hive-Schiff stürzt per T.H.U.D-Notlandung ab; was übrig bleibt, kämpft, Überlebende schwärmen aus.
--   landing – ein Hive-Schiff landet weich per T.H.U.D und wird zum Vorposten mit Kasernen, der Wellen schickt.
-- Gelandete/abgestürzte Schiffe sind Vorposten (storage.nh_outposts): Munition unbegrenzt, Wellen aufs nächste
-- Ziel, zerstört (keine Geschütze, keine Kaserne) = etwas Beute.

local prof = require("scripts.prof")
local config = require("scripts.config")
local lootpool = require("scripts.loot-pool")
local troops = require("scripts.hive-troops")
local ships = require("scripts.hive-ships")
local veh = require("scripts.hive-vehicles")
local lootfly = require("scripts.loot-fly")
local progress = require("scripts.progress")
local erm = require("scripts.erm-missions")
local droppods = require("scripts.drop-pods")
local menace = require("scripts.menace")

-- Mengen-Faktor der Force (config.INVASION.scale): wächst mit Fortschritt und Bedrohung
local function horde(force)
  local s = config.INVASION.scale
  if not (force and force.valid) then return 1 end
  return math.min(s.max, 1 + s.per_tier * progress.tier(force) + s.per_menace * menace.level(force))
end
local function more(n, m) return math.max(1, math.floor(n * m + 0.5)) end
local function pod_count(n, m) return math.min(config.INVASION.scale.max_pods, more(n, m)) end

-- Normaler Absturz-Start ohne Schiff: Start „vanilla“ oder „nomad“ ohne die Mod Nomad (scripts/start.lua).
local function vanilla_start()
  local st = storage.nh_start
  return st ~= nil and (st.mode == "vanilla" or st.no_nomad == true)
end

local inv = {}
inv.vanilla_start = vanilla_start

local BUILDINGS = {"assembling-machine", "furnace", "mining-drill", "lab", "ammo-turret", "electric-turret",
  "roboport", "rocket-silo", "radar", "boiler", "generator", "reactor", "agricultural-tower"}
local WRECKS = {"crash-site-spaceship-wreck-small-1", "crash-site-spaceship-wreck-small-2",
  "crash-site-spaceship-wreck-small-3"}

-- Gemerkte Invasions-Einheiten (statt jede Oberfläche ganz zu durchsuchen – teuer auf großen Karten).
local function raiders()
  storage.nh_raiders = storage.nh_raiders or {}
  storage.nh_raider_set = storage.nh_raider_set or {}
  return storage.nh_raiders, storage.nh_raider_set
end

local function track(units)
  local list, set = raiders()
  for _, u in pairs(units) do
    if u.valid and u.unit_number and not set[u.unit_number] then
      set[u.unit_number] = true
      list[#list + 1] = u
    end
  end
  return units
end
inv.track = track

local function outposts()
  storage.nh_outposts = storage.nh_outposts or {}
  return storage.nh_outposts
end

local function gps(pos, surface)
  return string.format("[gps=%d,%d,%s]", math.floor(pos.x), math.floor(pos.y), surface.name)
end

-- Gebäude der Force auf dem Planeten (Boden, keine Plattform).
function inv.ground_count(force, planet)
  local surface = game.surfaces[planet]
  if not (surface and surface.valid and not surface.platform) then return 0 end
  return surface.count_entities_filtered{force = force, type = BUILDINGS}
end

-- Zielplanet einer Invasion: der Planet mit den meisten Gebäuden der Force, dessen Hive noch lebt.
function inv.target_planet(force)
  local best, n = nil, 0
  for _, parent in ipairs(config.HIVE_ORDER) do
    if game.planets[parent] then
      local c = inv.ground_count(force, parent)
      if c > n then best, n = parent, c end
    end
  end
  return best
end

-- Freier Platz in `dist` Feldern um ein zufälliges Gebäude der Force: kein Gebäude der Force im Radius `radius`,
-- kein Wasser/Lava.
local MOBILE = {character = true, car = true, ["spider-vehicle"] = true, locomotive = true, ["cargo-wagon"] = true,
  ["fluid-wagon"] = true, ["artillery-wagon"] = true, unit = true, ["combat-robot"] = true, ["construction-robot"] = true,
  ["logistic-robot"] = true, ["entity-ghost"] = true, ["tile-ghost"] = true}

-- Anker: Gebäude der Force, sonst irgendein festes Bauwerk von ihr (Kiste, Band, Mast ...).
-- Leistung (User, 2026-12-02): alle Gebäude einer großen Basis in eine Liste zu holen kostete ~50 ms je Invasion.
-- Jetzt Stichprobe: zufällige erzeugte Chunks, je ein Gebäude (höchstens 20 Anker); erst wenn das nichts findet
-- (Basis winzig gegen die Karte), eine begrenzte Suche über den ganzen Planeten.
local function anchors_of(force, surface)
  local list = {}
  for _ = 1, 400 do
    local c = surface.get_random_chunk()
    if not c then break end
    local area = {{c.x * 32, c.y * 32}, {c.x * 32 + 32, c.y * 32 + 32}}
    local e = surface.find_entities_filtered{area = area, force = force, type = BUILDINGS, limit = 1}[1]
    if e then
      list[#list + 1] = e
      if #list >= 20 then break end
    end
  end
  if #list > 0 then return list end
  list = surface.find_entities_filtered{force = force, type = BUILDINGS, limit = 500}
  if #list > 0 then return list end
  list = {}
  for _, e in pairs(surface.find_entities_filtered{force = force, limit = 500}) do
    if not MOBILE[e.type] then list[#list + 1] = e end
  end
  return list
end

local function landing_site(force, surface, radius, dist)
  local anchors = anchors_of(force, surface)
  if #anchors == 0 then return nil, "no-buildings" end
  for _ = 1, 30 do
    local anchor = anchors[math.random(#anchors)]
    local a = math.random() * 2 * math.pi
    local d = math.random(dist[1], dist[2])
    local pos = {x = anchor.position.x + math.cos(a) * d, y = anchor.position.y + math.sin(a) * d}
    local area = {{pos.x - radius, pos.y - radius}, {pos.x + radius, pos.y + radius}}
    surface.request_to_generate_chunks(pos, math.ceil(radius / 32) + 1)
    surface.force_generate_chunk_requests()
    if surface.count_entities_filtered{area = area, force = force} == 0
      and surface.count_tiles_filtered{area = area, collision_mask = "water_tile"} == 0 then
      return {x = 2 * math.floor(pos.x / 2 + 0.5), y = 2 * math.floor(pos.y / 2 + 0.5)}
    end
  end
  return nil, "no-site"
end

local OWN_WRECKS = {}
for _, w in pairs(WRECKS) do OWN_WRECKS[w] = true end

inv.landing_site = landing_site  -- auch für Abstürze (scripts/plane-crash.lua)

-- Nächstes festes Bauwerk einer Gegner-Force (auch Öfen, Bänder, Masten – Wunsch des Users).
local function nearest_structure(surface, from, radius, taken)
  local best, bd
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) then
      -- höchstens 80 je Suchring (dichte Basen): nicht exakt das nächste, aber nah genug und billig.
      -- Leistung (User, 2026-12-02): mit 400 kostete jede Suche ~1 ms, bei 10 Trupps 10–15 ms in einem Tick.
      for _, e in pairs(surface.find_entities_filtered{position = from, radius = radius, force = force, limit = 80}) do
        -- nur Ziele mit Lebenspunkten (die fliegende Silo-Rakete z. B. ist zerstörbar, aber nicht angreifbar)
        local id = e.unit_number
        if not (taken and id and taken[id]) and not MOBILE[e.type] and e.is_entity_with_health and e.destructible then
          local dx, dy = e.position.x - from.x, e.position.y - from.y
          local d = dx * dx + dy * dy
          if not bd or d < bd then best, bd = e, d end
        end
      end
    end
  end
  return best, bd
end

-- Nächstes Ziel: das nächste Bauwerk oder militärische Ziel (Geschütz, Figur) einer Gegner-Force, egal ob es
-- schießt. Sucht immer weiter, bis etwas gefunden ist (config.INVASION.search).
-- Gibt das Ziel und true zurück, wenn es militärisch ist (dann Gebiet angreifen, sonst genau dieses Gebäude).
local function target_forces()
  local list = {}
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) then list[#list + 1] = force end
  end
  return list
end

-- Nächstes militärisches Ziel (Geschütz, Figur ...) einer Spieler-Force – Beißer und Nester zählen nicht als
-- Ziel (die Hive sucht sie nicht, wehrt sich aber, wenn sie angegriffen wird).
local function nearest_military(surface, from, radius, forces)
  local best, bd
  for _, e in pairs(surface.find_entities_filtered{position = from, radius = radius, force = forces,
    is_military_target = true}) do
    if e.valid then
      local dx, dy = e.position.x - from.x, e.position.y - from.y
      local d = dx * dx + dy * dy
      if not bd or d < bd then best, bd = e, d end
    end
  end
  return best, bd
end

-- Truppen zuerst (User, 2026-11-30): Einheiten, Spielfiguren und besetzte Fahrzeuge einer Gegner-Force in
-- TROOP_RANGE Feldern gehen vor Gebäuden. Leere Fahrzeuge zählen nicht als Truppe.
local TROOP_RANGE = 40
local TROOP_TYPES = {"unit", "character", "car", "spider-vehicle"}
local function nearest_troop(surface, from, forces)
  local best, bd
  for _, e in pairs(surface.find_entities_filtered{position = from, radius = TROOP_RANGE, force = forces,
    type = TROOP_TYPES, limit = 60}) do
    if e.valid and ((e.type ~= "car" and e.type ~= "spider-vehicle") or e.get_driver() or e.get_passenger()) then
      local dx, dy = e.position.x - from.x, e.position.y - from.y
      local d = dx * dx + dy * dy
      if not bd or d < bd then best, bd = e, d end
    end
  end
  return best
end

-- `max` (optional): nicht weiter suchen (Wachen mit Leine – Leistung, User 2026-12-02: Spinnen-Wachen ohne Ziel
-- suchten alle 5 s bis 10 000 Felder weit und verwarfen das Ergebnis dann, bis zu 225 ms je Durchlauf).
local function nearest_target(surface, from, taken, max)
  local forces = target_forces()
  if #forces == 0 then return end
  local troop = nearest_troop(surface, from, forces)
  if troop then return troop, true end
  for _, radius in ipairs(config.INVASION.search) do
    if max and radius > max then radius = max end
    local military, md = nearest_military(surface, from, radius, forces)
    local building, bd = nearest_structure(surface, from, radius, taken)
    if military and (not building or md <= bd) then return military, true end
    if building then return building, false end
    if max and radius >= max then return end
  end
end

-- Einheiten aufs nächste Ziel schicken (als Gruppe). Gebäude ohne Waffen werden gezielt angegriffen
-- (Gruppen mit "Gebiet angreifen" ließen Bänder und Öfen sonst stehen); ist es weg, sucht regroup das nächste.
local function attack(surface, units, from, taken)
  if #units == 0 then return end
  local target, military = nearest_target(surface, from, taken)
  if not target then
    -- Nichts mehr da: eine Minute lang nicht mehr weit suchen (teuer).
    storage.nh_no_target = storage.nh_no_target or {}
    storage.nh_no_target[surface.index] = game.tick + 3600
    return
  end
  if taken and target.unit_number then taken[target.unit_number] = true end
  local group = surface.create_unit_group{position = from, force = config.FORCE}
  for _, u in pairs(units) do
    if u.valid then pcall(group.add_member, u) end
  end
  if military then
    group.set_command{type = defines.command.attack_area, destination = target.position, radius = 30,
      distraction = defines.distraction.by_anything}
  else
    local ok = pcall(group.set_command, {type = defines.command.attack, target = target,
      distraction = defines.distraction.by_enemy})
    if not ok then
      group.set_command{type = defines.command.attack_area, destination = target.position, radius = 20,
        distraction = defines.distraction.by_anything}
    end
  end
  group.start_moving()
  -- Trupp merken: Ziel und letzte Bewegung, damit regroup festhängende Trupps erkennt.
  storage.nh_squads = storage.nh_squads or {}
  local t = target.type
  storage.nh_squads[group.unique_id] = {group = group, target = target, military = military,
    troop = (t == "unit" or t == "character" or t == "car" or t == "spider-vehicle") or nil,
    pos = group.position, since = game.tick}
end
inv.attack = attack

-- Ist dieser Trupp fertig oder hängt er fest? (Ziel weg, Auftrag beendet, oder 20 s nicht bewegt, ohne zu kämpfen.)
local FIGHTING = {[defines.group_state.attacking_target] = true, [defines.group_state.attacking_distraction] = true}
local function squad_done(group)
  if not (group and group.valid) then return true end
  if group.state == defines.group_state.finished or group.state == defines.group_state.wander_in_group
    or not group.command then return true end
  local sq = storage.nh_squads and storage.nh_squads[group.unique_id]
  if not sq then return true end  -- fremde Gruppe (z. B. alte Welle): übernehmen
  if not sq.military and not (sq.target and sq.target.valid) then return true end
  local p = group.position
  if (p.x - sq.pos.x) ^ 2 + (p.y - sq.pos.y) ^ 2 > 4 then
    sq.pos, sq.since = p, game.tick
  elseif not FIGHTING[group.state] and game.tick - sq.since > config.INVASION.stuck_ticks then
    return true
  end
  return false
end

-- Alle 5 s: Jede Hive-Einheit auf einem Planeten der Spieler (nicht an Hive-Orten, dort verteidigt die Basis)
-- ohne Trupp, mit fertigem oder festhängendem Trupp sucht sich ein neues Ziel. Erfasst Kapsel-Einheiten,
-- Überlebende, Wellen der Vorposten und was die Kasernen der Vorposten von selbst ausspucken.
-- Beißer und Hive sind Feinde (Wunsch des Users). Wird hier laufend gesetzt, weil control.hive_force beim
-- Konfigurationswechsel noch Waffenruhe einträgt.
local function relations()
  local hive, enemy = game.forces[config.FORCE], game.forces["enemy"]
  if not (hive and enemy) then return end
  local fight = config.INVASION.biters_fight and config.opt("biters-fight")
  if hive.get_cease_fire(enemy) == fight then hive.set_cease_fire(enemy, not fight) end
  if enemy.get_cease_fire(hive) == fight then enemy.set_cease_fire(hive, not fight) end
end
inv.relations = relations

-- Kommt ein Hive-Trupp in mittlere Entfernung (config.INVASION.nest_alert) zu einem Beißernest, stürzen sich
-- die Beißer um das Nest auf ihn (je Nest höchstens alle 20 s).
local function nest_alert()
  local cfg = config.INVASION
  if not (cfg.biters_fight and config.opt("biters-fight")) then return end
  storage.nh_nest_alert = storage.nh_nest_alert or {}
  local alerted = storage.nh_nest_alert
  for _, sq in pairs(storage.nh_squads or {}) do
    local g = sq.group
    if g and g.valid and (sq.nest_at or 0) <= game.tick and #g.members > 0 then
      sq.nest_at = game.tick + 900
      local surface, p = g.surface, g.position
      for _, nest in pairs(surface.find_entities_filtered{type = "unit-spawner", force = "enemy", position = p,
        radius = cfg.nest_alert}) do
        local id = nest.unit_number
        if (alerted[id] or 0) <= game.tick then
          alerted[id] = game.tick + 1200
          for _, biter in pairs(surface.find_entities_filtered{type = "unit", force = "enemy",
            position = nest.position, radius = cfg.nest_guard, limit = 40}) do
            local c = biter.commandable
            if c and not c.parent_group then
              pcall(c.set_command, {type = defines.command.attack_area, destination = p, radius = 25,
                distraction = defines.distraction.by_enemy})
            end
          end
        end
      end
    end
  end
  for id, t in pairs(alerted) do
    if t <= game.tick then alerted[id] = nil end
  end
end

inv.nearest_target = function(surface, from, max) return (nearest_target(surface, from, nil, max)) end


function inv.regroup()
  prof.timed("r:relations", relations)
  prof.timed("r:nest_alert", nest_alert)
  prof.timed("r:veh", veh.tick, inv.nearest_target)
  -- Einheiten um Vorposten (auch die, die deren Kasernen von selbst ausspucken) dazunehmen.
  for _, o in pairs(storage.nh_outposts or {}) do
    if o.surface and o.surface.valid then
      local r = o.radius + 60
      track(o.surface.find_entities_filtered{type = "unit", force = config.FORCE,
        area = {{o.at.x - r, o.at.y - r}, {o.at.x + r, o.at.y + r}}})
    end
  end
  local by_surface = {}
  local checked = {}
  local list, set = raiders()
  for i = #list, 1, -1 do
    local u = list[i]
    if not u.valid then
      table.remove(list, i)
    else
      local surface = u.surface
      do
        local c = u.commandable
        local g = c and c.parent_group
        local free
        if not g then
          free = true
        else
          local id = g.valid and g.unique_id or 0
          if checked[id] == nil then checked[id] = squad_done(g) end
          free = checked[id]
        end
        if free then
          if g and g.valid and checked[g.unique_id] then
            if storage.nh_squads then storage.nh_squads[g.unique_id] = nil end
            pcall(g.destroy)
          end
          local bucket = by_surface[surface.index] or {}
          by_surface[surface.index] = bucket
          bucket[#bucket + 1] = u
        end
      end
    end
  end
  -- Menge der Nummern gelegentlich neu aufbauen (tote Einheiten).
  if game.tick % 18000 < 300 then
    local fresh = {}
    for _, u in pairs(list) do if u.valid and u.unit_number then fresh[u.unit_number] = true end end
    storage.nh_raider_set = fresh
  end
  -- Verwaiste Trupp-Einträge aufräumen.
  -- Trupps auf dem Weg zu einem Gebäude drehen ab, wenn gegnerische Truppen in Reichweite sind.
  local forces
  for id, sq in pairs(storage.nh_squads or {}) do
    if not (sq.group and sq.group.valid) then
      storage.nh_squads[id] = nil
    elseif not (sq.troop and sq.target and sq.target.valid) then
      forces = forces or target_forces()
      local troop = #forces > 0 and nearest_troop(sq.group.surface, sq.group.position, forces)
      if troop then
        sq.target, sq.military, sq.troop = troop, true, true
        sq.pos, sq.since = sq.group.position, game.tick
        pcall(sq.group.set_command, {type = defines.command.attack_area, destination = troop.position, radius = 20,
          distraction = defines.distraction.by_anything})
      else
        sq.troop = nil
      end
    end
  end
  storage.nh_no_target = storage.nh_no_target or {}
  -- Trupps bilden, aber erst inv.dispatch schickt sie los – verteilt über die nächsten Sekunden statt alle in
  -- diesem Tick (Leistung, User 2026-12-02).
  local queue = {}
  for index, list in pairs(by_surface) do
    if (storage.nh_no_target[index] or 0) <= game.tick then
      -- grob in Haufen teilen: je Einheit ihr eigener Ausgangspunkt, Nachbarn in 30 Feldern gehen mit
      -- Trupps aus bis zu config.INVASION.squad nahen Einheiten, jeder Trupp ein anderes Ziel.
      local done = {}
      for _, u in pairs(list) do
        if not done[u.unit_number] then
          local pack = {}
          for _, v in pairs(list) do
            if #pack < config.INVASION.squad and not done[v.unit_number]
              and (v.position.x - u.position.x) ^ 2 + (v.position.y - u.position.y) ^ 2 < 900 then
              pack[#pack + 1] = v
              done[v.unit_number] = true
            end
          end
          queue[#queue + 1] = {surface = index, units = pack, from = u.position}
        end
      end
    end
  end
  storage.nh_dispatch = {queue = queue, next = 1, taken = {}}
end

-- Jede Sekunde: höchstens DISPATCH Trupps aus der Warteschlange von regroup losschicken.
local DISPATCH = 4
function inv.dispatch()
  local d = storage.nh_dispatch
  if not d then return end
  local sent = 0
  while sent < DISPATCH and d.queue[d.next] do
    local job = d.queue[d.next]
    d.next = d.next + 1
    local surface = game.surfaces[job.surface]
    if surface and (storage.nh_no_target[job.surface] or 0) <= game.tick then
      local units = {}
      for _, u in pairs(job.units) do
        local c = u.valid and u.commandable
        -- inzwischen schon in einem anderen Trupp? dann nicht anfassen
        if c and not c.parent_group then units[#units + 1] = u end
      end
      if #units > 0 then
        attack(surface, units, units[1].position, d.taken)
        sent = sent + 1
      end
    end
  end
  if not d.queue[d.next] then storage.nh_dispatch = nil end
end

-- track: siehe oben (gemerkte Invasions-Einheiten).

local function spawn_units(surface, pos, count)
  local units = {}
  for i = 1, count do
    local name = troops.pick(nil, (i % 3 == 0) and "drone" or "soldier")
    local p = surface.find_non_colliding_position(name, pos, 10, 0.5)
    local u = p and surface.create_entity{name = name, position = p, force = config.FORCE}
    if u then units[#units + 1] = u end
  end
  return units
end

local land_pod  -- unten

-- Landekapseln abwerfen: dieselbe Kapsel wie beim Bodenabwurf der Spieler (scripts/drop-pods.lua, Stufe C,
-- User 2026-12-06: „einheitlich“). Fallen nacheinander aus dem Orbit, landen um `site` herum; was aussteigt,
-- bestimmt land_pod beim Öffnen (Überfall-Anteil, Fahrzeug oder Trupp).
local function drop_pods(surface, site, count, bonus)
  storage.nh_pod_bonus = storage.nh_pod_bonus or {}
  storage.nh_pod_bonus[surface.index] = bonus or 0
  local delay = 0
  for _ = 1, count do
    local want = {x = site.x + math.random(-14, 14), y = site.y + math.random(-14, 14)}
    local at = surface.find_non_colliding_position("nh-ground-pod", want, 10, 1) or want
    droppods.launch{kind = "hive-pod", surface = surface, at = {x = at.x, y = at.y}, units = {{}}, high = true,
      delay = delay, ctx = {bonus = bonus or 0}}
    delay = delay + math.random(10, 40)
  end
end

-- Fraktions-Trupp aus dem Orbit: je ENEMY_POD.per Einheiten eine Kapsel der Rasse (Protoss eine weniger), nacheinander
-- um die Landestelle verteilt. Gibt die Zahl der Kapseln zurück.
function inv.erm_pods(surface, site, race, names, raid_id)
  local per = config.ENEMY_POD.per - (race == "toss" and 1 or 0)
  local count, delay = 0, 0
  for i = 1, #names, per do
    local units = {}
    for j = i, math.min(#names, i + per - 1) do units[#units + 1] = names[j] end
    local a, d = math.random() * 2 * math.pi, 3 + math.random() * 9
    local at = surface.find_non_colliding_position("nh-ground-pod", {site.x + math.cos(a) * d, site.y + math.sin(a) * d},
      12, 1)
    if at then
      count = count + 1
      droppods.launch{kind = "erm-raid", surface = surface, at = at, units = units, high = true, style = race,
        delay = delay, ctx = {raid = raid_id, race = race}}
      delay = delay + math.random(15, 45)
    end
  end
  return count
end

local function raid_pod_done(rec)
  if rec.ctx.done then return end
  rec.ctx.done = true
  local raid = inv.early_raid(rec.ctx.raid)
  if raid then raid.landed = raid.landed + 1 end
end

droppods.handlers["erm-raid"] = {
  spawn = function(rec, name, pos)
    local surface = rec.surface
    local raid = inv.early_raid(rec.ctx.raid)
    local r = erm.RACES[rec.ctx.race]
    local at = r and surface.find_non_colliding_position(name, pos, 8, 0.5)
    if at then
      local ok, u = pcall(surface.create_entity, {name = name, position = at, force = r.force})
      if ok and u and u.valid and raid then
        raid.units[#raid.units + 1] = u
        if not (raid.target and raid.target.valid) then raid.target = nearest_target(surface, at) end
        if raid.target and raid.target.valid then erm.order(u, raid.target) end
      end
    end
    if rec.exited >= #rec.units then raid_pod_done(rec) end
  end,
  lost = function(rec) raid_pod_done(rec) end,
}

droppods.handlers["hive-pod"] = {
  spawn = function(rec, _, pos)
    if rec.surface and rec.surface.valid then land_pod(rec.surface, pos, rec.ctx and rec.ctx.bonus) end
  end,
}

-- Effekt "nh-drop-pod": alte Kapsel (Projektil aus Spielständen vor Stufe C) ist aufgeschlagen.
function inv.on_trigger(event)
  if event.effect_id ~= "nh-drop-pod" then return end
  local surface = game.surfaces[event.surface_index]
  local pos = event.target_position
  if not (surface and pos) then return end
  local wreck = WRECKS[math.random(#WRECKS)]
  if prototypes.entity[wreck] then
    local p = surface.find_non_colliding_position(wreck, pos, 4, 0.5)
    if p then surface.create_entity{name = wreck, position = p, force = config.FORCE} end
  end
  land_pod(surface, pos)
end

-- Kapsel offen: Einheiten aussteigen lassen
land_pod = function(surface, pos, pod_bonus)
  local cfg = config.INVASION
  -- Kapsel eines frühen Überfalls: wenige Soldaten, die zum Überfall gehören (Beute, wenn alle besiegt sind).
  local raid_id = storage.nh_pod_raid and storage.nh_pod_raid[surface.index]
  local raid = raid_id and inv.early_raid(raid_id)
  if raid then
    -- Anteil dieser Kapsel am Thema des Überfalls (raid.plan, beim Abwurf verteilt)
    local part = raid.plan and raid.plan[raid.landed + 1] or {infantry = 2}
    local list = {}
    local rf = game.forces[raid.force]
    local easy = rf and vanilla_start() and progress.tier(rf) == 0
    local function add(kind, n)
      for _ = 1, n do
        local name = troops.pick(nil, kind, easy)
        local p = surface.find_non_colliding_position(name, pos, 10, 0.5)
        local u = p and surface.create_entity{name = name, position = p, force = config.FORCE}
        if u then list[#list + 1] = u end
      end
    end
    add("soldier", part.infantry or 0)
    add("drone", part.drones or 0)
    if (part.vehicles or 0) > 0 then
      for _, u in pairs(veh.spawn_many(surface, pos, part.vehicles, raid.bonus or 0, nil, nil, raid.style)) do
        list[#list + 1] = u
      end
    end
    for _, u in pairs(list) do raid.units[#raid.units + 1] = u end
    raid.landed = raid.landed + 1
    if raid.landed >= raid.pods then storage.nh_pod_raid[surface.index] = nil end
    attack(surface, track(list), pos)
    return
  end
  local bonus = pod_bonus or storage.nh_pod_bonus and storage.nh_pod_bonus[surface.index] or 0
  local units
  local chance = config.VEHICLES.pod_chance[math.min(bonus, #config.VEHICLES.pod_chance - 1)] or 0
  if math.random() < chance then
    units = veh.spawn_many(surface, pos, 1, bonus)  -- Fahrzeugkapsel
  else
    units = spawn_units(surface, pos, math.random(cfg.pod_units[1], cfg.pod_units[2]))
  end
  attack(surface, track(units), pos)
end

-- ===== Überfälle mit Zufallsbeute (config.EARLY_RAID) =====
-- User: „Invasionen am Anfang mit Zufallsbeute, die Beute höchstens so weit, wie man selbst geforscht hat (Seltenheit
-- bis legendär)“. Kleine Kapsel-Trupps auf den Planeten mit den meisten Gebäuden ab Spielbeginn (auch vor der
-- Entdeckung, also auch ohne Nomad), alle `every` Minuten, das ganze Spiel; mit dem Fortschritt mehr Kapseln.
-- Alle Einheiten eines Überfalls besiegt → Zufallsbeute fliegt aus den Wracks zum nächsten Landeplatz bzw. zur
-- Spielfigur (sonst liegt sie dort).
local function early_state()
  storage.nh_early = storage.nh_early or {forces = {}, raids = {}, next_id = 0}
  return storage.nh_early
end

-- Test/Remote: Stand der laufenden Überfälle
function inv.raid_status()
  local out = {}
  for _, r in pairs(early_state().raids) do
    local live, cmds = 0, {}
    for _, u in pairs(r.units) do
      if u.valid then
        live = live + 1
        local c = u.commandable
        cmds[#cmds + 1] = string.format("%s@%d,%d:%s", u.name:match("%-%-(.-)%-%-") or u.name, u.position.x, u.position.y,
          c and c.has_command and tostring(c.command and c.command.type) or "-")
      end
    end
    out[#out + 1] = {race = r.race or r.theme, pods = r.pods, landed = r.landed, units = #r.units, live = live,
      target = r.target and r.target.valid and (r.target.name .. "@" .. math.floor(r.target.position.x) .. ","
        .. math.floor(r.target.position.y)) or "-", cmds = table.concat(cmds, " ")}
  end
  return out
end

function inv.early_raid(id)
  for _, r in pairs(early_state().raids) do if r.id == id then return r end end
end

local function pick_weighted(list, w)
  local total = 0
  for _, e in pairs(list) do total = total + e[w] end
  local r = math.random() * total
  for _, e in pairs(list) do
    r = r - e[w]
    if r <= 0 then return e end
  end
  return list[#list]
end

-- Beute eines abgewehrten Überfalls: zufällige Gegenstände aus Rezepten, die die Force freigeschaltet hat (nicht
-- Recycling, keine versteckten), Qualität unabhängig von der Forschung bis legendär.
local function early_loot(force, group)
  local cfg = config.EARLY_RAID
  -- ohne Schrott, die Hälfte Gebäude (scripts/loot-pool.lua)
  local pool = lootpool.of(force).all
  local qpool = {}
  for _, q in pairs(cfg.quality) do if prototypes.quality[q[1]] then qpool[#qpool + 1] = q end end
  -- Meist aus der Item-Gruppe des Themas (Kampf, Logistik, Produktion, Zwischenprodukte)
  local themed = {}
  for _, item in pairs(pool) do if group and item.group and item.group.name == group then themed[#themed + 1] = item end end
  local out, taken = {}, {}
  for _ = 1, math.random(cfg.loot_kinds[1], cfg.loot_kinds[2]) do
    if #pool == 0 then break end
    local item = lootpool.pick(force, themed, cfg.theme_loot)
    if item and not taken[item.name] then
      taken[item.name] = true
      local count
      count = lootpool.count(item)
      if not count then
        count = math.random(1, math.max(1, math.floor(item.stack_size * cfg.stack_part)))
      end
      local q = #qpool > 0 and pick_weighted(qpool, 2)[1] or nil
      out[#out + 1] = {name = item.name, count = count, quality = q}
    end
  end
  return out
end

local function minutes(range) return config.ticks(math.random(range[1], range[2]) * 3600) end

-- Thema nach Fortschritt wählen (Gewicht), Fahrzeug-Themen nur, wenn es den Stil gibt.
local function pick_theme(tier)
  local pool = {}
  for _, t in pairs(config.RAID_THEMES) do
    if tier >= t.min_tier and (not t.style or veh.has_style(t.style)) then pool[#pool + 1] = t end
  end
  if #pool == 0 then return config.RAID_THEMES[1] end
  return pick_weighted(pool, "weight")
end

-- Einheiten des Themas (mit dem Fortschritt mehr) auf `pods` Kapseln verteilen.
local function raid_plan(theme, pods, mult)
  local plan = {}
  for i = 1, pods do plan[i] = {} end
  for _, key in pairs{"infantry", "drones", "vehicles"} do
    local range = theme[key]
    if range then
      local total = math.floor(math.random(range[1], range[2]) * mult + 0.5)
      for k = 1, total do
        local p = plan[(k - 1) % pods + 1]
        p[key] = (p[key] or 0) + 1
      end
    end
  end
  return plan
end

-- Forschung abgeschlossen (selbst erforscht, aus control.lua): Auslöser-Forschung → Überfall in wenigen Minuten,
-- aber nie näher als min_gap am letzten.
function inv.on_research_finished(event)
  local tech = event.research
  if event.by_script or not tech then return end
  local cfg = config.EARLY_RAID
  if not config.opt("raids") then return end
  local hit = false
  for _, n in pairs(cfg.trigger_techs) do if n == tech.name then hit = true end end
  if not hit then return end
  local force = tech.force
  if not ships.is_target_force(force) then return end
  -- Basis noch zu klein für einen Überfall: nichts ankündigen, was dann nicht kommt
  local planet = inv.target_planet(force)
  if not planet or inv.ground_count(force, planet) < cfg.min_buildings then return end
  local st = early_state()
  local fs = st.forces[force.index] or {next_at = game.tick}
  st.forces[force.index] = fs
  local at = game.tick + minutes(cfg.trigger_delay)
  at = math.max(at, (fs.last or -1e9) + config.ticks(cfg.min_gap * 3600))
  -- Vanilla-Start: vor dem ersten Überfall ziehen Forschungen ihn nicht unter die Mindestzeit
  if not fs.last and vanilla_start() then
    at = math.max(at, config.often(config.ticks(cfg.first_vanilla[1] * 3600)))
  end
  if at < fs.next_at then
    fs.next_at = at
    config.tell(force, {"nomad-hive.raid-triggered", tech.localised_name})
  end
end

-- Test (remote raid_now): Überfall sofort, `race` = Rasse, "hive" oder nil (würfeln).
function inv.raid_now(force, race)
  local st = early_state()
  st.forces[force.index] = st.forces[force.index] or {}
  st.forces[force.index].next_at = game.tick
  storage.nh_raid_race_test = race
end

function inv.early_tick()
  -- Schonfrist vorbei (Einstellung nh-grace-hours): einmal melden
  local grace = config.in_grace()
  if storage.nh_grace_on and not grace then config.tell(game, {"nomad-hive.grace-over"}) end
  storage.nh_grace_on = grace
  local cfg = config.EARLY_RAID
  if not cfg then return end
  local st = early_state()
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) then
      local fs = st.forces[force.index]
      if not fs then
        fs = {next_at = game.tick + config.often(minutes(vanilla_start() and cfg.first_vanilla or cfg.first))}
        st.forces[force.index] = fs
      end
      if not config.opt("raids") then
        -- Überfälle aus: Termin mitschieben, damit nach dem Einschalten nicht sofort einer kommt.
        if game.tick >= fs.next_at then fs.next_at = game.tick + config.often(minutes(cfg.every)) end
      elseif game.tick >= fs.next_at then
        fs.next_at = game.tick + config.often(minutes(cfg.every))
        local planet = inv.target_planet(force)
        local surface = planet and game.surfaces[planet]
        if surface and inv.ground_count(force, planet) >= cfg.min_buildings then
          local site = landing_site(force, surface, 12, config.INVASION.pod_distance)
          local tier = progress.tier(force)
          local forced = storage.nh_raid_race_test
          storage.nh_raid_race_test = nil
          local race = site and (forced ~= nil and (forced ~= "hive" and forced or nil) or (forced == nil and erm.raid_race()))
          if race and not erm.active(race) then race = nil end
          if race then
            -- Fraktions-Überfall (ERM): Trupp der Rasse statt Hive-Kapseln
            -- Abwurf aus dem Orbit in den Kapseln der Rasse (User 2026-12-06): Kokons, Warp, rote Kapseln
            st.next_id = st.next_id + 1
            local n = more(erm.RAID.units + erm.RAID.per_tier * tier + 2 * config.opt("strength"),
              1 + config.INVASION.scale.per_menace * menace.level(force))
            local names = erm.raid_names(race, tier, n)
            local raid = {id = st.next_id, force = force.index, surface = surface, at = site,
              units = {}, pods = 0, landed = 0, since = game.tick, race = race, tier = tier,
              target = nearest_target(surface, site), loot_group = "combat"}
            st.raids[#st.raids + 1] = raid
            surface.request_to_generate_chunks(site, 1)
            surface.force_generate_chunk_requests()
            raid.pods = inv.erm_pods(surface, site, race, names, raid.id)
            if raid.pods == 0 then
              -- keine Landestelle für Kapseln: wie früher direkt am Rand
              raid.units = erm.raid_spawn(surface, race, tier, site, n)
              raid.target = erm.send(surface, race, raid.units, raid.target)
            end
            fs.count = (fs.count or 0) + 1
            fs.last = game.tick
            config.tell(force, {"nomad-hive.erm-raid-" .. race, tostring(n), gps(site, surface)})
            force.play_sound{path = "utility/alert_destroyed"}
          elseif site then
            local theme = pick_theme(tier)
            st.next_id = st.next_id + 1
            local n = math.max(1, math.random(cfg.pods[1], cfg.pods[2]) + math.floor(tier * cfg.pods_per_tier)
              + config.opt("strength"))
            st.raids[#st.raids + 1] = {id = st.next_id, force = force.index, surface = surface, at = site,
              units = {}, pods = n, landed = 0, since = game.tick, theme = theme.name, style = theme.style,
              bonus = math.min(4, math.floor(tier / 2)), loot_group = theme.loot, plan = raid_plan(theme, n, horde(force))}
            storage.nh_pod_raid = storage.nh_pod_raid or {}
            storage.nh_pod_raid[surface.index] = st.next_id
            drop_pods(surface, site, n, 0)
            fs.count = (fs.count or 0) + 1
            fs.last = game.tick
            config.tell(force, {"nomad-hive.early-raid", {"nomad-hive.raid-theme-" .. theme.name}, tostring(n), gps(site, surface)})
            force.play_sound{path = "utility/alert_destroyed"}
          end
        end
      end
    end
  end
  for i = #st.raids, 1, -1 do
    local r = st.raids[i]
    local force = game.forces[r.force]
    if not (r.surface and r.surface.valid and force) or game.tick > r.since + 30 * 3600 then
      table.remove(st.raids, i)  -- nach 30 min vergessen (Einheiten irren sonst ewig)
    elseif r.landed >= r.pods or game.tick > r.since + 2 * 3600 then
      local alive = false
      for _, u in pairs(r.units) do if u.valid then alive = true r.last = u.position break end end
      -- Fix 2026-12-06 (User: „Beute kam, als noch Gegner lebten“): ERM ersetzt/erzeugt Einheiten selbst (im Test ein
      -- Zergling mehr als abgeworfen) – die zählten nicht. Einheiten der Rasse in der Nähe gehören zum Trupp.
      if r.race and erm.RACES[r.race] then
        local near = r.surface.find_entities_filtered{force = erm.RACES[r.race].force, type = "unit",
          position = r.last or r.at, radius = 150}
        local known = {}
        for _, u in pairs(r.units) do if u.valid and u.unit_number then known[u.unit_number] = true end end
        for _, u in pairs(near) do
          if not known[u.unit_number] then
            r.units[#r.units + 1] = u
            if r.target and r.target.valid then erm.order(u, r.target) end
          end
          alive = true
        end
      end
      -- Fraktions-Trupp: Ziel weg → alle aufs nächste; einzelne ohne Befehl (Ziel erreicht, zerstreut) dazu
      if alive and r.race then
        local live, idle = {}, {}
        for _, u in pairs(r.units) do
          if u.valid then
            live[#live + 1] = u
            if not u.commandable.has_command then idle[#idle + 1] = u end
          end
        end
        if not (r.target and r.target.valid) then
          r.target = erm.send(r.surface, r.race, live, nearest_target(r.surface, live[1].position))
        else
          -- hängt fest: Ziel 15 s ohne Schaden und niemand bewegt sich → nächstes Ziel vom Trupp aus
          local hp = r.target.health
          local moved = false
          r.pos = r.pos or {}
          for _, u in pairs(live) do
            local p, q = u.position, r.pos[u.unit_number]
            if not q or math.abs(p.x - q.x) + math.abs(p.y - q.y) > 0.5 then moved = true end
            r.pos[u.unit_number] = {x = p.x, y = p.y}
          end
          if not moved and hp == r.last_hp then r.stuck = (r.stuck or 0) + 1 else r.stuck = 0 end
          r.last_hp = hp
          if r.stuck >= 3 then
            r.stuck = 0
            r.target = erm.send(r.surface, r.race, live, nearest_target(r.surface, live[1].position, {[r.target.unit_number or 0] = true}))
          elseif #idle > 0 then
            erm.send(r.surface, r.race, idle, r.target)
          end
        end
      end
      if not alive then
        local loot = early_loot(force, r.loot_group)
        if r.race then for _, it in pairs(erm.raid_loot(r.race, r.tier)) do loot[#loot + 1] = it end end
        lootfly.deliver(r.surface, r.at, nil, nil, loot, ships.is_target_force, {force = force})
        local icons = {""}
        for _, it in pairs(loot) do icons[#icons + 1] = "[item=" .. it.name .. (it.quality and it.quality ~= "normal"
          and (",quality=" .. it.quality) or "") .. "]×" .. it.count .. " " end
        config.tell(force, {"nomad-hive.early-raid-loot", gps(r.at, r.surface), icons})
        table.remove(st.raids, i)
      end
    end
  end
end

-- Invasion ausführen. `t`: Eintrag aus threat (force, kind, hive, invasion, planet, tier). Gibt true zurück,
-- wenn sie begonnen hat; sonst false und einen Grund (Locale-Schlüssel nomad-hive.invasion-fail-<grund>).
function inv.start(force, t)
  local cfg = config.INVASION
  local surface = game.surfaces[t.planet]
  if not (surface and surface.valid and not surface.platform) then return false, "no-surface" end
  local bonus = ((config.SITES[t.hive] or config.SITES[(t.hive or ""):match("^(.+)%-%d+$") or ""] or {}).tier_bonus or 0) + config.colony_age_bonus(t.hive)
  local name = config.loc_name(t.planet)

  if t.invasion == "pods" then
    local site, why = landing_site(force, surface, 12, cfg.pod_distance)
    if not site then return false, why end
    local count = pod_count(cfg.pods + bonus * cfg.pods_per_tier, horde(force))
    drop_pods(surface, site, count, bonus)
    config.tell(force, {"nomad-hive.invasion-pods", name, tostring(count), gps(site, surface)})
    force.play_sound{path = "utility/alert_destroyed"}
    return true
  end

  -- Schiff landet (weich) oder stürzt ab.
  -- "class:<klasse>" oder Liste erlaubt (Befehl /c … invade …): auf einen echten Entwurf auflösen.
  t.kind = config.resolve(t.kind) or t.kind
  -- eigenes Landungsschiff gleicher Größe (Generator specialgen.py: landing-2 … landing-4)
  local size = ({scout = 2, corvette = 2, frigate = 3, destroyer = 4, cruiser = 4, battleship = 4, dreadnought = 4})[(config.SHIPS[t.kind] or {}).class or ""]
  local own = size and config.resolve("class:landing-" .. size)
  if own then t.kind = own end
  local def = config.SHIPS[t.kind]
  if not def then return false, "no-ship" end
  if not remote.interfaces["thud"] then return false, "no-thud" end
  local radius = ships.extent(def) + 4
  local site, why = landing_site(force, surface, radius, {radius + cfg.ship_distance[1], radius + cfg.ship_distance[2]})
  if not site then return false, why end
  local platform = ships.spawn(t.kind, t.planet, nil, {invader = true, title = "Landungsschiff"})
  if not platform then return false, "no-ship" end
  local ok, why
  if t.invasion == "landing" then
    pcall(remote.call, "thud", "set_charge", platform, 1e18)
    local called, res, res2 = pcall(remote.call, "thud", "soft_land", platform, site, {silent = true})
    ok, why = called and res, called and res2 or res
  else
    local called, res, res2 = pcall(remote.call, "thud", "emergency_land", platform, site, {confirmed = true, forced = true})
    ok, why = called and res, called and res2 or res
  end
  if not ok then
    log("[nomad-hive] Invasion: Landung abgelehnt " .. serpent.line(why))
    ships.remove(platform)
    -- Statt des Schiffs kommen Kapseln.
    local count = pod_count(cfg.pods + bonus * cfg.pods_per_tier, horde(force))
    drop_pods(surface, site, count, bonus)
    config.tell(force, {"nomad-hive.invasion-pods", name, tostring(count), gps(site, surface)})
    return true
  end
  outposts()[#outposts() + 1] = {surface = surface, at = site, radius = radius, force = force.index, hive = t.hive,
    crash = t.invasion == "crash", land_at = game.tick + cfg.land_wait, landed = false, mult = horde(force)}
  config.tell(force, {t.invasion == "landing" and "nomad-hive.invasion-landing" or "nomad-hive.invasion-crash", name,
    gps(site, surface)})
  force.play_sound{path = "utility/alert_destroyed"}
  return true
end

local DEFENDERS = {"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret"}

-- Alle 5 s: Vorposten nach der Landung einrichten, Munition, Wellen, Zerstörung.
local AMMO_OF = {}  -- Turm-Name → Munition (Prototypen ändern sich zur Laufzeit nicht)
function inv.tick()
  inv.early_tick()
  local cfg = config.INVASION
  local list = outposts()
  for i = #list, 1, -1 do
    local o = list[i]
    local surface = o.surface
    if not (surface and surface.valid) then
      table.remove(list, i)
    else
      local r = o.radius + 10
      local area = {{o.at.x - r, o.at.y - r}, {o.at.x + r, o.at.y + r}}
      if not o.landed then
        if game.tick >= o.land_at then
          o.landed = true
          local bonus = ((config.SITES[o.hive] or config.SITES[(o.hive or ""):match("^(.+)%-%d+$") or ""] or {}).tier_bonus or 0) + config.colony_age_bonus(o.hive)
          -- Kasernen um das Schiff (weich: mehr), Überlebende beim Absturz.
          local count = o.crash and 1 or (2 + math.floor(bonus / 2))
          for k = 1, count do
            local a = (k - 0.5) / count * 2 * math.pi
            local p = surface.find_non_colliding_position("nh-barracks",
              {o.at.x + math.cos(a) * (o.radius + 2), o.at.y + math.sin(a) * (o.radius + 2)}, 12, 1)
            if p then surface.create_entity{name = "nh-barracks", position = p, force = config.FORCE} end
          end
          local mult = o.mult or 1
          local survivors = o.crash and more(cfg.survivors + bonus * 2, mult) or 0
          if survivors > 0 then attack(surface, track(spawn_units(surface, o.at, survivors)), o.at) end
          -- Fahrzeuge ausladen (Landung mehr als Absturz).
          local cars = more((o.crash and 0 or 1) + math.floor(bonus / 2) + config.VEHICLES.outpost, 1 + (mult - 1) / 2)
          attack(surface, track(veh.spawn_many(surface, o.at, cars, bonus)), o.at)
          o.next_wave = game.tick + cfg.wave_every
        end
      else
        local left = surface.count_entities_filtered{area = area, force = config.FORCE, type = DEFENDERS}
          + surface.count_entities_filtered{area = area, force = config.FORCE, name = {"nh-barracks", "nh-vehicle-depot"}}
        if left == 0 then
          local force = game.forces[o.force]
          -- Beute fliegt vom Vorposten zum nächsten Landeplatz (sonst Schiff im Orbit, Figur, Boden).
          lootfly.deliver(surface, o.at, surface.planet and surface.planet.name, nil,
            o.crash and cfg.crash_loot or cfg.landing_loot, ships.is_target_force, {force = force})
          if force then config.tell(force, {"nomad-hive.invasion-cleared", gps(o.at, surface)}) end
          table.remove(list, i)
        else
          for _, t in pairs(surface.find_entities_filtered{area = area, type = "ammo-turret", force = config.FORCE}) do
            local ammo = AMMO_OF[t.name]
            if ammo == nil then
              local categories = t.prototype.attack_parameters.ammo_categories
              ammo = categories and config.HIVE_AMMO[categories[1]] or false
              AMMO_OF[t.name] = ammo
            end
            if ammo and t.get_item_count(ammo) < 10 then t.insert{name = ammo, count = 10} end
          end
          if prototypes.entity["repair-turret"] then
            for _, r in pairs(surface.find_entities_filtered{area = area, name = "repair-turret", force = config.FORCE}) do
              -- langsam (config.GROWTH.repair): sonst reparierte die Hive im Gefecht fast sofort alles
          local rp = config.GROWTH.repair
          local have = r.get_item_count("repair-pack")
          if game.tick % rp.every < 300 and have < rp.max then
            pcall(r.insert, {name = "repair-pack", count = math.min(rp.refill, rp.max - have)})
          end
            end
          end
          local bonus_d = ((config.SITES[o.hive] or config.SITES[(o.hive or ""):match("^(.+)%-%d+$") or ""] or {}).tier_bonus or 0) + config.colony_age_bonus(o.hive)
          local fresh = veh.depot_tick(surface, bonus_d, nil, nil, nil, area)
          if #fresh > 0 then attack(surface, track(fresh), o.at) end
          if game.tick >= o.next_wave then
            local bonus = ((config.SITES[o.hive] or config.SITES[(o.hive or ""):match("^(.+)%-%d+$") or ""] or {}).tier_bonus or 0) + config.colony_age_bonus(o.hive)
            o.next_wave = game.tick + cfg.wave_every
            local units = {}
            local alive = surface.count_entities_filtered{type = "unit", force = config.FORCE, area = area}
            local mult = o.mult or 1
            local cap = cfg.max_units * mult
            if alive < cap then
              for _, b in pairs(surface.find_entities_filtered{area = area, name = "nh-barracks", force = config.FORCE}) do
                for _, u in pairs(spawn_units(surface, b.position, more(cfg.wave + bonus, mult))) do units[#units + 1] = u end
              end
            end
            if alive < cap and math.random() < config.VEHICLES.wave_chance then
              for _, u in pairs(veh.spawn_many(surface, o.at, 1, bonus)) do units[#units + 1] = u end
            end
            for _, u in pairs(surface.find_entities_filtered{type = "unit", force = config.FORCE, area = area}) do
              units[#units + 1] = u
            end
            attack(surface, track(units), o.at)
          end
        end
      end
    end
  end
end

-- Zum Test.
function inv.status()
  local out = {}
  for _, o in pairs(outposts()) do
    local r = o.radius + 10
    out[#out + 1] = {at = o.at, crash = o.crash, landed = o.landed,
      hive_entities = o.surface.valid and o.surface.count_entities_filtered{force = config.FORCE,
        area = {{o.at.x - r, o.at.y - r}, {o.at.x + r, o.at.y + r}}} or 0}
  end
  return out
end

inv.early_loot = early_loot  -- Ladung der Zivilschiffe (scripts/civil.lua)
return inv
