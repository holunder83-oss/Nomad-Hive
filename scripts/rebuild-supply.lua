-- Nachschub für den Wiederaufbau auf Schiffen (User 2026-12-06: „wenn etwas kaputt geht und es nicht im Hub oder im
-- Spielerinventar auf der Plattform ist, im Logistiknetz des Schiffs nachsehen und von dort nehmen und nachbauen“).
-- Auf Plattformen baut nur der Hub Geister, und nur aus seinem eigenen Inventar. Fehlt ein Teil im Hub, legt das
-- Skript genau die fehlende Menge hinein: zuerst aus dem Inventar der Spieler, die auf dem Schiff sind (Figur auf der
-- Plattform), dann aus den Logistiknetzen der Plattform (Lager-/Anbieterkisten, Roboter). Nur Spieler-Schiffe.
-- Läuft für Schiffe mit Geistern: angestoßen von combat.rebuild_ghost (watch), dazu alle 10 s eine Stichprobe aller
-- Spieler-Schiffe (Geister von Hand). storage.nh_rebuild_watch[platform.index] = platform.
local config = require("scripts.config")

local supply = {}

-- Dazu Liefer-Anfragen (Module usw., User 2026-12-07: „Module werden nicht aus dem Inventar genommen“): die Plattform
-- liefert sie aus dem Hub, also auch dafür nachlegen.
local WANTS = {"entity-ghost", "tile-ghost", "item-request-proxy"}

local function watched()
  storage.nh_rebuild_watch = storage.nh_rebuild_watch or {}
  return storage.nh_rebuild_watch
end

function supply.watch(platform)
  if platform and platform.valid then watched()[platform.index] = platform end
end

local function needed(platform)
  local ghosts = platform.surface.find_entities_filtered{type = WANTS, force = platform.force}
  if #ghosts == 0 then return nil end
  local out = {}
  local function add(name, q, n)
    local k = name .. "|" .. q
    local e = out[k] or {name = name, quality = q, count = 0}
    e.count = e.count + n
    out[k] = e
  end
  for _, g in pairs(ghosts) do
    if g.type ~= "item-request-proxy" then
      local items = g.ghost_prototype.items_to_place_this
      local it = items and items[1]
      if it then add(it.name, g.type == "tile-ghost" and "normal" or g.quality.name, it.count or 1) end
    end
    if g.type ~= "tile-ghost" then
      local ok, reqs = pcall(function() return g.item_requests end)
      for _, r in pairs(ok and reqs or {}) do
        local q = r.quality
        add(r.name, type(q) == "table" and q.name or q or "normal", r.count or 1)
      end
    end
  end
  return out
end

-- Quellen: Haupt-Inventare der Figuren auf dieser Plattform, dann Logistiknetze der Plattform
local function sources(platform)
  local inv, nets = {}, {}
  for _, player in pairs(platform.force.connected_players) do
    local c = player.character
    if c and c.valid and c.surface == platform.surface then
      local i = c.get_main_inventory()
      if i then inv[#inv + 1] = i end
    end
  end
  local list = platform.force.logistic_networks[platform.surface.name]
  for _, n in pairs(list or {}) do
    if n.valid then nets[#nets + 1] = n end
  end
  return inv, nets
end

-- false = nicht mehr beobachten
local function update(platform)
  if not (platform.valid and platform.hub and platform.hub.valid) then return false end
  local need = needed(platform)
  if not need then return false end
  local hub = platform.hub
  local hinv = hub.get_inventory(defines.inventory.hub_main)
  if not hinv then return true end
  local invs, nets = sources(platform)
  for _, e in pairs(need) do
    local item = {name = e.name, quality = e.quality}
    local missing = e.count - hinv.get_item_count(item)
    for _, i in pairs(invs) do
      if missing <= 0 then break end
      local n = math.min(missing, i.get_item_count(item))
      if n > 0 then
        local put = hub.insert{name = e.name, quality = e.quality, count = n}
        if put > 0 then
          i.remove{name = e.name, quality = e.quality, count = put}
          missing = missing - put
        end
      end
    end
    for _, net in pairs(nets) do
      if missing <= 0 then break end
      local n = math.min(missing, net.get_item_count(item))
      if n > 0 then
        local got = net.remove_item{name = e.name, quality = e.quality, count = n}
        if got > 0 then
          local put = hub.insert{name = e.name, quality = e.quality, count = got}
          if put < got then net.insert{name = e.name, quality = e.quality, count = got - put} end
          missing = missing - put
        end
      end
    end
  end
  return true
end

-- Jede Sekunde (control.lua)
function supply.tick()
  local w = watched()
  if game.tick % 600 < 60 then
    for _, force in pairs(game.forces) do
      if (#force.players > 0 or force.name == "player") and not config.is_ai(force) then
        for _, p in pairs(force.platforms) do
          if p.valid and p.surface and not w[p.index]
            and p.surface.count_entities_filtered{type = WANTS, force = force, limit = 1} > 0 then
            w[p.index] = p
          end
        end
      end
    end
  end
  for index, p in pairs(w) do
    if not update(p) then w[index] = nil end
  end
end

return supply
