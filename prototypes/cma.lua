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
local NATIVE = {["field-emitter"] = 3, ["capacitor-bank"] = 2, ["orbital-receiver"] = 4, ["logistics-hub"] = 4,
  ["signal-mast"] = 3}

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

  -- Quadratische Fassung (User 2026-12-04: „mach alles 4-eckig“, „das Feld soll ganz ausgefüllt sein“):
  -- tools/gfx/cma_square.py streckt das Bild senkrecht, bis die Bodenplatte genau die Grundfläche size x size füllt
  -- (Maße in cma-sprites/square.lua); Masten/Antennen ragen nach oben heraus.
  -- Turm-Fassung (User 2026-12-05: Schildgenerator „dünner und höher, mehr blitzableiterig“): tools/gfx/cma_rod.py
  -- verlängert die Spule, Maße in cma-sprites/rod.lua, Dateien *-rod-hr-*.png. Gleicher Aufbau wie die quadratische.
  local rod = opts.rod and require("prototypes.cma-sprites.rod")[name .. "/" .. tag]
  local Q = rod or (opts.square ~= false and require("prototypes.cma-sprites.square")[name .. "/" .. tag])
  local kind = rod and "-rod-hr-" or "-sq-hr-"
  if Q then
    local size = opts.size or NATIVE[name]
    local qs = Q.scale * size
    local function qshift(m) return {m.shift[1] * size, m.shift[2] * size} end
    local function qsheet(file, m, extra)
      local layer = {filename = dir .. file, width = m.width, height = m.height, shift = qshift(m), scale = qs,
        frame_count = m.frame_count, line_length = m.line_length, animation_speed = speed}
      for key, value in pairs(extra or {}) do layer[key] = value end
      return layer
    end
    local G = {}
    G.base = qsheet(prefix .. kind .. "animation.png", Q.main)
    G.emission = qsheet(prefix .. kind .. "emission.png", Q.main, {draw_as_glow = true, blend_mode = "additive",
      tint = opts.glow})
    G.shadow = {filename = dir .. prefix .. kind .. "shadow.png", width = Q.shadow.width, height = Q.shadow.height,
      shift = qshift(Q.shadow), scale = qs, draw_as_shadow = true, frame_count = 1, repeat_count = n,
      animation_speed = speed}
    local idle = {filename = dir .. prefix .. kind .. "idle.png", width = Q.idle.width, height = Q.idle.height,
      shift = qshift(Q.idle), scale = qs}
    G.idle_sprite = {layers = {idle,
      {filename = G.shadow.filename, width = G.shadow.width, height = G.shadow.height, shift = G.shadow.shift,
        scale = qs, draw_as_shadow = true}}}
    G.working = {layers = {G.base, G.emission, G.shadow}}
    G.icon = PATH .. "icons/" .. name .. "-" .. opts.variant .. ".png"
    return G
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
