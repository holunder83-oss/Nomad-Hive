-- ERM-Knöpfe in der Verknüpfungsleiste. Erst (2026-12-05) per set_shortcut_available gesperrt – Fehler: der User
-- meinte nur den Sichtbarkeits-Haken in der Leisten-Auswahl („nicht, dass sie gar nicht mehr brauchbar sind“, 2026-12-06).
-- Den Haken können Mods nicht setzen (keine Schnittstelle), also bleiben die Knöpfe benutzbar; ausblenden macht der
-- Spieler über den Haken. Hier wird nur die alte Sperre in bestehenden Spielständen wieder aufgehoben.
local M = {}

local NAMES = {"erm-detail-window-toggle", "erm-air-raid-radar-overlay", "erm-army-window-toggle",
  "select-units-shortcut", "select-deployers-shortcut"}

function M.apply(player)
  if not (player and player.valid) then return end
  for _, name in pairs(NAMES) do
    if prototypes.shortcut[name] then pcall(player.set_shortcut_available, name, true) end
  end
end

function M.apply_all()
  for _, p in pairs(game.players) do M.apply(p) end
end

function M.on_player(event) M.apply(game.get_player(event.player_index)) end

function M.on_setting() end

return M
