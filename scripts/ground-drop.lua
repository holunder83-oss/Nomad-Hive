-- Bodenabwurf aus dem Orbit (User 2026-12-06: „Kapseln auf den Boden“). Steht das Schiff über einem Planeten, öffnet
-- der Hub-Knopf die Ansicht des Planeten mit einer kleinen Leiste: Kapsel-Vorlage wählen (Kapsel-Fenster, wie beim
-- Entern) oder „Alle“, dann die Landestelle anklicken (Werkzeug nh-board-tool). Erlaubt überall, wo die Force kartiert
-- hat (auch mitten in Hive-Basen). Eine Kapsel je bereiter Abwurfstation, danach Nachladen (scripts/pod-stations.lua).
-- Die gelandete Kapsel bleibt stehen (nh-ground-pod); die Truppen werden normale Bodentruppen (Truppen-Leiste).
-- storage.nh_ground_ui[Spieler] = {platform, pod (id oder "all")}

local config = require("scripts.config")
local allies = require("scripts.allies")
local podwin = require("scripts.pod-window")
local podst = require("scripts.pod-stations")

local gd = {}
local NAME = "nh_ground_drop"
gd.TOOL = podwin.TOOL

local function ui()
  storage.nh_ground_ui = storage.nh_ground_ui or {}
  return storage.nh_ground_ui
end

-- Planeten-Oberfläche unter dem Schiff (nil: unterwegs, kein Planet oder Oberfläche noch nicht erzeugt)
function gd.planet_of(platform)
  local loc = platform and platform.valid and platform.space_location
  if not loc or loc.type ~= "planet" then return nil end
  local surface = game.surfaces[loc.name]
  return surface and surface.valid and surface or nil
end

-- Hub-Knopf (scripts/gui.lua über battle-bar.add_tpl_button): nur über einem Planeten, mit Station und Besatzung
function gd.add_button(parent, player, platform)
  local surface = gd.planet_of(platform)
  if not surface then return end
  if #podst.list(platform) == 0 or allies.board_ready(platform) == 0 then return end
  parent.add{type = "sprite-button", sprite = "entity/nh-ground-pod", style = "tool_button",
    tooltip = {"nomad-hive.gd-button-tooltip", config.loc_name(surface.name)},
    tags = {nh = "gd_open", platform = platform.index}}
end

local function status_text(own)
  local ready, all, wait = podst.status(own)
  if all == 0 then return {"nomad-hive.pw-no-station-short"} end
  if wait then return {"nomad-hive.pw-left-wait", 0, all, wait} end
  return {"nomad-hive.pw-left", #ready, all}
end

local function build(player, own)
  local old = player.gui.screen[NAME]
  local loc = old and old.location
  if old then old.destroy() end
  local st = ui()[player.index]
  local frame = player.gui.screen.add{type = "frame", name = NAME, direction = "vertical"}
  frame.style.padding = 4
  if loc then frame.location = loc
  else
    local res, scale = player.display_resolution, player.display_scale
    frame.location = {x = math.floor(res.width / 2 - 200 * scale), y = math.floor(56 * scale)}
  end
  local head = frame.add{type = "flow", direction = "horizontal"}
  head.style.vertical_align = "center"
  head.style.horizontal_spacing = 6
  head.add{type = "sprite", sprite = "entity/nh-ground-pod"}
  head.add{type = "label", style = "caption_label",
    caption = {"nomad-hive.gd-title", own.name, config.loc_name(own.space_location.name)}}
  head.add{type = "label", name = "nh_status", caption = status_text(own)}
  local push = head.add{type = "empty-widget"}
  push.style.horizontally_stretchable = true
  push.style.minimal_width = 8
  head.add{type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
    tooltip = {"nomad-hive.gd-close"}, tags = {nh = "gd_close"}}
  local row = frame.add{type = "flow", name = "nh_row", direction = "horizontal"}
  row.style.horizontal_spacing = 4
  for _, e in pairs(podwin.pods(own.index)) do
    row.add{type = "button", caption = {"", e.label, " (", podwin.size(e), ")"}, toggled = st.pod == e.id,
      tooltip = {"nomad-hive.pw-pod-tooltip", e.label, podwin.size(e)}, tags = {nh = "gd_pod", pod = e.id}}
  end
  row.add{type = "button", name = "nh_all", caption = {"nomad-hive.gd-all", allies.board_ready(own)}, toggled = st.pod == "all",
    tooltip = {"nomad-hive.gd-all-tooltip"}, tags = {nh = "gd_pod", pod = "all"}}
  frame.add{type = "label", caption = {"nomad-hive.gd-hint"}}.style.font_color = {r = 0.75, g = 0.75, b = 0.75}
end

local function close(player)
  local f = player.gui.screen[NAME]
  if f then f.destroy() end
  ui()[player.index] = nil
  local cs = player.cursor_stack
  if cs and cs.valid_for_read and cs.name == gd.TOOL then player.clear_cursor() end
end

local function pick(player, id)
  local st = ui()[player.index]
  if not st then return end
  st.pod = id
  local own = player.force.platforms[st.platform]
  if not (own and own.valid) then return close(player) end
  if player.clear_cursor() then player.cursor_stack.set_stack{name = gd.TOOL} end
  build(player, own)
end

-- Knopf am Hub: Planetenansicht öffnen
function gd.open(player, own)
  local surface = gd.planet_of(own)
  if not surface then return end
  ui()[player.index] = {platform = own.index, pod = nil}
  local pos = player.force.get_spawn_position(surface)
  local ch = player.character
  if ch and ch.valid and ch.surface == surface then pos = ch.position end
  player.set_controller{type = defines.controllers.remote, surface = surface, position = pos}
  local list = podwin.pods(own.index)
  pick(player, #list > 0 and list[1].id or "all")
end

function gd.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and tags.nh) then return false end
  local player = game.get_player(event.player_index)
  if not player then return false end
  if tags.nh == "gd_open" then
    local own = player.force.platforms[tags.platform]
    if own and own.valid then gd.open(player, own) end
    return true
  elseif tags.nh == "gd_close" then
    close(player)
    return true
  elseif tags.nh == "gd_pod" then
    pick(player, tags.pod)
    return true
  end
  return false
end

local function say(player, text, color)
  player.create_local_flying_text{text = text, create_at_cursor = true, color = color or {r = 1, g = 0.6, b = 0.3},
    time_to_live = 150}
end

-- Klick mit dem Kapsel-Werkzeug auf einem Planeten (control.lua vor der Gefechtsleiste). true = erledigt.
function gd.on_selected(event)
  if event.item ~= gd.TOOL or event.surface.platform then return false end
  local player = game.get_player(event.player_index)
  if not player then return true end
  local st = ui()[player.index]
  local own = st and player.force.platforms[st.platform]
  if not (own and own.valid) then
    say(player, {"nomad-hive.gd-no-ship"})
    return true
  end
  local surface = event.surface
  if gd.planet_of(own) ~= surface then
    say(player, {"nomad-hive.gd-not-here", config.loc_name(surface.name)})
    return true
  end
  local a = event.area
  local at = {x = (a.left_top.x + a.right_bottom.x) / 2, y = (a.left_top.y + a.right_bottom.y) / 2}
  if not player.force.is_chunk_charted(surface, {math.floor(at.x / 32), math.floor(at.y / 32)}) then
    say(player, {"nomad-hive.gd-uncharted"})
    return true
  end
  if allies.pods_left(own) == 0 then
    local ready, all, wait = podst.status(own)
    say(player, all == 0 and {"nomad-hive.pw-no-station"} or {"nomad-hive.pw-station-wait", wait or 0})
    return true
  end
  local opts = {ground = surface, at = at}
  local label
  if st.pod == "all" then
    opts.all = true
    label = {"nomad-hive.gd-all-short"}
  else
    local pod = podwin.pod(own.index, st.pod)
    if not pod then
      say(player, {"nomad-hive.pw-pick"})
      return true
    end
    opts.counts = pod.counts
    label = pod.label
  end
  local n, used, why = allies.board(own, nil, opts)
  if n > 0 then
    say(player, {"nomad-hive.gd-launched", label, n, used}, {r = 0.4, g = 0.9, b = 1})
    config.tell(player.force, {"nomad-hive.gd-launched-chat", n, own.name,
      string.format("[gps=%d,%d,%s]", at.x, at.y, surface.name)})
  else
    say(player, why == "limit" and {"nomad-hive.gd-limit", config.troop_limit()} or {"nomad-hive.bar-board-none"})
  end
  build(player, own)
  return true
end

-- Jede Sekunde: Stand anzeigen; Schiff weg vom Planeten → Leiste zu
function gd.tick()
  local list = storage.nh_ground_ui
  if not list then return end
  for index, st in pairs(list) do
    local player = game.get_player(index)
    local own = player and player.connected and player.force.platforms[st.platform]
    local frame = player and player.gui.screen[NAME]
    if not (own and own.valid and gd.planet_of(own) and frame) then
      if player then close(player) else list[index] = nil end
    else
      local head = frame.children[1]
      if head.nh_status then head.nh_status.caption = status_text(own) end
      local all = frame.nh_row and frame.nh_row.nh_all
      if all then all.caption = {"nomad-hive.gd-all", allies.board_ready(own)} end
    end
  end
  -- Einträge zerstörter Bodenkapseln aufräumen
  for id, p in pairs(storage.nh_ground_pods or {}) do
    if not p.entity.valid then storage.nh_ground_pods[id] = nil end
  end
end

return gd
