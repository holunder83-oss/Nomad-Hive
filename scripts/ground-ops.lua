-- Bodeneinsätze (Einsatzzentrale Teil C, docs/plan-einsatzzentrale.md, User 2026-12-14: „So könnten Missionen gemacht
-- werden vor dem Schiff“): leichte Missionen nur am Boden des eigenen Planeten, ohne Wachstation, ohne Orbit-Phasen,
-- ohne Schiffe. Sie laufen im Missions-System mit (missions.TYPES "boden-…", ground = true; Platz mit site.ground_op und
-- site.origin = "ground"), nur Aufbau, Abwehr, Belohnung und Ende stehen hier. Arten:
--   lager      Außenlager: Geschütze, dann die Kaserne zerstören (schickt Wellen, solange sie steht)
--   absturz    Absturzstelle: Wachen vertreiben, Wrack halten, bergen
--   dorf       belagertes Dorf: Belagerungsposten zerstören, Gegenangriff abwehren (steht der Markt noch: Ruf)
--   gefangene  Gefangene: Wachen ausschalten, Zellen öffnen (Soldaten), Rückeroberung abwehren
-- Angebote je Force und Planet, solange dort eine Einsatzzentrale (Teil A, nh-command-center) der Force steht. Höchstens
-- ein laufender Einsatz je Planet. Verrät die Force der Hive nicht (ships.discovered), kein Racheschiff, kein Schwarm.
-- Der Ort wird beim Annehmen auf der Sternenkarte freigeschaltet (Fernsicht, Karte), nach dem Ende wieder gesperrt.
-- Geräumt wird er erst, wenn niemand mehr unten ist (ops.busy). Zahlen: config.GROUND_OPS.
-- storage.nh_ground_ops[force.index] = {id, done, planets = {[planet] = {offers = {…}, next_at}}}

local config = require("scripts.config")
local sites = require("scripts.hive-sites")
local missions = require("scripts.missions")
local ships = require("scripts.hive-ships")
local troops = require("scripts.hive-troops")
local progress = require("scripts.progress")
local reputation = require("scripts.reputation")
local lootfly = require("scripts.loot-fly")
local loottab = require("scripts.loot-tab")
local lootpool = require("scripts.loot-pool")

local ops = {}
ops.CENTER = "nh-command-center"
ops.KINDS = {"lager", "absturz", "dorf", "gefangene"}
ops.cc = nil        -- scripts/command-center.lua (Teil A), in control.lua gesetzt
ops.on_change = nil -- function(player): offene Fenster neu füllen (control.lua)

local C = config.GROUND_OPS

local function state(force)
  storage.nh_ground_ops = storage.nh_ground_ops or {}
  local s = storage.nh_ground_ops[force.index]
  if not s then
    s = {id = 0, done = 0, planets = {}}
    storage.nh_ground_ops[force.index] = s
  end
  return s
end

-- ===== Einsatzzentralen und Plätze =====

-- Zentralen der Force (ohne Teil A direkt gesucht; die Zahl je Force kennt die Engine, erst dann wird gesucht)
local function centers(force)
  if ops.cc and ops.cc.list then return ops.cc.list(force) end
  if not prototypes.entity[ops.CENTER] or force.get_entity_count(ops.CENTER) == 0 then return {} end
  local out = {}
  for _, planet in pairs(game.planets) do
    local s = planet.surface
    if s and s.valid then
      for _, e in pairs(s.find_entities_filtered{name = ops.CENTER, force = force}) do out[#out + 1] = e end
    end
  end
  return out
end

local function slots_of(planet)
  local out = {}
  for _, m in ipairs(config.SLOTS) do if sites.planet_of(m) == planet then out[#out + 1] = m end end
  return out
end

-- Planeten mit einer Zentrale der Force und Plätzen (sortiert)
function ops.planets(force)
  local seen, out = {}, {}
  for _, e in pairs(centers(force)) do
    local p = e.valid and e.surface.planet
    if p and not seen[p.name] then
      seen[p.name] = true
      if #slots_of(p.name) > 0 then out[#out + 1] = p.name end
    end
  end
  table.sort(out)
  return out
end

local function has_center(force, planet)
  for _, p in pairs(ops.planets(force)) do if p == planet then return true end end
  return false
end

-- Laufender Bodeneinsatz am Planeten: Platz, Site (sonst nil)
function ops.running(planet)
  for _, m in ipairs(slots_of(planet)) do
    local site = sites.get(m)
    if site and site.ground_op and not sites.finished(site) then return m, site end
  end
end

-- Freie Plätze für einen Bodeneinsatz. Einer bleibt für normale Missionen frei, außer dort läuft schon eine.
local function slots_for(planet)
  local free, normal = {}, false
  for _, m in pairs(sites.free_slots()) do if sites.planet_of(m) == planet then free[#free + 1] = m end end
  for _, m in ipairs(slots_of(planet)) do
    local site = sites.get(m)
    if (site and not site.ground_op and site.role == "mission" and not sites.finished(site))
      or (storage.nh_intel_reserved and storage.nh_intel_reserved[m]) then normal = true end
  end
  if #free == 0 or (#free == 1 and not normal) then return {} end
  return free
end

-- ===== Angebote =====

-- Belohnung am Ende (beim Angebot gewürfelt, im Fenster sichtbar): Munition, Soldaten, Waren aus dem Beute-Pool, Kerne.
local function roll_reward(force, kind, tier, size)
  local R = C.reward
  local f = R.size[size] or 1
  local out = {}
  local ammo = "firearm-magazine"
  local r = force.recipes["piercing-rounds-magazine"]
  if r and r.enabled then ammo = "piercing-rounds-magazine" end
  out[#out + 1] = {name = ammo, count = math.floor((R.ammo[1] + R.ammo[2] * tier) * f + 0.5)}
  if kind ~= "gefangene" then  -- dort sind die Befreiten die Beute
    out[#out + 1] = {name = "nh-ally-soldier", count = math.floor((R.soldiers[1] + R.soldiers[2] * tier) * f + 0.5)}
  end
  -- Beute-Pool mit Wert-Grenze (früh keine Raketensilos) und Mindestwert (kein Schrott wie 10 Steine, keine Fässer):
  -- Gebäude in kleiner Stückzahl (billige bis 20), alles andere so viel, dass es 50–100 % der Grenze wert ist (höchstens ein Stapel).
  -- Früh (starter_tier) meist die Start-Ware des Beute-Pools (Maschinen, Bohrer, Stahl, Schaltkreise …).
  local budget = R.budget * (1 + tier) ^ R.budget_exp
  local seen = {[ammo] = true, ["firearm-magazine"] = true}
  for roll = 1, R.rolls[size] or 1 do  -- der erste Wurf ist immer ein Gebäude
    for try = 1, 60 do
      local early = tier <= R.starter_tier
      local item
      if (early and math.random() < R.starter_share) or try > 30 then
        local list = config.LOOT_POOL.starter
        item = prototypes.item[list[math.random(#list)]]
        if item and not lootpool.allowed(item) then item = nil end  -- Einstellungen „Beute: …“
      else
        item = lootpool.pick(force)
        if early and item and not item.place_result and lootpool.building_share() > 0 then item = nil end  -- früh keine Asteroiden-Brocken u. Ä.
      end
      local v = item and lootpool.value(item.name) or math.huge
      if item and (roll > 1 or item.place_result or lootpool.building_share() <= 0) and not seen[item.name] and not lootpool.is_barrel(item)
        and v >= R.min_value and v <= budget then
        seen[item.name] = true
        local n = item.place_result and math.max(lootpool.count(item), math.min(20, math.floor(budget * 0.3 / v)))
          or math.floor(budget * (0.5 + math.random() * 0.5) / v)
        n = math.max(1, math.min(n, math.floor(budget / v), item.stack_size))
        local q = config.loot_quality(tier)
        if config.opt("loot-quality") == "progress" and math.random() >= R.quality then q = nil end
        out[#out + 1] = {name = item.name, count = lootpool.scale(n), quality = q}
        break
      end
    end
  end
  out[#out + 1] = {name = "nh-hive-core", count = (R.cores[size] or 1) + math.floor(tier / R.core_tier)}
  return out
end

local function roll_offer(force, planet, p)
  local s = state(force)
  local pool = {}
  for _, k in ipairs(ops.KINDS) do
    local there = false
    for _, o in pairs(p.offers) do if o.kind == k then there = true end end
    if not there then pool[#pool + 1] = k end
  end
  if #pool == 0 then return end
  local kind = pool[math.random(#pool)]
  local tier = progress.tier(force)
  local size = (s.done > 0 and math.random() < C.big_share) and 2 or 1  -- der erste Einsatz ist immer leicht
  s.id = s.id + 1
  p.offers[#p.offers + 1] = {id = s.id, kind = kind, type = "boden-" .. kind, planet = planet, tier = tier, size = size,
    reward = roll_reward(force, kind, tier, size),
    until_tick = game.tick + config.ticks(math.random(C.offer_time[1], C.offer_time[2]) * 3600)}
end

-- Angebote nachfüllen: beim ersten Mal alle, danach einzeln alle C.refill Minuten; abgelaufene fallen weg
local function refresh(force, planet)
  local s = state(force)
  local p = s.planets[planet]
  if not p then
    p = {offers = {}}
    s.planets[planet] = p
    for _ = 1, C.offers do roll_offer(force, planet, p) end
    p.next_at = game.tick + config.ticks(C.refill * 3600)
  end
  for i = #p.offers, 1, -1 do
    if game.tick >= p.offers[i].until_tick then table.remove(p.offers, i) end
  end
  if #p.offers < C.offers and (#p.offers == 0 or game.tick >= p.next_at) then
    roll_offer(force, planet, p)
    p.next_at = game.tick + config.ticks(C.refill * 3600)
  end
  return p
end

-- Angebote der Force an einem Planeten: {{id, kind, type, planet, tier, size, reward, until_tick}, …}
function ops.offers(force, planet)
  if not (force and force.valid and ships.is_target_force(force) and planet) then return {} end
  if not config.opt("missions") or not has_center(force, planet) then return {} end
  return refresh(force, planet).offers
end

-- Test: Angebot mit fester Art/Stufe/Größe vorn einreihen (dann annehmen mit i = 1)
function ops.test_offer(force, planet, kind, tier, size)
  local p = refresh(force, planet)
  local s = state(force)
  s.id = s.id + 1
  table.insert(p.offers, 1, {id = s.id, kind = kind, type = "boden-" .. kind, planet = planet, tier = tier or 0,
    size = size or 1, reward = roll_reward(force, kind, tier or 0, size or 1), until_tick = game.tick + 216000})
  return p.offers[1]
end

-- ===== Gelände und Aufbau =====

local function wet(surface, x, y)
  local t = surface.get_tile(x, y)
  return not t.valid or t.collides_with("water_tile")
end

local function generate(surface, at, chunks)
  surface.request_to_generate_chunks(at, chunks)
  surface.force_generate_chunk_requests()
end

-- Wasser-Anteil um `at` (grobes Raster)
local function wet_share(surface, at, r)
  local n, w = 0, 0
  for x = -r, r, 4 do
    for y = -r, r, 4 do
      if x * x + y * y <= r * r then
        n = n + 1
        if wet(surface, at.x + x, at.y + y) then w = w + 1 end
      end
    end
  end
  return w / math.max(1, n)
end

-- Wasser-Anteil auf dem Weg von `a` nach `b`
local function wet_path(surface, a, b)
  local w = 0
  for i = 0, 24 do
    if wet(surface, a.x + (b.x - a.x) * i / 24, a.y + (b.y - a.y) * i / 24) then w = w + 1 end
  end
  return w / 25
end

-- Einsatzstelle und Landezone auf festem Boden suchen (ein paar Würfe, sonst die beste). Gibt Mitte und Landezone.
local function find_spot(surface)
  local best, bs
  for _ = 1, C.tries do
    local a, d = math.random() * 2 * math.pi, math.random(C.distance[1], C.distance[2])
    local at = {x = math.floor(math.cos(a) * d), y = math.floor(math.sin(a) * d)}
    generate(surface, at, 4)
    local base = wet_share(surface, at, 40) * 2
    local dir0 = math.random(8)
    for k = 1, 8 do
      local b = (dir0 + k) / 8 * 2 * math.pi
      local c = {x = math.floor(at.x + math.cos(b) * C.landing), y = math.floor(at.y + math.sin(b) * C.landing)}
      local score = base + wet_share(surface, c, 16) * 2 + wet_path(surface, at, c) * 3
      if not bs or score < bs then best, bs = {at = at, landing = c}, score end
    end
    if bs < 0.05 then break end
  end
  return best.at, best.landing
end

-- Belagerungsposten des Dorfs: zwei Stellen außer Schussweite der Häuser auf der Seite der Landezone
local function siege_posts(at, landing)
  local a0, out = math.atan2(landing.y - at.y, landing.x - at.x), {}
  for i, off in ipairs{-0.5, 0.5} do out[i] = {x = at.x + math.cos(a0 + off) * 42, y = at.y + math.sin(a0 + off) * 42} end
  return out
end

-- Wasser/Lava/Ozean zuschütten: Mitte, Weg, Landezone und Posten begehbar machen (nur Felder, die nicht tragen)
local function pave(surface, at, landing, posts)
  if not prototypes.tile["foundation"] then return 0 end
  local tiles, seen = {}, {}
  local function add(x, y)
    x, y = math.floor(x), math.floor(y)
    local key = x .. "," .. y
    if seen[key] then return end
    seen[key] = true
    if wet(surface, x, y) then tiles[#tiles + 1] = {name = "foundation", position = {x, y}} end
  end
  local function disc(c, r)
    for x = -r, r do for y = -r, r do if x * x + y * y <= r * r then add(c.x + x, c.y + y) end end end
  end
  disc(at, 24)
  disc(landing, 14)
  for _, p in pairs(posts) do
    disc(p, 11)
    for i = 0, 4 do disc({x = at.x + (p.x - at.x) * i / 4, y = at.y + (p.y - at.y) * i / 4}, 5) end
  end
  local n = math.ceil(C.landing / 4)
  for i = 1, n do
    disc({x = at.x + (landing.x - at.x) * i / n, y = at.y + (landing.y - at.y) * i / n}, 5)
  end
  if #tiles > 0 then surface.set_tiles(tiles, true, false, true, false) end
  return #tiles
end

-- Bäume, Felsen und Klippen im Umkreis weg
local function clear(surface, at, r)
  for _, e in pairs(surface.find_entities_filtered{position = at, radius = r, type = {"tree", "simple-entity", "cliff"}}) do
    if e.valid then e.destroy() end
  end
end

-- Klippen auf dem Weg von der Landezone weg: sonst laufen die Truppen weite Umwege (Vulkanus, Fulgora)
local function open_path(surface, at, landing)
  for i = 0, 12 do
    local c = {x = landing.x + (at.x - landing.x) * i / 12, y = landing.y + (at.y - landing.y) * i / 12}
    for _, e in pairs(surface.find_entities_filtered{position = c, radius = 12, type = "cliff"}) do
      if e.valid then e.destroy() end
    end
  end
end

local function place(surface, name, pos, force, r)
  local p = surface.find_non_colliding_position(name, pos, r or 16, 0.5)
  return p and surface.create_entity{name = name, position = p, force = force}
end

-- Kleine Anlage des Generators (role "find-<art>", tools/shipgen/findgen.py) bei `at`. `skip[name]` lässt weg;
-- Kisten sind neutral (plündern erlaubt). Gibt die Gebäude zurück ({} ohne Entwurf).
local function layout(surface, role, at, force, skip)
  local name = config.pick_design("role", role)
  local def = name and config.SHIPS[name]
  if not def then return {} end
  config.unpack(def)
  local out = {}
  for _, p in pairs(def.entities or {}) do
    local n = p.name
    if not prototypes.entity[n] and p.alt then n = p.alt end
    local proto = prototypes.entity[n]
    if proto and not (skip and skip[n]) then
      local pos = {at.x + (p.u or 0), at.y + (p.v or 0)}
      if surface.can_place_entity{name = n, position = pos, force = force, build_check_type = defines.build_check_type.script} then
        local ok, e = pcall(surface.create_entity, {name = n, position = pos, direction = p.direction,
          force = proto.type == "container" and "neutral" or force, raise_built = false})
        if ok and e then out[#out + 1] = e end
      end
    end
  end
  return out
end

-- Zahl nach Stufe, Größe und Art: {Grundwert, je Stufe}
local function scaled(v, site)
  local f = (C.size[site.ground.size] or 1) * (C.kind[site.ground.kind] or 1)
  return math.max(1, math.floor((v[1] + v[2] * (site.tier or 0)) * f + 0.5))
end

-- Einheit der Hive (Assimilierte eingeschlossen); C.unit_shift Stufen schwächer als bei normalen Missionen
local function unit(surface, site, pos, i)
  return troops.spawn(surface, pos, math.max(0, (site.tier or 0) - C.unit_shift), i % 3 == 0 and "drone" or "soldier", 12)
end

local function guns(surface, site, at, n, radius, a0)
  local ammo = (site.tier or 0) >= C.piercing_from and "piercing-rounds-magazine" or "firearm-magazine"
  for i = 1, n do
    local a = (a0 or 0) + i / n * 2 * math.pi
    local g = place(surface, "gun-turret", {x = at.x + math.cos(a) * radius, y = at.y + math.sin(a) * radius},
      config.FORCE, 10)
    if g then g.insert{name = ammo, count = 50} end
  end
end

local function guards(surface, site, at, n, radius)
  for i = 1, n do
    local a = math.random() * 2 * math.pi
    unit(surface, site, {x = at.x + math.cos(a) * radius, y = at.y + math.sin(a) * radius}, i)
  end
end

-- Kaserne: schickt Wellen per Skript (ops.defend); von selbst bildet sie nichts aus – sonst kämen ab mittlerem
-- Fortschritt beliebig viele schwere Einheiten nach.
local function barracks(surface, at)
  local b = place(surface, "nh-barracks", at, config.FORCE, 14)
  if b then b.disabled_by_script = true end
  return b
end

local BUILD = {}

function BUILD.lager(surface, site, at)
  barracks(surface, at)
  layout(surface, "find-camp", at, config.FORCE)
  guns(surface, site, at, scaled(C.guns, site), 13, math.random() * 6)
  guards(surface, site, at, scaled(C.guards, site), 9)
end

function BUILD.absturz(surface, site, at)
  layout(surface, "find-crash", at, "neutral")
  for _ = 1, 3 do
    pcall(surface.create_entity, {name = "crash-site-fire-flame", force = "neutral",
      position = {at.x + math.random(-6, 6), at.y + math.random(-6, 6)}})
  end
  guns(surface, site, at, scaled(C.guns, site), 16, math.random() * 6)
  guards(surface, site, at, scaled(C.guards, site), 12)
end

-- Dorf (Zivil) in der Mitte, davor zwei Belagerungsposten (siege_posts)
function BUILD.dorf(surface, site, at)
  local civil = game.forces[config.CIVIL_FORCE] or game.forces.neutral
  for _, e in pairs(layout(surface, "find-village", at, civil)) do
    if e.valid then
      e.destructible = false  -- bis zum Gegenangriff (ops.defend)
      if e.name == "market" then site.ground.market = e end
    end
  end
  local g, u = scaled(C.guns, site), scaled(C.guards, site)
  for i, p in ipairs(siege_posts(at, site.landing_patch)) do
    clear(surface, p, 12)
    guns(surface, site, p, i == 1 and math.ceil(g / 2) or math.floor(g / 2), 4, math.random() * 6)
    guards(surface, site, p, i == 1 and math.ceil(u / 2) or math.floor(u / 2), 6)
  end
end

function BUILD.gefangene(surface, site, at)
  barracks(surface, {x = at.x, y = at.y - 7})
  layout(surface, "find-camp", at, config.FORCE, {radar = true})
  guns(surface, site, at, scaled(C.guns, site), 13, math.random() * 6)
  guards(surface, site, at, scaled(C.guards, site), 9)
end

local function build(site)
  local surface = site.surface
  local at, landing = find_spot(surface)
  site.base_at, site.landing_patch = at, landing
  site.no_land = C.radius  -- Umkreis, in dem die Ziele zählen (missions count_in_base)
  site.ground.paved = pave(surface, at, landing, site.ground.kind == "dorf" and siege_posts(at, landing) or {})
  -- wilde Beißer-Nester stören den Einsatz nicht
  for _, c in pairs{at, landing} do
    for _, e in pairs(surface.find_entities_filtered{position = c, radius = C.clear_biters, force = "enemy"}) do
      if e.valid then e.destroy() end
    end
  end
  clear(surface, at, 30)
  open_path(surface, at, landing)
  BUILD[site.ground.kind](surface, site, at)
  site.base_built = true
end

-- ===== Annehmen =====

-- Angebot `i` annehmen. Gibt den Platz zurück oder nil und einen Grund ("off", "no-center", "none", "running",
-- "no-slot", "later").
function ops.accept(force, planet, i)
  if not config.opt("missions") then return nil, "off" end
  if not (force and force.valid and ships.is_target_force(force) and has_center(force, planet)) then return nil, "no-center" end
  local p = refresh(force, planet)
  local offer = p.offers[i or 0]
  if not offer then return nil, "none" end
  if ops.running(planet) then return nil, "running" end
  local free = slots_for(planet)
  if #free == 0 then return nil, "no-slot" end
  -- ein Platz ohne alte Oberfläche; stehen überall noch welche, wird eine gelöscht (gleich nochmal versuchen)
  local clean = {}
  for _, m in ipairs(free) do
    local pl = game.planets[sites.location(m)]
    if pl and not pl.surface then clean[#clean + 1] = m end
  end
  local slot = #clean > 0 and clean[math.random(#clean)] or free[1]
  local site, why = sites.open_ground(slot, offer.tier)
  if not site then return nil, why end
  site.ground = {force = force.name, kind = offer.kind, size = offer.size, reward = offer.reward, planet = planet,
    last = game.tick}
  build(site)
  -- Sternenkarte: freischalten, damit Karte und Fernsicht den Ort zeigen (auch ohne Schiff); vor missions.start,
  -- sonst fehlt die Karten-Marke des Tresors. Nach dem Ende sperrt hive-sites try_lock ihn wieder.
  force.unlock_space_location(sites.location(slot))
  missions.start(slot, site, offer.type)
  sites.chart_landing(force, slot)
  pcall(force.add_chart_tag, site.surface, {position = site.landing_patch, text = "LZ",
    icon = {type = "virtual", name = "signal-map-marker"}})
  table.remove(p.offers, i)
  config.tell(force, {"nomad-hive.ground-op-opened", missions.title(site), config.loc_name(sites.location(slot)),
    string.format("[gps=%d,%d,%s]", site.landing_patch.x, site.landing_patch.y, site.surface.name)})
  force.play_sound{path = "utility/new_objective"}
  return slot
end

-- ===== Abwehr (hive-sites defend, alle 5 s im Gefecht, sonst alle 15 s) =====

local TROOP = {"unit", "character", "car", "spider-vehicle"}

-- Offenes Halten-Ziel der aktuellen Phase (sonst nil)
local function hold_of(site)
  local m = site.mission
  local phase = m and not m.done and missions.phases(m)[m.phase]
  for i, obj in ipairs(phase or {}) do
    if obj.k == "hold" and not (m.state[m.phase] and m.state[m.phase][i] and m.state[m.phase][i].done) then return obj end
  end
end

-- Wellen: aus der Kaserne, solange sie steht; beim Halten vom Rand (abgewandt von der Landezone).
function ops.defend(parent, site)
  local g, s, at = site.ground, site.surface, site.base_at
  local target, best
  for _, f in pairs(game.forces) do
    if ships.is_target_force(f) then
      for _, e in pairs(s.find_entities_filtered{position = at, radius = C.watch, force = f, type = TROOP, limit = 100}) do
        local d = (e.position.x - at.x) ^ 2 + (e.position.y - at.y) ^ 2
        if not best or d < best then target, best = e, d end
      end
    end
  end
  site.alerted = target ~= nil or nil
  if not target then return end
  local W = C.wave
  g.wave_at = g.wave_at or (game.tick + W.first)
  local hold = hold_of(site)
  if hold and not g.holding then
    g.holding = true
    g.wave_at = game.tick + W.first
    if g.kind == "dorf" then  -- jetzt geht es um das Dorf
      for _, e in pairs(s.find_entities_filtered{position = at, radius = 40, force = config.CIVIL_FORCE}) do e.destructible = true end
    end
  elseif not hold then
    g.holding = nil
  end
  if game.tick < g.wave_at then return end
  g.wave_at = game.tick + W.every
  local from
  if hold then
    local c = site.landing_patch
    for _ = 1, 8 do  -- möglichst auf festem Boden
      local a = math.atan2(at.y - c.y, at.x - c.x) + (math.random() - 0.5) * math.pi
      from = {x = at.x + math.cos(a) * W.edge, y = at.y + math.sin(a) * W.edge}
      if not wet(s, from.x, from.y) then break end
    end
  else
    local b = s.find_entities_filtered{name = "nh-barracks", force = config.FORCE, position = at, radius = C.radius, limit = 1}[1]
    if not b then return end
    from = b.position
  end
  local n = math.min(scaled(W.units, site), C.max_units - s.count_entities_filtered{type = "unit", force = config.FORCE})
  for i = 1, n do
    local u = unit(s, site, from, i)
    if u and u.commandable then
      local to = (hold and g.kind == "dorf" and i % 2 == 0) and at or target.position
      u.commandable.set_command{type = defines.command.attack_area, destination = to, radius = 20,
        distraction = defines.distraction.by_anything}
    end
  end
end

-- ===== Beute und Ende =====

local function force_of(site)
  return site.ground and game.forces[site.ground.force] or game.forces.player
end

-- Beute direkt ins Beute-Lager der Force (es gibt vielleicht noch kein Schiff, auf das sie warten könnte): mit einer
-- Figur vor Ort sichtbar zu ihr, sonst gleich ins Lager. Lager abgeschaltet: zur Figur der Force, sonst vor die Zentrale.
function ops.deliver(site, list)
  local force = force_of(site)
  local items = lootfly.normalize(list, force)
  if #items == 0 then return end
  local s = site.surface
  if s and s.valid then
    local ch = s.find_entities_filtered{type = "character", force = force, limit = 1}[1]
    if ch then
      lootfly.send(ch, items, site.base_at)
      return "character"
    end
  end
  local rest = {scaled = true}
  for _, it in ipairs(items) do
    if loottab.takes(it.name) then loottab.add(force, it.name, it.count, it.quality) else rest[#rest + 1] = it end
  end
  if #rest == 0 then return "tab" end
  for _, player in pairs(force.connected_players) do
    if player.character and player.character.valid then
      lootfly.send(player.character, rest)
      return "character"
    end
  end
  local c = centers(force)[1]
  for _, it in ipairs(rest) do
    if c and c.valid then c.surface.spill_item_stack{position = c.position, stack = it, enable_looted = true, allow_belts = false} end
  end
  return "ground"
end

-- Bodenbeute beim Löschen der Oberfläche (hive-sites delete_site_surface). Auch Leichen gefallener Spieler und Kisten
-- der Force: Zum beendeten Einsatz fliegt keine Kapsel mehr, die Ausrüstung wäre sonst verloren.
function ops.salvage(site, surface)
  local force = force_of(site)
  local list, n = {scaled = true}, 0
  local function add(name, count, quality)
    list[#list + 1] = {name = name, count = count, quality = quality}
    n = n + count
  end
  local function empty(inv)
    for i = 1, inv and #inv or 0 do
      local st = inv[i]
      if st.valid_for_read then
        for _, q in pairs(st.grid and st.grid.equipment or {}) do
          local take = prototypes.equipment[q.name] and prototypes.equipment[q.name].take_result
          if take then add(take.name, 1, q.quality.name) end
        end
        add(st.name, st.count, st.quality.name)
      end
    end
    if inv then inv.clear() end
  end
  for _, e in pairs(surface.find_entities_filtered{type = "character-corpse"}) do
    empty(e.get_inventory(defines.inventory.character_corpse))
  end
  for _, e in pairs(surface.find_entities_filtered{type = {"container", "logistic-container"}, force = force}) do
    empty(e.get_inventory(defines.inventory.chest))
  end
  if n > 0 then
    ops.deliver(site, list)
    config.tell(force, {"nomad-hive.ground-op-salvage", n})
  end
  n = lootfly.salvage(surface, nil, nil, function(f) return f == force end)
  if n > 0 then config.tell(force, {"nomad-hive.ground-op-salvage", n}) end
end

-- Wrack geborgen / Zellen offen (missions check, seize): Inhalt gleich ins Beute-Lager
function ops.on_seized(parent, site, obj, o)
  local v = o.vault
  if not (v and v.valid) then return end
  local items = {}
  for _, it in pairs(v.get_inventory(defines.inventory.chest).get_contents()) do
    items[#items + 1] = {name = it.name, count = it.count, quality = it.quality}
  end
  local pos, s = v.position, v.surface
  v.destroy()
  s.create_entity{name = "medium-explosion", position = pos}
  ops.deliver(site, items)
  config.tell(force_of(site), {"nomad-hive.ground-op-seized-" .. site.ground.kind, items[1] and items[1].count or 0})
end

-- Alle Phasen geschafft (missions finish)
function ops.finish(parent, site)
  local m, g = site.mission, site.ground
  local force = force_of(site)
  m.done = game.tick
  site.destroyed = true
  site.free_at = game.tick + config.ticks(C.cooldown)
  site.lock_pending = true
  site.wipe = true  -- geräumt, sobald niemand mehr unten ist (ops.busy)
  local list = {}
  for _, it in pairs(g.reward or {}) do list[#list + 1] = {name = it.name, count = it.count, quality = it.quality} end
  ops.deliver(site, list)
  config.tell(force, {"nomad-hive.ground-op-complete", missions.title(site)})
  force.play_sound{path = "utility/game_won"}
  if g.kind == "dorf" then
    if g.market and g.market.valid then
      reputation.add(force, C.village_rep)
      config.tell(force, {"nomad-hive.ground-op-village-saved"})
    else
      config.tell(force, {"nomad-hive.ground-op-village-lost"})
    end
  end
  local s = state(force)
  s.done = s.done + 1
  local p = s.planets[g.planet]
  if p then p.next_at = game.tick end  -- gleich ein neues Angebot
  storage.nh_mission_log = storage.nh_mission_log or {}
  table.insert(storage.nh_mission_log, 1, {type = m.type, ground = true, parent = parent, done = game.tick,
    took = game.tick - (m.started or game.tick), loot = list})
  while #storage.nh_mission_log > 12 do table.remove(storage.nh_mission_log) end
end

-- Ist noch jemand von einer Spieler-Force da? Figuren, eigene Truppen, besetzte oder anfliegende Kapseln (Teil A/B).
-- people_only: Truppen draußen zählen nicht.
function ops.busy(site, people_only)
  local s = site.surface
  if not (s and s.valid) then return false end
  for _, player in pairs(game.players) do if player.physical_surface == s then return true end end
  for _, f in pairs(game.forces) do
    if ships.is_target_force(f) and s.count_entities_filtered{force = f,
      type = people_only and "character" or {"character", "unit"}, limit = 1} > 0 then return true end
  end
  for _, p in pairs(storage.nh_ground_pods or {}) do
    if p.entity.valid and p.entity.surface == s and (#(p.inside or {}) > 0 or #(p.riders or {}) > 0) then return true end
  end
  for _, rec in pairs(storage.nh_drop_pods or {}) do
    local f = rec.surface and rec.surface.valid and rec.surface == s and rec.ctx and rec.ctx.force
    if type(f) == "string" then f = game.forces[f] end
    if f and ships.is_target_force(f) then return true end
  end
  return false
end

-- Forces zusammengelegt: laufende Einsätze gehören jetzt der neuen Force, ihre Plätze bleiben für sie offen
function ops.on_forces_merged(event)
  if storage.nh_ground_ops then storage.nh_ground_ops[event.source_index] = nil end
  for _, parent in ipairs(config.SLOTS) do
    local site = sites.get(parent)
    if site and site.ground and site.ground.force == event.source_name then
      site.ground.force = event.destination.name
      if site.surface and site.surface.valid then event.destination.unlock_space_location(sites.location(parent)) end
    end
  end
end

-- Alle 5 s (control.lua): Angebote pflegen, verlassene Einsätze ablaufen lassen.
function ops.tick()
  for _, parent in ipairs(config.SLOTS) do
    local site = sites.get(parent)
    if site and site.ground_op and site.ground and not sites.finished(site) then
      local g = site.ground
      if ops.busy(site) then
        g.last, g.visited = game.tick, true
      elseif game.tick - g.last >= config.ticks((g.visited and C.expire.visited or C.expire.unvisited) * 3600) then
        sites.abort(parent, force_of(site), {expired = true})
      end
    end
  end
  if not config.opt("missions") then return end
  for _, f in pairs(game.forces) do
    if ships.is_target_force(f) then
      for _, planet in pairs(ops.planets(f)) do
        refresh(f, planet)
        local s = state(f)
        if not s.told then
          s.told = true
          config.tell(f, {"nomad-hive.ground-op-first"})
        end
      end
    end
  end
end

-- Tests/Remote: Stand eines Platzes bzw. aller Bodeneinsätze ({[platz] = …})
function ops.status(parent)
  local out = {}
  for _, m in ipairs(config.SLOTS) do
    local site = sites.get(m)
    if site and site.ground_op and (not parent or parent == m) then
      local g = site.ground or {}
      local s = site.surface and site.surface.valid and site.surface
      out[m] = {kind = g.kind, size = g.size, tier = site.tier, force = g.force, done = site.mission and site.mission.done,
        aborted = site.mission and site.mission.aborted, phase = site.mission and site.mission.phase,
        surface = s and s.name, base_at = site.base_at, landing = site.landing_patch, busy = ops.busy(site),
        visited = g.visited, paved = g.paved, foes = s and s.count_entities_filtered{force = config.FORCE} or 0,
        village = g.market and g.market.valid or nil, progress = missions.status(site)}
    end
  end
  if parent then return out[parent] end
  return out
end

-- ===== Fenster =====

local C_DIM = {r = 0.70, g = 0.70, b = 0.70}
local C_HEAD = {r = 1.00, g = 0.85, b = 0.55}
local C_OK = {r = 0.45, g = 0.90, b = 0.45}
local C_WARN = {r = 1.00, g = 0.75, b = 0.30}
ops.COLOR = {0.6, 0.95, 0.55}  -- Herkunfts-Schild „Bodeneinsatz“ (windows.lua)

local function label(parent, caption, color, font, width)
  local l = parent.add{type = "label", caption = caption}
  if color then l.style.font_color = color end
  if font then l.style.font = font end
  if width then
    l.style.single_line = false
    l.style.maximal_width = width
  end
  return l
end

local function row_of(parent, gap)
  local r = parent.add{type = "flow", direction = "horizontal"}
  r.style.vertical_align = "center"
  r.style.horizontal_spacing = gap or 8
  return r
end

local function filler(parent)
  parent.add{type = "empty-widget"}.style.horizontally_stretchable = true
end

local function loot_icons(parent, list, caption)
  local row = row_of(parent, 2)
  label(row, caption, C_OK)
  for _, it in pairs(list or {}) do
    local proto = prototypes.item[it.name]
    if proto then
      local q = it.quality and prototypes.quality[it.quality]
      local b = row.add{type = "sprite-button", sprite = "item/" .. it.name, number = it.count, style = "transparent_slot",
        tooltip = q and {"", proto.localised_name, " (", q.localised_name, ") × ", tostring(it.count)}
          or {"", proto.localised_name, " × ", tostring(it.count)}}
      if q then b.quality = q end
    end
  end
end

-- Laufender Einsatz: Name, Phase, Ziele, Ansehen (Klick: windows.lua)/Abbrechen
local function running_rows(flow, parent, site)
  local st = missions.status(site)
  local top = row_of(flow)
  label(top, missions.title(site), C_HEAD, "default-bold")
  label(top, {"", config.loc_name(sites.location(parent)), "  ·  ", {"nomad-hive.win-phase-of", math.min(st.phase, st.count), st.count}}, C_DIM)
  filler(top)
  if site.surface and site.surface.valid and site.landing_patch then
    top.add{type = "button", caption = {"nomad-hive.ground-op-view"}, tooltip = {"nomad-hive.ground-op-view-tooltip"},
      tags = {nh = "win_view", surface = site.surface.index, x = site.landing_patch.x, y = site.landing_patch.y}}
  end
  top.add{type = "button", caption = {"nomad-hive.slot-bar-abort"}, tooltip = {"nomad-hive.ground-op-abort-tooltip"},
    style = "red_button", tags = {nh = "ground_abort", parent = parent}}
  local ph = st.phases[st.phase]
  if ph then
    label(flow, {"", {"nomad-hive-mphase." .. ph.key}, ": ", {"nomad-hive-mphase-text." .. ph.key}}, C_WARN, nil, 520)
    for _, o in ipairs(ph.objectives) do
      local n = ""
      if o.k == "kill" then n = ((o.total or 0) - (o.left or 0)) .. " / " .. (o.total or 0)
      elseif o.need then n = math.floor(100 * (o.have or 0) / math.max(1, o.need)) .. " %" end
      label(flow, {"", "• ", {"nomad-hive-mobj." .. o.k .. "-" .. (o.label or "")}, "  ", n}, o.done and C_OK or nil)
    end
  end
end

local function offer_rows(flow, offer, busy)
  local f = flow.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  f.style.horizontally_stretchable = true
  local top = row_of(f)
  local icon = missions.TYPES[offer.type].icon
  if helpers.is_valid_sprite_path(icon) then top.add{type = "sprite", sprite = icon} end
  label(top, {"nomad-hive-mission." .. offer.type}, C_HEAD, "default-bold")
  label(top, {"nomad-hive.ground-op-size-" .. offer.size}, offer.size > 1 and C_WARN or C_OK)
  label(top, {"nomad-hive.win-mission-tier", offer.tier}, C_DIM)
  filler(top)
  top.add{type = "button", style = "green_button", caption = {"nomad-hive.ground-op-accept"}, enabled = not busy,
    tooltip = busy and {"nomad-hive.ground-op-fail-running"} or {"nomad-hive.ground-op-accept-tooltip"},
    tags = {nh = "ground_accept", planet = offer.planet, id = offer.id}}
  label(f, {"nomad-hive-mission-text." .. offer.type}, C_DIM, nil, 520)
  loot_icons(f, offer.reward, {"nomad-hive.win-mission-reward"})
  label(f, {"nomad-hive.ground-op-expires", math.max(1, math.ceil((offer.until_tick - game.tick) / 3600))}, C_DIM)
end

local function panel(flow, force, planet)
  local parent, site = ops.running(planet)
  if parent then running_rows(flow, parent, site) end
  local offers = ops.offers(force, planet)
  if #offers == 0 then
    label(flow, {config.opt("missions") and "nomad-hive.ground-op-none" or "nomad-hive.ground-op-fail-off"}, C_DIM, nil, 520)
  end
  for _, o in ipairs(offers) do offer_rows(flow, o, parent ~= nil) end
end

-- Abschnitt im Fenster der Einsatzzentrale (cc.sections, Teil A)
function ops.section(player, entity, flow)
  if not (entity and entity.valid) then return end
  local planet = entity.surface.planet and entity.surface.planet.name
  if not planet or #slots_of(planet) == 0 then return end
  local body = flow.add{type = "flow", direction = "vertical"}
  body.style.vertical_spacing = 4
  label(body, {"nomad-hive.ground-op-head"}, nil, "default-bold")
  panel(body, player.force, planet)
end

-- Reiter „Einsätze“ im Hive-Fenster (windows.lua): alle Planeten mit Zentrale
function ops.fill_window(player, flow)
  local planets = ops.planets(player.force)
  for _, planet in ipairs(planets) do
    if #planets > 1 then label(flow, config.loc_name(planet), nil, "default-bold") end
    panel(flow, player.force, planet)
  end
end

-- Abbrechen mit zwei Klicks wie bei den Missionen (slot-bar.lua), aber ohne die Drohung mit dem Racheschiff
local CONFIRM = 5 * 60
local function abort_click(player, parent)
  local s = state(player.force)
  s.confirm = s.confirm or {}
  local c = s.confirm[player.index]
  if not (c and c.parent == parent and c.tick > game.tick) then
    s.confirm[player.index] = {parent = parent, tick = game.tick + CONFIRM}
    player.print({"nomad-hive.ground-op-abort-confirm"})
    return
  end
  s.confirm[player.index] = nil
  local site = sites.get(parent)
  local r = site and site.ground_op and sites.abort(parent, player.force) or "none"
  if r ~= "ok" then player.print({"nomad-hive.slot-abort-fail-" .. r}) end
end

-- Klick auf „Annehmen“ / „Abbrechen“ / „Truppen aufgeben“ (control.lua). true = gehörte hierher.
function ops.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and (tags.nh == "ground_accept" or tags.nh == "ground_clear" or tags.nh == "ground_abort")) then return false end
  local player = game.get_player(event.player_index)
  if not player then return true end
  if tags.nh == "ground_clear" then
    sites.clear_ground(tags.parent, player.force)
  elseif tags.nh == "ground_abort" then
    abort_click(player, tags.parent)
  else
    local idx = 0
    for i, o in ipairs(ops.offers(player.force, tags.planet)) do if o.id == tags.id then idx = i end end
    local parent, why = ops.accept(player.force, tags.planet, idx)
    if not parent then player.print({"nomad-hive.ground-op-fail-" .. why}) end
  end
  if ops.on_change then ops.on_change(player) end
  if ops.cc and ops.cc.refresh then
    for _, e in pairs(centers(player.force)) do if e.valid then ops.cc.refresh(e) end end
  end
  return true
end

sites.ground = ops
missions.ground = ops

return ops
