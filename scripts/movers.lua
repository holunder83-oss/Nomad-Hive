-- Bewegung im All: Auf Plattformen bewegen sich Einheiten nicht von selbst (keine Schwerkraft, wie bei der
-- Spielfigur). Das Skript schiebt Hive-Drohnen und -Soldaten jeden Tick ein Stueck zum naechsten Gegner,
-- bis er in Schussweite ist. Soldaten laufen nur ueber Fundament, Flieger (is_flying) auch durch den Raum.

local config = require("scripts.config")

local movers = {}

local function list()
  storage.movers = storage.movers or {}
  return storage.movers
end

-- Halteabstand: höchstens DRONE_STOP/SOLDIER_STOP, aber nie weiter als die eigene Reichweite (ERM-Nahkämpfer wie
-- Zergling/Zealot haben Reichweite 1 und blieben sonst 10 Felder vor dem Ziel stehen, ohne anzugreifen).
local function reach(unit)
  local ap = unit.prototype.attack_parameters
  return ap and ap.range or 1
end

-- Halbe Ausdehnung des Ziels (Reichweite zählt bis zum Rand, die Entfernung hier bis zur Mitte).
local function radius(target)
  local box = target.prototype.collision_box
  return box and math.min(box.right_bottom.x - box.left_top.x, box.right_bottom.y - box.left_top.y) / 2 or 0
end

-- Flieger (User 2026-12-05: „Lass die Flugeinheiten frei fliegen“): Hive-Drohne (Ebene nh_drone) und ERM-Flieger
-- (Mutalisk, Scout, Bomber … Ebene flying, ERM getFlyingCollisionMask) werden auch über leeren Raum geschoben.
local function is_flying(unit)
  local mask = unit.prototype.collision_mask
  local layers = mask and mask.layers or {}
  return unit.name == "nh-drone" or layers.flying or layers.nh_drone or false
end

-- Einheit auf einer Plattform anmelden.
function movers.add(unit)
  if unit and unit.valid and unit.surface.platform then
    local flying = is_flying(unit)
    local stop = math.min(flying and config.DRONE_STOP or config.SOLDIER_STOP, reach(unit) * 0.8)
    list()[unit.unit_number] = {unit = unit, flying = flying, reach = stop}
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
  m.stop = target and target.valid and (m.reach or config.SOLDIER_STOP) + radius(target) or nil
  if not same and target and target.valid and unit.commandable then
    unit.commandable.set_command{type = defines.command.attack, target = target,
      distraction = defines.distraction.by_anything}
  end
end

function movers.on_tick(event)
  local all = storage.movers
  if not all or next(all) == nil then return end
  -- Zielsuche je Einheit alle 30 Ticks, über die Ticks verteilt (vorher alle im selben Tick: Spitze beim Entern)
  local slot = event.tick % 30
  for id, m in pairs(all) do
    local unit = m.unit
    if not unit.valid then
      all[id] = nil
    else
      -- ohne Ziel höchstens alle 15 Ticks neu suchen (vorher jeden Tick, solange kein Gegner in Reichweite war)
      if id % 30 == slot or (not (m.target and m.target.valid) and (m.retry or 0) <= event.tick) then
        retarget(m)
        if not m.target then m.retry = event.tick + 15 end
      end
      local target = m.target
      if target and target.valid then
        local p, t = unit.position, target.position
        local dx, dy = t.x - p.x, t.y - p.y
        local d = math.sqrt(dx * dx + dy * dy)
        local stop = m.stop or (m.flying and config.DRONE_STOP or config.SOLDIER_STOP)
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
