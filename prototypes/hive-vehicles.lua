-- Hive-Fahrzeuge (Wunsch des Users: Fahrzeuge aller Mods auch für die Hive). Läuft in data-final-fixes, damit die
-- Fahrzeuge aller Mods schon da sind.
--   car            → eine Hive-Einheit "nh-v-<name>" mit dem Aussehen (rot), Leben und der Bordwaffe des Fahrzeugs;
--                    läuft und zielt mit der normalen Gegner-KI (Fahrer kann Factorio nicht steuern).
--   spider-vehicle → bleibt ein echtes Fahrzeug; das Skript fährt es per Autopilot (scripts/hive-vehicles.lua).
--   Einheiten anderer Mods (Robot Army: Droiden) → werden direkt benutzt.
-- Die Liste mit Stärke geht als mod-data "nh-vehicles" an das Skript.

local RED = {r = 1, g = 0.45, b = 0.4, a = 1}
local template = data.raw.unit["nh-soldier"]
local OTHER_UNITS = {"droid-rifle", "droid-smg", "droid-rocket", "droid-flame", "terminator"}

local list = {}

local function is_effect_layer(layer)
  return layer.draw_as_shadow or layer.draw_as_glow or layer.draw_as_light
end

-- Ebenen einer (Rotated)Animation flach sammeln.
local function layers_of(anim, out)
  if not anim then return out end
  if anim.layers then
    for _, l in pairs(anim.layers) do layers_of(l, out) end
  else
    out[#out + 1] = anim
  end
  return out
end

local function red_layers(anim, count)
  local out = {}
  for _, l in pairs(layers_of(table.deepcopy(anim), {})) do
    if count and l.direction_count and l.direction_count ~= count then return nil end
    if not is_effect_layer(l) then
      l.tint = RED
      l.apply_runtime_tint = nil
    end
    out[#out + 1] = l
  end
  return out
end

-- Munition für eine Waffe: die erste Munition mit passender Kategorie.
local function ammo_for(categories)
  for _, cat in pairs(categories) do
    for _, ammo in pairs(data.raw.ammo) do
      if ammo.ammo_category == cat and ammo.ammo_type then
        local t = ammo.ammo_type
        if t[1] then t = t[1] end
        return cat, table.deepcopy(t)
      end
    end
  end
end

-- Angriff aus der ersten brauchbaren Bordwaffe. Ströme (Flammenwerfer) gehen bei Einheiten, wie bei Würmern.
local function attack_of(car)
  for _, gun_name in pairs(car.guns or {}) do
    local gun = data.raw.gun[gun_name]
    local ap = gun and table.deepcopy(gun.attack_parameters)
    if ap then
      local cats = ap.ammo_categories or (ap.ammo_category and {ap.ammo_category}) or {}
      if not ap.ammo_type then
        local cat, t = ammo_for(cats)
        if cat then
          ap.ammo_type = t
          ap.ammo_category = cat
        end
      end
      if ap.ammo_type then
        ap.ammo_categories = nil
        ap.ammo_consumption_modifier = nil
        return ap
      end
    end
  end
end

-- Zweitwaffe der Flugzeuge (User, 2026-12-04: „zwei Waffen per Skript“): Eine Einheit hat nur einen Angriff (das
-- Maschinengewehr); die typische Zweitwaffe feuert scripts/air-weapons.lua in Abständen aufs nächste Ziel.
-- Wahl: Kanone vor Napalm/Flammen vor Raketen; Munition fest (keine Atom-/Uran-Munition).
local SECOND_RANK = {["cannon-shell"] = 3, flamethrower = 2, rocket = 1}
local SECOND_AMMO = {
  ["cannon-shell"] = {"high-explosive-cannon-shell", "explosive-cannon-shell", "cannon-shell"},
  flamethrower = {"napalm", "flamethrower-ammo"},
  rocket = {"rocket"},
}
local function second_weapon(car)
  local best, best_rank, best_ap
  for _, gun_name in pairs(car.guns or {}) do
    local gun = data.raw.gun[gun_name]
    local ap = gun and gun.attack_parameters
    local cat = ap and (ap.ammo_category or (ap.ammo_categories and ap.ammo_categories[1]))
    if cat and SECOND_RANK[cat] and SECOND_RANK[cat] > (best_rank or 0) then
      best, best_rank, best_ap = cat, SECOND_RANK[cat], ap
    end
  end
  if not best then return nil end
  for _, ammo_name in pairs(SECOND_AMMO[best]) do
    local ammo = data.raw.ammo[ammo_name]
    local t = ammo and ammo.ammo_type
    if t and t[1] then t = t[1] end
    local action = t and t.action
    if action and action[1] then action = action[1] end
    local d = action and action.action_delivery
    if d and d[1] then d = d[1] end
    if d and (d.type == "projectile" or d.type == "stream") then
      -- Abstand: Takt der Bordwaffe, aber höchstens alle 1,5 s (Raketen) bzw. 3 s (Kanone/Napalm)
      local every = math.max(best == "rocket" and 90 or 180, math.floor((best_ap.cooldown or 30) * 3))
      return {kind = d.type, name = d.projectile or d.stream, every = every, range = best_ap.range or 30,
        min_range = best_ap.min_range or 0, speed = d.starting_speed or 0.3, cat = best, ammo = ammo_name}
    end
  end
end
NH_AIR_WEAPONS = NH_AIR_WEAPONS or {}

-- Reine Transportfahrzeuge ohne Kampfsinn (User, 2026-12-04: „das Cargo macht keinen Sinn“) werden keine Einheiten –
-- weder für die Hive noch als eigene Truppe (prototypes/ally-vehicles.lua baut nur auf nh-v-* auf).
local NO_COMBAT = {["cargo-plane"] = true, ["cargo-plane-carbon-fiber"] = true}

for name, car in pairs(data.raw.car) do
  if not car.hidden and car.animation and not NO_COMBAT[name] then
    local ap = attack_of(car)
    local body = red_layers(car.animation)
    if ap and body then
      local count = body[1].direction_count
      local frames = body[1].frame_count or 1
      local turret = car.turret_animation and red_layers(car.turret_animation, count)
      if turret then
        -- Alle Ebenen brauchen gleich viele Bilder: Einzelbild-Türme so oft wiederholen wie die Wanne Bilder hat.
        for _, l in pairs(turret) do
          local f = (l.frame_count or 1) * (l.repeat_count or 1)
          if f ~= frames then
            if (l.frame_count or 1) == 1 then l.repeat_count = frames else turret = nil break end
          end
        end
      end
      for _, l in pairs(body) do
        if (l.frame_count or 1) * (l.repeat_count or 1) ~= frames then body = nil break end
      end
      if body and turret then
        for _, l in pairs(turret) do
          l.max_advance = body[1].max_advance
          l.animation_speed = body[1].animation_speed
          body[#body + 1] = l
        end
      end
      if not body then goto skip end
      local unit = table.deepcopy(template)
      unit.name = "nh-v-" .. name
      unit.localised_name = {"entity-name.nh-hive-vehicle", car.localised_name or {"entity-name." .. name}}
      unit.icons = car.icons and table.deepcopy(car.icons) or {{icon = car.icon, icon_size = car.icon_size or 64}}
      for _, i in pairs(unit.icons) do i.tint = RED end
      unit.icons = require("prototypes.vehicle-icons").for_car(name, RED) or unit.icons
      unit.icon = nil
      unit.order = "z[nomad-hive]-v[" .. name .. "]"
      unit.max_health = car.max_health or 500
      unit.resistances = table.deepcopy(car.resistances)
      unit.collision_box = table.deepcopy(car.collision_box)
      unit.selection_box = table.deepcopy(car.selection_box)
      unit.sticker_box = nil
      unit.corpse = car.corpse
      unit.dying_explosion = car.dying_explosion
      unit.run_animation = {layers = body}
      ap.animation = {layers = table.deepcopy(body)}
      unit.attack_parameters = ap
      -- Schwere Fahrzeuge langsamer: 0,2 (leicht) bis 0,07 Felder/Tick.
      unit.movement_speed = math.max(0.07, math.min(0.2, 0.22 - unit.max_health / 15000))
      unit.distance_per_frame = 0.25
      unit.rotation_speed = 0.02
      -- Factorio erlaubt höchstens 100 (Fahrzeuge anderer Mods können weiter schießen, Meldung 2026-12-13)
      unit.vision_distance = math.min(100, math.max(30, (ap.range or 20) + 10))
      unit.has_belt_immunity = true
      unit.working_sound = car.working_sound
      -- Flugzeuge (z. B. Mod „Aircraft“: Fahrzeuge ohne Kollisionsebene) fliegen wie die Kampfdrohnen: Kollisionsebene
      -- nh_drone (nur untereinander) → über Wasser, Klippen, Mauern und Gebäude hinweg; schneller.
      local air = car.collision_mask and not next(car.collision_mask.layers or {})
      if air then
        -- Hauptwaffe Maschinengewehr: feste Munition (panzerbrechend) und höchstens 10 Schuss/s – vorher kam zufällig
        -- Uran-Munition mit 20 Schuss/s (ein Geschütz in 1 s weg).
        if ap.ammo_category == "bullet" and data.raw.ammo["piercing-rounds-magazine"] then
          local t = data.raw.ammo["piercing-rounds-magazine"].ammo_type
          ap.ammo_type = table.deepcopy(t[1] or t)
          ap.cooldown = math.max(ap.cooldown or 6, 6)
          -- User 2026-12-04: „MG bisschen zu stark“ → halber Schaden (Munitionsverbrauch bleibt)
          ap.damage_modifier = 0.5
        end
        NH_AIR_WEAPONS[unit.name] = second_weapon(car)
        unit.collision_mask = {layers = {nh_drone = true}}
        unit.movement_speed = math.max(0.18, math.min(0.3, 0.32 - unit.max_health / 15000))
        unit.distance_per_frame = 0.5
      end
      list[#list + 1] = {name = unit.name, kind = "unit", source = name, cat = ap.ammo_category, air = air or nil,
        score = unit.max_health + 20 * (ap.range or 20)}
      data:extend{unit}
    end
  end
  ::skip::
end

for name, spider in pairs(data.raw["spider-vehicle"]) do
  if not spider.hidden and spider.guns and #spider.guns > 0 then
    list[#list + 1] = {name = name, kind = "spider", score = (spider.max_health or 3000) * 1.5 + 1000}
  end
end

for _, name in pairs(OTHER_UNITS) do
  local u = data.raw.unit[name]
  if u then
    local uap = u.attack_parameters
    list[#list + 1] = {name = name, kind = "unit", source = name,
      cat = uap and (uap.ammo_category or (uap.ammo_type and uap.ammo_type.category)),
      score = (u.max_health or 200) + 20 * (u.attack_parameters and u.attack_parameters.range or 15)}
  end
end

table.sort(list, function(a, b) return a.score < b.score end)
data:extend{{type = "mod-data", name = "nh-vehicles", data = {list = list}}}
