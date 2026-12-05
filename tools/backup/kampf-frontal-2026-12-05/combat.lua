-- Schiffskampf zwischen zwei Plattformen am selben Ort (wie Space Warfare, eigene Umsetzung):
-- Jedes Geschuetz feuert pro Salve, das Skript erzeugt die Geschosse ueber dem Ziel auf der anderen Flaeche.
-- Dazu Enterer: Drohnen von allen Seiten und Soldaten per Enterkapsel auf dem Spielerschiff.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local movers = require("scripts.movers")
local shields = require("scripts.shields")
local lootfly = require("scripts.loot-fly")
local progress = require("scripts.progress")
local skills = require("scripts.hive-skills")
local factions = require("scripts.faction-ships")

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

-- Leistung (User, 2026-12-02: „starke Lags am Anfang des Kampfes und bei Railgun-Schüssen“): Gemessen an einem
-- Schiff mit 4800 Gebäuden auf 160 × 160 Feldern kosteten das Sammeln aller Ziele 14 ms (alle 10 s) und die
-- Ausdehnung über alle Felder 25 ms. Jetzt wächst beides nicht mehr mit der Schiffsgröße:
-- Ausdehnung = Chunks, die Fundament haben, dann nur die Randstreifen genau; Ziele = nur Geschütze/Spawner und
-- Mauern als Liste, „irgendein Gebäude“ wird an einer zufälligen Stelle der Ausdehnung gesucht.

local TURRET_TYPES = {"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret", "unit-spawner", "turret"}

-- Ausdehnung einer Plattform (Felder außer leerem Raum), je Kampf 5 Minuten gemerkt.
local function box_of(f, platform)
  f.boxes = f.boxes or {}
  local b = f.boxes[platform.index]
  if b and game.tick < b.until_tick then return b end
  local prof = storage.nh_prof and helpers.create_profiler()
  local surface = platform.surface
  -- 1) grob: Chunks mit Fundament
  local cl, cr, ct, cb
  for chunk in surface.get_chunks() do
    local a = chunk.area
    if surface.count_tiles_filtered{area = a, name = "empty-space", invert = true, limit = 1} > 0 then
      local x, y = chunk.x, chunk.y
      if not cl then cl, cr, ct, cb = x, x, y, y
      else
        if x < cl then cl = x end
        if x > cr then cr = x end
        if y < ct then ct = y end
        if y > cb then cb = y end
      end
    end
  end
  b = {left = 0, right = 0, top = 0, bottom = 0, until_tick = game.tick + 5 * 3600}
  if cl then
    local L, R, T, B = cl * 32, cr * 32 + 32, ct * 32, cb * 32 + 32
    local function solid(area)
      return surface.count_tiles_filtered{area = area, name = "empty-space", invert = true, limit = 1} > 0
    end
    -- 2) genau: Randstreifen von außen nach innen (höchstens 32 Schritte je Seite)
    local top, bottom, left, right = T, B - 1, L, R - 1
    while top < B - 1 and not solid{{L, top}, {R, top + 1}} do top = top + 1 end
    while bottom > top and not solid{{L, bottom}, {R, bottom + 1}} do bottom = bottom - 1 end
    while left < R - 1 and not solid{{left, T}, {left + 1, B}} do left = left + 1 end
    while right > left and not solid{{right, T}, {right + 1, B}} do right = right - 1 end
    b.left, b.right, b.top, b.bottom = left + 0.5, right + 0.5, top + 0.5, bottom + 0.5
  end
  f.boxes[platform.index] = b
  if prof then prof.stop() log({"", "[nh-prof]   box ", platform.name, " ", prof}) end
  return b
end

-- Ziele auf einer Plattform, alle 10 s neu: Geschütze/Spawner und Mauern als Liste (Engine-Filter, billig).
local function targets(f, platform)
  f.targets = f.targets or {}
  local list = f.targets[platform.index]
  if list and game.tick < (list.until_tick or 0) then return list end
  local prof = storage.nh_prof and helpers.create_profiler()
  local surface, force = platform.surface, platform.force
  list = {until_tick = game.tick + 600, surface = surface, force = force, box = box_of(f, platform),
    military = surface.find_entities_filtered{type = TURRET_TYPES, force = force},
    walls = surface.find_entities_filtered{type = {"wall", "gate"}, force = force},
    -- Hubs sind kein Ziel – außer bei Hive-Schiffen: die sind erst besiegt, wenn ihr Hub fällt (User).
    hive = force.name == config.FORCE,
    any = surface.count_entities_filtered{force = force, limit = 2} > (force.name == config.FORCE and 0 or 1),
    pool = {}}
  -- Vorrat zufälliger Gebäude (für „irgendein Gebäude“), einmal je Auffrischung statt einer Suche je Kugel
  local b = list.box
  for _ = 1, 40 do
    local x = b.left + math.random() * (b.right - b.left)
    local y = b.top + math.random() * (b.bottom - b.top)
    for _, e in pairs(surface.find_entities_filtered{position = {x, y}, radius = 4, force = force, limit = 4}) do
      if e.valid and e.is_entity_with_health and e.type ~= "unit"
        and true --[[ Hubs aller Seiten (User 2026-12-04) ]] then
        list.pool[#list.pool + 1] = e
        break
      end
    end
  end
  f.targets[platform.index] = list
  if prof then prof.stop() log({"", "[nh-prof]   targets ", platform.name, " ", #list.military, " ", prof}) end
  return list
end

local function targetable(e, list)
  return e.valid and e.is_entity_with_health and e.type ~= "unit"
    and true --[[ Hubs aller Seiten (User 2026-12-04) ]]
end

-- Meist ein Geschütz oder Hangar (MILITARY_CHANCE), sonst irgendein Gebäude an einer zufälligen Stelle des Schiffs.
local function random_target(list)
  if #list.military > 0 and math.random() < config.MILITARY_CHANCE then
    for _ = 1, 8 do
      local e = list.military[math.random(1, #list.military)]
      if e and e.valid then return e end
    end
  end
  local pool = list.pool or {}
  for _ = 1, 8 do
    local e = pool[math.random(1, math.max(1, #pool))]
    if e and e.valid then return e end
  end
  for _, e in pairs(list.military) do
    if e.valid then return e end
  end
  for _, e in pairs(list.walls) do
    if e.valid then return e end
  end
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

local TURRETS = {"ammo-turret", "electric-turret", "artillery-turret", "turret"}  -- turret: ERM-Geschütze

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

-- Fehlschuss? (config.HIT_CHANCE) → Punkt MISS_DISTANCE Felder neben `p` in zufälliger Richtung, sonst nil.
local function miss_point(p)
  if math.random() < (config.HIT_CHANCE or 1) then return nil end
  local d = config.MISS_DISTANCE or {3, 8}
  local r = d[1] + math.random() * (d[2] - d[1])
  local a = math.random() * 2 * math.pi
  return {x = p.x + math.cos(a) * r, y = p.y + math.sin(a) * r}
end

-- Railgun: ein durchschlagender Schuss in gerader Linie aus der Richtung des Feindschiffs auf ein markiertes
-- Ziel (sonst ein Geschuetz/Hangar), trifft alles auf der Linie (auch durch Mauern), Hubs ausgenommen.
local function rail_shot(f, shooter, target, list, forced)
  local victim = (forced and forced.valid and forced) or aimed(f, target) or random_target(list)
  if not victim then return end
  local box = box_of(f, target)
  local side = f.side and f.side[target.index] or "north"
  local p = victim.position
  -- Fehlschuss: Linie seitlich versetzt (trifft dann, was zufällig auf der Linie liegt)
  if math.random() >= (config.HIT_CHANCE or 1) then
    local d = config.MISS_DISTANCE or {3, 8}
    local off = (d[1] + math.random() * (d[2] - d[1])) * (math.random() < 0.5 and -1 or 1)
    if side == "north" or side == "south" then p = {x = p.x + off, y = p.y} else p = {x = p.x, y = p.y + off} end
  end
  local sx, sy, ex, ey
  if side == "north" then sx, sy, ex, ey = p.x, box.top - config.START_DISTANCE, p.x, box.bottom + 5
  elseif side == "south" then sx, sy, ex, ey = p.x, box.bottom + config.START_DISTANCE, p.x, box.top - 5
  elseif side == "west" then sx, sy, ex, ey = box.left - config.START_DISTANCE, p.y, box.right + 5, p.y
  else sx, sy, ex, ey = box.right + config.START_DISTANCE, p.y, box.left - 5, p.y end
  local surface = target.surface
  rendering.draw_line{color = {r = 0.6, g = 0.85, b = 1, a = 0.9}, width = 6, from = {sx, sy}, to = {ex, ey},
    surface = surface, time_to_live = 15}
  -- Die Linie ist immer achsenparallel: eine Suche über einen 1,6 Felder breiten Streifen statt einer je Feld
  -- (User, 2026-12-02: „ich glaube, die Railguns stottern“ – vorher 100+ Suchen je Schuss).
  local area = {{math.min(sx, ex) - 0.8, math.min(sy, ey) - 0.8}, {math.max(sx, ex) + 0.8, math.max(sy, ey) + 0.8}}
  for _, e in pairs(surface.find_entities_filtered{area = area, force = target.force}) do
    if e.valid and e.is_entity_with_health and e.type ~= "unit"
      and true --[[ Hubs aller Seiten treffbar (User 2026-12-04) ]] then
      -- Railgun durchschlägt Schilde (Waffen-Rollen, User 2026-12-03): kein absorb_at
      shields.direct_damage(e, config.RAIL_DAMAGE, shooter.force, "physical")
    end
  end
  surface.create_entity{name = "big-explosion", position = p}
end

-- Eine Salve aller Munitions-Geschuetze von `shooter` auf `target`.
local laser_volley, may_fire, forced
-- Munition, die nicht in config.AMMO_SHOTS steht (andere Mods), nach ihrer Kategorie behandeln.
local guessed = {}
-- Echte Geschosse je Munition (prototypes/ammo-shots.lua, User 2026-12-03: Spezialmunition im All).
local AMMO_MAP
local function ammo_map()
  if AMMO_MAP == nil then
    local md = prototypes.mod_data and prototypes.mod_data["nh-ammo-shots"]
    AMMO_MAP = md and md.data or {}
  end
  return AMMO_MAP
end
function combat.artillery_projectile(ammo)
  local e = ammo and ammo_map()[ammo]
  return e and e.artillery and prototypes.entity[e.projectile] and e.projectile or "artillery-projectile"
end

local function shot_of(name)
  local known = config.AMMO_SHOTS[name]
  if known then return known end
  if guessed[name] ~= nil then return guessed[name] or nil end
  local item = prototypes.item[name]
  local cat = item and item.ammo_category and item.ammo_category.name
  local shot = cat and config.AMMO_BY_CATEGORY[cat] or (cat and config.AMMO_BY_CATEGORY.default) or false
  local real = ammo_map()[name]
  if real and shot and not real.artillery and prototypes.entity[real.projectile] then
    -- wie die Kategorie (Anzahl, Streufeuer), aber mit dem echten Geschoss der Munition
    local copy = {}
    for k, v in pairs(shot) do copy[k] = v end
    copy.projectile = real.projectile
    copy.spray = real.spray or nil
    if not copy.spray and not copy.rail then copy.count = 1 end
    shot = copy
  end
  guessed[name] = shot
  return shot or nil
end
combat.shot_of = shot_of
combat.list = fights

-- Stärke eines Turms im Schiffskampf (User: „viele Geschütze und Mod-Elemente sind noch nicht eingebaut“): bisher
-- schoss jeder Turm seiner Kategorie gleich. Jetzt Feuerrate und Schadensbonus gegen den Vanilla-Turm derselben
-- Kategorie (gun-turret, rocket-turret, laser-turret …), begrenzt auf 0,5–5. Z. B. Heavy Gun ×3, W93-Gatling ×4,
-- Bob-Laser 5 ×5, Hive-Gatling/-Laser ×2. Mörser, Railgun und Tesla bleiben bei 1 (eigener Takt).
local POWER_REF = {bullet = {6, 1}, rocket = {120, 1}, ["cannon-shell"] = {120, 1}, ["shotgun-shell"] = {40, 1},
  laser = {40, 2}}
local power_cache = {}
local HIVE_POWER = {["nh-hive-mortar"] = 2, ["nh-hive-railgun"] = 2, ["nh-hive-tesla"] = 2, ["nh-hive-rocket"] = 2,
  ["nh-hive-gatling"] = 2, ["nh-hive-laser"] = 2}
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
  -- Hive-Funde mit eigenem Takt (Mörser, Railgun, Tesla) bzw. halbem Munitionsverbrauch: fest ×2
  p = HIVE_POWER[name] or p
  power_cache[name] = p
  return p
end
combat.power_of = power_of

-- Qualität des Turms (User, 2026-12-03): +30 % Feuerkraft je Stufe (config.QUALITY_BONUS), als zusätzliche
-- Geschosse je Salve ohne Mehrverbrauch – legendär feuert im Mittel 2,5 Raketen statt einer.
local function quality_of(entity)
  return 1 + config.QUALITY_BONUS * ((entity.quality and entity.quality.level) or 0)
end
combat.quality_of = quality_of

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
  tesla = {color = {r = 0.45, g = 0.85, b = 1, a = 1}, width = 2, ttl = 8, lines = 2},
  sniper = {color = {r = 1, g = 1, b = 1, a = 0.9}, width = 1, ttl = 6, muzzle = "explosion-gunshot"},
  artillery = {color = {r = 1, g = 0.7, b = 0.3, a = 0.7}, width = 5, ttl = 14, muzzle = "big-explosion"},
  beam = {color = {r = 0.4, g = 1, b = 0.8, a = 0.9}, width = 6, ttl = 40},
  thermal = {color = {r = 1, g = 0.55, b = 0.1, a = 0.9}, width = 4, ttl = 10},
  pulse = {color = {r = 1, g = 0.35, b = 0.6, a = 0.9}, width = 2, ttl = 4, lines = 3}
}

-- Art eines Turms für Spur und Geschoss.
local kind_cache = {}
local function kind_of(turret)
  local name = turret.name
  local k = kind_cache[name]
  if k then return k end
  if turret.type == "turret" then
    -- ERM-Geschütz (Fraktions-Schiff): Art aus faction-ships.GUNS
    local g = factions.gun(turret)
    local ammo = g and g.ammo and prototypes.item[g.ammo]
    k = g and g.energy or (ammo and ammo.ammo_category and ammo.ammo_category.name) or "bullet"
    if not TRACE[k] then k = "bullet" end
  elseif turret.type == "electric-turret" then
    -- W93-Strahl war wegen „beam“ im Namen ein Tesla – jetzt eigene Arten (User 2026-12-03)
    k = name:find("plasma") and "plasma" or name:find("tesla") and "tesla" or name:find("beam") and "beam"
      or (name:find("tlaser") or name:find("thermal")) and "thermal"
      or (name:find("plaser") or name:find("pulse")) and "pulse" or "laser"
  elseif turret.type == "artillery-turret" then
    k = "artillery"
  else
    local ap = turret.prototype.attack_parameters
    k = ap and ap.ammo_categories and ap.ammo_categories[1] or "bullet"
    if not TRACE[k] then k = "bullet" end
    if name:find("sniper") then k = "sniper" end
  end
  kind_cache[name] = k
  return k
end

local BOLT = {laser = "nh-laser-bolt", plasma = "nh-plasma-bolt", tesla = "nh-tesla-bolt", pulse = "nh-pulse-bolt"}

-- Einzelgeschoss-Waffen (User: „10 Raketentürme = 10 Raketen“): je Turm und Salve genau ein Geschoss.
local SINGLE = {rocket = true, ["cannon-shell"] = true, laser = true, plasma = true, tesla = true}

-- Abklingzeit (Ticks) einer Geschützart; `shot` = Munitionsdaten (bei Munitionstürmen). Einzelgeschoss-Waffen
-- feuern bei stärkeren Türmen öfter (Takt ÷ Stärke, auf ganze Salven gerundet) statt mehr Geschosse auf einmal.
-- Alles × config.COMBAT_PACE (User, 2026-12-02: „Schiffskampf langsamer und spannender“); die Salve bleibt so groß
-- wie beim Grundtakt, der Kampf dauert also entsprechend länger.
local function base_cooldown(turret, shot)
  if shot and shot.mortar then return config.MORTAR_EVERY end
  if shot and shot.rail then return config.RAIL_EVERY end
  local kind = kind_of(turret)
  if kind == "artillery" then return config.WEAPONS.artillery_every end
  if kind == "sniper" then return config.WEAPONS.sniper_every end
  local base = turret.type == "electric-turret" and config.LASER_EVERY
    or (config.COOLDOWN[kind] or config.COOLDOWN.default)
  if not SINGLE[kind] then return base end
  return math.max(1, math.floor(base / power_of(turret) / config.FIRE_TICKS + 0.5)) * config.FIRE_TICKS
end
function combat.cooldown(turret, shot)
  return base_cooldown(turret, shot) * (config.COMBAT_PACE or 1)
end

-- Startpunkt eines Geschosses beim Ziel: aus der Richtung, aus der der Gegner angreift (vorher immer Norden).
local function incoming(f, target, p)
  local side = f.side and f.side[target.index] or "north"
  local d, j = config.START_DISTANCE, math.random(-4, 4)
  if side == "north" then return {p.x + j, p.y - d}
  elseif side == "south" then return {p.x + j, p.y + d}
  elseif side == "west" then return {p.x - d, p.y + j}
  else return {p.x + d, p.y + j} end
end

local FX = {rocket = "nh-fx-rocket", ["cannon-shell"] = "nh-fx-cannon-projectile"}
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
  -- Raketen und Granaten fliegen sichtbar vom Turm weg Richtung Gegner (nur Grafik, kein Schaden).
  local fx = FX[kind]
  if fx and prototypes.entity[fx] then
    local tx, ty = edge(f, shooter, tp.x, tp.y, d)
    surface.create_entity{name = fx, position = tp, target = {tx, ty}, speed = 0.8, max_range = 200}
  end
  if kind == "laser" or kind == "plasma" or kind == "tesla" then
    rendering.draw_light{sprite = "utility/light_small", target = tp, surface = surface, color = t.color,
      scale = kind == "plasma" and 2 or 1, intensity = 1, time_to_live = t.ttl}
  end
end

-- Rollendes Feuer (2026-12-02, Ruckeln beim Schießen): eine Salve entsteht nicht in einem Tick, jeder Turm feuert
-- um bis zu LAUNCH_SPREAD Ticks versetzt (Spur + Geschosse). Warteschlange storage.nh_launch[tick] = {specs}.
local LAUNCH_SPREAD = 40
local function later(delay, spec)
  storage.nh_launch = storage.nh_launch or {}
  local t = game.tick + math.max(1, delay)
  local list = storage.nh_launch[t]
  if not list then
    list = {}
    storage.nh_launch[t] = list
  end
  list[#list + 1] = spec
end

-- ===== Waffen-Rollen (User, 2026-12-03: „die meisten Waffen im All sind langweilig – mach alle einzigartig“) =====
-- Gatling = Punktabwehr (fängt Raketen/Granaten ab), Schrot = Flak (Enterer), Rakete = Fläche, Kanone = Durchschlag,
-- Laser = trifft immer, Plasma = Schildbrecher, Tesla = Kette + Lähmung, Mörser = Mauern, Railgun = durch Schilde.
local W = config.WEAPONS

-- Zähler je Rolle (Tests/Balance): remote weapon_stats
local function count(what)
  storage.nh_wstats = storage.nh_wstats or {}
  storage.nh_wstats[what] = (storage.nh_wstats[what] or 0) + 1
end
function combat.weapon_stats() return storage.nh_wstats or {} end

-- Gelähmte Türme (Tesla) feuern nicht: storage.nh_stun[unit_number] = bis Tick.
local function stunned(turret)
  local s = storage.nh_stun
  local u = s and turret.unit_number and s[turret.unit_number]
  if not u then return false end
  if u > game.tick then return true end
  s[turret.unit_number] = nil
  return false
end
combat.stunned = stunned

local TURRET_SET = {["ammo-turret"] = true, ["electric-turret"] = true, ["fluid-turret"] = true, turret = true}
local function stun(e, ticks)
  if not (e.valid and TURRET_SET[e.type] and e.unit_number) then return end
  storage.nh_stun = storage.nh_stun or {}
  storage.nh_stun[e.unit_number] = game.tick + ticks
  count("stun")
  rendering.draw_sprite{sprite = "utility/electricity_icon", target = {entity = e, offset = {0, -1}}, surface = e.surface,
    x_scale = 0.8, y_scale = 0.8, tint = {r = 0.5, g = 0.85, b = 1}, time_to_live = ticks}
end

-- Abwehr eines Schiffs (je Kampf, alle 10 s neu): Gatlings mit Munition (Punktabwehr) und Schrot-Türme (Flak).
local function defense(f, platform)
  f.def = f.def or {}
  local d = f.def[platform.index]
  if d and game.tick < d.until_tick then return d end
  d = {until_tick = game.tick + 600, pd = {}, flak = {}}
  for _, t in pairs(platform.surface.find_entities_filtered{type = "ammo-turret", force = platform.force}) do
    local inv = t.get_inventory(defines.inventory.turret_ammo)
    local stack = inv and inv[1]
    if stack and stack.valid_for_read and not stunned(t) then
      local cat = stack.prototype.ammo_category and stack.prototype.ammo_category.name
      if cat == "bullet" and not t.name:find("sniper") then d.pd[#d.pd + 1] = t elseif cat == "shotgun-shell" then d.flak[#d.flak + 1] = t end
    end
  end
  -- ERM-Punktabwehr (Sporenkolonie, MG der Roten Armee)
  for _, t in pairs(platform.surface.find_entities_filtered{type = "turret", force = platform.force}) do
    local g = factions.gun(t)
    if g and g.pd and not stunned(t) then d.pd[#d.pd + 1] = t end
  end
  d.pd_chance = math.min(W.pd_max, #d.pd * W.pd_per)
  d.flak_chance = math.min(W.flak_max, #d.flak * W.flak_per)
  f.def[platform.index] = d
  return d
end

local function any_valid(list)
  for _ = 1, 4 do
    local e = list[math.random(#list)]
    if e and e.valid then return e end
  end
end

-- Abwehrfeuer sichtbar: Leuchtspur vom Turm zum Punkt (auf dessen Fläche).
local function defense_trace(turret, at, ttl, color)
  if not (turret and turret.valid) then return end
  rendering.draw_line{color = color or {r = 1, g = 0.9, b = 0.35, a = 0.9}, width = 1.5, from = turret, to = at,
    surface = turret.surface, time_to_live = ttl or 6}
  turret.surface.create_entity{name = "explosion-gunshot", position = turret.position, target = at}
end

-- Rolle eines Turms (Gefechtsleiste): gatling, flak, rocket, cannon, laser, plasma, tesla, mortar, railgun, flame.
local ROLE = {bullet = "gatling", ["shotgun-shell"] = "flak", rocket = "rocket", ["cannon-shell"] = "cannon"}
function combat.role(turret, shot)
  if shot and shot.rail then return "railgun" end
  if shot and shot.mortar then return "mortar" end
  if turret.type == "fluid-turret" then return "flame" end
  if turret.type == "electric-turret" or turret.type == "artillery-turret" then return kind_of(turret) end
  if kind_of(turret) == "sniper" then return "sniper" end
  local ap = turret.prototype.attack_parameters
  local cat = ap and ap.ammo_categories and ap.ammo_categories[1]
  if cat == "railgun" then return "railgun" end
  if cat == "nh-mortar" then return "mortar" end
  return ROLE[cat] or "gatling"
end

-- Tesla (User, 2026-12-03: „Tesla-Projektil sehr enttäuschend“): echter Space-Age-Blitzstrahl vom Rand ins Ziel,
-- springt dann wie der Tesla-Turm auf bis zu TESLA.bounces Gebäude in TESLA.jump Feldern (je Sprung weniger
-- Schaden, Elektro, über die Schilde). Fehlschuss: Strahl endet im Leeren.
local function tesla_chain(f, shooter, target, victim, miss)
  local surface = target.surface
  local cfg = config.TESLA
  local to = miss or (victim and victim.valid and victim.position)
  if not to then return end
  local from = incoming(f, target, to)
  local hit = not miss and victim and victim.valid
  surface.create_entity{name = "nh-tesla-beam-start", position = from, source_position = from,
    target = hit and victim or nil, target_position = not hit and to or nil, duration = cfg.duration,
    max_length = config.START_DISTANCE * 2}
  if not hit then return end
  local seen = {[victim.unit_number or 0] = true}
  local last = {x = victim.position.x, y = victim.position.y}
  local chain = {{victim, cfg.damage}}
  for i = 1, cfg.bounces do
    local best, bd
    for _, e in pairs(surface.find_entities_filtered{position = last, radius = cfg.jump, force = target.force}) do
      if e.valid and e.is_entity_with_health and e.type ~= "unit" and not seen[e.unit_number or 0]
        and true --[[ Hubs aller Seiten treffbar (User 2026-12-04) ]] then
        local d = (e.position.x - last.x) ^ 2 + (e.position.y - last.y) ^ 2 + math.random() * 4
        if not bd or d < bd then best, bd = e, d end
      end
    end
    if not best then break end
    seen[best.unit_number or 0] = true
    surface.create_entity{name = "nh-tesla-beam-bounce", position = last, source_position = last, target = best,
      duration = cfg.duration, max_length = cfg.jump + 2}
    last = {x = best.position.x, y = best.position.y}
    chain[#chain + 1] = {best, cfg.bounce_damage}
  end
  -- Schaden erst nach allen Strahlen (ein Treffer kann ein Gebäude zerstören)
  for _, c in pairs(chain) do
    local e = c[1]
    if e.valid then
      stun(e, cfg.stun)
      shields.direct_damage(e, shields.absorb_at(e, c[2]), shooter.force, "electric")
    end
  end
end

-- Scharfschütze, Dauerstrahl, Thermo-Laser (User 2026-12-03: „gibt es noch mehr Geschütze, die nicht auf den
-- Schiffskampf ausgerichtet sind?“): Treffer per Skript, sichtbar als Linie/Strahl/Feuer.
local function hit(e, amount, force, kind)
  if e and e.valid and e.is_entity_with_health then
    shields.direct_damage(e, shields.absorb_at(e, amount), force, kind)
  end
end
local function special_hit(s)
  local target = s.target
  if not (target and target.valid) then return end
  local surface = target.surface
  if s.snipe then
    -- ein Schuss, trifft immer
    local v = s.victim
    if not (v and v.valid) then return end
    local from = s.from
    rendering.draw_line{color = {r = 1, g = 1, b = 1, a = 0.95}, width = 1, from = from, to = v, surface = surface,
      time_to_live = 8}
    surface.create_entity{name = "explosion", position = v.position}
    count("snipe")
    hit(v, s.damage, s.force, "physical")
  elseif s.beam then
    -- Dauerstrahl: Strahl bleibt auf dem Ziel, trifft beam_hits-mal
    local v = s.victim
    if not (v and v.valid) then return end
    rendering.draw_line{color = {r = 0.4, g = 1, b = 0.8, a = 0.85}, width = 5, from = s.from, to = v,
      surface = surface, time_to_live = W.beam_hits * W.beam_gap}
    rendering.draw_line{color = {r = 1, g = 1, b = 1, a = 0.9}, width = 2, from = s.from, to = v,
      surface = surface, time_to_live = W.beam_hits * W.beam_gap}
    for i = 0, W.beam_hits - 1 do
      later(i * W.beam_gap + 1, {beam_hit = true, target = target, victim = v, force = s.force})
    end
    count("beam")
  elseif s.beam_hit then
    local v = s.victim
    if v and v.valid then
      surface.create_entity{name = "nh-shield-hit", position = v.position}
      local dmg = W.beam_damage * ((v.type == "space-platform-hub") and W.beam_hub or 1)
      hit(v, dmg, s.force, "laser")
    end
  elseif s.thermal then
    -- Thermo: Treffer + Brand im Umkreis über burn_ticks
    local p = s.miss or (s.victim and s.victim.valid and s.victim.position)
    if not p then return end
    rendering.draw_line{color = {r = 1, g = 0.55, b = 0.1, a = 0.9}, width = 4, from = s.from, to = p,
      surface = surface, time_to_live = 10}
    if not s.miss then hit(s.victim, W.thermal_damage, s.force, "fire") end
    for i = 1, W.burn_ticks do
      later(i * 60, {burn = true, target = target, pos = {x = p.x, y = p.y}, force = s.force, left = i})
    end
    count("thermal")
  elseif s.burn then
    pcall(surface.create_entity, {name = "fire-flame", position = {s.pos.x + math.random() * 2 - 1,
      s.pos.y + math.random() * 2 - 1}, force = s.force})
    for _, e in pairs(surface.find_entities_filtered{position = s.pos, radius = W.burn_radius, force = target.force}) do
      if e.valid and e.is_entity_with_health and e.type ~= "unit"
        and true --[[ Hubs aller Seiten treffbar (User 2026-12-04) ]] then
        hit(e, W.burn_damage, s.force, "fire")
      end
    end
  end
end

-- Artillerie (Vanilla, Bob, Nomads Orbitalkanone): schwere Granate im Bogen auf ein Geschütz, großer Flächenschaden,
-- langsam, nicht abfangbar. Munition = erster Stapel (keine Roboter-Granaten).
local function artillery_volley(f, shooter, target, list, decided)
  local is_hive = shooter.force.name == config.FORCE
  for _, turret in pairs(shooter.surface.find_entities_filtered{type = "artillery-turret", force = shooter.force}) do
    if stunned(turret) then goto next_gun end
    local inv = turret.get_inventory(defines.inventory.artillery_turret_ammo)
    local stack = inv and inv[1]
    if not (is_hive or (stack and stack.valid_for_read and not stack.name:find("robot"))) then goto next_gun end
    if not may_fire(shooter, decided, turret.name, combat.cooldown(turret), target.surface) then goto next_gun end
    if not is_hive then
      if stack.count > 1 then stack.count = stack.count - 1 else stack.clear() end
    end
    do
      local victim = forced(decided, turret.name, target.surface) or aimed(f, target)
        or (#list.military > 0 and list.military[math.random(#list.military)]) or random_target(list)
      if victim and victim.valid then
        local p = victim.position
        local spread = W.artillery_spread
        local tx, ty = p.x + (math.random() * 2 - 1) * spread, p.y + (math.random() * 2 - 1) * spread
        local sx, sy = edge(f, target, tx, ty, config.START_DISTANCE)
        later(math.random(0, LAUNCH_SPREAD), {trace = true, fight = key(f.a, f.b), shooter = shooter, turret = turret,
          kind = "artillery"})
        local ammo = not is_hive and stack and stack.valid_for_read and stack.name or nil
        target.surface.create_entity{name = combat.artillery_projectile(ammo), force = shooter.force, position = {sx, sy},
          target = {tx, ty}, speed = W.artillery_speed}
        -- Qualität: zusätzliche Granaten mit eigener Streuung
        for _ = 2, math.max(1, scaled(1, quality_of(turret))) do
          local qx, qy = p.x + (math.random() * 2 - 1) * spread, p.y + (math.random() * 2 - 1) * spread
          local ex, ey = edge(f, target, qx, qy, config.START_DISTANCE)
          target.surface.create_entity{name = combat.artillery_projectile(ammo), force = shooter.force,
            position = {ex, ey}, target = {qx, qy}, speed = W.artillery_speed}
        end
        count("artillery")
      end
    end
    ::next_gun::
  end
end

-- Jeden Tick (control.lua on_tick): fällige Spuren und Geschosse erzeugen.
function combat.on_tick(event)
  local q = storage.nh_launch
  if not q then return end
  local list = q[event.tick]
  if not list then return end
  q[event.tick] = nil
  for _, s in pairs(list) do
    if s.trace then
      local f = fights()[s.fight]
      if f and s.shooter.valid and s.turret.valid then trace(f, s.shooter, s.turret, s.kind) end
    elseif s.tesla then
      local f = fights()[s.fight]
      if f and s.shooter.valid and s.target.valid then tesla_chain(f, s.shooter, s.target, s.victim, s.miss) end
    elseif s.rail then
      local f = fights()[s.fight]
      if f and s.shooter.valid and s.target.valid and s.turret.valid then
        trace(f, s.shooter, s.turret, "railgun")
        rail_shot(f, s.shooter, s.target, targets(f, s.target), s.victim)
      end
    elseif s.snipe or s.beam_hit or s.burn or s.thermal or s.beam then
      special_hit(s)
    elseif s.pierce then
      -- Kanone: Durchschlag – das nächste Gebäude hinter dem Ziel (in Flugrichtung) bekommt pierce_damage
      if s.surface.valid then
        local dx, dy = s.at[1] - s.from[1], s.at[2] - s.from[2]
        local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
        local px, py = s.at[1] + dx / len * W.pierce_reach, s.at[2] + dy / len * W.pierce_reach
        local best, bd
        for _, e in pairs(s.surface.find_entities_filtered{position = {px, py}, radius = W.pierce_reach,
          force = s.victim_force}) do
          if e.valid and e.is_entity_with_health and e.type ~= "unit" and e ~= s.first
            and true --[[ Hubs aller Seiten treffbar (User 2026-12-04) ]] then
            local d = (e.position.x - px) ^ 2 + (e.position.y - py) ^ 2
            if not bd or d < bd then best, bd = e, d end
          end
        end
        if best then
          count("pierce")
          s.surface.create_entity{name = "explosion", position = best.position}
          shields.direct_damage(best, shields.absorb_at(best, W.pierce_damage), s.force, "physical")
        end
      end
    elseif s.surface.valid then
      local tgt = s.pos
      if s.entity then tgt = (s.entity.valid and s.entity.surface == s.surface) and s.entity or s.pos end
      -- Gatlings des Ziels fangen Raketen/Granaten ab (Punktabwehr): Geschoss endet auf halbem Weg
      local f = s.pd and fights()[s.fight]
      local tp = f and s.tp
      if tp and tp.valid then
        local d = defense(f, tp)
        if #d.pd > 0 and math.random() < d.pd_chance then
          local k = 0.35 + math.random() * 0.3
          local ix = s.position[1] + (s.pos[1] - s.position[1]) * k
          local iy = s.position[2] + (s.pos[2] - s.position[2]) * k
          tgt = {ix, iy}
          s.pierce_spec = nil
          count("intercept")
          local dist = math.sqrt((ix - s.position[1]) ^ 2 + (iy - s.position[2]) ^ 2)
          defense_trace(any_valid(d.pd), {ix, iy}, math.max(6, math.floor(dist / (s.speed or 1))))
        end
      end
      -- Fehlt der Prototyp (Spielstand mit alten Prototypen geladen, Factorio nicht neu gestartet), Ersatz-Blitz
      local name = prototypes.entity[s.name] and s.name or "nh-laser-bolt"
      local direction_only, max_range = s.direction_only, s.max_range
      -- Schildblase des Ziels: Geschoss endet am Rand, Schild zahlt (shields.intercept)
      if tgt == s.pos or (type(tgt) == "userdata") then
        local to = type(tgt) == "userdata" and tgt.position or tgt
        local edge = shields.intercept(s.surface, s.force, s.position, to, name,
          type(tgt) ~= "userdata" and config.SHIELD_LOOSE_SHARE or 1)
        if edge then
          tgt = edge
          direction_only = false
          s.pierce_spec = nil
          max_range = math.sqrt((edge.x - s.position[1]) ^ 2 + (edge.y - s.position[2]) ^ 2) + 2
          count("shield-block")
        end
      end
      s.surface.create_entity{name = name, force = s.force, position = s.position, target = tgt,
        speed = s.speed, max_range = max_range, direction_only = direction_only}
      if s.pierce_spec then
        later(s.pierce_spec.delay, s.pierce_spec)
      end
    end
  end
end

local function volley(f, shooter, target)
  local list = targets(f, target)
  if not list.any then return end
  local decided = {}
  laser_volley(f, shooter, target, list, decided)
  artillery_volley(f, shooter, target, list, decided)
  local is_hive = shooter.force.name == config.FORCE
  local entry = is_hive and ships.get(shooter)
  local rate = entry and config.SHIPS[entry.kind].fire_rate or 1
  for _, turret in pairs(shooter.surface.find_entities_filtered{type = {"ammo-turret", "turret"},
    force = shooter.force}) do
    -- ERM-Geschütze mit Munitions-Art (Sunken Colony, Raketenturm der Roten Armee …): Geschoss der Munition, frei
    local erm_ammo = turret.type == "turret" and (factions.gun(turret) or {}).ammo
    local free = is_hive or erm_ammo
    local inventory = not erm_ammo and turret.type == "ammo-turret" and turret.get_inventory(defines.inventory.turret_ammo)
    local stack = inventory and inventory[1]
    local shot = erm_ammo and shot_of(erm_ammo) or (stack and stack.valid_for_read and shot_of(stack.name))
    if shot and stunned(turret) then shot = nil end
    -- Abklingzeit je Geschützart für beide Seiten (User, 2026-12-02): eine Salve, dann Nachladen. Die Salve ist
    -- um den Takt größer (Gatling alle 3 s = 3 Magazine), damit die Feuerkraft gleich bleibt.
    local salvo = 1
    if shot then
      local every = combat.cooldown(turret, shot)
      if not may_fire(shooter, decided, turret.name, every, target.surface) then shot = nil
      elseif not (shot.mortar or shot.rail) then
        salvo = math.max(1, math.floor(every / (config.COMBAT_PACE or 1) / config.FIRE_TICKS + 0.5))
      end
    end
    if shot and kind_of(turret) == "sniper" then
      -- Scharfschütze: ein Schuss auf ein Geschütz, trifft immer, Schaden nach Stufe (Ziffer im Namen)
      if not free then
        if stack.count > 1 then stack.count = stack.count - 1 else stack.clear() end
      end
      local victim = forced(decided, turret.name, target.surface) or aimed(f, target)
        or (#list.military > 0 and list.military[math.random(#list.military)]) or random_target(list)
      if victim and victim.valid then
        local level = tonumber(turret.name:match("(%d+)$") or "1") or 1
        local delay = math.random(0, LAUNCH_SPREAD)
        later(delay, {trace = true, fight = key(f.a, f.b), shooter = shooter, turret = turret, kind = "sniper"})
        later(delay + 2, {snipe = true, target = target, victim = victim, force = shooter.force,
          from = incoming(f, target, victim.position),
          damage = W.sniper_damage * (1 + 0.5 * (level - 1)) * quality_of(turret)})
      end
      shot = nil
    end
    if shot and shot.rail and (rate >= 1 or math.random() < rate) then
      if not free then
        if stack.count > 1 then stack.count = stack.count - 1 else stack.clear() end
      end
      for _ = 1, math.max(1, scaled(1, quality_of(turret))) do
        later(math.random(0, LAUNCH_SPREAD), {rail = true, fight = key(f.a, f.b), shooter = shooter, target = target,
          turret = turret, victim = forced(decided, turret.name, target.surface)})
      end
      shot = nil
    end
    if shot and (rate >= 1 or math.random() < rate) then
      local used = salvo
      if not free then
        used = math.min(salvo, stack.count)
        if stack.count > used then stack.count = stack.count - used else stack.clear() end
      end
      -- Streufeuer: Kugeln der ganzen Salve; Einzelgeschoss-Waffen: eines je Turm (trägt den Salvenschaden).
      local single = not shot.spray and not shot.mortar
      -- Streufeuer: Kugeln einer Salve wie früher je Sekunde (Leistung), jede trägt den Salvenschaden (×3, s. SPRAY_SALVO);
      -- weniger Ammo in der Trommel = anteilig weniger Kugeln.
      local count = shot.spray and scaled(shot.count * used / math.max(1, salvo), power_of(turret) * quality_of(turret))
        or math.max(1, scaled(single and 1 or shot.count, quality_of(turret)))
      local projectile = shot.projectile
      if single and projectile and prototypes.entity["nh-salvo-" .. projectile] then
        projectile = "nh-salvo-" .. projectile
      end
      local delay = math.random(0, LAUNCH_SPREAD)
      local fk = key(f.a, f.b)
      if count > 0 then later(delay, {trace = true, fight = fk, shooter = shooter, turret = turret, kind = kind_of(turret)}) end
      for _ = 1, count do
        -- Moerser zielen auf eine Mauer (wenn es welche gibt). Markierte Ziele (Zielwerkzeug): Raketen/Kanonen
        -- immer zuerst, Streufeuer zu AIM_SPRAY.
        local victim = forced(decided, turret.name, target.surface)
        if victim then
          -- angeklicktes Ziel
        elseif shot.mortar then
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
            later(delay + math.random(0, 6), {surface = target.surface, name = shot.projectile, force = shooter.force,
              position = {sx, sy}, pos = {tx, ty}, direction_only = true,
              speed = config.SHOT_SPEED, max_range = dist + 20})
          else
            -- Fehlschuss: auf einen Punkt daneben statt aufs Gebäude
            local miss = miss_point(p)
            local aim_at = miss or p
            local from = incoming(f, target, aim_at)
            local kind = kind_of(turret)
            local spec = {surface = target.surface, name = projectile, force = shooter.force,
              position = from, entity = not miss and victim or nil, pos = {aim_at.x, aim_at.y},
              speed = config.SHOT_SPEED, max_range = config.START_DISTANCE * 3,
              -- Raketen und Granaten können von Gatlings abgefangen werden
              pd = (kind == "rocket" or kind == "cannon-shell") or nil, fight = key(f.a, f.b), tp = target}
            if kind == "cannon-shell" and not miss then
              local dist = math.sqrt((aim_at.x - from[1]) ^ 2 + (aim_at.y - from[2]) ^ 2)
              spec.pierce_spec = {pierce = true, surface = target.surface, force = shooter.force, first = victim,
                victim_force = target.force, from = from, at = {aim_at.x, aim_at.y},
                delay = math.max(1, math.floor(dist / config.SHOT_SPEED))}
            end
            later(delay, spec)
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
      config.tell(p.force, {"nomad-hive.fight-started", p.name, (p == f.a and f.b or f.a).name, {"nomad-hive.dir-" .. side}})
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

-- ===== Feuerkontrolle der Spieler-Schiffe (User, 2026-12-02: „schalte das automatische Schießen ab“) =====
-- Ohne die Forschung config.AUTO_TECH feuert eine Geschützart (Prototyp) nur, wenn der Spieler sie in der
-- Gefechtsleiste auslöst: eine Salve, danach Nachladen (Takt der Art). Mit der Forschung schießt jede Art
-- automatisch, solange ihre Automatik an ist (Rechtsklick in der Leiste). Zustand je Plattform und Art:
-- storage.nh_fire[platform.index][name] = {ready_at, queued, auto, every}.
function combat.auto_unlocked(force)
  if not config.opt("manual-fire") then return true end  -- Einstellung: Geschütze feuern von Anfang an selbst
  local t = force.technologies[config.AUTO_TECH]
  return t and t.researched or false
end

function combat.group(platform, name)
  storage.nh_fire = storage.nh_fire or {}
  local s = storage.nh_fire[platform.index]
  if not s then
    s = {}
    storage.nh_fire[platform.index] = s
  end
  local g = s[name]
  if not g then
    g = {ready_at = 0}
    s[name] = g
  end
  return g
end

-- Salve auslösen (Klick in der Leiste); names = Liste von Prototyp-Namen. Wartet die Art noch, feuert sie
-- sobald sie nachgeladen hat.
-- `targets` (optional): Liste angeklickter Gebäude auf dem Feindschiff – die Salve verteilt sich reihum darauf.
function combat.fire(platform, names, targets)
  for _, name in pairs(names) do
    local g = combat.group(platform, name)
    g.queued = true
    g.targets = targets
  end
  -- Sofort feuern (nicht erst mit der nächsten Sekunden-Salve), damit der Klick sichtbar wirkt.
  for _, f in pairs(fights()) do
    local enemy = (f.a == platform and f.b) or (f.b == platform and f.a)
    if enemy and enemy.valid and platform.valid and game.tick >= f.starts_at then volley(f, platform, enemy) end
  end
end

function combat.toggle_auto(platform, name)
  local g = combat.group(platform, name)
  g.auto = g.auto == false
  return g.auto
end

-- Nächstes angeklicktes Ziel der Art `name` in dieser Salve (reihum), nil = keins vorgegeben/alle zerstört.
-- Schüsse teilen sich auf (User, 2026-12-02: „wenn mehrere Gebäude angewählt sind, sollten sich die Schüsse
-- aufteilen“): ein Zähler an der Zielliste selbst, den alle Waffenarten und Salven dieses Klicks teilen – jeder
-- Schuss geht an das nächste noch stehende Ziel.
-- Nur Ziele auf `surface` (dem Schiff, auf das diese Salve geht): bei zwei Gegnern gleichzeitig gehören angeklickte
-- Ziele zu genau einem davon (sonst Absturz: Geschoss auf Fläche A mit Ziel auf Fläche B).
forced = function(decided, name, surface)
  local list = decided["@" .. name]
  if not list then return end
  for _ = 1, #list do
    list.cursor = (list.cursor or 0) % #list + 1
    local e = list[list.cursor]
    if e and e.valid and (not surface or e.surface == surface) then return e end
  end
end

-- Fläche der angeklickten Ziele (erstes noch stehendes), nil = keine.
local function targets_surface(list)
  for _, e in ipairs(list or {}) do
    if e.valid then return e.surface end
  end
end

-- Darf die Art `name` von `platform` in dieser Salve feuern? Einmal je Salve entschieden (decided).
may_fire = function(platform, decided, name, every, surface)
  local d = decided[name]
  if d ~= nil then return d end
  local g = combat.group(platform, name)
  -- Klick galt einem anderen Gegner: diese Salve nicht hier verbrauchen (bleibt für den Kampf dort vorgemerkt)
  if g.queued and g.targets and surface then
    local ts = targets_surface(g.targets)
    if ts and ts ~= surface then
      decided[name] = false
      return false
    end
  end
  local hive = platform.force.name == config.FORCE
  if hive and not g.every then
    -- Hive: Arten feuern versetzt (nicht alle in derselben Sekunde).
    g.ready_at = game.tick + math.random(0, math.max(0, math.floor(every / config.FIRE_TICKS) - 1)) * config.FIRE_TICKS
  end
  -- Hive-Entwicklung „Feuerleitsystem“: Hive-Geschütze laden schneller nach (Salvengröße bleibt).
  if hive then every = math.max(config.FIRE_TICKS, math.floor(every * skills.cooldown_mult() / config.FIRE_TICKS + 0.5) * config.FIRE_TICKS) end
  g.every = every
  local auto = hive or (g.auto ~= false and combat.auto_unlocked(platform.force))
  d = (game.tick >= g.ready_at and (g.queued or auto)) and true or false
  if d then
    -- Angeklicktes Ziel gilt für diese eine Salve
    -- dieselbe Liste für alle Waffenarten eines Klicks (gemeinsamer Zähler list.cursor, s. forced)
    if g.queued and g.targets then decided["@" .. name] = g.targets end
    g.queued = nil
    g.targets = nil
    g.target = nil
    g.ready_at = game.tick + every
    count("fire:" .. name)
  end
  decided[name] = d
  return d
end

-- Laser-Salven: alle LASER_EVERY Ticks, kostet Strom aus dem Turm-Speicher (Hive: frei).
laser_volley = function(f, shooter, target, list, decided)
  local is_hive = shooter.force.name == config.FORCE
  for _, turret in pairs(shooter.surface.find_entities_filtered{type = {"electric-turret", "turret"},
    force = shooter.force}) do
    -- ERM-Geschütze mit Energie-Art (Photonenkanone, Laser der Roten Armee …) feuern wie Elektrotürme, ohne Strom
    local erm_gun = turret.type == "turret"
    if erm_gun and not (factions.gun(turret) or {}).energy then goto next_turret end
    if stunned(turret) then goto next_turret end
    if not may_fire(shooter, decided, turret.name, combat.cooldown(turret), target.surface) then goto next_turret end
    -- Ein Blitz je Turm und Salve (trägt den Schaden der ganzen Salve); stärkere Türme laden schneller nach
    -- (combat.cooldown). Kostet LASER_ENERGY aus dem Turm-Speicher.
    -- Puls-Laser: Salvenfeuer, mehrere schwächere Schüsse auf verschiedene Ziele (User 2026-12-03)
    local bolts = kind_of(turret) == "pulse" and W.pulse_shots or 1
    if not is_hive and not erm_gun then
      if turret.energy >= config.LASER_ENERGY then turret.energy = turret.energy - config.LASER_ENERGY
      elseif bolts > 0 then bolts = 0 end
    end
    if bolts > 0 then bolts = math.max(1, scaled(bolts, quality_of(turret))) end
    if bolts > 0 then
      local kind = kind_of(turret)
      local delay = math.random(0, LAUNCH_SPREAD)
      later(delay, {trace = true, fight = key(f.a, f.b), shooter = shooter, turret = turret, kind = kind})
      local used = {}
      for b = 1, bolts do
        local victim = forced(decided, turret.name, target.surface) or aimed(f, target) or random_target(list)
        -- Salvenfeuer: jeder Schuss ein anderes Ziel
        for _ = 1, 4 do
          if not (victim and used[victim.unit_number or 0]) then break end
          victim = random_target(list)
        end
        if victim and kind == "pulse" then
          used[victim.unit_number or 0] = true
          count("pulse")
          delay = delay + (b > 1 and W.pulse_gap or 0)
        end
        if victim then
          local p = victim.position
          -- Laser trifft immer (Präzision), die anderen Energiewaffen können danebengehen
          local miss = kind ~= "laser" and miss_point(p) or nil
          local aim_at = miss or p
          if kind == "beam" then
            later(delay, {beam = true, target = target, victim = victim, force = shooter.force,
              from = incoming(f, target, p)})
            goto next_bolt
          end
          if kind == "thermal" then
            later(delay, {thermal = true, target = target, victim = victim, force = shooter.force, miss = miss,
              from = incoming(f, target, aim_at)})
            goto next_bolt
          end
          if kind == "tesla" and prototypes.entity["nh-tesla-beam-start"] then
            later(delay, {tesla = true, fight = key(f.a, f.b), shooter = shooter, target = target, victim = victim,
              miss = miss})
            goto next_bolt
          end
          later(delay, {surface = target.surface, name = BOLT[kind] or "nh-laser-bolt", force = shooter.force,
            position = incoming(f, target, aim_at), entity = not miss and victim or nil, pos = {aim_at.x, aim_at.y},
            speed = config.LASER_SPEED, max_range = config.START_DISTANCE * 3})
        end
        ::next_bolt::
      end
    end
    ::next_turret::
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
  -- Gefechtsrichtung (User, 2026-12-02: „ich werde von hinten getroffen, das ist nicht cool“): immer von vorne.
  -- Plattformen fliegen nach Norden, also kommt der Beschuss auf beiden Schiffen von Norden (config.FIGHT_SIDE),
  -- und die eigenen Schüsse gehen dorthin hinaus. Jede Seite sieht nur ihre eigene Fläche, daher kein Widerspruch.
  local side = config.FIGHT_SIDE or SIDES[math.random(1, 4)]
  local f = {a = a, b = b, location = location(a), starts_at = starts_at, next_boarding = starts_at + 10 * 60,
    side = {[a.index] = side, [b.index] = config.FIGHT_SIDE or OPPOSITE[side]},
    -- Geschütze zu Beginn (Kampf-Fenster: „n verloren“)
    start_turrets = {[a.index] = a.surface.count_entities_filtered{type = TURRETS, force = a.force},
      [b.index] = b.surface.count_entities_filtered{type = TURRETS, force = b.force}}}
  fights()[k] = f
  for _, p in pairs{a, b} do
    local enemy = p == a and b or a
    if p.force.name ~= config.FORCE and enemy.hub and delay and delay > 0 then
      config.tell(p.force, {"nomad-hive.fight-warning", enemy.name, p.name, math.floor(delay / 60)})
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


local function attack(unit, hub)
  unit.commandable.set_command{type = defines.command.attack_area, destination = hub.position,
    radius = config.ATTACK_RADIUS, distraction = defines.distraction.by_anything}
  movers.add(unit)
end

-- Enterer auf `victim`: Drohnen von allen Seiten, Soldaten per Enterkapsel auf dem Fundament.
local function board(f, victim, def)
  -- Ausdehnung wie beim Beschuss (box_of); vorher las shape() alle Felder des Schiffs (bei großen Schiffen ~40 ms
  -- je Enterwelle, und die Feldliste lag im Spielstand).
  local surface = victim.surface
  f.shape = nil
  local box = box_of(f, victim)
  if box.right <= box.left then return end
  local hive = game.forces[config.FORCE]
  local cx, cy = (box.left + box.right) / 2, (box.top + box.bottom) / 2
  local radius = math.max(box.right - box.left, box.bottom - box.top) / 2 + config.DRONE_DISTANCE
  -- Drohnen nur, solange auf dem Hive-Schiff ein Hangar steht.
  local drones = f.hangar_alive and (def.drones or 0) or 0
  -- Schrot-Türme des Opfers (Flak) schießen Enterdrohnen und Enterkapseln ab, bevor sie ankommen
  local d = defense(f, victim)
  local downed = 0
  for _ = 1, drones do
    local angle = math.random() * 2 * math.pi
    local at = {cx + math.cos(angle) * radius, cy + math.sin(angle) * radius}
    if #d.flak > 0 and math.random() < d.flak_chance then
      surface.create_entity{name = "explosion", position = at}
      defense_trace(any_valid(d.flak), at, 8, {r = 1, g = 0.7, b = 0.3, a = 0.9})
      downed = downed + 1
      count("flak")
    else
      local drone = surface.create_entity{name = "nh-drone", force = hive, position = at}
      if drone then attack(drone, victim.hub) end
    end
  end
  for _ = 1, def.soldiers or 0 do
    -- Zufallspunkt auf Fundament (bis zu 20 Versuche)
    local cell
    for _ = 1, 20 do
      local x = math.floor(box.left + math.random() * (box.right - box.left))
      local y = math.floor(box.top + math.random() * (box.bottom - box.top))
      -- Feld kann ungültig sein (Chunk am Rand der Ausdehnung nicht erzeugt) → überspringen
      local tile = surface.get_tile(x, y)
      if tile.valid and tile.name ~= "empty-space" then cell = {x = x, y = y} break end
    end
    local pos = cell and surface.find_non_colliding_position("nh-soldier", {cell.x + 0.5, cell.y + 0.5}, 6, 0.5)
    if pos and #d.flak > 0 and math.random() < d.flak_chance * W.flak_pods then
      -- Enterkapsel im Anflug abgeschossen
      surface.create_entity{name = "explosion", position = pos}
      defense_trace(any_valid(d.flak), pos, 8, {r = 1, g = 0.7, b = 0.3, a = 0.9})
      downed = downed + 1
      count("flak")
      pos = nil
    end
    if pos then
      surface.create_entity{name = "explosion", position = pos}
      local soldier = surface.create_entity{name = "nh-soldier", force = hive, position = pos}
      if soldier then attack(soldier, victim.hub) end
    end
  end
end

-- Fraktions-Brut (User, 2026-12-05: „Lass die Gegner ruhig spawnen … à la Space Bugs“, dann: „die Schiffe, die was
-- spawnen, sollen es auf meiner Seite spawnen“): Alle FACTION_BROOD.every Ticks landen Einheiten der Rasse direkt auf
-- dem Fundament des Gegners, in der Hälfte zum Fraktions-Schiff (mit Einschlag). Je lebendem Nest/Fabrik per_nest
-- Einheiten (höchstens wave), dazu was an Deck des Fraktions-Schiffs schon gespawnt ist. Nester zuerst zerstören
-- stoppt den Nachschub. Flak (Schrot-Türme) schießt einen Teil im Anflug ab.
local function brood(f, from, victim, def)
  local cfg = config.FACTION_BROOD
  local names = {}
  for _, u in pairs(from.surface.find_entities_filtered{type = "unit", force = from.force, limit = cfg.wave}) do
    names[#names + 1] = u.name
    u.destroy()
  end
  local nests = from.surface.count_entities_filtered{type = "unit-spawner", force = from.force}
  for _ = 1, math.min(cfg.wave - #names, nests * cfg.per_nest) do
    local n = factions.brood_unit(def.faction, def.tier or 1)
    if n then names[#names + 1] = n end
  end
  if #names == 0 then return end
  local surface = victim.surface
  local box = box_of(f, victim)
  if box.right <= box.left then return end
  -- Landezone: die Hälfte des Schiffs, die zum Fraktions-Schiff zeigt
  local side = f.side and f.side[victim.index] or "north"
  local l, r, t, b = box.left, box.right, box.top, box.bottom
  if side == "north" then b = (t + b) / 2 elseif side == "south" then t = (t + b) / 2
  elseif side == "west" then r = (l + r) / 2 else l = (l + r) / 2 end
  local d = defense(f, victim)
  for _, name in pairs(names) do
    local cell
    for _ = 1, 20 do
      local x, y = math.floor(l + math.random() * (r - l)), math.floor(t + math.random() * (b - t))
      local tile = surface.get_tile(x, y)
      if tile.valid and tile.name ~= "empty-space" then cell = {x + 0.5, y + 0.5} break end
    end
    local pos = cell and surface.find_non_colliding_position(name, cell, 5, 0.5)
    if pos and #d.flak > 0 and math.random() < d.flak_chance * W.flak_pods then
      surface.create_entity{name = "explosion", position = pos}
      defense_trace(any_valid(d.flak), pos, 8, {r = 1, g = 0.7, b = 0.3, a = 0.9})
      count("flak")
    elseif pos then
      surface.create_entity{name = "explosion", position = pos}
      local ok, bug = pcall(surface.create_entity, {name = name, force = from.force, position = pos})
      if ok and bug then
        attack(bug, victim.hub)
        count("brood")
      end
    end
  end
end

local function end_fight(k, f, message)
  fights()[k] = nil
  for _, pin in pairs(f.pins or {}) do
    if pin.valid then pin.destroy() end
  end
  for _, p in pairs{f.a, f.b} do
    -- Hive-Stationen: Abklingzeiten im nächsten Kampf neu versetzt
    if p.valid and p.force.name == config.FORCE and storage.nh_fire then storage.nh_fire[p.index] = nil end
    if p.valid and p.force.name ~= config.FORCE then
      if message then config.tell(p.force, {message, p.name}) end
      local enemy = p == f.a and f.b or f.a
      if enemy.valid and enemy.hub then
        for _, player in pairs(p.force.players) do player.remove_alert{entity = enemy.hub} end
      end
    end
  end
end

-- Hat irgendein Schiff dieser Force am Ort noch Geschütze? (User 2026-12-03: „Plündern erst, wenn gar keine
-- Schiffe mehr Turrets haben, nicht nur eines“)
local function force_armed(force, loc)
  for _, p in pairs(force.platforms) do
    if p.valid and p.hub and location(p) == loc and armed(p) then return true end
  end
  return false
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
  config.tell(other.force, {entry.station and "nomad-hive.fight-plundered-station"
    or entry.trader and "nomad-hive.trader-plundered" or "nomad-hive.fight-plundered",
    other.name, hive_side.name, list})
  if not entry.station then ships.remove(hive_side) end
end

-- Spieler-Hubs nehmen Schiffskampf-Schaden (User, 2026-12-04: „Leben ×5, dafür immer abschießbar“); eigene Schilde
-- fangen Treffer am Hub ab wie an jedem Gebäude. Fällt der Hub, ist das Schiff verloren.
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
    -- Solange ein Hive-Schild steht, ist der Hub unverwundbar (auch für Railgun/Skript-Schaden)
    if event.force ~= hub.force and shields.active_count(hub.surface, hub.force) > 0 then
      hub.health = math.min(hub.max_health, before)
      storage.nh_hub_hp[id] = hub.health
      if (storage.nh_hub_msg or 0) < game.tick then
        storage.nh_hub_msg = game.tick + 120
        hub.surface.create_entity{name = "nh-shield-hit", position = hub.position}
      end
      return
    end
    if not (event.cause or storage.nh_direct) and event.force and event.force ~= hub.force then
      dmg = shields.absorb_at(hub, dmg)
    end
    local after = before - dmg * config.HIVE_HUB_DAMAGE / combat.toughness(ships.get(platform)) / skills.hub_armor()
    if after <= 0 then
      after = 1
      storage.nh_hub_down = storage.nh_hub_down or {}
      storage.nh_hub_down[platform.index] = true
    end
    hub.health = after
    storage.nh_hub_hp[id] = after
    return
  end
  -- Spieler-Hub: wie jedes andere Gebäude (Schilde fangen ab)
  shields.on_damaged(event, combat.in_fight)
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
            -- Kreuzer-Wrack: Chance auf eine Hive-Waffe (Fund, User 2026-12-04)
            if not entry.station and config.SHIPS[entry.kind].class == "cruiser"
              and math.random() < config.HIVE_WEAPON_DROPS.cruiser then
              local w = config.random_hive_weapon()
              if w then
                loot[#loot + 1] = {name = w, count = 1,
                  quality = config.hive_weapon_quality(progress.tier(other.force))}
              end
            end
            lootfly.send(other.hub, loot, nil, f.side and f.side[other.index])
            end_fight(k, f, entry.trader and "nomad-hive.trader-fight-won" or "nomad-hive.fight-won")
            -- Wrack zum Ausschlachten (scripts/wrecks.lua über combat.on_wreck, Händler ausgenommen)
            if entry.trader or not (combat.on_wreck and combat.on_wreck(hive_side, other.force)) then
              ships.remove(hive_side)
            end
            skills.on_defeat()
            if combat.on_won then combat.on_won(other.force, entry) end
          elseif other.force.name ~= config.FORCE and game.tick >= f.starts_at + config.FIRE_TICKS * 3
            and not armed(other) and not force_armed(other.force, f.location) then
            -- Spielerschiff kann nicht mehr zurückschießen: plündern und abziehen statt es zu zerstören.
            plunder(k, f, hive_side, other, entry)
          else
            -- Fraktions-Schiff: Brut springt rüber (Einstellung Enterer gilt auch hier)
            if config.SHIPS[entry.kind].faction and other.force.name ~= config.FORCE and config.opt("boarding")
              and game.tick >= (f.next_brood or 0) then
              f.next_brood = game.tick + config.FACTION_BROOD.every
              brood(f, hive_side, other, config.SHIPS[entry.kind])
            end
            local def = config.SHIPS[entry.kind].boarding
            if def and game.tick >= f.next_boarding and other.force.name ~= config.FORCE and config.opt("boarding") then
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

-- Hive-Schild ausgefallen: dem Gegner im Kampf zeigen (die Hive selbst hat keine Spieler). Kein Chat mehr (User,
-- 2026-12-05), nur ein kurzer Text am Schild; die Gefechtsleiste zeigt, wie viele Schilde noch stehen.
shields.on_hive_fail = function(surface, position, overload)
  local platform = surface.platform
  if not platform then return end
  local forces = {}
  for _, f in pairs(fights()) do
    local other = (f.a == platform and f.b) or (f.b == platform and f.a)
    if other and other.valid then forces[#forces + 1] = other.force end
  end
  if #forces == 0 then return end
  shields.flash(surface, position, overload and {"nomad-hive.shield-overloaded-short", overload}
    or {"nomad-hive.shield-failed-short"}, forces)
end

-- Lage eines Kampfs aus Sicht von `own` gegen `enemy` (Kampf-Fenster).
function combat.fight_info(own, enemy)
  local f = combat.fight_of(own, enemy)
  if not (f and own.valid and enemy.valid) then return end
  local info = {starts_in = math.max(0, math.ceil((f.starts_at - game.tick) / 60))}
  local hub = enemy.hub
  if hub and hub.valid then
    info.hub = hub.health / hub.max_health
    if enemy.force.name == config.FORCE then info.hub_shielded = shields.active_count(enemy.surface, enemy.force) end
  end
  local entry = ships.get(enemy)
  -- Wie viel mehr der Hub aushält als ein normaler (Leben ×HUB_HP_MULT, Schaden ×HIVE_HUB_DAMAGE, Zähigkeit, Panzerung)
  info.toughness = config.HUB_HP_MULT / config.HIVE_HUB_DAMAGE * combat.toughness(entry)
    * (enemy.force.name == config.FORCE and skills.hub_armor() or 1)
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
