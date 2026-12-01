-- Truppen-Leiste (User, 2026-11-30: „Markieren ist mühsam – feste Knöpfe über der Hotbar für die Truppen/Kasernen“,
-- „Angriff, Halten, Patrouille, Umschalt-Klick für weitere Befehle wie AoE4“).
-- Kleine Leiste links neben der Hotbar, nur wenn die Force auf dieser Oberfläche Kasernen oder Truppen hat:
--   oben  je Truppenart ein Knopf (Soldaten, Drohnen, Fahrzeuge), „Alle“ – Klick wählt, Umschalt-Klick ergänzt
--   unten Befehle: Angriff / Patrouille (danach ein Klick in Welt oder Karte, Umschalt-Klick = weiterer Wegpunkt,
--         Rechtsklick = fertig), Halten, Folgen, Wache, Einsteigen/Aussteigen (sofort).
local allies = require("scripts.allies")

local bar = {}

local NAME = "nh_ally_bar"
local CLICK_KINDS = {attack = true, patrol = true}
local COMMANDS = {"attack", "patrol", "hold", "follow", "guard", "board", "unboard"}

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
local BAR_W, BAR_H = 300, 136
local LOC_VERSION = 2  -- frühere Standardplätze (über der Hotbar) verwerfen

local function place(player, frame, ps)
  if ps.loc_v ~= LOC_VERSION then ps.location, ps.loc_v = nil, LOC_VERSION end
  if ps.location then frame.location = ps.location return end
  local res, scale = player.display_resolution, player.display_scale
  frame.location = {x = math.max(4, math.floor(res.width / 2 - (HOTBAR_HALF + BAR_W) * scale)),
    y = math.floor(res.height - (BAR_H + 6) * scale)}
end

local VALID_SEL = {all = true, soldier = true, drone = true, vehicle = true, droid = true}
local SPRITE = {soldier = "item/nh-ally-soldier", drone = "item/nh-ally-drone"}
local function kind_sprite(kind)
  if SPRITE[kind] then return SPRITE[kind] end
  if kind == "droid" then
    return prototypes.item["droid-rifle"] and "item/droid-rifle" or "item/nh-ally-soldier"
  end
  for _, n in pairs{"nh-av-tank", "nh-av-car"} do
    if prototypes.item[n] then return "item/" .. n end
  end
  return "item/car"
end

local function build(player, ps, groups, barracks, boarded)
  local old = player.gui.screen[NAME]
  if old then old.destroy() end
  local frame = player.gui.screen.add{type = "frame", name = NAME, direction = "vertical"}
  frame.style.padding = 4
  frame.style.width = BAR_W
  place(player, frame, ps)

  local top = frame.add{type = "flow", direction = "horizontal"}
  top.style.vertical_align = "center"
  local drag = top.add{type = "empty-widget", style = "draggable_space"}
  drag.style.width = 12
  drag.style.height = 36
  drag.drag_target = frame
  -- Je Truppenart: Knopf (Zahl = Truppen draussen) und darunter der Name.
  for _, g in ipairs(groups) do
    local col = top.add{type = "flow", direction = "vertical"}
    col.style.vertical_spacing = 0
    col.style.horizontal_align = "center"
    local selected = ps.sel[g.kind] and not ps.sel.all
    col.add{type = "sprite-button", name = "nh_ab_k_" .. g.kind, sprite = kind_sprite(g.kind), number = g.units,
      tooltip = {"nomad-hive.bar-kind-tip", {"nomad-hive.bar-kind-" .. g.kind}, g.units, g.garrison},
      style = selected and "yellow_slot_button" or "slot_button"}
    local l = col.add{type = "label", caption = g.garrison > 0 and {"nomad-hive.bar-kind-aboard", {"nomad-hive.bar-kind-" .. g.kind}, g.garrison}
      or {"nomad-hive.bar-kind-" .. g.kind}}
    l.style.font = "default-small"
  end
  local fill = top.add{type = "empty-widget"}
  fill.style.horizontally_stretchable = true
  local right = top.add{type = "flow", direction = "vertical"}
  right.style.vertical_spacing = 0
  right.style.horizontal_align = "right"
  local all = right.add{type = "button", name = "nh_ab_all", caption = {"nomad-hive.bar-all"},
    style = ps.sel.all and "green_button" or "button"}
  all.style.minimal_width = 56
  local info = right.add{type = "label", caption = boarded and {"nomad-hive.bar-barracks-boarded", barracks}
    or {"nomad-hive.bar-barracks", barracks}}
  info.style.font = "default-small"

  -- Befehle in zwei Reihen (4 + 3), damit die Leiste schmal bleibt.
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

-- Jede Sekunde: Leiste zeigen/aktualisieren (nur bei Änderung neu bauen).
function bar.tick()
  for _, player in pairs(game.connected_players) do
    local ps = pstate(player.index)
    -- Auswahl aus der Kasernen-Zeit (Nummern) verwerfen
    for k in pairs(ps.sel) do
      if not VALID_SEL[k] then ps.sel = {all = true} break end
    end
    local surface = player.surface
    local groups, barracks, boarded = {}, 0, false
    if not surface.platform then groups, barracks, boarded = allies.groups(player.force, surface) end
    local frame = player.gui.screen[NAME]
    if #groups == 0 and barracks == 0 then
      if frame then frame.destroy() end
      ps.sig, ps.armed = nil, nil
    else
      local parts = {sel_key(ps.sel), tostring(ps.armed), tostring(barracks), tostring(boarded)}
      for _, g in ipairs(groups) do parts[#parts + 1] = g.kind .. ":" .. g.units .. ":" .. g.garrison end
      local sig = table.concat(parts, "|")
      if not (frame and frame.valid) or sig ~= ps.sig then
        ps.sig = sig
        build(player, ps, groups, barracks, boarded)
      end
    end
  end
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
      ps.armed = (ps.armed ~= kind) and kind or nil
      ps.armed_tick = event.tick
      if ps.armed then player.create_local_flying_text{text = {"nomad-hive.bar-armed"}, create_at_cursor = true} end
    elseif kind then
      ps.armed = nil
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
    ps.armed, ps.last = nil, nil
    refresh(player)
    return
  end
  if event.in_gui or event.tick == ps.armed_tick then return end
  local pos = event.cursor_position
  local queue = event.input_name == "nh-troops-queue"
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
