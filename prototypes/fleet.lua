-- Flottenkämpfe (User 2026-12-05): mehrere Gegner-Schiffe auf einer Plattform, verbunden durch durchsichtige Felder.
-- nh-fleet-link: Fundament ohne Bild (eine Plattform verliert Teile, die nicht mit dem Hub verbunden sind).
-- nh-fleet-hub: Ersatz-Hub der weiteren Schiffe (Bild des Plattform-Hubs, Leben wie ein Hub ×5), scripts/fleet.lua.

local foundation = data.raw.tile["space-platform-foundation"]
if foundation then
  local link = table.deepcopy(foundation)
  link.name = "nh-fleet-link"
  link.order = "z[nh]-fleet-link"
  link.minable = nil
  link.mined_sound = nil
  link.bound_decoratives = nil
  link.build_animations = nil
  link.build_animations_background = nil
  link.built_animation_frame = nil
  link.trigger_effect = nil
  link.weight = 0
  link.map_color = {r = 0.08, g = 0.12, b = 0.2}
  link.variants = {
    main = {{picture = "__nomad-hive__/graphics/fleet/link.png", count = 1, size = 1, scale = 0.5}},
    empty_transitions = true
  }
  link.transitions = nil
  link.transitions_between_transitions = nil
  data:extend{link}
end

local hub = data.raw["space-platform-hub"] and data.raw["space-platform-hub"]["space-platform-hub"]
local picture = hub and hub.graphics_set and hub.graphics_set.picture and hub.graphics_set.picture[1]
data:extend{{
  type = "simple-entity-with-force",
  name = "nh-fleet-hub",
  icon = hub and hub.icon or "__base__/graphics/icons/steel-chest.png",
  icon_size = hub and hub.icon_size or 64,
  flags = {"placeable-neutral", "player-creation", "not-blueprintable", "not-deconstructable"},
  hidden = true,
  max_health = 5000 * 5,  -- wie ein Hub mit Leben ×5 (data-updates HUB_HP_MULT)
  is_military_target = true,
  collision_box = {{-3.9, -3.9}, {3.9, 3.9}},
  selection_box = {{-4, -4}, {4, 4}},
  render_layer = "lower-object-above-shadow",
  dying_explosion = "big-explosion",
  picture = picture and {layers = table.deepcopy(picture.layers)} or {
    filename = "__core__/graphics/empty.png", size = 1},
}}
