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
    -- scharf: 256-px-Forschungsbild des Quantenprozessors statt hochgezogenem Item (QoL 2026-12-06), Splitter wie Hive-Daten
    icons = {{icon = "__space-age__/graphics/technology/quantum-processor.png", icon_size = 256, tint = {r = 0.85, g = 0.4, b = 1}},
      layer(CRYSTAL, 0.42, 14, 14, CORE_TINT, 2)},
    effects = {},
    prerequisites = {"automation-2"},
    research_trigger = {type = "craft-item", item = "nh-hive-data", count = 1}
  }
}

-- Fraktionsbeute der Zerg (User, 2026-12-05: „statt der Eier Gebäude, die man noch nicht freigeschaltet hat, in jeder
-- Qualität“): Platzhalter in den Beutelisten (Missions-Fenster zeigt ihn). Beim Zustellen (scripts/loot-fly.lua
-- normalize) wird jedes Stück zu einem zufälligen, für die Force noch gesperrten Gebäude in zufälliger Qualität.
data:extend{{
  type = "item",
  name = "nh-faction-building",
  icons = {
    {icon = "__base__/graphics/icons/blueprint.png", icon_size = 64},
    {icon = "__base__/graphics/icons/assembling-machine-2.png", icon_size = 64, scale = 0.32, shift = {6, 6}}
  },
  subgroup = "intermediate-product",
  order = "z[nomad-hive]-c[faction-building]",
  stack_size = 10,
  weight = 100 * 1000
}}

-- Bergungsgut (User, 2026-12-05: „Schiffe nicht den Gebäude-Loot, aber ein bisschen mehr random Zeug, das man
-- vielleicht gebrauchen kann“): Platzhalter, beim Zustellen je Stück eine zufällige Ware aus schon freigeschalteten
-- Rezepten in zufälliger Qualität (scripts/loot-fly.lua salvage_items).
data:extend{{
  type = "item",
  name = "nh-ship-salvage",
  icons = {
    {icon = "__base__/graphics/icons/wooden-chest.png", icon_size = 64},
    {icon = "__base__/graphics/icons/iron-gear-wheel.png", icon_size = 64, scale = 0.28, shift = {-7, 7}},
    {icon = "__base__/graphics/icons/electronic-circuit.png", icon_size = 64, scale = 0.28, shift = {7, 7}}
  },
  subgroup = "intermediate-product",
  order = "z[nomad-hive]-d[ship-salvage]",
  stack_size = 50,
  weight = 20 * 1000
}}

-- Bergungskiste (scripts/salvage.lua, User 2026-12-05 „Bergung am Boden“): bleibt nach zerstörten Hive-Gebäuden liegen,
-- Inhalt = Gebäude oder Bauteile. Öffnen oder abbauen (Inhalt geht ins Inventar), Roboter können sie abräumen.
local crate = table.deepcopy(data.raw.container["crash-site-chest-1"])
crate.name = "nh-salvage-crate"
crate.icons = {{icon = "__base__/graphics/icons/crash-site-chest.png", icon_size = 64},
  {icon = "__base__/graphics/icons/iron-gear-wheel.png", icon_size = 64, scale = 0.28, shift = {8, 8}}}
crate.icon = nil
crate.flags = {"placeable-neutral", "placeable-off-grid", "not-blueprintable", "not-upgradable"}
crate.minable = {mining_time = 0.4}
crate.inventory_size = 24
crate.max_health = 150
crate.map_color = {r = 0.35, g = 1, b = 0.45}
crate.order = "z[nomad-hive]-s[salvage-crate]"
data:extend{crate}
