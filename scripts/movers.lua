-- Bewegung im All: Auf Plattformen bewegen sich Einheiten nicht von selbst (keine Schwerkraft, wie bei der
-- Spielfigur). Das Skript schiebt Hive-Drohnen und -Soldaten jeden Tick ein Stueck zum naechsten Gegner,
-- bis er in Schussweite ist. Soldaten laufen nur ueber Fundament.

local config = require("scripts.config")

local movers = {}

local function list()
  storage.movers = storage.movers or {}
  return storage.movers
end

-- Einheit auf einer Plattform anmelden.
function movers.add(unit)
  if unit and unit.valid and unit.surface.platform then
    list()[unit.unit_number] = {unit = unit, flying = unit.name == "nh-drone"}
  end
end

local function retarget(m)
  local unit = m.unit
  local target = unit.surface.find_nearest_enemy{position = unit.position, max_distance = config.MOVER_SEARCH,
    force = unit.force}
  -- Nur bei neuem Ziel (oder ohne Befehl) einen Befehl geben: jeder Befehl startet eine Wegsuche, und die
  -- Einheiten werden hier ohnehin geschoben (Leistung, User 2026-12-02).
  local same = target == m.target and unit.commandable and unit.commandable.has_command
  m.target = target
  if not same and target and target.valid and unit.commandable then
    unit.commandable.set_command{type = defines.command.attack, target = target,
      distraction = defines.distraction.by_anything}
  end
end

function movers.on_tick(event)
  local all = storage.movers
  if not all or next(all) == nil then return end
  local refresh = event.tick % 30 == 0
  for id, m in pairs(all) do
    local unit = m.unit
    if not unit.valid then
      all[id] = nil
    else
      if refresh or not (m.target and m.target.valid) then retarget(m) end
      local target = m.target
      if target and target.valid then
        local p, t = unit.position, target.position
        local dx, dy = t.x - p.x, t.y - p.y
        local d = math.sqrt(dx * dx + dy * dy)
        local stop = (m.flying and config.DRONE_STOP or config.SOLDIER_STOP)
        if d > stop then
          local step = m.flying and config.DRONE_STEP or config.SOLDIER_STEP
          local nx, ny = p.x + dx / d * step, p.y + dy / d * step
          local tile = not m.flying and unit.surface.get_tile(nx, ny)
          if m.flying or (tile.valid and tile.name ~= "empty-space") then
            unit.teleport{nx, ny}
          end
        end
      end
    end
  end
end

return movers
