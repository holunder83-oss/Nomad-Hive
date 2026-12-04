data:extend{
  {
    -- Spielstart (User, 2026-12-04): Nomad-Mutterschiff, normaler Factorio-Start oder Kolonisator-Flotte (in Arbeit).
    -- scripts/start.lua, gilt nur für neue Spiele.
    type = "string-setting",
    name = "nh-start",
    setting_type = "startup",
    default_value = "nomad",
    allowed_values = {"nomad", "vanilla", "colonizer"},
    order = "a"
  },
  {
    -- Zeitraffer zum Testen: teilt alle Wartezeiten der Hive (Startkampf, Vorlauf, Verweildauer).
    type = "double-setting",
    name = "nh-time-scale",
    setting_type = "runtime-global",
    default_value = 1,
    minimum_value = 0.1,
    maximum_value = 600,
    order = "z"
  },
  {
    -- T.H.U.D von Anfang an (User, 2026-12-01): Trägheitsdämpfer früh und günstig, damit man die Hive-Orte
    -- (Nauvis 1–3 usw.) schon im frühen Spiel weich anfliegen, landen und wieder abheben kann.
    type = "bool-setting",
    name = "nh-early-thud",
    setting_type = "startup",
    default_value = true,
    order = "b"
  }
}

-- Spielweise (User, 2026-12-03: „Mod-Einstellungen, damit jeder so spielen kann, wie er will“). Alle runtime-global:
-- jederzeit im laufenden Spiel änderbar. Gelesen über config.opt("<name ohne nh->").
local function flag(name, order, default)
  return {type = "bool-setting", name = "nh-" .. name, setting_type = "runtime-global",
    default_value = default ~= false, order = "c" .. order}
end
data:extend{
  flag("ship-attacks", "a"),
  flag("invasions", "b"),
  flag("raids", "c"),
  flag("missions", "d"),
  flag("trader", "e"),
  flag("boarding", "f"),
  flag("base-growth", "g"),
  flag("biters-fight", "h"),
  flag("manual-fire", "i"),
  flag("victory", "j"),
  flag("mothership-game-over", "k", false),
  {type = "double-setting", name = "nh-frequency", setting_type = "runtime-global", default_value = 1,
    minimum_value = 0.25, maximum_value = 4, order = "d-a"},
  {type = "int-setting", name = "nh-strength", setting_type = "runtime-global", default_value = 0,
    minimum_value = -2, maximum_value = 3, order = "d-b"}
}
