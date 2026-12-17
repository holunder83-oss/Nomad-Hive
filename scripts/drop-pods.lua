-- Landekapseln der eigenen Truppen (User 2026-12-06: „Kommt wirklich eine Kapsel und dort heraus kommen die Truppen?
-- Wenn nicht, so machen. Auch für Land-Drops, dann können Schiffe aus dem Orbit Truppen abwerfen“).
-- Nur Bild und Ablauf (rendering, prototypes/drop-pod.lua), keine Entities:
--   1. Start (falls `from_surface`): Kapsel hebt mit Triebwerk von der Kaserne ab und steigt aus dem Bild.
--   2. Anflug: schräg von oben, bremst ab (Triebwerk unten), Schatten am Boden wächst.
--   3. Aufsetzen (Explosion, Aufsetz-Bild), Öffnen, dann laufen die Truppen einzeln heraus.
--   4. Die offene Kapsel bleibt kurz stehen und verschwindet.
-- Was herauskommt, bestimmt der Auftraggeber über Handler: pods.handlers[kind] = {spawn = function(rec, entry, pos),
-- lost = function(rec, entry)} (lost: Ziel weg, bevor die Einheit ausgestiegen ist → zurück in die Kaserne),
-- shot = function(rec, pos) (optional: rec.shot = Anteil des Anflugs 0..1, an dem die Kapsel abgeschossen wird – Flak).
-- gone = function(rec) (optional: Ziel weg/abgeschossen, einmal je Kapsel nach allen lost).
-- storage.nh_drop_pods = {rec, ...}

local pods = {}
pods.handlers = {}

local RISE = 45        -- Ticks Abheben am eigenen Schiff
local DELAY = 30       -- Ticks bis die Kapsel am Ziel ins Bild kommt
local FALL = 75        -- Ticks Anflug
local LAND = 26        -- Aufsetz-Bild (13 Bilder, halbe Geschwindigkeit)
local OPEN = 68        -- Öffnen (34 Bilder)
local EXIT_EVERY = 5   -- Ticks zwischen zwei aussteigenden Einheiten
local STAY = 480       -- offene Kapsel bleibt stehen
local SPEED = 0.5

local function list()
  storage.nh_drop_pods = storage.nh_drop_pods or {}
  return storage.nh_drop_pods
end

-- Animation ab dem ersten Bild abspielen
local function play(surface, name, at, frames, extra)
  local off = (frames - (game.tick * SPEED) % frames) % frames
  local a = {animation = name, surface = surface, target = at, animation_speed = SPEED, animation_offset = off,
    time_to_live = math.floor(frames / SPEED), render_layer = "object"}
  for k, v in pairs(extra or {}) do a[k] = v end
  return rendering.draw_animation(a)
end

local function kill(obj) if obj and obj.valid then obj.destroy() end end

-- Stil (rec.style, User 2026-12-06): nil = Metallkapsel; "zerg" = Brutkokon ohne Triebwerk, platzt auf, Kriechfleck;
-- "toss" = Warp-Einsprung (kein Flug, nicht abschießbar); "redarmy" = Metallkapsel rot getönt.
local RED = {r = 1, g = 0.5, b = 0.45}
local function pod_sprite(rec) return rec.style == "zerg" and "nh-cocoon-closed" or "nh-pod-closed" end
local function tint(rec) return rec.style == "redarmy" and RED or nil end

-- Kapsel starten. rec: surface, at ({x, y}), units (Liste, an Handler), kind (Handler), ctx (frei),
-- from_surface/from (Abheben am eigenen Schiff, optional), high (Anflug von weit oben, z. B. aus dem Orbit),
-- delay (Ticks bis zum Start; mehrere Kapseln starten nacheinander, User 2026-12-06: „individuell gestartet“).
-- Jede Kapsel bekommt eine eigene Flugbahn (Anflug-Seite und -Winkel, Tempo).
function pods.launch(rec)
  rec.start = game.tick + (rec.delay or 0)
  rec.exited = 0
  rec.objs = {}
  rec.side = math.random() < 0.5 and -1 or 1          -- von links oder rechts oben
  rec.slant = 0.4 + math.random() * 0.8                -- wie schräg
  rec.fall = math.floor(FALL * (0.85 + math.random() * 0.35))
  rec.drift = (math.random() - 0.5) * 10               -- seitliches Abdriften beim Abheben
  local l = list()
  l[#l + 1] = rec
  return rec
end

local function lift_off(rec)
  if not (rec.from_surface and rec.from_surface.valid and rec.from) then return end
  local f = rec.from
  if rec.style == "toss" then
    -- Warp-Aussprung: kurzer blauer Blitz am Hub
    rendering.draw_light{sprite = "utility/light_medium", surface = rec.from_surface, target = {f.x, f.y},
      color = {r = 0.3, g = 0.6, b = 1}, scale = 3, intensity = 1, time_to_live = 20}
    return
  end
  rec.objs.rise = rendering.draw_sprite{sprite = pod_sprite(rec), surface = rec.from_surface, target = {f.x, f.y},
    render_layer = "air-object", tint = tint(rec)}
  if rec.style ~= "zerg" then
    rec.objs.rise_fire = play(rec.from_surface, "nh-pod-thruster", {f.x, f.y + 1.6}, 10,
      {render_layer = "air-object", time_to_live = RISE})
    rec.from_surface.create_entity{name = "explosion", position = {f.x, f.y}}
  end
  rec.from_surface.play_sound{path = "nh-pod-jet", position = {f.x, f.y}}
end

-- Protoss: Warp-Einsprung statt Flug (wachsender Lichtkreis, dann Blitz)
local function warp_step(rec, surface, at, tf, fall)
  local o = rec.objs
  if tf <= fall then
    local k = tf / fall
    if not o.ring then
      o.disc = rendering.draw_circle{surface = surface, target = {at.x, at.y}, radius = 0.2, filled = true,
        color = {r = 0.03, g = 0.09, b = 0.22, a = 0.25}, draw_on_ground = true}  -- vormultipliert: zart
      o.ring = rendering.draw_circle{surface = surface, target = {at.x, at.y}, radius = 0.2, width = 3,
        color = {r = 0.4, g = 0.8, b = 1, a = 0.8}, draw_on_ground = true}
      o.light = rendering.draw_light{sprite = "utility/light_medium", surface = surface, target = {at.x, at.y},
        color = {r = 0.3, g = 0.6, b = 1}, scale = 0.5, intensity = 0.6}
    end
    local r = 0.3 + 2.2 * k
    if o.disc.valid then o.disc.radius = r end
    if o.ring.valid then
      o.ring.radius = r * (1 + 0.08 * math.sin(tf * 0.5))
    end
    if o.light.valid then o.light.scale = 0.5 + 2.5 * k end
    return false
  end
  if not rec.landed then
    rec.landed, rec.opening, rec.open = true, true, true
    for _, key in pairs{"disc", "ring", "light"} do kill(o[key]) o[key] = nil end
    rendering.draw_light{sprite = "utility/light_medium", surface = surface, target = {at.x, at.y},
      color = {r = 0.5, g = 0.8, b = 1}, scale = 5, intensity = 1, time_to_live = 30}
    rendering.draw_circle{surface = surface, target = {at.x, at.y}, radius = 2.6, width = 5, time_to_live = 40,
      color = {r = 0.6, g = 0.9, b = 1, a = 0.9}, draw_on_ground = true}
    if helpers.is_valid_sound_path("utility/upgrade_selection_ended") then
      surface.play_sound{path = "utility/upgrade_selection_ended", position = {at.x, at.y}}
    end
  end
  -- Einheiten erscheinen nacheinander im Kreis
  local h = pods.handlers[rec.kind]
  local want = math.min(#rec.units, math.floor((tf - fall) / EXIT_EVERY) + 1)
  while rec.exited < want do
    rec.exited = rec.exited + 1
    local a = math.random() * 2 * math.pi
    if h and h.spawn then h.spawn(rec, rec.units[rec.exited], {x = at.x + math.cos(a), y = at.y + math.sin(a)}) end
  end
  return rec.exited >= #rec.units
end

local function lost_all(rec, from)
  local h = pods.handlers[rec.kind]
  for i = from, #rec.units do
    if h and h.lost then h.lost(rec, rec.units[i]) end
  end
  rec.exited = #rec.units
  -- einmal je Kapsel, auch ohne Einheiten (allein fliegender Spieler, leere Rückhol-Kapsel der Einsatzzentrale)
  if h and h.gone then h.gone(rec) end
end

local function step(rec, tick)
  local t = tick - rec.start
  if t < 0 then return false end
  local o = rec.objs
  if t == 0 or not rec.lifted then
    rec.lifted = true
    lift_off(rec)
  end
  -- 1. Abheben
  if o.rise then
    if t >= RISE or not o.rise.valid then
      kill(o.rise)
      o.rise = nil
    else
      local f = rec.from
      local k = t / RISE
      local dr = rec.drift or 6
      o.rise.target = {f.x + k * dr, f.y - k * k * 30}
      local s = 1 - 0.5 * k
      o.rise.x_scale, o.rise.y_scale = s, s
      if o.rise_fire and o.rise_fire.valid then
        o.rise_fire.target = {f.x + k * (rec.drift or 6), f.y - k * k * 30 + 1.6 * s}
      end
    end
  end
  local surface = rec.surface
  if not (surface and surface.valid) then
    lost_all(rec, rec.exited + 1)
    return true
  end
  local at = rec.at
  local tf = t - DELAY
  if tf < 0 then return false end
  -- 2. Anflug (abbremsen: ease-out)
  local fall = rec.fall or FALL
  if rec.style == "toss" then return warp_step(rec, surface, at, tf, fall) end
  if tf <= fall then
    local k = tf / fall
    local e = 1 - (1 - k) * (1 - k)
    local dy = rec.high and 120 or 40
    local dx = dy * (rec.slant or 0.45) * (rec.side or 1)
    local x, y = at.x + dx * (1 - e), at.y - dy * (1 - e)
    local s = rec.high and (0.5 + 0.5 * e) or (0.8 + 0.2 * e)
    if not o.pod then
      local zerg = rec.style == "zerg"
      o.pod = rendering.draw_sprite{sprite = pod_sprite(rec), surface = surface, target = {x, y},
        render_layer = "air-object", x_scale = s, y_scale = s, tint = tint(rec)}
      if not zerg then
        o.glow = rendering.draw_sprite{sprite = "nh-pod-glow", surface = surface, target = {x, y},
          render_layer = "air-object", x_scale = s, y_scale = s}
        o.fire = rendering.draw_animation{animation = "nh-pod-thruster", surface = surface, target = {x, y + 1.6},
          animation_speed = SPEED, render_layer = "air-object"}
      end
      o.light = rendering.draw_light{sprite = "utility/light_medium", surface = surface, target = {x, y + 1.6},
        color = zerg and {r = 0.6, g = 1, b = 0.4} or {r = 1, g = 0.6, b = 0.3}, scale = zerg and 0.8 or 1.5,
        intensity = zerg and 0.4 or 0.8}
      surface.play_sound{path = "nh-pod-jet", position = {x, y}}
      o.shadow = rendering.draw_sprite{sprite = "nh-pod-shadow", surface = surface, target = {at.x, at.y},
        render_layer = "floor", x_scale = 0.3, y_scale = 0.3, tint = {r = 0, g = 0, b = 0, a = 0.3}}
    end
    for _, key in pairs{"pod", "glow"} do
      local obj = o[key]
      if obj and obj.valid then
        obj.target = {x, y}
        obj.x_scale, obj.y_scale = s, s
      end
    end
    -- Kokon taumelt im Fall
    if rec.style == "zerg" and o.pod and o.pod.valid then o.pod.orientation = 0.04 * math.sin(tf * 0.25) end
    if o.fire and o.fire.valid then
      o.fire.target = {x, y + 1.6 * s}
      o.fire.x_scale, o.fire.y_scale = s * (0.6 + 0.6 * e), s * (0.6 + 0.6 * e)
    end
    if o.light and o.light.valid then o.light.target = {x, y + 1.6 * s} end
    -- im Anflug abgeschossen (Flak des Ziels)
    if rec.shot and k >= rec.shot then
      for _, key in pairs{"pod", "glow", "fire", "light", "shadow"} do kill(o[key]) o[key] = nil end
      surface.create_entity{name = "medium-explosion", position = {x, y}}
      local h = pods.handlers[rec.kind]
      if h and h.shot then h.shot(rec, {x = x, y = y}) end
      lost_all(rec, rec.exited + 1)
      return true
    end
    if o.shadow and o.shadow.valid then
      local ss = 0.3 + 0.7 * e
      o.shadow.x_scale, o.shadow.y_scale = ss, ss
      o.shadow.color = {r = 0, g = 0, b = 0, a = 0.3 + 0.5 * e}
    end
    return false
  end
  -- 3. Aufsetzen
  local tl = tf - fall
  if not rec.landed then
    rec.landed = true
    for _, key in pairs{"pod", "glow", "fire", "light", "shadow"} do kill(o[key]) o[key] = nil end
    surface.play_sound{path = "nh-pod-impact", position = {at.x, at.y}}
    if rec.style == "zerg" then
      -- Kokon schlägt auf, pulsiert, platzt dann auf (kein Öffnen-Bild der Metallkapsel)
      rec.opening = true
      pcall(surface.create_entity, {name = "blood-explosion-big", position = {at.x, at.y}})
      o.cocoon = rendering.draw_sprite{sprite = "nh-cocoon-closed", surface = surface, target = {at.x, at.y},
        render_layer = "object"}
      return false
    end
    surface.create_entity{name = "explosion", position = {at.x, at.y}}
    play(surface, "nh-pod-landing", {at.x, at.y}, 13, {tint = tint(rec)})
    rendering.draw_sprite{sprite = "nh-pod-landed-shadow", surface = surface, target = {at.x, at.y},
      render_layer = "floor", time_to_live = LAND + OPEN + STAY}
    return false
  end
  if rec.style == "zerg" then
    -- pulsieren bis halb offen, dann aufplatzen (Schleim, Kriechfleck)
    local burst = LAND + math.floor(OPEN / 2)
    if o.cocoon and o.cocoon.valid then
      local p = 1 + 0.08 * math.sin(tl * 0.6) * (tl / burst)
      o.cocoon.x_scale, o.cocoon.y_scale = p, 2 - p
    end
    if tl >= burst and not rec.open then
      rec.opening, rec.open = true, true
      kill(o.cocoon) o.cocoon = nil
      pcall(surface.create_entity, {name = "blood-explosion-huge", position = {at.x, at.y}})
      rendering.draw_sprite{sprite = "nh-creep", surface = surface, target = {at.x, at.y + 0.5},
        render_layer = "floor", time_to_live = STAY + 600}
      rendering.draw_sprite{sprite = "nh-cocoon-open", surface = surface, target = {at.x, at.y},
        render_layer = "object", time_to_live = STAY}
    end
  end
  if tl >= LAND and not rec.opening then
    rec.opening = true
    play(surface, "nh-pod-opening", {at.x, at.y}, 34, {tint = tint(rec)})
  end
  if tl >= LAND + OPEN and not rec.open then
    rec.open = true
    -- Handler `landed(rec, at)` → true: die offene Kapsel bleibt als Entität stehen (Bodenabwurf), kein Bild
    local h = pods.handlers[rec.kind]
    if not (h and h.landed and h.landed(rec, at)) then
      rendering.draw_sprite{sprite = "nh-pod-open", surface = surface, target = {at.x, at.y}, render_layer = "object",
        time_to_live = STAY, tint = tint(rec)}
    end
  end
  -- Aussteigen ab halb offen, eine Einheit je EXIT_EVERY Ticks
  local due = tl - (LAND + math.floor(OPEN / 2))
  if due >= 0 then
    local h = pods.handlers[rec.kind]
    local want = math.min(#rec.units, math.floor(due / EXIT_EVERY) + 1)
    while rec.exited < want do
      rec.exited = rec.exited + 1
      local entry = rec.units[rec.exited]
      if h and h.spawn then h.spawn(rec, entry, {x = at.x, y = at.y + 1}) end
    end
  end
  return rec.open and rec.exited >= #rec.units
end

-- Jeden Tick (control.lua)
function pods.on_tick(event)
  local l = storage.nh_drop_pods
  if not l or #l == 0 then return end
  for i = #l, 1, -1 do
    if step(l[i], event.tick) then table.remove(l, i) end
  end
end

-- Kapseln im Anflug (für Tests/Anzeige)
function pods.count() return #(storage.nh_drop_pods or {}) end

return pods
