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

for name, car in pairs(data.raw.car) do
  if not car.hidden and car.animation then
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
      unit.vision_distance = math.max(30, (ap.range or 20) + 10)
      unit.has_belt_immunity = true
      unit.working_sound = car.working_sound
      list[#list + 1] = {name = unit.name, kind = "unit", source = name, cat = ap.ammo_category,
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
