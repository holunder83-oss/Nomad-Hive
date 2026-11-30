-- Truppen-Leiste (User, 2026-11-30: „Markieren ist mühsam – feste Knöpfe über der Hotbar für die Truppen/Kasernen“,
-- „Angriff, Halten, Patrouille, Umschalt-Klick für weitere Befehle wie AoE4“).
-- Kleine Leiste über der Hotbar, nur wenn die Force auf dieser Oberfläche Kasernen oder Truppen hat:
--   oben  je Kaserne ein Knopf (Nummer, Truppen), „ohne Kaserne“, „Alle“ – Klick wählt, Umschalt-Klick ergänzt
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

local function place(player, frame, ps)
  if ps.location then frame.location = ps.location return end
  local res, scale = player.display_resolution, player.display_scale
  frame.location = {x = math.floor(res.width / 2 - 330 * scale), y = math.floor(res.height - 250 * scale)}
end

local function build(player, ps, groups, free)
  local old = player.gui.screen[NAME]
  if old then old.destroy() end
  local frame = player.gui.screen.add{type = "frame", name = NAME, direction = "vertical"}
  frame.style.padding = 4
  place(player, frame, ps)

  local top = frame.add{type = "flow", direction = "horizontal"}
  top.style.vertical_align = "center"
  local drag = top.add{type = "empty-widget", style = "draggable_space"}
  drag.style.width = 12
  drag.style.height = 36
  drag.drag_target = frame
  -- Je Gruppe: Knopf (Zahl = Truppen) und darunter die Kasernen-Nummer.
  local function group_button(name, sprite, number, selected, tooltip, caption)
    local col = top.add{type = "flow", direction = "vertical"}
    col.style.vertical_spacing = 0
    col.style.horizontal_align = "center"
    col.add{type = "sprite-button", name = name, sprite = sprite, number = number, tooltip = tooltip,
      style = selected and "yellow_slot_button" or "slot_button"}
    col.add{type = "label", caption = caption}.style.font = "default-small"
  end
  for _, g in ipairs(groups) do
    local tip = {"nomad-hive.bar-group-tip", g.no, g.units, g.garrison}
    group_button("nh_ab_g_" .. g.no, "item/nh-ally-barracks", g.units, ps.sel[g.no] and not ps.sel.all, tip,
      g.boarded and {"nomad-hive.bar-no-boarded", g.no} or {"nomad-hive.bar-no", g.no})
  end
  if free > 0 then
    group_button("nh_ab_free", "item/nh-ally-soldier", free, ps.sel.free and not ps.sel.all,
      {"nomad-hive.bar-free-tip", free}, {"nomad-hive.bar-free"})
  end
  local all = top.add{type = "button", name = "nh_ab_all", caption = {"nomad-hive.bar-all"},
    style = ps.sel.all and "green_button" or "button"}
  all.style.minimal_width = 50

  local cmds = frame.add{type = "flow", direction = "horizontal"}
  for _, kind in ipairs(COMMANDS) do
    local armed = ps.armed == kind
    local b = cmds.add{type = "button", name = "nh_ab_c_" .. kind, caption = {"nomad-hive.bar-" .. kind},
      tooltip = {"nomad-hive.bar-" .. kind .. "-tip"}, style = armed and "green_button" or "button"}
    b.style.minimal_width = 70
    b.style.horizontal_align = "center"
  end
  if ps.armed then
    frame.add{type = "label", caption = {"nomad-hive.bar-armed"}, style = "bold_label"}
  end
end

-- Jede Sekunde: Leiste zeigen/aktualisieren (nur bei Änderung neu bauen).
function bar.tick()
  for _, player in pairs(game.connected_players) do
    local ps = pstate(player.index)
    local surface = player.surface
    local groups, free = {}, 0
    if not surface.platform then groups, free = allies.groups(player.force, surface) end
    local frame = player.gui.screen[NAME]
    if #groups == 0 and free == 0 then
      if frame then frame.destroy() end
      ps.sig, ps.armed = nil, nil
    else
      local parts = {sel_key(ps.sel), tostring(ps.armed), tostring(free)}
      for _, g in ipairs(groups) do parts[#parts + 1] = g.no .. ":" .. g.units .. ":" .. g.garrison end
      local sig = table.concat(parts, "|")
      if not (frame and frame.valid) or sig ~= ps.sig then
        ps.sig = sig
        build(player, ps, groups, free)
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
  local no = name:match("^nh_ab_g_(%d+)$")
  if no or name == "nh_ab_free" then
    local key = no and tonumber(no) or "free"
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
