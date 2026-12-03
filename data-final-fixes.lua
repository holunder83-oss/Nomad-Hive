-- Nach allen Mods: Baudrohnen der Hive (prototypes/hive-growth.lua), Fahrzeuge aller Mods fuer die Hive
-- (prototypes/hive-vehicles.lua).
require("prototypes.gui-styles")
require("prototypes.hive-growth")
require("prototypes.vehicle-depot")
require("prototypes.hive-vehicles")
require("prototypes.ally-vehicles")
require("prototypes.fire-tools")
require("prototypes.ammo-shots")

-- Hive-Wissenschaft (prototypes/hive-science.lua) in jedes Labor, das Weltraum-Wissenschaft annimmt (auch Mod-Labore).
for _, lab in pairs(data.raw.lab or {}) do
  local inputs = lab.inputs or {}
  local space, has = false, false
  for _, i in pairs(inputs) do
    if i == "space-science-pack" then space = true end
    if i == "nh-hive-science-pack" then has = true end
  end
  if space and not has then table.insert(inputs, "nh-hive-science-pack") end
end
