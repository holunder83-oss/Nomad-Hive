-- Wracks zum Ausschlachten (User, 2026-12-05: Beute-Vorschlag 4 „tönt supercool“, dann „das Bergen soll Sinn
-- machen, max 60 Sekunden, bevor das Schiff explodiert, nur 10 % werden ein Wrack“): Ein besiegtes Hive-Schiff wird
-- mit WRECK.chance zum Wrack und explodiert nach WRECK.seconds. Geschütze und Nester sind aus, manches angeschlagen.
-- Wertvolles ist markiert (Qualität, Hive-Waffen, blau: Beute-Kisten mit Ware aus dem Beute-Pool). In der Wrack-Leiste oben „Bergen“ → Ansicht zum Wrack,
-- Bergungswerkzeug in der Hand: Gebäude anklicken oder einrahmen. Bergungsdrohnen (WRECK.parallel gleichzeitig,
-- Dauer nach Größe) zerlegen sie. Ausbeute wie am Boden (scripts/salvage.lua): Inhalt immer, das Gebäude selbst mit
-- WRECK.keep (weniger, je angeschlagener), sonst ein Teil der Bauteile; Hive-Waffen mit WRECK.hive_weapon.
-- Das Wrack gehört weiter der Hive-Force, steht aber nicht mehr in ships.data (kein Kampf, Missionsziel erfüllt).

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local lootfly = require("scripts.loot-fly")
local progress = require("scripts.progress")
local salvage = require("scripts.salvage")
local lootpool = require("scripts.loot-pool")

local wrecks = {}

local TOOL = "nh-salvage-tool"
local BAR = "nh_wreck_bar"
local GREEN = {r = 0.35, g = 1, b = 0.45}
local OFF_TYPES = {"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret", "turret", "unit-spawner",
  "inserter"}  -- Greifarme aus: sonst verteilen sie die Beute der Kisten

local raceplans = require("scripts.race-plans")

local function all()
  storage.nh_wrecks = storage.nh_wrecks or {}
  return storage.nh_wrecks
end

local function hive_weapon_set()
  local set = {}
  for _, w in pairs(config.HIVE_WEAPONS) do set[w[1]] = true end
  return set
end

local function location_of(platform)
  return platform.space_location and platform.space_location.name
end

-- Eigener Hub am Ort des Wracks (Ziel der Beute), sonst nil.
local function own_hub(w)
  local force = game.forces[w.force]
  if not force then return nil end
  for _, p in pairs(force.get_space_platforms(w.location)) do
    if p.valid and p.hub and p.hub.valid then return p.hub end
  end
end

local function key_of(e)
  return e.unit_number or string.format("%s@%.1f,%.1f", e.name, e.position.x, e.position.y)
end

local function salvageable(w, e)
  return e.valid and e.force == w.platform.force and e.type ~= "space-platform-hub" and e.type ~= "unit"
    and e.is_entity_with_health
end

local function left_count(w)
  local n = 0
  for _, e in pairs(w.platform.surface.find_entities_filtered{force = w.platform.force}) do
    if salvageable(w, e) then n = n + 1 end
  end
  return n
end

-- Besiegtes Hive-Schiff → Wrack für `force` (die Siegerseite). false = gleich entfernen (Einstellung aus).
-- `intact` = Anteil der Gebäude, die noch stehen (combat): zu zerschossene Schiffe werden kein Wrack.
-- Bergungsdrohnen der Force: WRECK.parallel + erforschte Stufen nh-salvage-drones-1..4 (User 2026-12-10).
function wrecks.drones(force)
  local n = config.WRECK.parallel
  if not force then return n end
  for i = 1, 4 do
    local t = force.technologies["nh-salvage-drones-" .. i]
    if t and t.researched then n = config.WRECK.parallel + i end
  end
  return n
end

function wrecks.start(platform, force, intact)
  if not (config.opt("wrecks") and platform and platform.valid and force and force.valid) then return false end
  local c = config.WRECK
  -- Auftrag eines Bergungsschiffs (missions add_goal): sicher, solange es über der Mindest-Grenze steht
  local sure = (ships.get(platform) or {}).wreck_sure and (intact or 1) > c.min_standing
  if math.random() >= config.wreck_chance(intact) and not storage.nh_wreck_always and not sure then return false end
  local def = config.SHIPS[(ships.get(platform) or {}).kind or ""]
  ships.data()[platform.index] = nil
  local surface = platform.surface
  local hub = platform.hub
  if hub and hub.valid then
    hub.destructible = false
    if storage.nh_hub_hp then storage.nh_hub_hp[hub.unit_number] = nil end
  end
  -- Besatzung weg, Waffen und Nester aus; manches sieht angeschlagen aus, ein paar Explosionen zum Abschied.
  local top
  for _, e in pairs(surface.find_entities_filtered{force = platform.force}) do
    if e.valid then
      if e.type == "unit" then
        e.destroy()
      else
        top = math.min(top or e.position.y, e.position.y)
        for _, t in pairs(OFF_TYPES) do
          if e.type == t then e.disabled_by_script = true break end
        end
        if e.type ~= "space-platform-hub" and e.is_entity_with_health and math.random() < c.damaged then
          e.health = e.max_health * (0.2 + math.random() * 0.5)
        end
      end
    end
  end
  local list = surface.find_entities_filtered{force = platform.force, limit = 40}
  for _ = 1, math.min(6, #list) do
    local e = list[math.random(#list)]
    if e.valid then surface.create_entity{name = "big-explosion", position = e.position} end
  end
  local name = platform.name
  pcall(function() platform.name = name .. " (Wrack)" end)
  local w = {platform = platform, force = force.name, race = def and def.faction or nil, location = location_of(platform), title = name,
    ends_at = game.tick + config.ticks(c.seconds * 60), queue = {}, active = {}, marks = {},
    -- Bergungsdrohnen kommen von der Seite des eigenen Schiffs (Beschuss kommt von FIGHT_SIDE = Norden)
    origin_y = (top or 0) - 8}
  if hub and hub.valid then
    w.label = rendering.draw_text{text = "", surface = surface, target = {entity = hub, offset = {0, -4}},
      color = GREEN, scale = 2.5, alignment = "center", forces = {force}}
  end
  -- Wertvolles bleibt unmarkiert (User 2026-12-07: „Loot soll versteckt sein, nicht so offensichtlich“); Qualität
  -- zeigt das Spiel selbst im Alt-Modus unten links am Gebäude.
  -- Beute-Kisten: was den Kampf überstanden hat, ist gefüllt (Bergen nimmt den Inhalt mit, salvage.yield contents)
  local cc = c.chests
  local chests = surface.find_entities_filtered{force = platform.force, type = {"container", "logistic-container"}}
  local filled, tier = 0, progress.tier(force) or 0
  for i = #chests, 2, -1 do
    local j = math.random(i)
    chests[i], chests[j] = chests[j], chests[i]
  end
  for _, e in pairs(chests) do
    if filled >= cc.max then break end
    local inv = salvageable(w, e) and e.get_inventory(defines.inventory.chest)
    if inv and math.random() < cc.chance then
      for _ = 1, math.random(cc.rolls[1], cc.rolls[2]) do
        local item = lootpool.pick(force)
        if item then
          local n = lootpool.count(item) or math.min(item.stack_size, math.max(1,
            math.floor(item.stack_size * (cc.stack[1] + math.random() * (cc.stack[2] - cc.stack[1])))))
          pcall(inv.insert, {name = item.name, count = lootpool.scale(n), quality = config.loot_quality(tier)})
        end
      end
      if not inv.is_empty() then filled = filled + 1 end
    end
  end
  w.chests = filled
  all()[platform.index] = w
  config.tell(force, {"nomad-hive.wreck-start", name, c.seconds})
  return true
end

local function stop_job(job)
  for _, k in pairs{"ring", "beam", "mark"} do
    if job[k] and job[k].valid then job[k].destroy() end
  end
end

local function finish(w, id)
  for _, job in pairs(w.active) do stop_job(job) end
  for _, job in pairs(w.queue) do stop_job(job) end
  for _, m in pairs(w.marks or {}) do if m.valid then m.destroy() end end
  if w.label and w.label.valid then w.label.destroy() end
  all()[id] = nil
  if w.platform.valid then ships.remove(w.platform) end
end

local function yield_of(w, e)
  local c = config.WRECK
  return salvage.yield(e, {keep = c.keep, wear = true, share = c.share, contents = true, hive_weapon = c.hive_weapon,
    tier = progress.tier(game.forces[w.force])})
end

local function begin(w, job)
  local c = config.WRECK
  local e = job.e
  local box = e.prototype.collision_box
  local size = (box.right_bottom.x - box.left_top.x) * (box.right_bottom.y - box.left_top.y)
  job.total = math.min(c.max_ticks, c.base_ticks + math.floor(size * c.ticks_per_tile))
  job.done_at = game.tick + job.total
  local surface = e.surface
  local force = game.forces[w.force]
  if job.mark and job.mark.valid then job.mark.destroy() end
  job.beam = rendering.draw_line{color = GREEN, width = 2, gap_length = 0.4, dash_length = 0.6,
    from = {e.position.x, w.origin_y}, to = e, surface = surface, forces = {force}}
  job.ring = rendering.draw_arc{color = GREEN, min_radius = 0.9, max_radius = 1.2, start_angle = -math.pi / 2,
    angle = 0.01, target = e, surface = surface, forces = {force}}
  w.active[#w.active + 1] = job
end

-- Jede Sekunde: Bergung voranbringen, Anzeige, Ablauf.
function wrecks.tick()
  local list = storage.nh_wrecks
  if not list or next(list) == nil then return end
  local c = config.WRECK
  for id, w in pairs(list) do
    if not (w.platform.valid and w.platform.hub) then
      finish(w, id)
      goto next_wreck
    end
    -- laufende Arbeiten
    for i = #w.active, 1, -1 do
      local job = w.active[i]
      if not job.e.valid then
        stop_job(job)
        table.remove(w.active, i)
      elseif game.tick >= job.done_at then
        local e = job.e
        local items, kept = yield_of(w, e)
        local pos, surface = e.position, e.surface
        stop_job(job)
        table.remove(w.active, i)
        surface.create_entity{name = kept and "medium-explosion" or "explosion", position = pos}
        e.destroy()
        w.got = (w.got or 0) + 1
        -- erstes geborgenes Gebäude: Logbuch → vielleicht eine Spur (scripts/intel.lua über control.lua)
        if w.got == 1 and wrecks.on_first_salvage then wrecks.on_first_salvage(game.forces[w.force]) end
        -- selten ein Bauplan für Fraktions-Truppen (scripts/race-plans.lua)
        local plan = w.got == 1 and raceplans.wreck(w.race)
        if plan then items[#items + 1] = {name = plan, count = 1} end
        if #items > 0 then
          local hub = own_hub(w)
          if hub then lootfly.send(hub, items, nil, config.FIGHT_SIDE or "north")
          else lootfly.wait(w.location, nil, items) end
        end
      else
        job.ring.angle = 2 * math.pi * (1 - (job.done_at - game.tick) / job.total)
      end
    end
    -- neue Arbeiten aus der Warteschlange
    while #w.active < wrecks.drones(game.forces[w.force]) and #w.queue > 0 do
      local job = table.remove(w.queue, 1)
      if job.e.valid then begin(w, job) else stop_job(job) end
    end
    -- Anzeige über dem Hub, Warnung, Ende
    local left = math.max(0, w.ends_at - game.tick)
    if w.label and w.label.valid then
      w.label.text = {"nomad-hive.wreck-label", math.floor(left / 3600), string.format("%02d", math.floor(left / 60) % 60)}
    end
    if not w.warned and left <= c.warn_seconds * 60 then
      w.warned = true
      config.tell(game.forces[w.force], {"nomad-hive.wreck-warning", w.title, c.warn_seconds})
    end
    if left == 0 then
      -- Explosion (User: „bevor das Schiff explodiert“): einige Sekunden Kettenexplosionen, dann weg.
      w.boom = (w.boom or 0) + 1
      if w.boom == 1 then
        for _, job in pairs(w.active) do stop_job(job) end
        for _, job in pairs(w.queue) do stop_job(job) end
        w.active, w.queue = {}, {}
        config.tell(game.forces[w.force], {"nomad-hive.wreck-gone", w.title, w.got or 0})
      end
      local surface = w.platform.surface
      local list = surface.find_entities_filtered{force = w.platform.force, limit = 200}
      for _ = 1, math.min(#list, 4 + 4 * w.boom) do
        local e = list[math.random(#list)]
        if e.valid then
          surface.create_entity{name = math.random() < 0.5 and "big-explosion" or "massive-explosion", position = e.position}
          if e.type ~= "space-platform-hub" then e.destroy() end
        end
      end
      if w.boom >= c.boom_seconds then finish(w, id) end
    elseif game.tick % 300 == 0 and #w.active == 0 and #w.queue == 0 and left_count(w) == 0 then
      config.tell(game.forces[w.force], {"nomad-hive.wreck-empty", w.title, w.got or 0})
      finish(w, id)
    end
    ::next_wreck::
  end
end

-- Gebäude `entities` des Wracks auf `surface` zum Bergen vormerken (alt = abwählen). Gibt die Zahl zurück.
function wrecks.mark(force, surface, entities, alt)
  local w = surface.platform and all()[surface.platform.index]
  if not (w and w.force == force.name) then return -1 end
  local c = config.WRECK
  local queued = {}
  for _, job in pairs(w.queue) do if job.e.valid then queued[key_of(job.e)] = job end end
  for _, job in pairs(w.active) do if job.e.valid then queued[key_of(job.e)] = job end end
  local n = 0
  for _, e in pairs(entities) do
    if salvageable(w, e) then
      local job = queued[key_of(e)]
      if alt then
        if job and not job.ring then
          stop_job(job)
          for i, q in pairs(w.queue) do if q == job then table.remove(w.queue, i) break end end
          n = n + 1
        end
      elseif not job and #w.queue < c.max_queue then
        job = {e = e, mark = rendering.draw_circle{color = GREEN, radius = 0.6, width = 2, target = e,
          surface = surface, forces = {force}}}
        w.queue[#w.queue + 1] = job
        queued[key_of(e)] = job
        n = n + 1
      end
    end
  end
  return n
end

-- Auswahl mit dem Bergungswerkzeug.
function wrecks.on_selected(event, alt)
  if event.item ~= TOOL then return false end
  local player = game.get_player(event.player_index)
  if not player then return true end
  local entities = event.entities
  local a = event.area
  local dragged = (a.right_bottom.x - a.left_top.x) > 1 or (a.right_bottom.y - a.left_top.y) > 1
  if not dragged then
    -- Klick: nur das Gebäude unter der Maus
    local cx, cy = (a.left_top.x + a.right_bottom.x) / 2, (a.left_top.y + a.right_bottom.y) / 2
    entities = event.surface.find_entities_filtered{position = {cx, cy}, limit = 1, force = config.FORCE}
  end
  local n = wrecks.mark(player.force, event.surface, entities, alt)
  local text = n < 0 and {"nomad-hive.wreck-no-wreck"} or alt and {"nomad-hive.wreck-unmarked", n}
    or {"nomad-hive.wreck-marked", n}
  player.create_local_flying_text{text = text, create_at_cursor = true, color = n > 0 and GREEN or {r = 1, g = 0.6, b = 0.3}}
  return true
end

-- ===== Wrack-Leiste (oben, nur für die Force mit Wracks) =====

local function wrecks_of(force)
  local out = {}
  for id, w in pairs(storage.nh_wrecks or {}) do
    if w.force == force.name and w.platform.valid then out[#out + 1] = {id = id, w = w} end
  end
  table.sort(out, function(x, y) return x.id < y.id end)
  return out
end

local function row_caption(w)
  local left = math.max(0, w.ends_at - game.tick)
  return {"nomad-hive.wreck-row", w.title, math.floor(left / 3600), string.format("%02d", math.floor(left / 60) % 60),
    #w.active + #w.queue, w.got or 0}
end

local function build_bar(player, list)
  local old = player.gui.top[BAR]
  if old then old.destroy() end
  if #list == 0 then return end
  local frame = player.gui.top.add{type = "frame", name = BAR, direction = "vertical", caption = {"nomad-hive.wreck-bar"}}
  local tbl = frame.add{type = "table", column_count = 2}
  tbl.style.horizontal_spacing = 8
  tbl.style.vertical_spacing = 2
  for _, x in pairs(list) do
    local lbl = tbl.add{type = "label", caption = row_caption(x.w)}
    lbl.style.minimal_width = 260
    tbl.add{type = "button", caption = {"nomad-hive.wreck-go"}, tooltip = {config.loot_key("nomad-hive.wreck-go-tooltip")},
      tags = {nh = "wreck_go", wreck = x.id}}
  end
end

-- Jede Sekunde: neu bauen nur, wenn sich die Wracks geändert haben, sonst nur die Texte (Tooltips/Klicks flackern
-- sonst).
function wrecks.gui_tick()
  for _, player in pairs(game.connected_players) do
    local list = wrecks_of(player.force)
    local frame = player.gui.top[BAR]
    local ids = {}
    for _, x in pairs(list) do ids[#ids + 1] = x.id end
    local sig = table.concat(ids, ",")
    if frame and frame.tags.sig == sig then
      local tbl = frame.children[1]
      for i, x in pairs(list) do
        local lbl = tbl.children[2 * i - 1]
        if lbl then lbl.caption = row_caption(x.w) end
      end
    elseif #list > 0 or frame then
      build_bar(player, list)
      if player.gui.top[BAR] then player.gui.top[BAR].tags = {sig = sig} end
    end
  end
end

-- Knopf „Bergen“: Ansicht zum Wrack, Werkzeug in die Hand.
function wrecks.on_click(event)
  local el = event.element
  if not (el and el.valid and el.tags and el.tags.nh == "wreck_go") then return false end
  local player = game.get_player(event.player_index)
  local w = all()[el.tags.wreck]
  if not (player and w and w.platform.valid and w.force == player.force.name) then return true end
  local surface = w.platform.surface
  if not player.force.is_chunk_charted(surface, {0, 0}) then player.force.chart_all(surface) end
  local hub = w.platform.hub
  player.set_controller{type = defines.controllers.remote, surface = surface,
    position = hub and hub.valid and hub.position or {0, 0}}
  pcall(function() player.zoom = 0.6 end)
  if player.clear_cursor() and player.cursor_stack then player.cursor_stack.set_stack{name = TOOL} end
  player.create_local_flying_text{text = {"nomad-hive.wreck-pick"}, create_at_cursor = true, color = GREEN,
    time_to_live = 150}
  return true
end

-- Test/Remote: Zustand aller Wracks.
function wrecks.status()
  local out = {}
  for id, w in pairs(storage.nh_wrecks or {}) do
    out[#out + 1] = {id = id, force = w.force, title = w.title, valid = w.platform.valid,
      left = math.max(0, w.ends_at - game.tick), queue = #w.queue, active = #w.active, got = w.got or 0,
      remaining = w.platform.valid and left_count(w) or 0}
  end
  return out
end

-- Test/Remote: bis zu `max` Gebäude des Wracks `id` vormerken.
function wrecks.mark_some(id, max)
  local w = all()[id]
  if not (w and w.platform.valid) then return -1 end
  local list = {}
  for _, e in pairs(w.platform.surface.find_entities_filtered{force = w.platform.force}) do
    if salvageable(w, e) and #list < (max or 10) then list[#list + 1] = e end
  end
  return wrecks.mark(game.forces[w.force], w.platform.surface, list, false)
end

return wrecks
