-- Knopf „Beute in den Hub“ am geöffneten Hive-Tresor (User, 2026-12-04). Eigene Leiste unter dem Kisten-Fenster,
-- nur für nh-hive-vault. Die Leiste wird beim Öffnen gebaut; der Knopf merkt sich den Tresor nicht – beim Klick
-- zählt player.opened.

local missions = require("scripts.missions")
local config = require("scripts.config")

local vg = {}

local NAME = "nh_vault_panel"
local VERSION = 1

function vg.on_opened(event)
  local player = game.get_player(event.player_index)
  local e = event.entity
  if not (player and e and e.valid and e.name == "nh-hive-vault") then return end
  local panel = player.gui.relative[NAME]
  if panel and not (panel.tags and panel.tags.v == VERSION) then panel.destroy() panel = nil end
  if not panel then
    panel = player.gui.relative.add{type = "frame", name = NAME, direction = "horizontal", tags = {v = VERSION},
      anchor = {gui = defines.relative_gui_type.container_gui, position = defines.relative_gui_position.bottom,
        names = {"nh-hive-vault"}}}
    panel.add{type = "button", name = "send", caption = {config.loot_key("nomad-hive.vault-send")},
      tooltip = {config.loot_key("nomad-hive.vault-send-tooltip")}, style = "green_button", tags = {nh = "vault_gui_send"}}
  end
end

function vg.on_click(event)
  local el = event.element
  if not (el and el.valid and el.tags and el.tags.nh == "vault_gui_send") then return false end
  local player = game.get_player(event.player_index)
  local v = player and player.opened
  if v and v.object_name == "LuaEntity" and v.valid and v.name == "nh-hive-vault" then
    missions.vault_send(player, v)
  end
  return true
end

return vg
