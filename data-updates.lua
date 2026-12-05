-- T.H.U.D von Anfang an (User, 2026-12-01: „Thud muss von Anfang an möglich sein“). Notlandungen gehen immer;
-- weich landen und wieder abheben braucht den Trägheitsdämpfer. Mit der Einstellung nh-early-thud (Standard an)
-- ist dessen Forschung gleich zu Beginn mit roter Wissenschaft machbar und der Dämpfer aus frühen Teilen baubar.
if settings.startup["nh-early-thud"] and settings.startup["nh-early-thud"].value then
  local tech = data.raw.technology["thud-orbital-ascent"]
  local recipe = data.raw.recipe["thud-inertial-damper"]
  if tech and not tech.hidden then
    tech.prerequisites = nil
    tech.research_trigger = nil
    tech.unit = {count = 50, ingredients = {{"automation-science-pack", 1}}, time = 15}
  end
  if recipe and not recipe.hidden then
    recipe.categories = nil
    recipe.category = nil
    recipe.energy_required = 30
    recipe.ingredients = {
      {type = "item", name = "steel-plate", amount = 50},
      {type = "item", name = "electronic-circuit", amount = 40},
      {type = "item", name = "iron-gear-wheel", amount = 40},
      {type = "item", name = "copper-cable", amount = 100}
    }
  end
end

-- Satellit mit Clusterbombe (prototypes/satellite.lua): mit Nomad = Aufklärungssatellit + Orbital-Clusterbombe
-- (User, 2026-12-03). Nomad legt die Bombe in seiner data-updates an, die vor unserer läuft.
do
  local cluster = "ncs-orbital-cluster-shell"
  local recipe = data.raw.recipe["nh-recon-satellite-bomb"]
  if recipe and (data.raw.ammo[cluster] or data.raw.item[cluster]) then
    recipe.ingredients = {
      {type = "item", name = "nh-recon-satellite", amount = 1},
      {type = "item", name = cluster, amount = 1}
    }
    local tech = data.raw.technology["nh-sat-cluster-bomb"]
    if tech and data.raw.technology[cluster] then table.insert(tech.prerequisites, cluster) end
  end
end


-- Hubs: Leben ×5, dafür sind Spieler-Hubs im Schiffskampf abschießbar (User, 2026-12-04: „Leben ×5, dafür immer
-- abschießbar“). Hive-Hubs nehmen im Kampf doppelten Schaden (combat.on_damaged, config.HIVE_HUB_DAMAGE).
-- Wert hier und in config.HUB_HP_MULT gleich halten.
local HUB_HP_MULT = 5
for _, hub in pairs(data.raw["space-platform-hub"] or {}) do
  hub.max_health = (hub.max_health or 10) * HUB_HP_MULT
end

-- Reaktoren (User, 2026-12-05: „Nuklearreaktoren sollten bisschen mehr aushalten, auf Hive-Schiffen und bei uns“):
-- Leben ×3 (Kernreaktor 500 → 1500), für alle Forces.
local REACTOR_HP_MULT = 3
for _, r in pairs(data.raw["reactor"] or {}) do
  if r.name:find("nuclear") then r.max_health = (r.max_health or 500) * REACTOR_HP_MULT end
end
