-- Häuser für Dörfer und Städte (Siedlungen, User 2026-12-07; Bauplan docs/plan-siedlungen.md).
-- Bilder aus tools/gfx/houses.py (graphics/town/, Maße prototypes/town-sprites.lua), je Art 4 Farbvarianten.
-- Je Bewohner eine eigene Fassung: civil (Zivil-Force), hive (von der Hive besetzt: lila getönt) und die drei
-- ERM-Rassen (getönt). Name nh-town-<art>-<bewohner>. Die Annahmestelle der Zivilisten (Liefervertrag) ist ein
-- Container nh-town-depot.
local SP = require("prototypes.town-sprites")
local G = "__nomad-hive__/graphics/town/"
local VARIANTS = 4

local HEALTH = {hut = 350, house = 600, apartment = 1500, warehouse = 1200, hall = 4000, tower = 900, depot = 1500}
local OWNERS = {
  civil = nil,
  -- leichte Tönung (User: „alles lila“ war zu viel): Farbvarianten der Häuser bleiben erkennbar
  hive = {r = 0.90, g = 0.82, b = 1.00},
  zerg = {r = 0.95, g = 0.84, b = 0.90},
  toss = {r = 1.00, g = 0.97, b = 0.86},
  redarmy = {r = 1.00, g = 0.84, b = 0.80},
}
local OWNER_LIST = {"civil", "hive", "zerg", "toss", "redarmy"}

local function pictures(kind, tint)
  local s = SP[kind]
  local list = {}
  for n = 1, VARIANTS do
    list[n] = {layers = {
      {filename = G .. kind .. "-" .. n .. ".png", width = s.width, height = s.height, shift = s.shift, scale = 0.5,
        tint = tint},
      {filename = G .. kind .. "-shadow-" .. n .. ".png", width = s.shadow.width, height = s.shadow.height,
        shift = s.shadow.shift, scale = 0.5, draw_as_shadow = true},
    }}
  end
  return list
end

local function boxes(kind)
  local s = SP[kind]
  local hw, hd = s.w / 2, s.d / 2
  return {{-hw + 0.15, -hd + 0.15}, {hw - 0.15, hd - 0.15}}, {{-hw, -hd}, {hw, hd}}
end

local out = {}
for kind in pairs(SP) do
  for _, owner in ipairs(OWNER_LIST) do
    local col, sel = boxes(kind)
    out[#out + 1] = {
      type = "simple-entity-with-force",
      name = "nh-town-" .. kind .. "-" .. owner,
      localised_name = {"entity-name.nh-town-" .. kind},
      localised_description = {"entity-description.nh-town-owner-" .. owner},
      icons = {{icon = G .. "icons/" .. kind .. ".png", icon_size = 64, tint = OWNERS[owner]}},
      flags = {"placeable-neutral", "player-creation", "not-blueprintable", "not-deconstructable"},
      hidden = true,
      max_health = HEALTH[kind],
      -- Hive-/Fraktions-Häuser sind Ziele (Missionen „zerstören“), Zivil-Häuser greift die Hive an (Verteidigen)
      is_military_target = true,
      collision_box = col,
      selection_box = sel,
      render_layer = "object",
      map_color = owner == "civil" and {r = 0.75, g = 0.55, b = 0.40} or {r = 0.60, g = 0.30, b = 0.70},
      dying_explosion = HEALTH[kind] >= 1500 and "big-explosion" or "medium-explosion",
      corpse = "big-remnants",
      pictures = pictures(kind, OWNERS[owner]),
      resistances = {{type = "fire", percent = 40}, {type = "poison", percent = 80}},
    }
  end
end

-- Annahmestelle für Lieferverträge (Zivil): Container, Spieler legen Waren hinein (Stufe 3 des Bauplans)
local col, sel = boxes("depot")
local depot = pictures("depot")[1]
out[#out + 1] = {
  type = "container",
  name = "nh-town-depot",
  icon = G .. "icons/depot.png", icon_size = 64,
  flags = {"placeable-neutral", "player-creation", "not-blueprintable", "not-deconstructable"},
  hidden = true,
  max_health = HEALTH.depot,
  inventory_size = 80,
  collision_box = col,
  selection_box = sel,
  picture = depot,
  map_color = {r = 0.95, g = 0.80, b = 0.20},
  circuit_wire_max_distance = 9,
}

-- Stadtbewohner (User 2026-12-07: „Sind die Städte belebt?“): Figuren in bunter Kleidung, laufen per
-- wander-Befehl durch die Gassen (scripts/towns.lua). Force nh-civil, harmlos (Fäuste, 1 Schaden).
local character = data.raw["character"]["character"]
local character_icon = require("prototypes.first-icon")(character)
local look = character.animations[1]
local CLOTHES = {{r = 0.85, g = 0.30, b = 0.25}, {r = 0.25, g = 0.45, b = 0.80}, {r = 0.35, g = 0.65, b = 0.30},
  {r = 0.85, g = 0.70, b = 0.25}, {r = 0.60, g = 0.35, b = 0.65}, {r = 0.85, g = 0.85, b = 0.80}}
local function dressed(anim, col)
  local copy = table.deepcopy(anim)
  local function apply(layer)
    if layer.layers then
      for _, l in pairs(layer.layers) do apply(l) end
    elseif layer.apply_runtime_tint then
      layer.apply_runtime_tint = nil
      layer.tint = col
    end
  end
  apply(copy)
  return copy
end
for i, col in ipairs(CLOTHES) do
  out[#out + 1] = {
    type = "unit",
    name = "nh-town-citizen-" .. i,
    localised_name = {"entity-name.nh-town-citizen"},
    localised_description = {"entity-description.nh-town-citizen"},
    icon = character_icon.icon, icon_size = character_icon.icon_size,
    flags = {"placeable-player", "placeable-off-grid", "not-repairable", "breaths-air"},
    hidden = true,
    subgroup = "enemies",
    max_health = 80,
    healing_per_tick = 0.02,
    collision_box = {{-0.2, -0.2}, {0.2, 0.2}},
    selection_box = {{-0.4, -1.4}, {0.4, 0.2}},
    damaged_trigger_effect = character.damaged_trigger_effect,
    attack_parameters = {
      type = "projectile", range = 0.8, cooldown = 90, ammo_category = "melee",
      ammo_type = {target_type = "entity", action = {type = "direct", action_delivery = {type = "instant",
        target_effects = {{type = "damage", damage = {amount = 1, type = "physical"}}}}}},
      animation = dressed(look.idle, col),
    },
    impact_category = "organic",
    vision_distance = 12,
    movement_speed = 0.045 + i * 0.004,
    distance_per_frame = 0.13,
    distraction_cooldown = 300,
    min_pursue_time = 60,
    max_pursue_distance = 5,
    dying_explosion = "blood-explosion-small",
    dying_sound = character.dying_sound,
    run_animation = dressed(look.running, col),
    ai_settings = {destroy_when_commands_fail = false, allow_try_return_to_spawner = false},
  }
end

data:extend(out)
