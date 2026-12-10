local T = require("prototypes.tech-icons")
local cma = require("prototypes.cma")
-- Schilde: Schild-Akkus (laden nur aus ueberschuessigem Strom, geben nichts ab) bilden den Schiffsakku.
-- Schildgeneratoren decken je einen Kreis ab und bekommen ihren Anteil aus dem Schiffsakku (scripts/shields.lua).
-- Upgrades: Schildkapazitaet und Schildreichweite (je 3 Stufen), grosser Schild-Kondensator.

local acc = data.raw["accumulator"]["accumulator"]
local BLUE = {r = 0.45, g = 0.7, b = 1, a = 1}

-- Grafiken aus CMA Graphics (CC0, User 2026-12-03): Schildgenerator = Field Emitter Mk2 mit blauem Leuchten,
-- Schild-Akku = Capacitor Bank Mk1, Schild-Kondensator = Capacitor Bank Mk3 (Leuchten steigt beim Laden).
local GEN = cma.machine("field-emitter", {variant = "mk2", direction = "north", size = 3, glow = BLUE, rod = true})
local BAT = {
  ["nh-shield-battery"] = cma.machine("capacitor-bank", {variant = "mk1", size = 2}),
  ["nh-shield-capacitor"] = cma.machine("capacitor-bank", {variant = "mk3", size = 3})
}
local ICON = {["nh-shield-generator"] = GEN.icon, ["nh-shield-battery"] = BAT["nh-shield-battery"].icon,
  ["nh-shield-capacitor"] = BAT["nh-shield-capacitor"].icon}

-- Schild-Akku: Akku mit Ladung nur aus Ueberschuss (tertiaer), gibt nichts ins Netz.
local function battery(name, size, capacity, input, scale)
  local b = table.deepcopy(acc)
  local G = BAT[name]
  b.name = name
  b.icon = nil
  b.icons = {{icon = G.icon, icon_size = 64}}
  b.minable = {mining_time = 0.3, result = name}
  -- Schild-Akku (2×2) ersetzt einen normalen Akku per Drüberbauen und umgekehrt (QoL 2026-12-06); der 3×3-Kondensator
  -- hat kein gleich großes Gegenstück
  b.fast_replaceable_group = size == 2 and (acc.fast_replaceable_group or "accumulator") or nil
  b.next_upgrade = nil
  local h = size / 2
  b.collision_box = {{-h + 0.1, -h + 0.1}, {h - 0.1, h - 0.1}}
  b.selection_box = {{-h, -h}, {h, h}}
  b.energy_source = {type = "electric", buffer_capacity = capacity, usage_priority = "tertiary",
    input_flow_limit = input, output_flow_limit = "0W"}
  local back = {layers = {}}
  for _, l in pairs(G.working.layers) do
    local c = table.deepcopy(l)
    c.run_mode = "backward"
    back.layers[#back.layers + 1] = c
  end
  b.chargable_graphics = {
    picture = G.idle_sprite,
    charge_animation = G.working,
    charge_cooldown = 30,
    discharge_animation = back,
    discharge_cooldown = 60
  }
  b.water_reflection = nil
  return b
end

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
    icons = {{icon = GEN.icon, icon_size = 64}},
    flags = {"placeable-neutral", "player-creation"},
    minable = {mining_time = 0.3, result = "nh-shield-generator"},
    max_health = 400,
    corpse = "radar-remnants",
    dying_explosion = "radar-explosion",
    collision_box = {{-1.4, -1.4}, {1.4, 1.4}},
    selection_box = {{-1.5, -1.5}, {1.5, 1.5}},
    drawing_box_vertical_extension = 4,  -- hoher Turm (cma_rod): nicht abschneiden, wenn der Fuß außerhalb des Bildes ist
    damaged_trigger_effect = acc.damaged_trigger_effect,
    -- Puffer = Schildladung (scripts/shields.lua show_charge, Info-Fenster zeigt den Schild); Zufluss = Eigenbedarf
    energy_source = {type = "electric", buffer_capacity = "200kJ", usage_priority = "secondary-input",
      input_flow_limit = "100kW", output_flow_limit = "0W"},
    energy_production = "0W",
    energy_usage = "100kW",
    gui_mode = "none",
    animation = GEN.working,
    continuous_animation = true,
    impact_category = "metal"
  }
}

local function item(name, icon, order, stack)
  return {type = "item", name = name, icons = {{icon = ICON[name], icon_size = 64}}, subgroup = "defensive-structure",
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

-- Schildgenerator-Turm statt persönlichem Schild (QoL 2026-12-06), tools/gfx/hue_icon.py tech_from_sprite
local SHIELD = "__nomad-hive__/graphics/cma/icons/field-emitter-mk2-tech.png"
local function tech(name, icons, effects, prerequisites, count, packs)
  return {
    type = "technology", name = name,
    icons = icons,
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
  tech("nh-shield-generator", T.big(SHIELD),
    {{type = "unlock-recipe", recipe = "nh-shield-generator"}, {type = "unlock-recipe", recipe = "nh-shield-battery"}},
    {"electric-energy-accumulators", "low-density-structure", "space-science-pack", "nh-hive-analysis"}, 500)
}

-- Schilde von Anfang an (Einstellung nh-shields-start): Rezepte ab Start, aus frühen Teilen, ohne Hive-Daten. Die
-- Forschung bleibt als Voraussetzung der Upgrades, ohne eigene Voraussetzungen; das Skript erforscht sie (control.lua).
if settings.startup["nh-shields-start"] and settings.startup["nh-shields-start"].value then
  local function set(name, ingredients)
    local r = data.raw.recipe[name]
    r.enabled = true
    r.ingredients = {}
    for _, i in pairs(ingredients) do r.ingredients[#r.ingredients + 1] = {type = "item", name = i[1], amount = i[2]} end
  end
  set("nh-shield-generator", {{"radar", 1}, {"electronic-circuit", 10}, {"steel-plate", 10}, {"copper-cable", 20}})
  set("nh-shield-battery", {{"steel-plate", 10}, {"electronic-circuit", 5}, {"copper-plate", 10}})
  local t = data.raw.technology["nh-shield-generator"]
  t.prerequisites = nil
  t.unit = {count = 10, ingredients = {{"automation-science-pack", 1}}, time = 10}
  t.hidden = true
end

-- Upgrades in Stufen (Wirkung im Skript: Anzahl erforschter Stufen).
for level = 1, 3 do
  local prev = level > 1 and {"nh-shield-capacity-" .. (level - 1)} or {"nh-shield-generator"}
  data:extend{
    tech("nh-shield-capacity-" .. level, T.with(T.big(SHIELD), "capacity"),
      {{type = "nothing", effect_description = {"nomad-hive.effect-shield-capacity", "25"}}}, prev, 500 * level)
  }
  local prev_r = level > 1 and {"nh-shield-radius-" .. (level - 1)} or {"nh-shield-generator"}
  data:extend{
    tech("nh-shield-radius-" .. level, T.with(T.big(SHIELD), "range"),
      {{type = "nothing", effect_description = {"nomad-hive.effect-shield-radius", "2"}}}, prev_r, 500 * level)
  }
  -- Schildverbund (User, 2026-12-05): viele Generatoren auf einem Schiff vertragen mehr Überlast (shields.overload_limit)
  local prev_g = level > 1 and {"nh-shield-grid-" .. (level - 1)} or {"nh-shield-capacity-1"}
  data:extend{
    tech("nh-shield-grid-" .. level, T.with(T.big(SHIELD), "count"),
      {{type = "nothing", effect_description = {"nomad-hive.effect-shield-grid", "2", "10"}}}, prev_g, 600 * level)
  }
end

-- Schild-Neustart (User, 2026-12-05: „Überlastungszeit am Anfang 15 s, am Schluss 5 s, 10 Upgrade-Forschungen“):
-- je Stufe 1 s kürzer (shields.down_time). Ab Stufe 6 zusätzlich die drei Planetenpakete.
local LATE_PACKS = table.deepcopy(BASE_PACKS)
for _, p in pairs{"metallurgic-science-pack", "electromagnetic-science-pack", "agricultural-science-pack"} do
  LATE_PACKS[#LATE_PACKS + 1] = {p, 1}  -- Space Age ist Pflicht
end
-- User 2026-12-06: „gegen Schluss teurer, ab Stufe 5 Hive-Wissenschaft“ → Menge wächst mit Stufe^1,6 (300 … ~12000),
-- ab Stufe 6 zusätzlich Hive-Pakete (Einstellung nh-hive-science aus → data-final-fixes nimmt sie wieder heraus).
local HIVE_PACKS = table.deepcopy(LATE_PACKS)
HIVE_PACKS[#HIVE_PACKS + 1] = {"nh-hive-science-pack", 1}
for level = 1, 10 do
  local prev = level > 1 and {"nh-shield-reboot-" .. (level - 1)} or {"nh-shield-generator"}
  data:extend{
    tech("nh-shield-reboot-" .. level, T.with(T.big(SHIELD), "speed"),
      {{type = "nothing", effect_description = {"nomad-hive.effect-shield-reboot", "1"}}}, prev,
      math.floor(300 * level ^ 1.6 / 50 + 0.5) * 50, level > 5 and HIVE_PACKS or nil)
  }
end

-- Schild-Nachladen im Kampf (User 2026-12-10: „Obergrenze, durch Forschung langsam erhöht“): je Stufe Laderate der
-- Schild-Akkus im Kampf +20 %, Höchstwert je Schiff +0,5 MW (config.SHIELD_FIGHT_CHARGE). Stufe 4–5 mit Hive-Paketen.
for level = 1, 5 do
  local prev = level > 1 and {"nh-shield-charge-" .. (level - 1)} or {"nh-shield-generator"}
  data:extend{
    tech("nh-shield-charge-" .. level, T.with(T.item(ICON["nh-shield-battery"]), "speed"),
      {{type = "nothing", effect_description = {"nomad-hive.effect-shield-charge", "20", "0,5"}}}, prev,
      math.floor(400 * level ^ 1.6 / 50 + 0.5) * 50, level > 3 and HIVE_PACKS or nil)
  }
end

data:extend{
  tech("nh-shield-capacitor", T.with(T.big(SHIELD), "battery"),
    {{type = "unlock-recipe", recipe = "nh-shield-capacitor"}}, {"nh-shield-capacity-3"}, 3000)
}

-- Schildblase (User, 2026-12-03: „Selbst erzeugen, ausbauen“): eigene Grafiken aus tools/gfx/shield_bubble.py, weiß,
-- das Skript färbt per tint. Blase = 16 Bilder Schimmer (Schleife), Welle = Treffer, Zerfall = Schild fällt aus.
local function anim(name, file, size, frames, speed)
  return {type = "animation", name = name, filename = "__nomad-hive__/graphics/shield/" .. file,
    width = size, height = size, frame_count = frames, line_length = 4, animation_speed = speed, scale = 0.5,
    flags = {"no-crop"}}
end
data:extend{
  anim("nh-shield-bubble", "bubble.png", 512, 16, 0.12),
  anim("nh-shield-ripple", "ripple.png", 256, 12, 0.5),
  anim("nh-shield-collapse", "collapse.png", 512, 16, 0.35),
}
