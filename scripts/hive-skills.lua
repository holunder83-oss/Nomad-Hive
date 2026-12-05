-- Hive-Entwicklung (User, 2026-12-04: „Schildgeneratoren des Hives müssen über Zeit Upgrades bekommen, allgemein ein
-- Mini-Skilltree, und immer wenn er etwas freischaltet, wird es im Chat angezeigt“).
-- Ein Baum für die ganze Hive (eine Force gegen alle Spieler). Sobald die Hive eine Force entdeckt hat und der
-- Startkampf vorbei ist, entwickelt sie alle config.HIVE_SKILLS.every Minuten eine Stufe (zufällig unter den
-- freien Knoten). Jedes verlorene Hive-Schiff bringt die nächste Entwicklung näher („lernt aus Niederlagen“).
-- Die Werte lesen shields, combat, threat, hive-growth und hive-sites über skills.value(id).

local config = require("scripts.config")

local skills = {}

-- Äste mit je drei Stufen; req = {Knoten, Stufe}, die vorher nötig ist. per = Wirkung je Stufe (siehe skills.value).
skills.NODES = {
  {id = "shield-cap",    branch = "shields", per = 0.3,  icon = "item/nh-shield-generator"},
  {id = "shield-radius", branch = "shields", per = 2,    icon = "item/nh-shield-generator", req = {"shield-cap", 1}},
  {id = "shield-regen",  branch = "shields", per = 0.5,  icon = "item/nh-shield-battery", req = {"shield-cap", 2}},
  -- Schildverbund (User, 2026-12-05): viele Generatoren vertragen mehr Überlast (shields.overload_limit)
  {id = "shield-grid",   branch = "shields", per = 2,    icon = "item/nh-shield-generator", req = {"shield-radius", 1}},
  {id = "fire",          branch = "weapons", per = 0.08, icon = "item/gun-turret"},
  {id = "ground",        branch = "weapons", per = 0.15, icon = "item/rocket-turret", req = {"fire", 1}},
  {id = "armor",         branch = "armor",   per = 0.2,  icon = "entity/space-platform-hub"},
  {id = "garrison",      branch = "armor",   per = 2,    icon = "entity/nh-soldier", req = {"armor", 1}},
  {id = "shipyard",      branch = "industry", per = 0.1, icon = "item/space-platform-foundation"},
  {id = "drones",        branch = "industry", per = 0.1, icon = "item/construction-robot", req = {"shipyard", 1}},
}
skills.BRANCHES = {"shields", "weapons", "armor", "industry"}
skills.MAX = 3
local BY_ID = {}
for _, n in ipairs(skills.NODES) do BY_ID[n.id] = n end
local ROMAN = {"I", "II", "III", "IV", "V"}

local function data()
  local s = storage.nh_skills
  if not s then
    s = {levels = {}, log = {}}
    storage.nh_skills = s
  end
  return s
end

function skills.level(id)
  local s = storage.nh_skills
  return s and s.levels[id] or 0
end

-- Wirkung eines Knotens: Stufe × per (0, solange die Einstellung aus ist).
function skills.value(id)
  if not config.opt("hive-skills") then return 0 end
  return skills.level(id) * BY_ID[id].per
end

-- Werte für die anderen Module (Hive-Seite):
function skills.shield_cap_mult() return 1 + skills.value("shield-cap") end
function skills.shield_radius_add() return skills.value("shield-radius") end
function skills.shield_regen_mult() return 1 + skills.value("shield-regen") end
-- Überlast: +0,1 je Regenerations-Stufe (höchstens 0,95)
function skills.overload_add() return config.opt("hive-skills") and 0.1 * skills.level("shield-regen") or 0 end
function skills.grid_level() return config.opt("hive-skills") and skills.level("shield-grid") or 0 end
function skills.cooldown_mult() return 1 - skills.value("fire") end
function skills.hub_armor() return 1 + skills.value("armor") end
function skills.wave_add() return math.floor(skills.value("garrison")) end
function skills.wave_every_mult() return 1 - 0.05 * (config.opt("hive-skills") and skills.level("garrison") or 0) end
function skills.build_mult() return 1 - skills.value("shipyard") end
function skills.growth_mult() return 1 - skills.value("drones") end

local function available()
  local list = {}
  for _, n in ipairs(skills.NODES) do
    local lv = skills.level(n.id)
    if lv < skills.MAX and (not n.req or skills.level(n.req[1]) >= math.min(skills.MAX, n.req[2] + lv)) then
      list[#list + 1] = n
    end
  end
  return list
end

-- Wirkungstext eines Knotens auf Stufe lv (Parameter für [nomad-hive-skill-text]).
local function effect_text(n, lv)
  local v = lv * n.per
  if n.id == "shield-radius" or n.id == "garrison" or n.id == "shield-grid" then return {"nomad-hive-skill-text." .. n.id, tostring(math.floor(v))} end
  return {"nomad-hive-skill-text." .. n.id, tostring(math.floor(v * 100 + 0.5))}
end
skills.effect_text = effect_text
function skills.name_text(n, lv)
  return {"", {"nomad-hive-skill." .. n.id}, " ", ROMAN[lv] or tostring(lv)}
end

-- Geschützschaden am Boden: echte Force-Modifikatoren der Hive (wirken auf alle Geschütze ihrer Basen/Vorposten).
-- Neu gesetzt, wenn sich Wert (auch Einstellung an/aus) oder die Mods geändert haben (neue Geschütz-Prototypen).
local function apply_ground()
  local force = game.forces[config.FORCE]
  if not force then return end
  local mod = skills.value("ground")
  local key = string.format("%s|%.3f|%d", script.active_mods["nomad-hive"], mod, table_size(script.active_mods))
  if data().ground_key == key then return end
  data().ground_key = key
  for name, p in pairs(prototypes.get_entity_filtered{{filter = "turret"}}) do
    if p.type ~= "artillery-turret" then pcall(force.set_turret_attack_modifier, name, mod) end
  end
end

local function targets()
  local ships = skills.ships   -- von hive-sites gesetzt (require zur Laufzeit geht nicht, Kreis über shields)
  local out = {}
  for _, force in pairs(game.forces) do
    if ships.is_target_force(force) and ships.discovered(force) and storage.start_fight
      and storage.start_fight[force.index] then out[#out + 1] = force end
  end
  return out
end

local function schedule(s, first)
  local cfg = config.HIVE_SKILLS
  local r = first and cfg.first or cfg.every
  s.next_at = game.tick + config.often(config.ticks(math.random(r[1], r[2]) * 3600))
end

-- Eine Stufe entwickeln (Knoten `id` oder zufällig). Gibt den Knoten zurück oder nil.
function skills.learn(id)
  local s = data()
  local list = available()
  local n
  if id then
    for _, c in ipairs(list) do if c.id == id then n = c end end
  else
    -- leicht gewichtet: Äste mit weniger Stufen zuerst, damit der Baum gleichmäßig wächst
    local total, weights = 0, {}
    for i, c in ipairs(list) do
      local branch = 0
      for _, o in ipairs(skills.NODES) do if o.branch == c.branch then branch = branch + skills.level(o.id) end end
      weights[i] = 1 / (1 + branch)
      total = total + weights[i]
    end
    local pick = math.random() * total
    for i, c in ipairs(list) do
      pick = pick - weights[i]
      if pick <= 0 then n = c break end
    end
    n = n or list[#list]
  end
  if not n then return nil end
  local lv = skills.level(n.id) + 1
  s.levels[n.id] = lv
  table.insert(s.log, 1, {id = n.id, level = lv, tick = game.tick})
  while #s.log > 10 do table.remove(s.log) end
  if n.id == "ground" then apply_ground() end
  for _, force in pairs(targets()) do
    config.tell(force, {"nomad-hive.hive-skill-learned", n.icon, skills.name_text(n, lv), effect_text(n, lv)})
    force.play_sound{path = "utility/research_completed"}
  end
  return n
end

-- Verlorenes Hive-Schiff: nächste Entwicklung rückt config.HIVE_SKILLS.defeat Minuten näher.
function skills.on_defeat()
  local s = storage.nh_skills
  if not (s and s.next_at) then return end
  s.next_at = math.max(game.tick + 60, s.next_at - config.ticks(config.HIVE_SKILLS.defeat * 3600))
end

-- Alle 5 s aus sites.tick.
function skills.tick()
  local s = data()
  apply_ground()
  if not config.opt("hive-skills") then return end
  if not s.next_at then
    if #targets() == 0 then return end
    schedule(s, true)
    return
  end
  if game.tick < s.next_at then return end
  skills.learn()
  schedule(s)
end

-- Für das Hive-Fenster: Äste mit Knoten, Stufen, nächster Termin.
function skills.overview()
  local s = data()
  local branches = {}
  for _, b in ipairs(skills.BRANCHES) do
    local nodes = {}
    for _, n in ipairs(skills.NODES) do
      if n.branch == b then
        local lv = skills.level(n.id)
        nodes[#nodes + 1] = {node = n, level = lv, locked = n.req and skills.level(n.req[1]) < n.req[2]}
      end
    end
    branches[#branches + 1] = {id = b, nodes = nodes}
  end
  local done = #available() == 0
  return {branches = branches, next_in = (not done and s.next_at) and math.max(0, s.next_at - game.tick) or nil,
    done = done, on = config.opt("hive-skills") and true or false}
end

return skills
