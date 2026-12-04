-- Flugzeug-Waffen (User, 2026-12-04).
-- 1. Zweitwaffe („zwei Waffen per Skript“): Eine Einheit kann nur einen Angriff haben – das Maschinengewehr. Die
--    typische Zweitwaffe (Gunship Raketen, Jet Napalm, Flying Fortress Kanone; mod-data nh-air-weapons aus
--    prototypes/hive-vehicles.lua) feuert dieses Skript in Abständen aufs nächste feindliche Ziel in Reichweite.
-- 2. Begrenzte Munition („zurück zum Nachladen“, nur eigene Flugzeuge, Hive-Flugzeuge schießen unbegrenzt):
--    MG-Schuss zählen, solange ein Feind in MG-Reichweite ist (Takt aus dem Prototyp); Zweitwaffe je Abschuss.
--    MG leer (oder Zweitwaffe leer und MG unter 50 %) → Flug zum eigenen Flughafen ohne zu kämpfen (allies: u.rearm, Wache/Befehle ruhen), dort Nachladen aus
--    dem Munitionslager (Kiste nh-airport-ammo in der Ecke unten links, nimmt jede Munition) bzw. dem Eingang des
--    Flughafens, danach weiter mit dem alten Befehl. Kein Flughafen mit Munition → warten (Status).
-- 3. Munition zählt (User, 2026-12-04, Munitionslager): MG-Schaden nach der zuletzt geladenen Munition (Faktor gegen
--    die panzerbrechende Munition des Prototyps, nur nach oben – Zusatzschaden in air.on_damaged), die Zweitwaffe
--    verschießt das echte Geschoss/den echten Strahl der geladenen Munition (z. B. Explosivrakete).
local config = require("scripts.config")

local air = {}

local function weapons()
  local md = prototypes.mod_data["nh-air-weapons"]
  return md and md.data or {}
end

local function list()
  storage.nh_air = storage.nh_air or {}
  return storage.nh_air
end

local function caps(name)
  local A = config.AIR_AMMO
  local w = weapons()[name]
  return A.mg, w and A[w.cat] or 0
end

-- Neues Flugzeug merken (allies.spawn, veh.spawn) – voll aufmunitioniert. Andere Einheiten werden ignoriert.
function air.track(ent)
  if ent and ent.valid and weapons()[ent.name] then
    local mg, sec = caps(ent.name)
    list()[ent.unit_number] = {entity = ent, next = game.tick + math.random(30, 90), mg = mg, sec = sec}
  end
end

-- Munitionsstand für Tests/Anzeige: mg, mg_max, sec, sec_max, rearm
function air.ammo(ent)
  local a = ent and ent.valid and list()[ent.unit_number]
  if not a then return nil end
  local mg, sec = caps(ent.name)
  return {mg = a.mg, mg_max = mg, sec = a.sec, sec_max = sec, mg_item = a.mg_item, mg_mult = a.mg_mult,
    sec_item = a.sec_item}
end

-- Test: Munition leeren (remote ally_air_drain).
function air.drain(ent)
  local a = ent and ent.valid and list()[ent.unit_number]
  if a then a.mg, a.sec = 0, 0 end
end

-- Schaden und Geschoss einer Munition (zwischengespeichert): {damage = Summe der direkten Schadens-Effekte je Schuss
-- (Kugeln; Raketen tragen den Schaden im Geschoss), types = Schadensarten, projectile = Geschoss, stream = Strahl}
local AMMO_INFO = {}
local function sum_damage(t, acc, info)
  if type(t) ~= "table" then return acc end
  if t.type == "damage" and t.damage and t.damage.amount then
    acc = acc + t.damage.amount
    if info and t.damage.type then
      info.types = info.types or {}
      info.types[type(t.damage.type) == "string" and t.damage.type or t.damage.type.name] = true
    end
  end
  for _, v in pairs(t) do if type(v) == "table" then acc = sum_damage(v, acc, info) end end
  return acc
end
local function ammo_info(item)
  local info = AMMO_INFO[item]
  if info == nil then
    info = false
    local p = prototypes.item[item]
    local ok, at = pcall(function() return p.get_ammo_type() end)
    if ok and at then
      info = {damage = 0, types = {}}
      for _, action in pairs(at.action or {}) do
        for _, d in pairs(action.action_delivery or {}) do
          if d.type == "projectile" and not info.projectile then info.projectile = d.projectile end
          if d.type == "stream" and not info.stream then info.stream = d.stream end
          info.damage = info.damage + sum_damage(d.target_effects, 0, info)
        end
      end
    end
    AMMO_INFO[item] = info
  end
  return info or nil
end

-- Schaden der panzerbrechenden Munition (Bezug für den MG-Faktor)
local BASE_MG
local function mg_mult(item)
  BASE_MG = BASE_MG or (ammo_info("piercing-rounds-magazine") or {damage = 8}).damage
  local i = ammo_info(item)
  if not (i and i.damage > 0 and BASE_MG > 0) then return 1 end
  return math.max(1, i.damage / BASE_MG)
end

-- `item` (optional): geladene Munition – ihr echtes Geschoss/ihr Strahl statt des Standards der Zweitwaffe.
local function fire(ent, w, target, item)
  local surface = ent.surface
  local from = ent.position
  local tp = target.position
  local kind, name = w.kind, w.name
  local info = item and ammo_info(item)
  if info and info.stream and prototypes.entity[info.stream] then kind, name = "stream", info.stream
  elseif info and info.projectile and prototypes.entity[info.projectile] then kind, name = "projectile", info.projectile end
  if kind == "stream" then
    surface.create_entity{name = name, position = from, source_position = from, target_position = tp,
      source = ent, target = target, force = ent.force}
  else
    surface.create_entity{name = name, position = from, source = ent, target = target, force = ent.force,
      speed = w.speed, max_range = w.range + 10}
  end
end

-- Munitions-Items je Kategorie (zwischengespeichert)
local AMMO_CAT
local function ammo_category(item)
  if not AMMO_CAT then
    AMMO_CAT = {}
    for name, p in pairs(prototypes.get_item_filtered{{filter = "type", type = "ammo"}}) do
      local ok, c = pcall(function() return p.ammo_category end)
      AMMO_CAT[name] = ok and c and (type(c) == "string" and c or c.name) or false
    end
  end
  return AMMO_CAT[item]
end

-- Munitionslager je Flughafen: Kiste nh-airport-ammo unten links auf dem Flughafen. storage.nh_air_chests[id] =
-- {airport, chest}. Flughafen weg → Inhalt fällt auf den Boden, Kiste weg.
local CHEST = "nh-airport-ammo"
local function chests()
  storage.nh_air_chests = storage.nh_air_chests or {}
  return storage.nh_air_chests
end
local function chest_pos(airport) return {airport.position.x - 2.5, airport.position.y + 2.5} end

function air.chest_of(airport)
  local c = chests()[airport.unit_number]
  if c and c.chest.valid then return c.chest end
  if not prototypes.entity[CHEST] then return nil end
  local pos = chest_pos(airport)
  -- T.H.U.D klont das Lager mit dem Flughafen → vorhandene Kiste übernehmen
  local chest = airport.surface.find_entities_filtered{name = CHEST, position = pos, radius = 0.6, limit = 1}[1]
  chest = chest or airport.surface.create_entity{name = CHEST, position = pos, force = airport.force}
  if chest then
    chest.destructible = false
    chests()[airport.unit_number] = {airport = airport, chest = chest}
  end
  return chest
end

local function depot_tick(s)
  for _, b in pairs(s and s.barracks or {}) do
    local e = b.entity
    if e.valid and e.name == "nh-ally-airport" then air.chest_of(e) end
  end
  for id, c in pairs(chests()) do
    if not c.airport.valid then
      local ch = c.chest
      if ch.valid then
        local inv = ch.get_inventory(defines.inventory.chest)
        for i = 1, #inv do
          local st = inv[i]
          if st.valid_for_read then ch.surface.spill_item_stack{position = ch.position, stack = st, enable_looted = true} end
        end
        ch.destroy()
      end
      chests()[id] = nil
    end
  end
end

-- Aus dem Munitionslager, dann dem Eingang des Flughafens bis zu `n` Munition der Kategorie `cat` nehmen.
-- Gibt die Zahl und das zuletzt genommene Item zurück.
local function take(airport, cat, n)
  if n <= 0 then return 0 end
  local got, last = 0, nil
  local chest = air.chest_of(airport)
  for _, inv in pairs{chest and chest.get_inventory(defines.inventory.chest),
    airport.get_inventory(defines.inventory.crafter_input)} do
    for _, it in pairs(inv.get_contents()) do
      if got >= n then break end
      if ammo_category(it.name) == cat then
        local k = inv.remove{name = it.name, quality = it.quality, count = math.min(it.count, n - got)}
        if k > 0 then got, last = got + k, it.name end
      end
    end
  end
  return got, last
end

-- Nächster eigener Flughafen auf der Oberfläche (falls der eigene fehlt) – {id, b}
local function nearest_airport(s, ent)
  local best, bd
  for id, b in pairs(s.barracks) do
    local e = b.entity
    if e.valid and e.name == "nh-ally-airport" and e.surface == ent.surface and e.force == ent.force then
      local dx, dy = e.position.x - ent.position.x, e.position.y - ent.position.y
      local d = dx * dx + dy * dy
      if not bd or d < bd then best, bd = id, d end
    end
  end
  return best
end

-- Zurück zum Flughafen bzw. dort nachladen. Gibt true, solange das Flugzeug beschäftigt ist.
local function rearm(s, id, u, a, tick)
  local ent = a.entity
  local A = config.AIR_AMMO
  local b = u.barracks and s.barracks[u.barracks]
  if not (b and b.entity.valid and b.entity.name == "nh-ally-airport") then
    local nid = nearest_airport(s, ent)
    if b then b.units[id] = nil end
    u.barracks = nid
    b = nid and s.barracks[nid]
    if b then b.units[id] = true end
  end
  if not b then
    -- Kein Flughafen: stehen bleiben ohne zu kämpfen (keine Munition)
    if not a.parked then
      a.parked = true
      local c = {type = defines.command.stop, distraction = defines.distraction.none}
      ent.commandable.set_command(c)
      if air.remember then air.remember(ent, c) end  -- eigener Befehl (allies: erm_unit_control-Erkennung)
    end
    return true
  end
  a.parked = nil
  local ap = b.entity
  local dx, dy = ap.position.x - ent.position.x, ap.position.y - ent.position.y
  if dx * dx + dy * dy > A.dock * A.dock then
    if a.flying ~= ap.unit_number or not ent.commandable.has_command then
      a.flying = ap.unit_number
      local c = {type = defines.command.go_to_location, destination = ap.position, radius = A.dock - 3,
        distraction = defines.distraction.none}
      ent.commandable.set_command(c)
      if air.remember then air.remember(ent, c) end
    end
    return true
  end
  -- Am Flughafen: nachladen
  a.flying = nil
  local mg_max, sec_max = caps(ent.name)
  local w = weapons()[ent.name]
  local need_mg = math.ceil((mg_max - a.mg) / 10)
  local got_mg, mg_item = take(ap, "bullet", math.min(need_mg, A.mg_per_second))
  a.mg = math.min(mg_max, a.mg + got_mg * 10)
  if mg_item then a.mg_item, a.mg_mult = mg_item, mg_mult(mg_item) end
  local got_sec, sec_item = 0, nil
  if w and a.sec < sec_max then
    got_sec, sec_item = take(ap, w.cat, math.min(sec_max - a.sec, A.sec_per_second))
    a.sec = a.sec + got_sec
    if sec_item then a.sec_item = sec_item end
  end
  -- Reparieren, solange es nachlädt (User, 2026-12-05): A.heal der Lebenspunkte je Sekunde
  local healed = true
  if ent.health < ent.max_health then
    ent.health = math.min(ent.max_health, ent.health + ent.max_health * (A.heal or 0.1))
    healed = ent.health >= ent.max_health
  end
  -- Lager leer, aber mindestens halb voll → wieder los (sonst warten sie ewig auf die letzten Schuss)
  local mg_full = a.mg >= mg_max or (got_mg == 0 and a.mg >= mg_max / 2)
  local sec_done = not w or a.sec >= sec_max or got_sec == 0
  if mg_full and sec_done and healed then
    a.rearming = nil
    u.rearm = nil
    u.issued = nil
    u.target = nil
    -- Zurück zum letzten Befehl (User, 2026-12-05): Leisten-Befehl (u.order) führt run_orders weiter; ein Befehl
    -- von erm_unit_control (u.uc) wird hier wieder gesetzt; sonst bewacht es wie vorher seinen Platz (guard).
    local back = a.resume
    a.resume = nil
    if back and u.uc and not u.order then
      pcall(ent.commandable.set_command, back)
    end
    return false
  end
  if got_mg == 0 and got_sec == 0 then b.need_ammo = tick end
  return true
end

-- Jede Sekunde (aus allies.tick, `s` = Zustand der eigenen Truppen): Zweitwaffe feuern, Munition zählen, Nachladen.
function air.tick(tick, s)
  depot_tick(s)
  local all = list()
  if not next(all) then return end
  local W = weapons()
  for id, a in pairs(all) do
    local ent = a.entity
    if not ent.valid then
      all[id] = nil
    else
      local w = W[ent.name]
      local u = s and s.units[id]
      if not w then
        all[id] = nil
      elseif u and a.rearming then
        rearm(s, id, u, a, tick)
      else
        -- MG-Verbrauch: Feind in MG-Reichweite → so viele Schuss, wie der Takt in einer Sekunde erlaubt
        if u then
          local ap = ent.prototype.attack_parameters
          if ap and ent.surface.find_nearest_enemy{position = ent.position, max_distance = ap.range, force = ent.force} then
            a.mg = a.mg - math.floor(60 / math.max(1, ap.cooldown))
          end
          -- Zurück: MG leer, oder Zweitwaffe leer und MG unter der Hälfte
          local mg_max = caps(ent.name)
          if a.mg <= 0 or (a.sec <= 0 and a.mg < mg_max / 2) then
            a.mg = math.max(0, a.mg)
            a.rearming = true
            u.rearm = true
            -- Befehl vor dem Nachladen merken (zum Weitermachen danach); vorher klären, ob er von ERM stammt
            local c = ent.commandable
            if air.taken_over then air.taken_over(u, c) end
            a.resume = c.has_command and c.command and c.command.type ~= defines.command.wander and c.command or nil
            rearm(s, id, u, a, tick)
            goto continue
          end
        end
        if tick >= a.next and (not u or a.sec > 0) then
          local target = ent.surface.find_nearest_enemy{position = ent.position, max_distance = w.range, force = ent.force}
          if target and target.valid then
            local dx, dy = target.position.x - ent.position.x, target.position.y - ent.position.y
            if dx * dx + dy * dy >= (w.min_range or 0) ^ 2 then
              pcall(fire, ent, w, target, u and a.sec_item)
              if u then a.sec = a.sec - 1 end
              a.next = tick + w.every
            else
              a.next = tick + 60
            end
          else
            a.next = tick + 60
          end
        end
      end
    end
    ::continue::
  end
end

-- Aus on_entity_damaged: MG-Treffer eines eigenen Flugzeugs mit stärkerer Munition → Zusatzschaden (ohne Verursacher,
-- damit das nicht wieder hier landet). Nur physischer Schaden (MG), nicht die Explosion der Zweitwaffe.
function air.on_damaged(event)
  local cause = event.cause
  if not (cause and cause.valid and cause.type == "unit") then return end
  local a = storage.nh_air and storage.nh_air[cause.unit_number]
  if not (a and a.mg_mult and a.mg_mult > 1) then return end
  -- Nur die Schadensarten der MG-Munition (Bob's Warfare teilt z. B. in physical + bob-pierce), nicht die Zweitwaffe
  local base = ammo_info("piercing-rounds-magazine")
  if not (base and base.types[event.damage_type.name]) then return end
  local ent = event.entity
  if ent.valid and ent.is_entity_with_health then
    ent.damage(event.original_damage_amount * (a.mg_mult - 1), cause.force, event.damage_type.name)
  end
end

-- Für Tests
function air.count()
  local n = 0
  for _, a in pairs(list()) do if a.entity.valid then n = n + 1 end end
  return n
end

return air
