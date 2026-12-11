-- Hive-Wissenschaft (User, 2026-11-30 gewählt, gebaut mit /balance): eigenes Forschungspaket aus Hive-Daten.
-- Alle Nomad-Hive-Upgrades (Schilde, Satellit) brauchen es – damit bleiben Hive-Kerne und -Daten lange wertvoll.
-- Rezept kommt mit „Hive-Analyse“ (erste Hive-Daten). Labore bekommen das Paket in data-final-fixes.lua.

local PACK = "nh-hive-science-pack"

data:extend{
  {
    type = "tool",
    name = PACK,
    icons = {
      {icon = "__base__/graphics/icons/utility-science-pack.png", icon_size = 64, tint = {r = 1, g = 0.4, b = 0.55}},
      {icon = "__space-age__/graphics/icons/promethium-asteroid-chunk.png", icon_size = 64, scale = 0.22,
        shift = {8, 8}, tint = {r = 1, g = 0.35, b = 0.25}}
    },
    subgroup = "science-pack",
    order = "z[nomad-hive]-a[hive-science-pack]",
    stack_size = 200,
    weight = 1000,
    durability = 1,
    durability_description_key = "description.science-pack-remaining-amount-key",
    durability_description_value = "description.science-pack-remaining-amount-value"
  },
  {
    type = "recipe",
    name = PACK,
    categories = {"advanced-crafting"},
    enabled = false,
    energy_required = 20,
    ingredients = {
      {type = "item", name = "nh-hive-data", amount = 1},
      {type = "item", name = "processing-unit", amount = 1}
    },
    -- 25 statt 10 Pakete je Hive-Daten (User, 2026-12-03: „eine Mission gab 110 Hive-Daten, reicht für gar nichts“):
    -- alle Forschungen zusammen ≈ 1 000 statt 2 500 Hive-Daten, etwa 9–10 Missionen.
    results = {{type = "item", name = PACK, amount = 25}},
    allow_productivity = true
  }
}

local analysis = data.raw.technology["nh-hive-analysis"]
if analysis then
  analysis.effects = analysis.effects or {}
  table.insert(analysis.effects, {type = "unlock-recipe", recipe = PACK})
end

-- Forschungen, die das Paket brauchen (1 je Einheit). Alle hängen über Schildgenerator bzw. Aufklärungssatellit
-- an der Hive-Analyse.
-- Auto-Zielen (User, 2026-12-02): ohne diese Forschung feuern die Geschütze im Schiffskampf nur per Klick in der
-- Gefechtsleiste. Icon: Geschützturm-Forschung + Hive-Daten unten links.
local CHIP = "__space-age__/graphics/icons/quantum-processor.png"
local CRYSTAL = "__space-age__/graphics/icons/promethium-asteroid-chunk.png"
data:extend{{
  type = "technology",
  name = "nh-auto-targeting",
  icons = {
    {icon = "__base__/graphics/technology/gun-turret.png", icon_size = 256},
    {icon = CHIP, icon_size = 64, scale = 0.8, shift = {-40, 40}, tint = {r = 0.85, g = 0.4, b = 1}, floating = true},
    {icon = CRYSTAL, icon_size = 64, scale = 0.34, shift = {-29, 51}, tint = {r = 1, g = 0.35, b = 0.25}, floating = true}
  },
  effects = {{type = "nothing", effect_description = {"nomad-hive.effect-auto-targeting"}}},
  prerequisites = {"nh-hive-analysis", "military-2"},
  unit = {count = 500, ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1},
    {"chemical-science-pack", 1}, {"space-science-pack", 1}}, time = 60}
}}
-- Erst nach allen drei Planeten-Wissenschaften (User, 2026-12-04: „Auto-Schuss erst später, sagen wir alle 3 Space-Age-
-- Anfänger-Wissenschaften“): Vulkanus, Fulgora, Gleba als Voraussetzung und Zutat.
do
  local t = data.raw.technology["nh-auto-targeting"]
  for _, pack in pairs{"metallurgic-science-pack", "electromagnetic-science-pack", "agricultural-science-pack"} do
    if data.raw.technology[pack] then
      t.prerequisites[#t.prerequisites + 1] = pack
      t.unit.ingredients[#t.unit.ingredients + 1] = {pack, 1}
    end
  end
end

-- Feuerleitung 1–3 (User 2026-12-10: Auto-Feuer-Upgrade als Forschung): schalten im Auto-Feuer-Fenster weitere
-- Feuerarten und Ziel-Vorränge frei (config.AUTO_FIRE). Icon: Auto-Zielen + Stufen-Ziffer.
do
  local base = data.raw.technology["nh-auto-targeting"]
  local counts = {800, 1600, 3000}
  local overlay = {"__core__/graphics/icons/technology/constants/constant-damage.png",
    "__core__/graphics/icons/technology/constants/constant-range.png",
    "__core__/graphics/icons/technology/constants/constant-speed.png"}
  for level = 1, 3 do
    local icons = table.deepcopy(base.icons)
    icons[#icons + 1] = {icon = overlay[level], icon_size = 128, scale = 0.5, shift = {50, 50}, floating = true}
    data:extend{{
      type = "technology",
      name = "nh-fire-control-" .. level,
      -- Factorio sucht bei Namen mit „-<Zahl>“ sonst „technology-name.nh-fire-control“ (Unknown key)
      localised_name = {"technology-name.nh-fire-control-" .. level},
      localised_description = {"technology-description.nh-fire-control-" .. level},
      icons = icons,
      effects = {{type = "nothing", effect_description = {"nomad-hive.effect-fire-control-" .. level}}},
      prerequisites = {level > 1 and "nh-fire-control-" .. (level - 1) or "nh-auto-targeting"},
      unit = {count = counts[level], ingredients = table.deepcopy(base.unit.ingredients), time = 60},
      upgrade = level > 1 or nil,
    }}
  end
end

-- nh-recon-satellite nicht (User 2026-12-10): die erste Satelliten-Forschung ohne Hive-Pakete, damit sie die Bedrohung
-- (scripts/menace.lua, verbrauchte Hive-Pakete) nicht hochtreibt; die Upgrades brauchen sie weiter
local USERS = {"nh-shield-generator", "nh-shield-capacitor", "nh-auto-targeting",
  "nh-sat-cluster-bomb", "nh-fire-control-1", "nh-fire-control-2", "nh-fire-control-3"}
for _, kind in pairs{"nh-shield-capacity-", "nh-shield-radius-", "nh-sat-optics-", "nh-sat-drive-", "nh-sat-scan-",
  "nh-sat-signal-", "nh-sat-fuel-"} do
  for level = 1, 5 do USERS[#USERS + 1] = kind .. level end
end
for _, name in pairs(USERS) do
  local t = data.raw.technology[name]
  if t and t.unit and t.unit.ingredients then
    -- Kopie: mehrere Forschungen teilen sich dieselbe Zutaten-Tabelle (sonst steht das Paket mehrfach drin)
    local list = table.deepcopy(t.unit.ingredients)
    local has = false
    for _, i in pairs(list) do if (i[1] or i.name) == PACK then has = true end end
    if not has then table.insert(list, {PACK, 1}) end
    t.unit.ingredients = list
  end
end
