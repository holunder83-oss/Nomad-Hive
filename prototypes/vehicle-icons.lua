-- Fahrzeug-Icons, die sich nicht umfärben lassen (QoL 2026-12-06): Bobs Panzer MK2/MK3 sind lila/grün, der
-- Laserpanzer türkis. Factorio-Tint multipliziert nur, eigene (blau) und Hive-Versionen (rot) sahen fast gleich
-- aus. Stattdessen das Grundspiel-Panzer-Icon in der Farbe der Seite mit Kennzeichen unten rechts.
-- QoL 2026-12-11: Flammenpanzer/Flammenwalze (AAI) sind rot → eigene sahen wie Hive aus. Grundspiel-Panzer bzw.
-- -Auto mit Flammenwerfer-Kennzeichen. Jets (Mod „Aircraft“, MIT-Lizenz, Nicholas Gower) sind rot → eigene Version
-- im Farbton gedreht (tools/gfx/hue_icon.py, 215°), graphics/icons/ally-jet*.png.
local M = {}

local TANK = "__base__/graphics/icons/tank.png"
local CAR = "__base__/graphics/icons/car.png"
local FLAME = "__base__/graphics/icons/signal/signal-fire.png"
local BADGE = {
  ["bob-tank-2"] = {TANK, "__base__/graphics/icons/signal/signal_2.png"},
  ["bob-tank-3"] = {TANK, "__base__/graphics/icons/signal/signal_3.png"},
  ["vehicle-laser-tank"] = {TANK, "__base__/graphics/icons/laser-turret.png"},
  ["vehicle-flame-tank"] = {TANK, FLAME},
  ["vehicle-flame-tumbler"] = {CAR, FLAME},
}
-- fertig blau gefärbte Icons für eigene Truppen
local OWN = {
  ["jet"] = "__nomad-hive__/graphics/icons/ally-jet.png",
  ["jet-carbon-fiber"] = "__nomad-hive__/graphics/icons/ally-jet-carbon-fiber.png",
}

-- Icons für Fahrzeug `car_name` in Farbe `tint`, nil = Original umfärben wie bisher
function M.for_car(car_name, tint)
  local own = tint and (tint.b or 0) > (tint.r or 0)
  if own and OWN[car_name] then return {{icon = OWN[car_name], icon_size = 64}} end
  local badge = BADGE[car_name]
  if not badge then return nil end
  return {
    {icon = badge[1], icon_size = 64, tint = tint},
    {icon = badge[2], icon_size = 64, scale = 0.25, shift = {8, 8}, floating = true},
  }
end

return M
