-- „Landen“-Knopf am Hub (User, 2026-12-01: „neben Step out onto the deck / Emergency landing sollte noch Landen
-- von Thud stehen“). Thud zeigt unter dem Hub-Fenster nur Aussteigen und Notlandung; die weiche Landung gibt es dort
-- nur im Fenster eines Trägheitsdämpfers. Diese eigene kleine Leiste (gleicher Anker: unten am Hub-Fenster) ruft
-- Thuds Schnittstelle remote.call("thud", "soft_land", platform) auf – gleiche Bedingungen wie Thuds Knopf
-- „Land“: Planet darunter, Landeplatz gewählt, Dämpfer genug geladen.
local land = {}

local NAME = "nh_thud_land"
local BUTTON = "nh_thud_soft_land"
-- „Abheben“ im Fenster des gelandeten Hubs (User: „ein Startbutton im Hub für Thud wäre auch cool“):
-- remote thud.take_off(landed_hub) – was nicht ins All kann, bleibt unten, deshalb zweimal klicken.
local UP_NAME = "nh_thud_takeoff"
local UP_BUTTON = "nh_thud_take_off"
local CONFIRM_TICKS = 300

local function thud() return remote.interfaces["thud"] and remote.interfaces["thud"].soft_land end

local function gj(j) return string.format("%.2f", j / 1e9) end

-- Knopf-Zustand: enabled, tooltip.
local function state(platform)
  if not (platform and platform.valid and platform.space_location) then
    return false, {"nomad-hive.thud-land-no-planet"}
  end
  if not (game.planets[platform.space_location.name]) then return false, {"nomad-hive.thud-land-no-planet"} end
  local ok, site = pcall(remote.call, "thud", "get_landing_site", platform)
  if not (ok and site) then return false, {"nomad-hive.thud-land-no-site"} end
  local ok2, bank, need = pcall(remote.call, "thud", "get_charge", platform)
  if ok2 and need and need > 0 and (bank or 0) < need then
    return false, {"nomad-hive.thud-land-charging", gj(bank or 0), gj(need)}
  end
  return true, {"nomad-hive.thud-land-tooltip", math.floor(site.x), math.floor(site.y)}
end

local function hub_open(player)
  local opened = player.opened
  return opened and player.opened_gui_type == defines.gui_type.entity and opened.object_name == "LuaEntity"
    and opened.valid and opened.type == "space-platform-hub" and opened or nil
end

local function is_landed_hub(name)
  local d = prototypes.mod_data["thud-landed-hubs"]
  return d and d.data and d.data[name] ~= nil or name == "thud-landed-hub"
end

local function landed_open(player)
  local opened = player.opened
  return opened and player.opened_gui_type == defines.gui_type.entity and opened.object_name == "LuaEntity"
    and opened.valid and opened.type == "cargo-landing-pad" and is_landed_hub(opened.name) and opened or nil
end

local function confirming(player)
  storage.nh_takeoff_confirm = storage.nh_takeoff_confirm or {}
  local t = storage.nh_takeoff_confirm[player.index]
  return t and game.tick < t
end

-- Knopf „Abheben“: enabled, tooltip.
local function up_state(landed)
  local ok, rising = pcall(remote.call, "thud", "is_taking_off", landed)
  if ok and rising then return false, {"nomad-hive.thud-up-rising"} end
  local ok2, bank, need = pcall(remote.call, "thud", "get_charge", landed)
  if ok2 and need and need > 0 and (bank or 0) < need then
    return false, {"nomad-hive.thud-land-charging", gj(bank or 0), gj(need)}
  end
  return true, {"nomad-hive.thud-up-tooltip"}
end

local function refresh_up(player)
  local panel = player.gui.relative[UP_NAME]
  local landed = landed_open(player)
  if not landed then
    if panel and panel.valid then panel.visible = false end  -- gleicher Anker wie normale Landeplätze
    return
  end
  if not (panel and panel.valid) then
    panel = player.gui.relative.add{type = "flow", name = UP_NAME, direction = "horizontal",
      anchor = {gui = defines.relative_gui_type.cargo_landing_pad_gui, position = defines.relative_gui_position.bottom}}
    panel.style.horizontally_stretchable = true
    local pusher = panel.add{type = "empty-widget"}
    pusher.style.horizontally_stretchable = true
    local frame = panel.add{type = "frame", name = "frame"}
    frame.add{type = "button", name = UP_BUTTON, caption = {"nomad-hive.thud-up"}, style = "green_button"}
  end
  panel.visible = true
  local button = panel.frame and panel.frame[UP_BUTTON]
  if button then
    local sure = confirming(player)
    button.enabled, button.tooltip = up_state(landed)
    button.caption = sure and {"nomad-hive.thud-up-sure"} or {"nomad-hive.thud-up"}
    button.style = sure and "red_button" or "green_button"
  end
end

function land.refresh(player, hub)
  if not thud() then return end
  refresh_up(player)
  hub = hub or hub_open(player)
  if not hub then return end
  local panel = player.gui.relative[NAME]
  if not (panel and panel.valid) then
    panel = player.gui.relative.add{type = "flow", name = NAME, direction = "horizontal",
      anchor = {gui = defines.relative_gui_type.space_platform_hub_gui, position = defines.relative_gui_position.bottom}}
    panel.style.horizontally_stretchable = true
    local pusher = panel.add{type = "empty-widget"}
    pusher.style.horizontally_stretchable = true
    local frame = panel.add{type = "frame", name = "frame"}
    frame.add{type = "button", name = BUTTON, caption = {"nomad-hive.thud-land"}, style = "green_button"}
  end
  local button = panel.frame and panel.frame[BUTTON]
  if button then button.enabled, button.tooltip = state(hub.surface.platform) end
end

-- Jede Sekunde für Spieler mit offenem Hub-Fenster (Laden der Dämpfer).
function land.tick()
  for _, player in pairs(game.connected_players) do
    local hub = hub_open(player)
    if hub then land.refresh(player, hub) elseif landed_open(player) then refresh_up(player) end
  end
end

function land.on_click(event)
  local el = event.element
  if el and el.valid and el.name == UP_BUTTON then
    local player = game.get_player(event.player_index)
    local landed = player and landed_open(player)
    if landed then
      if not confirming(player) then
        storage.nh_takeoff_confirm[player.index] = game.tick + CONFIRM_TICKS
      else
        storage.nh_takeoff_confirm[player.index] = nil
        local ok, started, lines = pcall(remote.call, "thud", "take_off", landed)
        if not ok then
          player.print({"nomad-hive.thud-up-failed", tostring(started)})
        elseif not started then
          for _, line in pairs(lines or {}) do player.print(line) end
        else
          player.opened = nil
          return true
        end
      end
      refresh_up(player)
    end
    return true
  end
  if not (el and el.valid and el.name == BUTTON) then return false end
  local player = game.get_player(event.player_index)
  local hub = player and hub_open(player)
  local platform = hub and hub.surface.platform
  if platform then
    local ok, started, lines = pcall(remote.call, "thud", "soft_land", platform)
    if not ok then
      player.print({"nomad-hive.thud-land-failed", tostring(started)})
    elseif not started then
      for _, line in pairs(lines or {}) do player.print(line) end
    else
      player.opened = nil  -- wie bei Thud: Fenster zu, die Landung läuft
    end
  end
  if player and player.valid and hub_open(player) then land.refresh(player) end
  return true
end

return land
