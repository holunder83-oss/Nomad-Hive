-- Tipps & Tricks (User, 2026-12-03: „Tipps und Tricks erklären das Hive-System und alles, was dazu kommt“).
-- Eigene Kategorie „Nomad Hive“, alle Einträge sofort freigeschaltet (wie Nomad). Die dritte Spalte (Auslöser) wird
-- nicht mehr benutzt, sie zeigt nur noch, ab wann ein Eintrag im Spiel wichtig wird. Texte in locale/*/tips.cfg
-- ([tips-and-tricks-item-name] / [tips-and-tricks-item-description]).

local MIN = 60 * 60

local function research(tech) return {type = "research", technology = tech} end
local function after(minutes) return {type = "time-elapsed", ticks = minutes * MIN} end
local function any(...) return {type = "or", triggers = {...}} end

local tips = {
  -- name, Reihenfolge, Auslöser, Icon, Einrückung
  {"intro", "a", after(2), "item/nh-hive-core"},
  {"controls", "b", after(6), "item/nh-hive-core", 1},
  {"discovery", "c", after(12), "item/nh-hive-core", 1},
  {"ship-combat", "d", any(research("space-platform"), after(45)), "item/gun-turret", 1},
  {"emergency", "d3", any(research("space-platform"), after(45)), "item/nh-shield-generator", 1},
  {"fight-lanes", "d2", any(research("space-platform"), after(45)), "item/nh-lane-tool", 1},
  {"auto-fire", "d21", any(research("nh-auto-targeting"), after(90)), "item/nh-fire-control", 1},
  {"own-fleet", "d22", any(research("space-platform"), after(45)), "item/space-platform-foundation", 1},
  {"weapons", "e", any(research("rocketry"), research("nh-breaker-mortar"), after(90)), "item/rocket-turret", 1},
  {"loot", "f", any(research("nh-hive-analysis"), after(120)), "item/nh-hive-data", 1},
  {"threat", "g", any(research("foundry"), research("mech-armor"), research("nuclear-power"), after(60)),
    "item/nh-hive-core", 1},
  {"raids", "h", any({type = "kill", entity = "nh-soldier"}, {type = "kill", entity = "nh-drone"}, after(30)),
    "entity/nh-soldier", 1},
  {"hives", "i", any(research("planet-discovery-gleba"), research("planet-discovery-aquilo"), after(240)),
    "item/nh-hive-core", 1},
  {"evolution", "i2", after(120), "item/nh-shield-generator", 1},
  {"missions", "j", any(research("planet-discovery-vulcanus"), research("planet-discovery-fulgora"), after(150)),
    "item/nh-hive-data", 1},
  {"outposts", "j2", any(research("space-platform"), after(60)), "item/nh-hive-data", 1},
  {"towns", "j3", any(research("space-platform"), after(90)), "entity/nh-town-hall-civil", 1},
  {"landing", "k", any(research("thud-orbital-ascent"), after(150)), "item/nh-hive-core", 1},
  {"ground-bases", "l", any(research("thud-orbital-ascent"), after(180)), "entity/nh-barracks", 1},
  {"troops", "m", research("nh-ally-barracks"), "item/nh-ally-barracks", 1},
  {"shields", "n", research("nh-shield-generator"), "item/nh-shield-generator", 1},
  {"satellite", "o", research("nh-recon-satellite"), "item/nh-recon-satellite", 1},
  {"sat-bomb", "o2", research("nh-sat-cluster-bomb"), "item/nh-recon-satellite-bomb", 1},
  {"auto-targeting", "p", research("nh-auto-targeting"), "item/gun-turret", 1},
  {"trader", "q", after(90), "item/nh-hive-core", 1},
  {"wrecks", "q2", after(60), "item/nh-ship-salvage", 1},
  {"loot-tab", "q3", after(30), "item/nh-ship-salvage", 1},
  {"ground-salvage", "q4", after(150), "entity/nh-salvage-crate", 1},
  {"ship-status", "q5", research("circuit-network"), "item/nh-ship-status", 1},
  {"fleets", "e8", after(60), "item/space-platform-hub", 1},
  {"stations", "e9", after(60), "item/cargo-bay", 1},
  {"ship-weapons", "e9b", after(30), "item/flamethrower-turret", 1},
  {"menace", "e9c", after(30), "item/nh-hive-science-pack", 1},
  {"hive-troops", "e9d", after(30), "entity/behemoth-biter", 1},
  {"repair", "e9e", after(30), "item/repair-pack", 1},
  {"ship-repair", "e9f", after(30), "item/repair-pack", 1},
  {"planes", "h2", after(15), "item/nh-ship-salvage", 1},
  {"swarm", "e5", any(research("nh-recon-satellite"), after(90)), "item/nh-hive-core", 1},
  {"finds", "e4", any(research("nh-recon-satellite"), after(90)), "item/coin", 1},
  {"intel", "e3", any(research("nh-recon-satellite"), after(60)), "item/nh-recon-satellite", 1},
  {"civil-ships", "e2", any(research("space-platform"), after(45)), "item/space-platform-starter-pack", 1},
  {"wanderer", "e2a", after(45), "item/nh-hive-railgun", 1},
  {"thud-pontoons", "k2", research("nh-thud-pontoons"), "item/landfill", 1},
  {"quality", "r", research("quality-module"), "item/nh-shield-generator", 1},
}
-- Fraktions-Schiffe nur mit Enemy Race Manager (scripts/faction-ships.lua)
if mods["enemyracemanager"] and mods["erm_zerg"] then
  tips[#tips + 1] = {"faction-ships", "j3", after(150), "entity/enemy_erm_zerg--hatchery--1", 1}
end

local function icon_of(sprite)
  local kind, name = sprite:match("^(%a+)/(.+)$")
  local proto
  if kind == "item" then
    for _, t in pairs{"item", "capsule", "tool", "ammo", "item-with-entity-data", "selection-tool"} do
      proto = proto or (data.raw[t] and data.raw[t][name])
    end
  else
    proto = data.raw.unit[name] or data.raw["unit-spawner"][name] or data.raw.container[name]
  end
  if not proto then return nil end
  if proto.icons then return table.deepcopy(proto.icons) end
  return {{icon = proto.icon, icon_size = proto.icon_size or 64}}
end

local out = {{type = "tips-and-tricks-item-category", name = "nomad-hive", order = "z[nomad-hive]"}}
for _, t in ipairs(tips) do
  local name = "nh-tips-" .. t[1]   -- neuer Name: alte Spielstände hatten die Einträge als gesperrt gespeichert
  local item = {
    type = "tips-and-tricks-item",
    name = name,
    category = "nomad-hive",
    order = t[2],
    -- Sofort freigeschaltet wie bei Nomad (User, 2026-12-04: „ich sehe nur Nomadzeug“): Mit Auslösern und
    -- dependencies (= erst sichtbar, wenn die Einführung als gelesen markiert ist) blieb die Kategorie leer.
    starting_status = "unlocked",
    icons = icon_of(t[4]),
    indent = t[5] or 0,
    is_title = t[1] == "intro"
  }
  out[#out + 1] = item
end
data:extend(out)
