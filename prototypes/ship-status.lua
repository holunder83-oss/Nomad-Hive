-- Schiffsstatus-Sender (User, 2026-12-05: „Logik-Check, ob man gelandet oder im All ist mit Thud – cool für
-- Einstellungen übers Logiknetz“). Ein Konstant-Kombinator, den scripts/ship-status.lua jede Sekunde füllt.
local base = data.raw["constant-combinator"]["constant-combinator"]
local e = table.deepcopy(base)
e.name = "nh-ship-status"
e.minable = {mining_time = 0.1, result = "nh-ship-status"}
local tint = {r = 0.55, g = 0.9, b = 1}
local icons = {
  {icon = "__base__/graphics/icons/constant-combinator.png", icon_size = 64, tint = tint},
  {icon = "__base__/graphics/icons/signal/signal-map-marker.png", icon_size = 64, scale = 0.25, shift = {-8, -8}},
  {icon = "__base__/graphics/icons/signal/signal-star.png", icon_size = 64, scale = 0.25, shift = {8, -8}},
}
e.icons = icons
e.icon = nil
-- Bild tönen (Kombinator in Hellblau)
local function tint_layers(p)
  if type(p) ~= "table" then return end
  if p.filename or p.filenames then p.tint = tint end
  for _, v in pairs(p) do if type(v) == "table" then tint_layers(v) end end
end
tint_layers(e.sprites)
e.fast_replaceable_group = nil
e.next_upgrade = nil

local item = table.deepcopy(data.raw.item["constant-combinator"])
item.name = "nh-ship-status"
item.icons = icons
item.icon = nil
item.place_result = "nh-ship-status"
item.order = (item.order or "c") .. "-z[nh-ship-status]"

data:extend{e, item, {
  type = "recipe", name = "nh-ship-status", enabled = false, energy_required = 1,
  ingredients = {{type = "item", name = "constant-combinator", amount = 1},
    {type = "item", name = "electronic-circuit", amount = 5}},
  results = {{type = "item", name = "nh-ship-status", amount = 1}}
}}
local t = data.raw.technology["circuit-network"]
if t then
  t.effects = t.effects or {}
  t.effects[#t.effects + 1] = {type = "unlock-recipe", recipe = "nh-ship-status"}
end
