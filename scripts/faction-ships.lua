-- Fraktions-Schiffe (User, 2026-12-05: „Schiffe von Fraktionen, Basen von Fraktionen und Missionen für Fraktionen“).
-- Entwürfe kommen aus dem Generator (tools/shipgen/factiongen.py → scripts/ship-designs.lua, Feld `faction`):
-- Plattformen der Hive-Force mit echten ERM-Gebäuden (Zerg, Protoss, Rote Armee). Nur wenn ERM und die Rasse aktiv
-- sind; ohne ERM kommen sie nie vor (config.resolve und der Händler überspringen sie).
-- Hier: wie die ERM-Geschütze im Schiffskampf feuern (combat.lua), Auswahl je Rasse und Missions-Stufe, Orbit-Ziel
-- der Fraktions-Missionen.

local config = require("scripts.config")
local erm = require("scripts.erm-missions")
local shipnames = require("scripts.ship-names")
local menace = require("scripts.menace")

local factions = {}

-- ERM-Geschütze (Typ „turret“, ohne Munition/Strom) → Waffe im Schiffskampf:
-- ammo = Munition, deren Geschoss/Takt sie benutzen (wie ein Hive-Munitionsturm); energy = Art wie ein Elektroturm
-- (laser, plasma, pulse, beam, tesla); pd = Punktabwehr (fängt Raketen/Granaten ab wie Gatlings).
factions.GUNS = {
  zerg = {
    sunken_colony = {ammo = "cannon-shell"},             -- Säurestachel: Durchschlag wie eine Kanone
    sunken_colony_shortrange = {ammo = "cannon-shell"},
    spore_colony = {ammo = "piercing-rounds-magazine", pd = true},  -- Sporen: Streufeuer, Abwehr
  },
  toss = {
    cannon = {energy = "plasma"},                        -- Photonenkanone: Schildbrecher
    cannon_shortrange = {energy = "plasma"},
    ["interceptor-cannon"] = {energy = "pulse"},
    ["acid-cannon"] = {ammo = "explosive-rocket"},
    shield_battery = {energy = "beam"},
    shield_battery_shortrange = {energy = "beam"},
  },
  redarmy = {
    ["gun-turret"] = {ammo = "piercing-rounds-magazine", pd = true},
    ["gun-turret-short"] = {ammo = "piercing-rounds-magazine", pd = true},
    ["rocket-turret"] = {ammo = "rocket"},
    ["laser-turret"] = {energy = "laser"},
    ["tesla-turret"] = {energy = "tesla"},
  },
}

local gun_cache = {}
-- Waffe eines Gebäudes (nil = kein Fraktions-Geschütz). Name: enemy_erm_<rasse>--<name>--<stufe>.
function factions.gun(entity)
  local name = entity.name
  local g = gun_cache[name]
  if g == nil then
    local race, base = name:match("^enemy_erm_(%w+)%-%-(.+)%-%-%d+$")
    g = race and factions.GUNS[race] and factions.GUNS[race][base] or false
    gun_cache[name] = g
  end
  return g or nil
end

local CLASS_INDEX = config.CLASS_INDEX

-- Entwürfe der Rasse, nach Klasse.
local by_race
local function designs(race)
  if not by_race then
    by_race = {}
    for name, def in pairs(config.SHIPS) do
      if def.faction and CLASS_INDEX[def.class] then
        local r = by_race[def.faction] or {}
        by_race[def.faction] = r
        local l = r[def.class] or {}
        r[def.class] = l
        l[#l + 1] = name
      end
    end
    for _, r in pairs(by_race) do for _, l in pairs(r) do table.sort(l) end end
  end
  return by_race[race]
end

-- Fraktions-Schiff der Rasse bis Klasse `cap` (1–5): die größte vorhandene Klasse ≤ cap. nil = keins/ERM fehlt.
function factions.pick(race, cap)
  if not erm.active(race) then return nil end
  local r = designs(race)
  if not r then return nil end
  for i = math.max(1, math.min(7, cap or 7)), 1, -1 do  -- seit 2026-12-07 bis Dreadnought
    for cls, idx in pairs(CLASS_INDEX) do
      local l = idx == i and r[cls]
      if l and #l > 0 then return l[math.random(#l)] end
    end
  end
end

-- Einheit der Brut (combat.brood): aus der Einheiten-Liste der Rasse (erm.RACES, Band nach Schiffs-Stufe 1–5),
-- ERM-Stufe = Schiffs-Stufe.
function factions.brood_unit(race, tier)
  local r = erm.RACES[race]
  if not (r and erm.active(race)) then return nil end
  local band = math.min(3, (tier <= 2 and 1 or (tier <= 4 and 2 or 3)) + menace.bands())
  local pool = r.units[band]
  return erm.name(race, pool[math.random(#pool)], math.max(1, math.min(10, tier + menace.erm_levels())))
end

-- ===== Fraktions-Basen (User, 2026-12-05: „die Basen der Fraktionen brauchen noch sehr viel mehr Liebe“) =====
-- Entwürfe aus dem Generator (tools/shipgen/factionbases.py → scripts/base-designs.lua): role "faction" (Größe s/m/l
-- nach Missions-Stufe) und "faction-camp" (Missions-Ziel „camps“). Gebaut unter der Force der Rasse, ERM-Stufe nach
-- Missions-Stufe (erm.level), manche Geschütze/Nester in Qualität.

local function size_of(tier)
  tier = tier or 0
  return tier <= 2 and "s" or (tier <= 5 and "m" or "l")
end

local function pick(race, role, size)
  local list = {}
  for name, def in pairs(config.SHIPS) do
    if def.class == "base" and def.role == role and def.faction == race and (not size or def.size == size) then
      list[#list + 1] = name
    end
  end
  table.sort(list)
  return #list > 0 and list[math.random(#list)] or nil
end

-- Garnison: Einheiten der Rasse im Lager (wie erm.build: 6 + 3 je Stufe).
local function garrison(surface, race, lvl, at, n, spread)
  local r = erm.RACES[race]
  for _ = 1, n do
    local name = factions.brood_unit(race, math.min(5, lvl))
    local pos = name and surface.find_non_colliding_position(name, {at.x + math.random(-spread, spread),
      at.y + math.random(-spread, spread)}, 10, 1)
    if pos then pcall(surface.create_entity, {name = name, position = pos, force = r.force}) end
  end
end

-- Hauptlager aus einem Generator-Entwurf. `lay` = sites.lay_base. false = kein Entwurf (dann erm.build).
-- Setzt die Felder, die hive-sites für eine Basis erwartet (wie erm.build).
function factions.build_base(surface, site, at, lay)
  local race = site.foe_race
  local r = race and erm.RACES[race]
  local kind = r and pick(race, "faction", size_of(site.tier))
  if not kind then return false end
  local lvl = erm.level(site)
  lay(surface, config.SHIPS[kind], at, {force = r.force, level = lvl, tier = site.tier or 0})
  garrison(surface, race, lvl, at, 6 + 3 * lvl, 14)
  site.surface = surface
  site.base_built = true
  site.base_at = at
  site.foe = r.force
  site.faction_base = kind
  local reach = 0
  for _, e in pairs(surface.find_entities_filtered{force = r.force, type = {"unit-spawner", "turret", "artillery-turret"}}) do
    local dx, dy = e.position.x - at.x, e.position.y - at.y
    reach = math.max(reach, math.sqrt(dx * dx + dy * dy))
  end
  site.no_land = math.ceil(reach + config.NO_LAND_MARGIN)
  site.zone = rendering.draw_circle{surface = surface, target = at, radius = site.no_land,
    color = {r = 0.8, g = 0.5, b = 0.1, a = 0.6}, width = 6, filled = false, draw_on_ground = true, visible = false}
  site.zone_seen = nil
  return true
end

-- Kleines Lager (Missions-Ziel „camps“) aus einem Entwurf. Radius oder nil (dann erm.build_camp).
function factions.build_camp(site, at, lay)
  local race = site.foe_race
  local r = race and erm.RACES[race]
  local kind = r and site.surface and site.surface.valid and pick(race, "faction-camp")
  if not kind then return nil end
  local def = config.SHIPS[kind]
  local lvl = erm.level(site)
  lay(site.surface, def, at, {force = r.force, level = lvl, tier = site.tier or 0})
  garrison(site.surface, race, lvl, at, 3 + lvl, 6)
  return 16
end

-- Zufällige Gegner-Seite für Missionen und Außenposten (User, 2026-12-05: „Außenposten random von jeder Fraktion,
-- mit Fraktions-Schiff und Basis, Missionen auch random“): Hive und jede aktive Rasse gleich oft.
-- nil = Hive, sonst die Missions-Art der Rasse ("erm-zerg" …).
function factions.roll()
  local list = erm.kinds()
  local i = math.random(#list + 1)
  return list[i]
end

-- Titel vor dem Eigennamen („Zerg-Brutschiff „Vex'Karath““), nil = kein Fraktions-Schiff.
function factions.title(kind)
  local def = config.SHIPS[kind]
  return def and def.faction and shipnames.title(kind) or nil
end

-- Orbit-Ziel der Fraktions-Missionen: in Phase 1 wartet zusätzlich ein Schiff der Rasse (Entscheidung des Users:
-- Fraktions-Schiffe in der Orbit-Phase). Als weiteres Ziel der ersten Phase, damit Phasen-Nummern und -Texte bleiben.
for kind, def in pairs(erm.TYPES) do
  local race = def.foe
  local first = def[1]
  if race and first and designs(race) then
    local has = false
    for _, obj in ipairs(first) do if obj.k == "orbit" then has = true end end
    if not has then first[#first + 1] = {k = "orbit", label = "faction", ships = {"faction:" .. race}} end
  end
end

-- Zerg-Fleisch heilt (User 2026-12-10, config.FACTION_DEFENSE.zerg_heal): im Schiffskampf je Sekunde (combat.tick)
-- jedes Zerg-Gebäude der Plattform um diesen Anteil seines Lebens. Liste je Fläche 10 s zwischengespeichert (storage,
-- damit alle Spieler im Mehrspieler dasselbe heilen).
function factions.zerg_heal(platform)
  local d = config.FACTION_DEFENSE
  if not (platform.valid and d.zerg_heal > 0) then return end
  local surface = platform.surface
  storage.nh_zerg_heal = storage.nh_zerg_heal or {}
  local c = storage.nh_zerg_heal[surface.index]
  if not c or game.tick >= c.until_tick then
    local list = {}
    local n = #d.zerg_prefix
    for _, e in pairs(surface.find_entities_filtered{force = platform.force}) do
      if e.name:sub(1, n) == d.zerg_prefix and e.is_entity_with_health then list[#list + 1] = e end
    end
    c = {until_tick = game.tick + 600, list = list}
    storage.nh_zerg_heal[surface.index] = c
  end
  local secs = config.FIRE_TICKS / 60
  for _, e in pairs(c.list) do
    if e.valid and e.health < e.max_health then e.health = e.health + e.max_health * d.zerg_heal * secs end
  end
end

return factions
