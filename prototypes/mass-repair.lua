-- Sammel-Reparatur (User 2026-12-06: „Upgrade, mit dem mehrere Gegenstände auf dem Schiff gleichzeitig durch
-- Reparaturpacks repariert werden“). Wirkung im Skript (scripts/mass-repair.lua): je Stufe mehr Gebäude zugleich.
local T = require("prototypes.tech-icons")
local ICON = "__base__/graphics/technology/repair-pack.png"
local PACKS = {
  {{"automation-science-pack", 1}, {"logistic-science-pack", 1}},
  {{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1}},
  {{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1},
    {"space-science-pack", 1}},
}
local COUNT = {3, 6, 12}
for level = 1, 3 do
  data:extend{{
    type = "technology", name = "nh-mass-repair-" .. level,
    icons = T.with(T.big(ICON), "count"),
    effects = {{type = "nothing", effect_description = {"nomad-hive.effect-mass-repair", tostring(COUNT[level])}}},
    prerequisites = level == 1 and {"space-platform"} or {"nh-mass-repair-" .. (level - 1)},
    unit = {count = ({200, 500, 1000})[level], ingredients = PACKS[level], time = 30},
  }}
end
