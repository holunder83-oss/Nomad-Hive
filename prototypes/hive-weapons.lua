-- Hive-Waffen (User, 2026-11-30: „sollte nur gefunden werden können, cool wenn man Hive-Waffen finden kann“):
-- keine Rezepte. Sie liegen in Hive-Tresoren der Missionen (scripts/missions.lua, Ziel „seize“).
-- Dazu der Tresor selbst: rote Kiste, unzerstörbar, wird eingenommen statt zerstört.

local RED = {r = 1, g = 0.3, b = 0.25, a = 1}

-- Alle Bild-Ebenen ausser Schatten/Licht rot (Kopie).
local function red(anim)
  local copy = table.deepcopy(anim)
  local function apply(layer)
    if type(layer) ~= "table" then return end
    if layer.layers then
      for _, l in pairs(layer.layers) do apply(l) end
    elseif layer.filename or layer.filenames or layer.stripes then
      if not (layer.draw_as_shadow or layer.draw_as_glow or layer.draw_as_light) then layer.tint = RED end
    else
      for _, v in pairs(layer) do apply(v) end
    end
  end
  apply(copy)
  return copy
end

local function scaled(sprite, k)
  local copy = table.deepcopy(sprite)
  local function apply(layer)
    if type(layer) ~= "table" then return end
    if layer.layers then
      for _, l in pairs(layer.layers) do apply(l) end
    elseif layer.filename then
      layer.scale = (layer.scale or 1) * k
      if layer.shift then layer.shift = {layer.shift[1] * k, layer.shift[2] * k} end
      if not layer.draw_as_shadow then layer.tint = RED end
    end
  end
  apply(copy)
  return copy
end

local function retint(e)
  for _, key in pairs{"graphics_set", "folded_animation", "preparing_animation", "prepared_animation",
    "attacking_animation", "folding_animation", "ending_attack_animation", "starting_attack_animation",
    "energy_glow_animation", "base_picture"} do
    if e[key] then e[key] = red(e[key]) end
  end
end

local function weapon(base_type, base_name, name, order, tune)
  local e = table.deepcopy(data.raw[base_type][base_name])
  e.name = name
  e.minable = {mining_time = 0.5, result = name}
  if e.icons then
    e.icons = table.deepcopy(e.icons)
    for _, i in pairs(e.icons) do i.tint = RED end
  else
    e.icons = {{icon = e.icon, icon_size = e.icon_size or 64, tint = RED}}
  end
  e.icon = nil
  -- Drüberbauen tauscht Original und Hive-Version (QoL 2026-12-06); Original ohne Gruppe bekommt seinen Namen
  local orig = data.raw[base_type][base_name]
  orig.fast_replaceable_group = orig.fast_replaceable_group or base_name
  e.fast_replaceable_group = orig.fast_replaceable_group
  e.next_upgrade = nil
  e.map_color = {r = 0.85, g = 0.2, b = 0.15}
  retint(e)
  tune(e)
  return e, {
    type = "item",
    name = name,
    icons = e.icons,
    subgroup = "turret",
    order = "z[nomad-hive]-h[hive-weapon]-" .. order,
    place_result = name,
    stack_size = 10
  }
end

-- Hive-Gatling: doppelte Feuerrate (= doppelter Schaden), mehr Leben. Balance 2026-11-30: vorher zusätzlich
-- Schaden x1,5 und 1500 Leben (= 3-facher Schaden) – ein Tresor machte spätere Bodenmissionen zu leicht.
local gatling, gatling_item = weapon("ammo-turret", "gun-turret", "nh-hive-gatling", "a", function(e)
  e.max_health = 1000
  e.attack_parameters.cooldown = e.attack_parameters.cooldown / 2
  e.attack_parameters.range = e.attack_parameters.range + 4
end)

-- Hive-Laser: doppelter Schaden, grössere Reichweite (Balance 2026-11-30: vorher 2,5-fach, 1500 Leben).
local laser, laser_item = weapon("electric-turret", "laser-turret", "nh-hive-laser", "b", function(e)
  e.max_health = 1200
  e.attack_parameters.damage_modifier = 2 * (e.attack_parameters.damage_modifier or 1)
  e.attack_parameters.range = e.attack_parameters.range + 6
end)

-- ===== Weitere Hive-Waffen (User, 2026-12-04: „mach alle, mach sie noch ein bisschen spezieller“) =====
-- Jede hat eine Besonderheit, die man im Grundspiel nicht bekommt (Texte in locale/*/hive-weapons.cfg):
--   Schwarmwerfer (Raketen)  – feuert doppelt so schnell und verbraucht dabei nur jede zweite Rakete
--   Glutspeier (Flammen)     – eigener Brennstoffkern: füllt sich selbst mit Leichtöl nach (scripts/hive-weapons.lua)
--   Erdbrecher (Mörser)      – lädt sich selbst langsam mit Mauerbrecher-Granaten nach, weiter, schneller
--   Lanze (Railgun)          – jeder zweite Schuss kostet keine Munition, mehr Reichweite und Schaden
--   Sturmspule (Tesla)       – Kettenblitz springt doppelt so oft, mehr Schaden
--   Schildkern (Schild)      – doppelter Speicher, +4 Radius, lädt sich selbst ohne Akkus, hält mehr Überlast aus
-- Nur als Fund (Tresore, Missions-/Außenposten-Beute, Kreuzer-Wracks), keine Rezepte.
local extra = {}
local function add(e, item) extra[#extra + 1] = e extra[#extra + 1] = item end

if data.raw["ammo-turret"]["rocket-turret"] then
  add(weapon("ammo-turret", "rocket-turret", "nh-hive-rocket", "c", function(e)
    e.max_health = (e.max_health or 800) * 1.5
    local ap = e.attack_parameters
    ap.cooldown = ap.cooldown / 2
    ap.ammo_consumption_modifier = 0.5 * (ap.ammo_consumption_modifier or 1)
    ap.range = ap.range + 8
  end))
end

if data.raw["fluid-turret"]["flamethrower-turret"] then
  add(weapon("fluid-turret", "flamethrower-turret", "nh-hive-flamer", "d", function(e)
    e.max_health = (e.max_health or 1400) * 1.3
    local ap = e.attack_parameters
    ap.damage_modifier = 1.5 * (ap.damage_modifier or 1)
    ap.range = ap.range + 6
    if e.prepare_range then e.prepare_range = e.prepare_range + 6 end
  end))
end

if data.raw["ammo-turret"]["nh-breaker-mortar"] then
  add(weapon("ammo-turret", "nh-breaker-mortar", "nh-hive-mortar", "e", function(e)
    e.max_health = 1200
    -- Mörser nutzt das Gatling-Bild → Mauer + Granate wie beim Mauerbrecher, nur das Geschütz rot
    -- (QoL 2026-12-11: rote Granate allein war neben der Hive-Gatling kaum zu sehen)
    e.icons = {{icon = "__base__/graphics/icons/gun-turret.png", icon_size = 64, tint = RED},
      {icon = "__base__/graphics/icons/wall.png", icon_size = 64, scale = 0.25, shift = {-8, 8}, floating = true},
      {icon = "__base__/graphics/icons/artillery-shell.png", icon_size = 64, scale = 0.3, shift = {8, 8},
        tint = {r = 1, g = 0.6, b = 0.3}, floating = true}}
    local ap = e.attack_parameters
    ap.cooldown = math.floor(ap.cooldown * 0.6)
    ap.range = ap.range + 10
  end))
end

if data.raw["ammo-turret"]["railgun-turret"] then
  add(weapon("ammo-turret", "railgun-turret", "nh-hive-railgun", "f", function(e)
    e.max_health = (e.max_health or 2000) * 1.3
    local ap = e.attack_parameters
    ap.damage_modifier = 1.5 * (ap.damage_modifier or 1)
    ap.ammo_consumption_modifier = 0.5 * (ap.ammo_consumption_modifier or 1)
    ap.range = ap.range + 12
  end))
end

-- Tesla: eigene Kopien der Ketten-Auslöser mit doppelt so vielen Sprüngen.
if data.raw["electric-turret"]["tesla-turret"] then
  local e, item = weapon("electric-turret", "tesla-turret", "nh-hive-tesla", "g", function(e)
    e.max_health = (e.max_health or 1500) * 1.3
    local ap = e.attack_parameters
    ap.damage_modifier = 1.5 * (ap.damage_modifier or 1)
    ap.range = ap.range + 4
  end)
  local renamed = {}
  local function walk(t)
    if type(t) ~= "table" then return end
    if t.type == "chain" and type(t.chain) == "string" then
      local old = t.chain
      local src = data.raw["chain-active-trigger"] and data.raw["chain-active-trigger"][old]
      if src then
        local new = "nh-hive-" .. old
        if not renamed[old] then
          local c = table.deepcopy(src)
          c.name = new
          c.max_jumps = (c.max_jumps or 5) * 2
          c.max_range_per_jump = (c.max_range_per_jump or 5) + 2
          extra[#extra + 1] = c
          renamed[old] = true
        end
        t.chain = new
      end
    end
    for _, v in pairs(t) do walk(v) end
  end
  walk(e.attack_parameters)
  add(e, item)
end

-- Hive-Schildkern: Kopie des Schildgenerators (Skript erkennt ihn über shields.GEN_NAMES), rot.
if data.raw["electric-energy-interface"]["nh-shield-generator"] then
  local base = data.raw["electric-energy-interface"]["nh-shield-generator"]
  local e = table.deepcopy(base)
  e.name = "nh-hive-shield"
  e.minable = {mining_time = 0.5, result = "nh-hive-shield"}
  e.icons = {{icon = base.icons[1].icon, icon_size = base.icons[1].icon_size or 64, tint = RED}}
  e.max_health = 900
  e.animation = red(e.animation)
  e.map_color = {r = 0.85, g = 0.2, b = 0.15}
  add(e, {type = "item", name = "nh-hive-shield", icons = e.icons, subgroup = "defensive-structure",
    order = "z[nomad-hive]-h[hive-weapon]-h", place_result = "nh-hive-shield", stack_size = 10})
end
data:extend(extra)

local chest = data.raw.container["steel-chest"]
local chest_icon = require("prototypes.first-icon")(chest)

data:extend{
  gatling, gatling_item, laser, laser_item,
  {
    type = "container",
    name = "nh-hive-vault",
    icons = {{icon = chest_icon.icon, icon_size = chest_icon.icon_size, tint = RED}},
    flags = {"placeable-player", "placeable-enemy", "player-creation", "not-deconstructable", "not-blueprintable",
      "no-copy-paste"},
    max_health = 5000,
    collision_box = {{-1.2, -1.2}, {1.2, 1.2}},
    selection_box = {{-1.5, -1.5}, {1.5, 1.5}},
    inventory_size = 20,
    picture = scaled(chest.picture, 2.6),
    corpse = "big-remnants",
    open_sound = chest.open_sound,
    close_sound = chest.close_sound,
    is_military_target = false,
    map_color = {r = 1, g = 0.75, b = 0.2},
    subgroup = "enemies",
    order = "z[nomad-hive]-v[vault]"
  }
}
