-- Eigene Fenster (Wunsch des Users): „Schild-Netz“ wie die Stromnetz-Übersicht und „Satelliten“ an einem eigenen
-- Ort. Beide über Knöpfe oben links (player.gui.top), von überall erreichbar.

local config = require("scripts.config")
local shields = require("scripts.shields")
local sats = require("scripts.satellites")

local windows = {}

local TOP_SHIELD, TOP_SAT = "nh_top_shield", "nh_top_sat"
local W_SHIELD, W_SAT = "nh_shield_net", "nh_sat_window"
local RANGES = {{5, "5s"}, {60, "1m"}, {600, "10m"}, {3600, "1h"}}
local BARS = 60
local BAR_H = 110

local function state(player)
  storage.nh_win = storage.nh_win or {}
  local s = storage.nh_win[player.index]
  if not s then s = {range = 60}; storage.nh_win[player.index] = s end
  return s
end

-- Knöpfe oben links für jeden Spieler (einmal anlegen).
local function ensure_buttons(player)
  local top = player.gui.top
  if not top[TOP_SHIELD] then
    top.add{type = "sprite-button", name = TOP_SHIELD, sprite = "item/nh-shield-generator",
      tooltip = {"nomad-hive.win-shield-tooltip"}, tags = {nh = "win_shield"}}
  end
  if not top[TOP_SAT] then
    top.add{type = "sprite-button", name = TOP_SAT, sprite = "item/nh-recon-satellite",
      tooltip = {"nomad-hive.win-sat-tooltip"}, tags = {nh = "win_sat"}}
  end
end

local function mw(w) return string.format("%.2f MW", w / 1e6) end

-- Schiff des Spielers: das, auf dem er steht, sonst das größte seiner Force.
local function ship_of(player)
  local p = player.surface.platform
  if p and p.valid then return p end
  local best, n
  for _, q in pairs(player.force.platforms) do
    if q.valid and q.hub then
      local c = q.surface.count_entities_filtered{name = "nh-shield-generator"}
      if c > 0 and (not n or c > n) then best, n = q, c end
    end
  end
  return best
end

local function close(player, name)
  local f = player.gui.screen[name]
  if f then f.destroy() end
end

local function frame(player, name, caption)
  close(player, name)
  local f = player.gui.screen.add{type = "frame", name = name, direction = "vertical"}
  local bar = f.add{type = "flow", direction = "horizontal"}
  bar.drag_target = f
  bar.add{type = "label", caption = caption, style = "frame_title"}.drag_target = f
  local drag = bar.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.horizontally_stretchable = true
  drag.style.height = 24
  drag.drag_target = f
  bar.add{type = "sprite-button", sprite = "utility/close", style = "frame_action_button", tags = {nh = "win_close", w = name}}
  f.auto_center = true
  return f
end

-- Graph aus BARS Säulen über den gewählten Zeitraum.
local function graph(parent, title, values, style, unit)
  local box = parent.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  local maxv = 0
  for _, v in pairs(values) do if v > maxv then maxv = v end end
  box.add{type = "label", caption = title, style = "caption_label"}
  box.add{type = "label", caption = {"nomad-hive.win-graph-max", unit == "MJ" and string.format("%.0f MJ", maxv / 1e6) or mw(maxv)}}
  local row = box.add{type = "flow", direction = "horizontal"}
  row.style.vertical_align = "bottom"
  row.style.horizontal_spacing = 1
  row.style.height = BAR_H
  for _, v in ipairs(values) do
    local b = row.add{type = "empty-widget", style = style}
    b.style.height = maxv > 0 and math.max(1, math.floor(v / maxv * BAR_H)) or 1
  end
end

-- Verlauf auf BARS Werte verdichten (Durchschnitt je Abschnitt).
local function series(hist, field, seconds)
  local n = #hist
  local from = math.max(1, n - seconds + 1)
  local out = {}
  local per = math.max(1, (n - from + 1) / BARS)
  for i = 1, BARS do
    local a = math.floor(from + (i - 1) * per)
    local b = math.floor(from + i * per) - 1
    local sum, cnt = 0, 0
    for k = a, math.min(b, n) do
      local h = hist[k]
      if h then sum = sum + (h[field] or 0); cnt = cnt + 1 end
    end
    out[i] = cnt > 0 and sum / cnt or 0
  end
  return out
end

function windows.open_shield(player)
  local p = ship_of(player)
  local f = frame(player, W_SHIELD, {"nomad-hive.win-shield-title", p and p.name or "-"})
  local st = p and shields.status(p)
  if not st then
    f.add{type = "label", caption = {"nomad-hive.win-shield-none"}}
    return
  end
  state(player).ship = p.index
  -- Oben: drei Balken wie im Stromnetz-Fenster.
  local top = f.add{type = "flow", direction = "horizontal"}
  local function head(title, value, max, text, color)
    local box = top.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
    box.style.width = 300
    box.add{type = "label", caption = title, style = "caption_label"}
    local b = box.add{type = "progressbar", value = max > 0 and math.min(1, value / max) or 0}
    b.style.horizontally_stretchable = true
    b.style.color = color
    box.add{type = "label", caption = text}
  end
  local use = st.feed + st.hits
  head({"nomad-hive.win-head-charge"}, st.charge, math.max(st.charge, use, 1), mw(st.charge),
    {r = 0.25, g = 0.55, b = 1})
  head({"nomad-hive.win-head-use"}, use, math.max(st.charge, use, 1), mw(use), {r = 0.95, g = 0.35, b = 0.25})
  head({"nomad-hive.win-head-store"}, st.battery, st.battery_max,
    string.format("%.0f MJ / %.0f MJ", st.battery / 1e6, st.battery_max / 1e6), {r = 0.25, g = 0.85, b = 0.55})
  -- Zeitraum.
  local ranges = f.add{type = "flow", direction = "horizontal"}
  local sel = state(player).range
  for _, r in ipairs(RANGES) do
    local b = ranges.add{type = "button", caption = r[2], tags = {nh = "win_range", sec = r[1]}}
    if r[1] == sel then b.style = "green_button" end
  end
  -- Graphen.
  local hist = shields.history(p.surface)
  local g = f.add{type = "flow", direction = "horizontal"}
  graph(g, {"nomad-hive.win-graph-charge"}, series(hist, "c", sel), "nh_bar_charge")
  graph(g, {"nomad-hive.win-graph-use"}, series(hist, "u", sel), "nh_bar_use")
  graph(g, {"nomad-hive.win-graph-store"}, series(hist, "s", sel), "nh_bar_store", "MJ")
  -- Aufschlüsselung mit Icons.
  local list = f.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  local surface = p.surface
  local function line(item, count, text)
    if count == 0 then return end
    local row = list.add{type = "flow", direction = "horizontal"}
    row.style.vertical_align = "center"
    row.add{type = "sprite-button", sprite = "item/" .. item, number = count, style = "slot_button"}
    row.add{type = "label", caption = text}
  end
  line("nh-shield-generator", surface.count_entities_filtered{name = "nh-shield-generator", force = p.force},
    {"nomad-hive.win-line-gens", st.active, st.failed, string.format("%.0f", st.buf / 1e6), string.format("%.0f", st.buf_max / 1e6)})
  line("nh-shield-battery", surface.count_entities_filtered{name = "nh-shield-battery", force = p.force}, {"nomad-hive.win-line-battery"})
  line("nh-shield-capacitor", surface.count_entities_filtered{name = "nh-shield-capacitor", force = p.force}, {"nomad-hive.win-line-capacitor"})
  if st.charge < 1000 and st.battery < st.battery_max then
    local l = f.add{type = "label", caption = {"nomad-hive.gui-shield-no-surplus"}}
    l.style.font_color = {r = 1, g = 0.75, b = 0.3}
  end
end

function windows.open_sat(player)
  local f = frame(player, W_SAT, {"nomad-hive.win-sat-title"})
  local inner = f.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  inner.style.minimal_width = 360
  local report = sats.report(player.force)
  if #report == 0 then
    inner.add{type = "label", caption = {"nomad-hive.win-sat-none"}}
    return
  end
  for _, r in pairs(report) do
    local row = inner.add{type = "flow", direction = "horizontal"}
    row.style.vertical_align = "center"
    row.add{type = "sprite", sprite = "item/nh-recon-satellite"}
    local text = r.scanning and {"nomad-hive.gui-sat-scanning", {"space-location-name." .. r.location}}
      or {"nomad-hive.gui-sat", {"space-location-name." .. r.location}, string.format("%.1f", r.hours)}
    local label = row.add{type = "label", caption = text}
    if r.danger then label.style.font_color = {r = 1, g = 0.4, b = 0.3} end
    local spacer = row.add{type = "empty-widget"}
    spacer.style.horizontally_stretchable = true
    row.add{type = "button", caption = {"nomad-hive.gui-sat-control"}, tooltip = {"nomad-hive.gui-sat-control-tooltip"},
      tags = {nh = "sat_control", location = r.location}}
    for _, name in pairs(r.ships) do inner.add{type = "label", caption = {"nomad-hive.gui-sat-ship", name}} end
  end
end

-- Jede Sekunde: Knöpfe sicherstellen, offenes Schild-Fenster auffrischen (Satelliten alle 5 s).
function windows.tick()
  for _, player in pairs(game.connected_players) do
    ensure_buttons(player)
    if player.gui.screen[W_SHIELD] then
      local f = player.gui.screen[W_SHIELD]
      local loc = f.location
      windows.open_shield(player)
      if player.gui.screen[W_SHIELD] then player.gui.screen[W_SHIELD].location = loc end
    end
    if game.tick % 300 == 0 and player.gui.screen[W_SAT] then
      local loc = player.gui.screen[W_SAT].location
      windows.open_sat(player)
      player.gui.screen[W_SAT].location = loc
    end
  end
end

-- Klicks; true = erledigt.
function windows.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and tags.nh) then return false end
  local player = game.get_player(event.player_index)
  if not player then return false end
  if tags.nh == "win_shield" then
    if player.gui.screen[W_SHIELD] then close(player, W_SHIELD) else windows.open_shield(player) end
  elseif tags.nh == "win_sat" then
    if player.gui.screen[W_SAT] then close(player, W_SAT) else windows.open_sat(player) end
  elseif tags.nh == "win_close" then
    close(player, tags.w)
  elseif tags.nh == "win_range" then
    state(player).range = tags.sec
    local loc = player.gui.screen[W_SHIELD] and player.gui.screen[W_SHIELD].location
    windows.open_shield(player)
    if loc and player.gui.screen[W_SHIELD] then player.gui.screen[W_SHIELD].location = loc end
  else
    return false
  end
  return true
end

return windows
