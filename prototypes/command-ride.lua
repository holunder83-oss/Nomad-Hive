-- Einsatzzentrale, selbst mitfliegen (scripts/command-ride.lua): Eintrag in Tipps & Tricks. Kategorie aus tips.lua.
data:extend{{
  type = "tips-and-tricks-item",
  name = "nh-tips-command-ride",
  category = "nomad-hive",
  order = "m3",
  starting_status = "unlocked",
  icons = table.deepcopy(data.raw["simple-entity-with-force"]["nh-ground-pod"].icons),
  indent = 1,
}}
