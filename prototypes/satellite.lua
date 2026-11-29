-- Aufklärungssatellit (Wunsch des Users): teuer, bringt viel. Eine Satelliten-Startrampe auf einer Plattform setzt
-- ihn über dem Planeten aus, an dem das Schiff hält. Er gibt dauerhafte Live-Sicht über einen großen Teil des
-- Planeten (verstecktes Radar nh-satellite-eye), ortet den Hive des Planeten und meldet Hive-Schiffe im System.
-- Hält lange, aber nicht ewig. Über einem Hive-Ort schießt ihn die Station ab, solange sie lebt.

local PURPLE = {r = 0.75, g = 0.45, b = 1}
local EMPTY = {filename = "__core__/graphics/empty.png", size = 1, direction_count = 1}

local launcher = table.deepcopy(data.raw["container"]["steel-chest"])
launcher.name = "nh-satellite-launcher"
launcher.icon = nil
launcher.icons = {{icon = "__base__/graphics/icons/steel-chest.png", tint = PURPLE}}
launcher.minable = {mining_time = 0.5, result = "nh-satellite-launcher"}
launcher.inventory_size = 2
launcher.fast_replaceable_group = nil
launcher.next_upgrade = nil
launcher.max_health = 500
launcher.surface_conditions = {{property = "pressure", min = 0, max = 0}}
launcher.picture.layers[1].tint = PURPLE

local eye = table.deepcopy(data.raw["radar"]["radar"])
eye.name = "nh-satellite-eye"
eye.icon = nil
eye.icons = {{icon = "__base__/graphics/icons/satellite.png", tint = PURPLE}}
eye.hidden = true
eye.flags = {"not-on-map", "placeable-off-grid", "not-blueprintable", "not-deconstructable", "not-upgradable",
  "not-in-kill-statistics", "no-automated-item-insertion", "no-automated-item-removal"}
eye.minable = nil
eye.selectable_in_game = false
eye.collision_box = {{0, 0}, {0, 0}}
eye.selection_box = {{0, 0}, {0, 0}}
eye.collision_mask = {layers = {}}
eye.is_military_target = false
eye.energy_source = {type = "void"}
eye.energy_usage = "1W"
eye.energy_per_sector = "1J"
eye.energy_per_nearby_scan = "1J"
eye.max_distance_of_sector_revealed = 0
eye.max_distance_of_nearby_sector_revealed = 12  -- 25 x 25 Chunks = 800 x 800 Felder live
eye.pictures = EMPTY
eye.integration_patch = nil
eye.water_reflection = nil
eye.working_sound = nil
eye.radius_minimap_visualisation_color = nil
eye.connects_to_other_radars = false
eye.corpse = nil
eye.dying_explosion = nil
eye.damaged_trigger_effect = nil

data:extend{
  launcher,
  eye,
  {
    type = "item",
    name = "nh-satellite-launcher",
    icons = launcher.icons,
    subgroup = "space-platform",
    order = "z[nomad-hive]-a[satellite-launcher]",
    place_result = "nh-satellite-launcher",
    stack_size = 10,
    weight = 100 * 1000
  },
  {
    type = "item",
    name = "nh-recon-satellite",
    icons = {{icon = "__base__/graphics/icons/satellite.png", tint = PURPLE}},
    subgroup = "space-platform",
    order = "z[nomad-hive]-b[recon-satellite]",
    stack_size = 1,
    weight = 1000 * 1000
  },
  {
    type = "recipe",
    name = "nh-satellite-launcher",
    enabled = false,
    energy_required = 10,
    ingredients = {
      {type = "item", name = "steel-plate", amount = 50},
      {type = "item", name = "processing-unit", amount = 10},
      {type = "item", name = "electric-engine-unit", amount = 10}
    },
    results = {{type = "item", name = "nh-satellite-launcher", amount = 1}}
  },
  {
    type = "recipe",
    name = "nh-recon-satellite",
    enabled = false,
    energy_required = 60,
    ingredients = {
      {type = "item", name = "processing-unit", amount = 100},
      {type = "item", name = "low-density-structure", amount = 50},
      {type = "item", name = "radar", amount = 20},
      {type = "item", name = "accumulator", amount = 50},
      {type = "item", name = "nh-hive-data", amount = 10}
    },
    results = {{type = "item", name = "nh-recon-satellite", amount = 1}}
  },
  {
    type = "technology",
    name = "nh-recon-satellite",
    icons = {{icon = "__base__/graphics/technology/rocket-silo.png", icon_size = 256, tint = PURPLE}},
    effects = {
      {type = "unlock-recipe", recipe = "nh-satellite-launcher"},
      {type = "unlock-recipe", recipe = "nh-recon-satellite"}
    },
    prerequisites = {"nh-hive-analysis", "space-platform"},
    unit = {
      count = 300,
      ingredients = {
        {"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1},
        {"space-science-pack", 1}
      },
      time = 30
    }
  }
}
