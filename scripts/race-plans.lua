-- Baupläne der Fraktions-Truppen (User 2026-12-17): Fundstücke aus Missionen und Überfällen der Zerg, Protoss und der
-- Roten Armee (Terraner). In den Beutelisten steht ein Platzhalter je Fraktion; beim Zustellen wird daraus ein noch
-- fehlender Bauplan (Stufe nach Fortschritt). Kommt er an, wird seine Forschung "nh-plan-<key>" erforschbar (t.enabled);
-- sie schaltet dann das Ausbildungs-Rezept frei – der Bauplan landet nie im Lager. Alles gefunden (oder doppelt): Fraktionsbeute statt Bauplan.
local RT = require("scripts.race-troops")
local config = require("scripts.config")
local progress = require("scripts.progress")
local menace = require("scripts.menace")
local loottab = require("scripts.loot-tab")
local lootfly = require("scripts.loot-fly")

local plans = {}

plans.RAID_CHANCE = 0.35      -- abgewehrter Fraktions-Überfall
-- Nicht jede Mission bringt einen Bauplan (User 2026-12-17); schwere (ab ERM-Stufe HARD_LEVEL) öfter
plans.MISSION_CHANCE = 0.4
plans.HARD_CHANCE = 0.65
plans.HARD_LEVEL = 4
-- Wracks (User 2026-12-17: „selten auch auf Wracks“): einmal je Wrack beim ersten geborgenen Gebäude
plans.WRECK_CHANCE = 0.15     -- Schiff einer Fraktion
plans.HIVE_WRECK_CHANCE = 0.05 -- Hive-Schiff (assimilierte Truppen): eine der aktiven Fraktionen
plans.CONSOLATION = 15        -- Larveneier/Kristalle/Organe statt eines Bauplans, den man schon hat

-- Platzhalter der Fraktion, nil ohne Truppen dieser Fraktion
function plans.item(race)
  local n = RT.RACES[race] and RT.placeholder(race)
  return n and prototypes.item[n] and n or nil
end

-- Bauplan im Wrack? Platzhalter oder nil; `race` = Fraktion des Schiffs, nil = Hive
function plans.wreck(race)
  if math.random() >= (race and plans.WRECK_CHANCE or plans.HIVE_WRECK_CHANCE) then return nil end
  if race then return plans.item(race) end
  local pool = {}
  for r in pairs(RT.RACES) do pool[#pool + 1] = plans.item(r) end
  table.sort(pool)
  return #pool > 0 and pool[math.random(#pool)] or nil
end

local function level_of(force)
  return math.max(1, 1 + math.floor((progress.tier(force) or 0) / 2) + menace.erm_levels())
end

local PLAN_RACE = {}
for race, r in pairs(RT.RACES) do
  for _, p in ipairs(r.plans) do PLAN_RACE[RT.PLAN .. p.key] = race end
end

-- Fehlende Baupläne der Force bis zu ihrer Stufe
local function missing(force, race, taken)
  local out, lvl = {}, level_of(force)
  for _, p in ipairs(RT.RACES[race].plans) do
    local name = RT.PLAN .. p.key
    local t = force.technologies[name]
    if t and not (t.enabled or t.researched) and p.level <= lvl and not taken[name] then out[#out + 1] = name end
  end
  return out
end

local function consolation(race, n)
  local loot = RT.RACES[race].loot
  if prototypes.item[loot] then return {name = loot, count = plans.CONSOLATION * n} end
  return {name = "nh-ship-salvage", count = 2 * n}  -- Terraner ohne Rote Armee: deren Beute gibt es nicht
end

for race in pairs(RT.RACES) do
  lootfly.expanders[RT.placeholder(race)] = function(force, count)
    local out, taken, rest = {}, {}, 0
    for _ = 1, count do
      local pool = missing(force, race, taken)
      if #pool > 0 then
        local name = pool[math.random(#pool)]
        taken[name] = true
        out[#out + 1] = {name = name, count = 1}
      else
        rest = rest + 1
      end
    end
    local c = rest > 0 and consolation(race, rest)
    local expand = c and lootfly.expanders[c.name]
    if expand then
      for _, it in pairs(expand(force, c.count)) do out[#out + 1] = it end
    elseif c then
      out[#out + 1] = c
    end
    return out
  end
end

-- Angekommene Beute: Bauplan lernen. Gibt true zurück, wenn es einer war (dann nicht einlagern).
function plans.receive(force, name, count)
  local race = PLAN_RACE[name]
  if not race then return false end
  local t = force.technologies[name]
  local left = count or 1
  if t and not (t.enabled or t.researched) then
    t.enabled = true
    storage.nh_race_plans = storage.nh_race_plans or {}
    storage.nh_race_plans[force.index] = storage.nh_race_plans[force.index] or {}
    storage.nh_race_plans[force.index][name] = true
    left = left - 1
    config.tell(force, {"nomad-hive.plan-found", "[item=" .. name .. "]", t.prototype.localised_name})
    force.play_sound{path = "utility/research_completed"}
  end
  local c = left > 0 and consolation(race, left)
  if c then loottab.add(force, c.name, c.count) end
  return true
end
loottab.receive = plans.receive

-- Nach Mod-Änderungen: gefundene Baupläne wieder freigeben
function plans.restore()
  for index, known in pairs(storage.nh_race_plans or {}) do
    local force = game.forces[index]
    for name in pairs(known) do
      local t = force and force.technologies[name]
      if t then t.enabled = true end
    end
  end
end

return plans
