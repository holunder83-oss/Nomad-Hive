-- Reisen zu Hive-Orten (User: versteckte Orte, hin und zurück nur über das Fenster). Die Hive-Orte sind auf der
-- Sternenkarte unsichtbar und haben keine Flugverbindung; das Kampf-Fenster bietet „Anfliegen“ (vom Heimatplaneten
-- des Orts aus) und „Zurück“. Nach config.JUMP_TICKS setzt das Skript das Schiff um.

local config = require("scripts.config")

local travel = {}

local function jumps()
  storage.nh_jumps = storage.nh_jumps or {}
  return storage.nh_jumps
end

function travel.parent_of(location) return location and location:match("^nh%-hive%-(.+)$") end

-- Heimatplanet eines Hive-Orts (von dort aus erreichbar, dorthin geht es zurück).
function travel.home(parent)
  return config.HOME[parent] or config.LOOK[parent] or parent
end

local function loc_name(location) return config.loc_name(location) end

-- Ziele für ein Schiff: am Planeten → aufgedeckte Hive-Orte dieses Planeten; am Hive-Ort → zurück nach Hause.
function travel.targets(platform)
  local here = platform.space_location and platform.space_location.name
  if not here then return {} end
  local out = {}
  local parent = travel.parent_of(here)
  if parent then
    out[#out + 1] = {to = travel.home(parent), back = true}
    return out
  end
  for name in pairs(prototypes.space_location) do
    local p = travel.parent_of(name)
    if p and travel.home(p) == here and platform.force.is_space_location_unlocked(name) then
      out[#out + 1] = {to = name}
    end
  end
  table.sort(out, function(a, b) return a.to < b.to end)
  return out
end

function travel.pending(platform)
  local j = jumps()[platform.index]
  return j and j.to, j and math.max(0, j.at - game.tick)
end

function travel.start(platform, to)
  if not (platform and platform.valid and platform.space_location) then return end
  local ok = false
  for _, t in pairs(travel.targets(platform)) do if t.to == to then ok = true end end
  if not ok then return end
  jumps()[platform.index] = {platform = platform, to = to, at = game.tick + config.JUMP_TICKS}
  config.tell(platform.force, {"nomad-hive.jump-started", platform.name, loc_name(to), tostring(config.JUMP_TICKS / 60)})
end

-- Alle 5 s (aus sites.tick): fällige Sprünge ausführen.
function travel.tick()
  for index, j in pairs(jumps()) do
    local p = j.platform
    if not (p and p.valid and p.space_location) then
      jumps()[index] = nil
    elseif game.tick >= j.at then
      jumps()[index] = nil
      local ok = pcall(function() p.space_location = j.to end)
      if ok then config.tell(p.force, {"nomad-hive.jump-done", p.name, loc_name(j.to)}) end
    end
  end
end

return travel
