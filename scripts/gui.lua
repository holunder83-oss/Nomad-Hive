-- Kampf-Fenster links neben dem Hub: feindliche Schiffe am selben Ort, Ansehen, Angriff starten.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local combat = require("scripts.combat")
local shields = require("scripts.shields")
local threat = require("scripts.threat")
local sats = require("scripts.satellites")
local travel = require("scripts.hive-travel")
local battlebar = require("scripts.battle-bar")
local trader = require("scripts.trader")

local gui = {}

local NAME = "nh_combat"

-- Hat die Plattform Geschütze/Brutnester? Zwischengespeichert 10 s je Plattform.
local ARMED_TYPES = {"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret", "turret", "unit-spawner"}
local armed_cache = {}
local function armed(p)
  local c = armed_cache[p.index]
  if c and game.tick - c.at < 600 then return c.v end
  local v = p.surface.count_entities_filtered{type = ARMED_TYPES, limit = 1} > 0
  armed_cache[p.index] = {at = game.tick, v = v}
  return v
end

local function enemies_here(platform)
  local list = {}
  if not (platform and platform.valid and platform.space_location) then return list end
  for _, force in pairs(game.forces) do
    -- Zivilschiffe (Waffenruhe) auch: man kann sie ansehen und angreifen (scripts/civil.lua)
    if force ~= platform.force and (not force.get_cease_fire(platform.force) or force.name == config.CIVIL_FORCE) then
      for _, p in pairs(force.get_space_platforms(platform.space_location)) do
        -- ohne Waffen nicht anzeigen (User 2026-12-06), außer es kämpft gerade mit uns
        if p.valid and p.hub and (armed(p) or combat.in_fight(p)) then list[#list + 1] = p end
      end
    end
  end
  return list
end

-- Eingeklappt (User, 2026-12-03: „auf einem normalen Bildschirm sieht man nur etwa 50 % des Hub-Fensters, weil das
-- Schaltungsnetz fast immer ausgefahren ist“): Standard ist eine schmale Leiste mit Knöpfen (Kampf-Fenster, Schild-
-- Netz); Zahl am Knopf = Gegner am Ort, rot im Gefecht. Aufgeklappt wie bisher, Zustand je Spieler gemerkt.
local function expanded(player)
  return storage.nh_combat_open and storage.nh_combat_open[player.index] or false
end

local function build_collapsed(player, platform)
  local frame = player.gui.relative.add{type = "frame", name = NAME, direction = "vertical",
    anchor = {gui = defines.relative_gui_type.space_platform_hub_gui, position = defines.relative_gui_position.left}}
  frame.style.padding = 4
  local col = frame.add{type = "flow", direction = "vertical"}
  col.style.vertical_spacing = 4
  local list = enemies_here(platform)
  local fighting = false
  for _, e in pairs(list) do if combat.fight_of(platform, e) then fighting = true end end
  local names = {""}
  local NL = string.char(10)
  for i, e in ipairs(list) do if i <= 5 then names[#names + 1] = NL .. "• " .. e.name end end
  col.add{type = "sprite-button", sprite = "item/nh-hive-core", number = #list > 0 and #list or nil,
    style = fighting and "tool_button_red" or "tool_button",
    tooltip = {"", {"nomad-hive.gui-expand-tooltip"}, #list > 0 and {"", NL, {"nomad-hive.gui-head-enemies"}, names} or ""},
    tags = {nh = "gui_expand"}}
  if shields.status(platform) then
    col.add{type = "sprite-button", sprite = "item/nh-shield-generator", style = "tool_button",
      tooltip = {"nomad-hive.net-button-tooltip"}, tags = {nh = "win_shield"}}
  end
  if #sats.report(player.force) > 0 then
    col.add{type = "sprite-button", sprite = "item/nh-recon-satellite", style = "tool_button",
      tooltip = {"nomad-hive.win-open-sat", #sats.report(player.force)}, tags = {nh = "win_sat"}}
  end
  battlebar.add_tpl_button(col, player, platform)
  -- Händler am selben Ort (User, 2026-12-04: „eigener Knopf wie Satelliten und Schild“)
  local tp = trader.platform()
  if tp and tp.space_location and platform.space_location and tp.space_location.name == platform.space_location.name
    and not combat.fight_of(platform, tp) then
    col.add{type = "sprite-button", sprite = "item/coin", style = "tool_button",
      tooltip = {"nomad-hive.gui-trade-tooltip", tp.name}, tags = {nh = "trade", platform = tp.index}}
  end
end

function gui.build(player)
  local old = player.gui.relative[NAME]
  if old then old.destroy() end
  local platform = player.surface.platform
  if not platform then return end
  if not expanded(player) then return build_collapsed(player, platform) end
  local frame = player.gui.relative.add{type = "frame", name = NAME, direction = "vertical",
    anchor = {gui = defines.relative_gui_type.space_platform_hub_gui, position = defines.relative_gui_position.left}}
  frame.style.minimal_width = 260
  frame.style.maximal_width = 340
  local head = frame.add{type = "flow", direction = "horizontal"}
  head.style.vertical_align = "center"
  head.add{type = "label", caption = {"nomad-hive.gui-title"}, style = "frame_title"}
  local push = head.add{type = "empty-widget"}
  push.style.horizontally_stretchable = true
  head.add{type = "sprite-button", sprite = "utility/collapse", style = "frame_action_button",
    tooltip = {"nomad-hive.gui-collapse-tooltip"}, tags = {nh = "gui_collapse"}}
  local inner = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  local st = shields.status(platform)
  if st then
    -- Kurz; alles Weitere im Fenster „Schild-Netz“ (Knopf oben links).
    inner.add{type = "label", caption = {"nomad-hive.gui-head-shield"}, style = "caption_label"}
    local bar = inner.add{type = "progressbar", value = st.battery_max > 0 and st.battery / st.battery_max or 0}
    bar.style.horizontally_stretchable = true
    bar.style.color = {r = 0.25, g = 0.85, b = 0.55}
    inner.add{type = "label", caption = {"nomad-hive.gui-shield-store", math.floor(st.battery / 1e6), math.floor(st.battery_max / 1e6)}}
    inner.add{type = "label", caption = {"nomad-hive.gui-shield-gens", st.active, st.failed,
      math.floor(st.buf / config.SHIELD_JOULES)}}
    inner.add{type = "button", caption = {"nomad-hive.win-open-shield"}, tags = {nh = "win_shield"}}
  end
  local pending = threat.pending(player.force)
  if #pending > 0 then
    inner.add{type = "label", caption = {"nomad-hive.gui-head-production"}, style = "caption_label"}
  end
  for _, t in pairs(pending) do
    inner.add{type = "label", caption = {"nomad-hive.gui-threat", threat.ship_name(t.kind),
      tostring(math.ceil(t.rest / 3600)), t.hive and config.loc_name("nh-hive-" .. t.hive) or "?"}}
  end
  local report = sats.report(player.force)
  if #report > 0 then
    inner.add{type = "label", caption = {"nomad-hive.gui-head-satellites"}, style = "caption_label"}
    inner.add{type = "button", caption = {"nomad-hive.win-open-sat", #report}, tags = {nh = "win_sat"}}
  end
  battlebar.add_tpl_button(inner, player, platform)
  local back = trader.return_in()
  if back then inner.add{type = "label", caption = {"nomad-hive.trader-returns", back}} end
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
    local is_trader = trader.is_trader(enemy)
    local is_civil = enemy.force.name == config.CIVIL_FORCE
    local name = row.add{type = "label", caption = enemy.name, style = "bold_label"}
    name.style.minimal_width = 110
    row.add{type = "label", caption = fighting and {"nomad-hive.gui-fighting"}
      or is_trader and {"nomad-hive.gui-trader"} or is_civil and {"nomad-hive.gui-civil"} or {"nomad-hive.gui-ready"}}
    local spacer = row.add{type = "empty-widget"}
    spacer.style.horizontally_stretchable = true
    row.add{type = "button", caption = {"nomad-hive.gui-view"}, tags = {nh = "view", platform = enemy.index}}
    if fighting then
      row.add{type = "button", caption = {"nomad-hive.gui-aim"}, tooltip = {"nomad-hive.gui-aim-tooltip"},
        tags = {nh = "aim", platform = enemy.index}}
    end
    if is_trader and not fighting then
      row.add{type = "button", style = "green_button", caption = {"nomad-hive.gui-trade"},
        tags = {nh = "trade", platform = enemy.index}}
      row.add{type = "button", caption = {"nomad-hive.trader-dismiss"}, tooltip = {"nomad-hive.trader-dismiss-tooltip",
        config.TRADER.recall[1], config.TRADER.recall[2]}, tags = {nh = "trader_dismiss"}}
    end
    if not fighting then
      row.add{type = "button", style = "red_button", caption = {"nomad-hive.gui-attack"},
        tooltip = is_trader and {"nomad-hive.gui-attack-trader"} or is_civil and {"nomad-hive.civil-attack-tooltip"} or nil,
        tags = {nh = "attack", platform = enemy.index}}
    end
    local info = fighting and combat.fight_info(platform, enemy)
    if info then gui.fight_box(inner, info) end
  end
end

-- Lage im Gefecht (User, 2026-12-01): Hub des Gegners, Geschütze beider Seiten, Schilde, Abzug, Enterwelle.
function gui.fight_box(parent, info)
  local box = parent.add{type = "flow", direction = "vertical"}
  box.style.left_padding = 8
  box.style.vertical_spacing = 2
  if info.starts_in > 0 then
    box.add{type = "label", caption = {"nomad-hive.gui-fight-starts", info.starts_in}, style = "bold_label"}
  end
  if info.hub then
    local row = box.add{type = "flow", direction = "horizontal"}
    row.style.vertical_align = "center"
    row.add{type = "label", caption = {"nomad-hive.gui-fight-hub"},
      tooltip = {"nomad-hive.gui-fight-hub-tooltip", string.format("%g", info.toughness)}}
    local bar = row.add{type = "progressbar", value = info.hub,
      tooltip = {"nomad-hive.gui-fight-hub-tooltip", string.format("%g", info.toughness)}}
    bar.style.horizontally_stretchable = true
    bar.style.color = (info.hub_shielded or 0) > 0 and {r = 0.3, g = 0.55, b = 1} or {r = 0.9, g = 0.2, b = 0.15}
    if (info.hub_shielded or 0) > 0 then
      box.add{type = "label", caption = {"nomad-hive.gui-fight-hub-shielded", info.hub_shielded}}
    end
  end
  box.add{type = "label", caption = {"nomad-hive.gui-fight-turrets", info.turrets, info.own_turrets, info.lost}}
  if info.shields_up then
    box.add{type = "label", caption = {"nomad-hive.gui-fight-shields", info.shields_up, info.shields_down}}
  end
  if info.withdraw then box.add{type = "label", caption = {"nomad-hive.gui-fight-withdraw", info.withdraw}} end
  if info.boarding and info.starts_in == 0 then
    box.add{type = "label", caption = {"nomad-hive.gui-fight-boarding", info.boarding}}
  end
end

-- Jede Sekunde (aus combat.tick): offenes Kampf-Fenster neu füllen, solange der Hub geöffnet ist
-- (neue Gegner, Kampfbeginn, Schildbalken und Lage erscheinen ohne erneutes Öffnen).
function gui.tick()
  battlebar.tick()
  for _, player in pairs(game.connected_players) do
    if player.gui.relative[NAME] then
      local opened = player.opened
      if player.opened_gui_type == defines.gui_type.entity and opened and opened.valid
        and opened.type == "space-platform-hub" then
        gui.build(player)
      else
        player.gui.relative[NAME].destroy()
      end
    end
  end
end
combat.after_tick = gui.tick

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
  if tags.nh == "gui_expand" or tags.nh == "gui_collapse" then
    storage.nh_combat_open = storage.nh_combat_open or {}
    storage.nh_combat_open[player.index] = tags.nh == "gui_expand"
    gui.build(player)
    return
  end
  if tags.nh == "jump" then
    local own = player and player.surface.platform
    if own then travel.start(own, tags.to) end
    if player then gui.build(player) end
    return
  end
  if tags.nh == "bb_fire" or tags.nh == "bb_all" or tags.nh == "bb_view" or tags.nh == "bb_lanes"
    or tags.nh == "bb_over" or tags.nh == "bb_tpl" or tags.nh == "bb_clear" or tags.nh == "bb_alt" or tags.nh == "bb_grp" then
    if player then
      battlebar.on_click(event, player)
      if tags.nh == "bb_tpl" then gui.build(player) end
    end
    return
  end
  if tags.nh == "trade" or tags.nh == "trader_buy" or tags.nh == "trader_close" or tags.nh == "trader_dismiss"
    or tags.nh == "trader_intel" then
    if player then trader.on_click(event, player) end
    return
  end
  if tags.nh == "sat_control" then
    if player then sats.take_control(player, tags.location) end
    return
  end
  local enemy = platform_by_index(tags.platform)
  if not (player and enemy) then return end
  -- „Zielen“ = alle Waffen wählen und Feuer-Werkzeug (Gefechtsleiste); ohne Kampf wie bisher Markier-Werkzeug.
  if tags.nh == "aim" and battlebar.select_against(player, enemy) then return end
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
