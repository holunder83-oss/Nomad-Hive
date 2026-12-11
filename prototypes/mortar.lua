-- Mauerbrecher-Moerser: ungenau, Granate im Bogen (ueber Mauern hinweg), hoher Schaden an Mauern/Toren,
-- wenig an allem anderen. Schaden macht das Skript (scripts/mortar.lua), weil nur Mauern viel abbekommen sollen.
-- Zwei Granaten-Varianten: Spieler (`nh-mortar`) und Hive (`nh-mortar-hive`), damit das Skript weiss, wer schiesst.

local function shell(name, effect)
  local p = table.deepcopy(data.raw["artillery-projectile"]["artillery-projectile"])
  p.name = name
  p.reveal_map = false
  p.picture.scale = 0.35
  p.shadow.scale = 0.35
  p.action = {
    type = "direct",
    action_delivery = {
      type = "instant",
      target_effects = {
        {type = "script", effect_id = effect},
        {type = "create-entity", entity_name = "big-explosion"},
        {type = "create-entity", entity_name = "small-scorchmark-tintable", check_buildability = true}
      }
    }
  }
  p.final_action = nil
  return p
end

local turret = table.deepcopy(data.raw["ammo-turret"]["gun-turret"])
turret.name = "nh-breaker-mortar"
-- Mauer unten links + Granate unten rechts (QoL 2026-12-11: sah aus wie ein orangefarbenes Gatling-Geschütz)
turret.icons = {{icon = "__base__/graphics/icons/gun-turret.png", icon_size = 64, tint = {r = 1, g = 0.6, b = 0.3}},
  {icon = "__base__/graphics/icons/wall.png", icon_size = 64, scale = 0.25, shift = {-8, 8}, floating = true},
  {icon = "__base__/graphics/icons/artillery-shell.png", icon_size = 64, scale = 0.3, shift = {8, 8},
    tint = {r = 1, g = 0.6, b = 0.3}, floating = true}}
turret.icon = nil
turret.minable = {mining_time = 0.5, result = "nh-breaker-mortar"}
turret.max_health = 500
turret.attack_parameters = table.deepcopy(turret.attack_parameters)
turret.attack_parameters.ammo_categories = {"nh-mortar"}
turret.attack_parameters.ammo_category = nil
turret.attack_parameters.cooldown = 240
turret.attack_parameters.range = 30
turret.attack_parameters.min_range = 8
turret.attack_parameters.turn_range = nil
turret.automated_ammo_count = 5

data:extend{
  {type = "ammo-category", name = "nh-mortar"},
  shell("nh-mortar-shell", "nh-mortar"),
  shell("nh-mortar-shell-hive", "nh-mortar-hive"),
  turret,
  {
    type = "item",
    name = "nh-breaker-mortar",
    icons = turret.icons,
    subgroup = "turret",
    order = "b[turret]-a[gun-turret]-z[nh-breaker-mortar]",
    place_result = "nh-breaker-mortar",
    stack_size = 10,
    weight = 50 * 1000
  },
  {
    type = "ammo",
    name = "nh-breaker-shell",
    icons = {{icon = "__base__/graphics/icons/artillery-shell.png", tint = {r = 1, g = 0.6, b = 0.3}}},
    ammo_category = "nh-mortar",
    ammo_type = {
      target_type = "position",
      action = {
        type = "direct",
        action_delivery = {
          type = "artillery",
          projectile = "nh-mortar-shell",
          starting_speed = 1,
          direction_deviation = 0.3,
          range_deviation = 0.3,
          source_effects = {type = "create-explosion", entity_name = "artillery-cannon-muzzle-flash"}
        }
      }
    },
    magazine_size = 1,
    subgroup = "ammo",
    order = "d[explosive-cannon-shell]-z[nh-breaker-shell]",
    stack_size = 50,
    weight = 10 * 1000
  },
  {
    type = "recipe",
    name = "nh-breaker-mortar",
    enabled = false,
    energy_required = 10,
    ingredients = {
      {type = "item", name = "steel-plate", amount = 20},
      {type = "item", name = "iron-gear-wheel", amount = 10},
      {type = "item", name = "explosives", amount = 10}
    },
    results = {{type = "item", name = "nh-breaker-mortar", amount = 1}}
  },
  {
    type = "recipe",
    name = "nh-breaker-shell",
    enabled = false,
    energy_required = 4,
    ingredients = {
      {type = "item", name = "steel-plate", amount = 2},
      {type = "item", name = "explosives", amount = 2}
    },
    results = {{type = "item", name = "nh-breaker-shell", amount = 1}}
  },
  {
    type = "technology",
    name = "nh-breaker-mortar",
    -- Bogenschuss = Artillerie-Bild, Mauer + Granate wie am Item (QoL 2026-12-11: sonst gleich wie „Artillerie“)
    icons = {{icon = "__base__/graphics/technology/artillery.png", icon_size = 256},
      {icon = "__base__/graphics/icons/wall.png", icon_size = 64, scale = 0.8, shift = {-44, 44}, floating = true},
      {icon = "__base__/graphics/icons/artillery-shell.png", icon_size = 64, scale = 0.8, shift = {44, 44},
        tint = {r = 1, g = 0.6, b = 0.3}, floating = true}},
    effects = {
      {type = "unlock-recipe", recipe = "nh-breaker-mortar"},
      {type = "unlock-recipe", recipe = "nh-breaker-shell"}
    },
    prerequisites = {"explosives", "military-2"},
    unit = {
      count = 150,
      ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}},
      time = 30
    }
  }
}
