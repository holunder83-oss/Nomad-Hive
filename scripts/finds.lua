-- Funde auf Hive-Plätzen (Bauplan docs/plan-zivil-intel.md Stufe 4, User 2026-12-05: „man kann die Oberfläche
-- erkunden, dort liegen weitere Funde – Dörfer, Wracks, Lager …“).
-- Beim Öffnen einer Mission würfelt finds.roll 1–3 Funde abseits der Basis (Stelle wird gemerkt, nichts gebaut).
-- Gebaut wird ein Fund erst, wenn eine Spieler-Force seine Stelle kartiert hat (Satellit steuern, Radar, Landung):
-- dann Kartenmarke + Meldung. Arten (config.FINDS.kinds):
--   village   Dorf (Zivil): Markt mit Waren gegen Hive-Beute; manchmal belagert – überlebt es, steigt der Ruf
--   crash     Absturzstelle: Wrack mit Bergungsgut und Überlebenden (Soldaten für die Kaserne)
--   camp      Lager/Ruine: Kisten mit Zufallsbeute, manchmal von Hive-Geschützen bewacht
--   brood     Hive-Brutstätte: wächst alle paar Minuten um ein Geschütz – früh zerstören (Beute beim Fall)
--   ore       reiches Erzfeld (Erz des Planeten)
--   beacon    Funkbake: hingehen (Figur in der Nähe) → Spur im Spurenbuch
--   smuggler  Schmuggler-Versteck = Schwarzmarkt der Piraten (User 2026-12-07: „guter Loot, aber teuer, weil Piraten“):
--             Markt mit guter Ware (Hive-Waffe, Gebäude in hoher Qualität) gegen viel Hive-Beute; bei schlechtem Ruf
--             häufiger und billiger („unter Gaunern“), bei gutem teurer. Ihr Lager (Kisten) ist von Piraten-Geschützen
--             bewacht – wer nicht zahlen will, plündert.

local config = require("scripts.config")
local troops = require("scripts.hive-troops")
local sites = require("scripts.hive-sites")
local intel = require("scripts.intel")
local reputation = require("scripts.reputation")
local inv = require("scripts.invasions")
local ships = require("scripts.hive-ships")
local progress = require("scripts.progress")
local trader = require("scripts.trader")
local loottab = require("scripts.loot-tab")

local finds = {}

-- Erze je Planet (Plätze heißen <planet>-<n>); Aquilo/unbekannt: Stein
local ORES = {nauvis = {"iron-ore", "copper-ore", "coal", "stone", "uranium-ore"},
  vulcanus = {"tungsten-ore", "calcite", "coal"}, gleba = {"stone"}, fulgora = {"scrap"}}

local function forces()
  local out = {}
  for _, f in pairs(game.forces) do if ships.is_target_force(f) then out[#out + 1] = f end end
  return out
end

local function weighted(list)
  local total = 0
  for _, e in pairs(list) do total = total + e[2] end
  local r = math.random() * total
  for _, e in pairs(list) do
    r = r - e[2]
    if r <= 0 then return e[1] end
  end
  return list[#list][1]
end

-- Hat irgendeine Spieler-Force schlechten Ruf? (Schmuggler zeigen sich nur dann)
local function bad_rep()
  for _, f in pairs(forces()) do if reputation.get(f) < -10 then return true end end
  return false
end

-- Funde für die frisch geöffnete Mission auf Platz `m` würfeln (sites.on_opened).
function finds.roll(m, site)
  if not (site and site.base_at and config.opt("finds")) then return end
  local c = config.FINDS
  local kinds = {}
  for _, k in pairs(c.kinds) do
    if k[1] == "smuggler" and bad_rep() then kinds[#kinds + 1] = {k[1], k[2] * 2} else kinds[#kinds + 1] = k end
  end
  local list = {}
  local n = math.random(c.count[1], c.count[2])
  local base_r = (site.no_land or 80) + c.margin
  for _ = 1, n do
    local a = math.random() * 2 * math.pi
    local d = base_r + math.random(c.spread[1], c.spread[2])
    list[#list + 1] = {kind = weighted(kinds), pos = {x = math.floor(site.base_at.x + math.cos(a) * d),
      y = math.floor(site.base_at.y + math.sin(a) * d)}, built = false,
      at = game.tick + math.random(c.appear[1] * 3600, c.appear[2] * 3600)}  -- taucht erst dann auf
  end
  site.finds = list
end

-- ===== Bauen =====

local function place(surface, name, pos, force, r)
  local p = surface.find_non_colliding_position(name, pos, r or 16, 1)
  return p and surface.create_entity{name = name, position = p, force = force}
end

local function loot_for(force, rolls, quality_up)
  local out = {}
  for _ = 1, rolls do
    local ok, items = pcall(inv.early_loot, force, nil)
    for _, it in pairs(ok and items or {}) do
      if quality_up and (it.quality == nil or it.quality == "normal") and prototypes.quality["rare"] then it.quality = "rare" end
      out[#out + 1] = it
    end
  end
  return out
end

local function fill(chest, items)
  local i = chest and chest.get_inventory(defines.inventory.chest)
  if not i then return end
  for _, it in pairs(items) do pcall(i.insert, {name = it.name, count = it.count, quality = it.quality}) end
end

local function hive_guns(surface, pos, n, force)
  local out = {}
  for _ = 1, n do
    local g = place(surface, "gun-turret", {x = pos.x + math.random(-8, 8), y = pos.y + math.random(-8, 8)},
      force or config.FORCE, 12)
    if g then
      g.insert{name = "firearm-magazine", count = 50}
      out[#out + 1] = g
    end
  end
  return out
end

local BUILD = {}

-- Anlage aus dem Generator (tools/shipgen/findgen.py, role "find-<art>") an f.pos bauen: Bäume/Felsen weg, Gebäude
-- unter `force`. Gibt die gebauten Gebäude zurück oder nil (kein Entwurf → einfache Ersatz-Anlage unten).
local function layout(f, surface, kind, force)
  local name = config.pick_design("role", "find-" .. kind)
  local def = name and config.SHIPS[name]
  if not def then return nil end
  config.unpack(def)
  local r = ships.extent(def)
  local area = {{f.pos.x - r, f.pos.y - r}, {f.pos.x + r, f.pos.y + r}}
  for _, e in pairs(surface.find_entities_filtered{area = area, type = {"tree", "simple-entity", "cliff"}}) do
    if e.valid then e.destroy() end
  end
  -- direkt setzen (ships.build durchsuchte für Munition/Strom die ganze Planetenoberfläche)
  local out = {}
  for _, p in pairs(def.entities or {}) do
    local n = p.name
    if not prototypes.entity[n] and p.alt then n = p.alt end
    if prototypes.entity[n] then
      local ok, e = pcall(surface.create_entity, {name = n, position = {f.pos.x + (p.u or 0), f.pos.y + (p.v or 0)},
        direction = p.direction, force = force, raise_built = false})
      if ok and e then out[#out + 1] = e end
    end
  end
  f.design = name
  return out
end

local function of_type(ents, types)
  local out = {}
  for _, e in pairs(ents) do if e.valid and types[e.type] then out[#out + 1] = e end end
  return out
end

local CHESTS = {container = true}

local function siege(f, surface)
  -- belagert: Hive-Trupp wartet, Angriff erst, wenn eine Figur in der Nähe ist (update)
  if math.random() >= config.FINDS.siege_chance then return end
  local units = {}
  for i = 1, config.FINDS.siege_units do
    local name = troops.pick(nil, (i % 3 == 0) and "drone" or "soldier")
    local u = place(surface, name, {x = f.pos.x + 60, y = f.pos.y + math.random(-15, 15)}, config.FORCE, 10)
    if u then units[#units + 1] = u end
  end
  f.siege = {units = units}
end

local function stock(market, force)
  market.destructible = true
  for _, it in pairs(loot_for(force, config.FINDS.village_offers, false)) do
    pcall(market.add_market_item, {price = {{name = math.random() < 0.5 and "nh-hive-core" or "nh-hive-data",
      count = math.random(1, 3)}}, offer = {type = "give-item", item = it.name, count = it.count, quality = it.quality}})
  end
end

function BUILD.village(f, surface, force)
  local civil = game.forces[config.CIVIL_FORCE] or game.forces.neutral
  local ents = layout(f, surface, "village", civil)
  if ents then
    for _, e in pairs(ents) do
      if e.valid and e.name == "market" then stock(e, force) f.market = e end
      if e.valid and e.type == "container" and math.random() < 0.5 then fill(e, loot_for(force, 1, false)) end
    end
  else
    local market = place(surface, "market", f.pos, civil)
    if market then stock(market, force) f.market = market end
    for _, name in pairs{"stone-furnace", "stone-furnace", "wooden-chest", "small-lamp", "small-electric-pole"} do
      place(surface, name, {x = f.pos.x + math.random(-10, 10), y = f.pos.y + math.random(-10, 10)}, civil, 14)
    end
  end
  siege(f, surface)
end

function BUILD.crash(f, surface, force)
  local items = loot_for(force, 2, false)
  items[#items + 1] = {name = "nh-ship-salvage", count = math.random(2, 6)}
  if prototypes.item["nh-ally-soldier"] then
    items[#items + 1] = {name = "nh-ally-soldier", count = math.random(config.FINDS.survivors[1], config.FINDS.survivors[2])}
  end
  items = loottab.resolve(force, items)  -- Bergungsgut gleich als echte Ware
  local ents = layout(f, surface, "crash", game.forces.neutral)
  if ents then
    -- Überlebende und Bergungsgut im Wrack, Zufallsbeute in den Rettungskisten
    for _, e in pairs(ents) do
      if e.valid and e.name == "crash-site-spaceship" then fill(e, items) items = {} end
    end
    for _, e in pairs(ents) do
      if e.valid and e.name:find("^crash%-site%-chest") then fill(e, loot_for(force, 1, false)) end
    end
  else
    fill(place(surface, "crash-site-spaceship", f.pos, "neutral", 16), items)
  end
  for _ = 1, 3 do
    pcall(surface.create_entity, {name = "crash-site-fire-flame", force = "neutral",
      position = {f.pos.x + math.random(-6, 6), f.pos.y + math.random(-6, 6)}})
  end
end

function BUILD.camp(f, surface, force)
  local ents = layout(f, surface, "camp", game.forces.neutral)
  if ents then
    for _, c in pairs(of_type(ents, CHESTS)) do
      if math.random() < 0.6 then fill(c, loot_for(force, 1, false)) end
    end
  else
    for _ = 1, math.random(2, 4) do
      fill(place(surface, "wooden-chest", {x = f.pos.x + math.random(-6, 6), y = f.pos.y + math.random(-6, 6)},
        "neutral", 8), loot_for(force, 1, false))
    end
  end
  if math.random() < config.FINDS.camp_guard then hive_guns(surface, f.pos, 2) end
end

-- Preisfaktor der Piraten nach Ruf: schlechter Ruf billiger, guter teurer
local function pirate_price(force)
  local P = config.FINDS.pirates
  local lvl = reputation.level(force)
  return P.price[lvl] or 1
end

-- Ware wie beim Händler (scripts/trader.lua), aber bessere Qualität und Piraten-Aufschlag; dazu meist eine Hive-Waffe.
local function stock_black(market, force)
  local P = config.FINDS.pirates
  local api = trader.api
  local f = pirate_price(force) * P.markup
  local tier = progress.tier(force)
  local T = config.TRADER
  market.destructible = true
  local cap = T.budget * (1 + tier) ^ T.budget_exp * T.max_over * P.size
  local pools, cur = api.pools(force), api.currencies(force)
  local taken, used = {}, {}
  local function add(o, quality)
    if not o then return end
    local price = {}
    for _, c in pairs(o.costs) do price[#price + 1] = {name = c.name, count = math.max(1, math.floor(c.count * f + 0.5))} end
    pcall(market.add_market_item, {price = price,
      offer = {type = "give-item", item = o.item, count = o.count, quality = quality or o.quality}})
  end
  if math.random() < P.weapon_chance then
    local w = config.random_hive_weapon()
    if w then
      add({item = w, count = 1, costs = {{name = "nh-hive-core", count = math.random(P.weapon[1], P.weapon[2])}}},
        config.hive_weapon_quality(tier, 1))
    end
  end
  for _ = 1, P.offers do
    local item = api.pick_item(#pools.big > 0 and pools.big or pools.bulk, used, taken, cap)
    -- bessere Qualität als beim Händler (Stufe + quality_up)
    local o = item and api.make_offer(force, math.min(8, tier + P.quality_up), item, cur, {cap = cap, hive = 0.3})
    add(o)
  end
  if prototypes.item["nh-ally-soldier"] then
    add({item = "nh-ally-soldier", count = P.mercs, costs = {{name = "nh-hive-core", count = P.mercs_price}}}, "normal")
  end
end

-- Piraten = Force der Kopfgeldjäger (wie civil.lua bounty_force: Waffenruhe mit Zivilen, Hive, Beißern)
local function pirate_force()
  local b = game.forces[config.BOUNTY_FORCE]
  if b then return b end
  b = game.create_force(config.BOUNTY_FORCE)
  for _, name in pairs{config.CIVIL_FORCE, config.FORCE, "enemy"} do
    local o = game.forces[name]
    if o then b.set_cease_fire(o, true) o.set_cease_fire(b, true) end
  end
  return b
end

function BUILD.smuggler(f, surface, force)
  local ents = layout(f, surface, "smuggler", game.forces.neutral)
  -- Schwarzmarkt (neutral: man kann handeln, ohne dass die Wachen schießen; ihre Geschütze schützen das Lager)
  local market = place(surface, "market", {x = f.pos.x, y = f.pos.y + 8}, "neutral", 20)
  if market then stock_black(market, force) f.market = market end
  if ents then
    local chests = of_type(ents, CHESTS)
    for i, c in pairs(chests) do
      if i % 3 == 1 then fill(c, loot_for(force, 2, true)) end
    end
  else
    for _ = 1, math.random(2, 3) do
      fill(place(surface, "steel-chest", {x = f.pos.x + math.random(-5, 5), y = f.pos.y + math.random(-5, 5)},
        "neutral", 8), loot_for(force, 2, true))
    end
  end
  hive_guns(surface, f.pos, 3, pirate_force())
end

function BUILD.brood(f, surface, force)
  local ents = layout(f, surface, "brood", game.forces[config.FORCE])
  local core
  for _, e in pairs(ents or {}) do if e.valid and e.name == "nh-barracks" then core = e end end
  f.core = core or place(surface, "nh-barracks", f.pos, config.FORCE, 12)
  f.guns = hive_guns(surface, f.pos, 2)
  f.grow_at = game.tick + config.ticks(config.FINDS.brood_every * 3600)
end

function BUILD.ore(f, surface, force)
  local planet = f.planet or "nauvis"
  local list = ORES[planet] or {"stone"}
  local name = list[math.random(#list)]
  if not prototypes.entity[name] then return end
  f.ore = name
  local r = config.FINDS.ore_radius
  for x = -r, r do
    for y = -r, r do
      if x * x + y * y <= r * r then
        local px, py = f.pos.x + x, f.pos.y + y
        local tile = surface.get_tile(px, py)
        if tile.valid and not tile.collides_with("water_tile") then
          pcall(surface.create_entity, {name = name, position = {px + 0.5, py + 0.5},
            amount = math.random(config.FINDS.ore_amount[1], config.FINDS.ore_amount[2])})
        end
      end
    end
  end
end

function BUILD.beacon(f, surface, force)
  local civil = game.forces[config.CIVIL_FORCE] or "neutral"
  f.beacon = place(surface, "radar", f.pos, civil, 10)
  if f.beacon then f.beacon.destructible = false f.beacon.operable = false end
end

local function build(site, f, discoverer)
  local surface = site.surface
  if not (surface and surface.valid) then return end
  f.planet = f.planet or sites.planet_of(surface.name:gsub("^nh%-hive%-", ""))
  surface.request_to_generate_chunks(f.pos, 1)
  surface.force_generate_chunk_requests()
  -- Wasser/Lava/Ölsee an der gewürfelten Stelle: festen Boden in der Nähe suchen (sonst bleibt der Fund leer)
  local anchor = surface.find_non_colliding_position("nh-barracks", f.pos, config.FINDS.land_search, 2)
  if not anchor then f.built = true f.done = true return end
  f.pos = {x = math.floor(anchor.x), y = math.floor(anchor.y)}
  local ok, err = pcall(BUILD[f.kind], f, surface, discoverer)
  if not ok then log("[nomad-hive] Fund " .. f.kind .. ": " .. tostring(err)) end
  f.built = true
end

-- ===== Ablauf (alle 5 s) =====

local TAG_ITEM = {village = "coin", crash = "nh-ship-salvage", camp = "wooden-chest", brood = "nh-hive-core",
  beacon = "radar", smuggler = "steel-chest"}
local function tag(force, surface, f)
  local name = f.kind == "ore" and f.ore or TAG_ITEM[f.kind]
  local icon = (name and prototypes.item[name]) and {type = "item", name = name} or {type = "virtual", name = "signal-info"}
  -- nur Symbol: text nimmt keine übersetzbaren Texte (Bugfix 2026-12-14, vorher erschien nie eine Markierung)
  pcall(force.add_chart_tag, surface, {position = f.pos, icon = icon})
end

local function chunk_of(pos) return {x = math.floor(pos.x / 32), y = math.floor(pos.y / 32)} end

local function reveal(site, f, force)
  local surface = site.surface
  f.seen = f.seen or {}
  f.seen[force.index] = true
  if not f.built then build(site, f, force) end
  tag(force, surface, f)
  config.tell(force, {"nomad-hive.find-found", {"nomad-hive.find-" .. f.kind}, config.loc_name(surface.name),
    {"nomad-hive.find-hint-" .. f.kind}, "[gps=" .. f.pos.x .. "," .. f.pos.y .. "," .. surface.name .. "]"})
end

local function discover(site, f)
  for _, force in pairs(forces()) do
    if not (f.seen and f.seen[force.index]) and force.is_chunk_charted(site.surface, chunk_of(f.pos)) then
      reveal(site, f, force)
    end
  end
end

-- Test (Headless kartiert nicht): alle Funde eines Platzes für `force` aufdecken
function finds.reveal_all(parent, force)
  local site = sites.get(parent)
  for _, f in pairs(site and site.finds or {}) do
    f.at = nil  -- Test: sofort da
    if not (f.seen and f.seen[force.index]) then reveal(site, f, force) end
  end
end

local function update(site, f)
  local surface = site.surface
  if f.kind == "brood" and not f.done then
    local alive = f.core and f.core.valid
    for _, g in pairs(f.guns or {}) do if g.valid then alive = true end end
    if not alive then
      f.done = true
      local killer = forces()[1]
      for _, force in pairs(forces()) do
        if f.seen and f.seen[force.index] then killer = force break end
      end
      if killer then
        local chest = place(surface, "nh-salvage-crate", f.pos, "neutral", 8) or place(surface, "wooden-chest", f.pos, "neutral", 8)
        fill(chest, {{name = "nh-hive-core", count = 2 + #(f.guns or {})}})
        config.tell(killer, {"nomad-hive.find-brood-destroyed", config.loc_name(surface.name)})
      end
    elseif game.tick >= (f.grow_at or 0) and #(f.guns or {}) < config.FINDS.brood_max then
      f.grow_at = game.tick + config.ticks(config.FINDS.brood_every * 3600)
      for _, g in pairs(hive_guns(surface, f.pos, 1)) do f.guns[#f.guns + 1] = g end
    end
  elseif f.kind == "village" and f.siege and not f.siege.until_tick then
    for _, player in pairs(game.connected_players) do
      local ch = player.character
      if ch and ch.valid and ch.surface == surface and ships.is_target_force(player.force)
        and (ch.position.x - f.pos.x) ^ 2 + (ch.position.y - f.pos.y) ^ 2 < config.FINDS.siege_trigger ^ 2 then
        f.siege.until_tick = game.tick + config.FINDS.siege_time
        for _, u in pairs(f.siege.units) do
          if u.valid then
            u.commandable.set_command{type = defines.command.attack_area, destination = f.pos, radius = 20,
              distraction = defines.distraction.by_anything}
          end
        end
        config.tell(player.force, {"nomad-hive.find-village-siege", config.loc_name(surface.name)})
        break
      end
    end
  elseif f.kind == "village" and f.siege and not f.siege.done then
    local left = 0
    for _, u in pairs(f.siege.units) do if u.valid then left = left + 1 end end
    local market_ok = f.market and f.market.valid
    if not market_ok then
      f.siege.done = true
      for _, force in pairs(forces()) do
        if f.seen and f.seen[force.index] then config.tell(force, {"nomad-hive.find-village-lost", config.loc_name(surface.name)}) end
      end
    elseif left == 0 or game.tick >= f.siege.until_tick then
      f.siege.done = true
      for _, u in pairs(f.siege.units) do if u.valid then u.destroy() end end
      for _, force in pairs(forces()) do
        if f.seen and f.seen[force.index] then
          reputation.add(force, config.FINDS.village_rep)
          config.tell(force, {"nomad-hive.find-village-saved", config.loc_name(surface.name), reputation.caption(force)})
        end
      end
    end
  elseif f.kind == "beacon" and f.beacon and f.beacon.valid then
    for _, player in pairs(game.connected_players) do
      local ch = player.character
      if ch and ch.valid and ch.surface == surface and ships.is_target_force(player.force)
        and (ch.position.x - f.pos.x) ^ 2 + (ch.position.y - f.pos.y) ^ 2 < config.FINDS.beacon_range ^ 2 then
        surface.create_entity{name = "medium-explosion", position = f.beacon.position}
        f.beacon.destroy()
        intel.add(player.force, "beacon")
        break
      end
    end
  end
end

function finds.tick()
  for _, parent in pairs(config.SLOTS) do
    local site = sites.get(parent)
    if site and site.finds and site.surface and site.surface.valid then
      for _, f in pairs(site.finds) do
        if not f.at or game.tick >= f.at then
          discover(site, f)
          if f.built then update(site, f) end
        end
      end
    end
  end
end

-- Test: Funde eines Platzes (Art, Stelle, gebaut, gesehen)
function finds.status(parent)
  local site = sites.get(parent)
  local out = {}
  for _, f in pairs(site and site.finds or {}) do
    out[#out + 1] = {kind = f.kind, pos = f.pos, built = f.built, seen = f.seen, done = f.done, at = f.at,
      guns = f.guns and #f.guns, siege = f.siege and {left = #f.siege.units, done = f.siege.done}}
  end
  return out
end

return finds
