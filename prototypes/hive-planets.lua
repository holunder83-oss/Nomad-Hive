-- Hive-Orte: zu jedem Planeten ein eigener kleiner Planet "nh-hive-<planet>" daneben (z. B. Vulkanus-Hive).
-- Oben (Orbit) die Hive-Station, unten die Hive-Basis, die die Schiffe dieses Planeten baut.
-- Eigener Planet mit Oberfläche, damit T.H.U.D dort landen kann (Thud legt in data-final-fixes für jeden
-- Planeten einen Landeweg an). Gesperrt, bis ein Skript ihn freischaltet; zerstört wird er wieder gesperrt.

local HIVE_PLANETS = {"nauvis", "vulcanus", "gleba", "fulgora", "aquilo"}
local OFFSET = {distance = 1.2, orientation = 0.012}  -- etwas außerhalb, leicht versetzt
local CONNECTION_LENGTH = 3000                      -- kurzer Flug vom Mutterplaneten

local red = {r = 1, g = 0.35, b = 0.35}

for _, parent_name in pairs(HIVE_PLANETS) do
  local parent = data.raw.planet[parent_name]
  if parent then
    local name = "nh-hive-" .. parent_name
    local hive = table.deepcopy(parent)
    hive.name = name
    hive.localised_name = nil  -- space-location-name.nh-hive-<planet>
    hive.localised_description = {"space-location-description.nh-hive"}
    hive.order = (parent.order or parent_name) .. "-z[nh-hive]"
    hive.distance = parent.distance + OFFSET.distance
    hive.orientation = (parent.orientation + OFFSET.orientation) % 1
    hive.magnitude = (parent.magnitude or 1) * 0.45
    hive.gravity_pull = 0
    hive.draw_orbit = false
    hive.label_orientation = 0.15
    hive.auto_save_on_first_trip = false
    hive.asteroid_spawn_influence = 0

    hive.icons = {{icon = parent.icon or parent.icons[1].icon, icon_size = parent.icon_size or 64, tint = red}}
    hive.icon = nil
    if parent.starmap_icon then
      hive.starmap_icons = {{icon = parent.starmap_icon, icon_size = parent.starmap_icon_size or 512, tint = red}}
      hive.starmap_icon = nil
    end

    -- Keine Beißer, Pentapoden oder Dämonen: die Bewohner sind der Hive.
    local mgs = hive.map_gen_settings
    if mgs then
      if mgs.autoplace_controls then
        mgs.autoplace_controls["enemy-base"] = nil
        mgs.autoplace_controls["gleba_enemy_base"] = nil
      end
      local ent = mgs.autoplace_settings and mgs.autoplace_settings.entity and mgs.autoplace_settings.entity.settings
      if ent then
        for entity_name in pairs(ent) do
          if entity_name:find("spawner") or entity_name:find("egg%-raft") or entity_name:find("worm") or
             entity_name:find("demolisher") then
            ent[entity_name] = nil
          end
        end
      end
    end

    data:extend{
      hive,
      {
        type = "space-connection",
        name = parent_name .. "-" .. name,
        subgroup = "planet-connections",
        from = parent_name,
        to = name,
        order = "z[nh-hive]-" .. parent_name,
        icons = {
          {icon = "__space-age__/graphics/icons/planet-route.png"},
          {icon = parent.icon or parent.icons[1].icon, icon_size = parent.icon_size or 64, scale = 0.333,
           shift = {-6, -6}},
          {icon = hive.icons[1].icon, icon_size = hive.icons[1].icon_size, tint = red, scale = 0.333, shift = {6, 6}}
        },
        length = CONNECTION_LENGTH
      }
    }
  end
end
