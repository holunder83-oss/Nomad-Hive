-- Geschosse fuer den Schiffskampf: Das Skript erzeugt sie am Rand des getroffenen Schiffs,
-- sie fliegen sichtbar auf ein Ziel zu. Schaden pro Geschoss, Anzahl pro Salve in scripts/config.lua.

-- Kugeln fliegen auf einen Punkt (mit Streuung) und treffen, was dort steht (Radius 0,6, nur Gegner
-- des Schuetzen). Steht dort nichts, geht der Schuss ins Leere.
local function shot(name, damage, kind)
  return {
    type = "projectile",
    name = name,
    flags = {"not-on-map"},
    hidden = true,
    acceleration = 0,
    action = {
      {
        type = "area",
        radius = 0.6,
        force = "enemy",
        action_delivery = {
          type = "instant",
          target_effects = {{type = "damage", damage = {amount = damage, type = kind or "physical"}}}
        }
      },
      {
        type = "direct",
        action_delivery = {
          type = "instant",
          target_effects = {{type = "create-entity", entity_name = "small-explosion-hit"}}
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
      {type = "damage", damage = {amount = 40, type = "laser"}}
    }
  }
}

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

data:extend{
  bolt,
  targeting,
  shot("nh-shot-firearm", 5),
  shot("nh-shot-piercing", 8),
  shot("nh-shot-uranium", 24)
}
