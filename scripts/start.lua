-- Spielstart (User, 2026-12-04: „Mod-Einstellung: Nomad-Start (Mutterschiff), Factorio-Vanilla-Start und – in Arbeit –
-- Kolonisator-Start mit einer Flotte aus 5 Schiffen: 1 Mutterschiff, 1 Artillerieschiff, 2 Landeschiffe, 1 Zerstörer“).
-- Startup-Einstellung nh-start: "nomad" | "vanilla" | "colonizer". Gilt nur für ein neues Spiel (on_init bei Tick 0);
-- wird Nomad Hive in ein laufendes Spiel eingefügt, passiert nichts.
--   nomad     – Nomad setzt die Spieler aufs Mutterschiff (ohne Nomad: normaler Start + Hinweis)
--   vanilla   – normaler Absturz-Start auf Nauvis; mit Nomad wird dessen Schiffs-Start abgeschaltet
--   colonizer – Flotte im Orbit von Nauvis (config.START_FLEET). Mit Nomad ist dessen Mutterschiff das erste Schiff.
--               Die Schiffe sind noch Platzhalter (Fundament + Hub), bis die Entwürfe fertig sind (design = nil).
--   destroyer – (User 2026-12-10) Start auf dem Hive-Zerstörer (Blaupause des Users, scripts/start-ship.lua) im Orbit
--               von Nauvis, Tanks voll. Mit Nomad wird dessen Schiffs-Start abgeschaltet; der Zerstörer ist das Mutterschiff.
local config = require("scripts.config")
local startship = require("scripts.start-ship")

local start = {}

local function mode()
  local s = settings.startup["nh-start"]
  return s and s.value or "nomad"
end

local watch  -- weiter unten (Mutterschiff merken)

local function has_nomad() return remote.interfaces["nomad"] ~= nil end

local function state()
  storage.nh_start = storage.nh_start or {fleets = {}, pending = {}}
  return storage.nh_start
end

-- Platzhalter-Schiff: Fundament-Rechteck um den Hub (Breite w, Höhe h), Name wie in START_FLEET.
local function placeholder(force, entry)
  local p = force.create_space_platform{name = entry.name, planet = "nauvis", starter_pack = "space-platform-starter-pack"}
  if not p then return nil end
  p.apply_starter_pack()
  local surface = p.surface
  local tiles = {}
  local hw, hh = math.floor(entry.w / 2), math.floor(entry.h / 2)
  for x = -hw, hw - 1 do
    for y = -hh, hh - 1 do tiles[#tiles + 1] = {name = "space-platform-foundation", position = {x, y}} end
  end
  surface.set_tiles(tiles, true, false, true, false)
  return p
end

local function build_fleet(force)
  local st = state()
  if st.fleets[force.index] then return st.fleets[force.index] end
  local fleet = {}
  if st.mode == "destroyer" then
    local p = startship.build(force, "destroyer", "Hive Destroyer")
    st.fleets[force.index] = {p}
    if p and p.valid then
      local u = config.START_UNLOCK.destroyer
      startship.unlock(force, p.surface, u.categories, u.recipes, u.techs)
      -- Kisten mit Startinhalt (config.START_CHESTS)
      local hp = p.hub and p.hub.valid and p.hub.position or {x = 0, y = 0}
      for _, c in ipairs(config.START_CHESTS.destroyer or {}) do
        local chest = p.surface.find_entities_filtered{name = c.name, force = force,
          position = {hp.x + c.at[1], hp.y + c.at[2]}, radius = 0.6}[1]
        if chest then
          for _, it in ipairs(c.items) do
            if prototypes.item[it[1]] then chest.insert{name = it[1], count = it[2]} end
          end
        else
          log("[nh-start] Startkiste " .. c.name .. " bei " .. c.at[1] .. "," .. c.at[2] .. " nicht gefunden")
        end
      end
      -- Roboter in die Robohangars (config.START_ROBOTS), gleichmäßig verteilt; Rest in den Hub
      local ports = p.surface.find_entities_filtered{type = "roboport", force = force}
      for _, it in ipairs(config.START_ROBOTS.destroyer or {}) do
        if prototypes.item[it[1]] then
          local left = it[2]
          for i, port in ipairs(ports) do
            local inv = port.get_inventory(defines.inventory.roboport_robot)
            local want = math.ceil(left / (#ports - i + 1))
            if inv and want > 0 then left = left - inv.insert{name = it[1], count = want} end
          end
          if left > 0 and p.hub and p.hub.valid then p.hub.insert{name = it[1], count = left} end
        end
      end
      -- Geschütze geladen (config.START_TURRET_AMMO)
      local ammo = config.START_TURRET_AMMO.destroyer
      if ammo and prototypes.item[ammo.name] then
        for _, t in pairs(p.surface.find_entities_filtered{type = "ammo-turret", force = force}) do
          if t.can_insert{name = ammo.name, count = 1} then t.insert{name = ammo.name, count = ammo.count} end
        end
      end
    end
    if p and p.valid and p.hub and p.hub.valid then
      -- Startladung in den Hub (config.START_ITEMS.destroyer); Rest wartet auf den ersten Spieler (start.tick)
      local rest = {}
      for _, it in ipairs(config.START_ITEMS.destroyer) do
        if prototypes.item[it[1]] then
          local n = p.hub.insert{name = it[1], count = it[2]}
          if n < it[2] then rest[#rest + 1] = {it[1], it[2] - n} end
        end
      end
      if #rest > 0 then
        st.rest = st.rest or {}
        st.rest[force.index] = rest
        log("[nh-start] Startladung: " .. #rest .. " Sorten passen nicht in den Hub")
      end
    end
    return st.fleets[force.index]
  end
  if st.mode == "colonizer" then
    -- (User 2026-12-11: „einfach 3 Hive-Zerstörer, in Arbeit lassen“) bis die echten Kolonisator-Entwürfe fertig sind:
    -- 3 voll ausgestattete Hive-Zerstörer wie beim Zerstörer-Start; der erste ist das Mutterschiff.
    for i = 1, 3 do
      st.fleets[force.index] = nil
      st.mode = "destroyer"
      local ok, f = pcall(build_fleet, force)
      st.mode = "colonizer"
      local p = ok and f and f[1]
      if p and p.valid then
        p.name = "Hive Destroyer " .. i
        fleet[#fleet + 1] = p
      end
    end
    st.fleets[force.index] = fleet
    return fleet
  end
  for i, entry in ipairs(config.START_FLEET) do
    local p
    if entry.mother and has_nomad() then
      p = remote.call("nomad", "create_mothership", force.name, "nauvis")
    else
      p = placeholder(force, entry)
    end
    if p then fleet[i] = p end
  end
  st.fleets[force.index] = fleet
  return fleet
end

function start.on_init()
  if game.tick > 0 then return end  -- in ein laufendes Spiel eingefügt: Start nicht anfassen
  local m = mode()
  local st = state()
  st.mode = m
  local freeplay = remote.interfaces["freeplay"]
  if m == "vanilla" then
    if has_nomad() then
      remote.call("nomad", "disable_auto_player_setup")
      if freeplay then remote.call("freeplay", "set_disable_crashsite", false) end
    end
  elseif m == "destroyer" then
    if has_nomad() then remote.call("nomad", "disable_auto_player_setup") end
    if freeplay then remote.call("freeplay", "set_disable_crashsite", true) end
    build_fleet(game.forces.player)
  elseif m == "colonizer" then
    -- Spieler kommen auf die Flotte (3 Hive-Zerstörer); Nomads eigener Schiffs-Start ist aus
    if has_nomad() then remote.call("nomad", "disable_auto_player_setup") end
    if freeplay then remote.call("freeplay", "set_disable_crashsite", true) end
    build_fleet(game.forces.player)  -- gleich zu Beginn (weitere Forces beim ersten Spieler)
  elseif m == "nomad" and not has_nomad() then
    st.no_nomad = true
  end
  -- Starttext (User 2026-12-11: „Starternachricht für Hive anpassen“): Hive-Zerstörer eigener Text, sonst der Text von
  -- Nomad bzw. Freeplay mit Hive-Absatz dahinter. Nomad setzt seinen in on_init vorher (Abhängigkeit „? nomad“).
  if freeplay and remote.interfaces["freeplay"].set_custom_intro_message then
    local hive = {"nomad-hive.intro-hive"}
    local msg
    if m == "destroyer" then
      msg = {"nomad-hive.intro-destroyer", hive}
    else
      local base = remote.call("freeplay", "get_custom_intro_message")
        or (script.active_mods["space-age"] and {"msg-intro-space-age"} or {"msg-intro"})
      msg = {"", base, "\n\n", hive}
    end
    remote.call("freeplay", "set_custom_intro_message", msg)
  end
end

function start.on_player_created(event)
  local st = storage.nh_start
  if not (st and st.mode) then return end
  st.pending[event.player_index] = true
end

-- Jede Sekunde (control.lua): wartende Spieler (eine Sekunde nach dem Erstellen, damit Freeplay vorher die
-- Startgegenstände gibt) auf die Flotte setzen bzw. den Hinweis zeigen.
function start.tick()
  watch()
  local st = storage.nh_start
  if not (st and st.pending and next(st.pending)) then return end
  for idx in pairs(st.pending) do
    local player = game.get_player(idx)
    st.pending[idx] = nil
    if player and player.valid then
      if st.mode == "destroyer" then
        local p = build_fleet(player.force)[1]
        -- was nicht in den Hub passte, in die Figur (vor dem Betreten der Plattform)
        local rest = st.rest and st.rest[player.force.index]
        if rest and player.character then
          for _, it in ipairs(rest) do player.character.insert{name = it[1], count = it[2]} end
          st.rest[player.force.index] = nil
        end
        if p and p.valid and player.character then pcall(player.enter_space_platform, p) end
      elseif st.mode == "colonizer" then
        local fleet = build_fleet(player.force)
        player.print({"nomad-hive.start-colonizer-wip"})
        -- aufs erste Schiff (Mutterschiff); Nomads Schiffs-Start ist abgeschaltet
        local mother = fleet[1]
        if mother and mother.valid and player.character then pcall(player.enter_space_platform, mother) end
      elseif st.no_nomad then
        player.print({"nomad-hive.start-no-nomad"})
      end
    end
  end
end

-- ===== Game over, wenn das Mutterschiff zerstört wird (User, 2026-12-04: „ein Haken: wenn Mutterschiff tot, Game over“) =====
-- Einstellung nh-mothership-game-over (runtime-global). Mutterschiff je Force: Kolonisator = erstes Schiff der Flotte,
-- mit Nomad = Nomads Schiff (remote create_mothership gibt das vorhandene zurück). Gemerkt werden Plattform und Name –
-- nach einer T.H.U.D-Landung entsteht beim Abheben eine neue Plattform mit gleichem Namen.
local function mothers()
  state().mothers = state().mothers or {}
  return state().mothers
end

local function remember(force)
  local m = mothers()[force.index]
  if m and m.platform and m.platform.valid then return m end
  local p
  local fleet = state().fleets[force.index]
  if fleet and fleet[1] and fleet[1].valid then p = fleet[1] end
  if not p and m and m.name then
    for _, pl in pairs(force.platforms) do if pl.valid and pl.name == m.name then p = pl end end
  end
  -- Nomad: nur fragen, wenn die Force schon Schiffe hat (sonst legte Nomad eines an)
  if not p and has_nomad() and #force.platforms > 0 and not (m and m.name) then
    local ok, res = pcall(remote.call, "nomad", "create_mothership", force.name)
    if ok and res and res.valid then p = res end
  end
  if p then
    m = {platform = p, name = p.name}
    mothers()[force.index] = m
  end
  return m
end

-- Alle 10 s (aus start.tick): Mutterschiffe der Spieler-Forces merken.
function watch()
  if game.tick % 600 >= 60 then return end
  for _, f in pairs(game.forces) do
    if #f.players > 0 then remember(f) end
  end
end

function start.on_hub_died(event)
  local hub = event.entity
  local platform = hub.surface.platform
  if not platform then return end
  local force = platform.force
  local m = remember(force)
  if not (m and (m.platform == platform or (not (m.platform and m.platform.valid) and platform.name == m.name))) then return end
  mothers()[force.index] = nil
  if not settings.global["nh-mothership-game-over"].value then return end
  config.tell(game, {"nomad-hive.mothership-lost", force.name ~= "player" and force.name or "", platform.name})
  -- Nur eine Spieler-Force: Spiel verloren. Mehrere: diese Force ist raus (Spieler werden Zuschauer).
  local others = 0
  for _, f in pairs(game.forces) do if f ~= force and #f.players > 0 and f.name ~= "enemy" then others = others + 1 end end
  if others == 0 then
    game.set_game_state{game_finished = true, player_won = false, can_continue = false}
  else
    for _, pl in pairs(force.players) do pcall(function() pl.set_controller{type = defines.controllers.spectator} end) end
  end
end

return start
