-- Truppen der Fraktionen (User 2026-12-17: „Protoss-, Zerg- und Terraner-Truppen bauen, mit dem zugehörigen Loot“,
-- „durch Baupläne, die man in Raids der jeweiligen Fraktion finden kann“). Reine Tabelle für Prototypen
-- (prototypes/race-troops.lua) und Skript (scripts/race-plans.lua, scripts/allies.lua). Nur mit Enemy Race Manager.
--   Ausbildungs-Item und Einheit "nh-ar-<einheit>"; Boden in Kaserne/Einsatzzentrale, Flieger im Flughafen (ohne
--   Flughafen-Mod auch in der Kaserne). Die Einheit ist eine Kopie der ERM-Einheit: ERM zählt seine Originale gegen ein
--   eigenes Armee-Limit (~30) und löscht den Rest; Zerg/Protoss sind dort für das Endspiel gebaut (30 Zerglinge räumten
--   eine Werft in 1 min) → hp/damage (Faktor) auf das Maß unserer Fahrzeuge je Ladeplatz.
--   Bauplan-Forschung "nh-plan-<key>" (nur durch Fund), Fund-Item gleichen Namens.
--   level = ab dieser ERM-Stufe findbar (1–5), weight = Ladeplätze in Landekapseln (Soldat 1, Panzer 4).
-- Zerg und Protoss kosten ihre Beute (Larveneier/Kristalle) und normale Waren; Terraner die Zutaten des ERM-Rezepts.
local M = {}

local Z, T, H = "enemy_erm_zerg--controllable--", "enemy_erm_toss--controllable--", "erm_terran--"

M.RACES = {
  zerg = {mod = "erm_zerg", loot = "enemy_erm_zerg--larva_egg", plans = {
    {key = "zergling", level = 1, units = {{Z .. "zergling", hp = 200, damage = 0.1, weight = 1, loot = 2, time = 20,
      cost = {["plastic-bar"] = 10, sulfur = 10}}}},
    {key = "infested", level = 1, units = {{Z .. "infested", hp = 300, damage = 0.25, weight = 1, loot = 3, time = 25,
      cost = {["steel-plate"] = 10, explosives = 10}}}},
    {key = "hydralisk", level = 2, units = {{Z .. "hydralisk", hp = 600, damage = 0.17, weight = 2, loot = 4, time = 30,
      cost = {["plastic-bar"] = 20, sulfur = 40}}}},
    {key = "mutalisk", level = 3, units = {{Z .. "mutalisk", hp = 900, damage = 0.25, weight = 4, air = true, loot = 8, time = 45,
      cost = {["plastic-bar"] = 40, sulfur = 50, ["low-density-structure"] = 5}}}},
    {key = "guardian", level = 4, units = {{Z .. "guardian", hp = 1300, damage = 0.2, weight = 5, air = true, loot = 16, time = 60,
      cost = {["plastic-bar"] = 80, sulfur = 100, ["low-density-structure"] = 15}}}},
    {key = "ultralisk", level = 5, units = {{Z .. "ultralisk", hp = 4000, damage = 0.5, weight = 5, loot = 32, time = 60,
      cost = {["steel-plate"] = 100, ["plastic-bar"] = 100}}}},
  }},
  toss = {mod = "erm_toss", loot = "enemy_erm_toss--crystal", plans = {
    {key = "zealot", level = 1, units = {{T .. "zealot", hp = 550, damage = 0.25, weight = 2, loot = 2, time = 25,
      cost = {["steel-plate"] = 20, battery = 5}}}},
    {key = "dragoon", level = 2, units = {{T .. "dragoon", hp = 600, damage = 0.22, weight = 2, loot = 4, time = 30,
      cost = {["steel-plate"] = 40, ["advanced-circuit"] = 10, battery = 10}}}},
    {key = "darktemplar", level = 3, units = {{T .. "darktemplar", hp = 500, damage = 0.22, weight = 2, loot = 8, time = 30,
      cost = {["steel-plate"] = 20, ["advanced-circuit"] = 20, battery = 10}}}},
    {key = "corsair", level = 3, units = {{T .. "corsair", hp = 1000, damage = 0.28, weight = 4, air = true, loot = 6, time = 45,
      cost = {["low-density-structure"] = 10, ["processing-unit"] = 5, battery = 10}}}},
    {key = "archon", level = 5, units = {{T .. "archon", hp = 3000, damage = 0.5, weight = 5, loot = 32, time = 60,
      cost = {["processing-unit"] = 20, battery = 50}}}},
    {key = "arbiter", level = 5, units = {{T .. "arbiter", hp = 1700, damage = 0.6, weight = 5, air = true, loot = 16, time = 60,
      cost = {["low-density-structure"] = 30, ["processing-unit"] = 30, battery = 30}}}},
  }},
  -- Terraner sind nie Gegner: ihre Baupläne liegen bei der Roten Armee (ohne Rote Armee: mit der ERM-Forschung)
  redarmy = {mod = "erm_terran", foe_mod = "erm_redarmy", loot = "enemy_erm_redarmy--organ", plans = {
    {key = "marine", level = 1, units = {{H .. "marine--mk1", weight = 1}}},
    {key = "vulture", level = 2, units = {{H .. "vulture", weight = 2}}},
    {key = "firebat", level = 2, units = {{H .. "firebat--mk1", weight = 1}}},
    {key = "marine-2", level = 3, units = {{H .. "marine--mk2", weight = 1}}},
    {key = "wraith", level = 3, units = {{H .. "wraith", weight = 5, air = true}, {H .. "wraith--scout", weight = 5, air = true}}},
    {key = "firebat-2", level = 4, units = {{H .. "firebat--mk2", weight = 1}}},
    {key = "siege-tank", level = 4, units = {{H .. "siege_tank", weight = 4}}},
    {key = "goliath", level = 4, units = {{H .. "goliath", weight = 4}}},
    {key = "valkyrie", level = 4, units = {{H .. "valkyrie", weight = 5, air = true}}},
    {key = "science-vessel", level = 4, units = {{H .. "science_vessel", weight = 5, air = true}}},
    {key = "marine-3", level = 5, units = {{H .. "marine--mk3", weight = 1}}},
    {key = "ghost", level = 5, units = {{H .. "ghost--regular", weight = 1}}},
    {key = "ghost-nuke", level = 5, units = {{H .. "ghost--nuke", weight = 2}}},
    {key = "siege-tank-2", level = 5, units = {{H .. "siege_tank--mk2", weight = 4}}},
    {key = "battlecruiser", level = 5, units = {{H .. "battlecruiser--laser", weight = 10, air = true},
      {H .. "battlecruiser--yamato", weight = 10, air = true}}},
  }},
}

M.ITEM, M.PLAN = "nh-ar-", "nh-plan-"
-- Platzhalter in Beutelisten: wird beim Zustellen zu einem noch fehlenden Bauplan der Fraktion
function M.placeholder(race) return "nh-race-plan-" .. race end

-- Nachschlagen über den Namen (Einheit = Ausbildungs-Item) → {weight, air, race}
M.UNIT = {}
for race, r in pairs(M.RACES) do
  for _, p in ipairs(r.plans) do
    for _, u in ipairs(p.units) do
      local info = {weight = u.weight, air = u.air, race = race}
      M.UNIT[M.ITEM .. u[1]] = info
    end
  end
end

return M
