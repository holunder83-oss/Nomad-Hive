-- Klare Forschungs-Icons (Wunsch des Users: „klare Bilder und Beschriftung“ für alle Forschungen).
-- tech_icons.big(path)              – großes Forschungsbild (256 px)
-- tech_icons.item(path)             – Item-Icon (64 px) füllt das ganze Forschungsbild
-- tech_icons.with(icons, constant)  – Factorio-Upgrade-Symbol unten rechts (range, speed, capacity, …)

local M = {}

function M.big(path, tint)
  return {{icon = path, icon_size = 256, tint = tint}}
end

function M.item(path, tint)
  return {{icon = path, icon_size = 64, scale = 2, tint = tint}}
end

function M.with(icons, constant)
  local out = table.deepcopy(icons)
  out[#out + 1] = {icon = "__core__/graphics/icons/technology/constants/constant-" .. constant .. ".png",
    icon_size = 128, scale = 0.5, shift = {50, 50}, floating = true}
  return out
end

return M
