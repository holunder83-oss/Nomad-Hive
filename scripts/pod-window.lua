-- Enterkapseln (User 2026-12-06: „Wie die Feuerlinien auch Enterkapseln, wo man sagen kann, wie viele Units pro
-- Enterkapsel – damit man Verteidigung und Kampf selbst entscheiden kann; gleich wie die Linien von der UI her“).
-- Fenster über den Kapsel-Knopf in der Hub-Leiste (scripts/battle-bar.lua add_tpl_button): Kapseln mit Anzahl je
-- Einheitenart aus der Besatzung der Kasernen. Was in keiner Kapsel steckt, bleibt zur Verteidigung an Bord.
-- Bearbeitet wird ein Entwurf (storage.nh_pod_draft[Spieler]), „Speichern“ schreibt ihn ins Schiff
-- (storage.nh_pods[Plattform] = {next, list = {{id, label, counts = {[Einheit] = n}}}}).
-- Im Kampf: Kapsel in der Gefechtsleiste wählen, mit nh-board-tool auf das Feindschiff klicken → allies.board.

local allies = require("scripts.allies")

local win = {}

local NAME = "nh_pod_window"
local MAX_PODS = 8
local LIST_HEIGHT = 560
win.TOOL = "nh-board-tool"

local function pods_all()
  storage.nh_pods = storage.nh_pods or {}
  return storage.nh_pods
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

-- Gespeicherte Kapseln eines Schiffs
function win.pods(index)
  local p = pods_all()[index]
  return p and p.list or {}
end

function win.pod(index, id)
  for _, e in pairs(win.pods(index)) do if e.id == id then return e end end
end

-- Einheiten einer Kapsel (Summe)
function win.size(e)
  local n = 0
  for _, c in pairs(e.counts or {}) do n = n + c end
  return n
end

local function set_pods(index, list)
  local p = pods_all()[index] or {next = 1, list = {}}
  for _, e in pairs(list) do
    if not e.id then
      e.id = p.next
      p.next = p.next + 1
    end
  end
  p.list = list
  pods_all()[index] = p
end

function win.forget(index) pods_all()[index] = nil end

local function drafts()
  storage.nh_pod_draft = storage.nh_pod_draft or {}
  return storage.nh_pod_draft
end

local function free_of(d, kind, total, except)
  local used = 0
  for i, e in pairs(d.list) do
    if i ~= except then used = used + (e.counts[kind] or 0) end
  end
  return math.max(0, total - used)
end

-- Belegte Ladeplätze einer Kapsel (allies.weight je Einheit)
local function used_of(e)
  local n = 0
  for unit, c in pairs(e.counts or {}) do n = n + c * allies.weight(unit) end
  return n
end
win.used_of = used_of

-- Höchstzahl der Art `kind` in Kapsel `e`: frei an Bord und passt noch in die Ladung
local function max_of(e, kind, free, load)
  local w = allies.weight(kind)
  local mine = e.counts[kind] or 0
  return math.max(0, math.min(free, mine + math.floor((load - used_of(e)) / w)))
end

local function name_of(unit)
  local p = prototypes.entity[unit]
  return p and p.localised_name or unit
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
  title.add{type = "label", caption = {"nomad-hive.pw-title", own.name}, style = "frame_title",
    ignored_by_interaction = true}
  local drag = title.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.horizontally_stretchable = true
  drag.style.height = 24
  drag.drag_target = frame
  title.add{type = "sprite-button", style = "frame_action_button", sprite = "utility/close", tags = {nh = "pw_close"}}

  local inner = frame.add{type = "frame", name = "nh_inner", style = "inside_shallow_frame_with_padding",
    direction = "vertical"}
  local body = inner.add{type = "flow", name = "nh_body", direction = "vertical"}
  body.style.vertical_spacing = 8
  local hint = body.add{type = "label", caption = {"nomad-hive.pw-hint"}}
  hint.style.single_line = false
  hint.style.maximal_width = 640
  local count, load = allies.pod_limits(player.force)
  local lim = body.add{type = "label", caption = {"nomad-hive.pw-limits", count, load}, tooltip = {"nomad-hive.pw-limits-tooltip"}}
  lim.style.font = "default-semibold"
  local kinds = allies.board_kinds(own)
  if #kinds == 0 then
    body.add{type = "label", caption = {"nomad-hive.pw-none"}, style = "bold_red_label"}
  end
  -- Verteidigung: was in keiner Kapsel steckt
  local def = body.add{type = "flow", name = "nh_defense", direction = "horizontal"}
  def.style.vertical_align = "center"
  def.style.horizontal_spacing = 4
  def.add{type = "label", caption = {"nomad-hive.pw-defense"}, style = "caption_label"}
  for _, k in pairs(kinds) do
    def.add{type = "sprite-button", name = k.name, style = "slot_button", sprite = "entity/" .. k.name,
      number = free_of(d, k.name, k.count), tooltip = {"", name_of(k.name), "\n", {"nomad-hive.pw-defense-tooltip"}},
      ignored_by_interaction = true}
  end
  local scroll = body.add{type = "scroll-pane", name = "nh_scroll", horizontal_scroll_policy = "never",
    vertical_scroll_policy = "auto-and-reserve-space"}
  scroll.style.maximal_height = LIST_HEIGHT
  local list = scroll.add{type = "flow", name = "nh_list", direction = "vertical"}
  list.style.vertical_spacing = 8
  for i, e in pairs(d.list) do
    local box = list.add{type = "frame", name = "nh_pw_box_" .. i, style = "bordered_frame", direction = "vertical"}
    local head = box.add{type = "flow", direction = "horizontal"}
    head.style.vertical_align = "center"
    head.style.horizontal_spacing = 6
    head.add{type = "sprite", sprite = "item/" .. win.TOOL}
    local tf = head.add{type = "textfield", name = "nh_pw_label_" .. i, text = e.label}
    tf.style.width = 160
    head.add{type = "label", name = "nh_total", caption = {"nomad-hive.pw-count", win.size(e), used_of(e), load}}
    local fill = head.add{type = "empty-widget"}
    fill.style.horizontally_stretchable = true
    head.add{type = "sprite-button", style = "tool_button_red", sprite = "utility/trash",
      tooltip = {"nomad-hive.pw-delete"}, tags = {nh = "pw_del", i = i}}
    local grid = box.add{type = "table", name = "nh_grid", column_count = 2}
    grid.style.horizontal_spacing = 16
    grid.style.vertical_spacing = 2
    for _, k in pairs(kinds) do
      local free = free_of(d, k.name, k.count, i)
      local n = math.min(e.counts[k.name] or 0, free)
      e.counts[k.name] = n > 0 and n or nil
      local top = max_of(e, k.name, free, load)
      local cell = grid.add{type = "flow", name = k.name, direction = "horizontal"}
      cell.style.vertical_align = "center"
      cell.style.horizontal_spacing = 4
      cell.add{type = "sprite", sprite = "entity/" .. k.name,
        tooltip = {"nomad-hive.pw-weight", name_of(k.name), allies.weight(k.name)}}
      local sl = cell.add{type = "slider", name = "nh_s", minimum_value = 0, maximum_value = math.max(1, top),
        value = n, value_step = 1, discrete_values = true, tags = {nh = "pw_num", i = i, kind = k.name}}
      sl.style.width = 120
      sl.enabled = top > 0
      local nf = cell.add{type = "textfield", name = "nh_t", text = tostring(n), numeric = true,
        allow_decimal = false, allow_negative = false, lose_focus_on_confirm = true,
        tags = {nh = "pw_num", i = i, kind = k.name}}
      nf.style.width = 44
      nf.style.horizontal_align = "center"
      cell.add{type = "label", name = "nh_f", caption = "/ " .. free}.style.width = 36
    end
  end
  local row = body.add{type = "flow", direction = "horizontal"}
  row.style.horizontal_spacing = 8
  if #d.list < MAX_PODS and #kinds > 0 then
    row.add{type = "button", caption = {"nomad-hive.pw-add"}, tags = {nh = "pw_new"}}
  end
  local fill = row.add{type = "empty-widget"}
  fill.style.horizontally_stretchable = true
  row.add{type = "button", style = "confirm_button", caption = {"nomad-hive.lw-save"}, tags = {nh = "pw_save"}}
end

function win.open(player, own)
  drafts()[player.index] = {own = own.index, list = copy(win.pods(own.index))}
  build(player)
end

function win.close(player)
  local f = player.gui.screen[NAME]
  if f then f.destroy() end
  drafts()[player.index] = nil
end

local function read_labels(player, d)
  local f = player.gui.screen[NAME]
  if not f then return end
  local function walk(el)
    for _, c in pairs(el.children) do
      local i = c.name and tonumber(c.name:match("^nh_pw_label_(%d+)$"))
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

function win.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and type(tags.nh) == "string" and tags.nh:sub(1, 3) == "pw_") then return false end
  if tags.nh == "pw_num" then return true end
  local player = game.get_player(event.player_index)
  local d = drafts()[player.index]
  local own = d and player.force.platforms[d.own]
  if tags.nh == "pw_close" or not (own and own.valid) then
    win.close(player)
    return true
  end
  read_labels(player, d)
  if tags.nh == "pw_new" then
    d.list[#d.list + 1] = {label = "K" .. (#d.list + 1), counts = {}}
  elseif tags.nh == "pw_del" then
    table.remove(d.list, tags.i)
  elseif tags.nh == "pw_save" then
    set_pods(own.index, copy(d.list))
    d.list = copy(win.pods(own.index))
    say(player, {"nomad-hive.pw-saved", #d.list}, {r = 1, g = 0.6, b = 0.4})
  end
  build(player)
  if tags.nh == "pw_new" then
    local f = player.gui.screen[NAME]
    local scroll = f and f.nh_inner and f.nh_inner.nh_body.nh_scroll
    if scroll then scroll.scroll_to_bottom() end
  end
  return true
end

-- Zahlen ändern ohne Neuaufbau: Grenzen, „/ frei“, Summen und die Verteidigungs-Zeile nachziehen
local function refresh(player, d, own, skip)
  local f = player.gui.screen[NAME]
  local body = f and f.nh_inner and f.nh_inner.nh_body
  if not body then return end
  local kinds = allies.board_kinds(own)
  local _, load = allies.pod_limits(own.force)
  local list = body.nh_scroll and body.nh_scroll.nh_list
  for i, e in pairs(d.list) do
    local box = list and list["nh_pw_box_" .. i]
    if box then
      local total = 0
      for _, k in pairs(kinds) do
        local cell = box.nh_grid and box.nh_grid[k.name]
        local free = free_of(d, k.name, k.count, i)
        local n = math.min(e.counts[k.name] or 0, free)
        e.counts[k.name] = n > 0 and n or nil
        total = total + n
        if cell then
          local top = max_of(e, k.name, free, load)
          cell.nh_s.set_slider_minimum_maximum(0, math.max(1, top))
          cell.nh_s.enabled = top > 0
          if cell.nh_s ~= skip then cell.nh_s.slider_value = n end
          if cell.nh_t ~= skip then cell.nh_t.text = tostring(n) end
          cell.nh_f.caption = "/ " .. free
        end
      end
      box.children[1].nh_total.caption = {"nomad-hive.pw-count", total, used_of(e), load}
    end
  end
  for _, k in pairs(kinds) do
    local b = body.nh_defense and body.nh_defense[k.name]
    if b then b.number = free_of(d, k.name, k.count) end
  end
end

function win.on_value(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and tags.nh == "pw_num") then return false end
  local player = game.get_player(event.player_index)
  local d = drafts()[player.index]
  local own = d and player.force.platforms[d.own]
  local e = d and d.list[tags.i]
  if not (own and own.valid and e) then return true end
  local v
  if el.type == "slider" then v = math.floor(el.slider_value + 0.5) else v = tonumber(el.text) end
  if not v then return true end
  local total = 0
  for _, k in pairs(allies.board_kinds(own)) do if k.name == tags.kind then total = k.count end end
  local _, load = allies.pod_limits(own.force)
  local n = math.max(0, math.min(max_of(e, tags.kind, free_of(d, tags.kind, total, tags.i), load), v))
  e.counts[tags.kind] = n > 0 and n or nil
  refresh(player, d, own, (el.type == "textfield" and n == v) and el or (el.type == "slider" and el) or nil)
  return true
end

function win.on_closed(event)
  if event.element and event.element.valid and event.element.name == NAME then
    local player = game.get_player(event.player_index)
    if player then win.close(player) end
  end
end

-- Für Tests: Kapseln direkt setzen
win.set_pods = set_pods

return win
