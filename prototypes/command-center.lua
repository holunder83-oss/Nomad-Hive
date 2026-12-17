-- Einsatzzentrale (User 2026-12-14: „ein Gebäude, das quasi ein Hub ist, der Landekapseln zu Missionszielen
-- verschießen kann – Missionen vor dem Schiff“). Bauplan docs/plan-einsatzzentrale.md Teil A, Ablauf in
-- scripts/command-center.lua. Alles bis zum ersten Einsatz geht mit roter, grüner und Militär-Wissenschaft und mit
-- Material vom Startplaneten: nichts aus dem All, von anderen Planeten oder aus Hive-Beute.
local T = require("prototypes.tech-icons")
local cma = require("prototypes.cma")

local NAME = "nh-command-center"
local FUEL = "nh-pod-fuel"
local P = "__nomad-hive__/graphics/command/"
local POD = "__base__/graphics/entity/cargo-pod/"
local POD_ICON = P .. "pod-icon.png"
local ORANGE = {r = 1, g = 0.62, b = 0.25}

-- Bild: eigene 8x8-Startplattform (tools/gfx/command_center.py), darauf Bunker und Funkschüssel (CMA Graphics, CC0)
-- und drei Landekapseln des Grundspiels auf den Startringen.
local layers = {
  {filename = P .. "command-center-plate.png", width = 512, height = 536, scale = 0.5, shift = {0, 12 / 64}},
}
local function part(name, variant, size, x, y)
  for _, l in ipairs(cma.machine(name, {variant = variant, size = size}).idle_sprite.layers) do
    local c = table.deepcopy(l)
    c.shift = {(c.shift[1] or 0) + x, (c.shift[2] or 0) + y}
    layers[#layers + 1] = c
  end
end
part("logistics-hub", "mk1", 3.9, -1.75, -1.55)
part("orbital-receiver", "mk2", 3.3, 2.0, -1.6)
for _, x in ipairs{-2.35, 0, 2.35} do  -- wie PADS im Grafik-Werkzeug
  layers[#layers + 1] = {filename = POD .. "pod-static-shadow.png", width = 174, height = 56, scale = 0.5,
    shift = {x + 33.75 / 32, 1.45 + 38.75 / 32}, draw_as_shadow = true}
  layers[#layers + 1] = {filename = POD .. "pod-static-detached.png", width = 78, height = 172, scale = 0.5,
    shift = {x, 1.45}}
end

local icons = {{icon = P .. "command-center-icon.png", icon_size = 64}}
local fuel_icons = {{icon = "__base__/graphics/icons/rocket-fuel.png", icon_size = 64, tint = ORANGE},
  {icon = POD_ICON, icon_size = 64, scale = 0.3, shift = {7, 6}}}

local function tech_icon(constant)
  local out = {{icon = P .. "command-center-tech.png", icon_size = 256}}
  return constant and T.with(out, constant) or out
end

local port = data.raw.roboport["roboport"]
data:extend{
  {type = "fuel-category", name = FUEL},
  {
    -- Montagemaschine wie die Kaserne (User 2026-12-17: „Zentrale sollte ein Rezept bekommen, soll ja automatisiert
    -- sein“): bildet Bodentruppen selbst aus, fertige Items nimmt das Skript in die Besatzung. Kapsel-Treibstoff liegt
    -- im Brennstoff-Fach (Greifarme füllen es nach); zum Ausbilden wird keiner verbraucht, das Skript hält den Brenner
    -- voll (scripts/command-center.lua keep_burning).
    type = "assembling-machine",
    name = NAME,
    icons = icons,
    flags = {"placeable-player", "player-creation"},
    minable = {mining_time = 2, result = NAME},
    max_health = 4000,
    resistances = {{type = "physical", decrease = 5, percent = 25}, {type = "explosion", percent = 25},
      {type = "fire", percent = 60}},
    collision_box = {{-3.8, -3.8}, {3.8, 3.8}},
    selection_box = {{-4, -4}, {4, 4}},
    surface_conditions = {{property = "gravity", min = 0.1}},  -- nie auf Plattformen (Thud: data-final-fixes.lua)
    damaged_trigger_effect = port.damaged_trigger_effect,
    corpse = "roboport-remnants",
    dying_explosion = "roboport-explosion",
    crafting_categories = {"nh-ally-training"},
    crafting_speed = 1,
    energy_source = {type = "burner", fuel_categories = {FUEL}, fuel_inventory_size = 5, effectivity = 1},
    energy_usage = "1kW",
    allowed_effects = {"speed", "productivity", "consumption", "pollution", "quality"},
    effect_receiver = {uses_local_effects = true},  -- Tempo/Qualität der Kasernen-Forschung (allies.apply_effects)
    graphics_set = {animation = {layers = layers}},
    show_recipe_icon = true,
    icon_draw_specification = {scale = 1, shift = {2, -1.6}},
    open_sound = port.open_sound,
    close_sound = port.close_sound,
    is_military_target = true,
    map_color = {r = 1, g = 0.6, b = 0.2},
  },
  {
    type = "item",
    name = NAME,
    icons = icons,
    subgroup = "nh-allies",
    order = "a[barracks]-c[command-center]",
    place_result = NAME,
    stack_size = 1,
  },
  {
    type = "recipe",
    name = NAME,
    enabled = false,
    energy_required = 30,
    ingredients = {
      {type = "item", name = "steel-plate", amount = 100},
      {type = "item", name = "stone-brick", amount = 200},
      {type = "item", name = "electronic-circuit", amount = 100},
      {type = "item", name = "iron-gear-wheel", amount = 100},
      {type = "item", name = "engine-unit", amount = 20},
    },
    results = {{type = "item", name = NAME, amount = 1}},
  },
  {
    type = "item",
    name = FUEL,
    icons = fuel_icons,
    subgroup = "nh-allies",
    order = "a[barracks]-d[pod-fuel]",
    stack_size = 20,
    fuel_categories = {FUEL},
    fuel_value = "1GJ",
  },
  {
    type = "recipe",
    name = FUEL,
    enabled = false,
    energy_required = 8,
    ingredients = {
      {type = "item", name = "coal", amount = 20},
      {type = "item", name = "steel-plate", amount = 2},
      {type = "item", name = "electronic-circuit", amount = 1},
    },
    results = {{type = "item", name = FUEL, amount = 1}},
    allow_quality = false,
  },
  {
    -- Landestelle wählen (eigenes Werkzeug: nh-board-tool gehört zum Schiff)
    type = "selection-tool",
    name = "nh-cc-land-tool",
    icons = {{icon = POD_ICON, icon_size = 64}},
    subgroup = "spawnables",
    order = "z[nomad-hive]-c[cc-land]",
    stack_size = 1,
    flags = {"only-in-cursor", "not-stackable", "spawnable"},
    hidden = true,
    select = {border_color = {r = 1, g = 0.6, b = 0.2}, cursor_box_type = "entity", mode = {"nothing"}},
    alt_select = {border_color = {r = 1, g = 0.6, b = 0.2}, cursor_box_type = "entity", mode = {"nothing"}},
  },
}

-- Forschungen. Stufen und Schrittweite der Truppenplätze: config.COMMAND_CENTER (capacity_step, capacity_levels).
local R, G, M, B = {"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"military-science-pack", 1},
  {"chemical-science-pack", 1}
local techs = {{
  type = "technology",
  name = NAME,
  icons = tech_icon(),
  effects = {{type = "unlock-recipe", recipe = NAME}, {type = "unlock-recipe", recipe = FUEL}},
  prerequisites = {"nh-ally-barracks", "military-science-pack", "engine"},
  unit = {count = 150, ingredients = {R, G, M}, time = 30},
}, {
  type = "technology",
  name = "nh-command-range",
  icons = tech_icon("range"),
  effects = {{type = "nothing", effect_description = {"nomad-hive.cc-range-effect"}, icons = tech_icon("range")}},
  prerequisites = {NAME, "space-science-pack", "chemical-science-pack"},
  unit = {count = 500, ingredients = {R, G, M, B, {"space-science-pack", 1}}, time = 45},
}}
local LEVELS = {{150, {R, G, M}}, {300, {R, G, M, B}}, {500, {R, G, M, B, {"utility-science-pack", 1}}}}
local NEED = {nil, "chemical-science-pack", "utility-science-pack"}
for lvl, l in ipairs(LEVELS) do
  techs[#techs + 1] = {
    type = "technology",
    name = "nh-command-capacity-" .. lvl,
    icons = tech_icon("capacity"),
    upgrade = true,
    effects = {{type = "nothing", effect_description = {"nomad-hive.cc-capacity-effect", "10"},
      icons = tech_icon("capacity")}},
    prerequisites = {lvl == 1 and NAME or "nh-command-capacity-" .. (lvl - 1), NEED[lvl]},
    unit = {count = l[1], ingredients = l[2], time = 30},
  }
end
data:extend(techs)

-- Tipps & Tricks (Muster wie prototypes/tips.lua: sofort sichtbar, kein Auslöser)
data:extend{{
  type = "tips-and-tricks-item",
  name = "nh-tips-command-center",
  category = "nomad-hive",
  order = "m2",
  starting_status = "unlocked",
  icons = table.deepcopy(icons),
  indent = 1,
}}
