-- Hive-Kaserne: Spawner im Roboport-Look, bringt Soldaten und Drohnen hervor.

local roboport = data.raw["roboport"]["roboport"]

local function red(sprite)
  local copy = table.deepcopy(sprite)
  local function apply(layer)
    if layer.layers then
      for _, l in pairs(layer.layers) do apply(l) end
    elseif not layer.draw_as_shadow then
      layer.tint = {r = 1, g = 0.35, b = 0.3, a = 1}
    end
  end
  apply(copy)
  return copy
end

data:extend{
  {
    type = "unit-spawner",
    name = "nh-barracks",
    -- rot getönt + Kennzeichen (QoL 2026-12-06: Kaserne und Hangar waren dasselbe Roboport-Bild)
    icons = {{icon = "__base__/graphics/icons/roboport.png", icon_size = 64, tint = {r = 1, g = 0.35, b = 0.3}},
      {icon = "__core__/graphics/icons/entity/character.png", icon_size = 64, scale = 0.3, shift = {8, 8}, floating = true}},
    flags = {"placeable-player", "placeable-enemy", "not-repairable"},
    subgroup = "enemies",
    order = "z[nomad-hive]-s[barracks]",
    max_health = 2000,
    healing_per_tick = 0.05,
    resistances = {
      {type = "physical", decrease = 1, percent = 20},  -- vorher 5: Soldaten (4 Schaden) machten fast nichts
      {type = "explosion", decrease = 5, percent = 20},
      {type = "fire", percent = 50}
    },
    collision_box = {{-1.7, -1.7}, {1.7, 1.7}},
    selection_box = {{-2, -2}, {2, 2}},
    damaged_trigger_effect = roboport.damaged_trigger_effect,
    impact_category = "metal",
    dying_explosion = "roboport-explosion",
    corpse = "roboport-remnants",
    absorptions_per_second = {pollution = {absolute = 0, proportional = 0}},
    max_count_of_owned_units = 6,
    max_friends_around_to_spawn = 6,
    graphics_set = {animations = {red(roboport.base)}},
    result_units = {
      {"nh-soldier", {{0.0, 1.0}, {1.0, 0.6}}},
      {"nh-drone", {{0.0, 0.3}, {1.0, 0.6}}}
    },
    spawning_cooldown = {600, 300},
    spawning_radius = 6,
    spawning_spacing = 1,
    max_spawn_shift = 0,
    max_richness_for_spawn_shift = 100,
    call_for_help_radius = 50,
    is_military_target = true
  }
}

-- Hive-Traeger: feindliches Schiff, das neben einer Plattform auftaucht und Drohnen ausschickt.
-- Steht im leeren Raum, die Geschuetze der Plattform beschiessen ihn wie einen Asteroiden.
local wreck = data.raw["container"]["crash-site-spaceship"]
-- Nur das Schiff ohne Schatten (im All gibt es keinen Boden), ohne dice (gibt es nur bei Sprites).
local ship_picture = table.deepcopy(wreck.picture.layers[1])
ship_picture.dice_x, ship_picture.dice_y = nil, nil

local function carrier(name, health, owned, cooldown)
  return {
    type = "unit-spawner",
    name = name,
    icon = "__base__/graphics/icons/crash-site-spaceship.png",
    flags = {"placeable-player", "placeable-enemy", "not-repairable", "placeable-off-grid"},
    subgroup = "enemies",
    order = "z[nomad-hive]-t[" .. name .. "]",
    max_health = health,
    healing_per_tick = 0,
    resistances = {
      {type = "physical", decrease = 1, percent = 10},
      {type = "explosion", percent = 10}
    },
    collision_box = {{-8.5, -3.2}, {6.8, 4.4}},
    collision_mask = {layers = {nh_drone = true}},
    selection_box = {{-8.7, -3.3}, {6.9, 4.5}},
    damaged_trigger_effect = data.raw["roboport"]["roboport"].damaged_trigger_effect,
    impact_category = "metal",
    dying_explosion = "massive-explosion",
    absorptions_per_second = {pollution = {absolute = 0, proportional = 0}},
    max_count_of_owned_units = owned,
    max_friends_around_to_spawn = owned,
    graphics_set = {animations = {red(ship_picture)}},
    result_units = {{"nh-drone", {{0.0, 1.0}, {1.0, 1.0}}}},
    spawning_cooldown = cooldown,
    spawning_radius = 8,
    spawning_spacing = 1.5,
    max_spawn_shift = 0,
    max_richness_for_spawn_shift = 100,
    call_for_help_radius = 60,
    is_military_target = true,
    map_color = {r = 0.9, g = 0.15, b = 0.1}
  }
end

-- Drohnen-Hangar: steht auf Feindschiffen (Roboport-Look), schickt Drohnen.
local hangar = table.deepcopy(data.raw["unit-spawner"]["nh-barracks"])
hangar.name = "nh-hangar"
hangar.icons = {{icon = "__base__/graphics/icons/roboport.png", icon_size = 64, tint = {r = 1, g = 0.35, b = 0.3}},
  {icon = "__base__/graphics/icons/destroyer.png", icon_size = 64, scale = 0.3, shift = {8, 8}, floating = true}}
hangar.order = "z[nomad-hive]-s[hangar]"
hangar.max_health = 800
hangar.healing_per_tick = 0
-- Spawnt selbst nichts (Drohnen erscheinen als Enterer auf dem Spielerschiff, siehe combat.board).
hangar.max_count_of_owned_units = 0
hangar.max_friends_around_to_spawn = 0
hangar.result_units = {{"nh-drone", {{0.0, 1.0}, {1.0, 1.0}}}}
hangar.spawning_cooldown = {1000000, 1000000}
hangar.spawning_radius = 5

data:extend{
  hangar,
  -- Platzhalter fuer spaetere grosse Traeger (Wrack-Grafik).
  carrier("nh-carrier-scout", 1500, 3, {600, 600})
}
