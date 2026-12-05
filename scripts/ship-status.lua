-- Schiffsstatus-Sender (prototypes/ship-status.lua): ein Konstant-Kombinator, den die Mod jede Sekunde mit dem Zustand
-- des Schiffs füllt, auf dem er steht (User, 2026-12-05). Signale (config.SHIP_STATUS):
--   Ortsmarke = 1 gelandet (T.H.U.D, auf einem Planeten), Stern = 1 im All, Waffe = 1 im Kampf, Totenkopf = Gegner im
--   Kampf, Alarm = Enterer an Bord (feindliche Einheiten auf dem Schiff), Schildgenerator-Signal = Schildladung in %.
-- Sender werden bei Bau/Klonen (T.H.U.D-Landung) gemerkt: storage.nh_status[unit_number] = entity.

local config = require("scripts.config")
local combat = require("scripts.combat")
local shields = require("scripts.shields")

local status = {}
local NAME = "nh-ship-status"
status.NAME = NAME

local function list()
  storage.nh_status = storage.nh_status or {}
  return storage.nh_status
end

function status.on_built(event)
  local e = event.entity or event.destination
  if e and e.valid and e.name == NAME then list()[e.unit_number] = e end
end

local function virtual(name) return {type = "virtual", name = name, quality = "normal"} end

-- Werte für einen Sender (eine Plattform wird je Sekunde nur einmal gerechnet).
local function values(e, cache)
  local surface = e.surface
  local key = surface.index .. ":" .. e.force.index
  if cache[key] then return cache[key] end
  local v = {}
  local platform = surface.platform
  if platform then
    v.S = 1
    local enemies = 0
    for _, f in pairs(combat.list()) do
      if f.a == platform or f.b == platform then enemies = enemies + 1 end
    end
    if enemies > 0 then v.K, v.E = 1, enemies end
    local st = shields.status(platform)
    if st and st.battery_max > 0 then v.shield = math.floor(100 * st.battery / st.battery_max + 0.5) end
  elseif surface.planet then
    v.L = 1
  end
  local units = surface.count_entities_filtered{type = "unit"}
  if units > 0 then
    local own = surface.count_entities_filtered{type = "unit", force = e.force}
    local friends = 0
    for _, f in pairs(game.forces) do
      if f ~= e.force and (f.get_friend(e.force) or f.get_cease_fire(e.force)) then
        friends = friends + surface.count_entities_filtered{type = "unit", force = f}
      end
    end
    local foes = units - own - friends
    if platform and foes > 0 then v.B = foes end
  end
  cache[key] = v
  return v
end

local SIG = config.SHIP_STATUS.signals

function status.tick()
  local all = storage.nh_status
  if not all then return end
  local cache = {}
  for id, e in pairs(all) do
    if not e.valid then
      all[id] = nil
    else
      local v = values(e, cache)
      local filters = {}
      for _, k in ipairs{"L", "S", "K", "E", "B"} do
        if v[k] then filters[#filters + 1] = {value = virtual(SIG[k]), min = v[k]} end
      end
      if v.shield then
        filters[#filters + 1] = {value = {type = "item", name = "nh-shield-generator", quality = "normal"}, min = v.shield}
      end
      local cb = e.get_or_create_control_behavior()
      if cb then
        local section = cb.get_section(1) or cb.add_section()
        if section then section.filters = filters end
        cb.enabled = true
      end
    end
  end
end

return status
