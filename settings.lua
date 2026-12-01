data:extend{
  {
    -- Zeitraffer zum Testen: teilt alle Wartezeiten der Hive (Startkampf, Vorlauf, Verweildauer).
    type = "double-setting",
    name = "nh-time-scale",
    setting_type = "runtime-global",
    default_value = 1,
    minimum_value = 0.1,
    maximum_value = 600,
    order = "a"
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
