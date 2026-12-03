-- Landeplatz wählen (User, 2026-12-03: „der Landen-Knopf sollte auch geeignet sein, die Landestelle auszuwählen“):
-- Werkzeug kommt mit dem Knopf „Landeplatz“ am Hub in die Hand; Klick auf den Boden des Planeten darunter = Landeplatz
-- (remote thud.set_landing_site). Thud selbst hat dafür nur „Choose site“ im Fenster eines Trägheitsdämpfers.
data:extend{{
  type = "selection-tool",
  name = "nh-landing-site",
  icons = {{icon = "__base__/graphics/icons/signal/signal-map-marker.png", icon_size = 64, tint = {r = 0.4, g = 1, b = 0.5}}},
  subgroup = "spawnables",
  order = "z[nomad-hive]-a[landing-site]",
  stack_size = 1,
  flags = {"only-in-cursor", "not-stackable", "spawnable"},
  hidden = true,
  select = {border_color = {r = 0.3, g = 1, b = 0.4}, cursor_box_type = "not-allowed", mode = {"nothing"}},
  alt_select = {border_color = {r = 0.6, g = 0.6, b = 0.6}, cursor_box_type = "not-allowed", mode = {"nothing"}}
}}
