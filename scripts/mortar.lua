-- Einschlag einer Mauerbrecher-Granate: Mauern und Tore im Umkreis bekommen viel Schaden, alles andere wenig.
-- Spieler-Hubs bleiben heil, Hive-Hubs nehmen Schaden. Spieler-Granate trifft die Hive und Beisser,
-- Hive-Granate trifft alle anderen.

local config = require("scripts.config")
local shields = require("scripts.shields")

local mortar = {}

local WALLS = {wall = true, gate = true}

function mortar.on_trigger(event)
  local id = event.effect_id
  if id ~= "nh-mortar" and id ~= "nh-mortar-hive" then return end
  local surface = game.surfaces[event.surface_index]
  local pos = event.target_position
  if not (surface and pos) then return end
  local attacker
  if id == "nh-mortar-hive" then
    attacker = game.forces[config.FORCE]
  else
    local source = event.source_entity or event.cause_entity
    attacker = source and source.valid and source.force or game.forces["player"]
  end
  if not attacker then return end
  for _, e in pairs(surface.find_entities_filtered{position = pos, radius = config.MORTAR_RADIUS}) do
    -- Hubs der Spieler nie, Hive-Hubs schon (sie fallen im Schiffskampf, wie bei der Railgun).
    if e.valid and e.is_entity_with_health and (e.type ~= "space-platform-hub" or e.force.name == config.FORCE)
      and e.force ~= attacker
      and attacker.is_enemy(e.force) then
      local amount = WALLS[e.type] and config.MORTAR_WALL_DAMAGE or config.MORTAR_OTHER_DAMAGE
      shields.direct_damage(e, shields.absorb_at(e, amount), attacker, "explosion")
    end
  end
end

return mortar
