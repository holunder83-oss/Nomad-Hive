-- Schadens-Forschung im Schiffskampf (User 2026-12-10: „Funktionieren Schadensupgrades auch im Allkampf?“ – nein:
-- Factorio rechnet den Bonus nur bei echten Schüssen aus Munition ein, nicht bei Skript-Geschossen, auch nicht mit
-- source = Turm; headless geprüft). Deshalb hier: Faktor je Force und Schadensart, auf jeden Treffer im Schiffskampf.
-- Spieler-Forces: die echten Vanilla-Werte (get_ammo_damage_modifier / get_turret_attack_modifier), Hive-Force: die
-- Waffen-Stufen ihrer Entwicklung (scripts/hive-skills.lua, „Hive wächst langsam mit“).
-- Zwischengespeichert in storage (gleich für alle Spieler im Mehrspieler), neu bei Forschung, Hive-Stufe, alle 60 s.

local config = require("scripts.config")
local skills = require("scripts.hive-skills")

local bonus = {}

-- Schadensart → Munitionskategorie und Geschütz (Vanilla-Forschungen wirken auf genau diese)
local PLAYER = {
  physical  = {ammo = "bullet", turret = "gun-turret"},
  explosion = {ammo = "rocket"},
  laser     = {ammo = "laser", turret = "laser-turret"},
  electric  = {ammo = "tesla"},
  fire      = {ammo = "flamethrower", turret = "flamethrower-turret"},
}
-- Schadensart → Hive-Knoten (Waffenforschung der Hive)
bonus.HIVE_NODE = {physical = "dmg-kinetic", explosion = "dmg-explosive", laser = "dmg-energy", electric = "dmg-energy",
  fire = "dmg-thermal"}

local function safe(fn, arg)
  local ok, v = pcall(fn, arg)
  return ok and v or 0
end

local function compute(force)
  local t = {}
  if force.name == config.FORCE then
    for kind, node in pairs(bonus.HIVE_NODE) do t[kind] = 1 + skills.value(node) end
    return t
  end
  for kind, p in pairs(PLAYER) do
    local m = 1 + safe(force.get_ammo_damage_modifier, p.ammo)
    if p.turret and prototypes.entity[p.turret] then m = m * (1 + safe(force.get_turret_attack_modifier, p.turret)) end
    t[kind] = m
  end
  return t
end

-- Faktor für Treffer der Force `force` mit Schadensart `kind` (nil = physisch); unbekannte Arten 1.
function bonus.mult(force, kind)
  if not (force and force.valid) then return 1 end
  local c = storage.nh_dmg_bonus
  if not c then c = {} storage.nh_dmg_bonus = c end
  local t = c[force.index]
  if not t then t = compute(force) c[force.index] = t end
  return t[kind or "physical"] or 1
end

-- Neu berechnen (Forschung fertig/zurückgenommen, Hive-Stufe, Mods geändert): einzeln oder alle
function bonus.reset(force)
  if not storage.nh_dmg_bonus then return end
  if force then storage.nh_dmg_bonus[force.index] = nil else storage.nh_dmg_bonus = nil end
end

-- Für die Anzeige/Tests: alle Faktoren einer Force
function bonus.all(force)
  local out = {}
  for kind in pairs(PLAYER) do out[kind] = bonus.mult(force, kind) end
  return out
end

-- Für die Waffenforschung der Hive: höchster Faktor der Spieler-Forces je Schadensart (holt dort zuerst auf)
skills.player_mult = function(kind)
  local best = 1
  for _, f in pairs(game.forces) do
    if #f.players > 0 and f.name ~= config.FORCE and not config.is_ai(f) then
      best = math.max(best, bonus.mult(f, kind))
    end
  end
  return best
end
-- Neue Hive-Stufe → Faktoren der Hive neu
skills.on_arms = function()
  local f = game.forces[config.FORCE]
  if f then bonus.reset(f) end
end

return bonus
