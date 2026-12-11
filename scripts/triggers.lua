-- Forschungen, die einen Hive-Angriff auslösen (config.TRIGGERS). Eigene Datei, damit auch data-final-fixes sie
-- lesen kann (Warnung im Forschungs-Tooltip, QoL 2026-12-11), ohne config.lua samt Schiffsentwürfen zu laden.
-- tier = Stärke-Stufe, prep = Vorlauf in Minuten, invasion = Landung statt Schiff (pods/crash/landing).
return {
  -- klein, 5 min
  ["metallurgic-science-pack"] = {tier = 1, prep = 5},
  ["electromagnetic-science-pack"] = {tier = 1, prep = 5},
  ["agricultural-science-pack"] = {tier = 1, prep = 5},
  ["asteroid-reprocessing"] = {tier = 1, prep = 5},
  ["artillery"] = {tier = 1, prep = 5},
  ["planet-discovery-vulcanus"] = {tier = 1, prep = 5},
  ["planet-discovery-fulgora"] = {tier = 1, prep = 5},
  ["planet-discovery-gleba"] = {tier = 1, prep = 5},
  -- Nauvis (User 2026-12-06: „sonst ist man von Anfang an quasi in Stufe 4“): sanfter Einstieg vor dem All
  ["advanced-oil-processing"] = {tier = 1, prep = 5},
  ["rocket-silo"] = {tier = 2, prep = 20},
  -- Giesserei: einfacher Kampf (User), bleibt leicht
  ["foundry"] = {tier = 1, prep = 10, fixed = true},
  -- mittel, 20 min
  ["mech-armor"] = {tier = 2, prep = 20},
  ["nuclear-power"] = {tier = 2, prep = 20, invasion = "pods"},
  ["biolab"] = {tier = 3, prep = 20, invasion = "crash"},
  ["cryogenic-science-pack"] = {tier = 3, prep = 20},
  -- schwer, 30 min
  ["fusion-reactor"] = {tier = 4, prep = 30, invasion = "landing"},
  ["railgun"] = {tier = 4, prep = 30},
  ["promethium-science-pack"] = {tier = 4, prep = 30}
}
