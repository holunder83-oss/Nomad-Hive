local T = require("prototypes.tech-icons")
-- Aufklärungssatellit (Wunsch des Users): Das Satelliten-Silo auf einem Schiff schickt ihn zu jedem freigeschalteten
-- Ort (User, 2026-12-03: Reisezeit und Treibstoff nach Entfernung, per Fenster oder Logik-Netz). Er gibt dauerhafte
-- Live-Sicht (verstecktes Radar nh-satellite-eye), ortet Hive-Kolonien und meldet Hive-Schiffe. Keine Lebensdauer;
-- verloren nur, wenn die Wachstation eines Hive-Orts ihn abschießt oder die Oberfläche gelöscht wird.

local PURPLE = {r = 0.75, g = 0.45, b = 1}
local EMPTY = {filename = "__core__/graphics/empty.png", size = 1, direction_count = 1}

-- Satelliten-Silo: Kiste (Skript liest das Inventar), Bild aus CMA Graphics (siehe unten).
local launcher = table.deepcopy(data.raw["container"]["steel-chest"])
launcher.name = "nh-satellite-launcher"
launcher.icon = nil
launcher.icons = {
  {icon = "__nomad-hive__/graphics/cma/icons/orbital-receiver-mk2.png", icon_size = 64},
  {icon = "__base__/graphics/icons/satellite.png", tint = PURPLE, scale = 0.3, shift = {8, 8}}
}
launcher.minable = {mining_time = 0.5, result = "nh-satellite-launcher"}
launcher.inventory_size = 10
launcher.fast_replaceable_group = nil
launcher.next_upgrade = nil
launcher.max_health = 500
launcher.surface_conditions = {{property = "pressure", min = 0, max = 0}}
launcher.collision_box = {{-1.35, -1.35}, {1.35, 1.35}}
launcher.selection_box = {{-1.5, -1.5}, {1.5, 1.5}}
launcher.open_sound = data.raw["rocket-silo"]["rocket-silo"].open_sound or launcher.open_sound
launcher.close_sound = data.raw["rocket-silo"]["rocket-silo"].close_sound or launcher.close_sound
-- Bild: Orbital Receiver Mk2 aus CMA Graphics (CC0, User 2026-12-03), von 4x4 auf 3x3 verkleinert; als Kiste
-- nur das stehende Bild.
local RECEIVER = require("prototypes.cma").machine("orbital-receiver", {variant = "mk2", size = 3})
launcher.picture = RECEIVER.idle_sprite
-- Logik-Anschluss (Ziel = Orts-Signal, S > 0 = Start); gibt wie jede Kiste ihren Inhalt aus.
launcher.circuit_connector = circuit_connector_definitions.create_vector(universal_connector_template,
  {{variation = 26, main_offset = util.by_pixel(36, 30), shadow_offset = util.by_pixel(40, 34), show_shadow = true}})
launcher.circuit_wire_max_distance = 9

-- Zwei unsichtbare Tanks in den unteren Ecken des Silos nehmen Triebwerks-Treibstoff und Oxidator auf (Rohr von
-- unten anschließen). Das Skript setzt sie zum Silo dazu (scripts/satellites.lua) und entfernt sie mit ihm.
local function port(name, fluid)
  local fluid_icon = require("prototypes.first-icon")(data.raw.fluid[fluid])
  local t = table.deepcopy(data.raw["storage-tank"]["storage-tank"])
  t.name = name
  t.icons = {{icon = "__nomad-hive__/graphics/cma/icons/orbital-receiver-mk2.png", icon_size = 64}, {icon = fluid_icon.icon, icon_size = fluid_icon.icon_size,
    scale = 0.3, shift = {8, 8}}}
  t.icon = nil
  t.hidden = true
  t.flags = {"not-on-map", "not-blueprintable", "not-deconstructable", "not-upgradable", "not-in-kill-statistics",
    "placeable-neutral"}
  t.minable = nil
  t.selectable_in_game = false
  t.collision_box = {{-0.3, -0.3}, {0.3, 0.3}}
  t.selection_box = {{-0.5, -0.5}, {0.5, 0.5}}
  t.collision_mask = {layers = {}}
  t.fluid_box = {volume = 2000, filter = fluid, pipe_covers = pipecoverspictures(),
    pipe_connections = {{direction = defines.direction.south, position = {0, 0}}}}
  t.window_bounding_box = {{0, 0}, {0, 0}}
  t.pictures = nil
  t.circuit_connector = nil
  t.circuit_wire_max_distance = 0
  t.corpse = nil
  t.dying_explosion = nil
  t.fast_replaceable_group = nil
  t.next_upgrade = nil
  t.surface_conditions = nil
  t.water_reflection = nil
  return t
end
data:extend{port("nh-silo-port-fuel", "thruster-fuel"), port("nh-silo-port-oxidizer", "thruster-oxidizer")}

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
eye.max_distance_of_nearby_sector_revealed = 3
eye.pictures = EMPTY
eye.integration_patch = nil
eye.water_reflection = nil
eye.working_sound = nil
eye.radius_minimap_visualisation_color = nil
eye.connects_to_other_radars = false
eye.corpse = nil
eye.dying_explosion = nil
eye.damaged_trigger_effect = nil

-- Augen je Stufe (Live-Radius lässt sich nur beim Laden festlegen): Optik 1–4 (Live-Radius 3/4/6/8 Chunks) ×
-- Weitwinkel 1–3 (langsamer Sektor-Scan über 40 Chunks, Stufe 2/3 doppelt/vierfach so schnell).
-- Name nh-satellite-eye-<optik>-<scan>; scripts/satellites.lua tauscht das Auge nach Forschung.
local OPTICS = {3, 4, 6, 8}
local SCAN = {"20MJ", "10MJ", "5MJ"}
local eyes = {}
for o, live in ipairs(OPTICS) do
  for s, per in ipairs(SCAN) do
    local e = table.deepcopy(eye)
    e.name = "nh-satellite-eye-" .. o .. "-" .. s
    e.max_distance_of_nearby_sector_revealed = live
    e.max_distance_of_sector_revealed = 40
    e.energy_usage = "300kW"
    e.energy_per_sector = per
    e.energy_per_nearby_scan = "1J"
    eyes[#eyes + 1] = e
  end
end
data:extend(eyes)

local CONTROL_ICON = {{icon = "__base__/graphics/icons/satellite.png", tint = PURPLE}}

-- Forschungen: Optik, Antrieb, Weitwinkel, Signalanalyse.
-- Wirkung im Tooltip (die Forschungen wirken per Skript): Wert je Stufe.
local EFFECT_VALUE = {
  ["nh-sat-optics"] = function(l) return tostring(OPTICS[l + 1]) end,
  ["nh-sat-drive"] = function(l) return ({"33", "50", "67", "75", "80"})[l], ({40, 70, 110, 160, 220})[l] .. "" end,
  ["nh-sat-fuel"] = function(l) return ({"20", "35", "50"})[l] end,
  ["nh-sat-scan"] = function(l) return tostring(math.floor(2 ^ l)) end,
  ["nh-sat-signal"] = function(l) return "10" end
}
local function sat_tech(name, level, count, prereq, constant)
  return {
    type = "technology",
    name = name .. "-" .. level,
    icons = T.with(T.item("__base__/graphics/icons/satellite.png", PURPLE), constant),
    effects = {{type = "nothing", icons = {{icon = "__base__/graphics/icons/satellite.png", icon_size = 64, tint = PURPLE}},
      effect_description = {"nomad-hive.effect-" .. name, EFFECT_VALUE[name](level)}}},
    prerequisites = {prereq},
    unit = {
      count = count,
      ingredients = {
        {"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1},
        {"space-science-pack", 1}
      },
      time = 30
    },
    upgrade = true
  }
end
local techs = {}
-- Optik = Reichweite der Live-Sicht, Antrieb = Fluggeschwindigkeit, Weitwinkel = Scan-Tempo, Signal = Entdeckung,
-- Treibstoff-Effizienz = weniger Treibstoff je Start (User, 2026-12-03: „schneller, weniger Treibstoff“).
for _, t in pairs{{"nh-sat-optics", 3, "range"}, {"nh-sat-drive", 5, "movement-speed"},
  {"nh-sat-scan", 2, "speed"}, {"nh-sat-signal", 2, "map-zoom"}, {"nh-sat-fuel", 3, "capacity"}} do
  for level = 1, t[2] do
    techs[#techs + 1] = sat_tech(t[1], level, 400 * level, level == 1 and "nh-recon-satellite" or (t[1] .. "-" .. (level - 1)), t[3])
  end
end
data:extend(techs)

data:extend{
  launcher,
  eye,
  {
    type = "selection-tool",
    name = "nh-satellite-control",
    icons = CONTROL_ICON,
    subgroup = "spawnables",
    order = "z[nomad-hive]-b[satellite-control]",
    stack_size = 1,
    flags = {"only-in-cursor", "not-stackable", "spawnable"},
    hidden = true,
    select = {border_color = {r = 0.75, g = 0.45, b = 1}, cursor_box_type = "entity", mode = {"nothing"}},
    alt_select = {border_color = {r = 0.75, g = 0.45, b = 1}, cursor_box_type = "entity", mode = {"nothing"}}
  },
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
    icons = T.item("__base__/graphics/icons/satellite.png", PURPLE),
    effects = {
      {type = "unlock-recipe", recipe = "nh-satellite-launcher"},
      {type = "unlock-recipe", recipe = "nh-recon-satellite"}
    },
    prerequisites = {"nh-hive-analysis", "space-platform"},
    unit = {
      count = 500,
      ingredients = {
        {"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1},
        {"space-science-pack", 1}
      },
      time = 30
    }
  }
}

-- Satellit mit Clusterbombe (User, 2026-12-03: „die Bombe ist ein Einmal-Ding pro Satellit. Die Clusterbombe von
-- Nomad (Orbitalkanone) + Satellit = Satellit mit Bombe“). Eigenes Item nh-recon-satellite-bomb; gestartet wird er
-- wie ein normaler Satellit und kann seine Bombe genau einmal abwerfen (Zielwerkzeug nh-sat-bomb-target, Ziel im
-- Sichtbereich). Danach bleibt er als normaler Satellit. Ohne Nomad ein Ersatzrezept aus Clustergranaten.
local BOMB_ICONS = {
  {icon = "__base__/graphics/icons/satellite.png", tint = PURPLE},
  {icon = "__base__/graphics/icons/cluster-grenade.png", scale = 0.3, shift = {8, 8}}
}
local function boom(radius, damage)
  return {type = "nested-result", action = {type = "area", radius = radius, force = "not-same",
    action_delivery = {type = "instant", target_effects = {
      {type = "damage", damage = {amount = damage, type = "explosion"}},
      {type = "damage", damage = {amount = damage / 2, type = "physical"}}
    }}}}
end
local bomblet = table.deepcopy(data.raw.projectile["grenade"])
bomblet.name = "nh-sat-bomblet"
bomblet.localised_name = {"entity-name.nh-projectile"}
bomblet.action = {{type = "direct", action_delivery = {type = "instant", target_effects = {
  {type = "create-entity", entity_name = "big-explosion"},
  {type = "create-entity", entity_name = "medium-scorchmark-tintable", check_buildability = true},
  {type = "invoke-tile-trigger", repeat_count = 1},
  boom(5, 500)
}}}}
bomblet.light = nil

local shell = table.deepcopy(data.raw["artillery-projectile"]["artillery-projectile"])
shell.name = "nh-sat-cluster-shell"
shell.localised_name = {"item-name.nh-recon-satellite-bomb"}
shell.picture = {filename = "__base__/graphics/icons/cluster-grenade.png", size = 64, scale = 0.6}
shell.shadow = nil
shell.chart_picture = nil
shell.reveal_map = false
shell.action = {type = "direct", action_delivery = {type = "instant", target_effects = {
  {type = "create-entity", entity_name = "big-artillery-explosion"},
  {type = "create-entity", entity_name = "medium-scorchmark-tintable", check_buildability = true},
  boom(8, 1000),
  {type = "nested-result", action = {type = "cluster", cluster_count = 20, distance = 12, distance_deviation = 10,
    action_delivery = {type = "projectile", projectile = "nh-sat-bomblet", direction_deviation = 0.6,
      starting_speed = 0.3, starting_speed_deviation = 0.3}}}
}}}
shell.final_action = nil

-- Ersatzrezept ohne Nomad; mit Nomad ersetzt data-updates.lua die Zutaten durch Satellit + Orbital-Clusterbombe
-- (Nomad legt sie erst in data-updates an).
local bomb_ingredients = {
  {type = "item", name = "nh-recon-satellite", amount = 1},
  {type = "item", name = "cluster-grenade", amount = 40},
  {type = "item", name = "explosives", amount = 200},
  {type = "item", name = "rocket", amount = 1}
}
local bomb_prereq = {"nh-sat-drive-2", "military-4"}

data:extend{
  bomblet, shell,
  {
    type = "item",
    name = "nh-recon-satellite-bomb",
    icons = BOMB_ICONS,
    subgroup = "space-platform",
    order = "z[nomad-hive]-b[recon-satellite]-b[bomb]",
    stack_size = 1,
    weight = 1000 * 1000
  },
  {
    type = "recipe",
    name = "nh-recon-satellite-bomb",
    enabled = false,
    energy_required = 30,
    ingredients = bomb_ingredients,
    results = {{type = "item", name = "nh-recon-satellite-bomb", amount = 1}}
  },
  {
    type = "selection-tool",
    name = "nh-sat-bomb-target",
    icons = BOMB_ICONS,
    subgroup = "spawnables",
    order = "z[nomad-hive]-b[sat-bomb-target]",
    stack_size = 1,
    flags = {"only-in-cursor", "not-stackable", "spawnable"},
    hidden = true,
    select = {border_color = {r = 1, g = 0.3, b = 0.2}, cursor_box_type = "not-allowed", mode = {"nothing"}},
    alt_select = {border_color = {r = 1, g = 0.3, b = 0.2}, cursor_box_type = "not-allowed", mode = {"nothing"}}
  },
  {
    type = "technology",
    name = "nh-sat-cluster-bomb",
    icons = T.with(T.item("__base__/graphics/icons/satellite.png", PURPLE), "damage"),
    effects = {{type = "unlock-recipe", recipe = "nh-recon-satellite-bomb"}},
    prerequisites = bomb_prereq,
    unit = {
      count = 1500,
      ingredients = {
        {"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1},
        {"military-science-pack", 1}, {"utility-science-pack", 1}, {"space-science-pack", 1}
      },
      time = 45
    }
  }
}
