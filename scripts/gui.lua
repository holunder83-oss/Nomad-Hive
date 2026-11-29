-- Kampf-Fenster links neben dem Hub: feindliche Schiffe am selben Ort, Ansehen, Angriff starten.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local combat = require("scripts.combat")
local shields = require("scripts.shields")
local threat = require("scripts.threat")
local sats = require("scripts.satellites")
local travel = require("scripts.hive-travel")

local gui = {}

local NAME = "nh_combat"

local function enemies_here(platform)
  local list = {}
  if not (platform and platform.valid and platform.space_location) then return list end
  for _, force in pairs(game.forces) do
    if force ~= platform.force and not force.get_cease_fire(platform.force) then
      for _, p in pairs(force.get_space_platforms(platform.space_location)) do
        if p.valid and p.hub then list[#list + 1] = p end
      end
    end
  end
  return list
end

function gui.build(player)
  local old = player.gui.relative[NAME]
  if old then old.destroy() end
  local platform = player.surface.platform
  if not platform then return end
  local frame = player.gui.relative.add{type = "frame", name = NAME, direction = "vertical",
    caption = {"nomad-hive.gui-title"},
    anchor = {gui = defines.relative_gui_type.space_platform_hub_gui, position = defines.relative_gui_position.left}}
  frame.style.minimal_width = 280
  local inner = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  local st = shields.status(platform)
  if st then
    -- Zweite Stromübersicht nur für die Schilde (Wunsch des Users): Speicher, Laden, Verbrauch, Restzeit.
    inner.add{type = "label", caption = {"nomad-hive.gui-head-shield"}, style = "caption_label"}
    local mw = function(w) return string.format("%.2f", w / 1e6) end
    local net = st.charge - st.hits
    local bat = inner.add{type = "progressbar", value = st.battery_max > 0 and st.battery / st.battery_max or 0,
      caption = {"nomad-hive.gui-shield-store", math.floor(st.battery / 1e6), math.floor(st.battery_max / 1e6)}}
    bat.style.horizontally_stretchable = true
    bat.style.color = {r = 0.2, g = 0.8, b = 0.7}
    inner.add{type = "label", caption = {"nomad-hive.gui-shield-in", mw(st.charge)}}
    inner.add{type = "label", caption = {"nomad-hive.gui-shield-feed", mw(st.feed)}}
    inner.add{type = "label", caption = {"nomad-hive.gui-shield-hits", mw(st.hits)}}
    local missing = st.battery_max - st.battery
    if missing > 1e5 and st.charge > 1000 then
      inner.add{type = "label", caption = {"nomad-hive.gui-shield-full-in", tostring(math.ceil(missing / st.charge / 60))}}
    elseif st.hits > st.charge + 1000 and st.battery > 0 then
      local l = inner.add{type = "label", caption = {"nomad-hive.gui-shield-empty-in",
        tostring(math.ceil(st.battery / (st.hits - st.charge)))}}
      l.style.font_color = {r = 1, g = 0.45, b = 0.3}
    end
    if st.charge < 1000 and missing > 1e5 then
      local l = inner.add{type = "label", caption = {"nomad-hive.gui-shield-no-surplus"}}
      l.style.font_color = {r = 1, g = 0.75, b = 0.3}
    end
    inner.add{type = "label", caption = {"nomad-hive.gui-shield-battery", math.floor(st.battery / 1e6),
      math.floor(st.battery_max / 1e6)}}
    local bar = inner.add{type = "progressbar", value = st.buf_max > 0 and st.buf / st.buf_max or 0}
    bar.style.horizontally_stretchable = true
    bar.style.color = {r = 0.3, g = 0.6, b = 1}
    inner.add{type = "label", caption = {"nomad-hive.gui-shield-gens", st.active, st.failed,
      math.floor(st.buf / config.SHIELD_JOULES)}}
  end
  local pending = threat.pending(player.force)
  if #pending > 0 then
    inner.add{type = "label", caption = {"nomad-hive.gui-head-production"}, style = "caption_label"}
  end
  for _, t in pairs(pending) do
    inner.add{type = "label", caption = {"nomad-hive.gui-threat", threat.ship_name(t.kind),
      tostring(math.ceil(t.rest / 3600)), t.hive and {"space-location-name.nh-hive-" .. t.hive} or "?"}}
  end
  local report = sats.report(player.force)
  if #report > 0 then
    inner.add{type = "label", caption = {"nomad-hive.gui-head-satellites"}, style = "caption_label"}
  end
  for _, r in pairs(report) do
    local text = r.scanning and {"nomad-hive.gui-sat-scanning", {"space-location-name." .. r.location}}
      or {"nomad-hive.gui-sat", {"space-location-name." .. r.location}, string.format("%.1f", r.hours)}
    local row = inner.add{type = "flow", direction = "horizontal"}
    row.style.vertical_align = "center"
    local label = row.add{type = "label", caption = text}
    if r.danger then label.style.font_color = {r = 1, g = 0.4, b = 0.3} end
    local spacer = row.add{type = "empty-widget"}
    spacer.style.horizontally_stretchable = true
    row.add{type = "button", caption = {"nomad-hive.gui-sat-control"}, tooltip = {"nomad-hive.gui-sat-control-tooltip"},
      tags = {nh = "sat_control", location = r.location}}
    for _, name in pairs(r.ships) do
      inner.add{type = "label", caption = {"nomad-hive.gui-sat-ship", name}}
    end
  end
  -- Hive-Orte: nur über dieses Fenster erreichbar (auf der Sternenkarte unsichtbar, ohne Flugverbindung).
  local targets = travel.targets(platform)
  local jumping, rest = travel.pending(platform)
  if #targets > 0 or jumping then
    inner.add{type = "label", caption = {"nomad-hive.gui-head-travel"}, style = "caption_label"}
    if jumping then
      inner.add{type = "label", caption = {"nomad-hive.gui-jumping", {"space-location-name." .. jumping},
        tostring(math.ceil(rest / 60))}}
    else
      for _, t in pairs(targets) do
        inner.add{type = "button", caption = t.back and {"nomad-hive.gui-jump-back", {"space-location-name." .. t.to}}
          or {"nomad-hive.gui-jump", {"space-location-name." .. t.to}}, tags = {nh = "jump", to = t.to}}
      end
    end
  end
  local list = enemies_here(platform)
  inner.add{type = "label", caption = {"nomad-hive.gui-head-enemies"}, style = "caption_label"}

  if #list == 0 then
    inner.add{type = "label", caption = {"nomad-hive.gui-none"}}
    return
  end
  for _, enemy in pairs(list) do
    local row = inner.add{type = "flow", direction = "horizontal"}
    row.style.vertical_align = "center"
    local fighting = combat.fight_of(platform, enemy) ~= nil
    local name = row.add{type = "label", caption = enemy.name, style = "bold_label"}
    name.style.minimal_width = 110
    row.add{type = "label", caption = fighting and {"nomad-hive.gui-fighting"} or {"nomad-hive.gui-ready"}}
    local spacer = row.add{type = "empty-widget"}
    spacer.style.horizontally_stretchable = true
    row.add{type = "button", caption = {"nomad-hive.gui-view"}, tags = {nh = "view", platform = enemy.index}}
    if fighting then
      row.add{type = "button", caption = {"nomad-hive.gui-aim"}, tooltip = {"nomad-hive.gui-aim-tooltip"},
        tags = {nh = "aim", platform = enemy.index}}
    end
    if not fighting then
      row.add{type = "button", style = "red_button", caption = {"nomad-hive.gui-attack"},
        tags = {nh = "attack", platform = enemy.index}}
    end
  end
end

local function platform_by_index(index)
  for _, force in pairs(game.forces) do
    local p = force.platforms[index]
    if p and p.valid then return p end
  end
end

function gui.on_opened(event)
  local entity = event.entity
  if entity and entity.valid and entity.type == "space-platform-hub" then
    local player = game.get_player(event.player_index)
    if player then gui.build(player) end
  end
end

function gui.on_click(event)
  local element = event.element
  if not (element and element.valid) then return end
  local tags = element.tags
  if not (tags and tags.nh) then return end
  local player = game.get_player(event.player_index)
  if tags.nh == "jump" then
    local own = player and player.surface.platform
    if own then travel.start(own, tags.to) end
    if player then gui.build(player) end
    return
  end
  if tags.nh == "sat_control" then
    if player then sats.take_control(player, tags.location) end
    return
  end
  local enemy = platform_by_index(tags.platform)
  if not (player and enemy) then return end
  if tags.nh == "view" or tags.nh == "aim" then
    player.force.chart_all(enemy.surface)
    player.set_controller{type = defines.controllers.remote, surface = enemy.surface, position = {0, 0}}
    -- Werkzeug erst nach dem Wechsel in die Ansicht in die Hand (Wechsel kann die Hand leeren).
    if tags.nh == "aim" then
      player.clear_cursor()
      if player.cursor_stack then player.cursor_stack.set_stack{name = "nh-targeting"} end
    end
  elseif tags.nh == "attack" then
    local own = player.surface.platform
    if own then combat.engage(own, enemy) end
    gui.build(player)
  end
end

return gui
