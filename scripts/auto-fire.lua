-- Auto-Feuer (User 2026-12-10: „unser Auto-Feuer hat ein Upgrade verdient“ – „Auto-Linien im Kampf ziehen fällt weg.
-- Auto-Linien funktionieren nun über einen Knopf in der Hub-Leiste, wo man einstellt, welche Art von Auto-Feuer man
-- auswählt (wenn erforscht), auch pro Feuerlinie auswählbar“). Gezogene Linien im Kampf bleiben wie sie sind.
-- Je Schiff: Einstellung für „alle übrigen Geschütze“ und je Kampflinie (Gruppe aus dem Kampflinien-Fenster):
--   Feuerart  auto (Fokus, Streufeuer Breitseite) / aus / Fokus / Breitseite / Schwenk / Sperrfeuer / Wechselnd
--   Ziel      beliebig / Geschütze / Schilde / Kraftwerk / Kasernen / Hub
-- Freigeschaltet über Auto-Zielen (Grundarten) und Feuerleitung 1–3 (config.AUTO_FIRE). Die Linien zieht
-- combat.lua (ai_lanes) laufend neu, fällt ihr Ziel, sofort.

local config = require("scripts.config")
local lanes = require("scripts.lanes")

local af = {}

local NAME = "nh_autofire_window"
local C = config.AUTO_FIRE

local function store()
  storage.nh_autofire = storage.nh_autofire or {}
  return storage.nh_autofire
end

-- Erforschte Stufe der Feuerleitung (0–3)
function af.level(force)
  local n = 0
  for i = 1, #C.techs do
    local t = force.technologies[C.techs[i]]
    if t and t.researched then n = i else break end
  end
  return n
end

local function unlocked(force)
  local t = force.technologies[config.AUTO_TECH]
  return (not config.opt("manual-fire")) or (t and t.researched) or false
end
af.unlocked = unlocked

local DEFAULT = {mode = "auto", aim = "any"}

-- Einstellung je Schiff (pidx) und Zeile ("rest" oder Gruppen-ID)
local function row(pidx, key)
  local s = store()[pidx]
  local r = s and s[key]
  return r or DEFAULT
end

-- Einstellung für eine Geschützart: die Kampflinie, die die meisten Geschütze dieser Art hat, sonst „übrige“.
-- Gesperrte Arten/Ziele (Forschung fehlt, z. B. nach Force-Wechsel) fallen auf den Grundwert zurück.
function af.setting(platform, kind)
  local best, bn
  for _, g in pairs(lanes.groups(platform.index)) do
    local n = g.counts and g.counts[kind] or 0
    if n > 0 and (not bn or n > bn) then best, bn = g.id, n end
  end
  local r = best and store()[platform.index] and store()[platform.index]["g" .. best] or row(platform.index, "rest")
  local lv = af.level(platform.force)
  local mode = (C.mode_level[r.mode] or 0) <= lv and r.mode or "auto"
  local aim = (C.aim_level[r.aim] or 0) <= lv and r.aim or "any"
  return {mode = mode, aim = aim}
end

local function set(pidx, key, field, value)
  local s = store()
  s[pidx] = s[pidx] or {}
  local r = s[pidx][key] or {mode = DEFAULT.mode, aim = DEFAULT.aim}
  r[field] = value
  s[pidx][key] = r
  lanes.ai_reset(pidx)
end

function af.forget(pidx) store()[pidx] = nil end

-- ===== Fenster =====

local function sprite_of(name)
  if prototypes.item[name] then return "item/" .. name end
  return "entity/" .. name
end

local function dropdown(parent, list, levels, prefix, current, lv, tags)
  local items, values, sel = {}, {}, 1
  for _, v in ipairs(list) do
    if (levels[v] or 0) <= lv then
      items[#items + 1] = {"nomad-hive." .. prefix .. v}
      values[#values + 1] = v
      if v == current then sel = #values end
    end
  end
  tags.values = values
  local d = parent.add{type = "drop-down", items = items, selected_index = sel, tags = tags}
  d.style.width = 150
  return d
end

local function add_row(tbl, own, key, label, icons, lv)
  local r = row(own.index, key)
  local name = tbl.add{type = "flow", direction = "horizontal"}
  name.style.vertical_align = "center"
  name.style.horizontal_spacing = 2
  name.add{type = "label", caption = label, style = "caption_label"}.style.minimal_width = 110
  for i, k in ipairs(icons) do
    if i > 6 then break end
    name.add{type = "sprite", sprite = sprite_of(k), tooltip = prototypes.entity[k] and prototypes.entity[k].localised_name}
  end
  dropdown(tbl, C.modes, C.mode_level, "af-mode-", r.mode, lv, {nh = "af_set", key = key, field = "mode", own = own.index})
  dropdown(tbl, C.aims, C.aim_level, "af-aim-", r.aim, lv, {nh = "af_set", key = key, field = "aim", own = own.index})
end

local function build(player, own)
  local old = player.gui.screen[NAME]
  local loc = old and old.location
  if old then old.destroy() end
  if not (own and own.valid) then return end
  local lv = af.level(player.force)
  local frame = player.gui.screen.add{type = "frame", name = NAME, direction = "vertical", tags = {own = own.index}}
  if loc then frame.location = loc else frame.auto_center = true end
  player.opened = frame
  local title = frame.add{type = "flow", direction = "horizontal"}
  title.drag_target = frame
  title.add{type = "label", caption = {"nomad-hive.af-title", own.name}, style = "frame_title", ignored_by_interaction = true}
  local drag = title.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.horizontally_stretchable = true
  drag.style.height = 24
  drag.drag_target = frame
  title.add{type = "sprite-button", style = "frame_action_button", sprite = "utility/close", tags = {nh = "af_close"}}
  local inner = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  local hint = inner.add{type = "label", caption = {"nomad-hive.af-hint", lv, #C.techs}}
  hint.style.single_line = false
  hint.style.maximal_width = 560
  if lv < #C.techs then
    local nxt = inner.add{type = "label", caption = {"nomad-hive.af-next-" .. (lv + 1)}, style = "bold_label"}
    nxt.style.single_line = false
    nxt.style.maximal_width = 560
  end
  local tbl = inner.add{type = "table", column_count = 3}
  tbl.style.horizontal_spacing = 12
  tbl.style.vertical_spacing = 6
  tbl.add{type = "label", caption = {"nomad-hive.af-col-line"}, style = "bold_label"}
  tbl.add{type = "label", caption = {"nomad-hive.af-col-mode"}, style = "bold_label"}
  tbl.add{type = "label", caption = {"nomad-hive.af-col-aim"}, style = "bold_label"}
  -- übrige Geschütze: alle Arten, die in keiner Kampflinie stecken
  local in_group, kinds = {}, {}
  for _, g in pairs(lanes.groups(own.index)) do
    for k, n in pairs(g.counts or {}) do if n > 0 then in_group[k] = true end end
  end
  for _, t in pairs(own.surface.find_entities_filtered{type = lanes.TYPES, force = own.force}) do
    if not in_group[t.name] and not kinds[t.name] then kinds[t.name] = true end
  end
  local rest = {}
  for k in pairs(kinds) do rest[#rest + 1] = k end
  table.sort(rest)
  add_row(tbl, own, "rest", {"nomad-hive.af-rest"}, rest, lv)
  for _, g in pairs(lanes.groups(own.index)) do
    local icons = {}
    for k, n in pairs(g.counts or {}) do if n > 0 then icons[#icons + 1] = k end end
    table.sort(icons)
    add_row(tbl, own, "g" .. g.id, g.label or "?", icons, lv)
  end
  local foot = inner.add{type = "label", caption = {"nomad-hive.af-foot"}}
  foot.style.single_line = false
  foot.style.maximal_width = 560
end

function af.open(player, own) build(player, own) end

function af.close(player)
  local f = player.gui.screen[NAME]
  if f then f.destroy() end
end

-- Knopf in der Hub-Leiste (scripts/gui.lua), erst mit Auto-Zielen
function af.add_button(parent, player, platform)
  if not (lanes.enabled() and unlocked(player.force)) then return end
  parent.add{type = "sprite-button", sprite = "item/nh-fire-control", style = "tool_button",
    tooltip = {"nomad-hive.af-button-tooltip"}, tags = {nh = "af_open", platform = platform.index}}
end

function af.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and type(tags.nh) == "string" and tags.nh:sub(1, 3) == "af_") then return false end
  local player = game.get_player(event.player_index)
  if tags.nh == "af_close" then
    af.close(player)
  elseif tags.nh == "af_open" then
    local own = player.force.platforms[tags.platform]
    if player.gui.screen[NAME] then af.close(player) elseif own then af.open(player, own) end
  end
  return true
end

function af.on_selection(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and tags.nh == "af_set") then return false end
  local player = game.get_player(event.player_index)
  local own = player.force.platforms[tags.own]
  local v = tags.values and tags.values[el.selected_index]
  if own and own.valid and v then set(own.index, tags.key, tags.field, v) end
  return true
end

function af.on_closed(event)
  if event.element and event.element.valid and event.element.name == NAME then
    local player = game.get_player(event.player_index)
    if player then af.close(player) end
  end
end

return af
