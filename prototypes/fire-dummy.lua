-- Scheinziel für echtes Feuern im Schiffskampf (scripts/real-fire.lua, User 2026-12-10: „wenn eine Salve geschossen wird,
-- sollen alle Geschütze echt feuern“): unsichtbar, ohne Kollision (steht auch über leerem Raum), nicht anwählbar.
data:extend{{type = "simple-entity-with-force", name = "nh-fire-dummy", icon = "__core__/graphics/empty.png", icon_size = 1,
  flags = {"not-on-map", "placeable-off-grid", "not-blueprintable", "not-deconstructable", "not-selectable-in-game",
    "no-copy-paste", "not-in-kill-statistics"},
  hidden = true, max_health = 1000000, collision_mask = {layers = {}}, collision_box = {{-0.4, -0.4}, {0.4, 0.4}},
  selection_box = {{-0.4, -0.4}, {0.4, 0.4}}, selectable_in_game = false,
  picture = {filename = "__core__/graphics/empty.png", size = 1}}}
