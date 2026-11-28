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
  }
}
