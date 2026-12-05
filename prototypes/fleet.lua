-- Flottenkämpfe (User 2026-12-05): mehrere Gegner-Schiffe auf einer Plattform, verbunden durch durchsichtige Felder.
-- nh-fleet-link: Fundament ohne Bild (eine Plattform verliert Teile, die nicht mit dem Hub verbunden sind).
-- nh-fleet-hub: Ersatz-Hub der weiteren Schiffe (ganzes Bild des Plattform-Hubs, Leben wie ein Hub ×5), scripts/fleet.lua.

local foundation = data.raw.tile["space-platform-foundation"]
local space = data.raw.tile["empty-space"]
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
  link.map_color = {r = 0, g = 0, b = 0}
  -- Sieht aus wie leeres All (User 2026-12-05: „nicht wirklich durchsichtig“ – ein Bild ohne Inhalt wird schwarz
  -- gezeichnet, und dieselbe Ebene wie das Fundament ließ das Fundament der Schiffe verschwinden): Bild und
  -- Weltraum-Effekt von empty-space, eigene Ebene ganz unten (layer_group "zero").
  link.layer_group = "zero"
  link.layer = 1
  if space then
    link.effect = space.effect
    link.effect_color = space.effect_color
    link.effect_color_secondary = space.effect_color_secondary
    link.particle_tints = space.particle_tints
    link.variants = table.deepcopy(space.variants)
  else
    link.variants = {main = {{picture = "__nomad-hive__/graphics/fleet/link.png", count = 1, size = 1, scale = 0.5}},
      empty_transitions = true}
  end
  link.transitions = nil
  link.transitions_between_transitions = nil
  data:extend{link}
end

local hub = data.raw["space-platform-hub"] and data.raw["space-platform-hub"]["space-platform-hub"]
-- Alle Teile des Hub-Bilds (Sockel, Aufbau, Turm, Schatten, Leuchten) in einem Bild – sieht aus wie ein echter Hub
-- (User 2026-12-05: „die Hub soll gleich aussehen wie die normale“; vorher nur der Sockel).
local picture
if hub and hub.graphics_set and hub.graphics_set.picture then
  local layers = {}
  for _, part in ipairs(hub.graphics_set.picture) do
    for _, l in ipairs(part.layers or {part}) do layers[#layers + 1] = table.deepcopy(l) end
  end
  if #layers > 0 then picture = {layers = layers} end
end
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
  render_layer = "object",
  dying_explosion = "big-explosion",
  picture = picture or {
    filename = "__core__/graphics/empty.png", size = 1},
}}
