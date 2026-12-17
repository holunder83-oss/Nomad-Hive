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
-- Fenstergröße je Spieler (User 2026-12-08: „Größe selbst wählbar“; Ränder ziehen kann Factorio nicht → Knöpfe):
-- Spalten und Zeilen der Ablage, Umschalt = 5 auf einmal.
local SIZE = {cols = {8, 30}, rows = {3, 25}, rows_default = 11, slot = 40}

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

-- Platzhalter (Bergungsgut, Fraktions-Gebäude) in echte Ware auflösen: tab.expanders[name](force, count), gesetzt von
-- scripts/loot-fly.lua. Bugfix (User 2026-12-13): Beute zerstörter Boden-Gebäude kam an loot-fly vorbei ins Lager,
-- das Bergungsgut blieb nutzlos liegen.
tab.expanders = {}
function tab.resolve(force, items)
  local out = {}
  for _, it in pairs(items) do
    local expand = tab.expanders[it.name]
    if expand and (it.count or 0) > 0 then
      for _, x in pairs(expand(force, it.count)) do out[#out + 1] = x end
    else
      out[#out + 1] = it
    end
  end
  return out
end

-- Baupläne der Fraktions-Truppen werden beim Ankommen gelernt statt eingelagert (setzt scripts/race-plans.lua).
tab.receive = function() return false end

function tab.add(force, name, count, quality)
  if not (force and force.valid) or count <= 0 or not prototypes.item[name] then return end
  if tab.receive(force, name, count) then return end
  if tab.expanders[name] then
    for _, x in pairs(tab.resolve(force, {{name = name, count = count}})) do
      if not tab.expanders[x.name] then tab.add(force, x.name, x.count, x.quality) end
    end
    return
  end
  quality = quality or "normal"
  local s = store_of(force)
  local k = key_of(name, quality)
  local e = s.items[k]
  if e then e.count = e.count + count
  else s.items[k] = {name = name, quality = quality, count = count} end
  s.dirty = true
end

-- Platzhalter, die schon im Lager liegen (Spielstände vor 1.0.4), beim Öffnen des Fensters auflösen.
local function unpack_old(force)
  local s = store_of(force)
  local old = {}
  for k, e in pairs(s.items) do if tab.expanders[e.name] then old[k] = e end end
  for k, e in pairs(old) do
    s.items[k] = nil
    s.dirty = true
    tab.add(force, e.name, e.count)
  end
end

-- Beute, die ein Gebäude fallen lässt (User 2026-12-06: „Gebäude-Drops auch ins Beute-Lager, alles, was Beute ist“):
-- direkt ins Lager von `force`, über der Stelle kurz die Symbole (nur für die Force sichtbar). Gibt false zurück,
-- wenn das Lager aus ist (dann fällt sie wie bisher hin).
function tab.drop(force, surface, position, items)
  if not (tab.enabled() and force and force.valid) then return false end
  items = tab.resolve(force, items)
  local i = 0
  for _, it in pairs(items) do
    if (it.count or 0) > 0 and prototypes.item[it.name] then
      tab.add(force, it.name, it.count, it.quality)
      if surface and surface.valid and i < 6 then
        -- Symbol mit Zahl unten rechts wie im Inventar (User 2026-12-10), Qualität unten links
        local x, y = position.x, position.y - 1 - i * 1.1
        local forces = {force}
        rendering.draw_sprite{sprite = "item/" .. it.name, target = {x, y}, x_scale = 0.8, y_scale = 0.8,
          surface = surface, forces = forces, time_to_live = 150}
        if it.quality and it.quality ~= "normal" and prototypes.quality[it.quality] then
          rendering.draw_sprite{sprite = "quality/" .. it.quality, target = {x - 0.3, y + 0.3}, x_scale = 0.35,
            y_scale = 0.35, surface = surface, forces = forces, time_to_live = 150}
        end
        local num = tostring(it.count)
        -- Zahl mit dunklem Schatten, damit sie auf jedem Untergrund lesbar ist
        for _, s in pairs{{0.05, 0.05, {r = 0, g = 0, b = 0, a = 0.9}}, {0, 0, {r = 1, g = 1, b = 1}}} do
          rendering.draw_text{text = num, target = {x + 0.5 + s[1], y + 0.5 + s[2]}, color = s[3], scale = 1.1,
            alignment = "right", vertical_alignment = "bottom", surface = surface, forces = forces,
            time_to_live = 150}
        end
        i = i + 1
      end
    end
  end
  return true
end

-- Bestand einer Sorte im Lager (quality nil = jede Qualität).
function tab.count(force, name, quality)
  local n = 0
  for _, e in pairs(store_of(force).items) do
    if e.name == name and (not quality or e.quality == quality) then n = n + e.count end
  end
  return n
end

-- Bis zu `count` Stück aus dem Lager nehmen (Bezahlen beim Händler, Entschlüsseln). Gibt die Anzahl zurück.
function tab.take(force, name, count, quality)
  local s, got = store_of(force), 0
  for k, e in pairs(s.items) do
    if got < count and e.name == name and (not quality or e.quality == quality) then
      local n = math.min(e.count, count - got)
      e.count = e.count - n
      got = got + n
      if e.count <= 0 then s.items[k] = nil end
    end
  end
  if got > 0 then s.dirty = true end
  return got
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
  unpack_old(player.force)
  local body = win.nh_lt_body
  local shown = fill(player, body.nh_lt_scroll.nh_lt_grid)
  local s = store_of(player.force)
  local total = 0
  for _, e in pairs(s.items) do total = total + e.count end
  body.nh_lt_info.caption = {"nomad-hive.loot-tab-info", table_size(s.items), count_text(total),
    shown > MAX_SHOWN and MAX_SHOWN or shown}
  local del = body.nh_lt_head.nh_lt_delete
  del.toggled = pstate(player).delete
end

function tab.open(player)
  local old = player.gui.screen[WIN]
  if old then old.destroy() return end
  local ui = pstate(player)
  local cols, rows = ui.cols or COLUMNS, ui.rows or SIZE.rows_default
  local win = player.gui.screen.add{type = "frame", name = WIN, direction = "vertical"}
  if ui.location then win.location = ui.location else win.auto_center = true end
  local bar = win.add{type = "flow", direction = "horizontal"}
  bar.drag_target = win
  bar.add{type = "label", caption = {"nomad-hive.loot-tab-title"}, style = "frame_title"}.drag_target = win
  local filler = bar.add{type = "empty-widget", style = "draggable_space_header"}
  filler.style.horizontally_stretchable = true
  filler.style.height = 24
  filler.drag_target = win
  for _, b in ipairs{{"utility/hint_arrow_left", "loot-tab-narrower", -1, 0}, {"utility/hint_arrow_right", "loot-tab-wider", 1, 0},
      {"utility/hint_arrow_up", "loot-tab-lower", 0, -1}, {"utility/hint_arrow_down", "loot-tab-higher", 0, 1}} do
    bar.add{type = "sprite-button", sprite = b[1], style = "frame_action_button", tooltip = {"nomad-hive." .. b[2]},
      tags = {nh = "lt_size", dc = b[3], dr = b[4]}}
  end
  bar.add{type = "sprite-button", sprite = "utility/close", style = "close_button", tags = {nh = "lt_close"}}
  local body = win.add{type = "frame", name = "nh_lt_body", direction = "vertical", style = "inside_shallow_frame_with_padding"}
  local head = body.add{type = "flow", name = "nh_lt_head", direction = "horizontal"}
  head.style.vertical_align = "center"
  head.style.horizontal_spacing = 8
  local search = head.add{type = "textfield", name = "nh_lt_search", text = ui.query or "", tags = {nh = "lt_search"},
    tooltip = {"nomad-hive.loot-tab-search"}}
  search.style.width = 180
  local fill_w = head.add{type = "empty-widget"}
  fill_w.style.horizontally_stretchable = true
  head.add{type = "sprite-button", sprite = "utility/import", style = "tool_button",
    tooltip = {"nomad-hive.loot-tab-putback"}, tags = {nh = "lt_putback"}}
  head.add{type = "sprite-button", name = "nh_lt_delete", sprite = "utility/trash", style = "tool_button_red",
    tooltip = {"nomad-hive.loot-tab-delete"}, tags = {nh = "lt_delete"}, auto_toggle = false}
  -- Zahlen in eigener Zeile (bei schmalem Fenster brach sie neben der Suche Wort für Wort um)
  body.add{type = "label", name = "nh_lt_info", caption = ""}
  -- Hinweis bricht um, statt das Fenster breit zu machen (User 2026-12-08)
  local hint = body.add{type = "label", caption = {"nomad-hive.loot-tab-hint"}, style = "label"}
  hint.style.font_color = {r = 0.75, g = 0.75, b = 0.75}
  hint.style.font = "default-small"
  hint.style.single_line = false
  hint.style.maximal_width = cols * SIZE.slot + 12
  local scroll = body.add{type = "scroll-pane", name = "nh_lt_scroll", vertical_scroll_policy = "auto-and-reserve-space"}
  scroll.style.maximal_height = rows * SIZE.slot
  scroll.style.minimal_height = math.min(120, rows * SIZE.slot)
  local grid = scroll.add{type = "table", name = "nh_lt_grid", column_count = cols, style = "filter_slot_table"}
  grid.style.minimal_width = cols * SIZE.slot
  unpack_old(player.force)  -- vor translate, damit die Suche die neue Ware kennt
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

-- In die Hand (User 2026-12-06: „direkt etwas anklicken, dann das Icon am Cursor und direkt Sachen einfüllen, egal
-- von wo“): ein Stapel kommt in den Cursor; was man in der Hand hält, legt ein Klick ins Lager zurück.
local function to_cursor(player, k)
  local s = store_of(player.force)
  local e = s.items[k]
  if not e then return false end
  -- Fernsicht/Karte: ein echter Stapel verschwindet dort (keine Figur, kein Inventar) → nur das Symbol als Geist in
  -- die Hand; ein Klick auf ein eigenes Gebäude füllt direkt aus dem Lager (tab.on_world_click)
  if player.controller_type == defines.controllers.remote then
    player.clear_cursor()
    local ok = pcall(function() player.cursor_ghost = {name = e.name, quality = e.quality or "normal"} end)
    if not ok then return false end
    pstate(player).hand = {name = e.name, quality = e.quality or "normal", ghost = true}
    return true
  end
  local cur = player.cursor_stack
  if not (cur and cur.valid) then return false end
  if cur.valid_for_read then return false end
  local n = math.min(e.count, prototypes.item[e.name].stack_size)
  if not cur.set_stack{name = e.name, count = n, quality = e.quality} then return false end
  pstate(player).hand = {name = e.name, quality = e.quality or "normal"}
  e.count = e.count - n
  if e.count <= 0 then s.items[k] = nil end
  s.dirty = true
  return true
end

local function put_back(player)
  local cur = player.cursor_stack
  if not (cur and cur.valid and cur.valid_for_read) then return false end
  if cur.is_blueprint or cur.is_blueprint_book or cur.is_deconstruction_item or cur.is_upgrade_item
    or cur.is_selection_tool or (cur.item_number and cur.item_number > 0) then
    say(player, {"nomad-hive.loot-tab-no-special"})
    return true
  end
  local name, count, quality = cur.name, cur.count, cur.quality and cur.quality.name or "normal"
  tab.add(player.force, name, count, quality)
  cur.clear()
  say(player, {"", "+", count, " ", prototypes.item[name].localised_name, " → ", {"nomad-hive.loot-tab-title"}}, true)
  return true
end

-- Aus der Hand in ein Gebäude, auch aus Fernsicht/Karte (User 2026-12-06: „direkt in die Hand und überall
-- einsetzbar, auch von der Kartenanzeige“): Linksklick (nh-troops-click) auf ein eigenes Gebäude außer Reichweite legt
-- den Lager-Stapel aus der Hand hinein (entity.insert: Kiste, Zutaten, Munition, Brennstoff …). In Reichweite macht
-- das Spiel es selbst.
function tab.on_world_click(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  local ui = pstate(player)
  local hand = ui.hand
  if not hand then return end
  if hand.ghost then
    local g = player.cursor_ghost
    if not (g and g.name.name == hand.name and g.quality.name == hand.quality) then ui.hand = nil return end
    local e = player.selected
    if not (e and e.valid and e.force == player.force and e.type ~= "entity-ghost") then return end
    local s = store_of(player.force)
    local k = key_of(hand.name, hand.quality)
    local it = s.items[k]
    if not it or it.count <= 0 then say(player, {"nomad-hive.loot-tab-empty"}) return end
    local want = math.min(it.count, prototypes.item[hand.name].stack_size)
    local n = e.insert{name = hand.name, count = want, quality = hand.quality}
    if n <= 0 then say(player, {"nomad-hive.loot-tab-cant-insert"}) return end
    it.count = it.count - n
    if it.count <= 0 then s.items[k] = nil end
    s.dirty = true
    hand.used = game.tick
    say(player, {"", "−", n, " ", prototypes.item[hand.name].localised_name, " → ", e.localised_name}, true)
    for _, p in pairs(player.force.connected_players) do refresh(p) end
    return
  end
  local cur = player.cursor_stack
  if not (cur and cur.valid and cur.valid_for_read and cur.name == hand.name
    and (cur.quality and cur.quality.name or "normal") == hand.quality) then
    ui.hand = nil
    return
  end
  local e = player.selected
  if not (e and e.valid and e.force == player.force) then return end
  if player.controller_type ~= defines.controllers.remote and player.can_reach_entity(e) then return end
  local n = e.insert{name = cur.name, count = cur.count, quality = hand.quality}
  if n <= 0 then say(player, {"nomad-hive.loot-tab-cant-insert"}) return end
  local name = cur.name
  if n >= cur.count then cur.clear() ui.hand = nil else cur.count = cur.count - n end
  say(player, {"", "−", n, " ", prototypes.item[name].localised_name, " → ", e.localised_name}, true)
end

-- Test: Stapel `name` in die Hand (wie Linksklick im Lager), dann Klick auf `entity` (wie Linksklick in der Welt)
function tab.test_hand(player, name, quality, entity)
  local k = key_of(name, quality or "normal")
  local ok = to_cursor(player, k)
  if entity then
    player.selected = entity
    tab.on_world_click({player_index = player.index})
  end
  local it = store_of(player.force).items[k]
  return {ok = ok, left = it and it.count or 0, hand = pstate(player).hand}
end

-- Mit dem Lager-Symbol in der Hand gesetzte Geister (Fernsicht/Karte): User 2026-12-07 „konnte den Turm aus der Karte
-- nicht aufs Schiff setzen“ → der Geist wird sofort gebaut und ein Stück aus dem Lager abgebucht; ist das Lager leer
-- oder passt das Gebäude nicht hin, verschwindet der Geist wieder.
function tab.on_ghost_built(event)
  local g = event.entity
  if not (g and g.valid and g.type == "entity-ghost" and event.player_index) then return end
  local hand = storage.nh_loot_ui and storage.nh_loot_ui[event.player_index] and storage.nh_loot_ui[event.player_index].hand
  if not (hand and hand.ghost) then return end
  local items = g.ghost_prototype.items_to_place_this
  local it = items and items[1]
  if not (it and it.name == hand.name) then return end
  local player = game.get_player(event.player_index)
  local s = store_of(g.force)
  local k = key_of(hand.name, hand.quality)
  local e = s.items[k]
  local need = it.count or 1
  if not e or e.count < need then
    g.destroy()
    if player then say(player, {"nomad-hive.loot-tab-empty"}) end
    return
  end
  local _, built = g.revive{raise_revive = true}
  if not (built and built.valid) then
    if g.valid then g.destroy() end
    if player then say(player, {"nomad-hive.loot-tab-cant-insert"}) end
    return
  end
  e.count = e.count - need
  if e.count <= 0 then s.items[k] = nil end
  s.dirty = true
  hand.used = game.tick
end

-- Löschen bestätigen (User 2026-12-06: „Bestätigungsfenster mit Haken ‚für diese Sitzung nicht mehr anzeigen‘“).
-- Sitzung = bis der Spieler das Spiel wieder betritt (ui.no_confirm, tab.on_joined setzt zurück; im Spielstand,
-- damit es im Mehrspieler nicht auseinanderläuft).
local CONFIRM = "nh_loot_confirm"

local function delete_kind(player, key)
  local s = store_of(player.force)
  local e = s.items[key]
  if not e then return end
  s.items[key] = nil
  say(player, {"nomad-hive.loot-tab-deleted", e.count, prototypes.item[e.name] and prototypes.item[e.name].localised_name or e.name})
  for _, p in pairs(player.force.connected_players) do refresh(p) end
  s.dirty = false
end

local function close_confirm(player)
  local f = player.gui.screen[CONFIRM]
  if f then f.destroy() end
end

local function ask_delete(player, key)
  local e = store_of(player.force).items[key]
  if not e then return end
  close_confirm(player)
  local f = player.gui.screen.add{type = "frame", name = CONFIRM, direction = "vertical",
    caption = {"nomad-hive.loot-tab-confirm-title"}}
  f.auto_center = true
  f.bring_to_front()
  local inner = f.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  local q = e.quality ~= "normal" and (",quality=" .. e.quality) or ""
  local l = inner.add{type = "label", caption = {"nomad-hive.loot-tab-confirm", e.count, "[item=" .. e.name .. q .. "]",
    prototypes.item[e.name] and prototypes.item[e.name].localised_name or e.name}}
  l.style.single_line = false
  l.style.maximal_width = 360
  inner.add{type = "checkbox", name = "nh_lt_noask", state = false, caption = {"nomad-hive.loot-tab-confirm-session"}}
  local row = f.add{type = "flow", style = "dialog_buttons_horizontal_flow", direction = "horizontal"}
  row.add{type = "button", style = "back_button", caption = {"nomad-hive.loot-tab-confirm-no"}, tags = {nh = "lt_confirm_no"}}
  local fill = row.add{type = "empty-widget", style = "draggable_space"}
  fill.style.horizontally_stretchable = true
  fill.style.height = 32
  fill.drag_target = f
  row.add{type = "button", style = "red_confirm_button", caption = {"nomad-hive.loot-tab-confirm-yes"},
    tags = {nh = "lt_confirm_yes", key = key}}
end

tab.ask_delete = ask_delete  -- Test/Remote

function tab.on_joined(event)
  local all = storage.nh_loot_ui
  local ui = all and all[event.player_index]
  if ui then ui.no_confirm = nil end
end

function tab.on_click(event)
  local el = event.element
  if not (el and el.valid and el.tags and el.tags.nh) then return false end
  local nh = el.tags.nh
  if nh ~= "lt_toggle" and nh ~= "lt_close" and nh ~= "lt_delete" and nh ~= "lt_item"
    and nh ~= "lt_confirm_yes" and nh ~= "lt_confirm_no" and nh ~= "lt_putback" and nh ~= "lt_size" then return false end
  local player = game.get_player(event.player_index)
  if not player then return true end
  if nh == "lt_confirm_no" then
    close_confirm(player)
    return true
  end
  if nh == "lt_confirm_yes" then
    local key = el.tags.key  -- der Knopf verschwindet mit dem Dialog
    local f = player.gui.screen[CONFIRM]
    if f and f.children[1].nh_lt_noask and f.children[1].nh_lt_noask.state then pstate(player).no_confirm = true end
    close_confirm(player)
    delete_kind(player, key)
    return true
  end
  if nh == "lt_size" then
    -- Spalten/Zeilen ändern, Fenster an derselben Stelle neu aufbauen
    local ui = pstate(player)
    local step = event.shift and 5 or 1
    ui.cols = math.max(SIZE.cols[1], math.min(SIZE.cols[2], (ui.cols or COLUMNS) + (el.tags.dc or 0) * step))
    ui.rows = math.max(SIZE.rows[1], math.min(SIZE.rows[2], (ui.rows or SIZE.rows_default) + (el.tags.dr or 0) * step))
    local win = player.gui.screen[WIN]
    if win then
      ui.location = win.location
      win.destroy()
    end
    tab.open(player)
    return true
  end
  if nh == "lt_putback" then
    if put_back(player) then
      for _, p in pairs(player.force.connected_players) do refresh(p) end
    end
    return true
  end
  if nh == "lt_toggle" then tab.open(player)
  elseif nh == "lt_close" then
    if player.gui.screen[WIN] then player.gui.screen[WIN].destroy() end
    close_confirm(player)
  elseif nh == "lt_delete" then
    local ui = pstate(player)
    ui.delete = not ui.delete
    refresh(player)
  elseif nh == "lt_item" then
    local s = store_of(player.force)
    if pstate(player).delete then
      if pstate(player).no_confirm then delete_kind(player, el.tags.key)
      else ask_delete(player, el.tags.key) end
      return true
    elseif put_back(player) then
      -- Hand war voll: zurückgelegt
    elseif event.shift then
      take(player, el.tags.key, true)
    elseif event.control or not to_cursor(player, el.tags.key) then
      take(player, el.tags.key, false)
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
  if el and el.valid and el.name == WIN then
    el.destroy()
    local player = game.get_player(event.player_index)
    if player then close_confirm(player) end
  end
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
-- Test (Grafik-Test im Spiel): Fenster mit Spalten/Zeilen öffnen
function tab.test_open(player, cols, rows)
  local ui = pstate(player)
  ui.cols, ui.rows = cols, rows
  if player.gui.screen[WIN] then player.gui.screen[WIN].destroy() end
  tab.open(player)
end

function tab.report(force)
  local out = {}
  for k, e in pairs(store_of(force).items) do out[k] = e.count end
  return out
end

return tab
