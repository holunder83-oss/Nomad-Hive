-- Gegner-Einheiten der Hive: Soldat (laeuft, schiesst) und Drohne (fliegt ueber alles, Laser).
-- Grafiken aus dem Grundspiel (Spielfigur, Destroyer), rot eingefaerbt.

local HIVE_TINT = {r = 1, g = 0.25, b = 0.2, a = 1}

-- Faerbt alle Ebenen ausser Schatten ein (Kopie).
local function tinted(anim)
  local copy = table.deepcopy(anim)
  local function apply(layer)
    if layer.layers then
      for _, l in pairs(layer.layers) do apply(l) end
    elseif not layer.draw_as_shadow then
      layer.tint = HIVE_TINT
    end
  end
  apply(copy)
  return copy
end

-- Eigene Kollisionsebene: Drohnen kollidieren nur untereinander, fliegen also ueber Wasser,
-- Lava, Gebaeude und den leeren Raum.
data:extend{{type = "collision-layer", name = "nh_drone"}}

local character = data.raw["character"]["character"]
local character_icon = require("prototypes.first-icon")(character)
local look = character.animations[1]
local smg = data.raw["gun"]["submachine-gun"].attack_parameters
local destroyer = data.raw["combat-robot"]["destroyer"]

local function bullet(damage)
  return {
    target_type = "entity",
    action = {
      type = "direct",
      action_delivery = {
        type = "instant",
        source_effects = {type = "create-explosion", entity_name = "explosion-gunshot"},
        target_effects = {
          {type = "create-entity", entity_name = "explosion-hit", offsets = {{0, 1}}, offset_deviation = {{-0.5, -0.5}, {0.5, 0.5}}},
          {type = "damage", damage = {amount = damage, type = "physical"}}
        }
      }
    }
  }
end

local function laser(damage)
  return {
    target_type = "entity",
    action = {
      type = "direct",
      action_delivery = {type = "projectile", projectile = "nh-drone-laser", starting_speed = 0.4, max_range = 30}
    }
  }
end

-- Laser-Projektil der Drohne (Kopie des Grundspiel-Lasers mit eigenem Schaden).
local drone_laser = table.deepcopy(data.raw["projectile"]["laser"])
drone_laser.name = "nh-drone-laser"
drone_laser.action = {
  type = "direct",
  action_delivery = {
    type = "instant",
    target_effects = {
      {type = "create-entity", entity_name = "laser-bubble"},
      {type = "damage", damage = {amount = 6, type = "laser"}}
    }
  }
}

data:extend{
  drone_laser,
  {
    type = "unit",
    name = "nh-soldier",
    -- rot wie alle Hive-Feinde (QoL 2026-12-11: sah in Alarmen/Statistik aus wie die Spielerfigur)
    icons = {{icon = character_icon.icon, icon_size = character_icon.icon_size, tint = HIVE_TINT}},
    flags = {"placeable-player", "placeable-enemy", "placeable-off-grid", "not-repairable", "breaths-air"},
    subgroup = "enemies",
    order = "z[nomad-hive]-a[soldier]",
    max_health = 120,
    healing_per_tick = 0,
    resistances = {{type = "physical", decrease = 2, percent = 10}},
    collision_box = {{-0.2, -0.2}, {0.2, 0.2}},
    selection_box = {{-0.4, -1.4}, {0.4, 0.2}},
    damaged_trigger_effect = character.damaged_trigger_effect,
    attack_parameters = {
      type = "projectile",
      range = 15,
      cooldown = 12,
      cooldown_deviation = 0.2,
      ammo_category = "bullet",
      ammo_type = bullet(4),
      sound = smg.sound,
      animation = tinted(look.idle_with_gun),
      range_mode = "bounding-box-to-bounding-box"
    },
    impact_category = "organic",
    vision_distance = 30,
    movement_speed = 0.12,
    distance_per_frame = 0.13,
    distraction_cooldown = 300,
    min_pursue_time = 10 * 60,
    max_pursue_distance = 50,
    dying_explosion = "blood-explosion-small",
    dying_sound = character.dying_sound,
    run_animation = tinted(look.running_with_gun),
    ai_settings = {destroy_when_commands_fail = false, allow_try_return_to_spawner = true}
  },
  {
    type = "unit",
    name = "nh-drone",
    icon = "__base__/graphics/icons/destroyer.png",
    flags = {"placeable-player", "placeable-enemy", "placeable-off-grid", "not-repairable"},
    subgroup = "enemies",
    order = "z[nomad-hive]-b[drone]",
    max_health = 80,
    healing_per_tick = 0,
    resistances = {{type = "fire", percent = 90}, {type = "acid", percent = 90}},
    collision_box = {{-0.3, -0.3}, {0.3, 0.3}},
    collision_mask = {layers = {nh_drone = true}},
    selection_box = {{-0.5, -1.5}, {0.5, -0.5}},
    damaged_trigger_effect = destroyer.damaged_trigger_effect,
    attack_parameters = {
      type = "projectile",
      range = 18,
      cooldown = 30,
      cooldown_deviation = 0.2,
      ammo_category = "laser",
      ammo_type = laser(),
      sound = destroyer.attack_parameters.sound,
      animation = tinted(destroyer.idle),
      range_mode = "center-to-bounding-box"
    },
    impact_category = "metal",
    vision_distance = 35,
    movement_speed = 0.18,
    distance_per_frame = 0.1,
    distraction_cooldown = 300,
    min_pursue_time = 10 * 60,
    max_pursue_distance = 60,
    dying_explosion = "destroyer-robot-explosion",
    working_sound = destroyer.working_sound,
    run_animation = tinted(destroyer.in_motion),
    ai_settings = {destroy_when_commands_fail = false, allow_try_return_to_spawner = true}
  }
}
