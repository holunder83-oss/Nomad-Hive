-- Kapsel-Abwurfstationen (prototypes/pod-station.lua, User 2026-12-06): Jede Station auf dem Schiff startet eine
-- Enterkapsel und lädt danach config.ALLIES.pod.cooldown Sekunden nach. Wie viele je Schiff erlaubt sind, gibt die
-- Forschung vor (allies.pod_limits: 1 + nh-ally-pod-count-n, höchstens 6). Bauen nur angrenzend an Hub, Frachtraum
-- oder eine andere Station; sonst (oder über der Grenze) kommt sie zurück ins Inventar bzw. den Hub.
-- storage.nh_pod_ready[unit_number] = Tick, ab dem die Station wieder starten kann.

local config = require("scripts.config")

local st = {}
st.NAME = "nh-pod-station"
local NEIGHBOURS = {"space-platform-hub", "cargo-bay"}

local function ready_at()
  storage.nh_pod_ready = storage.nh_pod_ready or {}
  return storage.nh_pod_ready
end

-- Stationen eines Schiffs (nach Lage sortiert)
function st.list(platform)
  if not (platform and platform.valid) then return {} end
  local out = platform.surface.find_entities_filtered{name = st.NAME, force = platform.force}
  table.sort(out, function(a, b) return a.unit_number < b.unit_number end)
  return out
end

-- Bereite Stationen, alle Stationen, Sekunden bis zur nächsten bereiten (nil, wenn eine bereit ist)
function st.status(platform)
  local r = ready_at()
  local ready, all, wait = {}, 0, nil
  for _, e in pairs(st.list(platform)) do
    all = all + 1
    local t = r[e.unit_number] or 0
    if t <= game.tick then
      ready[#ready + 1] = e
    else
      local s = math.ceil((t - game.tick) / 60)
      wait = math.min(wait or s, s)
    end
  end
  return ready, all, (#ready == 0) and wait or nil
end

-- Station hat gestartet: nachladen
function st.fired(e)
  ready_at()[e.unit_number] = game.tick + config.ALLIES.pod.cooldown * 60
end

local function touches(e)
  local b = e.bounding_box
  local area = {{b.left_top.x - 0.6, b.left_top.y - 0.6}, {b.right_bottom.x + 0.6, b.right_bottom.y + 0.6}}
  for _, n in pairs(e.surface.find_entities_filtered{area = area, type = NEIGHBOURS}) do
    if n ~= e then return true end
  end
  for _, n in pairs(e.surface.find_entities_filtered{area = area, name = st.NAME}) do
    if n ~= e then return true end
  end
  return false
end

local function refuse(e, event, why)
  local item = {name = st.NAME, count = 1, quality = e.quality.name}
  local player = event.player_index and game.get_player(event.player_index)
  local inv = player and player.get_main_inventory()
  local platform = e.surface.platform
  if not inv and platform and platform.hub and platform.hub.valid then
    inv = platform.hub.get_inventory(defines.inventory.hub_main)
  end
  local pos, surface = e.position, e.surface
  local inserted = inv and inv.insert(item) or 0
  if inserted == 0 then surface.spill_item_stack{position = pos, stack = item} end
  e.destroy()
  if player then
    player.create_local_flying_text{text = why, position = pos, color = {r = 1, g = 0.5, b = 0.3}, time_to_live = 180}
  else
    rendering.draw_text{text = why, surface = surface, target = pos, color = {r = 1, g = 0.5, b = 0.3}, scale = 1.4,
      alignment = "center", time_to_live = 180}
  end
end

-- Bau-Ereignis (control.lua): angrenzend und unter der Grenze? `limit(force)` = erlaubte Stationen je Schiff.
function st.on_built(event, limit)
  local e = event.entity
  if not (e and e.valid and e.name == st.NAME) then return end
  local platform = e.surface.platform
  if not platform then return refuse(e, event, {"nomad-hive.pod-station-space"}) end
  if not touches(e) then return refuse(e, event, {"nomad-hive.pod-station-touch"}) end
  local allowed = limit(e.force)
  if #st.list(platform) > allowed then
    return refuse(e, event, {"nomad-hive.pod-station-limit", allowed})
  end
  ready_at()[e.unit_number] = game.tick
end

return st
