-- Fraktions-Missionen mit Enemy Race Manager (User, 2026-12-04: „ERM als Missionsgegner, Missionen droppen die Beute
-- der jeweiligen Fraktion“). Nur wenn ERM und die Rasse aktiv sind (optionale Abhängigkeit, ohne ERM gibt es diese
-- Missionen nicht).
-- Eine Fraktions-Mission ist ein normaler Missions-Platz, aber statt Hive-Basis und Wachstation steht dort ein Lager
-- der Rasse (echte ERM-Gebäude unter ihrer Force, Stufe nach Missions-Stufe). Die Phasen (missions.TYPES) zählen die
-- Gebäude dieser Force; am Boden schickt das Lager Wellen der Rasse (statt Hive-Soldaten). Beute = Fraktions-Item
-- (Zerg Larven-Ei, Protoss Kristall, RedArmy Organ): Rohstoff der ERM-Rezepte (Biokammer bzw. EM-Anlage → Biter-Eier,
-- Uran-238, Militär-/Promethium-Wissenschaft). Die ERM-Forschungen dazu schaltet ERM selbst frei (Bau der Anlage).
-- Einhängen: hive-sites (found/open_at/build_station/build_base/check_destroyed/defend), missions (Force, Namen,
-- Außenposten, Beute-Faktor), windows/slot-bar (Ziel-Texte mit label).

local config = require("scripts.config")
local lootfly = require("scripts.loot-fly")
local progress = require("scripts.progress")
local lootpool = require("scripts.loot-pool")
local menace = require("scripts.menace")
local raceplans = require("scripts.race-plans")

local erm = {}

-- Rassen: Gebäude/Einheiten ohne Präfix und Stufe. Namen im Spiel: <force>--<name>--<stufe> (Gebäude 1–5, Einheiten 1–6).
erm.RACES = {
  zerg = {
    mod = "erm_zerg", force = "enemy_erm_zerg", loot = "nh-faction-building",
    center = {"hatchery", "hatchery", "lair", "lair", "hive"},  -- je Stufe 1–5
    support = {"spawning_pool", "hydraden", "spire", "chamber", "queen_nest", "ultralisk_cavern", "defiler_mound",
      "greater_spire"},
    turrets = {"sunken_colony", "spore_colony"},
    units = {{"zergling", "zergling", "hydralisk"}, {"zergling", "hydralisk", "mutalisk", "lurker"},
      {"hydralisk", "lurker", "ultralisk", "guardian", "queen", "mutalisk"}},
  },
  toss = {
    mod = "erm_toss", force = "enemy_erm_toss", loot = "enemy_erm_toss--crystal",
    center = {"nexus", "nexus", "nexus", "nexus", "nexus"},
    support = {"gateway", "forge", "cybernetics_core", "stargate", "citadel_adun", "robotics_facility",
      "templar_archive", "fleet_beacon", "arbiter_tribunal", "robotics_support_bay"},
    pylons = "pylon",
    turrets = {"cannon", "cannon", "acid-cannon", "shield_battery"},
    units = {{"zealot", "zealot", "dragoon"}, {"zealot", "dragoon", "darktemplar", "scout"},
      {"dragoon", "archon", "reaver", "carrier", "templar", "zealot"}},
  },
  redarmy = {
    mod = "erm_redarmy", force = "enemy_erm_redarmy", loot = "enemy_erm_redarmy--organ",
    center = {"lab", "lab", "lab", "lab", "lab"},
    support = {"assemble-machine", "electric-furnace", "assemble-machine", "electric-furnace"},
    turrets = {"gun-turret", "gun-turret", "rocket-turret", "laser-turret", "tesla-turret"},
    units = {{"human-pistol", "human-machinegun", "human-shotgun"},
      {"human-machinegun", "human-flamethrower", "human-sniper", "tank-cannon"},
      {"human-flamethrower", "human-sniper", "tank-explosive-cannon", "plane-gunner", "tank-cannon"}},
  },
}

-- Anteil der Fraktions-Missionen an den zufälligen Missionen (wenn mindestens eine Rasse aktiv ist).
erm.CHANCE = 0.35
-- Wellen am Boden: Abstand (Ticks), Einheiten je Welle = wave + per_level × Stufe, höchstens max_units lebend.
erm.WAVES = {every = 50 * 60, wave = 4, per_level = 2, max_units = 90}  -- 2026-12-11: 60

local function active(race)
  local r = erm.RACES[race]
  return r and script.active_mods["enemyracemanager"] and script.active_mods[r.mod] and true or false
end
erm.active = active
menace.factions_active = function()
  for race in pairs(erm.RACES) do if active(race) then return true end end
  return false
end

local function kind_of(race) return "erm-" .. race end
-- "erm-zerg" und Städte "erm-zerg-stadt" (scripts/towns.lua): Rasse ohne Endung
local function race_of(kind) return type(kind) == "string" and (kind:match("^erm%-(.+)%-stadt$") or kind:match("^erm%-(.+)%-terran$") or kind:match("^erm%-(.+)$")) or nil end

function erm.is_kind(kind)
  local r = race_of(kind)
  return r ~= nil and active(r)
end

function erm.kinds()
  local out = {}
  for race in pairs(erm.RACES) do if active(race) then out[#out + 1] = kind_of(race) end end
  table.sort(out)
  return out
end

-- Zufällige Fraktions-Mission (nil = diesmal eine normale Hive-Mission).
function erm.roll()
  local list = erm.kinds()
  if #list == 0 or math.random() >= erm.CHANCE then return nil end
  return list[math.random(#list)]
end

-- Stufe der ERM-Gebäude aus der Missions-Stufe (0–8 → 1–5).
function erm.level(site)
  -- + Bedrohung (scripts/menace.lua); fehlende ERM-Stufen fallen in erm.name auf die nächst niedrigere
  return math.max(1, math.min(10, 1 + math.floor((site and site.tier or 0) / 2) + menace.erm_levels()))
end

-- Prototyp-Name; fehlt die Stufe, die nächst niedrigere.
function erm.name(race, base, lvl)
  local f = erm.RACES[race].force
  for l = lvl, 1, -1 do
    local n = f .. "--" .. base .. "--" .. l
    if prototypes.entity[n] then return n end
  end
end

-- Alle Stufen eines Basis-Namens ("enemy_erm_zerg--hatchery" → …--1 … --5); Namen mit Prototyp bleiben.
local EXPAND = {}
function erm.expand(names)
  local out = {}
  for _, n in pairs(names) do
    if prototypes.entity[n] then
      out[#out + 1] = n
    else
      local list = EXPAND[n]
      if not list then
        list = {}
        for l = 1, 8 do if prototypes.entity[n .. "--" .. l] then list[#list + 1] = n .. "--" .. l end end
        EXPAND[n] = list
      end
      for _, x in pairs(list) do out[#out + 1] = x end
    end
  end
  return out
end

-- Fraktions-Items (für den Beute-Faktor der Missions-Stufe).
local LOOT_ITEMS = {}
for _, r in pairs(erm.RACES) do LOOT_ITEMS[r.loot] = true end
LOOT_ITEMS["enemy_erm_zerg--larva_egg"] = true
function erm.is_loot(name) return LOOT_ITEMS[name] == true end

local function create(surface, name, pos, force, radius)
  if not name then return nil end
  local at = surface.find_non_colliding_position(name, pos, radius or 12, 1)
  if not at then return nil end
  -- ERM würfelt sonst die Qualität neu und ersetzt das Gebäude (remote_api.md: skip_roll_quality)
  if remote.interfaces["enemyracemanager"] and remote.interfaces["enemyracemanager"].skip_roll_quality then
    pcall(remote.call, "enemyracemanager", "skip_roll_quality")
  end
  local ok, e = pcall(surface.create_entity, {name = name, position = at, force = force})
  return ok and e or nil
end

-- Gelände frei räumen (Bäume, Felsen, Klippen), Chunks erzeugen.
local function clear(surface, at, r)
  surface.request_to_generate_chunks(at, math.ceil(r / 32) + 1)
  surface.force_generate_chunk_requests()
  local area = {{at.x - r, at.y - r}, {at.x + r, at.y + r}}
  for _, e in pairs(surface.find_entities_filtered{area = area, force = "neutral"}) do
    if e.valid and e.type ~= "resource" then e.destroy() end
  end
  for _, e in pairs(surface.find_entities_filtered{area = area, type = "cliff"}) do
    if e.valid then e.destroy() end
  end
end

local function band(lvl) return lvl <= 2 and 1 or (lvl <= 4 and 2 or 3) end

local function units_at(surface, race, lvl, pos, n, spread)
  local r = erm.RACES[race]
  local pool = r.units[band(lvl)]
  local out = {}
  for _ = 1, n do
    local u = create(surface, erm.name(race, pool[math.random(#pool)], math.min(6, lvl)), pos, r.force, spread or 10)
    if u then out[#out + 1] = u end
  end
  return out
end

-- Ring aus `n` Gebäuden der Liste `names` im Abstand `d` um `at`.
local function ring(surface, race, lvl, names, n, at, d, a0)
  local r = erm.RACES[race]
  local made = 0
  for i = 1, n do
    local a = (a0 or 0) + (i - 1) / n * 2 * math.pi
    local pos = {x = at.x + math.cos(a) * d, y = at.y + math.sin(a) * d}
    if create(surface, erm.name(race, names[(i - 1) % #names + 1], lvl), pos, r.force, 8) then made = made + 1 end
  end
  return made
end

-- Hauptlager: Kommandogebäude in der Mitte, Nebengebäude im inneren Ring, Verteidigung außen, Wachen.
-- Setzt die Felder, die hive-sites für eine Basis erwartet (surface, base_at, no_land, zone …).
function erm.build(surface, site, at)
  local race = site.foe_race
  local r = erm.RACES[race]
  local lvl = erm.level(site)
  local outer = 22 + 2 * lvl
  clear(surface, at, outer + 12)
  create(surface, erm.name(race, r.center[lvl], lvl), at, r.force, 6)
  -- Nebengebäude (zufällige Auswahl, später mehr)
  local support = {}
  for _, n in pairs(r.support) do support[#support + 1] = n end
  for i = #support, 2, -1 do
    local j = math.random(i)
    support[i], support[j] = support[j], support[i]
  end
  local ns = math.min(#support, 2 + lvl)
  ring(surface, race, lvl, support, ns, at, 13, math.random() * math.pi)
  if r.pylons then ring(surface, race, lvl, {r.pylons}, 2 + math.floor(lvl / 2), at, 20, 0.4) end
  ring(surface, race, lvl, r.turrets, 6 + 2 * lvl, at, outer, 0)
  if lvl >= 3 then ring(surface, race, lvl, r.turrets, 4 + lvl, at, outer - 7, 0.3) end
  units_at(surface, race, lvl, at, 6 + 3 * lvl, 18)
  site.surface = surface
  site.base_built = true
  site.base_at = at
  site.foe = r.force
  local reach = 0
  for _, e in pairs(surface.find_entities_filtered{force = r.force, type = {"unit-spawner", "turret"}}) do
    local dx, dy = e.position.x - at.x, e.position.y - at.y
    reach = math.max(reach, math.sqrt(dx * dx + dy * dy))
  end
  site.no_land = math.ceil(reach + config.NO_LAND_MARGIN)
  site.zone = rendering.draw_circle{surface = surface, target = at, radius = site.no_land,
    color = {r = 0.8, g = 0.5, b = 0.1, a = 0.6}, width = 6, filled = false, draw_on_ground = true, visible = false}
  site.zone_seen = nil
end

-- Kleines Lager (Missions-Ziel „camps“). Gibt den Radius zurück (nil = nichts gebaut).
function erm.build_camp(site, at)
  local race = site.foe_race
  local r = race and erm.RACES[race]
  if not (r and site.surface and site.surface.valid) then return nil end
  local surface, lvl = site.surface, erm.level(site)
  clear(surface, at, 22)
  local support = r.support[math.random(#r.support)]
  local n = create(surface, erm.name(race, support, lvl), at, r.force, 6) and 1 or 0
  if r.pylons then ring(surface, race, lvl, {r.pylons}, 1, at, 7, 1) end
  n = n + ring(surface, race, lvl, r.turrets, 3 + math.floor(lvl / 2), at, 11, math.random() * math.pi)
  units_at(surface, race, lvl, at, 3 + lvl, 8)
  if n == 0 then return nil end
  return 16
end

-- Übrige Gebäude der Fraktion auf dem Platz (Nester/Fabriken und Geschütze, Lager eingeschlossen).
function erm.left(site)
  local s = site.surface
  if not (s and s.valid and site.foe) then return 0 end
  return s.count_entities_filtered{force = site.foe, type = {"unit-spawner", "turret", "artillery-turret"}}
end

-- ===== Zerg-Beute: gesperrte Gebäude (User, 2026-12-05) =====
-- Statt Larven-Eiern (verdarben und ließen Feinde schlüpfen) bringt jedes Stück Zerg-Beute ein zufälliges Gebäude in
-- zufälliger Qualität (wie Hive-Waffen nach Fortschritt). Mit LOCKED_CHANCE eines, dessen Rezept die Force noch nicht
-- freigeschaltet hat – jedes gesperrte, auch sehr späte (User: „nicht nur gesperrte, aber es kann sein“).
erm.BUILDING = "nh-faction-building"
erm.LOCKED_CHANCE = 0.35

-- Keine Gebäude: Einheiten, Fahrzeuge, Züge, Roboter.
local NOT_BUILDING = {unit = true, car = true, ["spider-vehicle"] = true, locomotive = true, ["cargo-wagon"] = true,
  ["fluid-wagon"] = true, ["artillery-wagon"] = true, ["infinity-cargo-wagon"] = true, ["construction-robot"] = true,
  ["logistic-robot"] = true, ["combat-robot"] = true}
local buildable_cache  -- {item-name = {recipe-name, ...}}
local function buildable()
  if buildable_cache then return buildable_cache end
  buildable_cache = {}
  for rname, r in pairs(prototypes.recipe) do
    -- Recycling und Nomads Materie-Rekombinator (ncs-recombine-*, für jedes Item freigeschaltet) zählen nicht
    if not r.hidden and not rname:find("recycling", 1, true) and not rname:find("recombine", 1, true)
      and not rname:find("^nh%-") then
      for _, p in pairs(r.products) do
        local item = p.type == "item" and prototypes.item[p.name]
        -- ohne Schrott (Holzkisten, Brennstoff-Bohrer, Masten …, scripts/loot-pool.lua)
        if item and item.place_result and not NOT_BUILDING[item.place_result.type] and not item.hidden
          and lootpool.good(item)
          and item.type ~= "space-platform-starter-pack"
          and not (item.flags and item.flags.spawnable) and not p.name:find("^nh%-")
          and not p.name:find("^enemy_erm_") and not p.name:find("^erm_")
          and not p.name:find("--controllable--", 1, true) then
          local list = buildable_cache[p.name] or {}
          list[#list + 1] = rname
          buildable_cache[p.name] = list
        end
      end
    end
  end
  return buildable_cache
end

-- Gesperrte Gebäude der Force (Item-Namen, sortiert); `any` = alle baubaren.
function erm.locked_buildings(force, any)
  local out = {}
  for name, recipes in pairs(buildable()) do
    local open = false
    if not any then
      for _, rname in pairs(recipes) do
        local r = force.recipes[rname]
        if r and r.enabled then open = true break end
      end
    end
    if not open then out[#out + 1] = name end
  end
  table.sort(out)
  return out
end

-- `count` Gebäude für `force`: je Stück ein Gebäude (Kleinzeug wie Bänder/Masten im Bündel).
function erm.roll_buildings(force, count)
  -- Einstellung „Anteil Gebäude“ 0 → gemischte Ware statt Gebäuden
  if lootpool.building_share() <= 0 then return lootfly.expanders["nh-ship-salvage"](force, count) end
  local function usable(names)
    local out = {}
    for _, name in ipairs(names) do if lootpool.allowed(prototypes.item[name]) then out[#out + 1] = name end end
    return out
  end
  local locked, all = usable(erm.locked_buildings(force)), usable(erm.locked_buildings(force, true))
  if #all == 0 then return {} end
  local tier = progress.tier(force) or 0
  local out = {}
  for _ = 1, count do
    local list = (#locked > 0 and math.random() < erm.LOCKED_CHANCE) and locked or all
    local item = prototypes.item[list[math.random(#list)]]
    local n = item.stack_size >= 50 and math.random(10, 25) or item.stack_size >= 10 and math.random(2, 5) or 1
    out[#out + 1] = {name = item.name, count = lootpool.scale(math.min(n, item.stack_size)),
      quality = config.loot_quality(tier)}
  end
  return out
end
lootfly.expanders[erm.BUILDING] = erm.roll_buildings

-- Spielbare Einheiten/Gebäude als Missionsbeute (User, 2026-12-04: „ERM-Gebäude als Loot“). Je Rasse:
-- units = {Item, {min, max}, ab Stufe}, building = Fabrikgebäude (Chance je Stufe, ab sure_level sicher).
-- RedArmy hat keine spielbaren Einheiten → Terraner-Ausrüstung (nur mit erm_terran).
erm.PLAYABLE = {
  zerg = {
    units = {{"enemy_erm_zerg--controllable--zergling", {5, 15}, 1}, {"enemy_erm_zerg--controllable--hydralisk", {2, 6}, 2},
      {"enemy_erm_zerg--controllable--mutalisk", {2, 4}, 3}, {"enemy_erm_zerg--controllable--guardian", {1, 3}, 4},
      {"enemy_erm_zerg--controllable--ultralisk", {1, 2}, 5}},
    building = "enemy_erm_zerg--controllable--hatchery",
  },
  toss = {
    units = {{"enemy_erm_toss--controllable--zealot", {4, 10}, 1}, {"enemy_erm_toss--controllable--dragoon", {2, 5}, 2},
      {"enemy_erm_toss--controllable--darktemplar", {2, 4}, 3}, {"enemy_erm_toss--controllable--corsair", {1, 3}, 4},
      {"enemy_erm_toss--controllable--archon", {1, 2}, 5}},
    building = "enemy_erm_toss--controllable--nexus",
  },
  redarmy = {
    units = {{"erm_terran--marine--mk1", {5, 15}, 1}, {"erm_terran--firebat--mk1", {2, 6}, 2},
      {"erm_terran--bunker-turret--mk1", {1, 3}, 2}, {"erm_terran--siege_tank", {1, 2}, 4},
      {"erm_terran--goliath", {1, 3}, 4}},
    building = "erm_terran--barrack",
  },
}
erm.BUILDING_CHANCE = {per_level = 0.15, sure_level = 4}

-- Einmal je Mission gewürfelt (missions.bonus): 2 Einheiten-Arten bis zur Stufe (Menge wächst mit der Stufe), dazu
-- vielleicht das Fabrikgebäude.
function erm.extra_loot(site)
  local p = erm.PLAYABLE[site.foe_race or ""]
  if not p then return {} end
  local lvl = erm.level(site)
  local pool = {}
  for _, u in pairs(p.units) do
    if lvl >= u[3] and prototypes.item[u[1]] then pool[#pool + 1] = u end
  end
  local out = {}
  for _ = 1, math.min(2, #pool) do
    local i = math.random(#pool)
    local u = table.remove(pool, i)
    local n = math.random(u[2][1], u[2][2])
    out[#out + 1] = {name = u[1], count = math.max(1, math.floor(n * (0.7 + 0.15 * lvl) + 0.5)), quality = "normal"}
  end
  local b = p.building
  if b and prototypes.item[b] and (lvl >= erm.BUILDING_CHANCE.sure_level
    or math.random() < erm.BUILDING_CHANCE.per_level * lvl) then
    out[#out + 1] = {name = b, count = 1, quality = "normal"}
  end
  -- Bauplan einer Truppe dieser Fraktion (User 2026-12-17)
  local plan = raceplans.item(site.foe_race)
  if plan and math.random() < (lvl >= raceplans.HARD_LEVEL and raceplans.HARD_CHANCE or raceplans.MISSION_CHANCE) then
    out[#out + 1] = {name = plan, count = 1}
  end
  return out
end

-- ===== Fraktions-Überfälle (User, 2026-12-04: „Invasionen von jeder Fraktion“) =====
-- Statt ERMs eigener interplanetarer Überfälle (in settings-final-fixes fest aus) ist ein Teil der Nomad-Hive-
-- Überfälle (invasions.early_tick) ein Trupp einer ERM-Rasse: Zerg graben sich aus, Protoss warpen ein, die Rote
-- Armee landet. Abgewehrt → Fraktions-Item + Zufallsbeute.
erm.RAID = {chance = 0.4, units = 4, per_tier = 2, item = 5, item_per_tier = 3}

-- Zufällige aktive Rasse, oder nil (kein ERM / Würfel sagt Hive).
function erm.raid_race()
  local list = {}
  for race in pairs(erm.RACES) do if active(race) then list[#list + 1] = race end end
  if #list == 0 or math.random() >= erm.RAID.chance then return nil end
  table.sort(list)
  return list[math.random(#list)]
end

function erm.raid_level(tier)
  return math.max(1, math.min(10, 1 + math.floor((tier or 0) / 2) + menace.erm_levels()))
end

-- Namen eines Trupps (für den Abwurf aus dem Orbit, User 2026-12-06): wie raid_spawn, aber ohne zu erzeugen.
function erm.raid_names(race, tier, n)
  local r = erm.RACES[race]
  local lvl = erm.raid_level(tier)
  local pool = r.units[math.min(3, band(lvl) + menace.bands())]
  local out = {}
  for _ = 1, n do out[#out + 1] = erm.name(race, pool[math.random(#pool)], math.min(10, lvl)) end
  return out
end

-- Trupp der Rasse bei `at` erzeugen (n Einheiten, Stufe nach Fortschritt).
function erm.raid_spawn(surface, race, tier, at, n)
  surface.request_to_generate_chunks(at, 1)
  surface.force_generate_chunk_requests()
  return units_at(surface, race, erm.raid_level(tier), at, n, 14)
end

-- Trupp (lebende Einheiten) als Gruppe der Rassen-Force auf `target` schicken.
function erm.send(surface, race, units, target)
  if not (erm.RACES[race] and target and target.valid) then return nil end
  for _, u in pairs(units) do if u.valid then erm.order(u, target) end end
  return target
end

-- Einheit auf ein Ziel: das Gebäude selbst angreifen, unterwegs auf alles reagieren; geht das nicht, hinlaufen und
-- dort das Gebiet angreifen. Einzeln statt als Gruppe: Gruppen der ERM-Forces blieben im Test mit Angriffsbefehl
-- stehen (Zustand „greift an“, keine Bewegung), Einzelbefehle laufen.
-- Fix 2026-12-06 (User: „Protoss und Rote Armee schienen meine Gebäude nicht anzugreifen“): mit dem Befehl
-- „dieses Gebäude angreifen“ blieben ERM-Einheiten neben dem Ziel stehen (Ofen im Test 10 s ohne Schaden);
-- „Gebiet angreifen“ um das Ziel greift sofort an.
function erm.order(u, target)
  local c = u.commandable
  if not c then return end
  pcall(c.set_command, {type = defines.command.attack_area, destination = target.position, radius = 12,
    distraction = defines.distraction.by_anything})
end

function erm.raid_loot(race, tier)
  local r = erm.RACES[race]
  if not r or not prototypes.item[r.loot] then return {} end
  local n = erm.RAID.item + erm.RAID.item_per_tier * (tier or 0)
  local out = {}
  if r.loot == erm.BUILDING then
    out[1] = {name = r.loot, count = 1 + math.floor((tier or 0) / 4)}
    out[2] = {name = "enemy_erm_zerg--larva_egg", count = n}  -- Zutat der eigenen Zerg-Truppen
  else
    out[1] = {name = r.loot, count = n}
  end
  local plan = raceplans.item(race)
  if plan and math.random() < raceplans.RAID_CHANCE then out[#out + 1] = {name = plan, count = 1} end
  return out
end

-- Beute, wenn das ganze Lager zerstört ist (statt Hive-Kernen).
function erm.base_loot(site)
  local r = erm.RACES[site.foe_race or ""]
  if not r then return {} end
  if r.loot == erm.BUILDING then
    return {{name = r.loot, count = 1 + math.floor(erm.level(site) / 2)},
      {name = "enemy_erm_zerg--larva_egg", count = 8 + 4 * erm.level(site)}}
  end
  return {{name = r.loot, count = 8 + 4 * erm.level(site)}}
end

-- Gegenwehr am Boden: Alarm einmal, dann alle WAVES.every eine Welle der Rasse aus den eigenen Gebäuden zum Ziel.
function erm.defend(parent, site, target, dist2)
  local r = erm.RACES[site.foe_race or ""]
  if not r then return end
  local surface = site.surface
  if not site.alerted then
    site.alerted = true
    config.tell(target.force, {"nomad-hive.erm-defends", {"nomad-hive.erm-race-" .. site.foe_race},
      config.loc_name("nh-hive-" .. parent)})
    target.force.play_sound{path = "utility/alert_destroyed"}
  end
  if site.next_wave and game.tick < site.next_wave then return end
  site.next_wave = game.tick + erm.WAVES.every
  local lvl = erm.level(site)
  local close = math.sqrt(dist2 or 0) < (site.no_land or 60) + 40
  local n = math.floor((erm.WAVES.wave + erm.WAVES.per_level * lvl) * (close and 1.5 or 1))
  local alive = surface.count_entities_filtered{type = "unit", force = r.force}
  n = math.max(0, math.min(n, erm.WAVES.max_units - alive))
  local homes = surface.find_entities_filtered{force = r.force, type = "unit-spawner"}
  local units = {}
  if #homes > 0 then
    for i = 1, n do
      local h = homes[(i - 1) % #homes + 1]
      for _, u in pairs(units_at(surface, site.foe_race, lvl, h.position, 1, 10)) do units[#units + 1] = u end
    end
  end
  -- Einheiten, die schon im Lager stehen, gehen mit.
  local at, home = site.base_at, (site.no_land or 60)
  for _, u in pairs(surface.find_entities_filtered{type = "unit", force = r.force,
    area = {{at.x - home, at.y - home}, {at.x + home, at.y + home}}, limit = 60}) do
    units[#units + 1] = u
  end
  if #units == 0 then return end
  for _, u in pairs(units) do if u.valid then erm.order(u, target) end end
end

-- Missions-Arten. Namen mit Präfix, ohne Stufe (missions zählt alle Stufen). Locale: [nomad-hive-mphase] erm-<rasse>-<n>.
local Z, T, R = "enemy_erm_zerg--", "enemy_erm_toss--", "enemy_erm_redarmy--"
local EGG, CRYSTAL, ORGAN = "enemy_erm_zerg--larva_egg", "enemy_erm_toss--crystal", "enemy_erm_redarmy--organ"
local B = erm.BUILDING
erm.TYPES = {}
erm.SHIPS = {}
if active("zerg") then
  erm.TYPES["erm-zerg"] = {icon = "item/" .. EGG, foe = "zerg",
    {{k = "camps", n = 2}, loot = {{B, 1}}},
    {{k = "kill", label = "erm-colonies", names = {Z .. "sunken_colony", Z .. "spore_colony"}}, loot = {{B, 1}}},
    {{k = "hold", minutes = 3}},
    {{k = "kill", label = "erm-hatch", names = {Z .. "hatchery", Z .. "lair", Z .. "hive"}}, loot = {{B, 2}}},
    {{k = "base", label = "erm"}},
  }
  erm.SHIPS["erm-zerg"] = {class = "base", role = "erm", mission = "erm-zerg", foe = "zerg", loot = {{B, 3}, {EGG, 40}}}
end
if active("toss") then
  erm.TYPES["erm-toss"] = {icon = "item/" .. CRYSTAL, foe = "toss",
    {{k = "kill", label = "erm-pylons", names = {T .. "pylon"}}, loot = {{CRYSTAL, 10}}},
    {{k = "camps", n = 1}, {k = "kill", label = "erm-cannons", names = {T .. "cannon", T .. "acid-cannon",
      T .. "shield_battery"}}, loot = {{CRYSTAL, 15}}},
    {{k = "kill", label = "erm-nexus", names = {T .. "nexus"}}, loot = {{CRYSTAL, 20}}},
    {{k = "base", label = "erm"}},
  }
  erm.SHIPS["erm-toss"] = {class = "base", role = "erm", mission = "erm-toss", foe = "toss", loot = {{CRYSTAL, 40}}}
end
if active("redarmy") then
  erm.TYPES["erm-redarmy"] = {icon = "item/" .. ORGAN, foe = "redarmy",
    {{k = "kill", label = "erm-turrets", names = {R .. "gun-turret", R .. "rocket-turret", R .. "laser-turret",
      R .. "tesla-turret"}}, loot = {{ORGAN, 10}}},
    {{k = "hold", minutes = 3}, {k = "camps", n = 1}},
    {{k = "kill", label = "erm-factories", names = {R .. "assemble-machine", R .. "electric-furnace", R .. "lab"}},
      loot = {{ORGAN, 20}}},
    {{k = "base", label = "erm"}},
  }
  erm.SHIPS["erm-redarmy"] = {class = "base", role = "erm", mission = "erm-redarmy", foe = "redarmy",
    loot = {{ORGAN, 40}}}
end
-- Besetzte Städte der Rassen (Siedlungen, scripts/towns.lua): Wachtürme, Rathaus, Verteidigung, dann befreit
for race, r in pairs(erm.RACES) do
  if active(race) then
    local kind = "erm-" .. race .. "-stadt"
    erm.TYPES[kind] = {icon = "item/" .. r.loot, foe = race, town = true,
      {{k = "kill", label = "town-towers", names = {"nh-town-tower-" .. race}}, loot = {{r.loot, 10}}},
      {{k = "seize", label = "townhall", offset = {0, -3}, vault = {{B, 2}, {r.loot, 15}, {"nh-ship-salvage", 4}}}},
      {{k = "base", label = "town"}},
    }
    erm.SHIPS[kind] = {class = "base", role = "erm", mission = kind, foe = race, town = "race", loot = {{B, 2}, {r.loot, 30}}}
  end
end
for name, def in pairs(erm.SHIPS) do config.SHIPS[name] = def end

return erm
