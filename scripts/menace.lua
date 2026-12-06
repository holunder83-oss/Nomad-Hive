-- Bedrohung (User 2026-12-06: „Je mehr Hive-Wissenschaft erforscht, desto schwerer wird der Hive“ – gilt für Hive
-- und ERM-Fraktionen gemeinsam). Punkte je Spieler-Force:
--   * jede Trigger-Forschung (config.TRIGGERS, auch die Nauvis-Techs) einmal MENACE.trigger
--   * verbrauchte Hive-Wissenschaftspakete (Anzahl × Menge je Einheit) / MENACE.packs
-- Nur selbst erforschte Techs zählen (Nomad erforscht per Skript), nur verbrauchte Pakete (Horten macht nichts schwerer).
-- Stufe = abgerundete Punkte, höchstens MENACE.max. Hive-Angriffe nehmen die Stufe der angegriffenen Force, die
-- Fraktionen und die Hive-Orte die höchste aller Forces (menace.max).
-- storage.nh_menace = {points = {[force] = n}, done = {[force] = {[tech] = true}}, level = {[force] = n}}

local config = require("scripts.config")

local menace = {}
local PACK = "nh-hive-science-pack"

local function data()
  local s = storage.nh_menace
  if not s then
    s = {points = {}, done = {}, level = {}}
    storage.nh_menace = s
  end
  return s
end

function menace.level(force)
  if not force then return menace.max() end
  return data().level[force.index] or 0
end

function menace.points(force) return data().points[force.index] or 0 end

local max_cache = {tick = -1, v = 0}
function menace.max()
  if max_cache.tick == game.tick then return max_cache.v end
  local m = 0
  for _, l in pairs(data().level) do if l > m then m = l end end
  max_cache.tick, max_cache.v = game.tick, m
  return m
end

local C = function() return config.MENACE end
local function steps(l, every) return math.floor(l / every) end

-- ===== Wirkungen (alle Stellen lesen hier) =====
-- Hive: zusätzliche Schiffsklassen bei Angriffen/Invasionen (Force der Angegriffenen)
function menace.hive_tiers(force) return steps(menace.level(force), C().hive_tier_every) end
-- Hive: Entwicklung (Skilltree) schneller, Faktor auf die Wartezeit
function menace.skill_mult() return math.max(0.4, 1 - C().skill_speed * menace.max()) end
-- Hive-Orte: Stärke-Stufe (Abwehr, Gegenschlag, Depots über sites.bonus)
function menace.site_bonus() return steps(menace.max(), C().site_every) end
-- Fraktionen: ERM-Stufe der Gebäude/Einheiten
function menace.erm_levels() return steps(menace.max(), C().erm_level_every) end
-- Fraktionen: Einheiten-Band (stärkere Einheiten)
function menace.bands() return steps(menace.max(), C().band_every) end
-- Fraktionen: Brut je Nest (+), Wellengröße (+)
function menace.brood_extra() return steps(menace.max(), C().brood_every) end
function menace.wave_extra() return C().wave_per * menace.max() end
-- Fraktionen: Feuerkraft der ERM-Geschütze (Faktor)
function menace.gun_mult() return 1 + C().gun_power * menace.max() end
-- Fraktionen: Festungen eine Missions-Stufe früher je fortress_every
function menace.fortress_shift() return steps(menace.max(), C().fortress_every) end

local function recompute(force, quiet)
  local s = data()
  local old = s.level[force.index] or 0
  local new = math.min(C().max, math.floor(s.points[force.index] or 0))
  s.level[force.index] = new
  max_cache.tick = -1
  if new > old and not quiet then
    local l = new
    config.tell(force, {"nomad-hive.menace-up", l, steps(l, C().hive_tier_every),
      math.floor(100 * (1 - math.max(0.4, 1 - C().skill_speed * l)) + 0.5)})
    if menace.factions_active and menace.factions_active() then
      config.tell(force, {"nomad-hive.menace-up-factions", steps(l, C().erm_level_every),
        steps(l, C().brood_every), math.floor(100 * C().gun_power * l + 0.5)})
    end
    force.play_sound{path = "utility/research_completed"}
  end
end

local function add(force, n, quiet)
  local s = data()
  s.points[force.index] = (s.points[force.index] or 0) + n
  recompute(force, quiet)
end

function menace.on_research_finished(event)
  local tech = event.research
  if event.by_script or not tech then return end
  local force = tech.force
  if config.is_ai(force) or #force.players == 0 then return end
  local s = data()
  local gain = 0
  if config.TRIGGERS[tech.name] then
    s.done[force.index] = s.done[force.index] or {}
    if not s.done[force.index][tech.name] then
      s.done[force.index][tech.name] = true
      gain = gain + C().trigger
    end
  end
  for _, ing in pairs(tech.research_unit_ingredients or {}) do
    if ing.name == PACK then
      gain = gain + ing.amount * (tech.research_unit_count or 1) / C().packs
    end
  end
  if gain > 0 then add(force, gain) end
end

-- Tests/Remote: Punkte setzen oder dazugeben
function menace.set(force, points)
  data().points[force.index] = points
  recompute(force)
end
menace.add = add

return menace
