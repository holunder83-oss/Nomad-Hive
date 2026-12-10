-- Bergungsdrohnen (User 2026-12-10: „Bergen soll einen Upgradetree bekommen, am Anfang 1 Drohne, bis zu 5, eher teure
-- Upgrades“). Wirkung im Skript (scripts/wrecks.lua wrecks.drones): 1 + Stufe Drohnen zerlegen ein Wrack gleichzeitig.
local T = require("prototypes.tech-icons")
local ICON = "__base__/graphics/technology/construction-robotics.png"
local BASE = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1},
  {"space-science-pack", 1}}
local function packs(extra)
  local out = {}
  for _, p in ipairs(BASE) do out[#out + 1] = p end
  for _, name in ipairs(extra) do out[#out + 1] = {name, 1} end
  return out
end
local LEVELS = {
  {count = 750, extra = {}, pre = {"space-science-pack"}},
  {count = 1500, extra = {"metallurgic-science-pack", "electromagnetic-science-pack"},
    pre = {"metallurgic-science-pack", "electromagnetic-science-pack"}},
  {count = 2500, extra = {"metallurgic-science-pack", "electromagnetic-science-pack", "agricultural-science-pack",
    "nh-hive-science-pack"}, pre = {"agricultural-science-pack"}},
  {count = 4000, extra = {"metallurgic-science-pack", "electromagnetic-science-pack", "agricultural-science-pack",
    "cryogenic-science-pack", "nh-hive-science-pack"}, pre = {"cryogenic-science-pack"}},
}
for level, L in ipairs(LEVELS) do
  local pre = {}
  for _, p in ipairs(L.pre) do if data.raw.technology[p] then pre[#pre + 1] = p end end
  if level > 1 then pre[#pre + 1] = "nh-salvage-drones-" .. (level - 1) end
  data:extend{{
    type = "technology", name = "nh-salvage-drones-" .. level,
    icons = T.with(T.big(ICON), "count"),
    effects = {{type = "nothing", effect_description = {"nomad-hive.effect-salvage-drones", tostring(level + 1)}}},
    prerequisites = pre,
    unit = {count = L.count, ingredients = packs(L.extra), time = 60},
  }}
end
