-- Eigene Landekapsel (User 2026-12-06: „Kommt wirklich eine Kapsel und dort heraus kommen die Truppen? Wenn nicht,
-- so machen – auch für Abwürfe auf Planeten“). Nur Bilder für scripts/drop-pods.lua (rendering), aus den
-- Frachtkapsel-Grafiken des Spiels: geschlossen im Flug, Aufsetzen, Öffnen, offen stehend, Schatten, Triebwerk.
local P = "__base__/graphics/entity/cargo-pod/"
local function px(x, y) return {x / 32, y / 32} end
local function sprite(name, file, w, h, shift, extra)
  local s = {type = "sprite", name = name, filename = P .. file, width = w, height = h, shift = shift, scale = 0.5,
    flags = {"no-crop"}}
  for k, v in pairs(extra or {}) do s[k] = v end
  return s
end
local function anim(name, file, w, h, shift, frames, line, extra)
  local a = {type = "animation", name = name, filename = P .. file, width = w, height = h, shift = shift, scale = 0.5,
    frame_count = frames, line_length = line, flags = {"no-crop"}}
  for k, v in pairs(extra or {}) do a[k] = v end
  return a
end
data:extend{
  sprite("nh-pod-closed", "pod-static-detached.png", 78, 172, px(1.0, 3.0)),
  sprite("nh-pod-glow", "pod-static-emission.png", 76, 140, px(1.0, 10.0), {blend_mode = "additive"}),
  sprite("nh-pod-open", "pod-static-open.png", 192, 234, px(-10.5, 2.0)),
  sprite("nh-pod-shadow", "pod-static-shadow.png", 174, 56, px(33.75, 38.75), {draw_as_shadow = true}),
  sprite("nh-pod-landed-shadow", "pod-landed-shadow.png", 290, 138, px(21.25, 38.75), {draw_as_shadow = true}),
  anim("nh-pod-landing", "pod-landing.png", 192, 258, px(-10.5, 8.0), 13, 7),
  anim("nh-pod-opening", "pod-opening.png", 192, 234, px(-10.5, 2.0), 34, 12),
  anim("nh-pod-thruster", "pod-thruster-ignition.png", 172, 256, px(0, 0), 10, 5, {scale = 0.25, blend_mode = "additive"}),
}

-- Gelandete Bodenabwurf-Kapsel (User 2026-12-06: „Zurückholen kostenlos, solange die Kapsel überlebt, sonst keine
-- Aussicht auf Rettung“): bleibt nach dem Abwurf auf einem Planeten stehen, angreifbar. scripts/ground-drop.lua.
data:extend{{
  type = "simple-entity-with-force",
  name = "nh-ground-pod",
  -- blau + Soldat (QoL 2026-12-11: sah aus wie die normale Frachtkapsel)
  icons = {{icon = "__base__/graphics/icons/cargo-pod.png", icon_size = 64, tint = {r = 0.5, g = 0.75, b = 1}},
    {icon = "__core__/graphics/icons/entity/character.png", icon_size = 64, scale = 0.25, shift = {8, 8},
      tint = {r = 0.35, g = 0.6, b = 1}, floating = true}},
  flags = {"placeable-neutral", "player-creation", "not-blueprintable", "not-deconstructable", "not-on-map"},
  max_health = 1500,
  resistances = {{type = "physical", percent = 30}, {type = "explosion", percent = 20}, {type = "fire", percent = 50}},
  collision_box = {{-0.9, -0.7}, {0.9, 0.7}},
  selection_box = {{-1.2, -1.2}, {1.2, 1.0}},
  is_military_target = true,
  allow_run_time_change_of_is_military_target = false,
  corpse = "medium-remnants",
  dying_explosion = "medium-explosion",
  render_layer = "object",
  map_color = {r = 0.3, g = 0.8, b = 1},
  picture = {layers = {
    {filename = P .. "pod-static-open.png", width = 192, height = 234, shift = px(-10.5, 2.0), scale = 0.5},
    {filename = P .. "pod-landed-shadow.png", width = 290, height = 138, shift = px(21.25, 38.75), scale = 0.5,
      draw_as_shadow = true},
  }},
}}

-- Kapseln der ERM-Rassen (User 2026-12-06: „organische Landekapsel“): Zerg-Brutkokon (tools/gfx/cocoon.py),
-- Kriechfleck nach dem Aufplatzen. Protoss kommen per Warp (nur rendering), Rote Armee nimmt die Metallkapsel rot getönt.
local G = "__nomad-hive__/graphics/pods/"
data:extend{
  {type = "sprite", name = "nh-cocoon-closed", filename = G .. "cocoon-closed.png", width = 128, height = 160,
    scale = 0.5, flags = {"no-crop"}},
  {type = "sprite", name = "nh-cocoon-open", filename = G .. "cocoon-open.png", width = 160, height = 160,
    scale = 0.5, flags = {"no-crop"}},
  {type = "sprite", name = "nh-creep", filename = G .. "creep.png", width = 256, height = 192, scale = 0.6,
    flags = {"no-crop"}},
}
