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
    -- Kolonie-Plätze unsichtbar, nur per Fenster erreichbar (scripts/hive-travel.lua); der Gleba-Hive ist eine Mutter
    -- und bleibt sichtbar und normal anfliegbar.
    hive.hidden = parent_name ~= "gleba"
    hive.label_orientation = 0.15
    hive.auto_save_on_first_trip = false
    hive.asteroid_spawn_influence = 0
    -- Kein Einfrieren (Aquilo): sonst stünden Geschütze und Roboports der Hive still.
    hive.entities_require_heating = false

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

-- Haupt-Hive ("Hive", nh-hive-prime): Endgegner weit hinter Aquilo, Gelände wie Vulkanus (ohne Heizpflicht),
-- erreichbar über eine lange Verbindung von Aquilo. Aufgedeckt mit der Entdeckung von Aquilo.
do
  local look, near = data.raw.planet["vulcanus"], data.raw.planet["aquilo"]
  if look and near then
    local dark = {r = 0.75, g = 0.1, b = 0.15}
    local prime = table.deepcopy(look)
    prime.name = "nh-hive-prime"
    prime.localised_name = nil
    prime.localised_description = {"space-location-description.nh-hive-prime"}
    prime.order = "z[nh-hive-prime]"
    prime.distance = near.distance + 8
    prime.orientation = (near.orientation + 0.02) % 1
    prime.magnitude = 1.1
    prime.gravity_pull = 0
    prime.draw_orbit = false
    prime.auto_save_on_first_trip = true
    prime.asteroid_spawn_influence = 0
    prime.icons = {{icon = look.icon, icon_size = look.icon_size or 64, tint = dark}}
    prime.icon = nil
    if look.starmap_icon then
      prime.starmap_icons = {{icon = look.starmap_icon, icon_size = look.starmap_icon_size or 512, tint = dark}}
      prime.starmap_icon = nil
    end
    local mgs = prime.map_gen_settings
    local ent = mgs and mgs.autoplace_settings and mgs.autoplace_settings.entity and mgs.autoplace_settings.entity.settings
    if ent then
      for entity_name in pairs(ent) do
        if entity_name:find("demolisher") or entity_name:find("spawner") or entity_name:find("worm") then ent[entity_name] = nil end
      end
    end
    data:extend{
      prime,
      {
        type = "space-connection",
        name = "aquilo-nh-hive-prime",
        subgroup = "planet-connections",
        from = "aquilo",
        to = "nh-hive-prime",
        order = "z[nh-hive]-z[prime]",
        length = 30000,
        icons = {
          {icon = "__space-age__/graphics/icons/planet-route.png"},
          {icon = near.icon, icon_size = near.icon_size or 64, scale = 0.333, shift = {-6, -6}},
          {icon = look.icon, icon_size = look.icon_size or 64, tint = dark, scale = 0.333, shift = {6, 6}}
        },
        asteroid_spawn_definitions = table.deepcopy(data.raw["space-connection"]["aquilo-solar-system-edge"]
          and data.raw["space-connection"]["aquilo-solar-system-edge"].asteroid_spawn_definitions)
      }
    }
  end
end

-- Missions-Plätze (User: „Missionen dazu wären super cool“): sechs versteckte Orte „Hive-Signal Alpha … Zeta“,
-- je am Rand eines Planeten, Gelände wie dieser Planet (Planeten lassen sich nur beim Laden anlegen). Zur Laufzeit
-- öffnet ein Signal einen freien Platz mit frischer Oberfläche und einem Hive-Vorposten; zerstört → Platz weg.
local MISSIONS = {
  {"mission-1", "nauvis", 2.0, -0.02}, {"mission-2", "vulcanus", 2.2, 0.03}, {"mission-3", "gleba", 2.0, -0.03},
  {"mission-4", "fulgora", 2.4, 0.025}, {"mission-5", "aquilo", 2.6, -0.02}, {"mission-6", "nauvis", 3.0, 0.04}
}
local violet = {r = 0.8, g = 0.4, b = 1}
for _, m in pairs(MISSIONS) do
  local key, near_name, dd, dor = m[1], m[2], m[3], m[4]
  local near = data.raw.planet[near_name]
  if near then
    local name = "nh-hive-" .. key
    local planet = table.deepcopy(near)
    planet.name = name
    planet.localised_name = nil
    planet.localised_description = {"space-location-description.nh-hive-mission"}
    planet.order = (near.order or near_name) .. "-zz[" .. key .. "]"
    planet.distance = near.distance + dd
    planet.orientation = (near.orientation + dor) % 1
    planet.magnitude = (near.magnitude or 1) * 0.35
    planet.gravity_pull = 0
    planet.draw_orbit = false
    planet.hidden = true
    planet.auto_save_on_first_trip = false
    planet.asteroid_spawn_influence = 0
    planet.entities_require_heating = false
    planet.icons = {{icon = near.icon or near.icons[1].icon, icon_size = near.icon_size or 64, tint = violet}}
    planet.icon = nil
    if near.starmap_icon then
      planet.starmap_icons = {{icon = near.starmap_icon, icon_size = near.starmap_icon_size or 512, tint = violet}}
      planet.starmap_icon = nil
    end
    local mgs = planet.map_gen_settings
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
      planet,
      {
        type = "space-connection", name = near_name .. "-" .. name, subgroup = "planet-connections",
        from = near_name, to = name, order = "z[nh-mission]-" .. key, length = 4000,
        icons = {
          {icon = "__space-age__/graphics/icons/planet-route.png"},
          {icon = near.icon or near.icons[1].icon, icon_size = near.icon_size or 64, scale = 0.333, shift = {-6, -6}},
          {icon = planet.icons[1].icon, icon_size = planet.icons[1].icon_size, tint = violet, scale = 0.333, shift = {6, 6}}
        }
      }
    }
  end
end

-- Keine Flugverbindungen zu Kolonie-Plätzen und Missionen (Wunsch des Users): hin und zurück nur über das Fenster
-- (scripts/hive-travel.lua), der normale Flugplan erreicht sie nicht.
for name, conn in pairs(data.raw["space-connection"]) do
  local hive_end = (conn.to and conn.to:find("^nh%-hive%-") and conn.to) or (conn.from and conn.from:find("^nh%-hive%-") and conn.from)
  -- Die zwei Mütter (Gleba-Hive, Haupt-Hive) behalten ihre Verbindung.
  if hive_end and hive_end ~= "nh-hive-gleba" and hive_end ~= "nh-hive-prime" then
    data.raw["space-connection"][name] = nil
  end
end
