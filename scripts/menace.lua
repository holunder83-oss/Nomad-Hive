-- Bedrohung (User 2026-12-06: „Je mehr Hive-Wissenschaft erforscht, desto schwerer wird der Hive“ – gilt für Hive
-- und ERM-Fraktionen gemeinsam). Punkte je Spieler-Force:
--   * jede Trigger-Forschung (config.TRIGGERS, auch die Nauvis-Techs) einmal MENACE.trigger
--   * verbrauchte Hive-Wissenschaftspakete (Anzahl × Menge je Einheit) über die Schwellen MENACE.pack_steps
--     (je Schwelle 1 Punkt, dazwischen anteilig; spätere Stufen brauchen mehr Pakete)
-- Nur selbst erforschte Techs zählen (Nomad erforscht per Skript), nur verbrauchte Pakete (Horten macht nichts schwerer).
-- Stufe = abgerundete Punkte, höchstens MENACE.max. Hive-Angriffe nehmen die Stufe der angegriffenen Force, die
-- Fraktionen und die Hive-Orte die höchste aller Forces (menace.max).
-- storage.nh_menace = {points = {[force] = n}, done = {[force] = {[tech] = true}}, level = {[force] = n},
--   trig = {[force] = Trigger-Punkte}, packs = {[force] = verbrauchte Pakete}}; points = trig + Paket-Punkte

local config = require("scripts.config")

local menace = {}
local PACK = "nh-hive-science-pack"

local C = function() return config.MENACE end

local function data()
  local s = storage.nh_menace
  if not s then
    s = {points = {}, done = {}, level = {}, trig = {}, packs = {}}
    storage.nh_menace = s
  end
  if not s.packs then
    -- alter Stand (Punkte = 0,5 je Trigger + Pakete/500): in Trigger und Pakete aufteilen
    s.trig, s.packs = {}, {}
    for index, p in pairs(s.points) do
      local n = 0
      for _ in pairs(s.done[index] or {}) do n = n + 1 end
      s.trig[index] = n * C().trigger
      s.packs[index] = math.max(0, p - n * 0.5) * 500
    end
  end
  return s
end

-- Punkte aus verbrauchten Paketen: je Schwelle 1, dazwischen anteilig
local function pack_points(n)
  local steps, prev = C().pack_steps, 0
  for i, t in ipairs(steps) do
    if n < t then return i - 1 + (n - prev) / (t - prev) end
    prev = t
  end
  return #steps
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

local function update(force, quiet)
  local s = data()
  local i = force.index
  s.points[i] = (s.trig[i] or 0) + pack_points(s.packs[i] or 0)
  recompute(force, quiet)
end

-- n Trigger-Punkte, packs verbrauchte Hive-Pakete dazu
local function add(force, n, quiet, packs)
  local s = data()
  local i = force.index
  s.trig[i] = (s.trig[i] or 0) + (n or 0)
  s.packs[i] = (s.packs[i] or 0) + (packs or 0)
  update(force, quiet)
end

function menace.on_research_finished(event)
  local tech = event.research
  if event.by_script or not tech then return end
  local force = tech.force
  if config.is_ai(force) or #force.players == 0 then return end
  local s = data()
  local gain, packs = 0, 0
  if config.TRIGGERS[tech.name] then
    s.done[force.index] = s.done[force.index] or {}
    if not s.done[force.index][tech.name] then
      s.done[force.index][tech.name] = true
      gain = gain + C().trigger
    end
  end
  for _, ing in pairs(tech.research_unit_ingredients or {}) do
    if ing.name == PACK then packs = packs + ing.amount * (tech.research_unit_count or 1) end
  end
  if gain > 0 or packs > 0 then add(force, gain, false, packs) end
end

-- Tests/Remote: Punkte setzen oder dazugeben
function menace.set(force, points)
  local s = data()
  s.trig[force.index], s.packs[force.index] = points, 0
  update(force)
end
-- Tests: verbrauchte Hive-Pakete setzen (Trigger-Punkte bleiben)
function menace.set_packs(force, packs)
  data().packs[force.index] = packs
  update(force)
end
function menace.packs(force) return data().packs[force.index] or 0 end
menace.add = add

return menace
