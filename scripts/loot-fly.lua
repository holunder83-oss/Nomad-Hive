-- Beute fliegt in den Hub (User, 2026-12-01: „Beute soll in den Hub fliegen wie bei Space Warfare“).
-- Jede Beute-Sorte wird als kleines Bild vom Rand (Richtung des Gegners) im Bogen zum Hub gezogen und erst bei der
-- Ankunft eingelagert. Ziel kann ein Plattform-Hub, ein gelandeter T.H.U.D-Hub oder eine Spielfigur sein.
-- Ist gerade niemand da (Mission ohne eigenes Schiff im Orbit/am Boden), wartet die Beute im Orbit des Ortes und
-- fliegt in das erste eigene Schiff, das dort oder am Planeten darunter ankommt (fly.wait / fly.pending_tick).
local config = require("scripts.config")

local fly = {}

-- Platzhalter in Beutelisten, die erst beim Zustellen zu echten Gegenständen werden (z. B. Zerg-Beute
-- "nh-faction-building" → gesperrte Gebäude, scripts/erm-missions.lua): expanders[name](force, count) → Liste.
fly.expanders = {}

-- Bergungsgut "nh-ship-salvage" (User, 2026-12-05): je Stück eine zufällige Ware aus Rezepten, die die Force schon
-- freigeschaltet hat (Zwischenprodukte, Munition, Module, Gebäude …), Qualität nach Fortschritt wie bei Hive-Waffen.
-- Gebäude 1–3 Stück, sonst 10–40 % eines Stapels.
local progress = require("scripts.progress")
local salvage = require("scripts.salvage")
local loottab = require("scripts.loot-tab")
local function salvage_pool(force)
  local pool, seen = {}, {}
  for name, recipe in pairs(force.recipes) do
    if recipe.enabled and not recipe.prototype.hidden and not name:find("recycling", 1, true)
      and not name:find("barrel", 1, true) and not name:find("recombine", 1, true) then
      for _, p in pairs(recipe.products) do
        local item = p.type == "item" and prototypes.item[p.name]
        if item and not seen[p.name] and not item.hidden and not (item.flags and item.flags.spawnable)
          and item.type ~= "space-platform-starter-pack" and not p.name:find("^nh%-")
          and not p.name:find("^enemy_erm_") and not p.name:find("^erm") then
          seen[p.name] = true
          pool[#pool + 1] = item
        end
      end
    end
  end
  table.sort(pool, function(a, b) return a.name < b.name end)
  return pool
end
fly.expanders["nh-ship-salvage"] = function(force, count)
  local pool = salvage_pool(force)
  if #pool == 0 then return {{name = "iron-plate", count = 50 * count}} end
  local tier = progress.tier(force) or 0
  local out = {}
  for _ = 1, count do
    local item = pool[math.random(#pool)]
    local n = item.place_result and math.random(1, 3)
      or math.max(1, math.floor(item.stack_size * (0.1 + math.random() * 0.3)))
    out[#out + 1] = {name = item.name, count = math.min(n, item.stack_size), quality = config.hive_weapon_quality(tier)}
  end
  return out
end

local DURATION = 100       -- Ticks je Flug
local STAGGER = 8          -- Ticks zwischen zwei Bildern
local DISTANCE = 45        -- Startabstand vom Hub
local MAX_SPRITES = 24

local SIDE_VEC = {north = {0, -1}, south = {0, 1}, west = {-1, 0}, east = {1, 0}}

local function flights()
  storage.nh_fly = storage.nh_fly or {}
  return storage.nh_fly
end

local function inventory_of(target)
  if not (target and target.valid) then return end
  if target.type == "space-platform-hub" then return target.get_inventory(defines.inventory.hub_main) end
  if target.type == "cargo-landing-pad" then return target.get_inventory(defines.inventory.cargo_landing_pad_main) end
  if target.type == "character" then return target.get_main_inventory() end
  return target.get_output_inventory() or target.get_inventory(defines.inventory.chest)
end

-- Liste {name, count, quality} oder {{"name", n}, ...} vereinheitlichen, Unbekanntes weglassen.
-- Hive-Kerne/-Daten einmal nach der Einstellung „Beute-Menge“ (config.loot_count); `scaled` merkt, dass es geschehen ist.
-- Platzhalter (fly.expanders) werden für `force` aufgelöst (ohne Force: „player“).
function fly.normalize(list, force)
  if list and list.scaled then return list end
  local out = {scaled = true}
  local function add(name, count, quality)
    if quality and not prototypes.quality[quality] then quality = nil end
    if name and prototypes.item[name] and (count or 0) > 0 then
      out[#out + 1] = {name = name, count = count, quality = quality}
    end
  end
  for _, it in ipairs(list or {}) do
    local name, count = it.name or it[1], it.count or it[2]
    if name and count then count = config.loot_count(name, count) end
    local expand = name and fly.expanders[name]
    if expand and (count or 0) > 0 then
      local f = (force and force.valid) and force or game.forces.player
      for _, e in pairs(expand(f, count)) do add(e.name, e.count, e.quality) end
    else
      add(name, count, it.quality or it[3])
    end
  end
  return out
end

local function store(target, surface, at, it, force)
  -- Beute-Lager (scripts/loot-tab.lua): statt in den Hub ins endlose Lager der Force – auch wenn das Ziel (Hub,
  -- Figur) unterwegs verschwunden ist (Force beim Abflug gemerkt)
  force = (target and target.valid and target.force) or (force and game.forces[force])
  if force and force.valid and loottab.takes(it.name) then
    loottab.add(force, it.name, it.count, it.quality)
    return
  end
  local inv = inventory_of(target)
  local n = inv and inv.insert(it) or 0
  if n < it.count and surface and surface.valid then
    surface.spill_item_stack{position = at, stack = {name = it.name, count = it.count - n, quality = it.quality},
      enable_looted = true, allow_belts = false}
  end
end

-- Beute `items` zu `target` fliegen lassen. `from` = Startpunkt auf dessen Oberfläche, oder `side`
-- ("north" ...) = Richtung, aus der sie kommt; sonst zufällig.
function fly.send(target, items, from, side)
  items = fly.normalize(items, target and target.valid and target.force or nil)
  if #items == 0 or not (target and target.valid) then return false end
  local to = target.position
  if not from then
    local v = SIDE_VEC[side or ""]
    if not v then
      local a = math.random() * 2 * math.pi
      v = {math.cos(a), math.sin(a)}
    end
    from = {x = to.x + v[1] * DISTANCE, y = to.y + v[2] * DISTANCE}
  end
  -- Große Mengen auf mehrere Bilder verteilen (höchstens 3 je Sorte, insgesamt MAX_SPRITES).
  local pieces = {}
  for _, it in ipairs(items) do
    local k = math.min(3, it.count, math.max(1, math.floor(MAX_SPRITES / #items)))
    local left = it.count
    for i = 1, k do
      local c = (i == k) and left or math.floor(it.count / k)
      left = left - c
      pieces[#pieces + 1] = {name = it.name, count = c, quality = it.quality}
    end
  end
  local list = flights()
  for i, piece in ipairs(pieces) do
    local spread = {x = from.x + math.random(-30, 30) / 10, y = from.y + math.random(-30, 30) / 10}
    local sprite = rendering.draw_sprite{sprite = "item/" .. piece.name, target = spread, surface = target.surface,
      x_scale = 1.2, y_scale = 1.2, render_layer = "air-object", visible = false}
    local glow = rendering.draw_light{sprite = "utility/light_small", target = spread, surface = target.surface,
      scale = 0.6, intensity = 0.8, color = {r = 1, g = 0.6, b = 0.3}, visible = false}
    list[#list + 1] = {target = target, force = target.force.name, surface = target.surface, item = piece, from = spread, sprite = sprite,
      glow = glow, start = game.tick + (i - 1) * STAGGER, last = {x = to.x, y = to.y}}
  end
  return true
end

-- Jeden Tick (control.lua): Bilder bewegen, Angekommenes einlagern.
function fly.on_tick(event)
  local list = storage.nh_fly
  if not list or #list == 0 then return end
  local tick = event.tick
  for i = #list, 1, -1 do
    local f = list[i]
    local t = (tick - f.start) / DURATION
    if t >= 0 then
      if f.target.valid then f.last = {x = f.target.position.x, y = f.target.position.y} end
      local to = f.last
      if t >= 1 then
        if f.sprite.valid then f.sprite.destroy() end
        if f.glow.valid then f.glow.destroy() end
        store(f.target, f.surface, to, f.item, f.force)
        if f.surface.valid and helpers.is_valid_sound_path("utility/inventory_move") then
          f.surface.play_sound{path = "utility/inventory_move", position = to}
        end
        table.remove(list, i)
      elseif f.sprite.valid then
        -- Bogen: erst schnell, dann langsamer (ease-out), leicht nach oben gewölbt.
        local e = 1 - (1 - t) * (1 - t)
        local x = f.from.x + (to.x - f.from.x) * e
        local y = f.from.y + (to.y - f.from.y) * e - math.sin(t * math.pi) * 6
        local s = 1.2 - 0.6 * t
        f.sprite.target = {x, y}
        f.sprite.x_scale, f.sprite.y_scale = s, s
        f.sprite.visible = true
        if f.glow.valid then
          f.glow.target = {x, y}
          f.glow.visible = true
        end
      end
    end
  end
end

-- ===== Beute nach einem Kampf zustellen =====
-- Empfänger der Spieler-Forces (bevorzugt `opts.force`), Beute fliegt von `from` (Position auf `surface`):
--   am Boden: nächster Landeplatz/gelandeter T.H.U.D-Hub (cargo-landing-pad) auf der Oberfläche
--   im Orbit: Hub eines Schiffs am Ort `location` (bei opts.orbit_first zuerst, z. B. Missions-Phasen im All)
--   sonst eine Spielfigur auf der Oberfläche; sonst wartet die Beute im Orbit (fly.wait), ohne Ort fällt sie hin.
-- Gibt "pad", "hub", "character", "waiting" oder "ground" zurück.
function fly.deliver(surface, from, location, planet, items, is_target_force, opts)
  opts = opts or {}
  local forces = {}
  if opts.force and opts.force.valid then forces[1] = opts.force end
  for _, f in pairs(game.forces) do
    if f ~= opts.force and is_target_force(f) then forces[#forces + 1] = f end
  end
  items = fly.normalize(items, forces[1])
  if #items == 0 then return end
  local function orbit()
    if not location then return end
    for _, f in pairs(forces) do
      for _, p in pairs(f.get_space_platforms(location)) do
        if p.valid and p.hub and p.hub.valid then
          fly.send(p.hub, items, nil, "south")
          return "hub"
        end
      end
    end
  end
  local function nearest(filter)
    if not (surface and surface.valid) then return end
    for _, f in pairs(forces) do
      filter.force = f
      local list = surface.find_entities_filtered(filter)
      local best, bd
      for _, e in pairs(list) do
        local dx, dy = e.position.x - from.x, e.position.y - from.y
        local d = dx * dx + dy * dy
        if not bd or d < bd then best, bd = e, d end
      end
      if best then return best end
    end
  end
  if opts.orbit_first then
    local r = orbit()
    if r then return r end
  end
  local pad = nearest{type = "cargo-landing-pad"}
  if pad then
    fly.send(pad, items, from)
    return "pad"
  end
  local r = orbit()
  if r then return r end
  local ch = nearest{type = "character"}
  if ch then
    fly.send(ch, items, from)
    return "character"
  end
  if location then
    fly.wait(location, planet, items)
    return "waiting"
  end
  -- Niemand da und kein Ort zum Warten: ins Beute-Lager der ersten Force (User: „alle Beute ins Beute-Lager“),
  -- nur was es nicht nimmt (Hive-Kerne/-Daten, Lager aus) fällt hin
  for _, it in ipairs(items) do
    if forces[1] and loottab.takes(it.name) then
      loottab.add(forces[1], it.name, it.count, it.quality)
    elseif surface and surface.valid then
      surface.spill_item_stack{position = from, stack = it, enable_looted = true, allow_belts = false}
    end
  end
  return "ground"
end

-- Oberfläche wird gleich gelöscht (User, 2026-12-04: „Beute, die bei der Löschung auf dem Boden liegt, in den Hub“):
-- alle Gegenstände am Boden einsammeln und in ein Schiff am Ort bzw. am Planeten darunter schicken; ist keines da,
-- wartet sie im Orbit (pending_tick). Nie auf Ziele dieser Oberfläche (die verschwindet). Gibt die Zahl der Stücke zurück.
function fly.salvage(surface, location, planet, is_target_force)
  if not (surface and surface.valid) then return 0 end
  local sum, order = {}, {}
  local total = 0
  for _, e in pairs(surface.find_entities_filtered{type = "item-entity"}) do
    local st = e.valid and e.stack
    if st and st.valid_for_read then
      local q = st.quality and st.quality.name or "normal"
      local key = st.name .. "@" .. q
      if not sum[key] then sum[key] = {name = st.name, count = 0, quality = q} order[#order + 1] = key end
      sum[key].count = sum[key].count + st.count
      total = total + st.count
      e.destroy()
    end
  end
  -- Bergungskisten (scripts/salvage.lua) gehören zur Bodenbeute
  for _, it in pairs(salvage.collect_crates(surface)) do
    local key = it.name .. "@" .. it.quality
    if not sum[key] then sum[key] = {name = it.name, count = 0, quality = it.quality} order[#order + 1] = key end
    sum[key].count = sum[key].count + it.count
    total = total + it.count
  end
  if total == 0 then return 0 end
  local items = {}
  for _, key in ipairs(order) do items[#items + 1] = sum[key] end
  local where = fly.deliver(nil, {x = 0, y = 0}, location, planet, items, is_target_force, {orbit_first = true})
  if where == "hub" or where == "waiting" then
    for _, f in pairs(game.forces) do
      if is_target_force(f) and (not location or f.is_space_location_unlocked(location)) then
        config.tell(f, {"nomad-hive.salvage-" .. where, total, config.loc_name(location)})
      end
    end
  end
  return total
end

-- ===== Wartende Beute (niemand da) =====

local function waiting()
  storage.nh_loot_wait = storage.nh_loot_wait or {}
  return storage.nh_loot_wait
end

-- Beute im Orbit von `location` parken; `planet` = Planet darunter (Schiffe dort holen sie auch ab).
function fly.wait(location, planet, items)
  items = fly.normalize(items)
  if #items == 0 then return end
  local w = waiting()
  w[#w + 1] = {location = location, planet = planet, items = items, since = game.tick}
end

-- Was am Ort `location` wartet (für das Missions-Fenster).
function fly.waiting_at(location)
  local out = {}
  for _, w in pairs(waiting()) do
    if w.location == location then
      for _, it in ipairs(w.items) do out[#out + 1] = it end
    end
  end
  return out
end

-- Alle 5 s: wartende Beute ins erste eigene Schiff am Ort bzw. am Planeten darunter.
function fly.pending_tick(is_target_force)
  local w = storage.nh_loot_wait
  if not w or #w == 0 then return end
  for i = #w, 1, -1 do
    local entry = w[i]
    local hub
    for _, force in pairs(game.forces) do
      if is_target_force(force) then
        for _, loc in pairs{entry.location, entry.planet} do
          for _, p in pairs(loc and force.get_space_platforms(loc) or {}) do
            if p.valid and p.hub and p.hub.valid then
              hub = p.hub
              break
            end
          end
          if hub then break end
        end
      end
      if hub then break end
    end
    if hub then
      fly.send(hub, entry.items, nil, "south")
      for _, player in pairs(hub.force.players) do
        player.print({"nomad-hive.loot-collected", config.loc_name(entry.location)})
      end
      table.remove(w, i)
    end
  end
end

return fly
