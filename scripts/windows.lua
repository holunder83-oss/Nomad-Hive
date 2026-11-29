-- Hive-Fenster (Wunsch des Users): ein Fenster mit Reitern „Missionen“, „Schilde“, „Satelliten“, geöffnet über den
-- Knopf oben links (player.gui.top). Das Fenster bleibt stehen; jede Sekunde wird nur der Inhalt des gewählten
-- Reiters neu aufgebaut.

local config = require("scripts.config")
local shields = require("scripts.shields")
local sats = require("scripts.satellites")
local sites = require("scripts.hive-sites")
local threat = require("scripts.threat")

local windows = {}

local TOP = "nh_top_main"
local MAIN = "nh_main"
local TABS = {"missions", "shields", "satellites"}
local RANGES = {{5, "5s"}, {60, "1m"}, {600, "10m"}, {3600, "1h"}}
local BARS, BAR_W, BAR_H = 90, 3, 120

local C_CHARGE = {r = 0.30, g = 0.60, b = 1.00}
local C_USE = {r = 0.95, g = 0.40, b = 0.30}
local C_STORE = {r = 0.30, g = 0.85, b = 0.55}
local C_OK = {r = 0.45, g = 0.90, b = 0.45}
local C_BAD = {r = 1.00, g = 0.40, b = 0.30}
local C_WARN = {r = 1.00, g = 0.75, b = 0.30}

local function state(player)
  storage.nh_win = storage.nh_win or {}
  local s = storage.nh_win[player.index]
  if not s then s = {range = 60, tab = 1}; storage.nh_win[player.index] = s end
  return s
end

local function mw(w)
  if w >= 1e6 then return string.format("%.2f MW", w / 1e6) end
  return string.format("%.0f kW", w / 1e3)
end
local function mj(j) return string.format("%.0f MJ", j / 1e6) end
local function minutes(ticks) return tostring(math.max(1, math.ceil(ticks / 3600))) end
local function loc_name(parent) return {"space-location-name." .. sites.location(parent)} end

local function ensure_button(player)
  local top = player.gui.top
  for _, old in pairs{"nh_top_shield", "nh_top_sat"} do if top[old] then top[old].destroy() end end
  if not top[TOP] then
    top.add{type = "sprite-button", name = TOP, sprite = "item/nh-hive-core", style = "slot_button",
      tooltip = {"nomad-hive.win-main-tooltip"}, tags = {nh = "win_main"}}
  end
end

-- Schiff des Spielers: das, auf dem er steht, sonst das mit den meisten Schildgeneratoren.
local function ship_of(player)
  local p = player.surface.platform
  if p and p.valid then return p end
  local best, n
  for _, q in pairs(player.force.platforms) do
    if q.valid and q.hub then
      local c = q.surface.count_entities_filtered{name = "nh-shield-generator", force = q.force}
      if c > 0 and (not n or c > n) then best, n = q, c end
    end
  end
  return best
end

local function section(parent, caption)
  local head = parent.add{type = "frame", style = "subheader_frame"}
  head.style.horizontally_stretchable = true
  head.add{type = "label", caption = caption, style = "subheader_caption_label"}
  local body = parent.add{type = "flow", direction = "vertical"}
  body.style.padding = {4, 8, 8, 8}
  body.style.vertical_spacing = 4
  return body
end

local function colored(parent, caption, color, font)
  local l = parent.add{type = "label", caption = caption}
  if color then l.style.font_color = color end
  if font then l.style.font = font end
  return l
end

------------------------------------------------------------------------------------------------- Missionen

local ROLE = {mother = "win-role-mother", colony = "win-role-colony", mission = "win-role-mission"}

local function site_row(parent, player, name, st)
  local row = parent.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  row.style.horizontally_stretchable = true
  local top = row.add{type = "flow", direction = "horizontal"}
  top.style.vertical_align = "center"
  top.add{type = "sprite", sprite = st.role == "mother" and "item/nh-hive-core" or
    (st.role == "mission" and "item/nh-hive-data" or "entity/nh-barracks")}
  colored(top, loc_name(name), nil, "default-bold")
  colored(top, {"nomad-hive." .. ROLE[st.role]}, st.role == "mother" and C_BAD or C_WARN)
  local fill = top.add{type = "empty-widget"}
  fill.style.horizontally_stretchable = true
  if st.surface and st.surface.valid and st.base_at then
    top.add{type = "button", caption = {"nomad-hive.win-view"}, tooltip = {"nomad-hive.win-view-tooltip"},
      tags = {nh = "win_view", surface = st.surface.index, x = st.base_at.x, y = st.base_at.y}}
  end
  local info = row.add{type = "flow", direction = "horizontal"}
  info.style.horizontal_spacing = 16
  colored(info, {"nomad-hive.win-buildings", st.base})
  colored(info, st.station and {"nomad-hive.win-station-up"} or {"nomad-hive.win-station-down"}, st.station and C_BAD or C_OK)
  if st.growth then colored(info, {"nomad-hive.win-growth", st.growth.modules, st.growth.max}) end
  if st.no_land then colored(info, {"nomad-hive.win-zone", st.no_land}) end
  if st.founded_at then colored(info, {"nomad-hive.win-since", minutes(game.tick - st.founded_at)}) end
  if st.role == "mission" then
    colored(row, {"nomad-hive.win-reward"}, C_OK)
  end
end

local function fill_missions(body, player)
  local force = player.force
  local shown = {mother = {}, mission = {}, colony = {}}
  for _, name in pairs(sites.list()) do
    local st = sites.status(name)
    if st and not st.destroyed and force.is_space_location_unlocked(sites.location(name)) then
      table.insert(shown[st.role], {name = name, st = st})
    end
  end
  local any = false
  for _, role in ipairs{"mission", "colony", "mother"} do
    if #shown[role] > 0 then
      any = true
      local b = section(body, {"nomad-hive.win-head-" .. role, #shown[role]})
      for _, e in ipairs(shown[role]) do site_row(b, player, e.name, e.st) end
    end
  end
  if not any then
    local b = section(body, {"nomad-hive.win-head-mission", 0})
    colored(b, {"nomad-hive.win-no-missions"})
  end
  local ships = sites.spotted_ships(force)
  if #ships > 0 then
    local b = section(body, {"nomad-hive.win-head-ships"})
    for _, cs in pairs(ships) do
      colored(b, {"nomad-hive.win-colony-ship", loc_name(cs.parent), minutes(math.max(0, cs.rest))}, C_BAD)
    end
  end
  local pending = threat.pending(force)
  if #pending > 0 then
    local b = section(body, {"nomad-hive.win-head-production"})
    for _, t in pairs(pending) do
      local who = t.hive and (sites.is_mother(t.hive) and loc_name(t.hive) or {"nomad-hive.colony-at", loc_name(t.hive)}) or "?"
      colored(b, {"nomad-hive.win-production", threat.ship_name(t.kind), who, minutes(t.rest),
        t.invasion and {"nomad-hive.win-invasion"} or ""}, t.invasion and C_BAD or nil)
    end
  end
end

------------------------------------------------------------------------------------------------- Schilde

local function series(hist, field, seconds)
  local n = #hist
  local from = math.max(1, n - seconds + 1)
  local count = n - from + 1
  local out = {}
  for i = 1, BARS do
    local a = from + math.floor((i - 1) * count / BARS)
    local b = from + math.floor(i * count / BARS) - 1
    local sum, cnt = 0, 0
    for k = a, math.max(a, math.min(b, n)) do
      local h = hist[k]
      if h then sum = sum + (h[field] or 0); cnt = cnt + 1 end
    end
    out[i] = cnt > 0 and sum / cnt or 0
  end
  return out
end

local function header_card(parent, title, big, sub, value, color)
  local card = parent.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  card.style.width = 250
  colored(card, title, nil, "default-bold")
  colored(card, big, color, "default-large-bold")
  local bar = card.add{type = "progressbar", value = math.max(0, math.min(1, value))}
  bar.style.horizontally_stretchable = true
  bar.style.color = color
  colored(card, sub, {r = 0.7, g = 0.7, b = 0.7})
end

local function graph(parent, title, values, style, fmt, color, range_label)
  local card = parent.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  colored(card, title, color, "default-bold")
  local maxv = 0
  for _, v in pairs(values) do if v > maxv then maxv = v end end
  local body = card.add{type = "flow", direction = "horizontal"}
  local axis = body.add{type = "flow", direction = "vertical"}
  axis.style.height = BAR_H
  axis.style.width = 58
  colored(axis, fmt(maxv))
  local mid = axis.add{type = "empty-widget"}
  mid.style.vertically_stretchable = true
  colored(axis, fmt(maxv / 2))
  local mid2 = axis.add{type = "empty-widget"}
  mid2.style.vertically_stretchable = true
  colored(axis, "0")
  local area = body.add{type = "frame", style = "deep_frame_in_shallow_frame"}
  local bars = area.add{type = "flow", direction = "horizontal"}
  bars.style.vertical_align = "bottom"
  bars.style.horizontal_spacing = 0
  bars.style.height = BAR_H
  bars.style.width = BARS * BAR_W
  for _, v in ipairs(values) do
    local b = bars.add{type = "empty-widget", style = style}
    b.style.width = BAR_W
    b.style.height = maxv > 0 and math.max(1, math.floor(v / maxv * BAR_H)) or 1
  end
  local t = card.add{type = "flow", direction = "horizontal"}
  t.style.left_padding = 62
  colored(t, "-" .. range_label, {r = 0.6, g = 0.6, b = 0.6})
  local sp = t.add{type = "empty-widget"}
  sp.style.horizontally_stretchable = true
  colored(t, {"nomad-hive.win-now"}, {r = 0.6, g = 0.6, b = 0.6})
end

local function fill_shields(body, player)
  local p = ship_of(player)
  local st = p and shields.status(p)
  local b = section(body, {"nomad-hive.win-shield-title", p and p.name or "-"})
  if not st then
    colored(b, {"nomad-hive.win-shield-none"})
    return
  end
  local use = st.feed + st.hits
  local net = st.charge - st.hits
  local cards = b.add{type = "flow", direction = "horizontal"}
  cards.style.horizontal_spacing = 8
  local peak = math.max(st.charge, use, 1)
  header_card(cards, {"nomad-hive.win-head-charge"}, mw(st.charge), {"nomad-hive.win-sub-charge"}, st.charge / peak, C_CHARGE)
  header_card(cards, {"nomad-hive.win-head-use"}, mw(use), {"nomad-hive.win-sub-use", mw(st.feed), mw(st.hits)}, use / peak, C_USE)
  local missing = st.battery_max - st.battery
  local sub
  if missing > 1e5 and net > 1000 then sub = {"nomad-hive.gui-shield-full-in", minutes(missing / net * 60)}
  elseif net < -1000 and st.battery > 0 then sub = {"nomad-hive.gui-shield-empty-in", tostring(math.ceil(st.battery / -net))}
  else sub = {"nomad-hive.win-sub-store", mj(st.battery_max)} end
  header_card(cards, {"nomad-hive.win-head-store"}, mj(st.battery),
    sub, st.battery_max > 0 and st.battery / st.battery_max or 0, C_STORE)

  local ranges = b.add{type = "flow", direction = "horizontal"}
  ranges.style.horizontal_spacing = 4
  local sel = state(player).range
  local sel_label = "1m"
  for _, r in ipairs(RANGES) do
    local btn = ranges.add{type = "button", caption = r[2], tags = {nh = "win_range", sec = r[1]},
      style = r[1] == sel and "green_button" or "button"}
    btn.style.width = 70
    if r[1] == sel then sel_label = r[2] end
  end

  local hist = shields.history(p.surface)
  local graphs = b.add{type = "flow", direction = "horizontal"}
  graphs.style.horizontal_spacing = 8
  graph(graphs, {"nomad-hive.win-graph-charge"}, series(hist, "c", sel), "nh_bar_charge", mw, C_CHARGE, sel_label)
  graph(graphs, {"nomad-hive.win-graph-use"}, series(hist, "u", sel), "nh_bar_use", mw, C_USE, sel_label)
  graph(graphs, {"nomad-hive.win-graph-store"}, series(hist, "s", sel), "nh_bar_store", mj, C_STORE, sel_label)

  -- Generatoren einzeln (wie die Verbraucher-Liste im Stromnetz-Fenster).
  local gens = shields.generator_list(p)
  local lb = section(body, {"nomad-hive.win-head-gens", st.active, st.failed})
  local table_ = lb.add{type = "table", column_count = 2}
  table_.style.horizontal_spacing = 16
  for i, g in ipairs(gens) do
    local cell = table_.add{type = "flow", direction = "horizontal"}
    cell.style.vertical_align = "center"
    cell.add{type = "sprite-button", sprite = "item/nh-shield-generator", style = "slot_button", number = i}
    local col = cell.add{type = "flow", direction = "vertical"}
    local bar = col.add{type = "progressbar", value = g.cap > 0 and g.buf / g.cap or 0}
    bar.style.width = 200
    bar.style.color = g.failed and C_BAD or C_CHARGE
    local state_text = g.failed and {"nomad-hive.win-gen-down"} or (g.powered and {"nomad-hive.win-gen-up"} or {"nomad-hive.win-gen-nopower"})
    colored(col, {"", mj(g.buf), " / ", mj(g.cap), " – ", state_text, " – ", {"nomad-hive.win-gen-radius", g.radius}},
      g.failed and C_BAD or (g.powered and nil or C_WARN))
  end
  local surface = p.surface
  local nb = surface.count_entities_filtered{name = "nh-shield-battery", force = p.force}
  local nc = surface.count_entities_filtered{name = "nh-shield-capacitor", force = p.force}
  local store = section(body, {"nomad-hive.win-head-storage"})
  local row = store.add{type = "flow", direction = "horizontal"}
  row.style.vertical_align = "center"
  if nb > 0 then
    row.add{type = "sprite-button", sprite = "item/nh-shield-battery", style = "slot_button", number = nb}
    colored(row, {"nomad-hive.win-line-battery"})
  end
  if nc > 0 then
    row.add{type = "sprite-button", sprite = "item/nh-shield-capacitor", style = "slot_button", number = nc}
    colored(row, {"nomad-hive.win-line-capacitor"})
  end
  if st.charge < 1000 and missing > 1e5 then colored(store, {"nomad-hive.gui-shield-no-surplus"}, C_WARN) end
end

------------------------------------------------------------------------------------------------- Satelliten

local function fill_satellites(body, player)
  local report = sats.report(player.force)
  local b = section(body, {"nomad-hive.win-sat-title"})
  if #report == 0 then
    colored(b, {"nomad-hive.win-sat-none"})
    return
  end
  for _, r in pairs(report) do
    local row = b.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
    row.style.horizontally_stretchable = true
    local top = row.add{type = "flow", direction = "horizontal"}
    top.style.vertical_align = "center"
    top.add{type = "sprite", sprite = "item/nh-recon-satellite"}
    colored(top, {"space-location-name." .. r.location}, nil, "default-bold")
    local fill = top.add{type = "empty-widget"}
    fill.style.horizontally_stretchable = true
    top.add{type = "button", caption = {"nomad-hive.gui-sat-control"}, tooltip = {"nomad-hive.gui-sat-control-tooltip"},
      tags = {nh = "sat_control", location = r.location}}
    colored(row, r.scanning and {"nomad-hive.win-sat-scanning"} or {"nomad-hive.win-sat-life", string.format("%.1f", r.hours)},
      r.danger and C_BAD or nil)
    if r.danger then colored(row, {"nomad-hive.win-sat-danger"}, C_BAD) end
    for _, name in pairs(r.ships) do colored(row, {"nomad-hive.gui-sat-ship", name}, C_WARN) end
  end
end

------------------------------------------------------------------------------------------------- Fenster

local FILL = {missions = fill_missions, shields = fill_shields, satellites = fill_satellites}

local function build(player)
  local old = player.gui.screen[MAIN]
  if old then old.destroy() end
  local f = player.gui.screen.add{type = "frame", name = MAIN, direction = "vertical"}
  local bar = f.add{type = "flow", direction = "horizontal"}
  bar.drag_target = f
  bar.add{type = "label", caption = {"nomad-hive.win-main-title"}, style = "frame_title"}.drag_target = f
  local drag = bar.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.horizontally_stretchable = true
  drag.style.height = 24
  drag.drag_target = f
  bar.add{type = "sprite-button", sprite = "utility/close", style = "frame_action_button", tags = {nh = "win_close"}}
  local inner = f.add{type = "frame", style = "inside_deep_frame", direction = "vertical"}
  local pane = inner.add{type = "tabbed-pane", name = "pane"}
  for _, key in ipairs(TABS) do
    local tab = pane.add{type = "tab", caption = {"nomad-hive.win-tab-" .. key}}
    local scroll = pane.add{type = "scroll-pane", name = key, direction = "vertical"}
    scroll.style.maximal_height = 720
    scroll.style.minimal_width = 820
    pane.add_tab(tab, scroll)
  end
  pane.selected_tab_index = state(player).tab
  f.auto_center = true
  return f
end

local function refresh(player)
  local f = player.gui.screen[MAIN]
  if not f then return end
  local pane = f.children[2] and f.children[2].pane
  if not pane then return end
  local idx = pane.selected_tab_index or 1
  state(player).tab = idx
  local key = TABS[idx]
  local scroll = pane[key]
  if not scroll then return end
  scroll.clear()
  -- Fehler im Fenster nicht zum Absturz werden lassen: als Text anzeigen (und ins Log).
  local ok, err = pcall(FILL[key], scroll, player)
  if not ok then
    log("[nomad-hive] Fenster-Fehler: " .. tostring(err))
    scroll.add{type = "label", caption = "Fehler: " .. tostring(err)}
  end
end

function windows.open(player, tab)
  if tab then state(player).tab = tab end
  local ok, err = pcall(build, player)
  if not ok then
    log("[nomad-hive] Fenster-Fehler: " .. tostring(err))
    player.print("Nomad Hive: Fenster-Fehler – " .. tostring(err))
    if player.gui.screen[MAIN] then player.gui.screen[MAIN].destroy() end
    return
  end
  refresh(player)
end

function windows.tick()
  for _, player in pairs(game.connected_players) do
    ensure_button(player)
    if player.gui.screen[MAIN] then
      local idx = state(player).tab
      -- Schilde jede Sekunde, die anderen Reiter alle 5 s.
      if TABS[idx] == "shields" or game.tick % 300 < 60 then refresh(player) end
    end
  end
end

function windows.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and tags.nh) then return false end
  local player = game.get_player(event.player_index)
  if not player then return false end
  if tags.nh == "win_main" then
    if player.gui.screen[MAIN] then player.gui.screen[MAIN].destroy() else windows.open(player) end
  elseif tags.nh == "win_shield" then
    windows.open(player, 2)
  elseif tags.nh == "win_sat" then
    windows.open(player, 3)
  elseif tags.nh == "win_close" then
    if player.gui.screen[MAIN] then player.gui.screen[MAIN].destroy() end
  elseif tags.nh == "win_range" then
    state(player).range = tags.sec
    refresh(player)
  elseif tags.nh == "win_view" then
    local surface = game.surfaces[tags.surface]
    if surface then
      player.set_controller{type = defines.controllers.remote, surface = surface, position = {tags.x, tags.y}}
    end
  else
    return false
  end
  return true
end

return windows
