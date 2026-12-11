-- Kraftwerke der Hive-Schiffe: laufen nicht wirklich, der Strom kommt aus je einem unsichtbaren Kern
-- (nh-hive-power-core) pro Dampfturbine / Fusionsgenerator. Ein Kern gehoert zu einem Modul (naechster Reaktor,
-- bei Kernkraft auch der naechste Waermetauscher). Stirbt ein Teil des Moduls, ist sein Strom weg;
-- sind alle Kerne einer Flaeche weg, bekommt der Gegner eine Meldung.

local config = require("scripts.config")

local power = {}

-- Leistung je Kern (W), wie im Spiel
local OUTPUT = {["steam-turbine"] = 5.8e6, ["fusion-generator"] = 50e6, ["steam-engine"] = 0.9e6}
local SOURCES = {["steam-turbine"] = {"nuclear-reactor", "heat-exchanger"}, ["fusion-generator"] = {"fusion-reactor"},
  ["steam-engine"] = {"boiler"}}
-- Entwürfe ohne Kraftwerk (Hive-Stationen aus stationgen, 2026-12-10: 3 ganz ohne Strom, reine Solar-Stationen im fernen
-- Orbit fast ohne – ihre Schilde waren nie aktiv): je Umspannwerk
-- ein Kern mit FALLBACK_OUTPUT, fällt mit dem Umspannwerk.
local FALLBACK_POLE, FALLBACK_OUTPUT = "substation", 5.8e6
power.DIED_NAMES = {"steam-turbine", "fusion-generator", "steam-engine", "nuclear-reactor", "heat-exchanger",
  "fusion-reactor", "boiler", FALLBACK_POLE}

local function list()
  storage.nh_power = storage.nh_power or {}
  return storage.nh_power
end

local function nearest(surface, name, force, pos)
  local best, bd
  for _, e in pairs(surface.find_entities_filtered{name = name, force = force, position = pos, radius = 12}) do
    local dx, dy = e.position.x - pos.x, e.position.y - pos.y
    local d = dx * dx + dy * dy
    if not bd or d < bd then best, bd = e, d end
  end
  return best
end

-- Kernkraft-Module glühen (User, 2026-12-03: „wenn Nuklearreaktoren spawnen, mach, dass sie 1000 Grad heiß sind“):
-- Reaktor, Wärmerohre und Wärmetauscher auf 1000 °C. Ohne Brennstoff und ohne Wasser verbraucht nichts die Wärme,
-- und alle haben 1000 °C als Höchstwert → die Temperatur bleibt.
local HEAT_TYPES = {"reactor", "heat-pipe", "heat-interface"}
local HOT = 1000

local function heat_up(surface, force)
  for _, e in pairs(surface.find_entities_filtered{type = HEAT_TYPES, force = force}) do
    pcall(function() e.temperature = HOT end)
  end
  for _, e in pairs(surface.find_entities_filtered{name = "heat-exchanger", force = force}) do
    pcall(function() e.temperature = HOT end)
  end
end

-- Kerne fuer alle Turbinen/Generatoren der Force auf der Flaeche setzen (bereits versorgte werden uebersprungen).
function power.setup(surface, force)
  heat_up(surface, force)
  -- Am Boden (Hive-/Fraktions-Basen, User 2026-12-11: „Schilde funktionieren am Boden nicht“) reichte die Leistung
  -- nicht: der Haupt-Hive mit 115 Strom-Geschützen hatte mit 8 Fusionsgeneratoren (400 MW) dauerhaft 0 Energie,
  -- Schildgeneratoren und Plasma-Geschütze liefen nie. Dort × config.HIVE_GROUND_POWER.
  local mult = surface.platform and 1 or config.HIVE_GROUND_POWER
  local have = {}
  for _, p in pairs(list()) do
    if p.gen.valid then
      have[p.gen.unit_number] = true
      -- alte Spielstände: Kerne dieser Fläche auf die neue Leistung
      if p.surface == surface.index and p.core.valid and not p.mult_set then
        p.mult_set = true
        local per_tick = (OUTPUT[p.gen.name] or FALLBACK_OUTPUT) * mult / 60
        p.core.electric_buffer_size = per_tick * 2
        p.core.power_production = per_tick
      end
    end
  end
  for _, gen in pairs(surface.find_entities_filtered{name = {"steam-turbine", "fusion-generator", "steam-engine"}, force = force}) do
    if not have[gen.unit_number] then
      local sources = {}
      for _, name in pairs(SOURCES[gen.name]) do
        local s = nearest(surface, name, force, gen.position)
        if s then sources[#sources + 1] = s end
      end
      -- ohne Reaktor/Waermetauscher/Kessel (zerstoert, noch nicht wieder aufgebaut) kein Strom
      local core = #sources == #SOURCES[gen.name] and
        surface.create_entity{name = "nh-hive-power-core", position = gen.position, force = force}
      if core then
        local per_tick = OUTPUT[gen.name] * mult / 60
        core.electric_buffer_size = per_tick * 2
        core.power_production = per_tick
        core.destructible = false
        list()[#list() + 1] = {core = core, gen = gen, sources = sources, surface = surface.index, mult_set = true}
      end
    end
  end
  -- Ohne Kraftwerk (Solar reicht im fernen Orbit nicht), aber mit Schildgeneratoren: Strom über die Umspannwerke (siehe FALLBACK_POLE).
  -- Einmal je Fläche beim ersten Aufbau entschieden (sonst bekäme ein Schiff, dessen Kraftwerk zerstört ist, beim
  -- Wiederaufbau eines Umspannwerks Ersatzstrom).
  storage.nh_power_fallback = storage.nh_power_fallback or {}
  local fb = storage.nh_power_fallback
  if fb[surface.index] == nil then
    fb[surface.index] = config.is_ai(force)
      and surface.count_entities_filtered{type = {"generator", "fusion-generator"}, force = force, limit = 1} == 0
      and surface.count_entities_filtered{name = "nh-shield-generator", force = force, limit = 1} > 0
  end
  if fb[surface.index] then
    for _, pole in pairs(surface.find_entities_filtered{name = FALLBACK_POLE, force = force}) do
      if not have[pole.unit_number] then
        local core = surface.create_entity{name = "nh-hive-power-core", position = pole.position, force = force}
        if core then
          local per_tick = FALLBACK_OUTPUT * mult / 60
          core.electric_buffer_size = per_tick * 2
          core.power_production = per_tick
          core.destructible = false
          list()[#list() + 1] = {core = core, gen = pole, sources = {}, surface = surface.index, mult_set = true}
        end
      end
    end
  end
end

-- Fläche gelöscht: Fallback-Entscheidung vergessen (Index kann wieder vergeben werden).
function power.forget(index)
  if storage.nh_power_fallback then storage.nh_power_fallback[index] = nil end
end

local function notify(surface)
  local platform = surface.platform
  if not platform then return end
  for _, f in pairs(storage.fights or {}) do
    if f.a == platform or f.b == platform then
      local enemy = f.a == platform and f.b or f.a
      if enemy.valid and enemy.force.name ~= config.FORCE then
        config.tell(enemy.force, {"nomad-hive.power-lost", platform.name})
      end
    end
  end
end

function power.on_died(event)
  local dead = event.entity
  if not (dead and dead.valid) then return end
  local l = list()
  local touched = {}
  for i = #l, 1, -1 do
    local p = l[i]
    local gone = not p.core.valid or not p.gen.valid or p.gen == dead
    if not gone then
      for _, s in pairs(p.sources) do
        if not s.valid or s == dead then gone = true break end
      end
    end
    if gone then
      if p.core.valid then
        touched[p.surface] = p.core.surface
        p.core.destroy()
      end
      table.remove(l, i)
    end
  end
  for index, surface in pairs(touched) do
    local left = 0
    for _, p in pairs(l) do
      if p.surface == index and p.core.valid then left = left + 1 end
    end
    if left == 0 then notify(surface) end
  end
end

-- Von Hive-Drohnen wieder aufgebaute Turbine/Generator/Quelle: Kerne neu setzen (fehlende werden ergaenzt).
function power.on_robot_built(event)
  local e = event.entity
  if e and e.valid and e.force.name == config.FORCE then power.setup(e.surface, e.force) end
end

return power
