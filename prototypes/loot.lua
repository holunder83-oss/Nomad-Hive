-- Beute mit Sinn (Wunsch des Users): Hive-Schiffe lassen Hive-Kerne fallen. Ein Kern wird zu Hive-Daten
-- analysiert; die erste Analyse schaltet die Schilde frei, Hive-Daten stecken in den Schild-Bauteilen.

-- Icons aus Space-Age-Grafiken zusammengesetzt (User: „bessere Icons als Motor und blauer Schaltkreis“):
-- Hive-Kern = roter Kristall mit eingewachsenem Chip, Hive-Daten = violetter Chip mit einem Kern-Splitter.
-- `k` = Massstab des Grundbilds (Item 0,5, Forschung 2); Versatz in 64-px-Einheiten des Grundbilds.
local CRYSTAL = "__space-age__/graphics/icons/promethium-asteroid-chunk.png"
local CHIP = "__space-age__/graphics/icons/quantum-processor.png"
local CORE_TINT = {r = 1, g = 0.35, b = 0.25}

local function layer(icon, size, x, y, tint, k)
  return {icon = icon, icon_size = 64, scale = k * size, shift = {x * k, y * k}, tint = tint}
end

local function core_icons(k)
  return {layer(CRYSTAL, 1, 0, 0, CORE_TINT, k), layer(CHIP, 0.42, 0, 2, {r = 1, g = 0.5, b = 0.4}, k)}
end

local function data_icons(k)
  return {layer(CHIP, 1, 0, 0, {r = 0.85, g = 0.4, b = 1}, k), layer(CRYSTAL, 0.42, 14, 14, CORE_TINT, k)}
end

data:extend{
  {
    type = "item",
    name = "nh-hive-core",
    icons = core_icons(0.5),
    subgroup = "intermediate-product",
    order = "z[nomad-hive]-a[hive-core]",
    stack_size = 50,
    weight = 20 * 1000
  },
  {
    type = "item",
    name = "nh-hive-data",
    icons = data_icons(0.5),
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
    icons = data_icons(2),  -- = Hive-Daten
    effects = {},
    prerequisites = {"automation-2"},
    research_trigger = {type = "craft-item", item = "nh-hive-data", count = 1}
  }
}
