-- Schilde: Schild-Akkus (laden nur aus ueberschuessigem Strom, geben nichts ab) bilden den Schiffsakku.
-- Schildgeneratoren decken je einen Kreis ab und bekommen ihren Anteil aus dem Schiffsakku (scripts/shields.lua).
-- Upgrades: Schildkapazitaet und Schildreichweite (je 3 Stufen), grosser Schild-Kondensator.

local acc = data.raw["accumulator"]["accumulator"]
local BLUE = {r = 0.45, g = 0.7, b = 1, a = 1}

local function tinted(sprite, scale)
  local copy = table.deepcopy(sprite)
  local function apply(layer)
    if layer.layers then
      for _, l in pairs(layer.layers) do apply(l) end
    else
      if not layer.draw_as_shadow then layer.tint = BLUE end
      if scale then
        layer.scale = (layer.scale or 1) * scale
        if layer.shift then layer.shift = {layer.shift[1] * scale, layer.shift[2] * scale} end
      end
    end
  end
  apply(copy)
  return copy
end

local function icons(base)
  return {{icon = base, tint = BLUE}}
end

-- Schild-Akku: Akku mit Ladung nur aus Ueberschuss (tertiaer), gibt nichts ins Netz.
local function battery(name, size, capacity, input, scale)
  local b = table.deepcopy(acc)
  b.name = name
  b.icon = nil
  b.icons = icons("__base__/graphics/icons/accumulator.png")
  b.minable = {mining_time = 0.3, result = name}
  b.fast_replaceable_group = nil
  b.next_upgrade = nil
  local h = size / 2
  b.collision_box = {{-h + 0.1, -h + 0.1}, {h - 0.1, h - 0.1}}
  b.selection_box = {{-h, -h}, {h, h}}
  b.energy_source = {type = "electric", buffer_capacity = capacity, usage_priority = "tertiary",
    input_flow_limit = input, output_flow_limit = "0W"}
  b.chargable_graphics = table.deepcopy(acc.chargable_graphics)
  b.chargable_graphics.picture = tinted(acc.chargable_graphics.picture, scale)
  if scale and scale ~= 1 then
    b.chargable_graphics.charge_animation = nil
    b.chargable_graphics.discharge_animation = nil
  end
  b.water_reflection = nil
  return b
end

-- Radar-Bild als stehendes Bild (erstes Einzelbild der Drehung), blau.
local generator_picture = tinted(data.raw["radar"]["radar"].pictures)
local function still(layer)
  if layer.layers then for _, l in pairs(layer.layers) do still(l) end
  else layer.direction_count, layer.line_length, layer.frame_count, layer.axially_symmetrical = nil, nil, nil, nil end
end
still(generator_picture)

local hit = table.deepcopy(data.raw["explosion"]["laser-bubble"])
hit.name = "nh-shield-hit"

data:extend{
  hit,
  battery("nh-shield-battery", 2, "50MJ", "2MW"),
  battery("nh-shield-capacitor", 3, "500MJ", "10MW", 1.5),
  {
    -- Schildgenerator: braucht etwas Strom zum Betrieb, Schild-Energie kommt aus den Schild-Akkus.
    type = "electric-energy-interface",
    name = "nh-shield-generator",
    icons = icons("__base__/graphics/icons/radar.png"),
    flags = {"placeable-neutral", "player-creation"},
    minable = {mining_time = 0.3, result = "nh-shield-generator"},
    max_health = 400,
    corpse = "radar-remnants",
    dying_explosion = "radar-explosion",
    collision_box = {{-1.4, -1.4}, {1.4, 1.4}},
    selection_box = {{-1.5, -1.5}, {1.5, 1.5}},
    damaged_trigger_effect = acc.damaged_trigger_effect,
    energy_source = {type = "electric", buffer_capacity = "200kJ", usage_priority = "secondary-input",
      input_flow_limit = "200kW", output_flow_limit = "0W"},
    energy_production = "0W",
    energy_usage = "100kW",
    gui_mode = "none",
    picture = generator_picture,
    impact_category = "metal"
  }
}

local function item(name, icon, order, stack)
  return {type = "item", name = name, icons = icons(icon), subgroup = "defensive-structure",
    order = "z[nomad-hive]-" .. order, place_result = name, stack_size = stack, weight = 50 * 1000}
end

local function recipe(name, time, ingredients)
  local list = {}
  for _, i in pairs(ingredients) do list[#list + 1] = {type = "item", name = i[1], amount = i[2]} end
  return {type = "recipe", name = name, enabled = false, energy_required = time, ingredients = list,
    results = {{type = "item", name = name, amount = 1}}}
end

local BASE_PACKS = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1},
  {"space-science-pack", 1}}

local function tech(name, icon, effects, prerequisites, count, packs)
  return {
    type = "technology", name = name,
    icons = {{icon = icon, icon_size = 256, tint = BLUE}},
    effects = effects, prerequisites = prerequisites,
    unit = {count = count, ingredients = packs or BASE_PACKS, time = 30}
  }
end

data:extend{
  item("nh-shield-generator", "__base__/graphics/icons/radar.png", "a[shield-generator]", 10),
  item("nh-shield-battery", "__base__/graphics/icons/accumulator.png", "b[shield-battery]", 50),
  item("nh-shield-capacitor", "__base__/graphics/icons/accumulator.png", "c[shield-capacitor]", 10),
  recipe("nh-shield-generator", 15, {{"radar", 1}, {"processing-unit", 10}, {"low-density-structure", 10}, {"nh-hive-data", 5}}),
  recipe("nh-shield-battery", 10, {{"accumulator", 2}, {"advanced-circuit", 5}, {"steel-plate", 10}}),
  recipe("nh-shield-capacitor", 30, {{"nh-shield-battery", 10}, {"processing-unit", 20}, {"low-density-structure", 20}, {"nh-hive-data", 20}}),
  tech("nh-shield-generator", "__base__/graphics/technology/electric-energy-acumulators.png",
    {{type = "unlock-recipe", recipe = "nh-shield-generator"}, {type = "unlock-recipe", recipe = "nh-shield-battery"}},
    {"electric-energy-accumulators", "low-density-structure", "space-science-pack", "nh-hive-analysis"}, 500)
}

-- Upgrades in Stufen (Wirkung im Skript: Anzahl erforschter Stufen).
for level = 1, 3 do
  local prev = level > 1 and {"nh-shield-capacity-" .. (level - 1)} or {"nh-shield-generator"}
  data:extend{
    tech("nh-shield-capacity-" .. level, "__base__/graphics/technology/electric-energy-acumulators.png",
      {{type = "nothing", effect_description = {"nomad-hive.effect-shield-capacity", "25"}}}, prev, 500 * level)
  }
  local prev_r = level > 1 and {"nh-shield-radius-" .. (level - 1)} or {"nh-shield-generator"}
  data:extend{
    tech("nh-shield-radius-" .. level, "__base__/graphics/technology/radar.png",
      {{type = "nothing", effect_description = {"nomad-hive.effect-shield-radius", "2"}}}, prev_r, 500 * level)
  }
end

data:extend{
  tech("nh-shield-capacitor", "__base__/graphics/technology/electric-energy-acumulators.png",
    {{type = "unlock-recipe", recipe = "nh-shield-capacitor"}}, {"nh-shield-capacity-3"}, 3000)
}
