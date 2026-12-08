-- Zerstörte Schiffe explodieren (User 2026-12-08: „Können wir machen, dass zerstörte Schiffe explodieren?“).
-- Statt in einem Tick zu verschwinden, frisst sich über config.SHIP_DEATH.seconds eine Kettenexplosion vom Hub nach
-- außen, zum Schluss ein großer Knall am Hub; dann wird die Plattform gelöscht (ships.remove). Für ein Schiff im
-- Verband (fleet_tick) nur seine Fläche, die Plattform bleibt.
-- storage.nh_dying[id] = {surface, center, list (nach Abstand sortiert), pos, per, next_tick, platform?}
local config = require("scripts.config")
local ships = require("scripts.hive-ships")

local death = {}
-- combat.lua setzt: end_fights(platform) = alle Kämpfe dieser Plattform beenden (sie schießt nicht mehr)
death.api = {}

local function dying()
  storage.nh_dying = storage.nh_dying or {}
  return storage.nh_dying
end

local function boom(surface, pos, big)
  local name = big and (math.random() < 0.5 and "massive-explosion" or "big-artillery-explosion")
    or (math.random() < 0.6 and "big-explosion" or "massive-explosion")
  if not prototypes.entity[name] then name = "big-explosion" end
  surface.create_entity{name = name, position = pos}
end

-- Gebäude von `force` (in `area`, sonst die ganze Fläche), nach Abstand zu `center` sortiert; Hubs zuletzt
local function collect(surface, force, center, area)
  local list = surface.find_entities_filtered{area = area, force = force}
  local out = {}
  for _, e in pairs(list) do
    if e.valid and e.type ~= "space-platform-hub" and e.type ~= "unit" then
      local p = e.position
      out[#out + 1] = {e = e, d = (p.x - center.x) ^ 2 + (p.y - center.y) ^ 2}
    end
  end
  table.sort(out, function(a, b) return a.d < b.d end)
  local ents = {}
  for i, r in pairs(out) do ents[i] = r.e end
  return ents
end

local function begin(rec)
  local c = config.SHIP_DEATH
  local steps = math.max(1, math.floor(c.seconds * 60 / c.every))
  rec.per = math.max(1, math.ceil(#rec.list / steps))
  rec.pos = 1
  rec.next_tick = game.tick + c.every
  -- erster Knall am Hub
  for _ = 1, 3 do
    boom(rec.surface, {rec.center.x + math.random(-3, 3), rec.center.y + math.random(-3, 3)}, true)
  end
  dying()[#dying() + 1] = rec
end

-- Ganze Plattform: Kämpfe enden sofort, Schiff fällt aus der Hive-Liste (kein neuer Kampf), am Ende ships.remove
function death.ship(platform)
  if not (platform and platform.valid) then return end
  if not config.opt("ship-explosions") then ships.remove(platform) return end
  if death.api.end_fights then death.api.end_fights(platform) end
  ships.data()[platform.index] = nil
  local hub = platform.hub
  local center = hub and hub.valid and hub.position or {x = 0, y = 0}
  begin({surface = platform.surface, center = center, platform = platform,
    list = collect(platform.surface, platform.force, center, nil)})
end

-- Ein Schiff im Verband: Fläche um `at` mit Halbmesser `r`, Mitte `center` (sein Hub)
function death.area(surface, force, at, r, center)
  local area = {{at.x - r, at.y - r}, {at.x + r, at.y + r}}
  if not config.opt("ship-explosions") then
    for _, e in pairs(surface.find_entities_filtered{area = area, force = force}) do
      if e.valid and e.type ~= "space-platform-hub" then e.destroy() end
    end
    return
  end
  center = center or at
  begin({surface = surface, center = center, list = collect(surface, force, center, area)})
end

function death.on_tick()
  local all = storage.nh_dying
  if not all or #all == 0 then return end
  local c = config.SHIP_DEATH
  for i = #all, 1, -1 do
    local rec = all[i]
    if not rec.surface.valid or (rec.platform and not rec.platform.valid) then
      table.remove(all, i)
    elseif game.tick >= rec.next_tick then
      rec.next_tick = game.tick + c.every
      local last = math.min(#rec.list, rec.pos + rec.per - 1)
      local shown = 0
      for j = rec.pos, last do
        local e = rec.list[j]
        if e and e.valid then
          -- nur ein Teil mit eigenem Knall (Leistung), der Rest geht im Feuer unter
          if shown < c.booms and (math.random() < 0.35 or shown == 0) then
            boom(rec.surface, e.position, false)
            shown = shown + 1
          end
          e.destroy()
        end
      end
      rec.pos = last + 1
      if rec.finished then
        -- Schlussknall ist abgespielt: Plattform weg
        table.remove(all, i)
        if rec.platform then ships.remove(rec.platform) end
      elseif rec.pos > #rec.list then
        -- Schlussknall am Hub, die Plattform bleibt noch, bis er verklungen ist
        for _ = 1, c.final do
          boom(rec.surface, {rec.center.x + math.random(-6, 6), rec.center.y + math.random(-6, 6)}, true)
        end
        if rec.platform and rec.platform.hub and rec.platform.hub.valid then rec.platform.hub.destructible = false end
        rec.finished = true
        rec.next_tick = game.tick + c.linger
      end
    end
  end
end

-- Läuft gerade eine Explosion auf dieser Plattform? (Tests)
function death.count()
  return #(storage.nh_dying or {})
end

return death
