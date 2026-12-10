-- ERM (Enemy Race Manager): seine interplanetaren Überfälle bringen die Rassen auf die Planeten der Spieler und bauen
-- dort Basen. User, 2026-12-04: „Fraktionen auf der Hauptkarte ist too much, lieber Invasionen von jeder Fraktion“ –
-- das übernimmt Nomad Hive (Fraktions-Überfälle, scripts/invasions.lua + erm-missions.lua). Daher fest aus.
local raids = data.raw["bool-setting"] and data.raw["bool-setting"]["enemyracemanager-interplanetary-raids"]
if raids then
  raids.default_value = false
  raids.forced_value = false
  raids.hidden = true
end

-- Nomad: Planeten-Regel B „all“ (auf Planeten alles erlaubt) als Standard mit Nomad Hive (User 2026-12-10).
-- Nur der Standardwert; wer die Einstellung selbst gewählt hat, behält seine Wahl.
local rules = data.raw["string-setting"] and data.raw["string-setting"]["ncs-rules-variant"]
if rules then rules.default_value = "all" end
