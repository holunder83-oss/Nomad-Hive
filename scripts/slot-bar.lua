-- Leiste auf den Plätzen (User, 2026-12-03: „sobald man auf einem nummerierten Planeten landet, bekommt man das Feld
-- ‚Mission abbrechen‘ oder, wenn man die Basis besiegt hat, ‚Planetenoberfläche löschen‘“). Oben am Bildschirm,
-- solange der Spieler körperlich auf einem Platz (nh-hive-<planet>-<n>) ist. Abbrechen will zwei Klicks (5 s).

local config = require("scripts.config")
local sites = require("scripts.hive-sites")
local missions = require("scripts.missions")

local bar = {}
local NAME = "nh_slot_bar"
local CONFIRM = 5 * 60

local function confirm()
  storage.nh_slot_confirm = storage.nh_slot_confirm or {}
  return storage.nh_slot_confirm
end

-- Platz, auf dem der Spieler steht (nur nummerierte Plätze, keine Mütter).
local function slot_of(player)
  local surface = player.physical_surface
  local planet = surface and surface.valid and surface.planet
  local parent = planet and sites.parent_of(planet.name)
  if parent and parent:match("%-%d+$") then return parent end
end

local function build(player, parent)
  local site = sites.get(parent)
  local frame = player.gui.top.add{type = "frame", name = NAME, direction = "horizontal"}
  frame.style.vertical_align = "center"
  local flow = frame.add{type = "flow", direction = "vertical"}
  flow.style.vertical_spacing = 0
  local loc = config.loc_name(sites.location(parent))
  local title = site and site.mission and missions.title(site) or {"nomad-hive.slot-bar-empty"}
  flow.add{type = "label", caption = {"", "[img=item/nh-hive-data] ", title}, style = "caption_label"}
  local m = site and site.mission
  local line
  if sites.finished(site) then
    line = m and m.aborted and {"nomad-hive.slot-bar-aborted", loc} or {"nomad-hive.slot-bar-won", loc}
  elseif m then
    local count = #missions.TYPES[m.type]
    line = {"nomad-hive.slot-bar-phase", loc, math.min(m.phase, count), count}
    if site.chain then line = {"", line, "  ·  ", {"nomad-hive.slot-bar-chain", site.chain.leg, site.chain.legs}} end
  else
    line = loc
  end
  flow.add{type = "label", caption = line}
  local fill = frame.add{type = "empty-widget"}
  fill.style.width = 16
  if site and sites.finished(site) then
    if not site.wiped then
      frame.add{type = "button", caption = site.wipe and {"nomad-hive.slot-bar-wipe-pending"} or {"nomad-hive.slot-bar-wipe"},
        tooltip = {"nomad-hive.slot-bar-wipe-tooltip"}, enabled = not site.wipe, style = "red_button",
        tags = {nh = "slot_wipe", parent = parent}}
    end
  elseif site and m and site.role == "mission" then
    local sure = (confirm()[player.index] or 0) > game.tick
    frame.add{type = "button", caption = sure and {"nomad-hive.slot-bar-abort-sure"} or {"nomad-hive.slot-bar-abort"},
      tooltip = {"nomad-hive.slot-bar-abort-tooltip"}, style = "red_button",
      tags = {nh = "slot_abort", parent = parent}}
  elseif site and m then
    frame.add{type = "label", caption = {"nomad-hive.slot-bar-colony"}}
  end
end

-- Signatur: neu bauen nur, wenn sich etwas geändert hat (kein Flackern).
local function signature(player, parent)
  local site = sites.get(parent)
  local m = site and site.mission
  return table.concat({parent, tostring(m and m.phase), tostring(sites.finished(site)), tostring(site and site.wipe),
    tostring(site and site.wiped), tostring((confirm()[player.index] or 0) > game.tick)}, "|")
end

function bar.tick()
  storage.nh_slot_sig = storage.nh_slot_sig or {}
  for _, player in pairs(game.connected_players) do
    local parent = slot_of(player)
    local old = player.gui.top[NAME]
    if not parent then
      if old then old.destroy() end
      storage.nh_slot_sig[player.index] = nil
    else
      local sig = signature(player, parent)
      if not old or storage.nh_slot_sig[player.index] ~= sig then
        if old then old.destroy() end
        build(player, parent)
        storage.nh_slot_sig[player.index] = sig
      end
    end
  end
end

-- Auch aus dem Missions-Fenster (gleiche Tags). Gibt true zurück, wenn der Klick hierher gehörte.
function bar.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  if not (tags and (tags.nh == "slot_abort" or tags.nh == "slot_wipe")) then return false end
  local player = game.get_player(event.player_index)
  if not player then return true end
  local parent = tags.parent
  if tags.nh == "slot_abort" then
    if (confirm()[player.index] or 0) > game.tick then
      confirm()[player.index] = nil
      local r = sites.abort(parent, player.force)
      if r ~= "ok" then player.print({"nomad-hive.slot-abort-fail-" .. r}) end
    else
      confirm()[player.index] = game.tick + CONFIRM
      player.print({"nomad-hive.slot-abort-confirm"})
    end
  else
    sites.wipe(parent, player.force)
  end
  bar.tick()
  return true
end

return bar
