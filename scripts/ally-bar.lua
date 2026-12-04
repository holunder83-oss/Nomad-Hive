-- Truppen-Leiste (User, 2026-11-30: „Markieren ist mühsam – feste Knöpfe über der Hotbar für die Truppen/Kasernen“,
-- „Angriff, Halten, Patrouille, Umschalt-Klick für weitere Befehle wie AoE4“).
-- Kleine Leiste links neben der Hotbar, nur wenn die Force auf dieser Oberfläche Kasernen oder Truppen hat:
--   oben  „Alle“, darunter je einzelner Truppenart ein Knopf (User 2026-12-04: Soldat, Panzer, Gewehr-Droide …), in
--         Reihen nach Gruppe (Soldaten/Drohnen, Fahrzeuge, Droiden) – Klick wählt, Umschalt-Klick ergänzt
--   unten Befehle: Angriff / Patrouille (danach ein Klick in Welt oder Karte, Umschalt-Klick = weiterer Wegpunkt,
--         Rechtsklick = fertig), Halten (Position, nur in Reichweite schießen), Stopp, Folgen, Wache,
--         Einsteigen/Aussteigen (sofort).
local allies = require("scripts.allies")

local bar = {}

local NAME = "nh_ally_bar"
-- Halten mit Zielpunkt (User, 2026-12-04: „diese Stellung halten“)
local CLICK_KINDS = {attack = true, patrol = true, hold = true}
local COMMANDS = {"attack", "patrol", "hold", "stop", "follow", "guard", "board", "unboard"}
-- Angriff mit Werkzeug in der Hand (prototypes/allies.lua): Gebäude markieren wie im Schiffskampf
local TOOL = "nh-troop-attack"
local MAX_TARGETS = 30

local function pstate(index)
  storage.nh_bar = storage.nh_bar or {}
  storage.nh_bar[index] = storage.nh_bar[index] or {sel = {all = true}}
  return storage.nh_bar[index]
end

local function sel_key(sel)
  local keys = {}
  for k in pairs(sel) do keys[#keys + 1] = tostring(k) end
  table.sort(keys)
  return table.concat(keys, ",")
end

-- Standardplatz: links neben der Hotbar, unten bündig (User: „die Leiste liegt vor der Hotbar, schieb sie links
-- daneben“). Hotbar samt Waffen-Feldern reicht etwa HOTBAR_HALF Pixel links von der Bildschirmmitte.
local HOTBAR_HALF = 340
local BAR_W = 300
local PER_ROW = 6
local LOC_VERSION = 3  -- frühere Standardplätze verwerfen (v3: Leiste mit Knopf je Truppenart ist höher)

local function place(player, frame, ps, height)
  if ps.loc_v ~= LOC_VERSION then ps.location, ps.loc_v = nil, LOC_VERSION end
  if ps.location then frame.location = ps.location return end
  local res, scale = player.display_resolution, player.display_scale
  frame.location = {x = math.max(4, math.floor(res.width / 2 - (HOTBAR_HALF + BAR_W) * scale)),
    y = math.floor(res.height - (height + 6) * scale)}
end

local function valid_sel(k)
  return k == "all" or prototypes.item[k] ~= nil or prototypes.entity[k] ~= nil
end

local function type_sprite(t)
  if prototypes.item[t] then return "item/" .. t end
  if prototypes.entity[t] then return "entity/" .. t end
  return "item/nh-ally-soldier"
end

local function type_name(t)
  local p = prototypes.item[t] or prototypes.entity[t]
  return p and p.localised_name or t
end

-- Reihen: je Gruppe (Soldaten/Drohnen zusammen, Fahrzeuge, Flugzeuge, Droiden) höchstens PER_ROW Knöpfe je Reihe.
local ROW_OF = {soldier = 1, drone = 1, vehicle = 2, air = 3, droid = 4}
local function rows_of(groups)
  local rows, cur, cur_row = {}, nil, nil
  for _, g in ipairs(groups) do
    local r = ROW_OF[g.kind] or 5
    if r ~= cur_row or #cur >= PER_ROW then
      cur = {}
      rows[#rows + 1] = cur
      cur_row = r
    end
    cur[#cur + 1] = g
  end
  return rows
end

local function build(player, ps, groups, barracks, boarded)
  local old = player.gui.screen[NAME]
  if old then old.destroy() end
  local rows = rows_of(groups)
  local frame = player.gui.screen.add{type = "frame", name = NAME, direction = "vertical"}
  frame.style.padding = 4
  frame.style.width = BAR_W
  place(player, frame, ps, 40 + #rows * 54 + 64)

  -- Kopf: Griff, Kasernen, „Alle“
  local top = frame.add{type = "flow", direction = "horizontal"}
  top.style.vertical_align = "center"
  local drag = top.add{type = "empty-widget", style = "draggable_space"}
  drag.style.width = 12
  drag.style.height = 28
  drag.drag_target = frame
  local total, aboard = 0, 0
  for _, g in ipairs(groups) do total, aboard = total + g.units, aboard + g.garrison end
  local info = top.add{type = "label", caption = boarded and {"nomad-hive.bar-barracks-boarded", barracks}
    or {"nomad-hive.bar-barracks", barracks}}
  info.style.font = "default-small"
  local fill = top.add{type = "empty-widget"}
  fill.style.horizontally_stretchable = true
  local all = top.add{type = "button", name = "nh_ab_all", caption = {"nomad-hive.bar-all-count", total},
    tooltip = {"nomad-hive.bar-all-tip", total, aboard}, style = ps.sel.all and "green_button" or "button"}
  all.style.minimal_width = 70

  -- Je Truppenart ein Knopf (Zahl = draußen, darunter „+n“ an Bord)
  for _, row in ipairs(rows) do
    local flow = frame.add{type = "flow", direction = "horizontal"}
    flow.style.horizontal_spacing = 2
    for _, g in ipairs(row) do
      local col = flow.add{type = "flow", direction = "vertical"}
      col.style.vertical_spacing = 0
      col.style.horizontal_align = "center"
      local selected = ps.sel[g.type] and not ps.sel.all
      col.add{type = "sprite-button", name = "nh_ab_k_" .. g.type, sprite = type_sprite(g.type), number = g.units,
        tooltip = {"nomad-hive.bar-type-tip", type_name(g.type), g.units, g.garrison},
        style = selected and "yellow_slot_button" or "slot_button"}
      local l = col.add{type = "label", caption = g.garrison > 0 and {"nomad-hive.bar-type-aboard", g.garrison} or ""}
      l.style.font = "default-small"
    end
  end

  -- Befehle in zwei Reihen zu 4, damit die Leiste schmal bleibt.
  local row
  for i, kind in ipairs(COMMANDS) do
    if i == 1 or i == 5 then
      row = frame.add{type = "flow", direction = "horizontal"}
      row.style.horizontal_spacing = 2
    end
    local armed = ps.armed == kind
    local b = row.add{type = "button", name = "nh_ab_c_" .. kind, caption = {"nomad-hive.bar-" .. kind},
      tooltip = {"nomad-hive.bar-" .. kind .. "-tip"}, style = armed and "green_button" or "button"}
    b.style.width = 70
    b.style.horizontal_align = "center"
    b.style.left_padding, b.style.right_padding = 2, 2
  end
end

local holds_tool, disarm  -- unten definiert, hier schon gebraucht (sonst wären es nil-Globale)

-- Jede Sekunde: Leiste zeigen/aktualisieren (nur bei Änderung neu bauen).
function bar.tick()
  -- Mit ERM (erm_unit_control) steuert dessen Einheitensteuerung alle Truppen; die Leiste bleibt versteckt
  -- (User, 2026-12-04). Nomad Hive weicht dort aus (allies.taken_over).
  if allies.uc_active() then
    for _, player in pairs(game.connected_players) do
      local frame = player.gui.screen[NAME]
      if frame and frame.valid then frame.destroy() end
      local ps = pstate(player.index)
      if ps.armed then disarm(player, ps) end
      ps.sig = nil
    end
    return
  end
  for _, player in pairs(game.connected_players) do
    local ps = pstate(player.index)
    -- Auswahl aus der Kasernen-Zeit (Nummern) verwerfen
    for k in pairs(ps.sel) do
      if not valid_sel(k) then ps.sel = {all = true} break end
    end
    -- Angriffs-Werkzeug weggelegt (Q) → Angriff nicht mehr scharf
    if ps.armed == "attack" and not holds_tool(player) then ps.armed, ps.last = nil, nil end
    local surface = player.surface
    local groups, barracks, boarded = {}, 0, false
    if not surface.platform then groups, barracks, boarded = allies.groups(player.force, surface) end
    local frame = player.gui.screen[NAME]
    if #groups == 0 and barracks == 0 then
      if frame then frame.destroy() end
      if ps.armed then disarm(player, ps) end
      ps.sig = nil
    else
      local parts = {sel_key(ps.sel), tostring(ps.armed), tostring(barracks), tostring(boarded)}
      for _, g in ipairs(groups) do parts[#parts + 1] = g.type .. ":" .. g.units .. ":" .. g.garrison end
      local sig = table.concat(parts, "|")
      if not (frame and frame.valid) or sig ~= ps.sig then
        ps.sig = sig
        build(player, ps, groups, barracks, boarded)
      end
    end
  end
end

holds_tool = function(player)
  local cs = player.cursor_stack
  return cs and cs.valid_for_read and cs.name == TOOL
end

disarm = function(player, ps)
  ps.armed, ps.last = nil, nil
  if holds_tool(player) then player.clear_cursor() end
end

local function refresh(player)
  pstate(player.index).sig = nil
  bar.tick()
end

-- Klick auf die Leiste. Gibt true zurück, wenn er uns gehörte.
function bar.on_click(event)
  local el = event.element
  if not (el and el.valid and el.name:sub(1, 6) == "nh_ab_") then return false end
  local player = game.get_player(event.player_index)
  local ps = pstate(player.index)
  local name = el.name
  local key = name:match("^nh_ab_k_(.+)$")
  if key then
    if event.shift and not ps.sel.all then
      ps.sel[key] = (not ps.sel[key]) or nil
      if not next(ps.sel) then ps.sel = {all = true} end
    else
      ps.sel = {[key] = true}
    end
  elseif name == "nh_ab_all" then
    ps.sel = {all = true}
  else
    local kind = name:match("^nh_ab_c_(.+)$")
    if CLICK_KINDS[kind] then
      local was = ps.armed
      disarm(player, ps)
      if was ~= kind then
        ps.armed = kind
        ps.armed_tick = event.tick
        -- Angriff: Werkzeug in die Hand (Klick = Ziel markieren, Rahmen = mehrere)
        if kind == "attack" and not (player.clear_cursor() and player.cursor_stack
          and player.cursor_stack.set_stack{name = TOOL}) then
          ps.armed = nil
        end
      end
      if ps.armed then
        player.create_local_flying_text{text = {"nomad-hive.bar-armed" .. (kind == "attack" and "-attack" or "")},
          create_at_cursor = true}
      end
    elseif kind then
      disarm(player, ps)
      local n = allies.order(player, ps.sel, kind)
      player.create_local_flying_text{text = {"nomad-hive.bar-done-" .. kind, n}, create_at_cursor = true}
    end
  end
  refresh(player)
  return true
end

local function marker(player, pos, from)
  rendering.draw_circle{color = {r = 0.3, g = 0.6, b = 1, a = 0.8}, radius = 1.2, width = 3, filled = false,
    target = pos, surface = player.surface, players = {player}, time_to_live = 240, draw_on_ground = true}
  if from then
    rendering.draw_line{color = {r = 0.3, g = 0.6, b = 1, a = 0.6}, width = 2, from = from, to = pos,
      surface = player.surface, players = {player}, time_to_live = 240, dash_length = 1, gap_length = 0.5,
      draw_on_ground = true}
  end
end

-- Maus-Eingaben (prototypes/allies.lua): Klick = Ziel, Umschalt-Klick = weiterer Wegpunkt, Rechtsklick = Ende.
function bar.on_input(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  local ps = pstate(player.index)
  if not ps.armed then return end
  if event.input_name == "nh-troops-cancel" then
    disarm(player, ps)
    refresh(player)
    return
  end
  if ps.armed == "attack" then return end  -- Angriff läuft über das Werkzeug (bar.on_selected)
  if event.in_gui or event.tick == ps.armed_tick then return end
  local pos = event.cursor_position
  local queue = event.input_name == "nh-troops-queue" and ps.armed ~= "hold"
  local n = allies.order(player, ps.sel, ps.armed, pos, queue)
  marker(player, pos, queue and ps.last or nil)
  player.create_local_flying_text{text = {"nomad-hive.bar-done-" .. ps.armed, n}, position = pos}
  if queue then
    ps.last = pos
  else
    ps.armed, ps.last = nil, nil
  end
  refresh(player)
end

local function target_marker(player, e)
  rendering.draw_circle{color = {r = 1, g = 0.25, b = 0.1, a = 0.9}, radius = 1.2 + math.min(3, e.get_radius()),
    width = 3, filled = false, target = e, surface = e.surface, players = {player}, time_to_live = 240}
end

-- Angriffs-Werkzeug (User, 2026-12-04: „Angreifen wie im Weltraum – Gebäude markieren“): Klick = genau das Ziel
-- unter der Maus (daneben: nächstes in 2 Feldern), Rahmen = jedes Ziel darin (Gebäude zuerst, höchstens MAX_TARGETS),
-- die Truppen verteilen sich darauf und arbeiten die Liste ab. Ins Leere = Gebiet angreifen wie bisher.
-- Umschalt (alt) = anhängen, Werkzeug bleibt in der Hand.
function bar.on_selected(event, alt)
  if event.item ~= TOOL then return false end
  local player = game.get_player(event.player_index)
  if not player then return true end
  local ps = pstate(player.index)
  if ps.armed ~= "attack" then
    player.clear_cursor()
    return true
  end
  local a = event.area
  local cx, cy = (a.left_top.x + a.right_bottom.x) / 2, (a.left_top.y + a.right_bottom.y) / 2
  local dragged = (a.right_bottom.x - a.left_top.x) > 1 or (a.right_bottom.y - a.left_top.y) > 1
  local force = player.force
  local function ok(e)
    return e.valid and e.is_entity_with_health and e.force ~= force and force.is_enemy(e.force)
  end
  local targets = {}
  if dragged then
    local units = {}
    for _, e in pairs(event.entities) do
      if ok(e) then
        if e.type == "unit" then units[#units + 1] = e
        elseif #targets < MAX_TARGETS then targets[#targets + 1] = e end
      end
    end
    for _, e in ipairs(units) do
      if #targets >= MAX_TARGETS then break end
      targets[#targets + 1] = e
    end
  else
    local best, bd
    local function consider(list)
      for _, e in pairs(list) do
        if ok(e) then
          local d = (e.position.x - cx) ^ 2 + (e.position.y - cy) ^ 2
          if not bd or d < bd then best, bd = e, d end
        end
      end
    end
    consider(event.entities)
    if not best then consider(event.surface.find_entities_filtered{position = {cx, cy}, radius = 2}) end
    targets[1] = best
  end
  local pos = {x = cx, y = cy}
  local n
  if #targets > 0 then
    n = allies.order(player, ps.sel, "attack", pos, alt, targets)
    for _, e in ipairs(targets) do target_marker(player, e) end
    player.create_local_flying_text{text = {"nomad-hive.bar-done-attack-targets", n, #targets}, position = pos}
  else
    n = allies.order(player, ps.sel, "attack", pos, alt)
    marker(player, pos, alt and ps.last or nil)
    player.create_local_flying_text{text = {"nomad-hive.bar-done-attack", n}, position = pos}
  end
  if alt then
    ps.last = pos
  else
    disarm(player, ps)
  end
  refresh(player)
  return true
end

function bar.on_moved(event)
  local el = event.element
  if el and el.valid and el.name == NAME then pstate(event.player_index).location = el.location end
end

-- Auflösung/Massstab geändert: Leiste neu an den Standardplatz (falls nicht verschoben).
function bar.on_display(event)
  local player = game.get_player(event.player_index)
  if player then refresh(player) end
end

return bar
