-- Schiffskampf zwischen zwei Plattformen am selben Ort (wie Space Warfare, eigene Umsetzung):
-- Jedes Geschuetz feuert pro Salve, das Skript erzeugt die Geschosse ueber dem Ziel auf der anderen Flaeche.
-- Dazu Enterer: Drohnen von allen Seiten und Soldaten per Enterkapsel auf dem Spielerschiff.

local prof = require("scripts.prof")
local config = require("scripts.config")
local rebuild_supply = require("scripts.rebuild-supply")
local shiprepair = require("scripts.ship-repair")
local ships = require("scripts.hive-ships")
local movers = require("scripts.movers")
local shields = require("scripts.shields")
local cbonus = require("scripts.combat-bonus")
local autofire = require("scripts.auto-fire")
local realfire = require("scripts.real-fire")
local lootfly = require("scripts.loot-fly")
local progress = require("scripts.progress")
local skills = require("scripts.hive-skills")
local factions = require("scripts.faction-ships")
local lanes = require("scripts.lanes")
local droppods = require("scripts.drop-pods")
local menace = require("scripts.menace")
local emergency = require("scripts.emergency")
local death = require("scripts.ship-death")
local pursuit = require("scripts.pursuit")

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
shiprepair.in_fight = combat.in_fight
lanes.enemies_of = function(platform)
  local out = {}
  for _, f in pairs(fights()) do
    -- gelöschte Plattform (Kampf noch nicht aufgeräumt) nicht liefern: Aufrufer lesen .index/.surface
    local o = (f.a == platform and f.b) or (f.b == platform and f.a) or nil
    if o and o.valid then out[#out + 1] = o end
  end
  return out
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
  -- 1) grob: Chunks mit Fundament. Bugfix 2026-12-09 (User: „Raketen fliegen durch Schilde und treffen nichts“):
  -- Kampf gleich nach dem Erzeugen → Chunks noch nicht generiert, deren Felder heißen „out-of-map“ und zählten als
  -- Fundament → Rahmen ±224 statt ±25, Linien und Schüsse weit neben dem Schiff (Rahmen 5 min gemerkt).
  local NOT_SOLID = {"empty-space", "out-of-map"}
  local cl, cr, ct, cb
  for chunk in surface.get_chunks() do
    local a = chunk.area
    if surface.is_chunk_generated(chunk)
      and surface.count_tiles_filtered{area = a, name = NOT_SOLID, invert = true, limit = 1} > 0 then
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
      return surface.count_tiles_filtered{area = area, name = NOT_SOLID, invert = true, limit = 1} > 0
    end
    -- 2) genau: Randstreifen von außen nach innen (höchstens 32 Schritte je Seite)
    local top, bottom, left, right = T, B - 1, L, R - 1
    while top < B - 1 and not solid{{L, top}, {R, top + 1}} do top = top + 1 end
    while bottom > top and not solid{{L, bottom}, {R, bottom + 1}} do bottom = bottom - 1 end
    while left < R - 1 and not solid{{left, T}, {left + 1, B}} do left = left + 1 end
    while right > left and not solid{{right, T}, {right + 1, B}} do right = right - 1 end
    b.left, b.right, b.top, b.bottom = left + 0.5, right + 0.5, top + 0.5, bottom + 0.5
  else
    b.until_tick = game.tick + 60  -- noch nichts generiert: bald neu messen
  end
  f.boxes[platform.index] = b
  if prof then prof.stop() log({"", "[nh-prof]   box ", platform.name, " ", prof}) end
  return b
end

-- Rahmen des Gegners für Vorlagen (scripts/lanes.lua)
lanes.box_of = function(own, enemy)
  local f = fights()[key(own, enemy)]
  return f and box_of(f, enemy)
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
    -- bevorzugte Ziele der Rollen (config.ROLE_BEHAVIOR aim)
    shields = surface.find_entities_filtered{name = shields.GEN_NAMES, force = force},
    power = surface.find_entities_filtered{type = {"accumulator", "generator", "fusion-generator", "reactor",
      "solar-panel"}, force = force},
    barracks = surface.find_entities_filtered{type = "unit-spawner", force = force},
    -- Hubs sind kein Ziel – außer bei Hive-Schiffen: die sind erst besiegt, wenn ihr Hub fällt (User).
    hive = config.is_ai(force),  -- auch Zivilschiffe: besiegt, wenn ihr Hub fällt
    any = surface.count_entities_filtered{force = force, limit = 2} > (config.is_ai(force) and 0 or 1),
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
-- Rahmen eines Schiffs im Verband (entry.fleet.members): das lebende Schiff, in dessen Umkreis `p` liegt, sonst das
-- nächste lebende. Rahmen je Schiff einmal aus seinen Gebäuden berechnet (m.box). Gibt Rahmen und Index zurück.
local function member_box(platform, fl, p)
  local best, bi, bd
  for i, m in pairs(fl.members) do
    if not m.down then
      local dx, dy = p and (p.x - m.at.x) or 0, p and (p.y - m.at.y) or 0
      local d = math.max(math.abs(dx), math.abs(dy)) - m.r
      if not bd or d < bd then best, bi, bd = m, i, d end
    end
  end
  if not best then return {left = 0, right = 0, top = 0, bottom = 0}, nil end
  if not best.box then
    local a, r = best.at, best.r
    local l, t, rr, b = a.x, a.y, a.x, a.y
    for _, e in pairs(platform.surface.find_entities_filtered{area = {{a.x - r, a.y - r}, {a.x + r, a.y + r}},
      force = platform.force}) do
      local q = e.position
      if q.x < l then l = q.x end
      if q.x > rr then rr = q.x end
      if q.y < t then t = q.y end
      if q.y > b then b = q.y end
    end
    best.box = {left = l - 1, right = rr + 1, top = t - 1, bottom = b + 1}
  end
  return best.box, bi
end

local SIDES = {"north", "south", "west", "east"}
local OPPOSITE = {north = "south", south = "north", west = "east", east = "west"}

local SIDE_VEC = {north = {x = 0, y = -1}, south = {x = 0, y = 1}, west = {x = -1, y = 0}, east = {x = 1, y = 0}}

-- Schusslinien (scripts/lanes.lua): Richtung, in die ein Geschütz von `platform` hinausfeuert (Einheitsvektor):
-- mit gezogener Linie in deren Flugrichtung (nie nach hinten), sonst nach vorne.
-- Einstellung aus: wie früher die Gefechtsseite des Schiffs.
local function turret_dir(f, platform, turret)
  if not lanes.enabled() then return SIDE_VEC[f.side and f.side[platform.index] or "north"] or SIDE_VEC.north end
  local enemy = f.a == platform and f.b or f.a
  local ln = enemy.valid and lanes.lane(turret, enemy)
  if not ln then return SIDE_VEC.north end
  local o = lanes.origin(ln)
  return lanes.vec((lanes.clamp(math.atan2(-o.x, o.y))))
end

-- Richtung, aus der ein feindliches Geschoss auf `platform` kommt: eine der Schusslinien ihrer Geschütze (zufällig).
-- Spieler-Schiffe: zufällig von der Seite (nie von hinten, lanes.side_dir); Hive-Schiffe: von vorne, außer eine
-- Schusslinie gibt die Richtung vor (Aufrufer).
local function hit_dir(f, platform)
  if not lanes.enabled() then return SIDE_VEC[f.side and f.side[platform.index] or "north"] or SIDE_VEC.north end
  if not config.is_ai(platform.force) then return lanes.side_dir(f, platform) end
  return SIDE_VEC.north
end

-- Schusslinie eines Geschützes gegen `target` (nil = keine / Einstellung aus).
local function line_of(turret, target)
  return lanes.enabled() and lanes.lane(turret, target) or nil
end

-- Ziel auf der Schusslinie: das Gebäude nahe einem zufälligen Punkt der Linie, sonst nur der Punkt.
local function on_line(target, ln, turret, at, frac)
  local q = lanes.point(ln, turret, at, frac)
  local best, bd
  for _, e in pairs(target.surface.find_entities_filtered{position = q, radius = 2, force = target.force, limit = 8}) do
    if e.valid and e.is_entity_with_health and e.type ~= "unit" then
      local d = (e.position.x - q.x) ^ 2 + (e.position.y - q.y) ^ 2
      if not bd or d < bd then best, bd = e, d end
    end
  end
  return best, q
end

-- Punkt `dist` Felder außerhalb des Schiffs auf dem Strahl von (x, y) in Richtung `v` (Gegner-Seite).
local function edge(f, platform, x, y, dist, v)
  local box = box_of(f, platform)
  v = v or hit_dir(f, platform)
  local t = math.huge
  if v.x > 1e-6 then t = math.min(t, (box.right - x) / v.x) elseif v.x < -1e-6 then t = math.min(t, (box.left - x) / v.x) end
  if v.y > 1e-6 then t = math.min(t, (box.bottom - y) / v.y) elseif v.y < -1e-6 then t = math.min(t, (box.top - y) / v.y) end
  if t == math.huge then t = 0 end
  t = math.max(0, t) + dist
  return x + v.x * t, y + v.y * t
end

-- Schuss auf einer Schusslinie (User: „wenn es auf kein Gebäude trifft, fliegt es weiter bis aus dem Sichtfeld –
-- so wie ein Schuss halt funktioniert, wenn man verfehlt“): Start außerhalb des Schiffs auf der Seite der Linie,
-- fliegt in Richtung des Punkts (direction_only), trifft das erste Gebäude im Weg, sonst quer durchs Schiff und
-- LANE_FLY_ON Felder darüber hinaus.
local LANE_FLY_ON = 100
-- Gibt Start, Reichweite und den fernen Zielpunkt zurück: auch direction_only-Geschosse bleiben am Zielpunkt stehen
-- (gemessen), deshalb zielt der Schuss auf einen Punkt weit hinter dem Schiff.
local function lane_shot(f, target, aim, v_in, extra)
  local sx, sy = edge(f, target, aim.x, aim.y, config.START_DISTANCE + (extra or 0), v_in)
  local fx, fy = edge(f, target, aim.x, aim.y, LANE_FLY_ON, {x = -v_in.x, y = -v_in.y})
  return {sx, sy}, math.sqrt((fx - sx) ^ 2 + (fy - sy) ^ 2) + 2, {fx, fy}
end

local TURRETS = {"ammo-turret", "electric-turret", "artillery-turret", "turret"}  -- turret: ERM-Geschütze

-- Kann das Schiff noch zurückschießen? (Flammenwerfer zählen nicht, sie wirken im Fernkampf nicht.)
local function armed(platform)
  return platform.surface.count_entities_filtered{type = TURRETS, force = platform.force} > 0
end

-- Zähigkeit eines Hive-Hubs: Schaden am Hub wird dadurch geteilt (config.HUB_TOUGHNESS je Klasse).
function combat.toughness(entry)
  if not entry then return 1 end
  if entry.toughness then return entry.toughness end  -- eigene Zähigkeit (Wanderer)
  local def = config.SHIPS[entry.kind] or {}
  return config.HUB_TOUGHNESS[entry.station and "station" or (def.size_class or def.class or "")] or 1
end

local aimed

-- Abstand der Zielungenauigkeit: Rayleigh-verteilt mit Streumaß `r` (meist nah, selten weit), gedeckelt bei 2,5 r.
-- storage.nh_aim_mult: Faktor auf alle Ungenauigkeiten (Vorführung scripts/showcase.lua, sonst nil = 1).
local function aim_error(r)
  r = r * (storage.nh_aim_mult or 1)
  return math.min(2.5 * r, r * math.sqrt(-2 * math.log(1 - math.random() * 0.999999)))
end

-- Zielpunkt ungenau versetzt (aim_error). Zweiter Wert: liegt er noch auf `victim`?
local function wobble(p, victim, r)
  r = r or config.AIM_WOBBLE or 0
  local a, d = math.random() * 2 * math.pi, aim_error(r)
  local q = {x = p.x + math.cos(a) * d, y = p.y + math.sin(a) * d}
  local still = false
  if victim and victim.valid then
    local b = victim.bounding_box
    still = q.x >= b.left_top.x and q.x <= b.right_bottom.x and q.y >= b.left_top.y and q.y <= b.right_bottom.y
  end
  return q, still
end

-- Fehlschuss? (config.HIT_CHANCE) → Punkt MISS_DISTANCE Felder neben `p` in zufälliger Richtung, sonst nil.
local function miss_point(p, chance)
  if math.random() < (chance or config.HIT_CHANCE or 1) then return nil end
  local d = config.MISS_DISTANCE or {3, 8}
  local r = d[1] + math.random() * (d[2] - d[1])
  local a = math.random() * 2 * math.pi
  return {x = p.x + math.cos(a) * r, y = p.y + math.sin(a) * r}
end

-- Railgun: ein durchschlagender Schuss in gerader Linie aus der Richtung des Feindschiffs auf ein markiertes
-- Ziel (sonst ein Geschuetz/Hangar), trifft alles auf der Linie (auch durch Mauern), Hubs ausgenommen.
local function rail_shot(f, shooter, target, list, forced, ln, turret)
  local victim = (forced and forced.valid and forced) or (not ln and (aimed(f, target) or random_target(list)))
  local p = victim and victim.position or (ln and lanes.point(ln, turret))
  if not p then return end
  local v = ln and lanes.origin(ln) or hit_dir(f, target)
  -- Ungenau: Linie seitlich versetzt (quer zur Schussrichtung; trifft dann, was auf der Linie liegt)
  do
    local off = aim_error(config.AIM_WOBBLE or 0) * (math.random() < 0.5 and -1 or 1)
    p = {x = p.x - v.y * off, y = p.y + v.x * off}
  end
  local sx, sy = edge(f, target, p.x, p.y, config.START_DISTANCE, v)
  local ex, ey = edge(f, target, p.x, p.y, 5, {x = -v.x, y = -v.y})
  local surface = target.surface
  rendering.draw_line{color = {r = 0.6, g = 0.85, b = 1, a = 0.9}, width = 6, from = {sx, sy}, to = {ex, ey},
    surface = surface, time_to_live = 15}
  -- Suche in Abschnitten von 8 Feldern (User, 2026-12-02: „ich glaube, die Railguns stottern“ – vorher 100+ Suchen
  -- je Schuss); schräge Linien: nur, was höchstens 0,8 Felder neben der Linie steht.
  local dx, dy = ex - sx, ey - sy
  local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
  local ux, uy = dx / len, dy / len
  local seen, hits = {}, {}
  local step = 8
  for s0 = 0, len, step do
    local s1 = math.min(len, s0 + step)
    local ax, ay, bx, by = sx + ux * s0, sy + uy * s0, sx + ux * s1, sy + uy * s1
    local area = {{math.min(ax, bx) - 0.8, math.min(ay, by) - 0.8}, {math.max(ax, bx) + 0.8, math.max(ay, by) + 0.8}}
    for _, e in pairs(surface.find_entities_filtered{area = area, force = target.force}) do
      local id = e.valid and (e.unit_number or script.register_on_object_destroyed(e))
      if id and not seen[id] and e.is_entity_with_health and e.type ~= "unit" then
        local ox, oy = e.position.x - sx, e.position.y - sy
        local along = ox * ux + oy * uy
        local off = math.abs(ox * uy - oy * ux)
        if along >= -1 and along <= len + 1 and off <= 0.8 + (e.prototype.collision_box.right_bottom.x or 0) then
          seen[id] = true
          hits[#hits + 1] = {e = e, along = along}
        end
      end
    end
  end
  -- in Flugrichtung: jedes Gebäude schwächt den Schuss (config.RAIL_FALLOFF, höchstens RAIL_MAX_HITS)
  table.sort(hits, function(a, b) return a.along < b.along end)
  local dmg = config.RAIL_DAMAGE
  for i = 1, math.min(#hits, config.RAIL_MAX_HITS or #hits) do
    local e = hits[i].e
    -- Railgun durchschlägt Schilde (Waffen-Rollen, User 2026-12-03): kein absorb_at
    if e.valid then shields.direct_damage(e, dmg, shooter.force, "physical") end
    dmg = dmg * (config.RAIL_FALLOFF or 1)
  end
  surface.create_entity{name = "big-explosion", position = p}
end

-- Eine Salve aller Munitions-Geschuetze von `shooter` auf `target`.
local laser_volley, may_fire, forced, flame_volley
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
  local q = 1 + config.QUALITY_BONUS * ((entity.quality and entity.quality.level) or 0)
  -- ERM-Geschütze: Bedrohung (scripts/menace.lua) als mehr Feuerkraft
  if entity.type == "turret" and factions.gun(entity) then q = q * menace.gun_mult() end
  return q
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
  pulse = {color = {r = 1, g = 0.35, b = 0.6, a = 0.9}, width = 2, ttl = 4, lines = 3},
  flame = {color = {r = 1, g = 0.45, b = 0.05, a = 0.8}, width = 6, ttl = 12, lines = 2}
}

-- Art eines Turms für Spur und Geschoss.
local kind_cache = {}
-- Aussehen der Streufeuer-Kugeln je Geschützfamilie (prototypes/ammo-shots.lua BULLET_STYLES, User 2026-12-09:
-- „Bullets nicht unterscheidbar“): <geschoss>--<stil>, wenn es die Kopie gibt.
local style_cache = {}
local function bullet_style(projectile, turret)
  local n = turret.name
  local st = style_cache[n]
  if not st then
    if turret.type == "turret" then st = "faction"
    elseif n:find("^nh%-hive") or turret.force.name == config.FORCE and n:find("^nh%-") then st = "hive"
    elseif n:find("scatter") or n:find("shotgun") or n:find("flak") then st = "scatter"
    elseif n:find("gatling") or n:find("minigun") or n:find("vulcan") then st = "gatling"
    elseif n:find("heavy") or n:find("hmg") or n:find("hcannon") then st = "heavy"
    else st = "std" end
    style_cache[n] = st
  end
  local v = projectile .. "--" .. st
  return prototypes.entity[v] and v or projectile
end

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
  elseif turret.type == "fluid-turret" then
    k = "flame"
  else
    local ap = turret.prototype.attack_parameters
    k = ap and ap.ammo_categories and ap.ammo_categories[1] or "bullet"
    if not TRACE[k] then k = "bullet" end
    if name:find("sniper") then k = "sniper" end
  end
  kind_cache[name] = k
  return k
end

local BOLT = {laser = "nh-laser-bolt", plasma = "nh-plasma-bolt", tesla = "nh-tesla-orb", pulse = "nh-pulse-bolt"}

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
-- `v` = Richtung zum Gegner (sonst eine zufällige Schusslinie des Ziels), j = Versatz quer dazu.
local function incoming(f, target, p, v)
  v = v or hit_dir(f, target)
  local d, j = config.START_DISTANCE, math.random(-4, 4)
  return {p.x + v.x * d - v.y * j, p.y + v.y * d + v.x * j}
end

local FX = {rocket = "nh-fx-rocket", ["cannon-shell"] = "nh-fx-cannon-projectile",
  -- Energie-Waffen fliegen als Blitz/Kugel statt eines Strichs (User 2026-12-09)
  laser = "nh-fx-laser-bolt", plasma = "nh-fx-plasma-bolt", tesla = "nh-fx-tesla-orb", pulse = "nh-fx-pulse-bolt",
  flame = "nh-fx-flame"}
local FX_ONLY = {laser = true, plasma = true, tesla = true, pulse = true, flame = true}  -- kein Mündungsstrich

-- Schuss-Sound (prototypes/combat-sounds.lua): eigener des Geschützes, sonst der seiner Art
local shot_sound = {}
local function play_shot(surface, turret, kind)
  local key = turret.name .. "|" .. kind
  local path = shot_sound[key]
  if path == nil then
    path = false
    for _, c in pairs{"nh-shot-" .. turret.name, "nh-shot-kind-" .. kind} do
      if helpers.is_valid_sound_path(c) then path = c break end
    end
    shot_sound[key] = path
  end
  if path then surface.play_sound{path = path, position = turret.position} end
end

local function trace(f, shooter, turret, kind)
  local t = TRACE[kind]
  if not (t and turret.valid) then return end
  local surface = shooter.surface
  local tp = turret.position
  -- Richtung = Schusslinie des Turms (scripts/lanes.lua)
  local v = turret_dir(f, shooter, turret)
  -- Echtes Feuern (scripts/real-fire.lua): der Turm schießt selbst auf ein Scheinziel über dem Schiffsrand – dann
  -- keine Ersatz-Effekte (Ton, Mündungsfeuer, Streifen, Grafik-Geschoss), nur das Licht der Gegner
  local ex, ey = edge(f, shooter, tp.x, tp.y, config.START_DISTANCE, v)
  if realfire.fire(turret, kind, v, {name = FX[kind], far = math.sqrt((ex - tp.x) ^ 2 + (ey - tp.y) ^ 2),
    speed = kind == "flame" and config.WEAPONS.flame_speed or FX_ONLY[kind] and config.LASER_SPEED or 0.8, trace = t}) then
    if storage.nh_turn then storage.nh_turn[turret.unit_number] = nil end
    if config.is_ai(shooter.force) then
      rendering.draw_light{sprite = "utility/light_medium", target = tp, surface = surface, color = t.color,
        scale = 1.2, intensity = 1, time_to_live = math.max(6, t.ttl)}
    end
    return
  end
  play_shot(surface, turret, kind)
  if t.muzzle then
    -- Mündungsfeuer zeigt zum Gegner (gerichtete Explosionen brauchen ein Ziel).
    surface.create_entity{name = t.muzzle, position = tp, target = {tp.x + v.x * 2, tp.y + v.y * 2}}
  end
  -- Nur ein kurzer Mündungsstreifen (User 2026-12-07, Screenshot: „was sind all diese Linien, sieht schlimm aus“):
  -- früher bis START_DISTANCE hinter den Schiffsrand – mit schrägen Schusslinien liefen sie quer über den Bildschirm.
  -- Das echte Geschoss fliegt ohnehin sichtbar.
  -- Gegner (Hive, Fraktionen, Zivile): längerer Streifen und Mündungsblitz, damit man beim Zielen auf ihr Schiff
  -- sieht, dass es zurückschießt (User 2026-12-07: „ich sehe die feindlichen Schiffe nicht schießen“).
  local hostile = config.is_ai(shooter.force)
  local reach = hostile and (config.TRACE_REACH_ENEMY or 14) or (config.TRACE_REACH or 6)
  if hostile then
    rendering.draw_light{sprite = "utility/light_medium", target = tp, surface = surface, color = t.color,
      scale = 1.2, intensity = 1, time_to_live = math.max(6, t.ttl)}
  end
  for _ = 1, (FX_ONLY[kind] and prototypes.entity[FX[kind]]) and 0 or t.lines or 1 do
    local j = math.random(-10, 10) / 10
    local to = {tp.x + v.x * reach - v.y * j, tp.y + v.y * reach + v.x * j}
    rendering.draw_line{color = t.color, width = hostile and t.width * 1.5 or t.width, from = tp, to = to,
      surface = surface, time_to_live = hostile and t.ttl * 2 or t.ttl}
  end
  -- Raketen und Granaten fliegen sichtbar vom Turm weg Richtung Gegner (nur Grafik, kein Schaden).
  local fx = FX[kind]
  if kind == "tesla" and prototypes.entity["nh-tesla-beam-start"] then
    local tx, ty = edge(f, shooter, tp.x, tp.y, config.START_DISTANCE, v)
    surface.create_entity{name = "nh-tesla-beam-start", position = tp, source = turret, source_position = tp,
      target_position = {tx, ty}, duration = config.TESLA.duration, max_length = config.START_DISTANCE * 4}
    fx = nil
  end
  if fx and prototypes.entity[fx] then
    local tx, ty = edge(f, shooter, tp.x, tp.y, config.START_DISTANCE, v)
    surface.create_entity{name = fx, position = tp, target = {tx, ty}, speed = kind == "flame" and config.WEAPONS.flame_speed
      or FX_ONLY[kind] and (kind == "tesla" and config.TESLA.speed or config.LASER_SPEED) or 0.8, max_range = 200}
  end
  if kind == "laser" or kind == "plasma" or kind == "tesla" then
    rendering.draw_light{sprite = "utility/light_small", target = tp, surface = surface, color = t.color,
      scale = kind == "plasma" and 2 or 1, intensity = 1, time_to_live = t.ttl}
  end
end

-- Rollendes Feuer (2026-12-02, Ruckeln beim Schießen): eine Salve entsteht nicht in einem Tick, jeder Turm feuert
-- um bis zu LAUNCH_SPREAD Ticks versetzt (Spur + Geschosse). Warteschlange storage.nh_launch[tick] = {specs}.
-- Gebäude eines Schiffs (ohne Einheiten, Geschosse, Roboter): für „Schiff n % intakt“ und die Wrack-Regel.
local NOT_BUILDINGS = {"unit", "character", "projectile", "artillery-projectile", "stream", "beam", "combat-robot",
  "construction-robot", "logistic-robot", "fire", "sticker", "smoke-with-trigger", "item-entity", "spider-unit",
  "entity-ghost", "tile-ghost", "item-request-proxy", "deconstructible-tile-proxy"}
local function buildings(p)
  if not (p and p.valid) then return 0 end
  local s = p.surface
  return s.count_entities_filtered{force = p.force} - s.count_entities_filtered{force = p.force, type = NOT_BUILDINGS}
end

local INFO_EVERY = 180

-- Anteil der Gebäude von `p`, die seit Kampfbeginn noch stehen (0..1), nil ohne Startwert.
local function standing(f, p)
  local start = f and f.start_buildings and f.start_buildings[p.index]
  if not start or start <= 0 then return nil end
  return math.min(1, buildings(p) / start)
end

local LAUNCH_SPREAD = 40
local SPRAY_SAMPLES = 4  -- Gebäude-Suchen je Streufeuer-Turm und Salve (volley)

-- Abschuss-Versatz eines Geschützes in der Salve: normal zufällig bis LAUNCH_SPREAD; mit Wechselfeuer (lanes.alternate,
-- User 2026-12-05) feuern die Geschütze einer Art nacheinander über fast die ganze Nachladezeit (fester Platz je Turm).
-- Schwenk-Linien (`ln.mode == "sweep"`, User: „Schwenkfeuer schwenkt nicht“) verteilen die Abschüsse ebenso über die
-- Nachladezeit – sonst trifft eine Salve, die in unter einer Sekunde fliegt, immer dieselbe Stelle der Linie.
-- Fester Platz eines Geschützes im Schwenk-Durchgang (0..1)
local function sweep_frac(turret)
  return ((turret.unit_number or 0) * 0.6180339887) % 1
end

local function launch_delay(shooter, turret, ln)
  if ln and ln.mode == "sweep" then return math.floor(sweep_frac(turret) * lanes.SWEEP_PASS) end
  if not lanes.alternate(shooter.index, turret.name) then return math.random(0, LAUNCH_SPREAD) end
  local g = combat.group(shooter, turret.name)
  local every = g and g.every or config.FIRE_TICKS
  return math.floor(((turret.unit_number or 0) * 0.6180339887) % 1 * every * 0.9)
end

-- Geschütze drehen sich sichtbar zur Schussrichtung (User 2026-12-10: „sehr statisch“ – im Skript-Kampf zielte
-- die Engine nie, die Türme standen still). Beim Einplanen eines Schusses bekommt der Turm ein Ziel (Richtung seiner
-- Schusslinie + etwas Streuung je Salve), combat.on_tick dreht ihn mit TURN_STEP je Tick dorthin.
local TURN_STEP, TURN_JITTER = 0.012, 0.035
local function start_turn(f, shooter, turret)
  if not (turret.valid and turret.unit_number) then return end
  local v = turret_dir(f, shooter, turret)
  local goal = (math.atan2(v.x, -v.y) / (2 * math.pi) + (math.random() * 2 - 1) * TURN_JITTER) % 1
  storage.nh_turn = storage.nh_turn or {}
  -- Artillerie dreht über relative_turret_orientation (orientation ist dort nicht schreibbar)
  storage.nh_turn[turret.unit_number] = {e = turret, goal = goal, art = turret.type == "artillery-turret" or nil}
end

local function turn_tick()
  local list = storage.nh_turn
  if not list then return end
  for k, r in pairs(list) do
    local e = r.e
    if not e.valid then
      list[k] = nil
    else
      local key = r.art and "relative_turret_orientation" or "orientation"
      local ok, cur = pcall(function() return e[key] end)
      if not ok or not cur then
        list[k] = nil
      else
        local d = (r.goal - cur + 0.5) % 1 - 0.5
        if math.abs(d) <= TURN_STEP then
          pcall(function() e[key] = r.goal end)
          list[k] = nil
        else
          pcall(function() e[key] = (cur + (d > 0 and TURN_STEP or -TURN_STEP)) % 1 end)
        end
      end
    end
  end
  if next(list) == nil then storage.nh_turn = nil end
end

local function later(delay, spec)
  if (spec.trace or spec.rail) and spec.turret then
    local f = fights()[spec.fight]
    if f and spec.shooter and spec.shooter.valid then start_turn(f, spec.shooter, spec.turret) end
  end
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

-- Munition verbrauchen: n Schuss × config.COMBAT_AMMO_COST, Bruchteil per Zufall (im Mittel genau der Faktor).
local function spend(stack, n)
  local want = n * config.ammo_cost()
  local take = math.floor(want)
  if math.random() < want - take then take = take + 1 end
  if take <= 0 then return end
  if stack.count > take then stack.count = stack.count - take else stack.clear() end
end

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
local function tesla_chain(f, shooter, target, victim, miss, v_in)
  local surface = target.surface
  local cfg = config.TESLA
  local to = miss or (victim and victim.valid and victim.position)
  if not to then return end
  local from = incoming(f, target, to, v_in)  -- aus Richtung der Schusslinie (sonst Standardseite)
  local hit = not miss and victim and victim.valid
  -- Schildblase auf dem Weg fängt den Strahl am Rand (zahlt den Schaden wie ein Geschoss)
  local edge = shields.intercept(surface, shooter.force, from, {x = to.x, y = to.y}, "nh-tesla-orb", 1, 10)
  if edge then
    surface.create_entity{name = "nh-tesla-beam-start", position = from, source_position = from,
      target_position = edge, duration = cfg.duration, max_length = config.START_DISTANCE * 3}
    return
  end
  surface.create_entity{name = "nh-tesla-beam-start", position = from, source_position = from,
    target = hit and victim or nil, target_position = not hit and to or nil, duration = cfg.duration,
    max_length = config.START_DISTANCE * 3}
  if not hit then return end
  combat.tesla_bounce(victim, shooter.force, cfg.damage)
end

-- Tesla-Kugel hat ein Gebäude getroffen (prototypes/projectiles.lua nh-tesla-orb, control.lua): Kette von dort.
function combat.on_trigger(event)
  if event.effect_id ~= "nh-tesla-hit" then return end
  local e = event.target_entity
  if not (e and e.valid and e.surface.platform) then return end
  local p, force = e.surface.platform, nil
  for _, f in pairs(fights()) do
    if f.a.valid and f.b.valid then
      if f.a == p then force = f.b.force break end
      if f.b == p then force = f.a.force break end
    end
  end
  if force then
    count("tesla-orb-hit")
    combat.tesla_bounce(e, force, 0)
  end
end

-- Kette ab `victim` (Tesla-Kugel getroffen: Skript-Effekt "nh-tesla-hit", Schaden des ersten Treffers macht dann das
-- Geschoss selbst → first_damage 0): springt auf bis zu TESLA.bounces Gebäude in TESLA.jump Feldern, lähmt alle.
function combat.tesla_bounce(victim, force, first_damage)
  local cfg = config.TESLA
  local surface = victim.surface
  local seen = {[victim.unit_number or 0] = true}
  local last = {x = victim.position.x, y = victim.position.y}
  local chain = {{victim, first_damage}}
  local target = {force = victim.force}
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
      if c[2] > 0 then shields.direct_damage(e, shields.absorb_at(e, c[2], "electric"), force, "electric") end
    end
  end
end

-- Scharfschütze, Dauerstrahl, Thermo-Laser (User 2026-12-03: „gibt es noch mehr Geschütze, die nicht auf den
-- Schiffskampf ausgerichtet sind?“): Treffer per Skript, sichtbar als Linie/Strahl/Feuer.
local function hit(e, amount, force, kind)
  if e and e.valid and e.is_entity_with_health then
    shields.direct_damage(e, shields.absorb_at(e, amount, kind), force, kind)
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
    if not (v and v.valid) then
      -- Schusslinie ohne Gebäude darauf: Strahl ins Leere (sichtbar, kein Schaden)
      if s.to then
        rendering.draw_line{color = {r = 0.4, g = 1, b = 0.8, a = 0.6}, width = 4, from = s.from, to = s.to,
          surface = surface, time_to_live = W.beam_hits * W.beam_gap}
      end
      return
    end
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
  elseif s.flame then
    -- Feuerball nh-flame-shot fliegt vom Rand ein und trifft das erste Gebäude im Weg (echte Kollision, User
    -- 2026-12-13). Die erste aktive Schildblase auf der Bahn hält ihn am Rand auf. Liegt am Zielpunkt kein Schiff,
    -- fliegt er weiter bis aus dem Bild. Wo er endet, sieht fireball_tick (storage.nh_fireballs).
    -- s.to = schon festgelegter Zielpunkt (Blase fiel vor der Ankunft aus, Flug geht von dort weiter).
    local p, from, to = s.pos, {x = s.from.x or s.from[1], y = s.from.y or s.from[2]}, s.to
    if not to then
      local empty = surface.get_tile(p.x, p.y).name == "empty-space"
        and surface.count_entities_filtered{position = p, radius = W.flame_radius, force = target.force, limit = 1} == 0
      local dist = math.sqrt((p.x - from.x) ^ 2 + (p.y - from.y) ^ 2)
      local k = empty and (dist + LANE_FLY_ON) / math.max(dist, 0.01) or 1
      to = {x = from.x + (p.x - from.x) * k, y = from.y + (p.y - from.y) * k}
      count("flame")
    end
    local edge, gen = shields.bubble_on_path(surface, s.force, from, to)
    local stop = edge or to
    local dist = math.sqrt((stop.x - from.x) ^ 2 + (stop.y - from.y) ^ 2)
    local rec = {target = target, force = s.force, pos = p, power = s.power, to = to, edge = edge, gen = gen, last = from}
    if dist > 0.5 then
      -- (fehlt der Prototyp, weil Factorio nach einem Update nicht neu gestartet wurde: nur das Bild)
      rec.e = surface.create_entity{name = prototypes.entity["nh-flame-shot"] and "nh-flame-shot" or "nh-fx-flame", position = from, force = s.force, speed = W.flame_speed,
        target = stop, max_range = dist + 2}
    end
    storage.nh_fireballs = storage.nh_fireballs or {}
    table.insert(storage.nh_fireballs, rec)
  elseif s.flame_block then
    -- Einschlag auf der Schildblase: sie zahlt, was der Feuerball am Ziel angerichtet hätte (mindestens ein Gebäude),
    -- und das Nachbrennen Sekunde für Sekunde, solange sie steht; so lange züngeln dort Flammen (nur Bild).
    local at, p = s.flame_block, s.pos
    local function near(radius)
      local n = 0
      for _, e in pairs(surface.find_entities_filtered{position = p, radius = radius, force = target.force}) do
        if e.is_entity_with_health and e.type ~= "unit" then n = n + 1 end
      end
      return math.max(1, n)
    end
    if shields.pay(surface, s.gen, at, near(W.flame_radius) * W.flame_damage * (s.power or 1), "fire") then
      count("flame-block")
      local ttl = 60 * W.flame_burn
      local fx = {rendering.draw_light{sprite = "utility/light_medium", surface = surface, target = at, scale = 2,
        color = {r = 1, g = 0.5, b = 0.1}, intensity = 0.7, time_to_live = ttl}}
      for _ = 1, helpers.is_valid_animation_path("nh-shield-flame") and 3 or 0 do
        fx[#fx + 1] = rendering.draw_animation{animation = "nh-shield-flame", surface = surface,
          target = {at.x + math.random() * 1.6 - 0.8, at.y + math.random() * 1.6 - 0.8},
          animation_offset = math.random(0, 89), x_scale = 0.6 + math.random() * 0.4, y_scale = 0.6 + math.random() * 0.4,
          render_layer = "air-object", time_to_live = ttl - math.random(0, 50)}
      end
      local burn = near(W.burn_radius) * W.burn_damage
      for n = 1, W.flame_burn do
        later(n * 60, {flame_burn = burn, target = target, gen = s.gen, pos = at, fx = fx})
      end
    else
      special_hit({flame = true, target = target, force = s.force, pos = p, from = at, to = s.to, power = s.power})
    end
  elseif s.flame_burn then
    if not shields.pay(surface, s.gen, s.pos, s.flame_burn, "fire") then
      -- Blase weg: Flammen auch
      for _, o in pairs(s.fx or {}) do if o.valid then o.destroy() end end
    end
  elseif s.flame_hit then
    local p = s.pos
    count("flame-land")
    for _ = 1, W.flame_fires do
      local fx, fy = p.x + math.random() * 4 - 2, p.y + math.random() * 4 - 2
      -- nur auf Fundament (kein Feuer frei im All)
      if surface.get_tile(fx, fy).name ~= "empty-space" then
        pcall(surface.create_entity, {name = "fire-flame", position = {fx, fy}, force = s.force})
      end
    end
    rendering.draw_light{sprite = "utility/light_medium", surface = surface, target = p, scale = 3,
      color = {r = 1, g = 0.5, b = 0.1}, intensity = 0.9, time_to_live = 60 * W.flame_burn}
    for _, e in pairs(surface.find_entities_filtered{position = p, radius = W.flame_radius, force = target.force}) do
      if e.valid and e.is_entity_with_health and e.type ~= "unit" then
        hit(e, W.flame_damage * (s.power or 1), s.force, "fire")
      end
    end
    for i = 1, W.flame_burn do
      later(i * 60, {burn = true, target = target, pos = {x = p.x, y = p.y}, force = s.force, left = i})
    end
  elseif s.burn then
    local fx, fy = s.pos.x + math.random() * 2 - 1, s.pos.y + math.random() * 2 - 1
    if surface.get_tile(fx, fy).name ~= "empty-space" then
      pcall(surface.create_entity, {name = "fire-flame", position = {fx, fy}, force = s.force})
    end
    for _, e in pairs(surface.find_entities_filtered{position = s.pos, radius = W.burn_radius, force = target.force}) do
      if e.valid and e.is_entity_with_health and e.type ~= "unit"
        and true --[[ Hubs aller Seiten treffbar (User 2026-12-04) ]] then
        hit(e, W.burn_damage, s.force, "fire")
      end
    end
  end
end

-- Feuerbälle im Flug: endet einer, zählt seine letzte Stelle. Am Rand der Blase = Schildtreffer, sonst Einschlag am
-- ersten Gebäude bzw. am Zielpunkt (im leeren All nichts).
local function fireball_tick()
  local balls = storage.nh_fireballs
  if not balls then return end
  for i = #balls, 1, -1 do
    local b = balls[i]
    if b.e and b.e.valid then
      b.last = b.e.position
    else
      table.remove(balls, i)
      if b.target.valid then
        local l, edge = b.last, b.edge
        if edge and (l.x - edge.x) ^ 2 + (l.y - edge.y) ^ 2 <= 2.25 then
          special_hit({flame_block = edge, gen = b.gen, target = b.target, force = b.force, pos = b.pos, to = b.to,
            power = b.power})
        elseif b.target.surface.count_entities_filtered{position = l, radius = W.flame_radius, force = b.target.force,
          limit = 1} > 0 then
          special_hit({flame_hit = true, target = b.target, force = b.force, pos = {x = l.x, y = l.y}, power = b.power})
        end
      end
    end
  end
  if #balls == 0 then storage.nh_fireballs = nil end
end

-- Artillerie (Vanilla, Bob, Nomads Orbitalkanone): schwere Granate im Bogen auf ein Geschütz, großer Flächenschaden,
-- langsam, nicht abfangbar. Munition = erster Stapel (keine Roboter-Granaten).
local function artillery_volley(f, shooter, target, list, decided, guns)
  local is_hive = config.is_ai(shooter.force)
  for _, turret in pairs(guns) do
    if stunned(turret) then goto next_gun end
    local inv = turret.get_inventory(defines.inventory.artillery_turret_ammo)
    local stack = inv and inv[1]
    if not (is_hive or (stack and stack.valid_for_read and not stack.name:find("robot"))) then goto next_gun end
    if not may_fire(shooter, decided, turret.name, combat.cooldown(turret), target.surface) then goto next_gun end
    if not is_hive then
      spend(stack, 1)
    end
    do
      local ln = line_of(turret, target)
      local victim = forced(decided, turret.name, target.surface)
      local lane_pt
      if not victim and ln then victim, lane_pt = on_line(target, ln, turret) end
      if not (victim or lane_pt) then
        victim = aimed(f, target) or (#list.military > 0 and list.military[math.random(#list.military)])
          or random_target(list)
      end
      if (victim and victim.valid) or lane_pt then
        local p = (victim and victim.valid) and victim.position or lane_pt
        local spread = W.artillery_spread
        local tx, ty = p.x + (math.random() * 2 - 1) * spread, p.y + (math.random() * 2 - 1) * spread
        local v = ln and lanes.origin(ln) or hit_dir(f, target)
        local sx, sy = edge(f, target, tx, ty, config.START_DISTANCE, v)
        later(math.random(0, LAUNCH_SPREAD), {trace = true, fight = key(f.a, f.b), shooter = shooter, turret = turret,
          kind = "artillery"})
        local ammo = not is_hive and stack and stack.valid_for_read and stack.name or nil
        target.surface.create_entity{name = combat.artillery_projectile(ammo), force = shooter.force, position = {sx, sy},
          target = {tx, ty}, speed = W.artillery_speed}
        -- Qualität: zusätzliche Granaten mit eigener Streuung
        for _ = 2, math.max(1, scaled(1, quality_of(turret))) do
          local qx, qy = p.x + (math.random() * 2 - 1) * spread, p.y + (math.random() * 2 - 1) * spread
          local ex, ey = edge(f, target, qx, qy, config.START_DISTANCE, v)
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
local volley_tick  -- unten nach volley gesetzt (verteilte Salven)

function combat.on_tick(event)
  turn_tick()
  realfire.tick()
  volley_tick(event.tick)
  fireball_tick()
  local q = storage.nh_launch
  if not q then return end
  local list = q[event.tick]
  if not list then return end
  q[event.tick] = nil
  for _, s in pairs(list) do
    if s.rebuild then
      combat.rebuild_ghost(s)
    elseif s.trace then
      local f = fights()[s.fight]
      if f and s.shooter.valid and s.turret.valid then trace(f, s.shooter, s.turret, s.kind) end
    elseif s.tesla then
      local f = fights()[s.fight]
      if f and s.shooter.valid and s.target.valid then tesla_chain(f, s.shooter, s.target, s.victim, s.miss, s.v_in) end
    elseif s.rail then
      local f = fights()[s.fight]
      if f and s.shooter.valid and s.target.valid and s.turret.valid then
        trace(f, s.shooter, s.turret, "railgun")
        rail_shot(f, s.shooter, s.target, targets(f, s.target), s.victim, s.turret.valid and line_of(s.turret, s.target), s.turret)
      end
    elseif s.snipe or s.beam_hit or s.burn or s.thermal or s.beam or s.flame or s.flame_burn then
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
          local aim = s.shield_at or s.pos  -- Schusslinie: echter Zielpunkt, nicht der ferne Richtungspunkt
          local ix = s.position[1] + (aim[1] - s.position[1]) * k
          local iy = s.position[2] + (aim[2] - s.position[2]) * k
          tgt = {ix, iy}
          s.pierce_spec = nil
          s.direction_only = nil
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
        -- direction_only fliegt über den Zielpunkt hinaus bis s.pos: die ganze Flugbahn prüfen (Bugfix 2026-12-09,
        -- sonst flogen Schüsse, deren Zielpunkt vor der Blase lag, ungebremst durch den Schild)
        local to = type(tgt) == "userdata" and tgt.position or (direction_only and s.pos) or s.shield_at or tgt
        local edge = shields.intercept(s.surface, s.force, s.position, to, name,
          type(tgt) ~= "userdata" and config.SHIELD_LOOSE_SHARE or 1, s.speed)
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

-- Feuerleitung (scripts/lanes.lua, User: „jede Kanone des Gegners von anderen Winkeln“): Hive-Geschütze und das
-- Auto-Feuer des Spielers bekommen je Geschützart ohne eigene Linie eine KI-Linie. Gatling/Schrot lieber Breitseite.
local AI_TYPES = {"ammo-turret", "turret", "electric-turret", "artillery-turret", "fluid-turret"}
local SPRAY_KIND = {bullet = true, ["shotgun-shell"] = true, flame = true}
-- Verhalten der Rolle (config.ROLE_BEHAVIOR) eines Hive-Schiffs; Verband: Flaggschiff.
local function role_behavior(p)
  local e = ships.get(p)
  local def = e and config.SHIPS[e.kind]
  return def and def.role and config.ROLE_BEHAVIOR[def.role] or nil
end
combat.role_behavior = role_behavior

local function ai_lanes(f, shooter, target, list, guns)
  if not lanes.enabled() then return end
  local hive = config.is_ai(shooter.force)
  local beh = hive and role_behavior(shooter) or nil
  local want, seen, aims, tactics = {}, {}, {}, false
  if hive or combat.auto_unlocked(shooter.force) then
    for _, t in pairs(guns) do
      local n = t.name
      if not seen[n] then
        seen[n] = true
        local g = combat.group(shooter, n)
        local base = SPRAY_KIND[kind_of(t)] and "broadside" or "focus"
        if hive then
          want[n] = base
        elseif g.auto ~= false and not lanes.has_manual(shooter, target, n) then
          -- Auto-Feuer des Spielers nach Einstellung (scripts/auto-fire.lua): Feuerart und Ziel je Kampflinie
          local s = autofire.setting(shooter, n)
          if s.mode ~= "off" then
            if s.mode == "auto" then want[n] = base
            elseif s.mode == "mixed" then want[n] = base tactics = true
            else want[n] = s.mode .. "!" end
            aims[n] = s.aim
          end
        end
      end
    end
  end
  -- Verband/Station (User 2026-12-08: „Auto-Linien sollen sich dem Kampf anpassen“): Rahmen = das einzelne Schiff,
  -- auf das die Linie zielt (vorher der Rahmen des ganzen Verbands → Breitseiten mitten im leeren Raum). Ziele nur
  -- auf lebenden Schiffen; fällt das Ziel oder sein Schiff, zieht lanes.ai_refresh die Linie sofort neu.
  local entry = ships.get(target)
  local fl = entry and entry.fleet
  local boxer, alive
  if fl then
    boxer = function(p) return member_box(target, fl, p) end
    alive = function(mi) local m = fl.members[mi] return m and not m.down end
  else
    local b = box_of(f, target)
    boxer = function() return b end
  end
  lanes.ai_refresh(shooter, target, boxer, want, hive and target.force.name or shooter.force.name, hive,
    function(name)
      -- Rolle (Hive) bzw. Ziel-Vorrang des Auto-Feuers: bevorzugte Ziele (Schildgeneratoren, Stromanlagen, Hub …)
      local want_aim = beh and beh.aim or (name and aims[name] ~= "any" and aims[name]) or nil
      local share = beh and (beh.aim_share or 0.6) or config.AUTO_FIRE.aim_share
      if want_aim and math.random() < share then
        if want_aim == "hub" then
          if target.hub and target.hub.valid then return target.hub end
        else
          local pool = want_aim == "turrets" and list.military or list[want_aim]
          if want_aim == "shields" and pool and #pool == 0 then pool = list.walls end
          if pool and #pool > 0 then
            for _ = 1, 6 do
              local e = pool[math.random(#pool)]
              if e.valid then return e end
            end
          end
        end
      end
      local m = list.military
      if #m > 0 and math.random() < 0.7 then
        for _ = 1, 6 do
          local e = m[math.random(#m)]
          if e.valid then return e end
        end
      end
      if fl then
        -- echter Hub eines gefallenen Flaggschiffs ist unverwundbar → Hub eines lebenden Schiffs
        local hubs = {}
        for _, mm in pairs(fl.members) do
          if not mm.down and mm.hub and mm.hub.valid then hubs[#hubs + 1] = mm.hub end
        end
        if #hubs > 0 then return hubs[math.random(#hubs)] end
      end
      return target.hub and target.hub.valid and target.hub or nil
    end, alive, beh and beh.tactics, tactics)
end

-- Schwere Hive-Schüsse ankündigen (config.HEAVY_WARN): HEAVY_WARN s bevor die Art wieder feuert, blinkt ihre Linie
-- dick rot auf dem Ziel-Schiff, mit Warnzeichen am Anfang. Die Linie bleibt bis zum Schuss stehen (kein Neuwürfeln).
-- Antwort des Spielers: Schilde überladen (scripts/shields.lua) oder Geschütze dort wegnehmen.
local function warn_heavy(f, shooter, target, turret, ln, decided)
  local k = "!" .. turret.name
  if decided[k] then return end
  decided[k] = true
  local g = combat.group(shooter, turret.name)
  local left = (g.ready_at or 0) - game.tick
  if left <= 0 or left > config.HEAVY_WARN * 60 or g.warned == g.ready_at then return end
  g.warned = g.ready_at
  if ln.until_tick then ln.until_tick = math.max(ln.until_tick, g.ready_at + 120) end
  ln.warned_until = g.ready_at + 120  -- angekündigte Linie bleibt bis zum Schuss, auch wenn ihr Ziel fällt
  local ttl = left + 30
  local surface = game.surfaces[ln.surface]
  if not surface then return end
  local forces = {target.force}
  local red = {r = 1, g = 0.1, b = 0.05, a = 0.9}
  local o = ln.origin
  if ln.mode == "broadside" then
    for _, s in pairs(ln.slots or {}) do
      local p = {x = ln.from.x + (ln.to.x - ln.from.x) * s, y = ln.from.y + (ln.to.y - ln.from.y) * s}
      rendering.draw_line{color = red, width = 6, from = {p.x + o.x * 8, p.y + o.y * 8}, to = {p.x - o.x * 4, p.y - o.y * 4},
        surface = surface, forces = forces, time_to_live = ttl, blink_interval = 10}
    end
  end
  rendering.draw_line{color = red, width = 6, from = ln.from, to = ln.to, surface = surface, forces = forces,
    time_to_live = ttl, blink_interval = 10}
  local at = {ln.from.x + o.x * 3, ln.from.y + o.y * 3}
  rendering.draw_text{text = {"", "[img=utility/warning_icon] ", turret.localised_name}, target = at,
    surface = surface, forces = forces, color = red, scale = 1.8, alignment = "center", time_to_live = ttl,
    use_rich_text = true}
  for _, p in pairs(target.force.connected_players) do
    if p.surface == surface then p.play_sound{path = "utility/alert_destroyed", volume_modifier = 0.6} end
  end
end

local function volley(f, shooter, target)
  local list = prof.timed("v:targets", targets, f, target)
  if not list.any then return end
  -- Eine Suche nach allen Geschützen je Salve (vorher vier: KI-Linien, Laser, Artillerie, Munition)
  local guns = {all = shooter.surface.find_entities_filtered{type = AI_TYPES, force = shooter.force},
    ammo = {}, laser = {}, art = {}, flame = {}}
  for _, t in pairs(guns.all) do
    local ty = t.type
    if ty == "ammo-turret" then guns.ammo[#guns.ammo + 1] = t
    elseif ty == "fluid-turret" then guns.flame[#guns.flame + 1] = t
    elseif ty == "electric-turret" then guns.laser[#guns.laser + 1] = t
    elseif ty == "artillery-turret" then guns.art[#guns.art + 1] = t
    else guns.ammo[#guns.ammo + 1] = t guns.laser[#guns.laser + 1] = t end
  end
  prof.timed("v:ai_lanes", ai_lanes, f, shooter, target, list, guns.all)
  local decided = {}
  prof.timed("v:laser", laser_volley, f, shooter, target, list, decided, guns.laser)
  prof.timed("v:artillery", artillery_volley, f, shooter, target, list, decided, guns.art)
  prof.timed("v:flame", flame_volley, f, shooter, target, list, decided, guns.flame)
  local is_hive = config.is_ai(shooter.force)
  local entry = is_hive and ships.get(shooter)
  local rate = entry and config.SHIPS[entry.kind].fire_rate or 1
  local ammo_guns = {}
  for _, t in pairs(guns.ammo) do if t.valid then ammo_guns[#ammo_guns + 1] = t end end
  for _, turret in pairs(ammo_guns) do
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
    -- Jedes Geschütz feuert in dieser Salve aus einer Richtung: entlang seiner Schusslinie, sonst hit_dir
    local ln = line_of(turret, target)
    local v_in = ln and lanes.origin(ln) or hit_dir(f, target)
    if shot and is_hive and ln and (shot.rail or shot.mortar or config.HEAVY_WARN_CANNONS[turret.name]) then
      warn_heavy(f, shooter, target, turret, ln, decided)
    end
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
        spend(stack, 1)
      end
      local victim = forced(decided, turret.name, target.surface) or (ln and on_line(target, ln, turret)) or aimed(f, target)
        or (#list.military > 0 and list.military[math.random(#list.military)]) or random_target(list)
      if victim and victim.valid then
        local level = tonumber(turret.name:match("(%d+)$") or "1") or 1
        local delay = launch_delay(shooter, turret, ln)
        later(delay, {trace = true, fight = key(f.a, f.b), shooter = shooter, turret = turret, kind = "sniper"})
        later(delay + 2, {snipe = true, target = target, victim = victim, force = shooter.force,
          from = incoming(f, target, victim.position, v_in),
          damage = W.sniper_damage * (1 + 0.5 * (level - 1)) * quality_of(turret)})
      end
      shot = nil
    end
    if shot and shot.rail and (rate >= 1 or math.random() < rate) then
      if not free then
        spend(stack, 1)
      end
      for _ = 1, math.max(1, scaled(1, quality_of(turret))) do
        later(launch_delay(shooter, turret, ln), {rail = true, fight = key(f.a, f.b), shooter = shooter, target = target,
          turret = turret, victim = forced(decided, turret.name, target.surface)})
      end
      shot = nil
    end
    if shot and (rate >= 1 or math.random() < rate) then
      local used = salvo
      if not free then
        used = math.min(salvo, stack.count)
        spend(stack, used)
      end
      -- Streufeuer: Kugeln der ganzen Salve; Einzelgeschoss-Waffen: eines je Turm (trägt den Salvenschaden).
      local single = not shot.spray and not shot.mortar
      -- Streufeuer: Kugeln einer Salve wie früher je Sekunde (Leistung), jede trägt den Salvenschaden (×3, s. SPRAY_SALVO);
      -- weniger Ammo in der Trommel = anteilig weniger Kugeln.
      local count = shot.spray and scaled(shot.count * used / math.max(1, salvo), power_of(turret) * quality_of(turret))
        or math.max(1, scaled(single and 1 or shot.count, quality_of(turret)))
      local projectile = shot.projectile
      local gap = 0
      if single and projectile and prototypes.entity["nh-burst-" .. projectile] then
        -- Raketensalve: mehrere einzelne Raketen kurz nacheinander (Summe = eine Salven-Rakete)
        projectile = "nh-burst-" .. projectile
        count = count * W.rocket_burst
        gap = W.rocket_gap
      elseif single and projectile and prototypes.entity["nh-salvo-" .. projectile] then
        projectile = "nh-salvo-" .. projectile
      end
      local sweep = ln and ln.mode == "sweep"
      -- Schwenk (User: „Projektile sollten zu den Waffen passen“): jeder Turm feuert seine normale Salve (Gatling =
      -- Feuerstoß, Rakete = eine Rakete) an seinem eigenen Platz im Durchgang – kein Dauerstrahl aus einer Salve
      local delay = launch_delay(shooter, turret, ln)
      local sweep_span = 0
      local fk = key(f.a, f.b)
      if count > 0 then later(delay, {trace = true, fight = fk, shooter = shooter, turret = turret, kind = kind_of(turret)}) end
      local lane_samples = {}
      for j = 1, count do
        local sd = sweep_span > 0 and math.floor((j - 1) / count * sweep_span) or 0
        -- Moerser zielen auf eine Mauer (wenn es welche gibt). Markierte Ziele (Zielwerkzeug): Raketen/Kanonen
        -- immer zuerst, Streufeuer zu AIM_SPRAY.
        local victim = forced(decided, turret.name, target.surface)
        local lane_pt
        if victim then
          -- angeklicktes Ziel
        elseif ln then
          -- Schusslinie: was auf der Linie liegt, sonst der Punkt (trifft, was dort zufällig steht). Streufeuer sucht
          -- höhstens SPRAY_SAMPLES Stellen je Turm und verteilt die Kugeln darauf (Streuung kommt ohnehin dazu) –
          -- vorher eine Gebäude-Suche je Kugel, Stottern bei großen Verbänden (User 2026-12-10).
          if shot.spray and #lane_samples >= SPRAY_SAMPLES then
            local smp = lane_samples[math.random(#lane_samples)]
            victim, lane_pt = smp[1], smp[2]
          else
            victim, lane_pt = on_line(target, ln, turret, game.tick + delay + sd,
              sweep and sweep_frac(turret) or nil)
            if shot.spray then lane_samples[#lane_samples + 1] = {victim, lane_pt} end
          end
        elseif shot.mortar then
          victim = #list.walls > 0 and list.walls[math.random(1, #list.walls)] or random_target(list)
        elseif not shot.spray or math.random() < config.AIM_SPRAY then
          victim = aimed(f, target)
        end
        if not (victim and victim.valid) and not lane_pt then victim = random_target(list) end
        if (victim and victim.valid) or lane_pt then
          local p = (victim and victim.valid) and victim.position or lane_pt
          if not (victim and victim.valid) then victim = nil end
          if shot.mortar then
            -- Granate im Bogen ueber Mauern hinweg, ungenau.
            local s = config.MORTAR_SPREAD * (storage.nh_aim_mult or 1)
            local tx, ty = p.x + (math.random() * 2 - 1) * s, p.y + (math.random() * 2 - 1) * s
            local sx, sy = edge(f, target, tx, ty, config.START_DISTANCE, v_in)
            target.surface.create_entity{name = is_hive and "nh-mortar-shell-hive" or "nh-mortar-shell",
              force = shooter.force, position = {sx, sy}, target = {tx, ty}, speed = config.MORTAR_SPEED}
          elseif shot.spray then
            -- Spray and pray: waagerecht aus der Richtung des Feindschiffs auf einen Punkt mit Streuung,
            -- zeitversetzt; trifft das erste Gebaeude im Weg (Mauern!) oder fliegt ins Leere.
            local s = config.SPREAD * (storage.nh_aim_mult or 1)
            local tx, ty = p.x + (math.random() * 2 - 1) * s, p.y + (math.random() * 2 - 1) * s
            local start = config.START_DISTANCE + math.random() * config.STAGGER
            local sx, sy = edge(f, target, tx + math.random(-2, 2), ty + math.random(-2, 2), start + 1, v_in)
            local dist = math.sqrt((tx - sx) ^ 2 + (ty - sy) ^ 2) + 20
            local pos, shield_at = {tx, ty}, nil
            if ln then
              -- Schusslinie: weiterfliegen bis aus dem Bild, wenn nichts im Weg ist (lane_shot)
              local from
              from, dist, pos = lane_shot(f, target, {x = tx, y = ty}, v_in, start - config.START_DISTANCE + 1)
              sx, sy = from[1], from[2]
              shield_at = {tx, ty}
            end
            later(delay + sd + math.random(0, 6), {surface = target.surface, name = bullet_style(shot.projectile, turret), force = shooter.force,
              position = {sx, sy}, pos = pos, shield_at = shield_at, direction_only = true,
              speed = config.SHOT_SPEED, max_range = dist})
          else
            -- Fehlschuss: auf einen Punkt daneben statt aufs Gebäude
            local miss = miss_point(p)
            if not miss then
              -- auch Treffer streuen: neben das Gebäude gerutscht = freier Flug (wie ein Fehlschuss)
              local q, still = wobble(p, victim)
              if ln then p = q elseif not still then miss = q end
            end
            local aim_at = miss or p
            local from = incoming(f, target, aim_at, v_in)
            local kind = kind_of(turret)
            local spec = {surface = target.surface, name = projectile, force = shooter.force,
              position = from, entity = not miss and victim or nil, pos = {aim_at.x, aim_at.y},
              speed = config.SHOT_SPEED, max_range = config.START_DISTANCE * 3 + 10,
              -- Raketen und Granaten können von Gatlings abgefangen werden
              pd = (kind == "rocket" or kind == "cannon-shell") or nil, fight = key(f.a, f.b), tp = target}
            if (ln or miss) and not (ln and ln.mode == "zone") then
              -- Schusslinie oder daneben: trifft das erste Gebäude im Weg, sonst weiter bis aus dem Bild
              spec.position, spec.max_range, spec.pos = lane_shot(f, target, aim_at, v_in)
              spec.entity, spec.direction_only, spec.shield_at = nil, true, {aim_at.x, aim_at.y}
            end
            if kind == "cannon-shell" and not miss and not ln then
              local dist = math.sqrt((aim_at.x - from[1]) ^ 2 + (aim_at.y - from[2]) ^ 2)
              spec.pierce_spec = {pierce = true, surface = target.surface, force = shooter.force, first = victim,
                victim_force = target.force, from = from, at = {aim_at.x, aim_at.y},
                delay = math.max(1, math.floor(dist / config.SHOT_SPEED))}
            end
            later(delay + (j - 1) * gap + (gap > 0 and math.random(0, 2) or 0), spec)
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
    if p.valid and not config.is_ai(p.force) then
      local side = f.side and f.side[p.index] or "north"
      if lanes.enabled() then
        config.tell(p.force, {"nomad-hive.fight-started-lanes", p.name, (p == f.a and f.b or f.a).name})
      else
        config.tell(p.force, {"nomad-hive.fight-started", p.name, (p == f.a and f.b or f.a).name, {"nomad-hive.dir-" .. side}})
      end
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
  local hive = config.is_ai(platform.force)
  if hive and not g.every then
    -- Hive: Arten feuern versetzt (nicht alle in derselben Sekunde).
    g.ready_at = game.tick + math.random(0, math.max(0, math.floor(every / config.FIRE_TICKS) - 1)) * config.FIRE_TICKS
  end
  -- Hive-Entwicklung „Feuerleitsystem“: Hive-Geschütze laden schneller nach (Salvengröße bleibt).
  if platform.force.name == config.FORCE then every = math.max(config.FIRE_TICKS, math.floor(every * skills.cooldown_mult() / config.FIRE_TICKS + 0.5) * config.FIRE_TICKS) end
  -- Notprotokoll „Letztes Gefecht“ (scripts/emergency.lua): kürzer nachladen
  if hive then
    local rage = emergency.rage_mult(platform)
    if rage < 1 then every = math.max(config.FIRE_TICKS, math.floor(every * rage / config.FIRE_TICKS + 0.5) * config.FIRE_TICKS) end
  end
  g.every = every
  -- Auto-Feuer „Aus“ (scripts/auto-fire.lua) wie Rechtsklick: nur noch per Klick, außer eine gezogene Linie liegt an
  -- Gezogene Linie feuert immer, auch ohne Auto-Zielen (User 2026-12-10: „die Geschütze sollten immer schießen, wenn
  -- eine Linie da ist“; Auto-Zielen = Linien werden automatisch gezogen, s. ai_lanes).
  local auto = hive or (g.auto ~= false and (lanes.has_any_manual(platform, name)
    or (combat.auto_unlocked(platform.force) and autofire.setting(platform, name).mode ~= "off")))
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
laser_volley = function(f, shooter, target, list, decided, guns)
  local is_hive = config.is_ai(shooter.force)
  for _, turret in pairs(guns) do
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
      local ln = line_of(turret, target)
      local v_in = ln and lanes.origin(ln) or hit_dir(f, target)
      local delay = launch_delay(shooter, turret, ln)
      later(delay, {trace = true, fight = key(f.a, f.b), shooter = shooter, turret = turret, kind = kind})
      local used = {}
      for b = 1, bolts do
        local victim = forced(decided, turret.name, target.surface)
        local lane_pt
        if not victim and ln then
          victim, lane_pt = on_line(target, ln, turret, game.tick + delay, ln.mode == "sweep" and sweep_frac(turret) or nil)
        elseif not victim then
          victim = aimed(f, target) or random_target(list)
        end
        -- Salvenfeuer: jeder Schuss ein anderes Ziel
        for _ = 1, 4 do
          if not (victim and used[victim.unit_number or 0]) then break end
          if ln then victim, lane_pt = on_line(target, ln, turret) else victim = random_target(list) end
        end
        if victim and kind == "pulse" then
          used[victim.unit_number or 0] = true
          count("pulse")
          delay = delay + (b > 1 and W.pulse_gap or 0)
        end
        if victim or lane_pt then
          local p = victim and victim.position or lane_pt
          -- Laser ist am genauesten (Präzision, LASER_HIT_CHANCE), die anderen Energiewaffen streuen mehr
          -- (nichts auf der Linie getroffen: Schuss auf den Punkt, wie ein Fehlschuss)
          local miss = (not victim and lane_pt) or miss_point(p, kind == "laser" and config.LASER_HIT_CHANCE or nil)
          if not miss and kind ~= "beam" then
            local q, still = wobble(p, victim, kind == "laser" and config.AIM_WOBBLE_LASER or nil)
            if ln then p = q elseif not still then miss = q end
          end
          local aim_at = miss or p
          if kind == "beam" then
            later(delay, {beam = true, target = target, victim = victim, force = shooter.force,
              from = incoming(f, target, p, v_in), to = {x = p.x, y = p.y}})
            goto next_bolt
          end
          if kind == "thermal" then
            later(delay, {thermal = true, target = target, victim = victim, force = shooter.force, miss = miss,
              from = incoming(f, target, aim_at, v_in)})
            goto next_bolt
          end
          -- Tesla (User 2026-12-10: „nicht so spektakulär, längerer Strahl des Original-Effekts, der durchs All
          -- fliegt“): immer der echte Blitzstrahl statt der Kugel – vom Turm ins All (play_fx) und vom Rand ins Ziel.
          if kind == "tesla" and prototypes.entity["nh-tesla-beam-start"] then
            later(delay + config.TESLA.travel, {tesla = true, fight = key(f.a, f.b), shooter = shooter, target = target,
              victim = victim, miss = miss or (not victim and aim_at) or nil, v_in = v_in})
            goto next_bolt
          end
          local bolt = {surface = target.surface, name = BOLT[kind] or "nh-laser-bolt", force = shooter.force,
            position = incoming(f, target, aim_at, v_in), entity = not miss and victim or nil, pos = {aim_at.x, aim_at.y},
            speed = kind == "tesla" and config.TESLA.speed or config.LASER_SPEED, max_range = config.START_DISTANCE * 3}
          if (ln or miss) and not (ln and ln.mode == "zone") then
            -- Schusslinie oder daneben: trifft das erste Gebäude im Weg, sonst weiter bis aus dem Bild
            bolt.position, bolt.max_range, bolt.pos = lane_shot(f, target, aim_at, v_in)
            bolt.entity, bolt.direction_only, bolt.shield_at = nil, true, {aim_at.x, aim_at.y}
          end
          later(delay, bolt)
        end
        ::next_bolt::
      end
    end
    ::next_turret::
  end
end

-- Flammenwerfer im Schiffskampf (User 2026-12-06: „ein Feuerschiff soll viel Feuer machen“): je Turm und Salve ein
-- Feuerball (Bild nh-fx-flame, User 2026-12-13: Projektil statt Strahl) auf ein Ziel, Treffer im Umkreis
-- flame_radius (über die Schilde, Feuer),
-- danach brennt es dort flame_burn Sekunden (Bodenfeuer + Brandschaden). Kostet Spielern flame_fluid Flüssigkeit aus
-- dem Turm; Hive/ERM frei. Breitseiten-Waffe (KI-Linien wie Gatling).
flame_volley = function(f, shooter, target, list, decided, guns)
  if #guns == 0 then return end
  local is_ai = config.is_ai(shooter.force)
  for _, turret in pairs(guns) do
    if not turret.valid or stunned(turret) then goto next_turret end
    if not may_fire(shooter, decided, turret.name, combat.cooldown(turret), target.surface) then goto next_turret end
    if not is_ai then
      -- Flüssigkeit aus dem Turm (Leichtöl, Schweröl …)
      local ok, fluids = pcall(turret.get_fluid_contents)
      local name, have = nil, 0
      for n, a in pairs(ok and fluids or {}) do if a > have then name, have = n, a end end
      if not name or have < W.flame_fluid then goto next_turret end
      pcall(turret.remove_fluid, {name = name, amount = W.flame_fluid * config.ammo_cost()})
    end
    do
      local ln = line_of(turret, target)
      local v_in = ln and lanes.origin(ln) or hit_dir(f, target)
      local delay = launch_delay(shooter, turret, ln)
      local victim = forced(decided, turret.name, target.surface)
      local lane_pt
      if not victim and ln then
        victim, lane_pt = on_line(target, ln, turret, game.tick + delay, ln.mode == "sweep" and sweep_frac(turret) or nil)
      elseif not victim then
        victim = aimed(f, target) or random_target(list)
      end
      local p = (victim and victim.valid and victim.position) or lane_pt
      if p then
        local q = wobble(p, victim)
        later(delay, {trace = true, fight = key(f.a, f.b), shooter = shooter, turret = turret, kind = "flame"})
        later(delay, {flame = true, target = target, force = shooter.force, pos = {x = q.x, y = q.y},
          from = incoming(f, target, q, v_in), power = quality_of(turret)})
      end
    end
    ::next_turret::
  end
end

-- Wiederaufbau (User 2026-12-06: „wenn etwas kaputtgeht während des Schiffskampfs, soll ein Geist das Teil ersetzen,
-- damit es nachgebaut wird, wenn es im Hub oder Inventar liegt“): Spieler-Forces haben ohne Forschung keine Geister
-- beim Tod (create_ghost_on_entity_death aus). Im Kampf setzt das Skript den Geist selbst, mit Richtung, Qualität und
-- Einstellungen; die Plattform baut ihn aus dem Hub nach (oder man stellt ihn aus dem Inventar).
combat.REBUILD_TYPES = {"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret", "wall", "gate",
  "inserter", "transport-belt", "underground-belt", "splitter", "loader", "loader-1x1", "assembling-machine", "furnace",
  "container", "logistic-container", "electric-pole", "accumulator", "solar-panel", "thruster", "asteroid-collector",
  "cargo-bay", "pipe", "pipe-to-ground", "storage-tank", "pump", "radar", "lamp", "beacon", "roboport", "reactor",
  "heat-pipe", "generator", "boiler", "fusion-reactor", "fusion-generator", "constant-combinator",
  "arithmetic-combinator", "decider-combinator", "selector-combinator", "power-switch", "display-panel",
  "electric-energy-interface", "simple-entity-with-owner", "simple-entity-with-force", "lightning-attractor"}
function combat.on_died_rebuild(e)
  local force = e.force
  if not (force and force.valid) or force.create_ghost_on_entity_death or config.is_ai(force) then return end
  local platform = e.surface.platform
  if not (platform and combat.in_fight(platform)) then return end
  local items = e.prototype.items_to_place_this
  if not (items and items[1]) then return end
  -- Einen Tick später (das sterbende Gebäude steht noch im Weg): Name, Lage, Richtung, Qualität, Band-Art, Rezept.
  local recipe = e.type == "assembling-machine" and e.get_recipe and e.get_recipe()
  later(1, {rebuild = true, surface = e.surface, name = e.name, position = e.position, direction = e.direction,
    quality = e.quality.name, force = force, recipe = recipe and recipe.name,
    btype = (e.type == "underground-belt" and e.belt_to_ground_type) or ((e.type == "loader" or e.type == "loader-1x1")
      and e.loader_type) or nil})
end

function combat.rebuild_ghost(s)
  if not (s.surface.valid and s.force.valid) then return end
  local ok, ghost = pcall(s.surface.create_entity, {name = "entity-ghost", inner_name = s.name, position = s.position,
    direction = s.direction, quality = s.quality, force = s.force, raise_built = false, type = s.btype,
    recipe = s.recipe})
  if ok and ghost then
    count("rebuild-ghost")
    shiprepair.mark(s.surface.platform, ghost)  -- Reparaturknopf (scripts/ship-repair.lua)
    rebuild_supply.watch(s.surface.platform)  -- Teile aus Spielerinventar/Logistiknetz in den Hub (scripts/rebuild-supply.lua)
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
      [b.index] = b.surface.count_entities_filtered{type = TURRETS, force = b.force}},
    start_buildings = {[a.index] = buildings(a), [b.index] = buildings(b)}}
  fights()[k] = f
  -- Raum um beide Schiffe erzeugen lassen (User: „Kugeln hören an der Pfeilspitze auf“): Plattformen haben nur Chunks
  -- in Schiffsnähe, Geschosse verschwinden am Rand der erzeugten Chunks. Leerer Raum ist billig, läuft während der
  -- Vorwarnung im Hintergrund.
  for _, p in pairs{a, b} do
    local bx = box_of(f, p)
    local cx, cy = (bx.left + bx.right) / 2, (bx.top + bx.bottom) / 2
    local half = math.max(bx.right - bx.left, bx.bottom - bx.top) / 2
    p.surface.request_to_generate_chunks({cx, cy}, math.ceil((half + config.START_DISTANCE + 140) / 32))
  end
  -- Vorlage der Schusslinien (scripts/lanes.lua): jeder Kampf beginnt mit den gespeicherten Linien
  if lanes.enabled() then
    for _, p in pairs{a, b} do
      local enemy = p == a and b or a
      if not config.is_ai(p.force) and lanes.template(p) then lanes.apply_template(p, enemy, box_of(f, enemy)) end
    end
  end
  for _, p in pairs{a, b} do
    local enemy = p == a and b or a
    if not config.is_ai(p.force) and enemy.hub and delay and delay > 0 then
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
    if p.valid and enemy.valid and not config.is_ai(p.force) and enemy.hub then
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

-- Landeplatz einer gegnerischen Enterkapsel auf `victim` (box = box_of): Fundament-Feld auf der Seite zum Angreifer
-- (v = hit_dir); normal nur am Rand (ein Feld im Abstand ENEMY_POD.edge ist leerer Raum), Late Game überall.
local function enemy_pod_cell(surface, box, v, deep)
  local l, r, t, b = box.left, box.right, box.top, box.bottom
  local mx, my = (l + r) / 2, (t + b) / 2
  local e = config.ENEMY_POD.edge
  local function space(x, y)
    local tile = surface.get_tile(x, y)
    return not tile.valid or tile.name == "empty-space" or tile.name == "out-of-map"
  end
  local fallback
  for i = 1, 60 do
    local x, y = math.floor(l + math.random() * (r - l)), math.floor(t + math.random() * (b - t))
    local facing = i > 40 or (x + 0.5 - mx) * v.x + (y + 0.5 - my) * v.y >= 0
    if facing and not space(x, y) then
      local cell = {x = x + 0.5, y = y + 0.5}
      if deep or space(x + e, y) or space(x - e, y) or space(x, y + e) or space(x, y - e) then return cell end
      fallback = fallback or cell
    end
  end
  return fallback
end

-- Gegner landen per Kapsel (scripts/drop-pods.lua): Abheben am eigenen Schiff, Anflug, Aussteigen.
-- names = Einheiten-Namen, from = Angreifer-Plattform, force = ihre Force. Flak des Opfers schießt Kapseln im Anflug ab.
local function enemy_pods(f, from, victim, names, force, tag, race)
  local surface = victim.surface
  local box = box_of(f, victim)
  if box.right <= box.left or #names == 0 then return end
  local v = hit_dir(f, victim)
  local deep = progress.tier(victim.force) >= config.ENEMY_POD.deep_tier
  local d = defense(f, victim)
  local per = config.ENEMY_POD.per
  -- Kapsel der Rasse (User 2026-12-06): Zerg-Kokon, Protoss-Warp (nicht abschießbar, kleinere Gruppen), Rote Armee rot
  local style = race or force.name:match("^enemy_erm_(%w+)$")
  if style == "toss" then per = math.max(1, per - 1) end
  local delay = 0
  for i = 1, #names, per do
    local units = {}
    for j = i, math.min(#names, i + per - 1) do units[#units + 1] = names[j] end
    local at = enemy_pod_cell(surface, box, v, deep)
    if not at then return end
    local shot = style ~= "toss" and #d.flak > 0 and math.random() < d.flak_chance * W.flak_pods
      and (0.35 + math.random() * 0.45) or nil
    -- Kokons sind weich: leichter abzuschießen
    if not shot and style == "zerg" and #d.flak > 0 and math.random() < d.flak_chance * W.flak_pods * 0.5 then
      shot = 0.35 + math.random() * 0.45
    end
    local src = from.valid and from.hub and from.hub.valid and from.hub.position
    droppods.launch{kind = "enemy-board", surface = surface, at = at, units = units, delay = delay, shot = shot, style = style,
      from_surface = src and from.surface or nil, from = src or nil,
      ctx = {force = force.name, victim = victim, tag = tag, flak = shot and any_valid(d.flak) or nil}}
    delay = delay + math.random(10, 35)
  end
end

droppods.handlers["enemy-board"] = {
  spawn = function(rec, name, pos)
    local victim = rec.ctx.victim
    if not (victim and victim.valid and victim.hub and victim.hub.valid) then return end
    local surface = rec.surface
    local at = surface.find_non_colliding_position(name, pos, 5, 0.5)
    local tile = at and surface.get_tile(at.x, at.y)
    if not (tile and tile.valid and tile.name ~= "empty-space" and tile.name ~= "out-of-map") then return end
    local ok, unit = pcall(surface.create_entity, {name = name, force = rec.ctx.force, position = at})
    if ok and unit and unit.valid then
      attack(unit, victim.hub)
      if rec.ctx.tag then count(rec.ctx.tag) end
    end
  end,
  shot = function(rec, pos)
    local flak = rec.ctx.flak
    if flak and flak.valid then defense_trace(flak, pos, 8, {r = 1, g = 0.7, b = 0.3, a = 0.9}) end
    count("flak")
  end,
}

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
  -- Soldaten per Enterkapsel (Rand des Schiffs, Late Game überall); je stehende Kaserne an Bord des Angreifers
  -- config.BOARDING_PER_BARRACKS mehr (User 2026-12-10: Kasernen zerstören senkt das Entern)
  local from = f.a == victim and f.b or f.a
  local barracks = from.valid and from.surface.count_entities_filtered{name = "nh-barracks", force = hive} or 0
  local names = {}
  for _ = 1, (def.soldiers or 0) + barracks * config.BOARDING_PER_BARRACKS do names[#names + 1] = "nh-soldier" end
  enemy_pods(f, from, victim, names, hive)
end

-- Fraktions-Brut (User, 2026-12-05: „Lass die Gegner ruhig spawnen … à la Space Bugs“, dann: „die Schiffe, die was
-- spawnen, sollen es auf meiner Seite spawnen“): Alle FACTION_BROOD.every Ticks landen Einheiten der Rasse direkt auf
-- dem Fundament des Gegners, in der Hälfte zum Fraktions-Schiff (mit Einschlag). Je lebendem Nest/Fabrik per_nest
-- Einheiten (höchstens wave), dazu was an Deck des Fraktions-Schiffs schon gespawnt ist. Nester zuerst zerstören
-- stoppt den Nachschub. Flak (Schrot-Türme) schießt einen Teil im Anflug ab.
local function brood(f, from, victim, def)
  local cfg = config.FACTION_BROOD
  local wave = cfg.wave + menace.wave_extra()
  local names = {}
  for _, u in pairs(from.surface.find_entities_filtered{type = "unit", force = from.force, limit = wave}) do
    names[#names + 1] = u.name
    u.destroy()
  end
  local nests = from.surface.count_entities_filtered{type = "unit-spawner", force = from.force}
  for _ = 1, math.min(wave - #names, nests * (cfg.per_nest + menace.brood_extra())) do
    local n = factions.brood_unit(def.faction, def.tier or 1)
    if n then names[#names + 1] = n end
  end
  if #names == 0 then return end
  -- per Kapsel auf die Seite zum Fraktions-Schiff (Rand, Late Game überall)
  enemy_pods(f, from, victim, names, from.force, "brood", def.faction)
end

local function end_fight(k, f, message)
  fights()[k] = nil
  emergency.on_end(f)
  -- Schusslinien gelten je Kampf
  local ids = {}
  for index in pairs(f.side or {}) do ids[#ids + 1] = index end  -- Indizes auch bei zerstörter Plattform
  if #ids == 2 then lanes.clear_pair(ids[1], ids[2]) end
  for _, pin in pairs(f.pins or {}) do
    if pin.valid then pin.destroy() end
  end
  for _, p in pairs{f.a, f.b} do
    -- Hive-Stationen: Abklingzeiten im nächsten Kampf neu versetzt
    if p.valid and config.is_ai(p.force) and storage.nh_fire then storage.nh_fire[p.index] = nil end
    if p.valid and not config.is_ai(p.force) then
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

-- Schutz eines KI-Hubs durch die Schilde seines Schiffs (0..1, scripts/shields.lua hub_cover; dazu aktive und
-- Höchstzahl). Verband/Station: nur die Generatoren des Schiffs bzw. der Kapsel, zu der der Hub gehört.
local raw_hub_cover
-- je Hub einmal je Tick (läuft bei jedem Treffer am Hub)
local hc_tick, hc = -1, {}
function combat.hub_cover(platform, hub)
  if hc_tick ~= game.tick then hc_tick, hc = game.tick, {} end
  local id = hub.unit_number
  local c = hc[id]
  if not c then
    c = {raw_hub_cover(platform, hub)}
    hc[id] = c
  end
  return c[1], c[2], c[3]
end
raw_hub_cover = function(platform, hub)
  local entry = ships.get(platform)
  for _, m in pairs(entry and entry.fleet and entry.fleet.members or {}) do
    -- Kern einer Station: alle Generatoren (Kern-Radius ist klein, die Schilde sitzen in den Armen)
    if m.hub == hub then
      if m.real and entry.fleet.station then return shields.hub_cover(hub) end
      return shields.hub_cover(hub, m.at, m.r)
    end
  end
  return shields.hub_cover(hub)
end

-- Hat das Schiff des KI-Hubs `hub` noch Geschütze (oder Nester)? Verband: nur im Quadrat seines Schiffs, Stationskern:
-- ganze Station. Je Hub 1 s zwischengespeichert (on_damaged läuft bei jedem Treffer).
function combat.hub_armed(platform, hub)
  storage.nh_hub_armed = storage.nh_hub_armed or {}
  local id = hub.unit_number
  local c = storage.nh_hub_armed[id]
  if c and game.tick < c.until_tick then return c.armed end
  local area
  local entry = ships.get(platform)
  for _, m in pairs(entry and entry.fleet and entry.fleet.members or {}) do
    if m.hub == hub and not (m.real and entry.fleet.station) then
      area = {{m.at.x - m.r, m.at.y - m.r}, {m.at.x + m.r, m.at.y + m.r}}
    end
  end
  local armed = hub.surface.count_entities_filtered{area = area, type = TURRET_TYPES, force = hub.force, limit = 1} > 0
  storage.nh_hub_armed[id] = {until_tick = game.tick + 60, armed = armed}
  return armed
end

-- Anteil des Schadens, den ein KI-Hub bei `cover` aktiven Schilden nimmt: 0 ab HUB_SHIELD_GATE, darunter linear bis 1.
-- Wehrlos (`armed` = false, keine Geschütze mehr, User 2026-12-08): keine Schildsperre, voller Schaden.
function combat.hub_damage_share(cover, armed)
  if armed == false then return 1 end
  local gate = config.HUB_SHIELD_GATE
  if cover >= gate then return 0 end
  return (gate - cover) / gate
end

-- Spieler-Hubs nehmen Schiffskampf-Schaden (User, 2026-12-04: „Leben ×5, dafür immer abschießbar“); eigene Schilde
-- fangen Treffer am Hub ab wie an jedem Gebäude. Fällt der Hub, ist das Schiff verloren.
-- Hive-Hubs nehmen Schaden: fällt der Hub, ist das Hive-Schiff besiegt (Wunsch des Users).
function combat.on_damaged(event)
  -- Schilde am Boden (scripts/shields.lua on_ground_damaged): nur auf angemeldeten Oberflächen
  local gs = storage.nh_gshield
  if gs then
    local e = event.entity
    if e and e.valid and gs[e.surface_index] then return shields.on_ground_damaged(event) end
  end
  -- Läuft bei jedem Schaden im ganzen Spiel: ohne laufenden Kampf gibt es hier nichts zu tun.
  local all = storage.fights
  if not all or next(all) == nil then return end
  local entity = event.entity
  if entity and entity.valid and entity.type ~= "space-platform-hub" and entity.name ~= "nh-fleet-hub" then
    shields.on_damaged(event, combat.in_fight)
    return
  end
  local hub = entity
  if not (hub and hub.valid) then return end
  local platform = hub.surface.platform
  if not platform then return end
  if config.is_ai(hub.force) then
    -- Hive-Hub (auch Zivilschiffe): erst ein Hive-Schild (Beschuss ohne Verursacher), dann Zähigkeit je Klasse. Bei 0 bleibt er mit 1
    -- stehen und das Schiff gilt als besiegt (combat.tick). Leben vor einem tödlichen Treffer: zuletzt gemerkt.
    storage.nh_hub_hp = storage.nh_hub_hp or {}
    local id = hub.unit_number
    local dmg = event.final_damage_amount
    local before = event.final_health > 0 and event.final_health + dmg or (storage.nh_hub_hp[id] or hub.max_health)
    -- Schadens-Forschung des Angreifers (Skript-Schaden hat sie schon über shields.direct_damage)
    if not (event.cause or storage.nh_direct) and event.force and event.force ~= hub.force then
      dmg = dmg * cbonus.mult(event.force, event.damage_type and event.damage_type.name)
    end
    -- Schilde schützen den Hub (User 2026-12-08): ab HUB_SHIELD_GATE (50 %) aktiver Generatoren des Schiffs unverwundbar
    -- (auch für Railgun/Skript-Schaden), darunter steigt der Schaden linear bis voll bei 0 % (25 % aktiv → 50 %)
    if event.force ~= hub.force then
      local cover = combat.hub_cover(platform, hub)
      if cover > 0 then
        if (storage.nh_hub_msg or 0) < game.tick then
          storage.nh_hub_msg = game.tick + 120
          hub.surface.create_entity{name = "nh-shield-hit", position = hub.position}
        end
        local share = combat.hub_damage_share(cover, combat.hub_armed(platform, hub))
        if share <= 0 then
          hub.health = math.min(hub.max_health, before)
          storage.nh_hub_hp[id] = hub.health
          return
        end
        dmg = dmg * share
      end
    end
    if not (event.cause or storage.nh_direct) and event.force and event.force ~= hub.force then
      dmg = shields.absorb_at(hub, dmg)
    end
    local after = before - dmg * config.HIVE_HUB_DAMAGE / combat.toughness(ships.get(platform))
      / (hub.force.name == config.FORCE and skills.hub_armor() or 1)
    if after <= 0 then
      after = 1
      if hub.name == "nh-fleet-hub" then
        -- Ersatz-Hub eines Verbands (scripts/fleet.lua): nur dieses Schiff fällt (fleet_tick)
        storage.nh_fleet_down = storage.nh_fleet_down or {}
        storage.nh_fleet_down[id] = true
      else
        storage.nh_hub_down = storage.nh_hub_down or {}
        storage.nh_hub_down[platform.index] = true
      end
    end
    hub.health = after
    storage.nh_hub_hp[id] = after
    return
  end
  -- Spieler-Hub: wie jedes andere Gebäude (Schilde fangen ab)
  shields.on_damaged(event, combat.in_fight)
end

-- Beute eines Schiffs (Generator-Beute, Hive-Kerne nach Klasse, Kreuzer: Chance auf Hive-Waffe)
local function ship_loot(kind, entry, other, player_won)
  local def = config.SHIPS[kind] or {}
  local loot = {}
  for _, item in pairs(def.loot or {}) do loot[#loot + 1] = item end
  local cores = not entry.station and config.CLASS_LOOT[def.size_class or def.class or ""]
  if cores then loot[#loot + 1] = {name = "nh-hive-core", count = cores} end
  if player_won and not entry.station and (config.CLASS_INDEX[def.size_class or def.class or ""] or 0) >= 5 and math.random() < config.HIVE_WEAPON_DROPS.cruiser then
    local w = config.random_hive_weapon()
    if w then loot[#loot + 1] = {name = w, count = 1, quality = config.hive_weapon_quality(progress.tier(other.force))} end
  end
  return loot
end

-- Verband (scripts/fleet.lua, User 2026-12-05): ein gefallener Hub erledigt nur sein Schiff – Gebäude im Umkreis
-- explodieren, Beute fliegt rüber. Erst wenn alle gefallen sind, meldet der echte Hub „besiegt“ (Sieg-Zweig unten).
-- Der echte Hub bleibt stehen (sonst verschwände die Plattform), wird aber unverwundbar.
local function fleet_tick(f, hive_side, other, entry)
  -- Radar/Fernsicht: weit entfernte Begleiter lagen auf Chunks, die beim Kartieren in fleet.spawn noch nicht erzeugt
  -- waren (User 2026-12-06: „rote Radar-Ansicht abgeschnitten, man sieht nicht alle Schiffe“) → im Kampf dreimal
  -- im Abstand von 5 s nachkartieren
  local fl = entry.fleet
  if (fl.charted or 0) < 3 and game.tick >= (fl.chart_at or 0) and other.force.valid then
    other.force.chart_all(hive_side.surface)
    fl.charted, fl.chart_at = (fl.charted or 0) + 1, game.tick + 300
  end
  local down = storage.nh_fleet_down or {}
  local hub_down = storage.nh_hub_down and storage.nh_hub_down[hive_side.index]
  local player_won = not config.is_ai(other.force)
  local fell = false
  for _, m in pairs(entry.fleet.members) do
    if not m.down then
      local dead = (m.real and hub_down) or (not m.real and (not (m.hub and m.hub.valid) or down[m.hub.unit_number]))
      if dead then
        m.down = game.tick
        fell = true
        if m.hub and m.hub.valid then down[m.hub.unit_number] = nil end
        if player_won and not m.pod and not m.scuttled then  -- Stations-Kapseln: Beute erst mit der ganzen Station
          lootfly.send(other.hub, ship_loot(m.kind, entry, other, true), nil, f.side and f.side[other.index])
        end
        -- Schiff zerlegen: Kettenexplosion vom Hub nach außen (scripts/ship-death.lua, User 2026-12-08), echter Hub bleibt
        death.area(hive_side.surface, hive_side.force, m.at, m.r, m.hub and m.hub.valid and m.hub.position or m.at)
        if m.real and hive_side.hub then hive_side.hub.destructible = false end
      end
    end
  end
  if not fell then return end
  local alive, total = 0, #entry.fleet.members
  for _, m in pairs(entry.fleet.members) do if not m.down then alive = alive + 1 end end
  if alive > 0 then
    -- Kampf geht weiter: der echte Hub zählt nicht mehr als „besiegt“
    if storage.nh_hub_down then storage.nh_hub_down[hive_side.index] = nil end
    for _, p in pairs(other.force.connected_players) do
      p.print({"nomad-hive.fleet-ship-down", hive_side.name, alive, total})
    end
  else
    storage.nh_hub_down = storage.nh_hub_down or {}
    storage.nh_hub_down[hive_side.index] = true
  end
end

-- Alle FIRE_TICKS: Angreifer suchen sich Gegner, Salven, Enterer, Sieg/Ende.
local function engage_all()
  for index, entry in pairs(ships.data()) do
    local hp = entry.platform
    if not (hp and hp.valid) then
      ships.data()[index] = nil
    elseif entry.attacker and location(hp) then
      for _, force in pairs(game.forces) do
        if ships.is_target_force(force) and not force.get_cease_fire(hp.force)
          and not (entry.only_force and entry.only_force ~= force.index)  -- Kopfgeldjäger: nur ihr Ziel
          and not (entry.spare and (entry.spare[force.name] or 0) > game.tick) then
          for _, p in pairs(force.get_space_platforms(hp.space_location)) do
            if p.valid and p.hub then combat.engage(hp, p, config.WARNING_TICKS) end
          end
        end
      end
      -- Hive-Schiffe greifen auch Zivilschiffe an (User 2026-12-05: „Hive-Schiffe greifen immer an“)
      local civil = hp.force.name == config.FORCE and game.forces[config.CIVIL_FORCE]
      if civil then
        for _, p in pairs(civil.get_space_platforms(hp.space_location)) do
          if p.valid and p.hub then combat.engage(hp, p, config.WARNING_TICKS) end
        end
      end
    end
  end
end

-- Verteilte Salven (combat.tick plant, on_tick feuert): storage.nh_vq[tick] = {{k, side}, …}
local function queue_volley(k, side, delay)
  storage.nh_vq = storage.nh_vq or {}
  local t = game.tick + math.max(0, delay)
  if delay <= 0 then
    local f = fights()[k]
    if f and f.a.valid and f.b.valid then
      if side == "a" then prof.timed("c:volley", volley, f, f.a, f.b) else prof.timed("c:volley", volley, f, f.b, f.a) end
    end
    return
  end
  local list = storage.nh_vq[t] or {}
  list[#list + 1] = {k = k, side = side}
  storage.nh_vq[t] = list
end

volley_tick = function(tick)
  local q = storage.nh_vq
  local list = q and q[tick]
  if not list then return end
  q[tick] = nil
  for _, v in pairs(list) do
    local f = fights()[v.k]
    if f and f.a.valid and f.b.valid and f.a.hub and f.b.hub then
      if v.side == "a" then prof.timed("c:volley", volley, f, f.a, f.b) else prof.timed("c:volley", volley, f, f.b, f.a) end
    end
  end
  if next(q) == nil then storage.nh_vq = nil end
end

function combat.tick()
  -- Angreifer greifen jedes feindliche Spielerschiff am selben Ort an.
  prof.timed("c:pursuit", pursuit.tick)
  prof.timed("c:engage", engage_all)

  -- Schilde aller Schiffe laden (immer, damit sie bereit sind), Kreise im Gefecht zeigen. Im Kampf ist das Nachladen
  -- der Spieler-Akkus begrenzt (shields.charge in_fight, config.SHIELD_FIGHT_CHARGE).
  local fighting = {}
  for _, f in pairs(fights()) do
    if f.a.valid then fighting[f.a.index] = true end
    if f.b.valid then fighting[f.b.index] = true end
  end
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) then
      for _, p in pairs(force.platforms) do
        prof.timed("c:charge", shields.charge, p, fighting[p.index])
        if not fighting[p.index] then prof.timed("c:shield-bars", shields.bars, p) end
      end
    end
  end
  prof.timed("c:ground-shields", shields.ground_tick)
  for _, f in pairs(fights()) do
    for _, p in pairs{f.a, f.b} do
      if p.valid then
        -- Hive-Schilde laden nur im Kampf (eigener Takt, ohne Akkus), die Spieler-Schilde oben immer.
        if config.is_ai(p.force) then
          local beh = role_behavior(p)
          prof.timed("c:charge-ai", shields.charge, p, true, beh and beh.shield_charge)
          prof.timed("c:zerg-heal", factions.zerg_heal, p)
        end
        prof.timed("c:shield-draw", shields.draw, p)
      end
    end
    prof.timed("c:alerts", combat.alerts, f)
  end

  for k, f in pairs(fights()) do
    local a, b = f.a, f.b
    if not (a.valid and b.valid and a.hub and b.hub) then
      end_fight(k, f, nil)
    elseif location(a) ~= f.location or location(b) ~= f.location then
      end_fight(k, f, "nomad-hive.fight-left")
      -- Verfolgung (scripts/pursuit.lua): die geflohene Seite bekommt evtl. den Angreifer hinterher
      if location(a) == f.location then pursuit.on_left(a, b, f.location)
      elseif location(b) == f.location then pursuit.on_left(b, a, f.location) end
    elseif game.tick >= f.starts_at then
      if not f.announced then announce(f) end
      -- Salven verteilt (Stottern in großen Kämpfen, User 2026-12-10): beide Seiten im selben Tick kosteten bei
      -- Dreadnought-Verbänden ~8 ms. Seite a feuert mit eigenem Versatz je Kampf, Seite b eine halbe Sekunde später.
      f.vofs = f.vofs or math.random(1, math.floor(config.FIRE_TICKS / 2) - 1)  -- nie im Tick von combat.tick
      local off = f.vofs
      queue_volley(k, "a", off)
      queue_volley(k, "b", off + math.floor(config.FIRE_TICKS / 2))

      for _, pair in pairs{{a, b}, {b, a}} do
        local hive_side, other = pair[1], pair[2]
        local entry = ships.get(hive_side)
        if entry and fights()[k] then
          -- Notprotokoll vor fleet_tick: schaltet es ein Schiff im Verband aus (Selbstzerstörung), zerlegt fleet_tick es
          -- im selben Takt und setzt nh_hub_down zurück, solange noch Begleiter kämpfen (sonst galt der ganze Verband
          -- als besiegt)
          local emg_ended = game.tick >= f.starts_at and not config.is_ai(other.force)
            and prof.timed("c:emergency", emergency.tick, k, f, hive_side, other, entry)
          if not emg_ended and entry.fleet then prof.timed("c:fleet", fleet_tick, f, hive_side, other, entry) end
          if emg_ended then
            -- Notprotokoll hat den Kampf beendet (Flucht, Lösegeld)
          elseif ships.expired(entry) then
            -- Zeit abgelaufen: Die Hive zieht auch mitten im Kampf ab (kein endloses Belagern).
            end_fight(k, f, "nomad-hive.fight-withdrew")
            ships.remove(hive_side)
          elseif storage.nh_hub_down and storage.nh_hub_down[hive_side.index] then
            storage.nh_hub_down[hive_side.index] = nil
            if hive_side.hub then (storage.nh_hub_hp or {})[hive_side.hub.unit_number] = nil end
            -- Sieger vom Skript gesteuert (Hive besiegt ein Zivilschiff oder umgekehrt): keine Beute, kein Wrack
            local player_won = not config.is_ai(other.force)
            -- Beute fliegt aus der Richtung des Gegners in den Hub (User: „wie bei Space Warfare“).
            local loot = {}
            for _, item in pairs(entry.loot or {}) do loot[#loot + 1] = item end
            -- Zivilschiffe tragen nur ihre Ladung (keine Hive-Kerne, keine Hive-Waffen)
            -- Verband: Beute kam schon je Schiff (fleet_tick)
            -- Selbstzerstört (Notprotokoll): keine Beute, kein Wrack
            if not (entry.civil or entry.bounty or entry.fleet or entry.scuttled) then
              for _, item in pairs(config.SHIPS[entry.kind].loot or {}) do loot[#loot + 1] = item end
              -- Hive-Kerne nach Klasse (Angreifer/Invasoren; Stationen haben eigene Beute)
              local cores = not entry.station and config.CLASS_LOOT[config.SHIPS[entry.kind].size_class or config.SHIPS[entry.kind].class or ""]
              if cores then loot[#loot + 1] = {name = "nh-hive-core", count = cores} end
              -- Kreuzer-Wrack: Chance auf eine Hive-Waffe (Fund, User 2026-12-04)
              if player_won and not entry.station and (config.CLASS_INDEX[config.SHIPS[entry.kind].class or ""] or 0) >= 5
                and math.random() < config.HIVE_WEAPON_DROPS.cruiser then
                local w = config.random_hive_weapon()
                if w then
                  loot[#loot + 1] = {name = w, count = 1,
                    quality = config.hive_weapon_quality(progress.tier(other.force))}
                end
              end
            end
            if player_won then lootfly.send(other.hub, loot, nil, f.side and f.side[other.index]) end
            if player_won and entry.wanderer then (storage.nh_wanderer or {}).killed = true end
            -- Wrack nur, wenn noch mehr als WRECK.min_standing der Gebäude stehen (User 2026-12-05)
            local intact = standing(f, hive_side)
            end_fight(k, f, config.loot_key(entry.trader and "nomad-hive.trader-fight-won"
              or entry.civil and "nomad-hive.civil-fight-won" or entry.bounty and "nomad-hive.bounty-fight-won"
              or "nomad-hive.fight-won"))
            -- Wrack zum Ausschlachten (scripts/wrecks.lua über combat.on_wreck, Händler/Zivile ausgenommen)
            if entry.trader or entry.civil or entry.bounty or not player_won or entry.scuttled
              or not (combat.on_wreck and combat.on_wreck(hive_side, other.force, intact)) then
              -- besiegt: explodiert (scripts/ship-death.lua), dann weg
              death.ship(hive_side)
            end
            if hive_side.force.name == config.FORCE and player_won then skills.on_defeat() end
            if combat.on_won then combat.on_won(other.force, entry, hive_side) end
          elseif entry.civil and not config.is_ai(other.force) and game.tick >= f.starts_at + config.FIRE_TICKS * 3
            and not armed(other) and not force_armed(other.force, f.location) then
            -- Angreifer ist wehrlos: das Zivilschiff flieht (plündert nicht)
            end_fight(k, f, "nomad-hive.civil-fled")
            ships.remove(hive_side)
          elseif not config.is_ai(other.force) and not entry.civil and game.tick >= f.starts_at + config.FIRE_TICKS * 3
            and not armed(other) and not force_armed(other.force, f.location) then
            -- Spielerschiff kann nicht mehr zurückschießen: plündern und abziehen statt es zu zerstören.
            plunder(k, f, hive_side, other, entry)
          else
            -- Fraktions-Schiff: Brut springt rüber (Einstellung Enterer gilt auch hier)
            if config.SHIPS[entry.kind].faction and not config.is_ai(other.force) and config.opt("boarding")
              and game.tick >= (f.next_brood or 0) then
              f.next_brood = game.tick + config.FACTION_BROOD.every
              brood(f, hive_side, other, config.SHIPS[entry.kind])
            end
            local def = config.SHIPS[entry.kind].boarding
            -- Enterer nur von der Hive (Zivilschiffe entern nicht; die Hive entert keine Zivilschiffe)
            if def and game.tick >= f.next_boarding and not config.is_ai(other.force)
              and hive_side.force.name == config.FORCE and config.opt("boarding") then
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
  if combat.after_tick then prof.timed("c:gui", combat.after_tick) end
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
  local entry0 = ships.get(enemy)
  if entry0 and entry0.fleet then
    -- Verband: Hub des ersten noch kämpfenden Schiffs, dazu „n/m Schiffe“
    local alive = 0
    for _, m in pairs(entry0.fleet.members) do
      if not m.down then
        alive = alive + 1
        if alive == 1 and m.hub and m.hub.valid then hub = m.hub end
      end
    end
    info.fleet = {alive, #entry0.fleet.members}
  end
  if hub and hub.valid then
    info.hub = hub.health / hub.max_health
    if config.is_ai(enemy.force) then
      local cover, _, peak = combat.hub_cover(enemy, hub)
      local share = combat.hub_damage_share(cover, combat.hub_armed(enemy, hub))
      if cover > 0 then  -- Anteil aktiver Schilde (0..1) und Anteil des Schadens, den der Hub nimmt
        info.hub_shielded = cover
        info.hub_share = share
      end
      -- Schwellen-Balken der Gefechtsleiste: Anteil aktiver Schilde gegen HUB_SHIELD_GATE, offen = Hub nimmt Schaden
      if (peak or 0) > 0 then info.gate = {cover = cover, open = share > 0} end
      info.emergency = emergency.status(f, hub)
    end
  end
  local entry = ships.get(enemy)
  -- Wie viel mehr der Hub aushält als ein normaler (Leben ×HUB_HP_MULT, Schaden ×HIVE_HUB_DAMAGE, Zähigkeit, Panzerung)
  info.toughness = config.HUB_HP_MULT / config.HIVE_HUB_DAMAGE * combat.toughness(entry)
    * (enemy.force.name == config.FORCE and skills.hub_armor() or 1)
  -- Zählungen über ganze Schiffe/Verbände (je ~0,3–0,6 ms) nur alle INFO_EVERY Ticks, sonst aus dem Zwischenspeicher
  -- (Leistung 2026-12-06: Gefechtsleiste rief das jede Sekunde je Gegner auf).
  f.info_cache = f.info_cache or {}
  local c = f.info_cache[enemy.index .. ":" .. own.index]
  if not c or game.tick >= c.until_tick then
    c = {until_tick = game.tick + INFO_EVERY,
      turrets = enemy.surface.count_entities_filtered{type = TURRETS, force = enemy.force},
      standing = standing(f, enemy),
      own_turrets = own.surface.count_entities_filtered{type = TURRETS, force = own.force}}
    f.info_cache[enemy.index .. ":" .. own.index] = c
  end
  info.turrets = c.turrets
  info.standing = c.standing
  info.wreck_ok = enemy.force.name == config.FORCE and not (entry and entry.trader) and config.opt("wrecks")
    and info.standing and info.standing > config.WRECK.min_standing or nil
  info.own_turrets = c.own_turrets
  local start = f.start_turrets and f.start_turrets[own.index] or info.own_turrets
  info.lost = math.max(0, start - info.own_turrets)
  if entry and entry.ends_at then info.withdraw = math.max(0, math.ceil((entry.ends_at - game.tick) / 60)) end
  local def = entry and config.SHIPS[entry.kind] and config.SHIPS[entry.kind].boarding
  if def then info.boarding = math.max(0, math.ceil((f.next_boarding - game.tick) / 60)) end
  local up, down = shields.gen_counts(enemy)
  if up + down > 0 then info.shields_up, info.shields_down = up, down end
  return info
end

-- Alle Kämpfe einer Plattform beenden (explodierendes Schiff schießt nicht weiter, scripts/ship-death.lua)
death.api.end_fights = function(platform)
  for k, f in pairs(fights()) do
    if f.a == platform or f.b == platform then end_fight(k, f, nil) end
  end
end

-- Notprotokoll (scripts/emergency.lua) braucht lokale Bausteine des Kampfs
emergency.api = {end_fight = end_fight, board = board, brood = brood, ship_loot = ship_loot, fights = fights,
  hub_cover = combat.hub_cover, hub_armed = combat.hub_armed, hub_damage_share = combat.hub_damage_share}

return combat
