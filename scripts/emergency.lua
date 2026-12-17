-- Notprotokoll im Schiffskampf (User 2026-12-08: „Kampf spannender, bei 2 noch mehr Varianten, Lösegeld bezahlen, um
-- zu fliehen und so“). Mit 65 % Chance hat ein KI-Schiff ein Ereignis aus config.EMERGENCY, das bei wenig
-- Hub-Leben auslöst:
--   recharge  Notladung: Schilde springen wieder an, der Hub ist erst einmal wieder geschützt
--   boarding  Enterwelle (Hive: Drohnen + Kapseln, Fraktionen: doppelte Brut)
--   escape    Fluchtversuch: nach n s weg (ohne Beute), außer der Hub fällt oder alle Triebwerke sind zerstört
--   ransom    Lösegeld: Funk-Angebot (Beute × loot) gegen freien Abzug; ablehnen → Letztes Gefecht
--   scuttle   (seit 2026-12-17 nicht mehr gewürfelt, nur Remote) Selbstzerstörung: nicht rechtzeitig besiegt → Druckwelle aufs Spielerschiff, keine Beute, kein Wrack
--   reinforce Notruf: nach n s kommt ein kleineres Hive-Schiff dazu
--   berserk   Letztes Gefecht: n s schneller nachladen
--   surrender Kapitulation: Sieg sofort, mehr Beute, sicher ein Wrack (wenn Wracks an)
-- Dazu (Punkt 1 des Users): Meldung, Ton und Schrift am Hub, sobald er offen ist bzw. wieder geschützt.
-- Je Schiff höchstens EIN Ereignis: zu Kampfbeginn mit Chance EMERGENCY.chance gewürfelt (pending), ausgelöst, wenn das
-- Hub-Leben unter die Schwelle der Variante fällt (at: Notruf/Enterwelle/Notladung 60 %, sonst 30 %).
-- Zustand je Kampf: f.emg[hub.unit_number] = {pending, kind, until_tick, done, ...}, f.open[hub.unit_number] = true/false.
local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local shields = require("scripts.shields")
local lootfly = require("scripts.loot-fly")

local emg = {}
-- Von combat.lua gesetzt (dort lokale Funktionen): end_fight, board, brood, ship_loot, fights, hub_cover, hub_armed,
-- hub_damage_share
emg.api = {}

local WIN = "nh_ransom"
local THRUSTER = {"thruster"}

local function cfg() return config.EMERGENCY end

-- Ton für alle Spieler der Force (Pfad geprüft, falls ein Sound fehlt)
local function sound(force, path)
  if not helpers.is_valid_sound_path(path) then return end
  for _, p in pairs(force.connected_players) do p.play_sound{path = path} end
end

local function say_at(hub, text, force, color)
  rendering.draw_text{text = text, surface = hub.surface, target = {hub.position.x, hub.position.y - 4},
    forces = {force}, color = color or {r = 1, g = 0.35, b = 0.2}, scale = 2.2, alignment = "center", time_to_live = 240}
end

-- Mitglied des Verbands zum Hub (nil = Einzelschiff) und wie viele Schiffe noch kämpfen
local function member_of(entry, hub)
  local alive, mem = 0, nil
  for _, m in pairs(entry.fleet and entry.fleet.members or {}) do
    if not m.down then alive = alive + 1 end
    if m.hub == hub then mem = m end
  end
  return mem, entry.fleet and alive or 1
end

-- Hubs, die beobachtet werden: Einzelschiff = Hub der Plattform, Verband = Hub jedes kämpfenden Schiffs
local function hubs_of(platform, entry)
  local out = {}
  if entry.fleet then
    for _, m in pairs(entry.fleet.members) do
      if not m.down and m.hub and m.hub.valid then out[#out + 1] = m.hub end
    end
  elseif platform.hub and platform.hub.valid then
    out[1] = platform.hub
  end
  return out
end

-- Fläche eines Verbands-Schiffs (nil = ganze Plattform)
local function area_of(m)
  return m and {{m.at.x - m.r, m.at.y - m.r}, {m.at.x + m.r, m.at.y + m.r}} or nil
end

local function class_index(entry)
  local def = config.SHIPS[entry.kind] or {}
  return config.CLASS_INDEX[def.size_class or def.class or ""] or 3
end

-- Hub-Leben (Anteil), ab dem eine Variante auslöst (User 2026-12-08: „Verstärkung bei 60 %“, sonst 30 %)
local function trigger_at(kind)
  local v = cfg()[kind]
  return v and v.at or cfg().at
end

-- Gewichtet aus `list` (Namen) würfeln
local function weighted(list)
  local w, total = cfg().weights, 0
  for _, kind in pairs(list) do total = total + (w[kind] or 0) end
  if total <= 0 then return end
  local r = math.random() * total
  for _, kind in pairs(list) do
    r = r - (w[kind] or 0)
    if r <= 0 then return kind end
  end
  return list[#list]
end

-- Zu Kampfbeginn: hat dieses Schiff ein Ereignis (Chance config.EMERGENCY.chance) und welches? false = keines.
local function roll_pending()
  if storage.nh_emg_force then return storage.nh_emg_force end  -- Test (Remote emergency)
  if math.random() >= cfg().chance then return false end
  local list = {}
  for kind in pairs(cfg().weights) do list[#list + 1] = kind end
  table.sort(list)
  return weighted(list) or false
end

-- Beim Auslösen: die gewürfelte Variante, wenn sie zum Schiff passt, sonst eine passende, deren Schwelle `hp`
-- schon erreicht ist (z. B. Flucht gewürfelt, aber keine Triebwerke mehr)
local function pool(platform, entry, m, alone, want, hp)
  if storage.nh_emg_force then return want or storage.nh_emg_force end
  local w = cfg().weights
  local def = config.SHIPS[entry.kind] or {}
  local hive = platform.force.name == config.FORCE
  local faction = def.faction ~= nil
  local station = entry.station or (entry.fleet and entry.fleet.station)
  local ok = {recharge = true, berserk = true}
  if not station then
    if alone then
      ok.ransom = true
      ok.escape = platform.surface.count_entities_filtered{area = area_of(m), type = THRUSTER, limit = 1} > 0
      ok.surrender = hive
      ok.reinforce = hive and not faction
    end
  else
    ok.reinforce = hive and not faction
  end
  if config.opt("boarding") and (hive or faction) then ok.boarding = true end
  -- Wanderer: kein Lösegeld (verriete seine Beute), keine Flucht – er kämpft bis zum Ende
  if platform.force.name == "nh-wanderer" then
    ok.boarding, ok.surrender, ok.ransom, ok.escape = nil, nil, nil, nil
  end
  if want and ok[want] then return want end
  local list = {}
  for kind in pairs(ok) do
    if (w[kind] or 0) > 0 and hp < trigger_at(kind) then list[#list + 1] = kind end
  end
  table.sort(list)
  return weighted(list)
end

local function tell(force, key, ...)
  config.tell(force, {"nomad-hive.emergency-" .. key, ...})
end

-- ===== Lösegeld: Funk-Fenster =====
local function close_windows(force)
  for _, p in pairs(force.connected_players) do
    local w = p.gui.screen[WIN]
    if w then w.destroy() end
  end
end

local function loot_caption(items)
  local parts = {}
  for i = 1, math.min(8, #items) do
    local it = items[i]
    parts[#parts + 1] = string.format("[item=%s,quality=%s]×%d", it.name, it.quality or "normal", it.count)
  end
  return #parts > 0 and table.concat(parts, " ") or "—"
end

local function open_window(player, platform, rec, key)
  local old = player.gui.screen[WIN]
  if old then old.destroy() end
  local frame = player.gui.screen.add{type = "frame", name = WIN, direction = "vertical", caption = {"nomad-hive.emergency-ransom-title"}}
  config.place_radio(player, frame, 460)
  local inner = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  inner.style.maximal_width = 420
  local l = inner.add{type = "label", caption = {"nomad-hive.emergency-ransom-says", platform.name}}
  l.style.single_line = false
  local items = inner.add{type = "label", caption = loot_caption(rec.loot)}
  items.style.single_line = false
  inner.add{type = "label", name = "nh_left", caption = {"nomad-hive.emergency-ransom-left",
    math.max(0, math.ceil((rec.until_tick - game.tick) / 60))}}
  local row = frame.add{type = "flow", direction = "horizontal"}
  row.style.horizontal_spacing = 8
  row.style.top_padding = 4
  row.add{type = "button", style = "green_button", caption = {"nomad-hive.emergency-ransom-accept"},
    tags = {nh = "emg_ransom", fight = key, hub = rec.hub_id, yes = true}}
  local push = row.add{type = "empty-widget"}
  push.style.horizontally_stretchable = true
  row.add{type = "button", style = "red_button", caption = {"nomad-hive.emergency-ransom-decline"},
    tags = {nh = "emg_ransom", fight = key, hub = rec.hub_id, yes = false}}
end

-- Lösegeld: Beute des Schiffs × loot, dazu Hive-Kerne (Fraktionen/Kopfgeldjäger ohne Kerne)
local function ransom_loot(platform, entry, m, other)
  local c = cfg().ransom
  local items = emg.api.ship_loot(m and m.kind or entry.kind, entry, other, true) or {}
  local out = {}
  for _, it in pairs(items) do
    local n = math.max(1, math.floor(it.count * c.loot + 0.5))
    out[#out + 1] = {name = it.name, count = n, quality = it.quality}
  end
  for _, it in pairs(entry.loot or {}) do out[#out + 1] = it end
  table.sort(out, function(x, y) return x.count > y.count end)
  return out
end

-- Gegner gibt auf / zahlt / flieht: Kampf zu Ende, Schiff weg (k, f aus der Kampfliste)
local function leave(k, f, platform, other, key, ...)
  emg.api.end_fight(k, f, nil)
  close_windows(other.force)
  tell(other.force, key, platform.name, ...)
  ships.remove(platform)
end

-- Druckwelle der Selbstzerstörung: zufällige Gebäude des Spielerschiffs nehmen Schaden
local function shockwave(platform, other)
  local c = cfg().scuttle
  local list = other.surface.find_entities_filtered{force = other.force, type = {"wall", "gate", "ammo-turret",
    "electric-turret", "fluid-turret", "assembling-machine", "container", "inserter", "transport-belt", "pipe",
    "electric-pole", "solar-panel", "accumulator", "thruster", "asteroid-collector", "furnace", "lamp"}}
  if #list == 0 then return end
  for _ = 1, c.hits do
    local e = list[math.random(1, #list)]
    if e and e.valid and e.is_entity_with_health then
      other.surface.create_entity{name = "big-explosion", position = e.position}
      e.damage(c.damage, platform.force, "explosion")
    end
  end
end

-- Hub fällt sofort (Kapitulation/Selbstzerstörung) über die normalen Wege von combat.tick/fleet_tick
local function knock_out(platform, entry, hub, m)
  if m and not m.real and hub.valid then
    storage.nh_fleet_down = storage.nh_fleet_down or {}
    storage.nh_fleet_down[hub.unit_number] = true
  else
    storage.nh_hub_down = storage.nh_hub_down or {}
    storage.nh_hub_down[platform.index] = true
  end
end

local function start(k, f, platform, other, entry, hub, m, alone, kind)
  local c = cfg()
  local rec = f.emg[hub.unit_number]
  rec.kind, rec.started = kind, game.tick
  local name = platform.name
  if kind == "recharge" then
    local n = shields.emergency_charge(platform.surface, platform.force, area_of(m), c.recharge.share)
    rec.done = true
    tell(other.force, "recharge", name, n)
    say_at(hub, {"nomad-hive.emergency-recharge-short"}, other.force, {r = 0.4, g = 0.7, b = 1})
  elseif kind == "boarding" then
    local def = config.SHIPS[entry.kind] or {}
    if def.faction then
      emg.api.brood(f, platform, other, def)
      emg.api.brood(f, platform, other, def)
    else
      f.hangar_alive = platform.surface.count_entities_filtered{name = "nh-hangar"} > 0
      emg.api.board(f, other, {drones = c.boarding.drones,
        soldiers = c.boarding.soldiers + c.boarding.per_class * class_index(entry)})
    end
    rec.done = true
    tell(other.force, "boarding", name)
  elseif kind == "escape" then
    rec.until_tick = game.tick + c.escape.seconds * 60
    rec.area = area_of(m)
    tell(other.force, "escape", name, c.escape.seconds)
  elseif kind == "ransom" then
    rec.until_tick = game.tick + c.ransom.seconds * 60
    rec.loot = ransom_loot(platform, entry, m, other)
    rec.fight_key = k
    for _, p in pairs(other.force.connected_players) do open_window(p, platform, rec, k) end
    tell(other.force, "ransom", name, c.ransom.seconds)
  elseif kind == "scuttle" then
    rec.until_tick = game.tick + c.scuttle.seconds * 60
    tell(other.force, "scuttle", name, c.scuttle.seconds)
  elseif kind == "reinforce" then
    rec.until_tick = game.tick + c.reinforce.seconds * 60
    tell(other.force, "reinforce", name, c.reinforce.seconds)
  elseif kind == "berserk" then
    storage.nh_rage = storage.nh_rage or {}
    storage.nh_rage[platform.index] = game.tick + c.berserk.seconds * 60
    rec.until_tick = storage.nh_rage[platform.index]
    tell(other.force, "berserk", name, c.berserk.seconds)
  elseif kind == "surrender" then
    rec.done = true
    entry.wreck_sure = true
    -- Zusatzbeute (Beute × loot insgesamt; der normale Teil kommt mit dem Sieg)
    local extra = {}
    for _, it in pairs(emg.api.ship_loot(m and m.kind or entry.kind, entry, other, true) or {}) do
      local n = math.floor(it.count * (c.surrender.loot - 1) + 0.5)
      if n > 0 then extra[#extra + 1] = {name = it.name, count = n, quality = it.quality} end
    end
    if #extra > 0 and other.hub and other.hub.valid then lootfly.send(other.hub, extra, nil, f.side and f.side[other.index]) end
    tell(other.force, "surrender", name)
    knock_out(platform, entry, hub, m)
  end
end

-- Laufende Variante weiterführen; true = Kampf beendet
local function run(k, f, platform, other, entry, hub, m, alive, rec)
  local c = cfg()
  if rec.done or not rec.until_tick then return false end
  local left = rec.until_tick - game.tick
  if rec.kind == "escape" then
    if platform.surface.count_entities_filtered{area = rec.area, type = THRUSTER, force = platform.force, limit = 1} == 0 then
      rec.done = true
      tell(other.force, "escape-stopped", platform.name)
      say_at(hub, {"nomad-hive.emergency-escape-stopped-short"}, other.force, {r = 0.4, g = 1, b = 0.4})
    elseif left <= 0 then
      leave(k, f, platform, other, "escaped")
      return true
    end
  elseif rec.kind == "ransom" then
    for _, p in pairs(other.force.connected_players) do
      local w = p.gui.screen[WIN]
      local l = w and w.children[1] and w.children[1].nh_left
      if l then l.caption = {"nomad-hive.emergency-ransom-left", math.max(0, math.ceil(left / 60))} end
    end
    if left <= 0 then emg.decline(f, rec, platform, other) end
  elseif rec.kind == "scuttle" then
    if left <= 0 then
      rec.done = true
      shockwave(platform, other)
      sound(other.force, "utility/alert_destroyed")
      tell(other.force, "scuttled", platform.name)
      -- keine Beute: Verbands-Schiff einzeln (fleet_tick), letztes/einziges Schiff ganz (combat.tick)
      if m then m.scuttled = true end
      if alive <= 1 then entry.scuttled = true end
      knock_out(platform, entry, hub, m)
    end
  elseif rec.kind == "reinforce" then
    if left <= 0 then
      rec.done = true
      local cls = config.CLASSES[math.max(1, class_index(entry) - c.reinforce.down)]
      local kind = config.resolve("class:" .. cls)
      local loc = platform.space_location and platform.space_location.name
      local p = kind and loc and ships.spawn(kind, loc, other.force)
      if p and p.valid then tell(other.force, "reinforce-arrived", p.name, platform.name) end
    end
  elseif rec.kind == "berserk" then
    if left <= 0 then rec.done = true end
  end
  return false
end

-- Lösegeld abgelehnt oder Zeit um: Fenster zu, Letztes Gefecht
function emg.decline(f, rec, platform, other)
  rec.done = true
  close_windows(other.force)
  local s = cfg().berserk.seconds
  storage.nh_rage = storage.nh_rage or {}
  storage.nh_rage[platform.index] = game.tick + s * 60
  tell(other.force, "ransom-declined", platform.name, s)
end

-- Je Kampf-Takt (combat.tick) für die KI-Seite `platform` gegen das Spielerschiff `other`. true = Kampf beendet.
function emg.tick(k, f, platform, other, entry)
  if not config.opt("emergency") or entry.civil or entry.trader then return false end
  f.emg = f.emg or {}
  f.open = f.open or {}
  for _, hub in pairs(hubs_of(platform, entry)) do
    local id = hub.unit_number
    local m, alive = member_of(entry, hub)
    local cover, _, peak = emg.api.hub_cover(platform, hub)
    local armed = emg.api.hub_armed(platform, hub)
    local share = emg.api.hub_damage_share(cover, armed)
    -- Ohne Schilde: erst ab halbem Hub-Leben „offen“ (sonst gleich zu Kampfbeginn)
    local open = share > 0 and ((peak or 0) > 0 or not armed or hub.health < hub.max_health * 0.5)
    if open ~= (f.open[id] or false) then
      f.open[id] = open
      if open then
        tell(other.force, "hub-open", platform.name)
        sound(other.force, "utility/new_objective")
        say_at(hub, {"nomad-hive.emergency-hub-open-short"}, other.force)
      elseif f.emg[id] and f.emg[id].kind then
        say_at(hub, {"nomad-hive.emergency-hub-closed-short"}, other.force, {r = 0.4, g = 0.7, b = 1})
      end
    end
    -- Ein Ereignis je Schiff (User 2026-12-08: „nur 1 Event bei jedem Schiff, 65 % Chance“): beim ersten Blick
    -- gewürfelt, ausgelöst, wenn das Hub-Leben unter die Schwelle der Variante fällt
    -- je Hub EIN Zustand über alle Kämpfe (zwei Spielerschiffe gegen ein Hive-Schiff = zwei Kämpfe, aber ein Ereignis)
    storage.nh_emg = storage.nh_emg or {}
    local rec = storage.nh_emg[id]
    if not rec then
      rec = {hub_id = id, hub = hub, pending = roll_pending()}
      storage.nh_emg[id] = rec
    end
    f.emg[id] = rec
    if rec.kind then
      if run(k, f, platform, other, entry, hub, m, alive, rec) then return true end
    elseif rec.pending then
      local hp = hub.health / hub.max_health
      if hp < trigger_at(rec.pending) or storage.nh_emg_force and open then
        local kind = pool(platform, entry, m, alive <= 1, rec.pending, hp)
        rec.pending = false
        if kind then start(k, f, platform, other, entry, hub, m, alive <= 1, kind) end
        if not emg.api.fights()[k] then return true end
      end
    end
  end
  return false
end

-- Nachladen × mult im Letzten Gefecht (combat may_fire)
function emg.rage_mult(platform)
  local t = storage.nh_rage and storage.nh_rage[platform.index]
  if t and game.tick < t then return cfg().berserk.mult end
  return 1
end

-- Für die Gefechtsleiste: laufende Variante am Hub (kind, Sekunden übrig) oder nil
function emg.status(f, hub)
  local rec = f and f.emg and hub and hub.valid and f.emg[hub.unit_number]
  if not (rec and rec.kind) then return end
  local left = rec.until_tick and math.max(0, math.ceil((rec.until_tick - game.tick) / 60)) or nil
  if rec.done and rec.kind ~= "berserk" then return {kind = rec.kind, done = true} end
  if rec.kind == "berserk" and (left or 0) <= 0 then return {kind = rec.kind, done = true} end
  return {kind = rec.kind, left = left}
end

-- Kampf vorbei: offene Lösegeld-Fenster schließen, Zustände zerstörter Hubs vergessen
function emg.on_end(f)
  for id, rec in pairs(storage.nh_emg or {}) do
    if not (rec.hub and rec.hub.valid) then storage.nh_emg[id] = nil end
  end
  for _, p in pairs{f.a, f.b} do
    if p.valid and not config.is_ai(p.force) then close_windows(p.force) end
  end
  for _, p in pairs{f.a, f.b} do
    if p.valid and storage.nh_rage then storage.nh_rage[p.index] = nil end
  end
end

-- Lösegeld annehmen (yes) oder ablehnen; k = Kampf, hub_id = Hub mit dem Angebot. false = Angebot gilt nicht mehr.
function emg.answer(k, hub_id, yes, player_index)
  local f = emg.api.fights()[k]
  local rec = f and f.emg and f.emg[hub_id]
  if not (rec and rec.kind == "ransom" and not rec.done) then return false end
  local platform, other = f.a, f.b
  if not config.is_ai(platform.force) then platform, other = f.b, f.a end
  if not (platform.valid and other.valid) then return false end
  if yes then
    rec.done = true
    if other.hub and other.hub.valid then lootfly.send(other.hub, rec.loot, nil, f.side and f.side[other.index]) end
    local player = player_index and game.get_player(player_index)
    leave(k, f, platform, other, "ransom-paid", player and player.name or "", loot_caption(rec.loot))
  else
    emg.decline(f, rec, platform, other)
  end
  return true
end

function emg.on_click(event)
  local el = event.element
  if not (el and el.valid and el.tags and el.tags.nh == "emg_ransom") then return false end
  if not emg.answer(el.tags.fight, el.tags.hub, el.tags.yes, event.player_index) then
    local player = game.get_player(event.player_index)
    if player.gui.screen[WIN] then player.gui.screen[WIN].destroy() end
  end
  return true
end

return emg
