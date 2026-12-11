-- Händler (User, 2026-12-03: „ein Trader, der zufällig spawnt, ein krass großes Schiff hat und zufälliges Zeug
-- gegen Gebäude in guter Qualität handelt“). Entscheidungen des Users: Bezahlung gemischt (Platten/Bauteile und bei
-- guter Qualität Hive-Kerne/-Daten), Handeln über ein Fenster, selten und länger (alle 3–4 h, bleibt ~1 h),
-- angreifbar – zerstört ist er für immer weg; beim ersten Auftauchen eine freundliche Meldung.
--
-- Technisch ein Schiff der Hive-Force mit entry.trader (ships.data): Der Schiffskampf (automatisches Feuer,
-- unbegrenzte Munition, Hub-Sieg, Beute, Plündern) gilt unverändert; er greift aber nie selbst an (attacker = false).
-- Angebote je Force und Besuch, gekauft wird aus dem Hub eines eigenen Schiffs am selben Ort, die Ware fliegt hinein.

local config = require("scripts.config")
local lootpool = require("scripts.loot-pool")
local reputation = require("scripts.reputation")
local intel = require("scripts.intel")
local ships = require("scripts.hive-ships")
local combat = require("scripts.combat")
local lootfly = require("scripts.loot-fly")
local loottab = require("scripts.loot-tab")
local progress = require("scripts.progress")

local trader = {}

local WIN = "nh_trader"

local function state()
  storage.nh_trader = storage.nh_trader or {offers = {}, hostile = {}}
  local st = storage.nh_trader
  if not st.next_at then
    local c = config.TRADER
    st.next_at = game.tick + config.ticks(math.random(c.first[1], c.first[2]) * 3600)
  end
  return st
end

local function target_forces()
  local list = {}
  for _, f in pairs(game.forces) do
    if ships.is_target_force(f) and #f.players > 0 then list[#list + 1] = f end
  end
  return list
end

-- ===== Werte: grobe Rohstoff-Kosten je Gegenstand (Rezepte rekursiv), zwischengespeichert =====
local value = lootpool.value  -- scripts/loot-pool.lua (gemeinsam mit Überfällen/Bergungsgut)

-- Waren, die die Force herstellen kann (freigeschaltete Rezepte), nach Art (User 2026-12-03: „mehrheitlich
-- verschiedene Gebäude; Greifarme und so mehr als 20 Stück; gern Nomad-Böden, Waffen, Kasernen – gut, eher teuer“):
-- big = große Gebäude, bulk = Kleinzeug (Stapel ≥ 50), tiles = Böden, gear = Module/Rüstung/Ausrüstung/Waffen,
-- ammo = Munition. Eigene nh-Gegenstände kommen nur über die Sonderware (config.TRADER.specials).
local GEAR = {module = true, armor = true, gun = true, capsule = true}
local function pools(force)
  local p = {big = {}, bulk = {}, tiles = {}, gear = {}, ammo = {}}
  local seen = {}
  for name, recipe in pairs(force.recipes) do
    if recipe.enabled and not recipe.prototype.hidden and not name:find("recycling", 1, true)
      and not name:find("barrel", 1, true) then
      for _, pr in pairs(recipe.products) do
        local item = pr.type == "item" and prototypes.item[pr.name]
        if item and not seen[pr.name] and not item.hidden and item.type ~= "space-platform-starter-pack"
          and not (item.flags and item.flags.spawnable) and not pr.name:find("^nh%-")
          -- ERM-Einheiten/-Gebäude nur als Sonderware (sonst fluteten ihre Rezepte das Angebot)
          and not pr.name:find("^enemy_erm_") and not pr.name:find("^erm_")
          and not pr.name:find("--controllable--", 1, true) then
          seen[pr.name] = true
          local list
          if item.place_result then
            list = item.stack_size >= 50 and p.bulk or p.big
          elseif item.place_as_tile_result then list = p.tiles
          elseif item.place_as_equipment_result or GEAR[item.type] then list = p.gear
          elseif item.type == "ammo" then list = p.ammo end
          if list and (list ~= p.big or value(pr.name) >= config.TRADER.min_value) then list[#list + 1] = item end
        end
      end
    end
  end
  for _, l in pairs(p) do table.sort(l, function(a, b) return a.name < b.name end) end
  return p
end

local function pick_weighted(list)
  local total = 0
  for _, e in pairs(list) do total = total + e[2] end
  local r = math.random() * total
  for _, e in pairs(list) do
    r = r - e[2]
    if r <= 0 then return e[1] end
  end
  return list[#list][1]
end

-- Qualität: besser mit dem Fortschritt der Force (Stufe 0–8).
local function pick_quality(tier)
  local list = {}
  for _, q in pairs(config.TRADER.quality) do
    if prototypes.quality[q[1]] then list[#list + 1] = {q[1], q[2] + (q[3] or 0) * tier} end
  end
  if #list == 0 then return "normal" end
  return pick_weighted(list)
end

local function nice(n)
  if n < 50 then return math.max(1, math.ceil(n)) end
  if n < 500 then return math.ceil(n / 10) * 10 end
  return math.ceil(n / 50) * 50
end

-- Zahlungsmittel, die die Force selbst herstellen kann (Grundplatten immer).
local function currencies(force)
  local list = {}
  for _, name in pairs(config.TRADER.currencies) do
    local r = force.recipes[name]
    if prototypes.item[name] and ((r and r.enabled) or name == "iron-plate" or name == "copper-plate") then
      list[#list + 1] = name
    end
  end
  return list
end

-- Preisanteil `price` (Rohwert) in eine Ware umrechnen: eine, deren Menge gut passt (20 … 4000 Stück).
local function pay_with(cur, price, exclude)
  local fits, best, bd = {}, nil, nil
  for _, name in pairs(cur) do
    if not exclude[name] then
      local n = price / value(name)
      if n >= 20 and n <= 4000 then fits[#fits + 1] = name end
      local d = math.abs(math.log(math.max(n, 0.01) / 300))
      if not bd or d < bd then best, bd = name, d end
    end
  end
  local name = #fits > 0 and fits[math.random(#fits)] or best
  if not name then return end
  return {name = name, count = nice(price / value(name))}
end

-- opts: count = {min, max} feste Menge (Massenware/Sonderware), value = Rohwert statt Rezeptwert,
-- hive = Mindestanteil Hive-Beute am Preis, normal = immer normale Qualität.
local function make_offer(force, tier, item, cur, opts)
  opts = opts or {}
  local c = config.TRADER
  local q = opts.normal and "normal" or pick_quality(tier)
  local qm = c.qmult[q] or 1
  local v = opts.value or value(item.name)
  local count
  if opts.count then
    count = nice(math.random(opts.count[1], opts.count[2]))
  else
    local budget = c.budget * (1 + tier) ^ c.budget_exp
    count = math.max(1, math.min(c.max_count, item.stack_size, math.floor(budget / (v * qm) + 0.5)))
  end
  -- Preisdeckel je Fortschritt (cap): erst Qualität senken, dann Menge; passt es nie, kein Angebot
  local cap = opts.cap
  if cap then
    local order = {"legendary", "epic", "rare", "uncommon", "normal"}
    local i = 1
    while order[i] ~= q and i < #order do i = i + 1 end
    while v * qm * count > cap and i < #order and not opts.normal do
      i = i + 1
      if prototypes.quality[order[i]] then q = order[i] qm = c.qmult[q] or 1 end
    end
    local floor_count = opts.count and opts.count[1] or 1
    while v * qm * count > cap and count > floor_count do count = math.max(floor_count, math.floor(count * 0.7)) end
    if v * qm * count > cap then return nil end
    count = nice(count)
  end
  -- Ruf bei Zivilen (scripts/reputation.lua): schlechter Ruf teurer, guter ein wenig billiger
  local price = v * qm * count * c.markup * reputation.price_factor(force)
  local costs = {}
  -- Gute Qualität kostet Hive-Beute (gibt Kernen und Daten einen Zweck)
  local share = 0
  if q == "legendary" or q == "epic" then share = 0.3 + math.random() * 0.2
  elseif q == "rare" and math.random() < 0.5 then share = 0.25
  elseif math.random() < 0.2 then share = 0.2 end
  if opts.hive then share = math.max(share, opts.hive + math.random() * 0.2) end
  if share > 0 then
    local hv = price * share
    local pv = opts.pay and prototypes.item[opts.pay] and c.pay_value and c.pay_value[opts.pay]
    if pv then
      -- ERM-Sonderware: Anteil in Fraktions-Items (Larven-Eier, Kristalle …) statt Hive-Beute
      costs[#costs + 1] = {name = opts.pay, count = math.max(1, math.min(c.max_hive * 5, math.ceil(hv / pv)))}
    elseif math.random() < 0.5 then
      costs[#costs + 1] = {name = "nh-hive-core", count = math.max(1, math.min(c.max_hive, math.ceil(hv / c.core_value)))}
    else
      costs[#costs + 1] = {name = "nh-hive-data", count = math.max(1, math.min(c.max_hive, math.ceil(hv / c.data_value)))}
    end
    price = price - hv
  end
  local used = {}
  local parts = price > c.split_at and 2 or 1
  for i = 1, parts do
    local part = parts == 2 and (i == 1 and price * 0.6 or price * 0.4) or price
    local p = pay_with(cur, part, used)
    if p then
      used[p.name] = true
      costs[#costs + 1] = p
    end
  end
  return {item = item.name, quality = q, count = count, costs = costs}
end

-- Gewichtet nach Wert (wertvolle Gebäude häufiger), ohne schon gewählte Untergruppen/Gegenstände.
-- `max_value`: nur Gegenstände bis zu diesem Rohwert je Stück (Preisdeckel).
local function pick_item(list, used_sub, taken, max_value)
  local cands = {}
  local function ok(item) return not taken[item.name] and (not max_value or value(item.name) <= max_value) end
  for _, item in pairs(list) do
    local sub = item.subgroup and item.subgroup.name or ""
    if ok(item) and not used_sub[sub] then cands[#cands + 1] = {item, math.sqrt(value(item.name))} end
  end
  if #cands == 0 then
    for _, item in pairs(list) do
      if ok(item) then cands[#cands + 1] = {item, math.sqrt(value(item.name))} end
    end
  end
  if #cands == 0 then return end
  local item = pick_weighted(cands)
  taken[item.name] = true
  used_sub[item.subgroup and item.subgroup.name or ""] = true
  return item
end

-- Sonderware (config.TRADER.specials): Nomad-Adern/-Antriebe/-Böden, Hive-Waffen, Kaserne, Schilde, Verbündete …
-- nur, was es gibt (Mods optional) und ab dem Fortschritt min_tier.
local function special_offer(force, tier, cur, taken, cap)
  local cands = {}
  for _, sp in pairs(config.TRADER.specials) do
    local hive_weapon = sp.name:find("^nh%-hive%-") and sp.name ~= "nh-hive-core" and sp.name ~= "nh-hive-data"
    if prototypes.item[sp.name] and not taken[sp.name] and tier >= (sp.min_tier or 0)
      and not (hive_weapon and not config.opt("trader-hive-weapons"))
      and (sp.value or value(sp.name)) * sp.count[1] <= cap * config.TRADER.special_over then
      cands[#cands + 1] = {sp, sp.weight or 10}
    end
  end
  if #cands == 0 then return end
  local sp = pick_weighted(cands)
  taken[sp.name] = true
  return make_offer(force, tier, prototypes.item[sp.name], cur,
    {count = sp.count, value = sp.value, hive = sp.hive or 0.4, normal = sp.normal, pay = sp.pay,
      cap = cap * config.TRADER.special_over})
end

local function make_offers(force)
  local p = pools(force)
  local cur = currencies(force)
  local tier = progress.tier(force)
  local list, taken, used_sub = {}, {}, {}
  local c = config.TRADER
  -- Preisdeckel: Budget je Angebot × max_over (Rohwert)
  local cap = c.budget * (1 + tier) ^ c.budget_exp * c.max_over
  local function add(o) if o then list[#list + 1] = o end end
  local function building()
    for _ = 1, 4 do
      local item = pick_item(p.big, used_sub, taken, cap)
      if not item then return end
      local o = make_offer(force, tier, item, cur, {cap = cap})
      if o then return o end
    end
  end
  -- 4 große Gebäude, 2 Sonderware, 1 Ausrüstung, 1 Massenware (fehlt eine Art: Gebäude)
  for _ = 1, c.slots.big do add(building()) end
  for _ = 1, c.slots.special or 1 do add(special_offer(force, tier, cur, taken, cap) or building()) end
  local g = pick_item(p.gear, used_sub, taken, cap)
  add(g and make_offer(force, tier, g, cur, {count = g.stack_size > 1 and c.gear_count or nil, cap = cap}) or building())
  local kinds = {}
  if #p.bulk > 0 then kinds[#kinds + 1] = "bulk" end
  if #p.tiles > 0 then kinds[#kinds + 1] = "tiles" end
  if #p.ammo > 0 then kinds[#kinds + 1] = "ammo" end
  local k = #kinds > 0 and kinds[math.random(#kinds)]
  -- Massenware nur aus Günstigem: Stückwert so, dass die Mindestmenge in den Deckel passt
  local m = k and pick_item(p[k], used_sub, taken, cap / c.bulk_count[k][1])
  add(m and make_offer(force, tier, m, cur, {count = c.bulk_count[k], cap = cap}) or building())
  -- Immer volle Auswahl (früh fehlen große Gebäude): mit Sonderware, Ausrüstung, Massenware auffüllen
  local want = c.slots.big + (c.slots.special or 1) + 2
  for _ = 1, 3 * want do
    if #list >= want then break end
    local r = math.random(3)
    local o
    if r == 1 then o = special_offer(force, tier, cur, taken, cap)
    elseif r == 2 then
      local gi = pick_item(p.gear, used_sub, taken, cap)
      o = gi and make_offer(force, tier, gi, cur, {count = gi.stack_size > 1 and c.gear_count or nil, cap = cap})
    else
      local kk = #kinds > 0 and kinds[math.random(#kinds)]
      local mi = kk and pick_item(p[kk], {}, taken, cap / c.bulk_count[kk][1])
      o = mi and make_offer(force, tier, mi, cur, {count = c.bulk_count[kk], cap = cap})
    end
    add(o)
  end
  -- Sonderangebot: ein zufälliges Angebot mit Rabatt auf alle Kosten (alter Preis bleibt für die Anzeige)
  if #list > 0 and c.sale then
    local o = list[math.random(#list)]
    local off = c.sale[1] + math.random() * (c.sale[2] - c.sale[1])
    o.sale = math.floor(off * 100 + 0.5)
    o.was = {}
    for _, cost in pairs(o.costs) do
      o.was[#o.was + 1] = {name = cost.name, count = cost.count}
      cost.count = math.max(1, math.floor(cost.count * (1 - o.sale / 100) + 0.5))
    end
  end
  return list
end

-- Beute beim Zerstören: sein Lager (Gebäude guter Qualität) und Hive-Kerne.
local function stock_loot(force)
  local out = {}
  for _, o in pairs(make_offers(force)) do out[#out + 1] = {name = o.item, count = o.count, quality = o.quality} end
  for _, o in pairs(make_offers(force)) do out[#out + 1] = {name = o.item, count = o.count, quality = o.quality} end
  out[#out + 1] = {name = "nh-hive-core", count = config.TRADER.loot_cores}
  return out
end

-- Das größte Kreuzer-Design (nach Ausdehnung) als Händlerschiff.
local kind_cache
local function trader_kind()
  -- eigene Händler-Kreuzer aus dem Generator (specialgen.py), sonst der größte Kreuzer
  local own = config.pick_design("trader", true)
  if own then return own end
  if kind_cache and config.SHIPS[kind_cache] then return kind_cache end
  local best, size
  for name, def in pairs(config.SHIPS) do
    if def.class == "cruiser" and not def.faction then
      local e = ships.extent(def)
      if not size or e > size or (e == size and name < best) then best, size = name, e end
    end
  end
  kind_cache = best or config.resolve("class:cruiser") or "warship"
  return kind_cache
end

local function loc_gps(location)
  return config.loc_name(location)
end

-- Händler erscheinen lassen; `location` optional (sonst ein Ort, an dem ein Spielerschiff steht).
function trader.spawn(location, for_force)
  local st = state()
  if st.dead then return nil, "dead" end
  if st.platform and st.platform.valid then return nil, "busy" end
  if not location then
    local spots = {}
    for _, f in pairs(target_forces()) do
      for _, p in pairs(f.platforms) do
        if p.valid and p.hub and p.space_location and not p.space_location.name:find("^nh%-hive") then
          spots[#spots + 1] = {location = p.space_location.name, force = f}
        end
      end
    end
    if #spots == 0 then return nil, "no-ship" end
    local s = spots[math.random(#spots)]
    location, for_force = s.location, s.force
  end
  local platform = ships.spawn(trader_kind(), location, nil, {title = config.TRADER.title, invader = true})
  if not platform then return nil, "failed" end
  local entry = ships.get(platform)
  entry.trader = true
  entry.attacker = false
  entry.ends_at = nil
  entry.loot = stock_loot(for_force or game.forces.player)
  st.platform = platform
  st.location = location
  st.leave_at = game.tick + math.max(config.TRADER.min_stay, config.ticks(config.TRADER.stay * 3600))
  st.warned = false
  st.offers = {}
  st.extras = {}
  st.hostile = {}
  st.intel_sold = {}
  st.visits = (st.visits or 0) + 1
  local minutes = math.ceil((st.leave_at - game.tick) / 3600)
  for _, f in pairs(target_forces()) do
    if not st.met then
      config.tell(f, {"nomad-hive.trader-first", platform.name, loc_gps(location), minutes}, {sound_path = "utility/new_objective"})
    else
      config.tell(f, {"nomad-hive.trader-arrived", platform.name, loc_gps(location), minutes}, {sound_path = "utility/new_objective"})
    end
  end
  st.met = true
  st.recalled = nil
  return platform
end

local function leave(st, message)
  local p = st.platform
  if p and p.valid then
    for _, f in pairs(target_forces()) do config.tell(f, {message, p.name, loc_gps(st.location)}) end
    ships.remove(p)
  end
  st.platform = nil
  st.offers = {}
  st.extras = {}
  local c = config.TRADER
  st.next_at = game.tick + config.ticks(math.random(c.every[1], c.every[2]) * 3600)
end

-- Knopf „Händler fortschicken“ (User, 2026-12-03): Er fliegt sofort weiter und kommt nach ungefähr recall Minuten
-- wieder (an einen Ort mit einem eigenen Schiff). Gibt "ok" oder einen Grund zurück.
function trader.dismiss(force)
  local st = state()
  local p = st.platform
  if not (p and p.valid) then return "none" end
  if combat.in_fight(p) then return "fighting" end
  leave(st, "nomad-hive.trader-dismissed")
  local c = config.TRADER
  st.next_at = game.tick + config.ticks(math.random(c.recall[1], c.recall[2]) * 3600)
  st.recalled = true
  return "ok"
end

-- Minuten bis zur Rückkehr nach dem Fortschicken (sonst nil: nächster Besuch bleibt eine Überraschung).
function trader.return_in()
  local st = storage.nh_trader
  if not (st and st.recalled and not st.dead and not (st.platform and st.platform.valid) and st.next_at) then return nil end
  return math.max(1, math.floor((st.next_at - game.tick) / 3600 / 5 + 0.5) * 5)
end

function trader.platform()
  local st = storage.nh_trader
  local p = st and st.platform
  return p and p.valid and p or nil
end

function trader.is_trader(platform)
  local entry = platform and platform.valid and ships.get(platform)
  return entry and entry.trader or false
end

-- Gewonnener Schiffskampf (combat.on_won): war es der Händler, ist er für immer weg.
function trader.on_won(force, entry)
  if not (entry and entry.trader) then return end
  local st = state()
  st.dead = true
  st.platform = nil
  for _, f in pairs(target_forces()) do config.tell(f, {"nomad-hive.trader-destroyed", force.name}) end
end

-- Jede Sekunde (control.lua).
function trader.tick()
  trader.pod_tick()
  local st = state()
  if st.dead then return end
  local p = st.platform
  if p then
    if not p.valid then
      -- geplündert/abgezogen über den Schiffskampf: nächster Besuch wie üblich
      leave(st, "nomad-hive.trader-left")
      return
    end
    -- Angriff erkennen: jede Force, die mit ihm kämpft, ist für diesen Besuch Feind
    for _, f in pairs(combat.list()) do
      local other = (f.a == p and f.b) or (f.b == p and f.a)
      if other and other.valid and not st.hostile[other.force.index] then
        st.hostile[other.force.index] = true
        config.tell(other.force, {"nomad-hive.trader-attacked", p.name})
      end
    end
    if not st.warned and game.tick >= st.leave_at - config.TRADER.warn * 3600 then
      st.warned = true
      for _, f in pairs(target_forces()) do config.tell(f, {"nomad-hive.trader-leaving", p.name, loc_gps(st.location),
        config.TRADER.warn}) end
    end
    if game.tick >= st.leave_at and not combat.in_fight(p) then leave(st, "nomad-hive.trader-left") end
    return
  end
  -- Ruf nach einem Sieg (Mission/Außenposten, scripts/missions.lua): immer an den Planeten des Sieges. Ist er schon da oder ausgeschaltet, verfällt der Ruf.
  local call = storage.nh_trader_call
  if call and game.tick >= call.tick + config.TRADER.call_delay * 60 then
    storage.nh_trader_call = nil
    if config.opt("trader") then
      local here
      for _, f in pairs(target_forces()) do
        for _, pl in pairs(f.platforms) do
          -- Schiff am Planeten oder noch am besiegten Platz (z. B. Vulkanus 2) → Händler kommt zum Planeten
          local at = pl.valid and pl.hub and pl.space_location and pl.space_location.name
          if at and (at == call.location or at == call.slot) then here = f end
        end
      end
      local ok
      -- auch ohne Schiff dort: er wartet am Planeten des Sieges (User: „kann er nicht zu Vulkanus fliegen, wenn niemand
      -- dort ist?“)
      ok = trader.spawn(call.location, here or target_forces()[1])
      if ok then
        for _, f in pairs(target_forces()) do config.tell(f, {"nomad-hive.trader-called"}) end
        return
      end
    end
  end
  if game.tick >= st.next_at and not config.opt("trader") then
    st.next_at = game.tick + config.ticks(10 * 3600)
  elseif game.tick >= st.next_at then
    local ok, why = trader.spawn()
    if not ok and why ~= "dead" then st.next_at = game.tick + config.ticks(10 * 3600) end
  end
end

-- ===== Landekapsel (User 2026-12-03): Kauf kommt im Bogen vom Händler und landet neben dem Hub =====
local POD_FALLBACK = 20 * 60  -- kommt der Aufschlag nicht an (Kapsel blockiert), nach dieser Zeit trotzdem liefern

local function pods()
  storage.nh_trade_pods = storage.nh_trade_pods or {}
  return storage.nh_trade_pods
end

local function unload(pod)
  local hub = pod.hub
  if not (hub and hub.valid) then return end
  local inv = hub.get_inventory(defines.inventory.hub_main)
  for _, it in pairs(pod.items) do
    local n = inv and inv.insert(it) or 0
    if n < it.count then
      hub.surface.spill_item_stack{position = hub.position, stack = {name = it.name, count = it.count - n,
        quality = it.quality}, enable_looted = true, allow_belts = false}
    end
  end
end

local function send_pod(own, items)
  local hub = own.hub
  local surface = hub.surface
  local a = math.random() * 2 * math.pi
  local target = {x = hub.position.x + math.cos(a) * 4, y = hub.position.y + math.sin(a) * 4}
  local from = {x = target.x + math.random(-20, 20), y = target.y - 70}
  surface.create_entity{name = "nh-trade-pod", position = from, target = target, speed = 0.5}
  local list = pods()
  list[#list + 1] = {hub = hub, surface = surface.index, target = target, items = items,
    due = game.tick + POD_FALLBACK}
end

-- Effekt "nh-trade-pod" (control.lua on_script_trigger_effect): passende Kapsel ausladen.
function trader.on_trigger(event)
  if event.effect_id ~= "nh-trade-pod" then return end
  local pos = event.target_position
  if not pos then return end
  local list = pods()
  local best, bd
  for i, pod in pairs(list) do
    if pod.surface == event.surface_index then
      local d = (pod.target.x - pos.x) ^ 2 + (pod.target.y - pos.y) ^ 2
      if not bd or d < bd then best, bd = i, d end
    end
  end
  if best then
    unload(list[best])
    table.remove(list, best)
  end
end

function trader.pod_tick()
  local list = storage.nh_trade_pods
  if not list then return end
  for i = #list, 1, -1 do
    if game.tick >= list[i].due then
      unload(list[i])
      table.remove(list, i)
    end
  end
end

-- ===== Fenster =====

-- Eigenes Schiff am Ort des Händlers (bevorzugt das, auf dem der Spieler steht).
local function own_ship(player, st)
  local here = player.surface.platform
  if here and here.valid and here.force == player.force and here.space_location
    and here.space_location.name == st.location and here.hub then return here end
  for _, p in pairs(player.force.get_space_platforms(st.location)) do
    if p.valid and p.hub then return p end
  end
end

local function offers_for(st, force)
  local list = st.offers[force.index]
  if not list then
    list = make_offers(force)
    st.offers[force.index] = list
  end
  return list
end

-- Bestand des ganzen Schiffs (User 2026-12-11: „Händler nimmt auch aus allen Kisten auf dem Schiff“): Hub, dann alle
-- Kisten (config.ship_inventories). Gleiche Aufrufe wie ein LuaInventory: get_item_count(item), remove{name, count, quality}.
local function ship_store(own)
  local invs = config.ship_inventories(own)
  local store = {}
  function store.get_item_count(item)
    local n = 0
    for _, inv in pairs(invs) do if inv.valid then n = n + inv.get_item_count(item) end end
    return n
  end
  function store.remove(spec)
    local got = 0
    for _, inv in pairs(invs) do
      if got >= spec.count then break end
      if inv.valid then got = got + inv.remove{name = spec.name, count = spec.count - got, quality = spec.quality} end
    end
    return got
  end
  return store
end

-- Mit `force`: auch das Beute-Lager zählt (Hive-Daten liegen dort, scripts/loot-tab.lua).
local function have(inv, name, force)
  local n = inv and inv.get_item_count({name = name, quality = "normal"}) or 0
  if force then n = n + loottab.count(force, name, "normal") end
  return n
end

-- Bezahlen: erst aus dem Schiff (Hub, Kisten), Rest aus dem Beute-Lager.
local function pay_costs(inv, force, costs)
  for _, c in pairs(costs) do
    local got = inv.remove{name = c.name, count = c.count, quality = "normal"}
    if got < c.count then loottab.take(force, c.name, c.count - got, "normal") end
  end
end

-- ===== Fraktionsware (User, 2026-12-05) =====
-- Je Force und Besuch: Kristall-Rabatt schon genutzt? Welche Zahlungsware gibt er für Organe (name, per = Stück je Organ)?
local function extras_for(st, force)
  st.extras = st.extras or {}
  local ex = st.extras[force.index]
  if not ex then
    ex = {}
    local c = config.TRADER.organ
    if c and prototypes.item[c.item] then
      local fits, all = {}, {}
      for _, name in pairs(currencies(force)) do
        local per = c.value / value(name)
        all[#all + 1] = {name = name, per = per}
        if per >= 0.2 and per <= 60 then fits[#fits + 1] = all[#all] end
      end
      local pick = #fits > 0 and fits[math.random(#fits)] or all[1]
      if pick then ex.organ = {name = pick.name, per = pick.per} end
    end
    st.extras[force.index] = ex
  end
  return ex
end

-- Organe → Zahlungsware: Stückzahl für `n` Organe.
local function organ_payout(ex, n)
  return ex.organ and math.floor(n * ex.organ.per) or 0
end

-- Kristalle einsetzen: alle noch nicht verkauften Angebote dieses Besuchs um `off` günstiger.
local function use_crystals(st, force, inv)
  local c = config.TRADER.crystal
  local ex = extras_for(st, force)
  if ex.discount or not (c and prototypes.item[c.item]) or have(inv, c.item) < c.count then return false end
  inv.remove{name = c.item, count = c.count, quality = "normal"}
  ex.discount = true
  for _, o in pairs(offers_for(st, force)) do
    if not o.sold then
      if not o.was then
        o.was = {}
        for _, cost in pairs(o.costs) do o.was[#o.was + 1] = {name = cost.name, count = cost.count} end
      end
      for _, cost in pairs(o.costs) do cost.count = math.max(1, math.floor(cost.count * (1 - c.off) + 0.5)) end
      o.crystal = true
    end
  end
  return true
end

local function icon(name, quality)
  return "[item=" .. name .. (quality and quality ~= "normal" and (",quality=" .. quality) or "") .. "]"
end

function trader.build(player)
  local old = player.gui.screen[WIN]
  local loc = old and old.location
  -- E/Esc schließt das Fenster (QoL 2026-12-11): beim Öffnen und beim sekündlichen Neubau wieder player.opened
  local focus = not old or player.opened == old
  if old then old.destroy() end
  local st = state()
  local p = trader.platform()
  if not p then return end
  local frame = player.gui.screen.add{type = "frame", name = WIN, direction = "vertical"}
  if loc then frame.location = loc else frame.auto_center = true end
  if focus then player.opened = frame end
  local title = frame.add{type = "flow", direction = "horizontal"}
  title.drag_target = frame
  title.add{type = "label", caption = p.name, style = "frame_title"}.drag_target = frame
  local drag = title.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.horizontally_stretchable = true
  drag.style.height = 24
  drag.style.minimal_width = 24
  drag.drag_target = frame
  title.add{type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
    tags = {nh = "trader_close"}}
  local inner = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  inner.style.minimal_width = 460
  local body = inner.add{type = "flow", direction = "vertical"}
  body.style.vertical_spacing = 6
  local greet = body.add{type = "label", caption = {"nomad-hive.trader-greeting"}}
  body.add{type = "label", caption = reputation.caption(player.force)}
  greet.style.single_line = false
  greet.style.font_color = {r = 0.75, g = 0.75, b = 0.75}
  local rest = math.max(0, math.ceil((st.leave_at - game.tick) / 3600))
  local head = body.add{type = "flow", direction = "horizontal"}
  head.style.vertical_align = "center"
  head.add{type = "label", caption = {"nomad-hive.trader-stays", loc_gps(st.location), rest}}
  local fill = head.add{type = "empty-widget"}
  fill.style.horizontally_stretchable = true
  head.add{type = "button", caption = {"nomad-hive.trader-dismiss"}, tooltip = {"nomad-hive.trader-dismiss-tooltip",
    config.TRADER.recall[1], config.TRADER.recall[2]}, tags = {nh = "trader_dismiss"}}
  if st.hostile[player.force.index] then
    body.add{type = "label", caption = {"nomad-hive.trader-refuses"}, style = "bold_red_label"}
    return
  end
  local own = own_ship(player, st)
  local inv = own and ship_store(own)
  if not own then
    body.add{type = "label", caption = {"nomad-hive.trader-no-ship"}, style = "bold_red_label"}.style.single_line = false
  else
    body.add{type = "label", caption = {"nomad-hive.trader-pays-from", own.name}}
    -- Spur kaufen (Bauplan Stufe 3, scripts/intel.lua): einmal je Besuch und Force
    local price = config.INTEL.trader_price
    local sold = st.intel_sold and st.intel_sold[player.force.index]
    local row = body.add{type = "flow", direction = "horizontal"}
    row.style.vertical_align = "center"
    row.style.horizontal_spacing = 8
    row.add{type = "label", caption = {"nomad-hive.trader-intel", price.name, price.count}}
    local push = row.add{type = "empty-widget"}
    push.style.horizontally_stretchable = true
    row.add{type = "button", caption = sold and {"nomad-hive.trader-intel-sold"} or {"nomad-hive.trader-intel-buy"},
      enabled = not sold and inv.get_item_count(price.name) >= price.count,
      tooltip = {"nomad-hive.trader-intel-tooltip"}, tags = {nh = "trader_intel"}}
  end
  local table_ = body.add{type = "table", column_count = 3, draw_horizontal_line_after_headers = true}
  table_.style.horizontal_spacing = 16
  table_.style.vertical_spacing = 6
  table_.add{type = "label", caption = {"nomad-hive.trader-col-goods"}, style = "caption_label"}
  table_.add{type = "label", caption = {"nomad-hive.trader-col-price"}, style = "caption_label"}
  table_.add{type = "empty-widget"}
  for i, o in pairs(offers_for(st, player.force)) do
    local item = prototypes.item[o.item]
    local quality = prototypes.quality[o.quality]
    local goods = table_.add{type = "label", caption = {"", icon(o.item, o.quality), " ", o.count, " × ",
      item and item.localised_name or o.item, quality and {"", " (", quality.localised_name, ")"} or ""}}
    local cost = table_.add{type = "flow", direction = "horizontal"}
    if o.sale then
      -- Sonderangebot (User, 2026-12-04): goldene Ware, Rabatt vor dem Preis, alter Preis im Tooltip
      goods.style.font_color = {r = 1, g = 0.8, b = 0.2}
      local was = {""}
      for _, w in pairs(o.was or {}) do was[#was + 1] = icon(w.name) .. " " .. w.count .. "  " end
      cost.add{type = "label", caption = {"nomad-hive.trader-sale", o.sale}, tooltip = {"nomad-hive.trader-sale-was", was},
        style = "bold_label"}.style.font_color = {r = 1, g = 0.8, b = 0.2}
    end
    if o.crystal and not o.sold and not o.sale then
      local was = {""}
      for _, w in pairs(o.was or {}) do was[#was + 1] = icon(w.name) .. " " .. w.count .. "  " end
      cost.add{type = "label", caption = {"nomad-hive.trader-crystal-off", math.floor(config.TRADER.crystal.off * 100 + 0.5)},
        tooltip = {"nomad-hive.trader-sale-was", was}, style = "bold_label"}.style.font_color = {r = 0.5, g = 0.8, b = 1}
    end
    local ok = own ~= nil and not o.sold
    for _, c in pairs(o.costs) do
      local enough = have(inv, c.name, player.force) >= c.count
      if not enough then ok = false end
      local l = cost.add{type = "label", caption = icon(c.name) .. " " .. c.count,
        tooltip = {"", prototypes.item[c.name].localised_name, ": ", have(inv, c.name, player.force), " / ", c.count}}
      if not enough then l.style.font_color = {r = 1, g = 0.35, b = 0.3} end
    end
    if o.sold then
      table_.add{type = "label", caption = {"nomad-hive.trader-sold"}, style = "bold_green_label"}
    else
      table_.add{type = "button", caption = {"nomad-hive.trader-buy"}, enabled = ok,
        style = ok and "green_button" or "button", tags = {nh = "trader_buy", offer = i}}
    end
  end
  -- Fraktionsware: Kristalle für Rabatt, Organe gegen Zahlungsware
  local cc, oc = config.TRADER.crystal, config.TRADER.organ
  local has_crystal = cc and prototypes.item[cc.item]
  local has_organ = oc and prototypes.item[oc.item]
  if not (has_crystal or has_organ) then return end
  local ex = extras_for(st, player.force)
  body.add{type = "line"}
  body.add{type = "label", caption = {"nomad-hive.trader-faction"}, style = "caption_label"}
  local ft = body.add{type = "table", column_count = 3}
  ft.style.horizontal_spacing = 16
  ft.style.vertical_spacing = 6
  if has_crystal then
    local n = have(inv, cc.item)
    local pct = math.floor(cc.off * 100 + 0.5)
    ft.add{type = "label", caption = {"nomad-hive.trader-crystal", icon(cc.item), cc.count, pct},
      tooltip = {"nomad-hive.trader-crystal-tooltip", cc.count, pct}}
    local l = ft.add{type = "label", caption = icon(cc.item) .. " " .. n .. " / " .. cc.count}
    if n < cc.count and not ex.discount then l.style.font_color = {r = 1, g = 0.35, b = 0.3} end
    if ex.discount then
      ft.add{type = "label", caption = {"nomad-hive.trader-crystal-used"}, style = "bold_green_label"}
    else
      local ok = own ~= nil and n >= cc.count
      ft.add{type = "button", caption = {"nomad-hive.trader-crystal-use"}, enabled = ok,
        style = ok and "green_button" or "button", tags = {nh = "trader_crystal"}}
    end
  end
  if has_organ and ex.organ then
    local n = have(inv, oc.item)
    local rate = organ_payout(ex, oc.step)
    ft.add{type = "label", caption = {"nomad-hive.trader-organ", icon(oc.item), oc.step, icon(ex.organ.name), rate},
      tooltip = {"nomad-hive.trader-organ-tooltip", prototypes.item[ex.organ.name].localised_name}}
    ft.add{type = "label", caption = icon(oc.item) .. " " .. n}
    local row = ft.add{type = "flow", direction = "horizontal"}
    local ok_step = own ~= nil and n >= oc.step and rate > 0
    row.add{type = "button", caption = {"nomad-hive.trader-organ-sell", oc.step}, enabled = ok_step,
      style = ok_step and "green_button" or "button", tags = {nh = "trader_organ", all = false}}
    local ok_all = own ~= nil and organ_payout(ex, n) > 0
    row.add{type = "button", caption = {"nomad-hive.trader-organ-sell-all", n, organ_payout(ex, n)}, enabled = ok_all,
      tags = {nh = "trader_organ", all = true}}
  end
end

function trader.open(player)
  if not trader.platform() then return end
  trader.build(player)
end

function trader.buy(player, i)
  local st = state()
  local p = trader.platform()
  if not p or st.hostile[player.force.index] then return end
  local o = offers_for(st, player.force)[i]
  local own = own_ship(player, st)
  if not (o and own and not o.sold) then return end
  local inv = ship_store(own)
  for _, c in pairs(o.costs) do
    if have(inv, c.name, player.force) < c.count then
      player.create_local_flying_text{text = {"nomad-hive.trader-cant-afford"}, create_at_cursor = true}
      return
    end
  end
  pay_costs(inv, player.force, o.costs)
  o.sold = true
  send_pod(own, {{name = o.item, count = o.count, quality = o.quality}})
  config.tell(player.force, {"nomad-hive.trader-bought", player.name, icon(o.item, o.quality), o.count, own.name})
  trader.build(player)
end

-- Kristall-Rabatt bzw. Organ-Verkauf aus dem Hub eines eigenen Schiffs am Ort (`player` oder für Tests `force`).
local function faction_action(force, own, kind, all, player)
  local st = state()
  if not trader.platform() or st.hostile[force.index] or not (own and own.valid and own.hub) then return "no" end
  local inv = ship_store(own)
  if kind == "crystal" then
    if not use_crystals(st, force, inv) then return "no" end
    config.tell(force, {"nomad-hive.trader-crystal-done", player and player.name or force.name,
      math.floor(config.TRADER.crystal.off * 100 + 0.5)})
    return "ok"
  end
  local oc = config.TRADER.organ
  local ex = extras_for(st, force)
  local n = have(inv, oc.item)
  if not all then n = math.min(n, oc.step) end
  local pay = organ_payout(ex, n)
  if n <= 0 or pay <= 0 then return "no" end
  inv.remove{name = oc.item, count = n, quality = "normal"}
  send_pod(own, {{name = ex.organ.name, count = pay, quality = "normal"}})
  config.tell(force, {"nomad-hive.trader-organ-sold", player and player.name or force.name, n, icon(oc.item),
    pay, icon(ex.organ.name), own.name})
  return "ok"
end

function trader.on_closed(event)
  local el = event.element
  if el and el.valid and el.name == WIN then el.destroy() end
end

-- Jede Sekunde: offene Fenster neu füllen (Bestand im Hub, Restzeit); Händler weg → Fenster zu.
function trader.gui_tick()
  for _, player in pairs(game.connected_players) do
    if player.gui.screen[WIN] then
      if trader.platform() then trader.build(player) else player.gui.screen[WIN].destroy() end
    end
  end
end

function trader.on_click(event, player)
  local tags = event.element.tags
  if tags.nh == "trader_close" then
    if player.gui.screen[WIN] then player.gui.screen[WIN].destroy() end
  elseif tags.nh == "trader_buy" then
    trader.buy(player, tags.offer)
  elseif tags.nh == "trader_intel" then
    local st = state()
    local own = own_ship(player, st)
    st.intel_sold = st.intel_sold or {}
    if own and not st.intel_sold[player.force.index] then
      local ok, why = intel.buy(player.force, ship_store(own))
      if ok then st.intel_sold[player.force.index] = true
      else player.create_local_flying_text{text = why == "price" and {"nomad-hive.trader-cant-afford"}
        or {"nomad-hive.job-no-slot"}, create_at_cursor = true} end
    end
    trader.build(player)
  elseif tags.nh == "trader_crystal" or tags.nh == "trader_organ" then
    local st = state()
    if faction_action(player.force, own_ship(player, st), tags.nh == "trader_crystal" and "crystal" or "organ",
      tags.all, player) ~= "ok" then
      player.create_local_flying_text{text = {"nomad-hive.trader-cant-afford"}, create_at_cursor = true}
    end
    trader.build(player)
  elseif tags.nh == "trader_dismiss" then
    local r = trader.dismiss(player.force)
    if r == "fighting" then player.print({"nomad-hive.trader-dismiss-fighting"}) end
    if player.gui.screen[WIN] then player.gui.screen[WIN].destroy() end
  elseif tags.nh == "trade" then
    trader.open(player)
  end
end

-- Für Tests: frische Angebote für eine Force würfeln (ohne Händler)
function trader.sample(force) return make_offers(force) end

function trader.status()
  local st = state()
  local p = trader.platform()
  return {dead = st.dead or false, ship = p and p.name, location = st.location, visits = st.visits or 0,
    next_in = st.next_at and math.ceil((st.next_at - game.tick) / 60), leave_in = p and math.ceil((st.leave_at - game.tick) / 60),
    offers = st.offers}
end

-- Für Tests: Kristalle einsetzen ("crystal") oder Organe verkaufen ("organ", all) ohne Spieler.
function trader.faction_for_test(force, kind, all)
  local st = state()
  local own
  for _, p in pairs(st.location and force.get_space_platforms(st.location) or {}) do
    if p.valid and p.hub then own = p break end
  end
  local r = faction_action(force, own, kind, all)
  return r, extras_for(st, force), offers_for(st, force)
end

function trader.buy_for_test(player_force, i)
  -- wie buy, aber ohne Spieler (headless): zahlt aus dem ersten Schiff am Ort
  local st = state()
  local own
  for _, p in pairs(player_force.get_space_platforms(st.location)) do if p.valid and p.hub then own = p break end end
  if not own then return "no-ship" end
  local o = offers_for(st, player_force)[i]
  if not o then return "no-offer" end
  local inv = ship_store(own)
  for _, c in pairs(o.costs) do if have(inv, c.name, player_force) < c.count then return "cant-afford" end end
  pay_costs(inv, player_force, o.costs)
  o.sold = true
  send_pod(own, {{name = o.item, count = o.count, quality = o.quality}})
  return "ok"
end

-- Bausteine für die Sonderhändel der Zivilschiffe (scripts/civil.lua)
trader.api = {store = ship_store, make_offer = make_offer, pools = pools, currencies = currencies, pick_item = pick_item, have = have,
  pay_costs = pay_costs, send_pod = send_pod, value = value, nice = nice}

return trader
