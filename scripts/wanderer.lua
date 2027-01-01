-- Der Wanderer (User 2026-12-07: „ab und zu ein mysteriöses Gigaschiff, das Missionen bringt“, „Attacke auf eigene
-- Gefahr“, „schon von Anfang an, seltene Missionen, angepasst auf Spielerstufe“).
-- Ein riesiges fremdes Schiff (Generator specialgen.py, Feld wanderer, Klasse "wanderer") taucht selten bei einem
-- Spielerschiff auf, bleibt eine Weile und bietet Elite-Missionen an: Stufe = Fortschritt + 1..2, immer lang, ein
-- Zwischenfall mehr, große Belohnung (Hive-Waffe, viele Hive-Kerne, gute Ware). Bezahlt wird mit Hive-Daten (früh
-- kostenlos). Eigene Force nh-wanderer (Waffenruhe mit allen); angreifen geht, er ist aber sehr stark. Wer ihn
-- angreift, sieht ihn lange nicht wieder.
-- storage.nh_wanderer = {next_at, ship = {platform, location, offers = {[force] = {...}}, attacked}, away_until}

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local sites = require("scripts.hive-sites")
local progress = require("scripts.progress")
local combat = require("scripts.combat")
local inv = require("scripts.invasions")

local wanderer = {}
local WIN = "nh_wanderer"

local function state()
  storage.nh_wanderer = storage.nh_wanderer or {}
  return storage.nh_wanderer
end

local function minutes(range) return config.ticks(math.random(range[1], range[2]) * 3600) end

function wanderer.force()
  local name = config.WANDERER.force
  local w = game.forces[name]
  if not w then
    w = game.create_force(name)
    for _, f in pairs(game.forces) do
      if f ~= w then w.set_cease_fire(f, true) f.set_cease_fire(w, true) end
    end
  end
  return w
end

function wanderer.on_force_created(force)
  local w = game.forces[config.WANDERER.force]
  if w and force ~= w then w.set_cease_fire(force, true) force.set_cease_fire(w, true) end
end

-- Spielerschiffe im Orbit eines echten Planeten (nicht über Hive-Plätzen)
local function spots()
  local out = {}
  for _, f in pairs(game.forces) do
    if ships.is_target_force(f) and #f.players > 0 then
      for _, p in pairs(f.platforms) do
        local loc = p.valid and p.hub and p.space_location and p.space_location.name
        if loc and not loc:find("^nh%-hive") then out[#out + 1] = {location = loc, force = f} end
      end
    end
  end
  return out
end

-- Elite-Angebote für `force`: Stufe nach Fortschritt, Planet mit freiem Platz, den die Force erreichen kann.
local function make_offers(force)
  local W = config.WANDERER
  local base = progress.tier(force)
  local planets = {}
  local seen = {}
  for _, m in pairs(config.SLOTS) do
    local pl = sites.planet_of(m)
    if not seen[pl] and force.is_space_location_unlocked(pl) then seen[pl] = true planets[#planets + 1] = pl end
  end
  table.sort(planets)
  if #planets == 0 then planets = {"nauvis"} end
  local out = {}
  for _ = 1, math.random(W.offers[1], W.offers[2]) do
    local tier = math.max(0, math.min(8, base + math.random(W.tier_add[1], W.tier_add[2])))
    local pay = {}
    local w = config.random_hive_weapon()
    if w then pay[#pay + 1] = {name = w, count = 1, quality = config.hive_weapon_quality(tier, W.weapon_bonus)} end
    pay[#pay + 1] = {name = "nh-hive-core", count = W.cores[1] + W.cores[2] * tier}
    for _ = 1, W.goods do
      local ok, items = pcall(inv.early_loot, force, nil)
      local mode = config.opt("loot-quality")
      for _, it in pairs(ok and items or {}) do
        if (mode == "progress" or mode == "full") and (it.quality == nil or it.quality == "normal") and prototypes.quality["rare"] then it.quality = "rare" end
        pay[#pay + 1] = it
      end
    end
    local price = math.max(0, W.price[1] + W.price[2] * tier)
    if base < W.free_below then price = 0 end
    out[#out + 1] = {planet = planets[math.random(#planets)], tier = tier, pay = pay, price = price}
  end
  return out
end

local function pay_icons(pay)
  local parts = {""}
  for i, it in ipairs(pay or {}) do
    if i <= 7 then
      parts[#parts + 1] = string.format("[item=%s,quality=%s]×%d ", it.name, it.quality or "normal", it.count)
    end
  end
  return parts
end

-- ===== Erscheinen und Abziehen =====

function wanderer.spawn(location, for_force)
  local st = state()
  if st.ship and st.ship.platform and st.ship.platform.valid then return nil, "already" end
  if not location then
    local list = spots()
    if #list == 0 then return nil, "no-ship" end
    local s = list[math.random(#list)]
    location, for_force = s.location, s.force
  end
  local design = config.pick_design("wanderer", true) or config.resolve("class:dreadnought")
  if not design then return nil, "no-design" end
  local W = config.WANDERER
  local quality = W.quality and prototypes.quality[W.quality] and W.quality or nil
  local platform = ships.spawn(design, location, nil,
    {title = "Wanderer", invader = true, force = wanderer.force(), quality = quality})
  if not platform then return nil, "failed" end
  local entry = ships.get(platform)
  entry.wanderer = true
  entry.attacker = false
  entry.toughness = W.toughness
  entry.ends_at = game.tick + minutes(W.stay)
  -- Beute, falls ihn jemand besiegt (auf eigene Gefahr; wird nirgends angezeigt)
  local best = W.kill_goods_quality and prototypes.quality[W.kill_goods_quality] and W.kill_goods_quality or nil
  local loot = {{name = "nh-hive-core", count = W.kill_cores}, {name = "nh-hive-data", count = W.kill_data},
    {name = "nh-ship-salvage", count = W.kill_salvage}}
  for _ = 1, W.kill_weapons do
    local w = config.random_hive_weapon()
    if w then loot[#loot + 1] = {name = w, count = 1, quality = best} end
  end
  local goods_force = for_force
  if not goods_force then
    for _, f in pairs(game.forces) do if ships.is_target_force(f) and #f.players > 0 then goods_force = f break end end
  end
  for _ = 1, goods_force and W.kill_goods or 0 do
    local ok, items = pcall(inv.early_loot, goods_force, nil)
    for _, it in pairs(ok and items or {}) do
      it.quality = best or it.quality
      loot[#loot + 1] = it
    end
  end
  entry.loot = loot
  st.ship = {platform = platform, location = location, offers = {}, since = game.tick}
  for _, f in pairs(game.forces) do
    if ships.is_target_force(f) and #f.players > 0 then
      if #f.get_space_platforms(location) > 0 then
        config.tell(f, {"nomad-hive.wanderer-arrived", config.loc_name(location), math.ceil((entry.ends_at - game.tick) / 3600)},
          {sound_path = "utility/new_objective"})
        for _, player in pairs(f.connected_players) do wanderer.open(player) end
      end
    end
  end
  return platform
end

local function close_all()
  for _, player in pairs(game.players) do
    local w = player.gui.screen[WIN]
    if w then w.destroy() end
  end
end

function wanderer.tick()
  if not config.opt("wanderer") then return end
  local st = state()
  local W = config.WANDERER
  local s = st.ship
  if s then
    local p = s.platform
    if p and p.valid and combat.in_fight(p) and not s.attacked then
      s.attacked = true
      close_all()
      for _, f in pairs(game.forces) do
        if ships.is_target_force(f) and #f.players > 0 then config.tell(f, {"nomad-hive.wanderer-attacked"}) end
      end
    end
    if not (p and p.valid and ships.get(p)) then
      -- abgezogen, besiegt oder Wrack
      close_all()
      st.ship = nil
      -- abgeschossen: kommt erst nach after_kill wieder (immer derselbe Wanderer)
      st.next_at = game.tick + minutes(st.killed and W.after_kill or s.attacked and W.after_attack or W.every)
      st.killed = nil
      if not s.attacked then
        for _, f in pairs(game.forces) do
          if ships.is_target_force(f) and #f.players > 0 then config.tell(f, {"nomad-hive.wanderer-left"}) end
        end
      end
    end
    return
  end
  st.next_at = st.next_at or game.tick + minutes(W.first)
  if game.tick >= st.next_at then
    if not wanderer.spawn() then st.next_at = game.tick + config.ticks(10 * 3600) end
  end
end

-- ===== Funk-Fenster =====

local function offers_for(force)
  local s = state().ship
  if not s then return {} end
  s.offers[force.index] = s.offers[force.index] or make_offers(force)
  return s.offers[force.index]
end

function wanderer.open(player)
  local old = player.gui.screen[WIN]
  if old then old.destroy() end
  local s = state().ship
  if not (s and s.platform and s.platform.valid) or s.attacked then return end
  local frame = player.gui.screen.add{type = "frame", name = WIN, direction = "vertical", caption = {"nomad-hive.wanderer-title"}}
  config.place_radio(player, frame, 560)
  local inner = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  inner.style.maximal_width = 520
  local l = inner.add{type = "label", caption = {"nomad-hive.wanderer-says-" .. math.random(1, 4)}}
  l.style.single_line = false
  l.style.font_color = {r = 0.8, g = 0.7, b = 1}
  local entry = ships.get(s.platform)
  if entry and entry.ends_at then
    inner.add{type = "label", caption = {"nomad-hive.civil-stays", math.max(1, math.ceil((entry.ends_at - game.tick) / 3600))}}
  end
  inner.add{type = "label", caption = {"nomad-hive.wanderer-head"}, style = "caption_label"}
  local free = sites.free_job_slots(player.force) > 0
  for i, o in ipairs(offers_for(player.force)) do
    local row = inner.add{type = "flow", direction = "horizontal"}
    row.style.vertical_align = "center"
    row.style.horizontal_spacing = 8
    local cap = {"nomad-hive.wanderer-line", config.loc_name(o.planet), o.tier, pay_icons(o.pay)}
    local lab = row.add{type = "label", caption = cap}
    lab.style.single_line = false
    lab.style.maximal_width = 360
    local push = row.add{type = "empty-widget"}
    push.style.horizontally_stretchable = true
    if o.taken then
      row.add{type = "label", caption = {"nomad-hive.job-taken"}}
    else
      row.add{type = "button", style = "green_button", enabled = free,
        caption = o.price > 0 and {"nomad-hive.wanderer-accept", o.price} or {"nomad-hive.wanderer-accept-free"},
        tooltip = free and {"nomad-hive.wanderer-accept-tooltip"} or {"nomad-hive.job-no-slot"},
        tags = {nh = "wanderer_take", offer = i}}
    end
  end
  local row = frame.add{type = "flow", direction = "horizontal"}
  row.style.horizontal_spacing = 8
  row.style.top_padding = 4
  row.add{type = "button", caption = {"nomad-hive.civil-view"}, tags = {nh = "wanderer_view"}}
  local push = row.add{type = "empty-widget"}
  push.style.horizontally_stretchable = true
  row.add{type = "button", style = "red_button", caption = {"nomad-hive.wanderer-attack"},
    tooltip = {"nomad-hive.wanderer-attack-tooltip"}, tags = {nh = "wanderer_attack"}}
  row.add{type = "button", caption = {"nomad-hive.bounty-close"}, tags = {nh = "wanderer_close"}}
end

-- Hive-Daten aus Hub, Kisten und Beute-Lager (trader.api)
local function pay_data(force, own, n)
  if n <= 0 then return true end
  local api = require("scripts.trader").api
  local hinv = own and own.valid and own.hub and api.store(own)
  if not hinv or api.have(hinv, "nh-hive-data", force) < n then return false end
  api.pay_costs(hinv, force, {{name = "nh-hive-data", count = n}})
  return true
end

local function own_ship(player, loc)
  local here = player.surface.platform
  if here and here.valid and here.force == player.force and here.space_location and here.space_location.name == loc then
    return here
  end
  for _, p in pairs(player.force.get_space_platforms(loc)) do if p.valid and p.hub then return p end end
end

-- Angebot `i` annehmen: Mission sofort öffnen (kein Satellit nötig – der Wanderer kennt den Ort).
function wanderer.take(force, i, player)
  local s = state().ship
  local o = s and offers_for(force)[i]
  if not o or o.taken then return nil, "gone" end
  local own = player and own_ship(player, s.location) or nil
  if not own then
    for _, p in pairs(force.get_space_platforms(s.location)) do if p.valid and p.hub then own = p end end
  end
  if not pay_data(force, own, o.price) then
    if player then player.create_local_flying_text{text = {"nomad-hive.trader-cant-afford"}, create_at_cursor = true} end
    return nil, "price"
  end
  local slot, why = sites.open_job(force, o.planet, o.tier, o.pay,
    {elite = true, client = s.platform.name, force = force.index})
  if not slot then return nil, why end
  o.taken = true
  local site = sites.get(slot)
  if site then site.origin = "wanderer" end
  force.unlock_space_location(sites.location(slot))
  config.tell(force, {"nomad-hive.wanderer-taken", player and player.name or "", config.loc_name(sites.location(slot)), o.tier},
    {sound_path = "utility/new_objective"})
  return slot
end

function wanderer.on_click(event)
  local el = event.element
  local nh = el and el.valid and el.tags and el.tags.nh
  if not (nh == "wanderer_take" or nh == "wanderer_view" or nh == "wanderer_attack" or nh == "wanderer_close") then
    return false
  end
  local player = game.get_player(event.player_index)
  local s = state().ship
  if nh == "wanderer_close" or not (s and s.platform and s.platform.valid) then
    local w = player.gui.screen[WIN]
    if w then w.destroy() end
    return true
  end
  if nh == "wanderer_take" then
    if wanderer.take(player.force, el.tags.offer, player) then
      for _, p in pairs(player.force.connected_players) do if p.gui.screen[WIN] then wanderer.open(p) end end
    end
  elseif nh == "wanderer_view" then
    player.force.chart_all(s.platform.surface)
    player.set_controller{type = defines.controllers.remote, surface = s.platform.surface, position = {0, 0}}
  elseif nh == "wanderer_attack" then
    local own = own_ship(player, s.location)
    if not own then
      player.create_local_flying_text{text = {"nomad-hive.civil-no-ship"}, create_at_cursor = true}
    else
      combat.engage(own, s.platform)
      local w = player.gui.screen[WIN]
      if w then w.destroy() end
    end
  end
  return true
end

function wanderer.status()
  local st = state()
  local s = st.ship
  return {next_in = st.next_at and math.max(0, st.next_at - game.tick) or nil,
    here = s and s.platform and s.platform.valid and s.location or nil, attacked = s and s.attacked,
    platform = s and s.platform and s.platform.valid and s.platform.index or nil}
end

return wanderer
