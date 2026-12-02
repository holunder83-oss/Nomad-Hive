-- Fortschritt einer Force (User, 2026-12-01: Missionen nach Fortschritt, frühe Überfälle nur bis zu einem
-- Technologie-Stand, Haupt-Hive wacht später auf). Gemessen an den hergestellten Wissenschaftspaketen statt an
-- Forschungen – Nomad erforscht zu Beginn vieles per Skript, die Pakete zeigen in beiden Spielweisen den echten Stand.
--   0 nur rot · 1 grün · 2 blau/militär · 3 lila/gelb · 4 Weltraum · 5 ein Planetenpaket · 6 drei Planetenpakete
--   7 Kryo · 8 Promethium
-- Je Stufe gilt sie, wenn insgesamt (alle Oberflächen, auch Plattformen) mindestens MIN_MADE Pakete hergestellt sind.
local progress = {}

local MIN_MADE = 50
local REFRESH = 5 * 60 * 60  -- alle 5 min neu zählen

local LADDER = {
  {1, {"logistic-science-pack"}},
  {2, {"chemical-science-pack", "military-science-pack"}},
  {3, {"production-science-pack", "utility-science-pack"}},
  {4, {"space-science-pack"}},
  {7, {"cryogenic-science-pack"}},
  {8, {"promethium-science-pack"}}
}
local PLANET_PACKS = {"metallurgic-science-pack", "agricultural-science-pack", "electromagnetic-science-pack"}

local function made(force, name)
  if not prototypes.item[name] then return 0 end
  local n = 0
  for _, surface in pairs(game.surfaces) do
    local ok, stats = pcall(force.get_item_production_statistics, surface)
    if ok and stats then n = n + stats.get_input_count(name) end
    if n >= MIN_MADE then return n end
  end
  return n
end

local function compute(force)
  local tier = 0
  for _, step in ipairs(LADDER) do
    for _, pack in pairs(step[2]) do
      if made(force, pack) >= MIN_MADE then tier = math.max(tier, step[1]) break end
    end
  end
  local planets = 0
  for _, pack in pairs(PLANET_PACKS) do
    if made(force, pack) >= MIN_MADE then planets = planets + 1 end
  end
  if planets >= 3 then tier = math.max(tier, 6) elseif planets >= 1 then tier = math.max(tier, 5) end
  return tier
end

-- Stufe 0–8 der Force (zwischengespeichert).
function progress.tier(force)
  storage.nh_progress = storage.nh_progress or {}
  local c = storage.nh_progress[force.index]
  if c and game.tick - c.at < REFRESH then return c.tier end
  local tier = compute(force)
  -- Nie zurückfallen (Statistiken können z. B. beim Löschen einer Oberfläche schrumpfen).
  if c and c.tier > tier then tier = c.tier end
  storage.nh_progress[force.index] = {tier = tier, at = game.tick}
  return tier
end

-- Höchste Stufe aller Forces, für die `ok(force)` gilt (z. B. die den Planeten sehen).
function progress.max(forces)
  local best = 0
  for _, f in pairs(forces) do best = math.max(best, progress.tier(f)) end
  return best
end

return progress
