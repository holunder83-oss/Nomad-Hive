-- Schilde (Wunsch des Users): Schild-Akkus bilden den Schiffsakku (laden nur aus Ueberschuss). Jede Sekunde
-- verteilt das Skript dessen Energie gleichmaessig auf alle Schildgeneratoren des Schiffs (eigener Speicher je
-- Generator, Obergrenze per Forschung). Ein Generator schuetzt einen Kreis; Treffer im Schiffskampf zahlt der
-- Generator mit dem meisten Speicher, der das Ziel abdeckt. Ist sein Speicher leer, faellt dieser Schild aus,
-- bis er wieder SHIELD_RESTART voll ist. Enterer (Treffer mit Verursacher) gehen am Schild vorbei.

local config = require("scripts.config")
local skills = require("scripts.hive-skills")

local shields = {}

local BATTERIES = {"nh-shield-battery", "nh-shield-capacitor"}

local function data()
  storage.shield_gens = storage.shield_gens or {}      -- unit_number -> {entity, buf, failed}
  storage.shield_surfaces = storage.shield_surfaces or {} -- surface_index -> {until_tick, ids}
  return storage.shield_gens
end

-- Schild-Statistik je Schiff für die „Schildladung“-Übersicht (gleitende Mittel über ~10 s):
-- charge = Laden der Schild-Akkus aus dem Überschuss, feed = an die Generatoren, hits = von Treffern verbraucht.
local function stats(surface)
  storage.nh_shield_stats = storage.nh_shield_stats or {}
  local s = storage.nh_shield_stats[surface.index]
  if not s then
    s = {charge = 0, feed = 0, hits = 0, hit_acc = 0, last = nil}
    storage.nh_shield_stats[surface.index] = s
  end
  return s
end
local function smooth(old, new) return old * 0.9 + new * 0.1 end

local function levels(force, prefix, max)
  local n = 0
  for i = 1, max or 3 do
    local t = force.technologies[prefix .. i]
    if t and t.researched then n = i end
  end
  return n
end

-- Die Hive forscht nicht, sie entwickelt sich (scripts/hive-skills.lua).
function shields.capacity(force)
  if force.name == config.FORCE then return config.SHIELD_CAP * skills.shield_cap_mult() end
  return config.SHIELD_CAP * (1 + 0.25 * levels(force, "nh-shield-capacity-"))
end

function shields.radius(force)
  if force.name == config.FORCE then return config.SHIELD_RADIUS + skills.shield_radius_add() end
  return config.SHIELD_RADIUS + 2 * levels(force, "nh-shield-radius-")
end

-- Qualität (User, 2026-12-03: „alle neuen Gebäude sollen mit Qualität interagieren“): je Stufe +30 % Speicher
-- (config.QUALITY_BONUS, wie im Grundspiel) und +1 Feld Radius; legendär (Stufe 5) = ×2,5 Speicher, +5 Felder.
local function qlevel(e) return (e and e.valid and e.quality and e.quality.level) or 0 end
-- Hive-Schildkern (Fund, prototypes/hive-weapons.lua): doppelter Speicher, +4 Felder, lädt sich selbst
-- (HIVE_CORE_REGEN, auch ohne Akkus) und hält mehr Überlast aus (CORE_OVERLOAD statt SHIELD_OVERLOAD.limit).
shields.GEN_NAMES = {"nh-shield-generator", "nh-hive-shield"}
local CORE = "nh-hive-shield"
local CORE_CAP, CORE_RADIUS, CORE_REGEN, CORE_OVERLOAD = 2, 4, 1000000, 0.9
local function cap_of(e)
  return shields.capacity(e.force) * (1 + config.QUALITY_BONUS * qlevel(e)) * (e.name == CORE and CORE_CAP or 1)
end
function shields.gen_capacity(g)
  return cap_of(g.entity)
end
function shields.gen_radius(g)
  return shields.radius(g.entity.force) + qlevel(g.entity) + (g.entity.name == CORE and CORE_RADIUS or 0)
end
-- Zahl der Schildgeneratoren auf der Fläche (aus dem 10-s-Zwischenspeicher von generators()).
local function gen_count(surface)
  local cache = storage.shield_surfaces and storage.shield_surfaces[surface.index]
  return cache and #cache.ids or 1
end

-- Stufen „Schildverbund“: Forschung (Spieler) bzw. Hive-Entwicklung (Hive).
function shields.grid_level(force)
  if force.name == config.FORCE then return skills.grid_level() end
  return levels(force, "nh-shield-grid-")
end

function shields.overload_limit(g)
  local o = config.SHIELD_OVERLOAD
  local lv = shields.grid_level(g.entity.force)
  local ref, floor = o.ref + o.grid_ref * lv, math.min(1, o.min_factor + o.grid_min * lv)
  local share = math.max(floor, math.min(1, ref / math.max(1, gen_count(g.entity.surface))))
  local limit = (g.entity.name == CORE and CORE_OVERLOAD or o.limit) * share
  -- Qualität (User 2026-12-06: „mehr als nur Leben“): je Stufe +10 % Überlast-Grenze
  limit = limit * (1 + o.quality_limit * qlevel(g.entity))
  if g.entity.force.name == config.FORCE then limit = limit + skills.overload_add() end
  return math.min(0.95, limit)
end

-- Generatoren einer Flaeche (alle 10 s neu gesucht, Speicher bleibt pro Generator erhalten).
local function generators(surface)
  local gens = data()
  local cache = storage.shield_surfaces[surface.index]
  if not cache or game.tick >= cache.until_tick then
    cache = {until_tick = game.tick + 600, ids = {}}
    for _, e in pairs(surface.find_entities_filtered{name = shields.GEN_NAMES}) do
      local id = e.unit_number
      -- Hive-Schilde starten voll (sie haben keine Akkus, die vorher laden).
      gens[id] = gens[id] or {entity = e, failed = false,
        buf = config.is_ai(e.force) and cap_of(e) or 0}
      cache.ids[#cache.ids + 1] = id
    end
    storage.shield_surfaces[surface.index] = cache
  end
  local list = {}
  for _, id in pairs(cache.ids) do
    local g = gens[id]
    if g and g.entity.valid then list[#list + 1] = g else gens[id] = nil end
  end
  return list
end

-- Ausgefallener Schild startet wieder: genug Ladung und keine Überlast mehr.
local function try_restart(g, cap)
  if g.failed and g.buf >= cap * config.SHIELD_RESTART and (g.down_until or 0) <= game.tick then
    g.failed = false
    g.down_until = nil
    -- Bugfix (User, 2026-12-05: „wenn Hive-Schilde mal kaputt gehen, fangen sie danach keine Kugeln mehr ab“): Hitze
    -- vom Leerschießen blieb stehen → der neu gestartete Schild überlastete beim ersten Treffer gleich wieder.
    g.heat = 0
  end
end

-- Überlast abkühlen (je Aufruf von shields.charge = 1 s).
local function cool(g, cap)
  if g.heat and g.heat > 0 then g.heat = math.max(0, g.heat - cap * config.SHIELD_OVERLOAD.cool) end
end

-- Betriebsbereit: Generator hat Strom fuer seinen Eigenbedarf.
local function powered(g)
  return g.entity.energy > 0
end

-- Aktive Schildgeneratoren einer Force auf der Fläche (nicht ausgefallen, Strom, Ladung). Der Hive-Hub ist erst
-- angreifbar, wenn das 0 ist (User, 2026-12-03: „sonst ist es zu einfach“).
function shields.active_count(surface, force)
  local n = 0
  for _, g in pairs(generators(surface)) do
    if g.entity.force == force and not g.failed and g.buf > 0 and powered(g) then n = n + 1 end
  end
  return n
end

-- Schutz des Hubs `hub` durch seine Schilde (User 2026-12-08: „100 % aktiv = Hub unverwundbar, 80 % aktiv = 20 %
-- Schaden“): Anteil aktiver Generatoren (0..1) an der höchsten je gezählten Zahl des Schiffs – zerstörte zählen als
-- aus. Verband/Station: nur Generatoren im Quadrat ±r um `at` (das Schiff des Hubs). Gibt Anteil, aktiv, Bezug zurück.
function shields.hub_cover(hub, at, r)
  local force = hub.force
  local total, active = 0, 0
  for _, g in pairs(generators(hub.surface)) do
    local e = g.entity
    if e.force == force then
      local p = e.position
      if not at or (math.abs(p.x - at.x) <= r and math.abs(p.y - at.y) <= r) then
        total = total + 1
        if not g.failed and g.buf > 0 and powered(g) then active = active + 1 end
      end
    end
  end
  storage.nh_hub_gens = storage.nh_hub_gens or {}
  local id = hub.unit_number
  local peak = math.max(storage.nh_hub_gens[id] or 0, total)
  storage.nh_hub_gens[id] = peak
  if peak == 0 then return 0, 0, 0 end
  return active / peak, active, peak
end

-- Notladung (Notprotokoll, scripts/emergency.lua): Generatoren von `force` (in `area`, sonst alle auf der Fläche) starten
-- sofort neu und laden auf `share` ihres Speichers (mindestens). Gibt die Zahl zurück.
function shields.emergency_charge(surface, force, area, share)
  local n = 0
  for _, g in pairs(generators(surface)) do
    local e = g.entity
    local p = e.position
    if e.force == force and (not area or (p.x >= area[1][1] and p.x <= area[2][1] and p.y >= area[1][2] and p.y <= area[2][2])) then
      g.failed = false
      g.down_until = nil
      g.heat = 0
      g.buf = math.max(g.buf, shields.gen_capacity(g) * share)
      n = n + 1
    end
  end
  return n
end

-- Energie-Schnittstellen (Editor-/Cheat-Strom, User 2026-12-07: „Akkus auch von der Energie-Schnittstelle laden“):
-- Factorio lädt Akkus nur aus dem Überschuss echter Kraftwerke, nie aus einer Schnittstelle. Hängt eine erzeugende
-- Schnittstelle im selben Stromnetz, lädt das Skript die Schild-Akkus mit ihrer Laderate (je Aufruf = 1 s).
local CHARGE_RATE = {["nh-shield-battery"] = 2000000, ["nh-shield-capacitor"] = 10000000}
local function feed_from_interfaces(surface, batteries)
  if #batteries == 0 then return end
  local nets = {}
  for _, e in pairs(surface.find_entities_filtered{type = "electric-energy-interface"}) do
    -- Echte Kraftwerke als Schnittstelle (z. B. Hive-Kraftkern, primary-output) laden Akkus schon selbst.
    local prio = e.prototype.electric_energy_source_prototype.usage_priority
    if e.power_production > 0 and e.electric_network_id and prio ~= "primary-output" and prio ~= "secondary-output" then
      nets[e.electric_network_id] = true
    end
  end
  if not next(nets) then return end
  local secs = config.FIRE_TICKS / 60
  for _, b in pairs(batteries) do
    if b.electric_network_id and nets[b.electric_network_id] then
      local room = b.electric_buffer_size - b.energy
      if room > 0 then b.energy = b.energy + math.min(room, (CHARGE_RATE[b.name] or 0) * secs) end
    end
  end
end

-- Nutzbarer Speicher eines Schild-Akkus: Hive nur HIVE_SHIELD_STORE der Größe (sonst hielt ein Kreuzer ~500 000 Schaden).
local function bat_max(b)
  local m = b.electric_buffer_size
  if config.is_ai(b.force) then m = m * config.HIVE_SHIELD_STORE end
  return m
end

-- Schild-Akkus der Hive (nur im Kampf aufgerufen): beim ersten Mal / nach einer Pause voll (zwischen Kämpfen lädt sie
-- das Stromnetz), im Kampf höchstens HIVE_SHIELD_CHARGE[name] × Schildregeneration je Sekunde mehr als nach der letzten
-- Verteilung (st.bat) – das Laden aus dem Stromnetz wird so gedeckelt.
local function hive_batteries(surface, batteries)
  local st = stats(surface)
  st.bat = st.bat or {}
  local fresh = game.tick - (st.bat_tick or -1e9) > 5 * 60
  st.bat_tick = game.tick
  local secs = config.FIRE_TICKS / 60
  local mult = skills.shield_regen_mult()
  for _, b in pairs(batteries) do
    local cap = bat_max(b)
    local last = not fresh and st.bat[b.unit_number]
    if not last then
      b.energy = cap
    else
      local allowed = math.min(cap, last + (config.HIVE_SHIELD_CHARGE[b.name] or 0) * mult * secs)
      if b.energy > allowed then b.energy = allowed end
    end
  end
end

-- Jede Sekunde: Schiffsakku gleichmaessig auf die Generatoren verteilen.
function shields.charge(platform)
  if not (platform.valid and platform.surface) then return end
  local surface = platform.surface
  local gens = generators(surface)
  if #gens == 0 then return end
  local ai = config.is_ai(platform.force)
  local batteries = surface.find_entities_filtered{name = BATTERIES, force = platform.force}
  if ai and #batteries == 0 then
    -- Hive-Schiffe ohne Schild-Akkus (Zivilschiffe, kleine Entwürfe): laden ohne Akkus, solange der Generator Strom hat –
    -- fällt das Kraftwerk, fallen auch die Schilde.
    for _, g in pairs(gens) do
      local cap = shields.gen_capacity(g)
      if powered(g) then g.buf = math.min(cap, g.buf + config.HIVE_SHIELD_REGEN * skills.shield_regen_mult() * config.FIRE_TICKS / 60) end
      cool(g, cap)
      try_restart(g, cap)
    end
    return
  end
  -- Schildkerne laden sich selbst (vor der Akku-Verteilung)
  for _, g in pairs(gens) do
    if g.entity.name == CORE and powered(g) then
      g.buf = math.min(shields.gen_capacity(g), g.buf + CORE_REGEN * config.FIRE_TICKS / 60)
    end
  end
  -- Hive mit Schild-Akkus (User 2026-12-09: „Schildtreffer leeren den Schildstromspeicher, bis er verbraucht ist“):
  -- wie beim Spieler zahlen die Generatoren aus den Akkus; die Akkus starten voll und laden nur config.HIVE_SHIELD_CHARGE
  -- je Sekunde nach (das Stromnetz der Hive lud sie vorher mit ~25 MW, und die Generatoren luden ganz ohne Akku).
  if ai then hive_batteries(surface, batteries) else feed_from_interfaces(surface, batteries) end
  local available = 0
  for _, b in pairs(batteries) do available = available + b.energy end
  -- Messen (je Aufruf = 1 s): was seit dem letzten Mal in die Akkus kam, was Treffer verbraucht haben.
  local st = stats(surface)
  local dt = math.max(1, (game.tick - (st.tick or game.tick - config.FIRE_TICKS)) / 60)
  if st.last then st.charge = smooth(st.charge, math.max(0, available - st.last) / dt) end
  st.hits = smooth(st.hits, st.hit_acc / dt)
  st.hit_acc = 0
  st.tick = game.tick
  -- Faire Aufteilung: jeder bekommt hoechstens available / Anzahl der Bedurftigen.
  local needy = {}
  for _, g in pairs(gens) do
    if powered(g) and g.buf < shields.gen_capacity(g) then needy[#needy + 1] = g end
  end
  local given = 0
  while #needy > 0 and available - given > 1 do
    local share = (available - given) / #needy
    local still = {}
    for _, g in pairs(needy) do
      local add = math.min(share, shields.gen_capacity(g) - g.buf)
      g.buf = g.buf + add
      given = given + add
      if g.buf < shields.gen_capacity(g) - 1 then still[#still + 1] = g end
    end
    if #still == #needy then break end
    needy = still
  end
  -- Gegebene Energie anteilig aus den Akkus nehmen.
  if given > 0 and available > 0 then
    local f = given / available
    for _, b in pairs(batteries) do b.energy = b.energy * (1 - f) end
  end
  st.feed = smooth(st.feed, given / dt)
  st.last = available - given
  if ai then
    st.bat = st.bat or {}
    for _, b in pairs(batteries) do st.bat[b.unit_number] = b.energy end
  end
  -- Verlauf für die Schild-Netz-Übersicht (1 Wert je Sekunde, höchstens 1 h).
  st.hist = st.hist or {}
  st.hist[#st.hist + 1] = {c = st.charge, u = st.feed + st.hits, s = available - given}
  if #st.hist > 3600 then table.remove(st.hist, 1) end
  for _, g in pairs(gens) do
    local cap = shields.gen_capacity(g)
    cool(g, cap)
    try_restart(g, cap)
    if g.buf > cap then g.buf = cap end
  end
end

-- Generator mit dem meisten Speicher, der `position` abdeckt (aktiv, mit Strom).
local function cover(surface, force, position)
  local best
  for _, g in pairs(generators(surface)) do
    if not g.failed and g.buf > 0 and powered(g) and g.entity.force == force then
      local r = shields.gen_radius(g)
      local p = g.entity.position
      local dx, dy = p.x - position.x, p.y - position.y
      if dx * dx + dy * dy <= r * r and (not best or g.buf > best.buf) then best = g end
    end
  end
  return best
end

-- Schildbrecher (config.SHIELD_BREAK): Schadensart eines Kampf-Geschosses aus seinem Namen, Faktor je Art.
local function proj_type(name)
  if name:find("plasma") then return "nh-plasma" end
  if name:find("tesla") then return "electric" end
  if name:find("laser") or name:find("pulse") then return "laser" end
  if name:find("thermal") or name:find("flame") then return "fire" end
end
function shields.break_mult(dtype)
  return dtype and config.SHIELD_BREAK[dtype] or 1
end

-- `amount` Schaden am Ort abfangen; gibt den Rest zurueck.
-- `mult`: Schildkosten je Schadenspunkt × mult (Plasma = Schildbrecher).
local function overcharged(g) return (g.over_until or 0) > game.tick end
shields.overcharged = overcharged

-- Einschlag-Bild auf der Blase (Funke + Welle). Mit `delay` erst, wenn das Geschoss ankommt (User, 2026-12-05: „die
-- Anzeige kommt 2–3 s zu spät“ – der Schild zahlte beim Abschuss, das Geschoss war da noch unterwegs).
local function hit_fx(surface, g, at)
  if not (surface.valid and g.entity.valid) then return end
  surface.create_entity{name = "nh-shield-hit", position = at}
  -- Treffer-Welle (höchstens eine je Generator alle 6 Ticks, sonst bei Streufeuer zu viele)
  if (g.ripple_at or 0) <= game.tick then
    g.ripple_at = game.tick + 6
    local c = shields.tint_of(g)
    rendering.draw_animation{animation = "nh-shield-ripple", surface = surface, target = at,
      animation_frame = 0, animation_speed = 0.5, time_to_live = 24, sprite_width = 3.5, sprite_height = 3.5,
      render_layer = "air-object", tint = {r = c.r * 1.6, g = c.g * 1.6, b = c.b * 1.6, a = 0.7}}
  end
end

local function queue_fx(surface, g, at, delay)
  if delay <= 0 then return hit_fx(surface, g, at) end
  storage.nh_shield_fx = storage.nh_shield_fx or {}
  local t = game.tick + delay
  local list = storage.nh_shield_fx[t] or {}
  list[#list + 1] = {surface = surface, id = g.entity.unit_number, at = at}
  storage.nh_shield_fx[t] = list
end

-- Jeden Tick (control.lua): fällige Einschlag-Bilder.
function shields.fx_tick(tick)
  local q = storage.nh_shield_fx
  local list = q and q[tick]
  if not list then return end
  q[tick] = nil
  local gens = data()
  for _, x in pairs(list) do
    local g = gens[x.id]
    if g and g.entity.valid then hit_fx(x.surface, g, x.at) end
  end
end

local function take_on(surface, force, g, position, amount, mult, fx_at, fx_delay)
  local over = overcharged(g)
  local cost = config.SHIELD_JOULES * (mult or 1) * (over and config.SHIELD_OVERCHARGE.cost or 1)
  local absorb = math.min(amount, g.buf / cost)
  g.buf = g.buf - absorb * cost
  if not over then g.heat = (g.heat or 0) + absorb * cost end
  local st = stats(surface)
  st.hit_acc = st.hit_acc + absorb * config.SHIELD_JOULES
  queue_fx(surface, g, fx_at or position, fx_delay or 0)
  if g.buf < config.SHIELD_JOULES then
    g.buf = 0
    g.failed = true
    shields.collapse(surface, g.entity, force)
    if force.name == config.FORCE then
      if shields.on_hive_fail then shields.on_hive_fail(surface, g.entity.position) end
    else
      shields.flash(surface, g.entity.position, {"nomad-hive.shield-failed-short"}, {force})
    end
  elseif not over and (g.heat or 0) > shields.gen_capacity(g) * shields.overload_limit(g) then
    shields.overload(surface, g, force)
  end
  return amount - absorb
end

local function take(surface, force, position, amount, mult, fx_at, fx_delay)
  local g = cover(surface, force, position)
  if not g then return amount end
  return take_on(surface, force, g, position, amount, mult, fx_at, fx_delay)
end

-- Schildblase (User, 2026-12-03: „irgendwie blocken die Schilde die Kugeln nicht“): Vorher flog jedes Geschoss bis ans
-- Gebäude und der Schaden wurde danach zurückgebucht – man sah keinen Schild. Jetzt prüft combat beim Abschuss, ob das
-- Ziel unter einer Blase liegt, die den Treffer noch tragen kann. Dann zahlt der Schild sofort und das Geschoss endet
-- am Rand der Blase (Einschlag und Schild-Blitz dort). Gibt den Punkt am Rand zurück, sonst nil.
local DAMAGE
local function projectile_damage(name)
  if DAMAGE == nil then
    local md = prototypes.mod_data and prototypes.mod_data["nh-proj-damage"]
    DAMAGE = md and md.data or {}
  end
  return DAMAGE[name]
end

-- `share`: Anteil des Schadens, den der Schild zahlt (Streukugeln/Fehlschüsse ohne festes Ziel hätten oft nichts
-- getroffen, config.SHIELD_LOOSE_SHARE).
function shields.intercept(surface, attacker, from, to, projectile, share, speed)
  local platform = surface.platform
  if not (platform and platform.force ~= attacker) then return nil end
  local force = platform.force
  local amount = projectile_damage(projectile)
  if not amount then return nil end
  amount = amount * (share or 1)
  local to_p = {x = to.x or to[1], y = to.y or to[2]}
  local mult = shields.break_mult(proj_type(projectile))
  -- Bugfix (User, 2026-12-05: „Schüsse fliegen durchs Schild, sobald es einmal down war“): vorher zählte nur der
  -- Schild über dem ZIELPUNKT. Lag der daneben (Streuung, Linienschüsse, die weiterfliegen, Lücken nach einem
  -- Ausfall), flog das Geschoss durch alle Blasen bis ans Gebäude. Jetzt: die erste aktive Blase, die die Flugbahn
  -- from → to kreuzt, fängt es ab. Reicht ihr Speicher nicht, fängt sie es trotzdem und bricht dabei zusammen.
  local fx, fy = from.x or from[1], from.y or from[2]
  local dx, dy = to_p.x - fx, to_p.y - fy
  local len = math.sqrt(dx * dx + dy * dy)
  if len < 0.01 then return nil end
  dx, dy = dx / len, dy / len
  local g, t
  for _, cand in pairs(generators(surface)) do
    if cand.entity.force == force and not cand.failed and cand.buf > 0 and powered(cand) then
      local c, r = cand.entity.position, shields.gen_radius(cand)
      local ox, oy = fx - c.x, fy - c.y
      local b = ox * dx + oy * dy
      local cc = ox * ox + oy * oy - r * r
      local disc = b * b - cc
      if disc >= 0 then
        local enter = cc <= 0 and 0 or (-b - math.sqrt(disc))
        if enter >= 0 and enter <= len and (not t or enter < t) then g, t = cand, enter end
      end
    end
  end
  if not g then return nil end
  local edge = {x = fx + dx * t, y = fy + dy * t}
  take_on(surface, force, g, edge, amount, mult, edge, math.floor(t / math.max(0.05, speed or 1)))
  -- Kurzer Lichtblitz auf der Blase, für beide Seiten sichtbar
  local hive = force.name == config.FORCE
  return edge
end

-- Skript-Schaden (Railgun, Moerser) vorher vom Schild abziehen lassen.
function shields.absorb_at(entity, amount, dtype)
  if not entity.surface.platform then return amount end
  return take(entity.surface, entity.force, entity.position, amount, shields.break_mult(dtype))
end

-- Schaden direkt zufuegen, ohne dass on_damaged ihn noch einmal abfaengt.
function shields.direct_damage(entity, amount, force, kind)
  if amount <= 0 then return end
  storage.nh_direct = true
  entity.damage(amount, force, kind)
  storage.nh_direct = nil
end

-- Treffer der Geschosse abfangen (ohne Verursacher, von feindlicher Force, Schiff im Kampf).
function shields.on_damaged(event, in_fight)
  if event.cause or storage.nh_direct then return end
  local entity = event.entity
  if not (entity and entity.valid and event.force and event.force ~= entity.force) then return end
  local platform = entity.surface.platform
  if not (platform and in_fight(platform)) then return end
  local amount = event.final_damage_amount
  local mult = shields.break_mult(event.damage_type and event.damage_type.name)
  if event.final_health <= 0 then
    -- Tödlicher Treffer (vorher ging er ganz am Schild vorbei): Die Lebenspunkte vor dem Treffer kennt man nicht
    -- (der Schaden wird nicht gekappt). Fängt der Schild den ganzen Treffer, überlebt das Gebäude mit höchstens
    -- so viel Leben, wie der Treffer hatte (≥ dem Leben davor); reicht der Schild nicht, zahlt er nichts.
    local g = cover(entity.surface, entity.force, entity.position)
    if not (g and g.buf >= amount * config.SHIELD_JOULES * mult) then return end
    take(entity.surface, entity.force, entity.position, amount, mult)
    entity.health = math.min(entity.max_health, amount)
    return
  end
  local rest = take(entity.surface, entity.force, entity.position, amount, mult)
  local restored = amount - rest
  if restored > 0 then entity.health = entity.health + restored end
end

-- Zustand fuer das Kampf-Fenster: Schiffsakku (J), Speicher aller Generatoren, aktive/ausgefallene.
-- Einzelne Generatoren für die Schild-Anzeige: Speicher, Obergrenze, ausgefallen, Strom, Position.
-- Nur zählen (Gefechtsleiste): bereit / ausgefallen, ohne Liste und Sortierung
function shields.gen_counts(platform)
  local up, down = 0, 0
  if not (platform and platform.valid) then return 0, 0 end
  for _, g in pairs(generators(platform.surface)) do
    if g.failed or not powered(g) or g.buf <= 0 then down = down + 1 else up = up + 1 end
  end
  return up, down
end

function shields.generator_list(platform)
  local out = {}
  if not (platform and platform.valid) then return out end
  for _, g in pairs(generators(platform.surface)) do
    local cap = shields.gen_capacity(g)
    local down = g.down_until and g.down_until > game.tick and math.ceil((g.down_until - game.tick) / 60) or nil
    out[#out + 1] = {buf = g.buf, cap = cap, failed = g.failed or false, powered = powered(g), overload = down,
      load = math.min(1, (g.heat or 0) / (cap * shields.overload_limit(g))),
      position = g.entity.position, radius = shields.gen_radius(g),
      quality = g.entity.quality.name, name = g.entity.name}
  end
  table.sort(out, function(a, b) return a.position.x + a.position.y * 1000 < b.position.x + b.position.y * 1000 end)
  return out
end

function shields.history(surface)
  return stats(surface).hist or {}
end

function shields.status(platform)
  if not (platform and platform.valid) then return end
  local surface = platform.surface
  local gens = generators(surface)
  if #gens == 0 then return end
  local stored, cap_total = 0, 0
  for _, b in pairs(surface.find_entities_filtered{name = BATTERIES, force = platform.force}) do
    local m = bat_max(b)
    stored = stored + math.min(b.energy, m)
    cap_total = cap_total + m
  end
  local active, failed, buf, buf_max = 0, 0, 0, 0
  for _, g in pairs(gens) do
    buf = buf + g.buf
    buf_max = buf_max + shields.gen_capacity(g)
    if g.failed or not powered(g) then failed = failed + 1 else active = active + 1 end
  end
  local st = stats(surface)
  return {battery = stored, battery_max = cap_total, buf = buf, buf_max = buf_max,
    active = active, failed = failed, charge = st.charge, feed = st.feed, hits = st.hits}
end

-- Schildblasen im Gefecht (User, 2026-12-03: eigene Grafik statt Linienkreise). Eine Blase je Generator bleibt
-- stehen (storage.nh_bubbles[unit_number]), jede Sekunde werden Farbe/Größe nachgeführt und die Lebenszeit verlängert;
-- endet der Kampf, läuft sie nach FIRE_TICKS ab. Waben schimmern über den globalen Takt (kein Neustart, kein Flackern).
-- Eigene Blase sieht nur die eigene Force, Hive-Blasen alle. Farbe je Generator nach seiner Ladung (User, 2026-12-05:
-- „von blau langsam röter, je weniger Schild das einzelne Schild hat; beim Gegner das Gleiche; kaputt durchsichtiger“):
-- voll blau, leer rot; ausgefallen/überlastet blass rot und fast durchsichtig.
local BUBBLE_IMAGE_RADIUS = 248 / 512  -- Kreis im Bild, Anteil der Bildbreite (siehe shield_bubble.py)

local FULL, EMPTY = {r = 0.35, g = 0.65, b = 1}, {r = 1, g = 0.2, b = 0.12}
local function bubble_tint(ok, frac)
  if not ok then
    local a = 0.18  -- vormultipliert: Farbe × Alpha, sonst bleibt die Blase gleich hell
    return {r = EMPTY.r * a, g = EMPTY.g * a, b = EMPTY.b * a, a = a}
  end
  -- Durchsichtiger (User 2026-12-06: „schwer, darunter was zu erkennen“): vormultipliert mit config.SHIELD_BUBBLE_ALPHA
  local t = math.max(0, math.min(1, frac or 1))
  local a = config.SHIELD_BUBBLE_ALPHA or 0.3
  return {r = (EMPTY.r + (FULL.r - EMPTY.r) * t) * a, g = (EMPTY.g + (FULL.g - EMPTY.g) * t) * a,
    b = (EMPTY.b + (FULL.b - EMPTY.b) * t) * a, a = a}
end
local function fill(g)
  local cap = shields.gen_capacity(g)
  return cap > 0 and g.buf / cap or 0
end
function shields.tint_of(g) return bubble_tint(true, fill(g)) end

-- ===== Schilde überladen (config.SHIELD_OVERCHARGE) =====
local OVER_TINT = {r = 0.85 * 0.6, g = 0.6, b = 0.6, a = 0.6}  -- vormultipliert, heller als normal

-- Wie lange (s) der Generator `g` noch nicht wieder überladen werden kann (0 = bereit).
function shields.overcharge_wait(g)
  return math.max(0, math.ceil(((g.over_ready or 0) - game.tick) / 60))
end

-- Eigene Generatoren von `force` im Umkreis `radius` um `position` überladen. Gibt (überladen, wartend, kürzeste
-- Wartezeit in s, ohne Energie) zurück.
function shields.overcharge(surface, position, radius, force)
  local o = config.SHIELD_OVERCHARGE
  local n, waiting, wait, empty = 0, 0, nil, 0
  for _, g in pairs(generators(surface)) do
    local e = g.entity
    local p = e.position
    if e.force == force and (p.x - position.x) ^ 2 + (p.y - position.y) ^ 2 <= radius * radius then
      local w = shields.overcharge_wait(g)
      if w > 0 then
        waiting = waiting + 1
        wait = math.min(wait or w, w)
      elseif not powered(g) or g.buf < config.SHIELD_JOULES then
        empty = empty + 1
      else
        g.over_until = game.tick + o.time * 60
        g.over_ready = game.tick + (o.time + o.cooldown) * 60
        -- Notstart: ein überlasteter Schild ist sofort wieder da
        g.failed, g.down_until, g.heat = false, nil, 0
        n = n + 1
        rendering.draw_text{text = {"nomad-hive.shield-overcharged-short", o.time}, surface = surface,
          target = {p.x, p.y - 2}, forces = {force}, color = {r = 0.6, g = 1, b = 1}, scale = 1.6,
          alignment = "center", time_to_live = o.time * 60}
        rendering.draw_animation{animation = "nh-shield-collapse", surface = surface, target = e, animation_frame = 0,
          animation_speed = 0.35, time_to_live = 45, sprite_width = shields.gen_radius(g) / BUBBLE_IMAGE_RADIUS,
          sprite_height = shields.gen_radius(g) / BUBBLE_IMAGE_RADIUS, render_layer = "air-object",
          tint = {r = 0.6, g = 1, b = 1, a = 1}}
      end
    end
  end
  return n, waiting, wait, empty
end

-- Ausfallzeit nach Überlast (s): 15 s, je Forschungsstufe „Schild-Neustart“ 1 s weniger, mindestens 5 s. Die Hive
-- zählt je Stufe ihrer Entwicklung „Schildregeneration“ drei Forschungsstufen (höchstens 9 → 6 s).
function shields.down_time(force)
  local o = config.SHIELD_OVERLOAD
  local lv
  if force.name == config.FORCE then
    lv = math.min(o.down_levels, 3 * (config.opt("hive-skills") and skills.level("shield-regen") or 0))
  else
    lv = levels(force, "nh-shield-reboot-", o.down_levels)
  end
  return math.max(o.down_min, o.down - o.down_step * lv)
end

-- Überlast: Schild bricht für shields.down_time Sekunden zusammen, der Speicher bleibt.
function shields.overload(surface, g, force)
  -- Qualität: je Stufe 1 s kürzer (bis SHIELD_OVERLOAD.quality_min)
  local down = shields.down_time(g.entity.force)
  local q = qlevel(g.entity)
  if q > 0 then down = math.max(math.min(down, config.SHIELD_OVERLOAD.quality_min), down - q) end
  g.failed = true
  g.down_until = game.tick + down * 60
  g.heat = 0
  shields.collapse(surface, g.entity, force)
  if force.name == config.FORCE then
    if shields.on_hive_fail then shields.on_hive_fail(surface, g.entity.position, down) end
  else
    shields.flash(surface, g.entity.position, {"nomad-hive.shield-overloaded-short", down}, {force})
  end
end

-- Schild aus/überlastet (User, 2026-12-05: „es braucht nicht jedes Mal eine Chat-Nachricht“): kurzer Text am Schild
-- statt Chat, sichtbar für `forces`.
function shields.flash(surface, position, text, forces)
  rendering.draw_text{text = text, surface = surface, target = {position.x, position.y - 2}, forces = forces,
    color = {r = 1, g = 0.45, b = 0.3}, scale = 1.6, alignment = "center", time_to_live = 180}
end

function shields.collapse(surface, entity, force)
  if not (entity and entity.valid) then return end
  local size = (shields.radius(force) + qlevel(entity)) / BUBBLE_IMAGE_RADIUS
  local hive = force.name == config.FORCE
  rendering.draw_animation{animation = "nh-shield-collapse", surface = surface, target = entity, animation_frame = 0,
    animation_speed = 0.35, time_to_live = 45, sprite_width = size, sprite_height = size, render_layer = "air-object",
    forces = not hive and {force} or nil,
    tint = {r = 1, g = 0.25, b = 0.15, a = 1}}
end

-- Zustand am Generator (User, 2026-12-05: „Schildzustand der feindlichen Schilde beim Drüberfahren unten rechts in
-- den Infos“): custom_status erscheint im Info-Feld des Gebäudes – für eigene wie Hive-Schilde.
local D = defines.entity_status_diode
local function set_status(g)
  local e = g.entity
  local pct = math.floor(fill(g) * 100 + 0.5)
  local s
  if g.down_until and g.down_until > game.tick then
    s = {diode = D.red, label = {"nomad-hive.shield-state-over", math.ceil((g.down_until - game.tick) / 60), pct}}
  elseif not powered(g) then
    s = {diode = D.red, label = {"nomad-hive.shield-state-nopower", pct}}
  elseif g.failed then
    s = {diode = D.red, label = {"nomad-hive.shield-state-empty", pct, math.floor(config.SHIELD_RESTART * 100)}}
  elseif overcharged(g) then
    s = {diode = D.green, label = {"nomad-hive.shield-state-overcharged", pct,
      math.ceil((g.over_until - game.tick) / 60)}}
  else
    local load = math.floor(100 * math.min(1, (g.heat or 0) / (shields.gen_capacity(g) * shields.overload_limit(g))))
    s = {diode = load >= 60 and D.yellow or D.green, label = {"nomad-hive.shield-state-ok", pct, load}}
  end
  pcall(function() e.custom_status = s end)
end

function shields.draw(platform)
  if not (platform.valid and platform.surface) then return end
  storage.nh_bubbles = storage.nh_bubbles or {}
  local hive = config.is_ai(platform.force)
  local ttl = config.FIRE_TICKS + 2
  for _, g in pairs(generators(platform.surface)) do
    local size = shields.gen_radius(g) / BUBBLE_IMAGE_RADIUS
    local ok = not g.failed and powered(g) and g.buf > 0
    set_status(g)
    local key = g.entity.unit_number
    local obj = storage.nh_bubbles[key]
    if obj and obj.valid then
      obj.color = overcharged(g) and OVER_TINT or bubble_tint(ok, fill(g))
      -- überlastet: Blase blinkt
      obj.blink_interval = (g.down_until and g.down_until > game.tick) and 8 or 0
      obj.time_to_live = ttl
    else
      obj = rendering.draw_animation{animation = "nh-shield-bubble", surface = platform.surface, target = g.entity,
        animation_speed = 0.12, sprite_width = size, sprite_height = size, render_layer = "air-object",
        tint = bubble_tint(ok, fill(g)), forces = not hive and {platform.force} or nil, time_to_live = ttl}
      storage.nh_bubbles[key] = obj
    end
    if obj.valid and math.abs((obj.sprite_width or size) - size) > 0.01 then
      obj.destroy()
      storage.nh_bubbles[key] = nil
    end
  end
  for key, obj in pairs(storage.nh_bubbles) do
    if not obj.valid then storage.nh_bubbles[key] = nil end
  end
end

return shields
