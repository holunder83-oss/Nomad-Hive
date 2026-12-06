-- Kaserne-Upgrades (User, 2026-12-03: „Tempo, Modulplätze 1–4, Produktivität und später bis 25 % Chance auf eine
-- höhere Seltenheit der Einheit“). In data-final-fixes, nach allen Truppen-Rezepten (auch Fahrzeuge/Droiden).
--   Tempo:          nh-ally-speed-1..4, je +25 % (local_effect der Kaserne, scripts/allies.lua apply_effects)
--   Modulplätze:    nh-ally-modules-1..4 – Factorio kann einzelne Plätze nicht sperren, deshalb Kasernen-Stufen
--                   nh-ally-barracks-m1..m4 (gleiches Item, Skript tauscht alle Kasernen der Force aus)
--   Produktivität:  nh-ally-productivity-1..5, je +10 % auf alle Ausbildungs-Rezepte (change-recipe-productivity)
--   Qualität:       nh-ally-quality-1..5, je +5 % Qualität (local_effect, wie ein Qualitätsmodul)
--   Kapazität:      nh-ally-capacity-1..5, je +5 Truppen je Kaserne (25 → 50, scripts/allies.lua cap_of)
--   Stellplätze:    nh-ally-airport-slots-1..6, je +4 Flugzeuge je Flughafen (1 → 25), nur mit Flughafen
--   Enterkapseln:   nh-ally-pod-count-1..5 je +1 Abwurfstation je Schiff (1 → 6), nh-ally-pod-load-1..5 je +5
--                   Ladeplätze je Kapsel (10 → 35); muss zu config.ALLIES.pod passen (User 2026-12-06)
-- Alle brauchen Hive-Wissenschaft (Entscheidung des Users: alle Nomad-Hive-Upgrades).

local T = require("prototypes.tech-icons")

local base = data.raw["assembling-machine"]["nh-ally-barracks"]
if not base then return end

-- Ausbildungs-Rezepte: Produktivität und Qualität erlaubt (Module und Forschung wirken).
local training = {}
for name, r in pairs(data.raw.recipe) do
  local cats = r.categories or (r.category and {r.category}) or {}
  for _, c in pairs(cats) do
    if c == "nh-ally-training" then
      r.allow_productivity = true
      r.allow_quality = true
      training[#training + 1] = name
    end
  end
end
table.sort(training)

-- Kasernen-Stufen mit 1–4 Modulplätzen
base.module_slots = 0
base.fast_replaceable_group = "nh-ally-barracks"
base.allowed_effects = {"speed", "productivity", "consumption", "pollution", "quality"}
-- Tempo/Qualität aus der Forschung setzt das Skript als local_effect (wird im Gebäude-Info angezeigt)
base.effect_receiver = base.effect_receiver or {}
base.effect_receiver.uses_local_effects = true
local variants = {}
for i = 1, 4 do
  local v = table.deepcopy(base)
  v.name = "nh-ally-barracks-m" .. i
  v.module_slots = i
  v.placeable_by = {item = "nh-ally-barracks", count = 1}
  v.localised_name = {"entity-name.nh-ally-barracks"}
  v.localised_description = {"entity-description.nh-ally-barracks"}
  v.hidden_in_factoriopedia = true
  v.factoriopedia_alternative = "nh-ally-barracks"
  variants[#variants + 1] = v
end
data:extend(variants)

local BARRACKS = table.deepcopy(base.icons or {{icon = base.icon, icon_size = base.icon_size or 64}})
for _, i in pairs(BARRACKS) do i.scale = (i.scale or 1) * 2 * (64 / (i.icon_size or 64)) end

local MODULE = "__base__/graphics/icons/speed-module.png"
local AIRPORT = data.raw["assembling-machine"]["nh-ally-airport"]
local function icon(kind)
  if kind == "airport-slots" then
    return T.with(T.big("__nomad-hive__/graphics/cma/icons/signal-mast-mk2-tech.png"), "capacity")
  end
  if kind == "capacity" then return T.with(BARRACKS, "capacity") end
  if kind == "pod-count" or kind == "pod-load" then
    local pod = {{icon = "__base__/graphics/icons/cargo-pod.png", icon_size = 64, scale = 2},
      {icon = "__core__/graphics/icons/entity/character.png", icon_size = 64, scale = 1.1, shift = {-40, 40}}}
    return T.with(pod, kind == "pod-count" and "count" or "capacity")
  end
  if kind == "modules" then
    local out = table.deepcopy(BARRACKS)
    out[#out + 1] = {icon = MODULE, icon_size = 64, scale = 0.7, shift = {-40, 40}}
    return T.with(out, "equipment")
  end
  local constant = ({speed = "speed", productivity = "recipe-productivity", quality = "count"})[kind]
  local out = table.deepcopy(BARRACKS)
  if kind == "quality" then
    out[#out + 1] = {icon = "__quality__/graphics/icons/quality-legendary.png", icon_size = 64, scale = 0.7, shift = {-40, 40}}
  end
  return T.with(out, constant)
end

local HIVE = "nh-hive-science-pack"
local function packs(list)
  local out = {}
  for _, p in ipairs(list) do out[#out + 1] = {p, 1} end
  out[#out + 1] = {HIVE, 1}
  return out
end
local RG = {"automation-science-pack", "logistic-science-pack"}
local RGB = {"automation-science-pack", "logistic-science-pack", "chemical-science-pack"}
local RGBM = {"automation-science-pack", "logistic-science-pack", "military-science-pack", "chemical-science-pack"}
local RGBP = {"automation-science-pack", "logistic-science-pack", "chemical-science-pack", "production-science-pack"}
local RGBPU = {"automation-science-pack", "logistic-science-pack", "chemical-science-pack", "production-science-pack",
  "utility-science-pack"}

local LINES = {
  speed = {levels = 4, first = {"nh-ally-barracks", "nh-hive-analysis"}, counts = {150, 300, 500, 800},
    packs = {RG, RGBM, RGBM, RGBP}},
  modules = {levels = 4, first = {"nh-ally-barracks", "modules"}, counts = {200, 400, 700, 1000},
    packs = {RGB, RGB, RGBP, RGBPU}},
  productivity = {levels = 5, first = {"nh-ally-barracks", "productivity-module"}, counts = {300, 500, 800, 1200, 1800},
    packs = {RGB, RGB, RGBP, RGBP, RGBPU}},
  quality = {levels = 5, first = {"nh-ally-barracks", "quality-module"}, counts = {300, 500, 800, 1200, 1800},
    packs = {RGB, RGB, RGBP, RGBP, RGBPU}},
  capacity = {levels = 5, first = {"nh-ally-barracks", "nh-hive-analysis"}, counts = {150, 300, 500, 800, 1200},
    packs = {RG, RGBM, RGBM, RGBP, RGBPU}},
}
if AIRPORT then
  -- 6 Stufen je +4 (User, 2026-12-05: „Flugplatz max 25 Plätze“; vorher 4 Stufen je +1, höchstens 5).
  -- Muss zu config.ALLIES.airport_step/airport_levels passen.
  LINES["airport-slots"] = {levels = 6, first = {"nh-ally-airport", "nh-hive-analysis"},
    counts = {400, 800, 1200, 1600, 2000, 2400}, packs = {RGBM, RGBM, RGBP, RGBP, RGBPU, RGBPU}, step = 4}
end

-- Enterkapseln (scripts/allies.lua pod_limits): Raumplattform nötig, man entert im All
LINES["pod-count"] = {levels = 5, first = {"nh-pod-station"}, counts = {300, 600, 1000, 1500, 2000},
  packs = {RGBM, RGBM, RGBP, RGBPU, RGBPU}}
LINES["pod-load"] = {levels = 5, first = {"nh-pod-station"}, counts = {200, 400, 600, 900, 1300},
  packs = {RGBM, RGBM, RGBP, RGBP, RGBPU}, step = 5}

local techs = {}
for kind, line in pairs(LINES) do
  for lvl = 1, line.levels do
    local prereq = {}
    if lvl == 1 then
      for _, p in pairs(line.first) do if data.raw.technology[p] then prereq[#prereq + 1] = p end end
    else
      prereq = {"nh-ally-" .. kind .. "-" .. (lvl - 1)}
    end
    local effects
    if kind == "productivity" then
      effects = {}
      for _, r in ipairs(training) do effects[#effects + 1] = {type = "change-recipe-productivity", recipe = r, change = 0.1} end
    else
      effects = {{type = "nothing", effect_description = {"nomad-hive.ally-upgrade-" .. kind, tostring(lvl * (line.step or 1))}, icons = icon(kind)}}
    end
    techs[#techs + 1] = {
      type = "technology",
      name = "nh-ally-" .. kind .. "-" .. lvl,
      icons = icon(kind),
      upgrade = true,
      effects = effects,
      prerequisites = prereq,
      unit = {count = line.counts[lvl], ingredients = packs(line.packs[lvl]), time = 45}
    }
  end
end
data:extend(techs)
