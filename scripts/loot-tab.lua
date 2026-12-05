-- Beute-Lager (User, 2026-12-05: „Loot-Tab unter dem Satelliten-Fenster … endloses Inventar, Umschalt+Linksklick
-- legt es ins normale Hub-Inventar, Suche, Löschen – damit der Hub nicht mit 1000 Sachen verschiedener Qualität voll
-- wird“). Beute, die in einen Hub/Landeplatz/eine Figur fliegt (scripts/loot-fly.lua), landet stattdessen hier, je
-- Force, ohne Grenze. Ausnahmen (LOOT_TAB.direct, z. B. Hive-Kerne für die Automatik) gehen weiter direkt in den Hub.
-- Knopf oben neben Hive/Satellit, Fenster mit Suche (übersetzte Namen), Raster sortiert wie das Inventar:
--   Linksklick = ein Stapel, Umschalt+Linksklick = alles dieser Sorte → Hub des Schiffs, auf dem man ist (sonst
--   eigenes Inventar). Löschmodus (roter Knopf): Klick löscht die Sorte.

local config = require("scripts.config")

local tab = {}

local BUTTON = "nh_top_loot"
local WIN = "nh_loot_win"
local MAX_SHOWN = 600
local COLUMNS = 10

-- ===== Daten =====

local function stores()
  storage.nh_loot_tab = storage.nh_loot_tab or {}
  return storage.nh_loot_tab
end

local function store_of(force)
  local all = stores()
  local s = all[force.index]
  if not s then
    s = {items = {}, dirty = true}
    all[force.index] = s
  end
  return s
end

local function key_of(name, quality) return name .. "@" .. (quality or "normal") end

function tab.enabled() return config.opt("loot-tab") end

-- Geht diese Sorte ins Lager? (sonst wie bisher direkt ins Ziel)
function tab.takes(name)
  return tab.enabled() and not config.LOOT_TAB.direct[name]
end

function tab.add(force, name, count, quality)
  if not (force and force.valid) or count <= 0 or not prototypes.item[name] then return end
  quality = quality or "normal"
  local s = store_of(force)
  local k = key_of(name, quality)
  local e = s.items[k]
  if e then e.count = e.count + count
  else s.items[k] = {name = name, quality = quality, count = count} end
  s.dirty = true
end

-- ===== Sortierung und Suche =====

local sort_cache = {}
local function sort_key(name, quality)
  local k = sort_cache[name]
  if not k then
    local p = prototypes.item[name]
    k = p and string.format("%s|%s|%s|%s", p.group.order, p.subgroup.order, p.order, name) or name
    sort_cache[name] = k
  end
  local q = prototypes.quality[quality]
  return k .. string.format("|%03d", q and q.level or 0)
end

local function names_of(player)
  storage.nh_loot_names = storage.nh_loot_names or {}
  local n = storage.nh_loot_names[player.index]
  if not n then
    n = {}
    storage.nh_loot_names[player.index] = n
  end
  return n
end

-- Fehlende Übersetzungen anfordern (Suche nach dem Namen in der Sprache des Spielers).
local function translate(player, items)
  local names = names_of(player)
  storage.nh_loot_pending = storage.nh_loot_pending or {}
  local asked = 0
  for _, e in pairs(items) do
    if names[e.name] == nil and asked < 200 then
      names[e.name] = false
      local id = player.request_translation(prototypes.item[e.name].localised_name)
      if id then storage.nh_loot_pending[id] = {player = player.index, name = e.name} end
      asked = asked + 1
    end
  end
end

function tab.on_translated(event)
  local p = storage.nh_loot_pending and storage.nh_loot_pending[event.id]
  if not p then return end
  storage.nh_loot_pending[event.id] = nil
  local player = game.get_player(p.player)
  if player and event.translated then names_of(player)[p.name] = string.lower(event.result) end
end

local function matches(player, e, query)
  if query == "" then return true end
  local t = names_of(player)[e.name]
  if t and t:find(query, 1, true) then return true end
  if e.name:find(query, 1, true) then return true end
  return e.quality:find(query, 1, true) ~= nil
end

-- ===== Fenster =====

local function pstate(player)
  storage.nh_loot_ui = storage.nh_loot_ui or {}
  local s = storage.nh_loot_ui[player.index]
  if not s then
    s = {query = "", delete = false}
    storage.nh_loot_ui[player.index] = s
  end
  return s
end

local function count_text(n)
  if n >= 1e6 then return string.format("%.1fM", n / 1e6) end
  if n >= 1e4 then return string.format("%dk", math.floor(n / 1000)) end
  return tostring(n)
end

function tab.ensure_button(player)
  local top = player.gui.top
  local want = tab.enabled()
  local b = top[BUTTON]
  if not want then
    if b then b.destroy() end
    if player.gui.screen[WIN] then player.gui.screen[WIN].destroy() end
    return
  end
  if not b then
    b = top.add{type = "sprite-button", name = BUTTON, sprite = "entity/nh-salvage-crate", style = "slot_button",
      tooltip = {"nomad-hive.loot-tab-tooltip"}, tags = {nh = "lt_toggle"}}
    -- rechts neben Satellit bzw. Hive-Knopf
    local after = top["nh_top_sat"] or top["nh_top_main"]
    if after then pcall(top.swap_children, b.get_index_in_parent(), after.get_index_in_parent() + 1) end
  end
  local n = table_size(store_of(player.force).items)
  b.number = n > 0 and n or nil
end

local function fill(player, grid)
  grid.clear()
  local s = store_of(player.force)
  local ui = pstate(player)
  local query = string.lower(ui.query or "")
  local list = {}
  for k, e in pairs(s.items) do
    if e.count > 0 and prototypes.item[e.name] and matches(player, e, query) then
      list[#list + 1] = {k = k, e = e, sort = sort_key(e.name, e.quality)}
    end
  end
  table.sort(list, function(a, b) return a.sort < b.sort end)
  for i, x in ipairs(list) do
    if i > MAX_SHOWN then break end
    local e = x.e
    grid.add{type = "sprite-button", sprite = "item/" .. e.name, quality = e.quality, number = e.count,
      style = ui.delete and "red_slot_button" or "slot_button",
      elem_tooltip = {type = "item-with-quality", name = e.name, quality = e.quality},
      tags = {nh = "lt_item", key = x.k}}
  end
  return #list
end

local function refresh(player)
  local win = player.gui.screen[WIN]
  if not win then return end
  local body = win.nh_lt_body
  local shown = fill(player, body.nh_lt_scroll.nh_lt_grid)
  local s = store_of(player.force)
  local total = 0
  for _, e in pairs(s.items) do total = total + e.count end
  body.nh_lt_head.nh_lt_info.caption = {"nomad-hive.loot-tab-info", table_size(s.items), count_text(total),
    shown > MAX_SHOWN and MAX_SHOWN or shown}
  local del = body.nh_lt_head.nh_lt_delete
  del.toggled = pstate(player).delete
end

function tab.open(player)
  local old = player.gui.screen[WIN]
  if old then old.destroy() return end
  local ui = pstate(player)
  local win = player.gui.screen.add{type = "frame", name = WIN, direction = "vertical"}
  win.auto_center = true
  local bar = win.add{type = "flow", direction = "horizontal"}
  bar.drag_target = win
  bar.add{type = "label", caption = {"nomad-hive.loot-tab-title"}, style = "frame_title"}.drag_target = win
  local filler = bar.add{type = "empty-widget", style = "draggable_space_header"}
  filler.style.horizontally_stretchable = true
  filler.style.height = 24
  filler.drag_target = win
  bar.add{type = "sprite-button", sprite = "utility/close", style = "close_button", tags = {nh = "lt_close"}}
  local body = win.add{type = "frame", name = "nh_lt_body", direction = "vertical", style = "inside_shallow_frame_with_padding"}
  local head = body.add{type = "flow", name = "nh_lt_head", direction = "horizontal"}
  head.style.vertical_align = "center"
  head.style.horizontal_spacing = 8
  local search = head.add{type = "textfield", name = "nh_lt_search", text = ui.query or "", tags = {nh = "lt_search"},
    tooltip = {"nomad-hive.loot-tab-search"}}
  search.style.width = 180
  head.add{type = "label", name = "nh_lt_info", caption = ""}
  local fill_w = head.add{type = "empty-widget"}
  fill_w.style.horizontally_stretchable = true
  head.add{type = "sprite-button", name = "nh_lt_delete", sprite = "utility/trash", style = "tool_button_red",
    tooltip = {"nomad-hive.loot-tab-delete"}, tags = {nh = "lt_delete"}, auto_toggle = false}
  body.add{type = "label", caption = {"nomad-hive.loot-tab-hint"}}.style.font_color = {r = 0.75, g = 0.75, b = 0.75}
  local scroll = body.add{type = "scroll-pane", name = "nh_lt_scroll", vertical_scroll_policy = "auto-and-reserve-space"}
  scroll.style.maximal_height = 440
  scroll.style.minimal_height = 120
  local grid = scroll.add{type = "table", name = "nh_lt_grid", column_count = COLUMNS, style = "filter_slot_table"}
  grid.style.minimal_width = COLUMNS * 40
  translate(player, store_of(player.force).items)
  refresh(player)
  player.opened = win
end

-- Ziel für „herausnehmen“: Hub des Schiffs, auf dem der Spieler ist, sonst sein Inventar.
local function target_inventory(player)
  local surface = player.physical_surface
  local p = surface and surface.platform
  if p and p.valid and p.hub and p.hub.valid and p.force == player.force then
    return p.hub.get_inventory(defines.inventory.hub_main), {"nomad-hive.loot-tab-to-hub"}
  end
  local inv = player.get_main_inventory()
  if inv then return inv, {"nomad-hive.loot-tab-to-player"} end
end

local function say(player, text, good)
  player.create_local_flying_text{text = text, create_at_cursor = true,
    color = good and {r = 0.45, g = 0.9, b = 0.45} or {r = 1, g = 0.5, b = 0.3}}
end

local function take(player, k, all)
  local s = store_of(player.force)
  local e = s.items[k]
  if not e then return end
  local inv, where = target_inventory(player)
  if not inv then say(player, {"nomad-hive.loot-tab-no-target"}) return end
  local want = all and e.count or math.min(e.count, prototypes.item[e.name].stack_size)
  local n = inv.insert{name = e.name, count = want, quality = e.quality}
  if n == 0 then say(player, {"nomad-hive.loot-tab-full"}) return end
  e.count = e.count - n
  if e.count <= 0 then s.items[k] = nil end
  s.dirty = true
  say(player, {"", "+", n, " ", prototypes.item[e.name].localised_name, " → ", where}, true)
end

function tab.on_click(event)
  local el = event.element
  if not (el and el.valid and el.tags and el.tags.nh) then return false end
  local nh = el.tags.nh
  if nh ~= "lt_toggle" and nh ~= "lt_close" and nh ~= "lt_delete" and nh ~= "lt_item" then return false end
  local player = game.get_player(event.player_index)
  if not player then return true end
  if nh == "lt_toggle" then tab.open(player)
  elseif nh == "lt_close" then
    if player.gui.screen[WIN] then player.gui.screen[WIN].destroy() end
  elseif nh == "lt_delete" then
    local ui = pstate(player)
    ui.delete = not ui.delete
    refresh(player)
  elseif nh == "lt_item" then
    local s = store_of(player.force)
    if pstate(player).delete then
      local e = s.items[el.tags.key]
      if e then
        s.items[el.tags.key] = nil
        s.dirty = true
        say(player, {"nomad-hive.loot-tab-deleted", e.count, prototypes.item[e.name] and prototypes.item[e.name].localised_name or e.name})
      end
    else
      take(player, el.tags.key, event.shift)
    end
    for _, p in pairs(player.force.connected_players) do refresh(p) end
    s.dirty = false
  end
  return true
end

function tab.on_text_changed(event)
  local el = event.element
  if not (el and el.valid and el.tags and el.tags.nh == "lt_search") then return end
  local player = game.get_player(event.player_index)
  pstate(player).query = el.text
  refresh(player)
end

function tab.on_closed(event)
  local el = event.element
  if el and el.valid and el.name == WIN then el.destroy() end
end

-- Jede Sekunde: Knöpfe, offene Fenster bei neuer Beute neu füllen.
function tab.tick()
  for _, player in pairs(game.connected_players) do tab.ensure_button(player) end
  for index, s in pairs(stores()) do
    if s.dirty then
      s.dirty = false
      local force = game.forces[index]
      if force then
        for _, player in pairs(force.connected_players) do
          if player.gui.screen[WIN] then
            translate(player, s.items)
            refresh(player)
          end
        end
      end
    end
  end
end

-- Test/Remote: Inhalt des Lagers einer Force.
function tab.report(force)
  local out = {}
  for k, e in pairs(store_of(force).items) do out[k] = e.count end
  return out
end

return tab
