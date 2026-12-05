-- ERM-Knöpfe in der Verknüpfungsleiste rechts neben der Hotbar (User, 2026-12-05: „sind bei default an, schalte
-- diese aus“): standardmäßig ausgeblendet, je Spieler einschaltbar (Einstellung nh-erm-shortcuts).
local M = {}

local NAMES = {"erm-detail-window-toggle", "erm-air-raid-radar-overlay", "erm-army-window-toggle",
  "select-units-shortcut", "select-deployers-shortcut"}

function M.apply(player)
  if not (player and player.valid) then return end
  local s = settings.get_player_settings(player)["nh-erm-shortcuts"]
  local on = s and s.value or false
  for _, name in pairs(NAMES) do
    if prototypes.shortcut[name] then pcall(player.set_shortcut_available, name, on) end
  end
end

function M.apply_all()
  for _, p in pairs(game.players) do M.apply(p) end
end

function M.on_player(event) M.apply(game.get_player(event.player_index)) end

function M.on_setting(event)
  if event.setting == "nh-erm-shortcuts" and event.player_index then M.apply(game.get_player(event.player_index)) end
end

return M
