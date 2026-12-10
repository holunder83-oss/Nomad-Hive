-- Hive-Orte: zu jedem Planeten ein eigener kleiner Planet "nh-hive-<planet>" daneben (z. B. Vulkanus-Hive).
-- Oben (Orbit) die Hive-Station, unten die Hive-Basis, die die Schiffe dieses Planeten baut.
-- Eigener Planet mit Oberfläche, damit T.H.U.D dort landen kann (Thud legt in data-final-fixes für jeden
-- Planeten einen Landeweg an). Gesperrt, bis ein Skript ihn freischaltet; zerstört wird er wieder gesperrt.

local HIVE_PLANETS = {"gleba"}  -- nur noch der Gleba-Hive (Mutter); Kolonien/Missionen: Plätze unten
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
    -- Keine Würmer (Vulkanus-„Zerstörer“ kommen über territory_settings, nicht über Autoplace; User, 2026-12-03)
    if mgs then mgs.territory_settings = nil end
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
    -- Keine Würmer (Vulkanus-„Zerstörer“ kommen über territory_settings, nicht über Autoplace; User, 2026-12-03)
    if mgs then mgs.territory_settings = nil end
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

-- Plätze für Kolonien und Missionen (User, 2026-11-29): je Planet drei kleine Orte „<Planet> 1–3“, von Anfang an
-- sichtbar und normal anfliegbar, nah am Planeten, Gelände wie dieser. Die Oberfläche wird für eine Kolonie oder
-- Mission erzeugt und danach wieder gelöscht (scripts/hive-sites.lua); dazwischen ist der Platz leer.
-- User 2026-12-08: auch die ERM-Heimatwelten Char (Zerg), Erde (Rote Armee) und Aiur (Protoss) – nur wenn die Rasse
-- aktiv ist (sonst gibt es den Planeten nicht); dort Missionen der jeweiligen Rasse (config.HOME_RACE).
local SLOT_PLANETS = {"nauvis", "vulcanus", "gleba", "fulgora", "aquilo", "char", "earth", "aiur"}
local SLOT_POS = {{0.9, 0.018}, {1.5, -0.016}, {2.1, 0.03}}  -- {Abstand +, Winkel +} je Platz
-- Vulkanus hat keine eigene Beschriftungsrichtung, sein Name steht rechts daneben – dort lagen Platz 1 und 3 (User
-- 2026-12-07: „Vulkanus 1 und 3 verdecken immer noch den Namen“). Daher als Spalte genau über dem Planeten
-- (1,8 / 3,4 / 5,0 Einheiten nach oben, umgerechnet in Abstand/Winkel).
local SLOT_POS_OF = {vulcanus = {{1.505, -0.0147}, {2.906, -0.0247}, {4.349, -0.0328}}}
-- Planeten ohne label_orientation (Name rechts daneben, z. B. Char/Erde/Aiur): dieselbe Spalte darüber, berechnet.
local function column_above(near)
  local d, o = near.distance, near.orientation
  local x, y = d * math.sin(o * 2 * math.pi), -d * math.cos(o * 2 * math.pi)
  local out = {}
  for _, up in ipairs{1.8, 3.4, 5.0} do
    local ny = y - up
    local nd = math.sqrt(x * x + ny * ny)
    local no = math.atan2(x, -ny) / (2 * math.pi)
    local dO = (no - o + 0.5) % 1 - 0.5
    out[#out + 1] = {nd - d, dO}
  end
  return out
end
local COLUMN = {char = true, earth = true, aiur = true}
-- Gegner der ERM-Heimatwelten: Autoplace-Regler und Gebäude-Einträge (Nester/Türme) der Rassen
local function strip_enemies(mgs)
  if not mgs then return end
  if mgs.autoplace_controls then
    for ctrl in pairs(mgs.autoplace_controls) do
      if ctrl:find("enemy") then mgs.autoplace_controls[ctrl] = nil end
    end
  end
  local ent = mgs.autoplace_settings and mgs.autoplace_settings.entity and mgs.autoplace_settings.entity.settings
  if ent then
    for entity_name in pairs(ent) do
      if data.raw["unit-spawner"][entity_name] or data.raw.turret[entity_name] or entity_name:find("^enemy_erm") then
        ent[entity_name] = nil
      end
    end
  end
end
for _, near_name in pairs(SLOT_PLANETS) do
  local near = data.raw.planet[near_name]
  if near then
    local layout = SLOT_POS_OF[near_name] or (COLUMN[near_name] and column_above(near)) or SLOT_POS
    for n, pos in ipairs(layout) do
      local name = "nh-hive-" .. near_name .. "-" .. n
      local planet = table.deepcopy(near)
      planet.name = name
      -- Name (User 2026-12-10): „Nauvis-Sektor Alpha/Beta/Gamma“ statt „Nauvis 1–3“
      planet.localised_name = {"space-location-name.nh-slot", {"space-location-name." .. near_name},
        {"space-location-name.nh-sector-" .. n}}
      planet.localised_description = {"space-location-description.nh-slot"}
      planet.order = (near.order or near_name) .. "-zz[slot-" .. n .. "]"
      planet.distance = near.distance + pos[1]
      planet.orientation = (near.orientation + pos[2]) % 1
      planet.magnitude = (near.magnitude or 1) * 0.3
      planet.gravity_pull = 0
      planet.draw_orbit = false
      planet.auto_save_on_first_trip = false
      planet.asteroid_spawn_influence = 0
      planet.entities_require_heating = false
      planet.label_orientation = 0.25
      -- User (2026-12-04): Plätze in der Originalfarbe des Planeten („ist ja derselbe Planet“), Nummer unten rechts.
      local number = {icon = "__base__/graphics/icons/signal/signal_" .. n .. ".png", icon_size = 64, scale = 0.3,
        shift = {9, 9}, floating = true}
      planet.icons = {{icon = near.icon or near.icons[1].icon, icon_size = near.icon_size or 64}, number}
      planet.icon = nil
      local mgs = planet.map_gen_settings
      -- Keine Würmer (Vulkanus-„Zerstörer“ kommen über territory_settings, nicht über Autoplace; User, 2026-12-03)
      if mgs then mgs.territory_settings = nil end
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
        strip_enemies(mgs)
      end
      data:extend{
        planet,
        {
          type = "space-connection", name = near_name .. "-" .. name, subgroup = "planet-connections",
          from = near_name, to = name, order = "z[nh-slot]-" .. near_name .. "-" .. n, length = 1500,
          icons = {
            {icon = "__space-age__/graphics/icons/planet-route.png"},
            {icon = near.icon or near.icons[1].icon, icon_size = near.icon_size or 64, scale = 0.333, shift = {-6, -6}},
            {icon = planet.icons[1].icon, icon_size = planet.icons[1].icon_size, scale = 0.333, shift = {6, 6}},
            {icon = number.icon, icon_size = 64, scale = 0.2, shift = {12, 12}, floating = true}
          }
        }
      }
    end
  end
end
