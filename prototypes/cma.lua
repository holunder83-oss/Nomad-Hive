-- Grafiken aus "CMA Graphics" (CC0, trentmkelly, siehe graphics/cma/README.txt), wie in Nomad angepasst aus deren
-- lib/machine_graphics.lua: nur die benötigten Bilder liegen in graphics/cma/, die Größentabellen in
-- prototypes/cma-sprites/ (User, 2026-12-03: Schildgenerator, Schild-Akkus, Satelliten-Silo, Kaserne).
--
--   local cma = require("prototypes.cma")
--   local G = cma.machine("field-emitter", {variant = "mk2", direction = "north", size = 3, glow = BLUE})
--
-- size: Feldgröße des eigenen Gebäudes; das Bild wird von seiner gezeichneten Größe darauf skaliert.
-- G.working (Basis + Leuchten + Schatten), G.base, G.emission, G.shadow, G.idle_sprite (stehendes Bild), G.icon.

local cma = {}

local PATH = "__nomad-hive__/graphics/cma/"
-- Gezeichnete Größe in Feldern (laut CMA-README)
local NATIVE = {["field-emitter"] = 3, ["capacitor-bank"] = 2, ["orbital-receiver"] = 4, ["logistics-hub"] = 4}

function cma.machine(name, opts)
  local all = require("prototypes.cma-sprites." .. name)
  local parts = {}
  if opts.variant then parts[#parts + 1] = opts.variant end
  if opts.direction then parts[#parts + 1] = opts.direction end
  local tag = table.concat(parts, "-")
  local S = all[tag]
  assert(S and S.main, "cma: kein Sprite-Satz '" .. tag .. "' für " .. name)
  local prefix = name .. "-" .. tag
  local dir = PATH .. name .. "/"
  local speed = opts.animation_speed or 0.5
  local scale = 0.5 * (opts.size or NATIVE[name]) / NATIVE[name]
  local k = scale / 0.5
  local n = S.main.frame_count

  local function shift(m) return {m.shift[1] * k, m.shift[2] * k} end
  local function sheet(file, m, extra)
    local layer = {filename = dir .. file, width = m.width, height = m.height, shift = shift(m), scale = scale,
      frame_count = m.frame_count, line_length = m.line_length, animation_speed = speed}
    for key, value in pairs(extra or {}) do layer[key] = value end
    return layer
  end

  local G = {}
  G.base = sheet(prefix .. "-hr-animation.png", S.main)
  G.emission = sheet(prefix .. "-hr-emission.png", S.emission, {draw_as_glow = true, blend_mode = "additive",
    tint = opts.glow})
  G.shadow = {filename = dir .. prefix .. "-hr-shadow.png", width = S.shadow.width, height = S.shadow.height,
    shift = shift(S.shadow), scale = scale, draw_as_shadow = true, frame_count = 1, repeat_count = n,
    animation_speed = speed}
  local idle = {filename = dir .. prefix .. "-hr-idle.png", width = S.idle.width, height = S.idle.height,
    shift = shift(S.idle), scale = scale}
  G.idle_sprite = {layers = {idle,
    {filename = G.shadow.filename, width = G.shadow.width, height = G.shadow.height, shift = G.shadow.shift,
      scale = scale, draw_as_shadow = true}}}
  G.working = {layers = {G.base, G.emission, G.shadow}}
  G.icon = PATH .. "icons/" .. name .. "-" .. opts.variant .. ".png"
  return G
end

return cma
