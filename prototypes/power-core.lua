-- Unsichtbarer Stromkern der Hive-Kraftwerke: sitzt in jeder Dampfturbine / jedem Fusionsgenerator eines
-- Hive-Schiffs und liefert dort den Strom (das Kraftwerk selbst laeuft nicht wirklich). Wird vom Skript
-- entfernt, sobald Turbine/Generator, Waermetauscher oder Reaktor des Moduls zerstoert sind.
data:extend{
  {
    type = "electric-energy-interface",
    name = "nh-hive-power-core",
    icon = "__base__/graphics/icons/steam-turbine.png",
    flags = {"not-on-map", "not-blueprintable", "not-deconstructable", "not-flammable", "no-copy-paste",
      "placeable-off-grid"},
    hidden = true,
    selectable_in_game = false,
    max_health = 1,
    -- so gross wie Turbine/Dampfmaschine/Fusionsgenerator (3x5, stehend): Masten, die das Kraftwerk versorgen,
    -- erreichen damit auch den Kern (ein kleiner Kern in der Mitte lag oft ausserhalb der Mastreichweite).
    collision_box = {{-1.3, -2.3}, {1.3, 2.3}},
    collision_mask = {layers = {}},
    selection_box = {{-1.3, -2.3}, {1.3, 2.3}},
    energy_source = {type = "electric", buffer_capacity = "1MJ", usage_priority = "primary-output",
      input_flow_limit = "0W", output_flow_limit = "100GW"},  -- Leistung setzt das Skript (power_production); 100 MW deckelten Basen am Boden
    energy_production = "0W",
    energy_usage = "0W",
    gui_mode = "none"
  }
}
