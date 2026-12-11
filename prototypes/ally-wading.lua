-- Amphibien-Fahrzeuge (User 2026-12-11: „Upgrade, das Fahrzeugen die Möglichkeit gibt, über Flüssigkeiten zu fahren“;
-- nur die Truppen-Fahrzeuge nh-av-*, zwei Stufen). Läuft nach prototypes/ally-vehicles.lua (data-final-fixes).
--   Stufe 1 nh-ally-wade-1: Wasser (Nauvis, Gleba-Tiefwasser, Wasser anderer Mods)
--   Stufe 2 nh-ally-wade-2: dazu Lava (Vulkanus) und Ammoniak-Ozean (Aquilo)
-- Seichtes Wasser, Gleba-Sumpf und Fulgoras Ölmeer sind für Einheiten ohnehin befahrbar (keine player-Ebene).
-- Einheiten stoßen sich über die Ebene "player" an diesen Böden. Je Stufe eine Kopie "nh-av-<auto>-wade<n>" ohne
-- "player", dafür mit eigenen Ebenen: nh_wade_2 (Lava/Ammoniak) und nh_wade_void (alles andere mit "player":
-- Kartenrand, leerer Raum …). Die Kopie stößt sich weiter an Gebäuden, Bäumen, Klippen (is_object). Das Skript
-- (scripts/allies.lua wade_name/sync_wade) erzeugt je nach Forschung die passende Kopie und tauscht draußen stehende
-- Fahrzeuge beim Erforschen aus.
local T = require("prototypes.tech-icons")

local units = {}
for name, u in pairs(data.raw.unit or {}) do
  if name:sub(1, 6) == "nh-av-" and not name:find("%-wade%d$") then units[#units + 1] = u end
end
if #units == 0 or not data.raw.technology["nh-ally-vehicles"] then return end
table.sort(units, function(a, b) return a.name < b.name end)

data:extend{
  {type = "collision-layer", name = "nh_wade_2"},
  {type = "collision-layer", name = "nh_wade_void"},
}

-- Böden einteilen: nur die, an denen sich Einheiten heute stoßen (player-Ebene)
for name, tile in pairs(data.raw.tile) do
  local layers = tile.collision_mask and tile.collision_mask.layers
  if layers and layers.player then
    local liquid = layers.water_tile and not layers.ground_tile and not layers.out_of_map and name ~= "empty-space"
      and name:sub(1, 3) ~= "nh-"
    if liquid and (layers.lava_tile or name:find("ammonia") or name:find("lava")) then
      layers.nh_wade_2 = true
    elseif not liquid then
      layers.nh_wade_void = true
    end
  end
end

local DEFAULT = {layers = {player = true, train = true, is_object = true}, not_colliding_with_itself = true}
local protos = {}
for _, u in ipairs(units) do
  for lvl = 1, 2 do
    local v = table.deepcopy(u)
    v.name = u.name .. "-wade" .. lvl
    local mask = table.deepcopy(u.collision_mask or DEFAULT)
    mask.layers = mask.layers or {}
    mask.layers.player = nil
    mask.layers.nh_wade_void = true
    if lvl == 1 then mask.layers.nh_wade_2 = true end
    v.collision_mask = mask
    v.localised_name = u.localised_name or {"entity-name." .. u.name}
    v.localised_description = u.localised_description or {"?", {"entity-description." .. u.name}, ""}
    v.hidden_in_factoriopedia = true
    v.factoriopedia_alternative = u.name
    protos[#protos + 1] = v
  end
end
data:extend(protos)

-- Forschung: Panzer-Symbol mit Wasser bzw. Lava
local tank = data.raw.car and data.raw.car.tank
local base = tank and (tank.icons and table.deepcopy(tank.icons) or {{icon = tank.icon, icon_size = tank.icon_size or 64}})
  or {{icon = "__base__/graphics/icons/tank.png", icon_size = 64}}
for _, i in pairs(base) do i.scale = (i.scale or 0.5) * 2 * (64 / (i.icon_size or 64)) end
local function icon(lvl)
  local out = table.deepcopy(base)
  out[#out + 1] = {icon = lvl == 1 and "__base__/graphics/icons/fluid/water.png"
    or "__space-age__/graphics/icons/fluid/lava.png", icon_size = 64, scale = 0.8, shift = {-40, 40}}
  return T.with(out, "movement-speed")
end

local HIVE = "nh-hive-science-pack"
local function packs(list)
  local out = {}
  for _, p in ipairs(list) do out[#out + 1] = {p, 1} end
  out[#out + 1] = {HIVE, 1}
  return out
end
local second = {"nh-ally-wade-1"}
local p2 = {"automation-science-pack", "logistic-science-pack", "military-science-pack", "chemical-science-pack",
  "utility-science-pack"}
if data.raw.technology["metallurgic-science-pack"] then
  second[#second + 1] = "metallurgic-science-pack"
  p2[#p2 + 1] = "metallurgic-science-pack"
end
data:extend{
  {
    type = "technology", name = "nh-ally-wade-1",
    icons = icon(1), upgrade = true,
    effects = {{type = "nothing", effect_description = {"nomad-hive.ally-upgrade-wade-1"}, icons = icon(1)}},
    prerequisites = {"nh-ally-vehicles"},
    unit = {count = 400, time = 45, ingredients = packs{"automation-science-pack", "logistic-science-pack",
      "military-science-pack", "chemical-science-pack"}}
  },
  {
    type = "technology", name = "nh-ally-wade-2",
    icons = icon(2), upgrade = true,
    effects = {{type = "nothing", effect_description = {"nomad-hive.ally-upgrade-wade-2"}, icons = icon(2)}},
    prerequisites = second,
    unit = {count = 1000, time = 60, ingredients = packs(p2)}
  },
}
