-- „Landen“-Knopf am Hub (User, 2026-12-01: „neben Step out onto the deck / Emergency landing sollte noch Landen
-- von Thud stehen“). Thud zeigt unter dem Hub-Fenster nur Aussteigen und Notlandung; die weiche Landung gibt es dort
-- nur im Fenster eines Trägheitsdämpfers. Diese eigene kleine Leiste (gleicher Anker: unten am Hub-Fenster) ruft
-- Thuds Schnittstelle remote.call("thud", "soft_land", platform) auf – gleiche Bedingungen wie Thuds Knopf
-- „Land“: Planet darunter, Landeplatz gewählt, Dämpfer genug geladen.
local land = {}

local NAME = "nh_thud_land"
local BUTTON = "nh_thud_soft_land"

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

function land.refresh(player, hub)
  if not thud() then return end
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
    if hub then land.refresh(player, hub) end
  end
end

function land.on_click(event)
  local el = event.element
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
