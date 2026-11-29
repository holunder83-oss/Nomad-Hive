-- Beute mit Sinn (Wunsch des Users): Hive-Schiffe lassen Hive-Kerne fallen. Ein Kern wird zu Hive-Daten
-- analysiert; die erste Analyse schaltet die Schilde frei, Hive-Daten stecken in den Schild-Bauteilen.

local RED = {r = 1, g = 0.3, b = 0.3}
local PURPLE = {r = 0.75, g = 0.4, b = 1}

data:extend{
  {
    type = "item",
    name = "nh-hive-core",
    icons = {{icon = "__base__/graphics/icons/engine-unit.png", tint = RED}},
    subgroup = "intermediate-product",
    order = "z[nomad-hive]-a[hive-core]",
    stack_size = 50,
    weight = 20 * 1000
  },
  {
    type = "item",
    name = "nh-hive-data",
    icons = {{icon = "__base__/graphics/icons/processing-unit.png", tint = PURPLE}},
    subgroup = "intermediate-product",
    order = "z[nomad-hive]-b[hive-data]",
    stack_size = 100,
    weight = 5 * 1000
  },
  {
    type = "recipe",
    name = "nh-hive-core-analysis",
    categories = {"advanced-crafting"},
    enabled = true,
    energy_required = 30,
    ingredients = {{type = "item", name = "nh-hive-core", amount = 1}},
    results = {{type = "item", name = "nh-hive-data", amount = 5}},
    allow_productivity = false
  },
  {
    -- Erste Hive-Daten (erster analysierter Kern) loesen diese Forschung aus; sie ist Voraussetzung der Schilde.
    type = "technology",
    name = "nh-hive-analysis",
    icons = {{icon = "__base__/graphics/icons/processing-unit.png", icon_size = 64, scale = 2, tint = PURPLE}},  -- = Hive-Daten
    effects = {},
    prerequisites = {"automation-2"},
    research_trigger = {type = "craft-item", item = "nh-hive-data", count = 1}
  }
}
