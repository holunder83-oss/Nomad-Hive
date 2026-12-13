-- Geschosse fuer den Schiffskampf: Das Skript erzeugt sie am Rand des getroffenen Schiffs,
-- sie fliegen sichtbar auf ein Ziel zu. Schaden pro Geschoss, Anzahl pro Salve in scripts/config.lua.

-- Kugeln fliegen waagerecht aus der Richtung des Feindschiffs ueber das Schiff und treffen das erste
-- Gebaeude auf ihrem Weg (Mauern am Rand fangen sie ab). Trifft eine nichts, fliegt sie ins Leere.
local SPRAY_SALVO = 3
local function shot(name, damage, kind)
  return {
    type = "projectile",
    name = name,
    flags = {"not-on-map"},
    hidden = true,
    acceleration = 0,
    collision_box = {{-0.05, -0.25}, {0.05, 0.25}},
    hit_at_collision_position = true,
    action = {
      type = "direct",
      action_delivery = {
        type = "instant",
        target_effects = {
          {type = "damage", damage = {amount = damage, type = kind or "physical"}},
          {type = "create-entity", entity_name = "small-explosion-hit"}
        }
      }
    },
    animation = {
      filename = "__base__/graphics/entity/bullet/bullet.png",
      draw_as_glow = true,
      width = 3,
      height = 50,
      priority = "high"
    }
  }
end

-- Laserblitz (Lasertuerme im Schiffskampf, Salven), Grafik vom Grundspiel-Laser.
local bolt = table.deepcopy(data.raw["projectile"]["laser"])
bolt.name = "nh-laser-bolt"
bolt.hidden = true
bolt.action = {
  type = "direct",
  action_delivery = {
    type = "instant",
    target_effects = {
      {type = "create-entity", entity_name = "laser-bubble"},
      {type = "damage", damage = {amount = 120, type = "laser"}}  -- 1 Blitz je Laserturm und Salve (vorher 3 × 40)
    }
  }
}

bolt.light = {intensity = 0.6, size = 4, color = {r = 1, g = 0.25, b = 0.2}}

-- Farbige Blitze je Waffenart (User: „Animationen sind wichtig, damit man sieht, was was tut“):
-- Plasma (Bob's Plasmatürme) groß und violett mit Einschlag, Tesla hellblau.
local function tinted(name, tint, scale, effect, damage, damage_type)
  local b = table.deepcopy(bolt)
  b.name = name
  local function paint(anim)
    if type(anim) ~= "table" then return end
    if anim.layers then for _, l in pairs(anim.layers) do paint(l) end return end
    anim.tint = tint
    anim.scale = (anim.scale or 1) * scale
    anim.blend_mode = anim.blend_mode or "additive"
  end
  paint(b.animation)
  b.action.action_delivery.target_effects = {
    {type = "create-entity", entity_name = effect},
    {type = "damage", damage = {amount = damage, type = damage_type or "laser"}}
  }
  return b
end

-- Zielwerkzeug: im Kampf-Fenster per Knopf, Rahmen um Schwachpunkte des Feindschiffs.
local targeting = {
  type = "selection-tool",
  name = "nh-targeting",
  icon = "__base__/graphics/icons/laser-turret.png",
  icon_size = 64,
  subgroup = "spawnables",
  order = "z[nomad-hive]-a[targeting]",
  stack_size = 1,
  flags = {"only-in-cursor", "not-stackable", "spawnable"},
  hidden = true,
  select = {
    border_color = {r = 1, g = 0.1, b = 0.1},
    cursor_box_type = "entity",
    mode = {"any-entity"}
  },
  alt_select = {
    border_color = {r = 1, g = 0.6, b = 0.1},
    cursor_box_type = "entity",
    mode = {"any-entity"}
  }
}

-- Feuer-Werkzeug (User, 2026-12-02: „erst Waffe auswählen, dann aufs Ziel klicken“): kommt in die Hand, wenn man
-- in der Gefechtsleiste eine Waffe wählt; Klick auf ein Gebäude des Feindschiffs = Salve dorthin.
local fire_control = table.deepcopy(targeting)
fire_control.name = "nh-fire-control"
fire_control.icon = nil
fire_control.icons = {{icon = "__space-age__/graphics/icons/rocket-turret.png", icon_size = 64, tint = {r = 1, g = 0.45, b = 0.35}}}
fire_control.order = "z[nomad-hive]-a[fire-control]"
fire_control.select = {border_color = {r = 1, g = 0.25, b = 0.1}, cursor_box_type = "entity", mode = {"any-entity"}}
fire_control.alt_select = {border_color = {r = 0.6, g = 0.6, b = 0.6}, cursor_box_type = "entity", mode = {"nothing"}}

-- Bergungswerkzeug für Wracks (scripts/wrecks.lua): Klick/Rahmen = vormerken, Rechtsklick = abwählen.
local salvage_tool = table.deepcopy(targeting)
salvage_tool.name = "nh-salvage-tool"
salvage_tool.icon = nil
salvage_tool.icons = {{icon = "__base__/graphics/icons/wooden-chest.png", icon_size = 64},
  {icon = "__base__/graphics/icons/iron-gear-wheel.png", icon_size = 64, scale = 0.28, shift = {-7, 7}}}
salvage_tool.order = "z[nomad-hive]-a[salvage-tool]"
salvage_tool.select = {border_color = {r = 0.35, g = 1, b = 0.45}, cursor_box_type = "copy", mode = {"any-entity"}}
salvage_tool.alt_select = {border_color = {r = 0.6, g = 0.6, b = 0.6}, cursor_box_type = "not-allowed", mode = {"any-entity"}}

data:extend{
  bolt,
  fire_control,
  salvage_tool,
  -- Plasma = Schildbrecher: eigene Schadensart, die Schilde kosten plasma_shield-mal so viel (scripts/shields.lua)
  {type = "damage-type", name = "nh-plasma"},
  tinted("nh-plasma-bolt", {r = 0.8, g = 0.35, b = 1, a = 1}, 2, "explosion", 120, "nh-plasma"),
  tinted("nh-pulse-bolt", {r = 1, g = 0.35, b = 0.6, a = 1}, 0.7, "laser-bubble", 50),
  tinted("nh-tesla-bolt", {r = 0.45, g = 0.85, b = 1, a = 1}, 1.2, "laser-bubble", 120),
  targeting,
  -- Schaden je Kugel × SPRAY_SALVO (= config.COOLDOWN bullet 180 ÷ FIRE_TICKS 60): eine Salve hat so viele Kugeln
  -- wie früher eine Sekunde, aber den Schaden von drei (weniger Geschosse auf einmal = weniger Ruckeln).
  shot("nh-shot-firearm", 5 * SPRAY_SALVO),
  shot("nh-shot-piercing", 8 * SPRAY_SALVO),
  shot("nh-shot-uranium", 24 * SPRAY_SALVO)
}

-- Tesla-Kugel (User 2026-12-09: „Tesla soll als Schuss durch die Luft fliegen, abspringen, wenn verfehlt auch
-- verfehlt“): fliegt wie ein Geschoss, trifft das erste Gebäude im Weg (Elektro-Schaden wie TESLA.damage), meldet
-- den Treffer per Skript-Effekt "nh-tesla-hit" → scripts/combat.lua springt von dort weiter (Kette, Lähmung).
do
  local orb = tinted("nh-tesla-orb", {r = 0.5, g = 0.9, b = 1, a = 1}, 2.2, "laser-bubble", 120, "electric")
  table.insert(orb.action.action_delivery.target_effects, {type = "script", effect_id = "nh-tesla-hit"})
  orb.light = {intensity = 0.8, size = 6, color = {r = 0.45, g = 0.85, b = 1}}
  orb.collision_box = {{-0.3, -0.3}, {0.3, 0.3}}
  orb.hit_at_collision_position = true
  data:extend{orb}
end
-- Nur Grafik: Energie-Schüsse fliegen auf dem eigenen Schiff vom Turm weg (statt eines Strichs, User 2026-12-09)
for _, n in pairs{"nh-laser-bolt", "nh-plasma-bolt", "nh-tesla-orb", "nh-pulse-bolt"} do
  local b = table.deepcopy(data.raw.projectile[n])
  b.name = "nh-fx-" .. n:gsub("^nh%-", "")
  b.hidden = true
  b.action, b.final_action, b.collision_box, b.force_condition = nil, nil, nil, nil
  data:extend{b}
end

-- Tesla-Kettenblitz im Schiffskampf (scripts/combat.lua tesla_chain): Space-Age-Strahlen ohne eigenen Schaden
-- (den macht das Skript), nh-tesla-beam-start / nh-tesla-beam-bounce.
for _, n in pairs{"chain-tesla-turret-beam-start", "chain-tesla-turret-beam-bounce"} do
  local b = data.raw.beam and data.raw.beam[n]
  if b then
    local c = table.deepcopy(b)
    c.name = n:gsub("^chain%-tesla%-turret", "nh-tesla")
    c.action = nil
    c.damage_interval = 1000
    data:extend{c}
  end
end

-- Salven-Geschosse (User, 2026-12-02: „10 Raketentürme = 10 Raketen“): je Turm und Salve genau ein Geschoss, das
-- dafür den Schaden der ganzen Abklingzeit trägt. SALVO = config.COOLDOWN rocket/cannon-shell ÷ FIRE_TICKS (240/60).
local SALVO = 4
local function scale_damage(t, k)
  if type(t) ~= "table" then return end
  if t.type == "damage" and t.damage and t.damage.amount then t.damage.amount = t.damage.amount * k end
  for _, v in pairs(t) do scale_damage(v, k) end
end
for _, name in pairs{"rocket", "explosive-rocket", "cannon-projectile", "explosive-cannon-projectile",
  "uranium-cannon-projectile", "explosive-uranium-cannon-projectile"} do
  local base = data.raw.projectile[name]
  if base then
    local p = table.deepcopy(base)
    p.name = "nh-salvo-" .. name
    p.hidden = true
    scale_damage(p.action, SALVO)
    scale_damage(p.final_action, SALVO)
    -- Raketen = Flächenschaden (Waffen-Rollen, User 2026-12-03): zusätzlich Splitter im Umkreis um den Einschlag
    if name == "rocket" or name == "explosive-rocket" then
      local splash = {type = "area", radius = 3.5, force = "not-same", action_delivery = {type = "instant",
        target_effects = {{type = "damage", damage = {amount = 240, type = "explosion"}}}}}
      local boom = {type = "direct", action_delivery = {type = "instant",
        target_effects = {{type = "create-entity", entity_name = "big-explosion"}}}}
      if p.action and p.action.type then p.action = {p.action, splash, boom}
      elseif p.action then table.insert(p.action, splash) table.insert(p.action, boom)
      else p.action = {splash, boom} end
    end
    data:extend{p}
  end
end
-- Nur Grafik: Raketen/Granaten fliegen auf dem eigenen Schiff vom Turm Richtung Gegner (Schuss sichtbar).
for _, name in pairs{"rocket", "cannon-projectile"} do
  local base = data.raw.projectile[name]
  if base then
    local p = table.deepcopy(base)
    p.name = "nh-fx-" .. name
    p.hidden = true
    p.action = nil
    p.final_action = nil
    p.collision_box = nil
    p.force_condition = nil
    data:extend{p}
  end
end
-- Raketensalven (User 2026-12-06: „bei Raketen soll man merken, dass Raketen da sind“): statt einer Salven-Rakete
-- (× SALVO Schaden) fliegen SALVO einzelne Raketen kurz nacheinander, je mit normalem Schaden und kleinem Splitter-
-- Umkreis (Summe wie vorher). scripts/combat.lua nimmt nh-burst-<geschoss>, wenn es das gibt.
for _, name in pairs{"rocket", "explosive-rocket"} do
  local base = data.raw.projectile[name]
  if base then
    local p = table.deepcopy(base)
    p.name = "nh-burst-" .. name
    p.hidden = true
    local splash = {type = "area", radius = 2.5, force = "not-same", action_delivery = {type = "instant",
      target_effects = {{type = "damage", damage = {amount = 240 / SALVO, type = "explosion"}}}}}
    local boom = {type = "direct", action_delivery = {type = "instant",
      target_effects = {{type = "create-entity", entity_name = "explosion"}}}}
    if p.action and p.action.type then p.action = {p.action, splash, boom}
    elseif p.action then table.insert(p.action, splash) table.insert(p.action, boom)
    else p.action = {splash, boom} end
    data:extend{p}
  end
end

-- Feuerball im Schiffskampf (User 2026-12-13, Screenshot: Strahlen endeten im leeren All und zündeten dort „Bodenfeuer“;
-- „mach sie zu Projektilen, nur im Space“): Flammenwerfer schießen dort einen Feuerball mit Flammenspur statt des
-- Strahls. Nur Bild – Schaden und Brand macht scripts/combat.lua (flame_hit). Am Boden bleibt der Vanilla-Strahl.
do
  local function fire_anim(scale, speed, tint)
    return {filename = "__base__/graphics/entity/flamethrower-fire-stream/flamethrower-explosion.png",
      priority = "extra-high", line_length = 6, width = 124, height = 108, frame_count = 36, scale = scale,
      animation_speed = speed, draw_as_glow = true, blend_mode = "additive", tint = tint}
  end
  data:extend{
    {type = "trivial-smoke", name = "nh-flame-trail", hidden = true, flags = {"not-on-map"},
      animation = fire_anim(0.5, 1, {r = 1, g = 0.75, b = 0.5, a = 0.7}),
      duration = 24, fade_away_duration = 18, spread_duration = 24, start_scale = 1, end_scale = 0.35,
      affected_by_wind = false, cyclic = true, render_layer = "projectile", show_when_smoke_off = true},
    {type = "projectile", name = "nh-fx-flame", hidden = true, flags = {"not-on-map"}, acceleration = 0,
      animation = fire_anim(0.8, 1, {r = 1, g = 0.9, b = 0.8, a = 1}),
      light = {intensity = 0.8, size = 8, color = {r = 1, g = 0.5, b = 0.15}},
      smoke = {{name = "nh-flame-trail", frequency = 1, position = {0, 0}, deviation = {0.12, 0.12},
        starting_frame = 0, starting_frame_deviation = 20}}}
  }
  -- Der treffende Feuerball auf dem Zielschiff: Kollision mit dem ersten feindlichen Gebäude, kleiner Feuerstoß
  local shot = table.deepcopy(data.raw.projectile["nh-fx-flame"])
  shot.name = "nh-flame-shot"
  shot.collision_box = {{-0.3, -0.3}, {0.3, 0.3}}
  shot.hit_at_collision_position = true
  shot.force_condition = "not-same"
  -- Trifft alles (User 2026-12-13: „dass es mit allem gut kollidiert“): der Standard (player, train, trigger_target)
  -- lässt Bänder, Schienen und andere flache Teile sowie Drohnen (nh_drone) aus.
  shot.hit_collision_mask = {layers = {player = true, train = true, trigger_target = true, object = true, is_object = true,
    is_lower_object = true, transport_belt = true, floor = true, rail = true, elevated_rail = true, nh_drone = true}}
  shot.action = {type = "direct", action_delivery = {type = "instant",
    target_effects = {{type = "create-entity", entity_name = "explosion"}}}}
  data:extend{shot}
  -- Flammen auf der Schildblase (rendering, solange sie nachbrennt)
  data:extend{{type = "animation", name = "nh-shield-flame", filename = "__base__/graphics/entity/fire-flame/fire-flame-01.png",
    line_length = 10, width = 84, height = 130, frame_count = 90, scale = 0.5, animation_speed = 0.5,
    blend_mode = "normal", draw_as_glow = true, shift = {0, -0.6}}}
end
