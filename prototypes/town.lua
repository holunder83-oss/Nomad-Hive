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
  hive = {r = 0.78, g = 0.62, b = 0.98},
  zerg = {r = 0.86, g = 0.66, b = 0.76},
  toss = {r = 1.00, g = 0.93, b = 0.72},
  redarmy = {r = 0.98, g = 0.62, b = 0.56},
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

data:extend(out)
