-- Fahrzeug-Icons, die sich nicht umfärben lassen (QoL 2026-12-06): Bobs Panzer MK2/MK3 sind lila/grün, der
-- Laserpanzer türkis. Factorio-Tint multipliziert nur, eigene (blau) und Hive-Versionen (rot) sahen fast gleich
-- aus. Stattdessen das Grundspiel-Panzer-Icon in der Farbe der Seite mit Kennzeichen unten rechts.
local M = {}

local TANK = "__base__/graphics/icons/tank.png"
local BADGE = {
  ["bob-tank-2"] = "__base__/graphics/icons/signal/signal_2.png",
  ["bob-tank-3"] = "__base__/graphics/icons/signal/signal_3.png",
  ["vehicle-laser-tank"] = "__base__/graphics/icons/laser-turret.png",
}

-- Icons für Fahrzeug `car_name` in Farbe `tint`, nil = Original umfärben wie bisher
function M.for_car(car_name, tint)
  local badge = BADGE[car_name]
  if not badge then return nil end
  return {
    {icon = TANK, icon_size = 64, tint = tint},
    {icon = badge, icon_size = 64, scale = 0.25, shift = {8, 8}, floating = true},
  }
end

return M
