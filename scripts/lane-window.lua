-- Kampflinien-Fenster (User, 2026-12-05): „Kampflinie hinzufügen, dann auswählen, wie viele von welchen Geschützen
-- man in dieser Linie hat, danach speichern. Im Kampf kann man danach die Linie auswählen und welche Art von Linie
-- und diese dann ziehen. So ist es individuell machbar.“
-- Geöffnet über den Kampflinien-Knopf in der Hub-Leiste (scripts/gui.lua). Bearbeitet wird ein Entwurf
-- (storage.nh_lane_draft[Spieler]); erst „Speichern“ schreibt ihn ins Schiff (lanes.set_groups). Dazu die
-- Linien-Vorlage (speichern nur im Kampf, Hook on_save_template aus battle-bar.lua).

local lanes = require("scripts.lanes")
local combat = require("scripts.combat")

local win = {}

local NAME = "nh_lane_window"
local MAX_GROUPS = 8
-- Höhe der Liste, darüber wird gescrollt (User 2026-12-06: „man muss scrollen können, ich habe zu viele Geschütze“)
local LIST_HEIGHT = 560
local AUTO_COLUMNS = 8

local function drafts()
  storage.nh_lane_draft = storage.nh_lane_draft or {}
  return storage.nh_lane_draft
end

-- Geschütze des Schiffs je Art: {{name, count}} (sortiert)
local function kinds_of(own)
  local by, order = {}, {}
  for _, t in pairs(own.surface.find_entities_filtered{type = lanes.TYPES, force = own.force}) do
    if not by[t.name] then
      by[t.name] = 0
      order[#order + 1] = t.name
    end
    by[t.name] = by[t.name] + 1
  end
  table.sort(order)
  local out = {}
  for _, n in pairs(order) do out[#out + 1] = {name = n, count = by[n]} end
  return out
end

local function copy(list)
  local out = {}
  for _, e in pairs(list) do
    local c = {}
    for k, v in pairs(e.counts or {}) do c[k] = v end
    out[#out + 1] = {id = e.id, label = e.label, counts = c}
  end
  return out
end

-- Wie viele Geschütze der Art `kind` noch frei sind (nicht in anderen Kampflinien des Entwurfs)
local function free_of(d, kind, total, except)
  local used = 0
  for i, e in pairs(d.list) do
    if i ~= except then used = used + (e.counts[kind] or 0) end
  end
  return math.max(0, total - used)
end

local function sprite_of(name)
  if prototypes.item[name] then return "item/" .. name end
  return "entity/" .. name
end

-- Auto-Linien je Geschützart (User 2026-12-07: „gemeint war nur, ob die Kampflinien am Anfang vom Kampf gezeichnet
-- werden, nicht die ganze Automatik“): aus = diese Art bekommt keine automatische Linie (g.auto_lanes), feuert aber
-- weiter selbst. Die Automatik schaltet weiter der Rechtsklick auf die Waffe in der Gefechtsleiste.
local function auto_button(b, own, name)
  local on = combat.group(own, name).auto_lanes ~= false
  b.style = on and "slot_sized_button_green" or "slot_sized_button_red"
  b.tooltip = {"", prototypes.entity[name].localised_name, "\n", {on and "nomad-hive.lw-auto-on" or "nomad-hive.lw-auto-off"}}
end

local function add_auto(parent, player, own, kinds)
  if #kinds == 0 or not combat.auto_unlocked(player.force) then return end
  local box = parent.add{type = "frame", name = "nh_auto", style = "bordered_frame", direction = "vertical"}
  local head = box.add{type = "flow", direction = "horizontal"}
  head.style.vertical_align = "center"
  head.style.horizontal_spacing = 6
  head.add{type = "label", caption = {"nomad-hive.lw-auto"}, tooltip = {"nomad-hive.lw-auto-tooltip"},
    style = "caption_label"}
  local fill = head.add{type = "empty-widget"}
  fill.style.horizontally_stretchable = true
  head.add{type = "button", caption = {"nomad-hive.lw-auto-all-on"}, tags = {nh = "lw_auto_all", on = true}}
  head.add{type = "button", caption = {"nomad-hive.lw-auto-all-off"}, tags = {nh = "lw_auto_all", on = false}}
  local grid = box.add{type = "table", name = "nh_auto_grid", column_count = AUTO_COLUMNS}
  grid.style.horizontal_spacing = 2
  grid.style.vertical_spacing = 2
  for _, k in pairs(kinds) do
    local b = grid.add{type = "sprite-button", name = k.name, sprite = sprite_of(k.name), number = k.count,
      tags = {nh = "lw_auto", kind = k.name}}
    auto_button(b, own, k.name)
  end
end

local function build(player)
  local d = drafts()[player.index]
  local own = d and player.force.platforms[d.own]
  local old = player.gui.screen[NAME]
  local loc = old and old.location
  if old then old.destroy() end
  if not (own and own.valid) then return end
  local frame = player.gui.screen.add{type = "frame", name = NAME, direction = "vertical"}
  if loc then frame.location = loc else frame.auto_center = true end
  player.opened = frame
  local title = frame.add{type = "flow", direction = "horizontal"}
  title.style.horizontal_spacing = 8
  title.drag_target = frame
  title.add{type = "label", caption = {"nomad-hive.lw-title", own.name}, style = "frame_title",
    ignored_by_interaction = true}
  local drag = title.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.horizontally_stretchable = true
  drag.style.height = 24
  drag.drag_target = frame
  title.add{type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
    tags = {nh = "lw_close"}}

  local inner = frame.add{type = "frame", name = "nh_inner", style = "inside_shallow_frame_with_padding",
    direction = "vertical"}
  local body = inner.add{type = "flow", name = "nh_body", direction = "vertical"}
  body.style.vertical_spacing = 8
  local hint = body.add{type = "label", caption = {"nomad-hive.lw-hint"}}
  hint.style.single_line = false
  hint.style.maximal_width = 640
  local kinds = kinds_of(own)
  if #kinds == 0 then
    body.add{type = "label", caption = {"nomad-hive.bar-none"}, style = "bold_red_label"}
  end
  local scroll = body.add{type = "scroll-pane", name = "nh_scroll", horizontal_scroll_policy = "never",
    vertical_scroll_policy = "auto-and-reserve-space"}
  scroll.style.maximal_height = LIST_HEIGHT
  local list = scroll.add{type = "flow", name = "nh_list", direction = "vertical"}
  list.style.vertical_spacing = 8
  -- Auto-Linien je Art: jetzt im Auto-Feuer-Fenster (scripts/auto-fire.lua, User 2026-12-10)
  for i, e in pairs(d.list) do
    local box = list.add{type = "frame", name = "nh_lw_box_" .. i, style = "bordered_frame", direction = "vertical"}
    local head = box.add{type = "flow", direction = "horizontal"}
    head.style.vertical_align = "center"
    head.style.horizontal_spacing = 6
    local tf = head.add{type = "textfield", name = "nh_lw_label_" .. i, text = e.label}
    tf.style.width = 160
    local total = 0
    for _, n in pairs(e.counts) do total = total + n end
    head.add{type = "label", name = "nh_total", caption = {"nomad-hive.lw-count", total}}
    local fill = head.add{type = "empty-widget"}
    fill.style.horizontally_stretchable = true
    head.add{type = "sprite-button", style = "tool_button_red", sprite = "utility/trash",
      tooltip = {"nomad-hive.lw-delete"}, tags = {nh = "lw_del", i = i}}
    -- Je Geschützart: Schieberegler + Zahlenfeld (User: „nicht 50 mal + klicken“) + „/ frei“
    local grid = box.add{type = "table", name = "nh_grid", column_count = 2}
    grid.style.horizontal_spacing = 16
    grid.style.vertical_spacing = 2
    for _, k in pairs(kinds) do
      local free = free_of(d, k.name, k.count, i)
      local n = math.min(e.counts[k.name] or 0, free)
      e.counts[k.name] = n > 0 and n or nil
      local cell = grid.add{type = "flow", name = k.name, direction = "horizontal"}
      cell.style.vertical_align = "center"
      cell.style.horizontal_spacing = 4
      cell.add{type = "sprite", sprite = sprite_of(k.name), tooltip = prototypes.entity[k.name].localised_name}
      local sl = cell.add{type = "slider", name = "nh_s", minimum_value = 0, maximum_value = math.max(1, free),
        value = n, value_step = 1, discrete_values = true, tooltip = {"nomad-hive.lw-step"},
        tags = {nh = "lw_num", i = i, kind = k.name}}
      sl.style.width = 120
      sl.enabled = free > 0
      local tf = cell.add{type = "textfield", name = "nh_t", text = tostring(n), numeric = true,
        allow_decimal = false, allow_negative = false, lose_focus_on_confirm = true, tooltip = {"nomad-hive.lw-step"},
        tags = {nh = "lw_num", i = i, kind = k.name}}
      tf.style.width = 44
      tf.style.horizontal_align = "center"
      cell.add{type = "label", name = "nh_f", caption = "/ " .. free}.style.width = 36
    end
  end
  local row = body.add{type = "flow", direction = "horizontal"}
  row.style.horizontal_spacing = 8
  if #d.list < MAX_GROUPS and #kinds > 0 then
    row.add{type = "button", caption = {"nomad-hive.lw-add"}, tags = {nh = "lw_new"}}
  end
  local fill = row.add{type = "empty-widget"}
  fill.style.horizontally_stretchable = true
  row.add{type = "button", style = "confirm_button", caption = {"nomad-hive.lw-save"}, tags = {nh = "lw_save"}}

  -- Vorlage (früher Links-/Rechtsklick auf den Hub-Knopf), erst mit der Forschung Auto-Zielen
  if not (win.tpl_available and win.tpl_available(player.force)) then return end
  body.add{type = "line"}
  local tpl = lanes.template(own)
  local trow = body.add{type = "flow", direction = "horizontal"}
  trow.style.vertical_align = "center"
  trow.style.horizontal_spacing = 8
  trow.add{type = "label", caption = tpl and {"nomad-hive.lw-tpl-has", #tpl} or {"nomad-hive.lw-tpl-none"}}
  local f2 = trow.add{type = "empty-widget"}
  f2.style.horizontally_stretchable = true
  trow.add{type = "button", caption = {"nomad-hive.lw-tpl-save"}, tooltip = {"nomad-hive.lw-tpl-save-tooltip"},
    tags = {nh = "lw_tpl_save"}}
  if tpl then
    trow.add{type = "button", style = "red_button", caption = {"nomad-hive.lw-tpl-clear"}, tags = {nh = "lw_tpl_clear"}}
  end
end

function win.open(player, own)
  drafts()[player.index] = {own = own.index, list = copy(lanes.groups(own.index))}
  build(player)
end

function win.close(player)
  local f = player.gui.screen[NAME]
  if f then f.destroy() end
  drafts()[player.index] = nil
end

-- Namen aus den Textfeldern in den Entwurf übernehmen (vor jedem Neuaufbau)
local function read_labels(player, d)
  local f = player.gui.screen[NAME]
  if not f then return end
  local function walk(el)
    for _, c in pairs(el.children) do
      local i = c.name and tonumber(c.name:match("^nh_lw_label_(%d+)$"))
      if i and d.list[i] then
        local t = c.text:gsub("^%s+", ""):gsub("%s+$", "")
        if t ~= "" then d.list[i].label = t:sub(1, 24) end
      end
      walk(c)
    end
  end
  walk(f)
end

local function say(player, text, color)
  player.create_local_flying_text{text = text, create_at_cursor = true, color = color, time_to_live = 120}
end

-- Hooks (battle-bar.lua): Vorlage im Kampf speichern; Vorlage verfügbar (Forschung)?
win.on_save_template = nil
win.tpl_available = nil

function win.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and type(tags.nh) == "string" and tags.nh:sub(1, 3) == "lw_") then return false end
  -- Klick in Regler/Zahlenfeld: nichts neu bauen (on_value übernimmt)
  if tags.nh == "lw_num" then return true end
  local player = game.get_player(event.player_index)
  local d = drafts()[player.index]
  local own = d and player.force.platforms[d.own]
  -- Auto-Feuer: Knopf an Ort und Stelle umfärben (kein Neuaufbau, die Liste bleibt, wo sie hingescrollt ist)
  if (tags.nh == "lw_auto" or tags.nh == "lw_auto_all") and own and own.valid then
    local f = player.gui.screen[NAME]
    local list = f and f.nh_inner and f.nh_inner.nh_body.nh_scroll.nh_list
    local grid = list and list.nh_auto and list.nh_auto.nh_auto_grid
    for _, k in pairs(kinds_of(own)) do
      if tags.nh == "lw_auto_all" or k.name == tags.kind then
        local g = combat.group(own, k.name)
        if tags.nh == "lw_auto" then g.auto_lanes = g.auto_lanes == false and nil or false
        elseif tags.on then g.auto_lanes = nil
        else g.auto_lanes = false end
        if grid and grid[k.name] then auto_button(grid[k.name], own, k.name) end
      end
    end
    return true
  end
  if tags.nh == "lw_close" or not (own and own.valid) then
    win.close(player)
    return true
  end
  read_labels(player, d)
  if tags.nh == "lw_new" then
    d.list[#d.list + 1] = {label = "L" .. (#d.list + 1), counts = {}}
  elseif tags.nh == "lw_del" then
    table.remove(d.list, tags.i)
  elseif tags.nh == "lw_save" then
    lanes.set_groups(own.index, copy(d.list))
    d.list = copy(lanes.groups(own.index))
    say(player, {"nomad-hive.lw-saved", #d.list}, {r = 0.4, g = 0.9, b = 1})
  elseif tags.nh == "lw_tpl_save" then
    if win.on_save_template then win.on_save_template(player, own) end
  elseif tags.nh == "lw_tpl_clear" then
    lanes.clear_template(own)
    say(player, {"nomad-hive.bar-template-cleared"}, {r = 0.8, g = 0.8, b = 0.8})
  end
  build(player)
  if tags.nh == "lw_new" then
    local f = player.gui.screen[NAME]
    local scroll = f and f.nh_inner and f.nh_inner.nh_body.nh_scroll
    if scroll then scroll.scroll_to_bottom() end
  end
  return true
end

-- Zahlen ändern ohne Neuaufbau (sonst bricht das Ziehen des Reglers ab): Wert setzen, dann in allen Kampflinien
-- Regler-Grenzen, „/ frei“ und Summen nachziehen.
local function refresh(player, d, own, skip)
  local f = player.gui.screen[NAME]
  local body = f and f.nh_inner and f.nh_inner.nh_body
  body = body and body.nh_scroll and body.nh_scroll.nh_list
  if not body then return end
  local kinds = kinds_of(own)
  for i, e in pairs(d.list) do
    local box = body["nh_lw_box_" .. i]
    if box then
      local total = 0
      for _, k in pairs(kinds) do
        local cell = box.nh_grid and box.nh_grid[k.name]
        local free = free_of(d, k.name, k.count, i)
        local n = math.min(e.counts[k.name] or 0, free)
        e.counts[k.name] = n > 0 and n or nil
        total = total + n
        if cell then
          cell.nh_s.set_slider_minimum_maximum(0, math.max(1, free))
          cell.nh_s.enabled = free > 0
          if cell.nh_s ~= skip then cell.nh_s.slider_value = n end
          if cell.nh_t ~= skip then cell.nh_t.text = tostring(n) end
          cell.nh_f.caption = "/ " .. free
        end
      end
      box.children[1].nh_total.caption = {"nomad-hive.lw-count", total}
    end
  end
end

-- Regler gezogen oder Zahl eingetippt
function win.on_value(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and tags.nh == "lw_num") then return false end
  local player = game.get_player(event.player_index)
  local d = drafts()[player.index]
  local own = d and player.force.platforms[d.own]
  local e = d and d.list[tags.i]
  if not (own and own.valid and e) then return true end
  local v
  if el.type == "slider" then v = math.floor(el.slider_value + 0.5) else v = tonumber(el.text) end
  if not v then return true end  -- leeres Feld beim Tippen: noch nichts ändern
  local total = 0
  for _, k in pairs(kinds_of(own)) do if k.name == tags.kind then total = k.count end end
  local n = math.max(0, math.min(free_of(d, tags.kind, total, tags.i), v))
  e.counts[tags.kind] = n > 0 and n or nil
  -- Feld beim Tippen nur überschreiben, wenn die Zahl zu groß war
  refresh(player, d, own, (el.type == "textfield" and n == v) and el or (el.type == "slider" and el) or nil)
  return true
end

function win.on_closed(event)
  if event.element and event.element.valid and event.element.name == NAME then
    local player = game.get_player(event.player_index)
    if player then win.close(player) end
  end
end

return win
