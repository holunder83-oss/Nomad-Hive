-- Echtes Feuern im Schiffskampf (User 2026-12-10: „wenn eine Salve geschossen wird, sollen alle Geschütze echt feuern“,
-- „Animation von echten Kugeln trennen“). Schaden und Treffer auf dem Gegnerschiff macht weiter combat.lua per Skript;
-- hier bekommt der Turm beim Abschuss nur kurz ein unsichtbares, unzerstörbares Scheinziel (nh-fire-dummy, Force
-- nh-fire-dummy) in seiner Schussrichtung, möglichst über dem Schiffsrand. Er dreht sich selbst hin und feuert mit
-- echter Animation, Mündungsfeuer und Ton.
-- * Eigenbeschuss: Railgun, Schrot, Plasma treffen auf dem Weg eigene Gebäude (gemessen) → die Force bekommt während
--   des Feuerns friendly_fire = false (danach nach FF_HOLD wieder wie vorher). Damit schaden die echten Kugeln niemandem.
-- * Munition, Strom, Flüssigkeit, die der Turm dabei verschießt, kommen zurück (Verbrauch rechnet combat.lua).
-- * Artillerie nimmt kein Ziel per Skript → Signal-Leuchtkugel (artillery-flare) im All, darauf feuert sie selbst.
-- * Flammenwerfer (User 2026-12-13): der echte Strahl würde am Scheinziel im All Bodenfeuer zünden → er wird jeden
--   Tick entfernt (stream_scan), dafür fliegt ein Feuerball (nh-fx-flame) vom Turm bis aus dem Bild.
-- * Tesla behält den langen Skript-Blitz (eigener Wunsch des Users), fällt hier heraus.
-- Abschaltbar: Einstellung nh-real-fire.
local rf = {}

local DUMMY, FORCE, FLARE = "nh-fire-dummy", "nh-fire-dummy", "artillery-flare"
-- Ticks, die das Ziel steht (sonst DEFAULT_HOLD): Türme müssen erst aufklappen und sich drehen (gemessen: 30 Ticks
-- reichten oft nicht für den ersten Schuss)
local HOLD = {bullet = 70, ["shotgun-shell"] = 70, flame = 70}
local DEFAULT_HOLD = 90
local FF_HOLD = 600       -- Eigenbeschuss bleibt so lange nach dem letzten echten Schuss aus
local SKIP = {tesla = true}
-- Raketen, Granaten, Mörser (User 2026-12-10: „warum keine Animation bei Raketen“, „feuern alle weit übers Ziel
-- hinaus?“): die echte Rakete würde am Scheinziel (Reichweite ~30) im Leeren explodieren. Sie wird gleich nach dem
-- Abschuss entfernt (destroy löst keine Explosion aus) und durch das Grafik-Geschoss ersetzt, das von dort bis aus
-- dem Bild fliegt. Laser/Plasma: am Ende des echten Strahls fliegt der Grafik-Blitz weiter.
local SWAP = {rocket = true, ["cannon-shell"] = true, ["nh-mortar"] = true}
local BOLT = {laser = true, plasma = true, pulse = true}
-- Kugeln/Schrot/Scharfschütze/Railgun (User 2026-12-10: „können wir das mit allen machen?“): treffen sofort am
-- Scheinziel → je echtem Schuss eine Leuchtspur vom Ziel weiter bis aus dem Bild (Schuss erkannt am Magazin).
-- Gewehr-Kugeln/Schrot/Scharfschütze ohne Leuchtspur (User 2026-12-10: „die Striche müssen weg“; Spuren macht auf
-- Wunsch der Mod Bullet Trails, optionale Abhängigkeit). Railgun behält ihren Strahl.
local TRACER = {railgun = true}

-- Schüsse im Turm (Magazine × Größe + Rest im angebrochenen), für die Erkennung echter Schüsse
local mag_size = {}
local function rounds(t)
  local inv = t.get_inventory(defines.inventory.turret_ammo)
  if not inv then return 0 end
  local n = 0
  for i = 1, #inv do
    local st = inv[i]
    if st.valid_for_read then
      local m = mag_size[st.name]
      if not m then
        local p = prototypes.item[st.name]
        m = p and p.magazine_size or 1
        mag_size[st.name] = m
      end
      n = n + (st.count - 1) * m + (st.ammo or m)
    end
  end
  return n
end
local PROJ_TYPES = {"projectile", "artillery-projectile"}

function rf.enabled()
  local s = settings.global["nh-real-fire"]
  return not s or s.value
end

local function dummy_force()
  local f = game.forces[FORCE]
  if f then return f end
  if #game.forces >= 64 then return nil end
  f = game.create_force(FORCE)
  for _, o in pairs(game.forces) do
    if o ~= f then
      f.set_cease_fire(o, false)
      o.set_cease_fire(f, false)
      f.set_friend(o, false)
      o.set_friend(f, false)
    end
  end
  return f
end

-- Eigenbeschuss der Force `force` vorübergehend aus (storage.nh_rf_ff[name] = {orig, until})
local function hold_ff(force)
  storage.nh_rf_ff = storage.nh_rf_ff or {}
  local h = storage.nh_rf_ff[force.name]
  if not h then
    h = {orig = force.friendly_fire}
    storage.nh_rf_ff[force.name] = h
    force.friendly_fire = false
  end
  h.until_tick = game.tick + FF_HOLD
end

local function snapshot(t)
  local s = {}
  if t.type == "ammo-turret" or t.type == "artillery-turret" then
    local inv = t.get_inventory(t.type == "ammo-turret" and defines.inventory.turret_ammo or defines.inventory.artillery_turret_ammo)
    s.items = inv and inv.get_contents() or {}
    s.inv = inv
  elseif t.type == "electric-turret" then
    s.energy = t.energy
  elseif t.type == "fluid-turret" then
    -- 2.1: kein entity.fluidbox mehr → Inhalt je Flüssigkeit
    local ok, fluids = pcall(t.get_fluid_contents)
    s.fluid = ok and fluids or nil
  end
  return s
end

local function refund(t, s)
  if not t.valid then return end
  if s.items and s.inv and s.inv.valid then
    local now = {}
    for _, it in pairs(s.inv.get_contents()) do now[it.name .. "|" .. (it.quality or "normal")] = it.count end
    for _, it in pairs(s.items) do
      local q = it.quality or "normal"
      local miss = it.count - (now[it.name .. "|" .. q] or 0)
      if miss > 0 then pcall(t.insert, {name = it.name, quality = q, count = miss}) end
    end
  elseif s.energy then
    if t.energy < s.energy then t.energy = s.energy end
  elseif s.fluid then
    local ok, now = pcall(t.get_fluid_contents)
    now = ok and now or {}
    for name, amount in pairs(s.fluid) do
      local have = now[name] or 0
      if have < amount then pcall(t.insert_fluid, {name = name, amount = amount - have}) end
    end
  end
end

-- Echte Raketen/Granaten auf der Flugbahn Turm → Scheinziel gegen das weiterfliegende Grafik-Geschoss tauschen
-- (ganze Bahn, schnelle Granaten sind im nächsten Tick schon weit weg). destroy löst keine Explosion aus.
local WATCH = 60  -- Ticks Nachlauf nach dem Entfernen des Ziels
local function swap_scan(r, now)
  local t = r.t
  local tp, dp = r.tp, r.dp
  local area = {{math.min(tp.x, dp.x) - 4, math.min(tp.y, dp.y) - 4}, {math.max(tp.x, dp.x) + 4, math.max(tp.y, dp.y) + 4}}
  for _, p in pairs(t.surface.find_entities_filtered{area = area, type = PROJ_TYPES, force = t.force}) do
    -- nur Geschosse in Schussrichtung (Abwehrschüsse auf Enterer an Deck bleiben echt)
    local ok, o = pcall(function() return p.orientation end)
    local want = math.atan2(r.v.x, -r.v.y) / (2 * math.pi)
    if p.valid and not p.name:find("^nh%-") and (not ok or math.abs((o - want + 0.5) % 1 - 0.5) < 0.06) then
      local at = p.position
      local dist = r.far - math.sqrt((at.x - tp.x) ^ 2 + (at.y - tp.y) ^ 2)
      p.destroy()
      t.surface.create_entity{name = r.fx, position = at, target = {at.x + r.v.x * dist, at.y + r.v.y * dist},
        speed = r.speed or 0.8, max_range = 200, force = t.force}
      -- eine Salve = ein Schuss (danach Nachlauf)
      if not r.watch then r.until_tick = math.min(r.until_tick, now + 5) end
    end
  end
end

-- Flammenwerfer: Strahlen des Turms entfernen (bevor sie ankommen und zünden); beim ersten fliegt der Feuerball los.
local function fireball(r)
  if r.fired or not r.t.valid then return end
  r.fired = true
  local tp = r.tp
  r.t.surface.create_entity{name = r.fx, position = {tp.x + r.v.x, tp.y + r.v.y}, force = r.t.force,
    target = {tp.x + r.v.x * r.far, tp.y + r.v.y * r.far}, speed = r.speed or 0.6, max_range = 200}
end
local function stream_scan(r, now)
  for _, s in pairs(r.t.surface.find_entities_filtered{type = "stream", force = r.t.force,
    area = {{math.min(r.tp.x, r.dp.x) - 4, math.min(r.tp.y, r.dp.y) - 4}, {math.max(r.tp.x, r.dp.x) + 4, math.max(r.tp.y, r.dp.y) + 4}}}) do
    s.destroy()
    if not r.fired then
      fireball(r)
      r.until_tick = math.min(r.until_tick, now + 20)
    end
  end
end

-- Turm `turret` feuert echt in Richtung `v` (Einheitsvektor). `fx` = {name, speed, far} Grafik-Geschoss, das den
-- echten Schuss fortsetzt (far = Abstand vom Turm bis aus dem Bild). Das Scheinziel steht an der äußersten Reichweite.
-- Gibt true zurück, wenn der Turm selbst feuert (dann keine Ersatz-Effekte in combat.trace).
function rf.fire(turret, kind, v, fx)
  if SKIP[kind] or not rf.enabled() then return false end
  if not (turret and turret.valid and turret.unit_number) then return false end
  local proto = turret.prototype
  local ap = proto.attack_parameters
  if not ap then return false end
  local tp = turret.position
  if kind == "flame" then
    -- Leerer Turm (Hive-Schiffe haben keine Flüssigkeit an Bord) kann nicht echt schießen → Ersatz-Effekte in trace
    local ok, fluids = pcall(turret.get_fluid_contents)
    local any = false
    for _, a in pairs(ok and fluids or {}) do if a > 1 then any = true end end
    if not any then return false end
  end
  storage.nh_rf = storage.nh_rf or {}
  local id = turret.unit_number
  local cur = storage.nh_rf[id]
  if cur and cur.watch then
    -- Nachlauf des letzten Schusses: neu anfangen (noch fliegende Granaten tauscht swap_scan sofort)
    if cur.stream then stream_scan(cur, game.tick) else swap_scan(cur, game.tick) end
    storage.nh_rf[id] = nil
    cur = nil
  end
  if cur then
    -- Ziel steht noch (schnelle Folge-Schüsse): nur verlängern
    cur.until_tick = game.tick + (HOLD[kind] or DEFAULT_HOLD)
    hold_ff(turret.force)
    return true
  end
  -- Türme mit begrenztem Schwenkbereich (turn_range < 1, z. B. Scattergun ⅓, schwere Kanone ⅑): Richtung in den Bogen um
  -- die Bau-Richtung legen, sonst lassen sie das Ziel sofort fallen (gemessen)
  local arc = ap.turn_range or 1
  if arc < 1 then
    local center = (turret.direction or 0) / 16
    local o = math.atan2(v.x, -v.y) / (2 * math.pi)
    local dlt = (o - center + 0.5) % 1 - 0.5
    local half = arc / 2 * 0.85
    if dlt > half then dlt = half elseif dlt < -half then dlt = -half end
    local a = (center + dlt) * 2 * math.pi
    v = {x = math.sin(a), y = -math.cos(a)}
  end
  local range = ap.range or 18
  local minr = ap.min_range or 0
  local d = math.max(minr + 1.5, range - 1.5)
  local pos = {tp.x + v.x * d, tp.y + v.y * d}
  local snap = snapshot(turret)
  hold_ff(turret.force)
  if turret.type == "artillery-turret" then
    if not prototypes.entity[FLARE] then return false end
    local ok = pcall(turret.surface.create_entity, {name = FLARE, position = pos, force = turret.force,
      frame_speed = 0, vertical_speed = 0, height = 0, movement = {0, 0}})
    if not ok then return false end
    storage.nh_rf[id] = {t = turret, snap = snap, until_tick = game.tick + 240}
    return true
  end
  local force = dummy_force()
  if not force then return false end
  local dm = turret.surface.create_entity{name = DUMMY, position = pos, force = force}
  if not dm then return false end
  dm.destructible = false
  local ok = pcall(function() turret.shooting_target = dm end)
  if not ok then
    dm.destroy()
    return false
  end
  local r = {t = turret, d = dm, snap = snap, until_tick = game.tick + (HOLD[kind] or DEFAULT_HOLD)}
  if fx and fx.trace and TRACER[kind] and turret.type == "ammo-turret" then
    r.trace, r.v, r.kind = fx.trace, {x = v.x, y = v.y}, kind
    r.far = math.max(fx.far or 0, d + 20)
    r.rounds = rounds(turret)
  end
  if fx and fx.name and prototypes.entity[fx.name] and (SWAP[kind] or BOLT[kind]) then
    r.fx, r.speed, r.v = fx.name, fx.speed, {x = v.x, y = v.y}
    r.tp, r.dp = {x = tp.x, y = tp.y}, {x = pos[1], y = pos[2]}
    r.far = math.max(fx.far or 0, d + 20)
    r.swap, r.bolt = SWAP[kind], BOLT[kind]
    if r.bolt then r.e_prev = turret.energy end
  end
  if kind == "flame" and fx and fx.name then
    r.fx, r.speed, r.v, r.stream = fx.name, fx.speed, {x = v.x, y = v.y}, true
    r.tp, r.dp = {x = tp.x, y = tp.y}, {x = pos[1], y = pos[2]}
    r.far = math.max(fx.far or 0, d + 20)
  end
  storage.nh_rf[id] = r
  return true
end

-- Jeden Tick (combat.on_tick): abgelaufene Ziele weg, Verbrauch zurück; Eigenbeschuss wieder wie vorher.
function rf.tick()
  local list = storage.nh_rf
  if list then
    local now = game.tick
    for id, r in pairs(list) do
      if r.watch then
        -- Nachlauf: Ziel ist weg, Granaten, die noch unterwegs sind (Doppelkanone: zweiter Schuss genau beim
        -- Entfernen), werden weiter getauscht – sonst explodieren sie an der Reichweite (User 2026-12-10)
        if not (r.t and r.t.valid) then list[id] = nil
        else
          if r.stream then stream_scan(r, now) else swap_scan(r, now) end
          if now >= r.until_tick then list[id] = nil end
        end
      elseif now >= r.until_tick or not (r.t and r.t.valid) then
        if r.d and r.d.valid then r.d.destroy() end
        if r.t and r.t.valid then refund(r.t, r.snap) end
        if r.stream then fireball(r) end  -- Turm kam nicht zum Schuss: Feuerball trotzdem (Treffer zählt ja)
        if (r.swap or r.stream) and r.t and r.t.valid then
          r.watch, r.d, r.until_tick = true, nil, now + WATCH
        else
          list[id] = nil
        end
      else
        local t = r.t
        if r.swap then
          swap_scan(r, now)
        elseif r.stream then
          stream_scan(r, now)
        elseif r.bolt and t.energy < (r.e_prev or 0) - 1000 then
          -- Strahl abgefeuert: Blitz fliegt vom Strahl-Ende weiter
          r.bolt = nil
          local at = r.d.position
          local tp = t.position
          local dist = r.far - math.sqrt((at.x - tp.x) ^ 2 + (at.y - tp.y) ^ 2)
          t.surface.create_entity{name = r.fx, position = at, target = {at.x + r.v.x * dist, at.y + r.v.y * dist},
            speed = r.speed or 0.8, max_range = 200}
        end
        if r.e_prev then r.e_prev = t.energy end
        if r.rounds then
          local n = rounds(t)
          local shot = r.rounds - n
          if shot > 0 then
            -- Leuchtspur(en) vom Scheinziel weiter (Streufeuer leicht gefächert)
            local at, tp, tr = r.d.position, t.position, r.trace
            local rest = r.far - math.sqrt((at.x - tp.x) ^ 2 + (at.y - tp.y) ^ 2)
            local rail = r.kind == "railgun"
            local len = rail and rest or math.min(rest, 24)
            for _ = 1, math.min(shot, r.kind == "shotgun-shell" and 3 or 2) do
              local j = rail and 0 or (math.random() - 0.5) * (r.kind == "shotgun-shell" and 0.5 or 0.12)
              local vx, vy = r.v.x - r.v.y * j, r.v.y + r.v.x * j
              local off = rail and 0 or math.random() * math.max(0, rest - len)
              rendering.draw_line{color = tr.color, width = tr.width, surface = t.surface, time_to_live = tr.ttl,
                from = {at.x + vx * off, at.y + vy * off}, to = {at.x + vx * (off + len), at.y + vy * (off + len)}}
            end
          end
          r.rounds = n
        end
        -- Ziel verloren (manche Türme lassen es fallen): neu setzen
        if r.d and now % 5 == 0 then
          local ok, st = pcall(function() return r.t.shooting_target end)
          if ok and st ~= r.d then pcall(function() r.t.shooting_target = r.d end) end
        end
        -- laufend nachfüllen: Gatling verschießt mehrere Magazine, solange das Ziel steht
        if now % 10 == 0 and r.t.type ~= "artillery-turret" then
          refund(r.t, r.snap)
          if r.e_prev then r.e_prev = r.t.energy end
          if r.rounds then r.rounds = rounds(r.t) end
        end
      end
    end
    if next(list) == nil then storage.nh_rf = nil end
  end
  local ff = storage.nh_rf_ff
  if ff and game.tick % 60 == 0 then
    for name, h in pairs(ff) do
      if game.tick >= h.until_tick then
        local f = game.forces[name]
        if f then f.friendly_fire = h.orig end
        ff[name] = nil
      end
    end
    if next(ff) == nil then storage.nh_rf_ff = nil end
  end
end

return rf
