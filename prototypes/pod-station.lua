-- Kapsel-Abwurfstation (User 2026-12-06: „wie ein Frachtraum, muss auch am Hub hängen; mit jeder Forschung eine mehr
-- bauen; dunkler als die normalen Frachträume, 2×2, höchstens 6; mit nur einer kann man mehrere senden, aber mit
-- 60 Sekunden Wartezeit“). Jede Station startet eine Enterkapsel, danach lädt sie nach (scripts/allies.lua).
-- Bild = Plattform-Frachtraum, halb so groß und abgedunkelt. Dass sie an Hub/Frachtraum/Station grenzt und wie viele
-- je Schiff erlaubt sind, prüft scripts/pod-stations.lua beim Bauen.
local T = require("prototypes.tech-icons")

local NAME = "nh-pod-station"
local DARK = {r = 0.62, g = 0.62, b = 0.7, a = 1}
local SIZE = 0.58  -- Bild-Maßstab gegen den 4×4-Frachtraum (füllt 2×2)
local bay = data.raw["cargo-bay"] and data.raw["cargo-bay"]["cargo-bay"]

local layers = {}
local set = bay and (bay.platform_graphics_set or bay.graphics_set)
for _, part in ipairs(set and set.picture or {}) do
  for _, l in ipairs(part.layers or {part}) do
    local c = table.deepcopy(l)
    c.scale = (c.scale or 1) * SIZE
    if c.shift then c.shift = {(c.shift[1] or c.shift.x or 0) * SIZE, (c.shift[2] or c.shift.y or 0) * SIZE + 0.25} end
    if not (c.draw_as_shadow or c.draw_as_glow or c.draw_as_light) then c.tint = DARK end
    layers[#layers + 1] = c
  end
end
-- Leuchten in Kapsel-Orange statt Weiß
for _, l in pairs(layers) do
  if l.draw_as_glow then l.tint = {r = 1, g = 0.5, b = 0.3, a = 1} end
end

local icon = bay and bay.icon or "__space-age__/graphics/icons/cargo-bay.png"
local icons = {{icon = icon, icon_size = 64, tint = DARK},
  {icon = "__base__/graphics/icons/cargo-pod.png", icon_size = 64, scale = 0.25, shift = {-8, 8}}}

data:extend{
  {
    type = "simple-entity-with-owner",
    name = NAME,
    icons = icons,
    flags = {"placeable-neutral", "player-creation"},
    minable = {mining_time = 0.5, result = NAME},
    max_health = 1000,
    corpse = "medium-remnants",
    dying_explosion = "medium-explosion",
    collision_box = {{-0.9, -0.9}, {0.9, 0.9}},
    selection_box = {{-1, -1}, {1, 1}},
    surface_conditions = {{property = "gravity", max = 0}},
    render_layer = "object",
    picture = #layers > 0 and {layers = layers} or {filename = icon, size = 64, scale = 0.5},
  },
  {
    type = "item",
    name = NAME,
    icons = icons,
    subgroup = "space-platform",
    order = "c[cargo-bay]-z[nh-pod-station]",
    place_result = NAME,
    stack_size = 10,
    weight = 100000,
  },
  {
    type = "recipe",
    name = NAME,
    enabled = false,
    energy_required = 10,
    ingredients = {
      {type = "item", name = "steel-plate", amount = 20},
      {type = "item", name = "low-density-structure", amount = 10},
      {type = "item", name = "electronic-circuit", amount = 10},
    },
    results = {{type = "item", name = NAME, amount = 1}},
  },
  {
    type = "technology",
    name = NAME,
    icons = {{icon = icon, icon_size = 64, scale = 2, tint = DARK},
      {icon = "__base__/graphics/icons/cargo-pod.png", icon_size = 64, scale = 1, shift = {-30, 30}}},
    effects = {{type = "unlock-recipe", recipe = NAME}},
    prerequisites = {"nh-ally-barracks", "space-platform"},
    unit = {count = 300, ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1},
      {"military-science-pack", 1}, {"chemical-science-pack", 1}}, time = 30},
  },
}
