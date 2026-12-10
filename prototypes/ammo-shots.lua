-- Spezialmunition im Schiffskampf (User, 2026-12-03: „Spezialmunitionen scheinen im All nicht zu funktionieren“).
-- Bisher schoss fremde/besondere Munition nach ihrer Kategorie wie Standardmunition (Säure-, Gift-, Brand-, AP-Kugeln
-- wie Durchschlagsmunition, Spezialgranaten wie die einfache Granate, Artillerie immer die Standardgranate).
-- Jetzt je Munition das echte Geschoss:
--   Kugeln/Schrot: nh-shot-a-<munition> mit den echten Treffer-Effekten der Munition (Schaden × SPRAY_SALVO, wie die
--     übrigen Streufeuer-Kugeln, s. prototypes/projectiles.lua).
--   Raketen/Granaten/sonstige Einzelgeschosse: das Geschoss der Munition, Salven-Kopie nh-salvo-<geschoss> (× SALVO).
--   Artillerie: das Geschoss der Munition.
-- Zuordnung als mod-data "nh-ammo-shots": [munition] = {projectile, spray, category}.
local SPRAY_SALVO = 3
local SALVO = 4

-- Einzelwert oder Liste → Liste (Arrays erkennt man am ersten Index)
local function list(x)
  if type(x) ~= "table" then return {} end
  if x[1] ~= nil then return x end
  return {x}
end

local function scale_damage(t, k)
  if type(t) ~= "table" then return end
  if t.type == "damage" and t.damage and t.damage.amount then t.damage.amount = t.damage.amount * k end
  for _, v in pairs(t) do scale_damage(v, k) end
end

-- Erste Lieferung der Munition (instant mit Treffer-Effekten oder Geschoss).
local function delivery_of(ammo)
  for _, at in pairs(list(ammo.ammo_type)) do
    for _, action in pairs(list(at.action)) do
      for _, d in pairs(list(action.action_delivery)) do
        if d.type == "instant" and d.target_effects then return d, at end
        if (d.type == "projectile" or d.type == "artillery") and d.projectile then return d, at end
      end
    end
  end
end

local shot_base = data.raw.projectile["nh-shot-piercing"]
local map = {}
local new = {}
for name, ammo in pairs(data.raw.ammo or {}) do
  local cat = ammo.ammo_category
  local d = delivery_of(ammo)
  if d and not name:find("^nh%-") and cat ~= "railgun" then
    if cat == "bullet" or cat == "shotgun-shell" then
      local p
      if d.type == "instant" then
        p = table.deepcopy(shot_base)
        p.action = {type = "direct", action_delivery = {type = "instant", target_effects = table.deepcopy(d.target_effects)}}
      elseif data.raw.projectile[d.projectile] then
        p = table.deepcopy(data.raw.projectile[d.projectile])
        p.collision_box = p.collision_box or {{-0.05, -0.25}, {0.05, 0.25}}
        p.hit_at_collision_position = true
      end
      if p then
        p.name = "nh-shot-a-" .. name
        p.hidden = true
        scale_damage(p.action, SPRAY_SALVO)
        scale_damage(p.final_action, SPRAY_SALVO)
        new[#new + 1] = p
        map[name] = {projectile = p.name, spray = true, category = cat}
      end
    elseif d.type == "artillery" or cat == "artillery-shell" then
      if data.raw["artillery-projectile"][d.projectile] then
        map[name] = {projectile = d.projectile, artillery = true, category = cat}
      end
    elseif d.type == "projectile" and data.raw.projectile[d.projectile] then
      local proj = d.projectile
      -- Salven-Kopie (ein Geschoss je Turm trägt den Schaden der Abklingzeit); Atomgeschosse nicht vervielfachen
      if not data.raw.projectile["nh-salvo-" .. proj] and not proj:find("atomic") then
        local p = table.deepcopy(data.raw.projectile[proj])
        p.name = "nh-salvo-" .. proj
        p.hidden = true
        scale_damage(p.action, SALVO)
        scale_damage(p.final_action, SALVO)
        new[#new + 1] = p
      end
      map[name] = {projectile = proj, category = cat}
    end
  end
end
if #new > 0 then data:extend(new) end
data:extend{{type = "mod-data", name = "nh-ammo-shots", data = map}}

-- Schaden je Geschoss (Summe aller Schadens-Effekte) für die Schildblase im Schiffskampf (scripts/shields.lua
-- intercept): Das Geschoss stoppt am Rand der Blase, der Schild zahlt diesen Schaden.
local function sum_damage(t, seen)
  if type(t) ~= "table" or seen[t] then return 0 end
  seen[t] = true
  local n = 0
  if t.type == "damage" and t.damage and t.damage.amount then n = n + t.damage.amount * (t.repeat_count or 1) end
  for _, v in pairs(t) do n = n + sum_damage(v, seen) end
  return n
end
local dmg = {}
for _, kind in pairs{"projectile", "artillery-projectile"} do
  for name, p in pairs(data.raw[kind] or {}) do
    local n = sum_damage(p.action, {}) + sum_damage(p.final_action, {})
    if n > 0 then dmg[name] = n end
  end
end
data:extend{{type = "mod-data", name = "nh-proj-damage", data = dmg}}

-- Schusslinien (User 2026-12-06: „Raketen explodieren nicht, sondern fliegen einfach weiter“): Linien-Schüsse fliegen
-- direction_only und treffen nur, was ihre Kollisionsbox berührt. Vanilla-Raketen und -Laser (und viele Mod-Geschosse)
-- haben keine → flogen durch das ganze Schiff. Jedes Geschoss des Schiffskampfs bekommt eine (Mörser nicht: Bogen).
-- nh-burst- (Raketensalven, User 2026-12-10: „eine Rakete fliegt übers ganze Schiff ohne zu explodieren“) fehlte.
local COMBAT_SHOT = {"^nh%-salvo%-", "^nh%-burst%-", "^nh%-shot%-", "^nh%-laser%-bolt$", "^nh%-plasma%-bolt$", "^nh%-pulse%-bolt$",
  "^nh%-tesla%-bolt$"}
for name, p in pairs(data.raw.projectile) do
  for _, pat in pairs(COMBAT_SHOT) do
    if name:find(pat) then
      if not p.collision_box then p.collision_box = {{-0.15, -0.3}, {0.15, 0.3}} end
      p.hit_at_collision_position = true
      break
    end
  end
end
