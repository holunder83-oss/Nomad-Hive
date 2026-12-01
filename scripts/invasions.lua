-- Invasionen (Wunsch des Users): Die Hive greift Planeten an, auf denen die Force baut. Drei Arten:
--   pods    – Landekapseln fallen vom Himmel, heraus kommen Soldaten und Drohnen.
--   crash   – ein Hive-Schiff stürzt per T.H.U.D-Notlandung ab; was übrig bleibt, kämpft, Überlebende schwärmen aus.
--   landing – ein Hive-Schiff landet weich per T.H.U.D und wird zum Vorposten mit Kasernen, der Wellen schickt.
-- Gelandete/abgestürzte Schiffe sind Vorposten (storage.nh_outposts): Munition unbegrenzt, Wellen aufs nächste
-- Ziel, zerstört (keine Geschütze, keine Kaserne) = etwas Beute.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local veh = require("scripts.hive-vehicles")
local lootfly = require("scripts.loot-fly")

local inv = {}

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
local function anchors_of(force, surface)
  local list = surface.find_entities_filtered{force = force, type = BUILDINGS}
  if #list > 0 then return list end
  list = {}
  for _, e in pairs(surface.find_entities_filtered{force = force, limit = 5000}) do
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

-- Nächstes festes Bauwerk einer Gegner-Force (auch Öfen, Bänder, Masten – Wunsch des Users).
local function nearest_structure(surface, from, radius, taken)
  local best, bd
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) then
      -- höchstens 400 je Suchring (große Basen): nicht exakt das nächste, aber nah genug und billig
      for _, e in pairs(surface.find_entities_filtered{position = from, radius = radius, force = force, limit = 400}) do
        if e.valid and e.destructible and not MOBILE[e.type] and not (taken and e.unit_number and taken[e.unit_number]) then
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

local function nearest_target(surface, from, taken)
  local forces = target_forces()
  if #forces == 0 then return end
  local troop = nearest_troop(surface, from, forces)
  if troop then return troop, true end
  for _, radius in ipairs(config.INVASION.search) do
    local military, md = nearest_military(surface, from, radius, forces)
    local building, bd = nearest_structure(surface, from, radius, taken)
    if military and (not building or md <= bd) then return military, true end
    if building then return building, false end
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
    group.set_command{type = defines.command.attack, target = target, distraction = defines.distraction.by_enemy}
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
  local fight = config.INVASION.biters_fight
  if hive.get_cease_fire(enemy) == fight then hive.set_cease_fire(enemy, not fight) end
  if enemy.get_cease_fire(hive) == fight then enemy.set_cease_fire(hive, not fight) end
end
inv.relations = relations

-- Kommt ein Hive-Trupp in mittlere Entfernung (config.INVASION.nest_alert) zu einem Beißernest, stürzen sich
-- die Beißer um das Nest auf ihn (je Nest höchstens alle 20 s).
local function nest_alert()
  local cfg = config.INVASION
  if not cfg.biters_fight then return end
  storage.nh_nest_alert = storage.nh_nest_alert or {}
  local alerted = storage.nh_nest_alert
  for _, sq in pairs(storage.nh_squads or {}) do
    local g = sq.group
    if g and g.valid and #g.members > 0 then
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

inv.nearest_target = function(surface, from) return (nearest_target(surface, from)) end


function inv.regroup()
  relations()
  nest_alert()
  veh.tick(inv.nearest_target)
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
  for index, list in pairs(by_surface) do
    if (storage.nh_no_target[index] or 0) > game.tick then goto continue end
    -- grob in Haufen teilen: je Einheit ihr eigener Ausgangspunkt, Nachbarn in 30 Feldern gehen mit
    -- Trupps aus bis zu config.INVASION.squad nahen Einheiten, jeder Trupp ein anderes Ziel.
    local done, taken = {}, {}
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
        attack(game.surfaces[index], pack, u.position, taken)
        if (storage.nh_no_target[index] or 0) > game.tick then break end
      end
    end
    ::continue::
  end
end

-- track: siehe oben (gemerkte Invasions-Einheiten).

local function spawn_units(surface, pos, count)
  local units = {}
  for i = 1, count do
    local name = (i % 3 == 0) and "nh-drone" or "nh-soldier"
    local p = surface.find_non_colliding_position(name, pos, 10, 0.5)
    local u = p and surface.create_entity{name = name, position = p, force = config.FORCE}
    if u then units[#units + 1] = u end
  end
  return units
end

-- Landekapseln abwerfen: kommen schräg von oben, schlagen um `site` herum ein.
local function drop_pods(surface, site, count, bonus)
  storage.nh_pod_bonus = storage.nh_pod_bonus or {}
  storage.nh_pod_bonus[surface.index] = bonus or 0
  for i = 1, count do
    local target = {x = site.x + math.random(-14, 14), y = site.y + math.random(-14, 14)}
    local from = {x = target.x - 60 + math.random(-10, 10), y = target.y - 180}
    surface.create_entity{name = "nh-drop-pod", position = from, target = target, speed = 0.6 + i * 0.03,
      force = config.FORCE}
  end
end

-- Effekt "nh-drop-pod": Kapsel ist aufgeschlagen.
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
  local cfg = config.INVASION
  local bonus = storage.nh_pod_bonus and storage.nh_pod_bonus[surface.index] or 0
  local units
  local chance = config.VEHICLES.pod_chance[math.min(bonus, #config.VEHICLES.pod_chance - 1)] or 0
  if math.random() < chance then
    units = veh.spawn_many(surface, pos, 1, bonus)  -- Fahrzeugkapsel
  else
    units = spawn_units(surface, pos, math.random(cfg.pod_units[1], cfg.pod_units[2]))
  end
  attack(surface, track(units), pos)
end

-- Invasion ausführen. `t`: Eintrag aus threat (force, kind, hive, invasion, planet, tier). Gibt true zurück,
-- wenn sie begonnen hat; sonst false und einen Grund (Locale-Schlüssel nomad-hive.invasion-fail-<grund>).
function inv.start(force, t)
  local cfg = config.INVASION
  local surface = game.surfaces[t.planet]
  if not (surface and surface.valid and not surface.platform) then return false, "no-surface" end
  local bonus = (config.SITES[t.hive] or config.SITES[(t.hive or ""):match("^(.+)%-%d+$") or ""] or {}).tier_bonus or 0
  local name = config.loc_name(t.planet)

  if t.invasion == "pods" then
    local site, why = landing_site(force, surface, 12, cfg.pod_distance)
    if not site then return false, why end
    local count = cfg.pods + bonus * cfg.pods_per_tier
    drop_pods(surface, site, count, bonus)
    force.print({"nomad-hive.invasion-pods", name, tostring(count), gps(site, surface)})
    force.play_sound{path = "utility/alert_destroyed"}
    return true
  end

  -- Schiff landet (weich) oder stürzt ab.
  -- "class:<klasse>" oder Liste erlaubt (Befehl /c … invade …): auf einen echten Entwurf auflösen.
  t.kind = config.resolve(t.kind) or t.kind
  local def = config.SHIPS[t.kind]
  if not def then return false, "no-ship" end
  if not remote.interfaces["thud"] then return false, "no-thud" end
  local radius = ships.extent(def) + 4
  local site, why = landing_site(force, surface, radius, {radius + cfg.ship_distance[1], radius + cfg.ship_distance[2]})
  if not site then return false, why end
  local platform = ships.spawn(t.kind, t.planet, nil, {invader = true, name = "Hive " .. t.hive .. " Invasion"})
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
    drop_pods(surface, site, cfg.pods + bonus * cfg.pods_per_tier, bonus)
    force.print({"nomad-hive.invasion-pods", name, tostring(cfg.pods), gps(site, surface)})
    return true
  end
  outposts()[#outposts() + 1] = {surface = surface, at = site, radius = radius, force = force.index, hive = t.hive,
    crash = t.invasion == "crash", land_at = game.tick + cfg.land_wait, landed = false}
  force.print({t.invasion == "landing" and "nomad-hive.invasion-landing" or "nomad-hive.invasion-crash", name,
    gps(site, surface)})
  force.play_sound{path = "utility/alert_destroyed"}
  return true
end

local DEFENDERS = {"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret"}

-- Alle 5 s: Vorposten nach der Landung einrichten, Munition, Wellen, Zerstörung.
function inv.tick()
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
          local bonus = (config.SITES[o.hive] or config.SITES[(o.hive or ""):match("^(.+)%-%d+$") or ""] or {}).tier_bonus or 0
          -- Kasernen um das Schiff (weich: mehr), Überlebende beim Absturz.
          local count = o.crash and 1 or (2 + math.floor(bonus / 2))
          for k = 1, count do
            local a = (k - 0.5) / count * 2 * math.pi
            local p = surface.find_non_colliding_position("nh-barracks",
              {o.at.x + math.cos(a) * (o.radius + 2), o.at.y + math.sin(a) * (o.radius + 2)}, 12, 1)
            if p then surface.create_entity{name = "nh-barracks", position = p, force = config.FORCE} end
          end
          local survivors = o.crash and (cfg.survivors + bonus * 2) or 0
          if survivors > 0 then attack(surface, track(spawn_units(surface, o.at, survivors)), o.at) end
          -- Fahrzeuge ausladen (Landung mehr als Absturz).
          local cars = (o.crash and 0 or 1) + math.floor(bonus / 2) + config.VEHICLES.outpost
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
          if force then force.print({"nomad-hive.invasion-cleared", gps(o.at, surface)}) end
          table.remove(list, i)
        else
          for _, t in pairs(surface.find_entities_filtered{area = area, type = "ammo-turret", force = config.FORCE}) do
            local categories = t.prototype.attack_parameters.ammo_categories
            local ammo = categories and config.HIVE_AMMO[categories[1]]
            if ammo and t.get_item_count(ammo) < 10 then t.insert{name = ammo, count = 10} end
          end
          if prototypes.entity["repair-turret"] then
            for _, r in pairs(surface.find_entities_filtered{area = area, name = "repair-turret", force = config.FORCE}) do
              if r.get_item_count("repair-pack") < 20 then pcall(r.insert, {name = "repair-pack", count = 20}) end
            end
          end
          local bonus_d = (config.SITES[o.hive] or config.SITES[(o.hive or ""):match("^(.+)%-%d+$") or ""] or {}).tier_bonus or 0
          local fresh = veh.depot_tick(surface, bonus_d)
          if #fresh > 0 then attack(surface, track(fresh), o.at) end
          if game.tick >= o.next_wave then
            local bonus = (config.SITES[o.hive] or config.SITES[(o.hive or ""):match("^(.+)%-%d+$") or ""] or {}).tier_bonus or 0
            o.next_wave = game.tick + cfg.wave_every
            local units = {}
            local alive = surface.count_entities_filtered{type = "unit", force = config.FORCE, area = area}
            if alive < cfg.max_units then
              for _, b in pairs(surface.find_entities_filtered{area = area, name = "nh-barracks", force = config.FORCE}) do
                for _, u in pairs(spawn_units(surface, b.position, cfg.wave + bonus)) do units[#units + 1] = u end
              end
            end
            if alive < cfg.max_units and math.random() < config.VEHICLES.wave_chance then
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

return inv
