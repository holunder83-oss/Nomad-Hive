-- Zivilschiffe (Bauplan docs/plan-zivil-intel.md, Stufe 1 „Friedliche Begegnungen“, User 2026-12-05):
-- Nicht jedes Schiff ist feindlich. Zivilschiffe gehören der Force nh-civil (Waffenruhe mit allen Spielern, die Hive
-- ist ihr Feind), kommen selten an einen Ort mit einem Spielerschiff, melden sich per Funk (Kontakt-Fenster) und
-- fliegen nach einigen Minuten weiter. Sie kämpfen nur, wenn man sie angreift; Hive-Schiffe greifen sie immer an
-- (combat.tick). Abschuss → ihre Ladung als Beute.
-- Stufe 2: Zivilschiffe an Planeten mit Hive-Plätzen bieten Aufträge an (Mission + Bezahlung), der erste Auftrag ist
-- von Anfang an im Hive-Fenster. Ruf (scripts/reputation.lua): Abschuss senkt ihn, Rettung (Hive-Angreifer besiegt,
-- während er ein Zivilschiff angriff) hebt ihn und bringt einen Teil der Ladung. Schlechter Ruf → Kopfgeldjäger.

local config = require("scripts.config")
local ships = require("scripts.hive-ships")
local combat = require("scripts.combat")
local inv = require("scripts.invasions")
local trader = require("scripts.trader")
local reputation = require("scripts.reputation")
local sites = require("scripts.hive-sites")
local progress = require("scripts.progress")
local lootfly = require("scripts.loot-fly")
local intel = require("scripts.intel")
local loottab = require("scripts.loot-tab")

local civil = {}

local WIN = "nh_contact"
-- Titel vor dem Eigennamen (Plattform-Namen sind fester Text, wie „Händler“)
local TITLE = {freighter = "Frachter", liner = "Linienschiff", explorer = "Forschungsschiff", salvager = "Bergungsschiff"}
-- Ladung nach Art (Item-Gruppe, wie die Themen der Überfälle)
local CARGO_GROUP = {freighter = "intermediate-products", liner = "logistics", explorer = "production",
  salvager = "combat"}

local function state()
  storage.nh_civil = storage.nh_civil or {ships = {}}
  return storage.nh_civil
end

-- Force anlegen, Waffenruhe mit allen außer der Hive (auch Beißer: im Orbit egal, am Boden kein Ärger).
function civil.setup()
  local c = game.forces[config.CIVIL_FORCE] or game.create_force(config.CIVIL_FORCE)
  local hive = game.forces[config.FORCE]
  for _, f in pairs(game.forces) do
    if f ~= c and f ~= hive then
      c.set_cease_fire(f, true)
      f.set_cease_fire(c, true)
    end
  end
  if hive then
    c.set_cease_fire(hive, false)
    hive.set_cease_fire(c, false)
  end
  return c
end

function civil.on_force_created(force)
  local c = game.forces[config.CIVIL_FORCE]
  if c and force ~= c and force.name ~= config.FORCE then
    c.set_cease_fire(force, true)
    force.set_cease_fire(c, true)
  end
end

local function minutes(range) return config.ticks(math.random(range[1], range[2]) * 3600) end

-- Spieler-Forces mit einem Schiff (Hub) an `location`.
local function forces_at(location)
  local out = {}
  for _, f in pairs(game.forces) do
    if ships.is_target_force(f) and #f.players > 0 then
      for _, p in pairs(f.get_space_platforms(location)) do
        if p.valid and p.hub then out[#out + 1] = f break end
      end
    end
  end
  return out
end

-- Orte, an denen ein Spielerschiff im Orbit steht (nicht an Hive-Orten).
local function spots()
  local out = {}
  for _, f in pairs(game.forces) do
    if ships.is_target_force(f) and #f.players > 0 then
      for _, p in pairs(f.platforms) do
        local loc = p.valid and p.hub and p.space_location and p.space_location.name
        if loc and not loc:find("^nh%-hive") then out[#out + 1] = {location = loc, force = f} end
      end
    end
  end
  return out
end

-- Kleiner Entwurf (Platzhalter aus den vorhandenen Klassen, bis der Generator eigene Zivil-Entwürfe liefert).
-- Eigener Entwurf je Art (Generator specialgen.py: civil = freighter/liner/explorer/salvager), sonst Hive-Ersatz
local function pick_design(kind)
  return config.pick_design("civil", kind) or config.pick_design("civil", true)
    or config.resolve(config.CIVIL.classes[math.random(#config.CIVIL.classes)]) or config.resolve("class:scout")
end

local function cargo(force, kind)
  local ok, out = pcall(inv.early_loot, force, CARGO_GROUP[kind])
  return ok and out or {}
end

-- Zivilschiff an `location` erscheinen lassen (nil = Ort mit einem Spielerschiff). `kind` = Art (sonst zufällig).
function civil.spawn(location, kind)
  local st = state()
  local for_force
  if not location then
    local list = spots()
    if #list == 0 then return nil, "no-ship" end
    local s = list[math.random(#list)]
    location, for_force = s.location, s.force
  end
  local c = config.CIVIL
  kind = kind or c.kinds[math.random(#c.kinds)]
  local design = pick_design(kind)
  if not design then return nil, "no-design" end
  local force = civil.setup()
  local platform = ships.spawn(design, location, nil, {title = TITLE[kind] or "Frachter", invader = true, force = force})
  if not platform then return nil, "failed" end
  local entry = ships.get(platform)
  entry.civil = true
  entry.civil_kind = kind
  entry.attacker = false
  local stay = minutes(c.stay)
  entry.ends_at = game.tick + stay
  entry.loot = cargo(for_force or forces_at(location)[1] or game.forces.player, kind)
  st.ships[platform.index] = {platform = platform, kind = kind, location = location, told = {},
    buildings = platform.surface.count_entities_filtered{force = force}, jobs = civil.make_jobs(location, for_force, kind),
    has_deal = math.random() < c.deal.chance}
  for _, f in pairs(forces_at(location)) do
    local msg = {"nomad-hive.civil-arrived", platform.name, config.loc_name(location), math.ceil(stay / 3600)}
    if st.ships[platform.index].has_deal then msg = {"", msg, " ", {"nomad-hive.civil-deal-note"}} end
    config.tell(f, msg, {sound_path = "utility/new_objective"})
    for _, player in pairs(f.connected_players) do civil.open(player, platform) end
  end
  return platform
end

-- Zufälliges Schiff jeder Art am Ort (Test-Knopf/Remote): Zivil, Händler oder Hive-Angreifer.
function civil.spawn_random(location)
  local r = math.random(3)
  if r == 1 then return civil.spawn(location) end
  if r == 2 then return trader.spawn(location) end
  local list = spots()
  location = location or (list[1] and list[1].location)
  if not location then return nil, "no-ship" end
  local cls = ({"scout", "corvette", "frigate", "destroyer"})[math.random(4)]
  local kind = config.resolve("class:" .. cls)
  return kind and ships.spawn(kind, location, forces_at(location)[1])
end

-- ===== Aufträge (Stufe 2) =====

-- Hat `location` Hive-Plätze (Hauptplanet)?
local function slot_planet(location)
  for _, m in pairs(config.SLOTS) do if sites.planet_of(m) == location then return true end end
  return false
end

-- Hat die Force den ersten Auftrag erfüllt? (User 2026-12-06: „bevor jemand nicht den ersten Auftrag erfüllt hat,
-- kommen keine Schiffe mit anderen Aufträgen“). Ohne Missionen (Einstellung aus) gibt es keinen ersten Auftrag → frei.
function civil.first_done(force)
  if not config.opt("missions") then return true end
  local fj = storage.nh_first_job and storage.nh_first_job[force.index]
  return fj ~= nil and fj.state == "done"
end

-- Aufträge eines Zivilschiffs an `location` (nur an Hauptplaneten). Stufe nach dem besten Fortschritt der Forces dort.
-- Keine, solange keine Force dort (bzw. `force`) den ersten Auftrag erfüllt hat.
function civil.make_jobs(location, force, kind)
  if not slot_planet(location) then return {} end
  local c = config.CIVIL
  local here = forces_at(location)
  local ready = false
  for _, f in pairs(#here > 0 and here or {force or game.forces.player}) do
    if civil.first_done(f) then ready = true end
  end
  if not ready then return {} end
  local base = progress.max(#here > 0 and here or {force or game.forces.player})
  local planets = {}
  for _, m in pairs(config.SLOTS) do planets[sites.planet_of(m)] = true end
  local others = {}
  for pl in pairs(planets) do if pl ~= location then others[#others + 1] = pl end end
  table.sort(others)
  local jobs = {}
  for i = 1, math.random(c.jobs[1], c.jobs[2]) do
    -- meist hier, sonst ein anderer Hauptplanet (wenn man ihn erreicht, sonst fällt open_job auf einen freien Platz)
    local planet = (i == 1 or #others == 0 or math.random() < 0.5) and location or others[math.random(#others)]
    local pay = {}
    for _ = 1, c.pay do
      for _, it in pairs(cargo(force or game.forces.player, nil)) do pay[#pay + 1] = it end
    end
    jobs[#jobs + 1] = {planet = planet, tier = math.max(0, math.min(8, base + math.random(c.tier_spread[1], c.tier_spread[2]))),
      pay = pay, goal = kind and c.job.goals[kind], deadline = math.random(c.job.deadline[1], c.job.deadline[2])}
  end
  return jobs
end

-- Spurenbuch: offene Mission (erster Auftrag) direkt eintragen
local function add_open(force, slot, source)
  local l = intel.list(force)
  l[#l + 1] = {slot = slot, source = source, since = game.tick, state = "open", opened = game.tick}
end

local function pay_icons(pay)
  local parts = {""}
  for i, it in ipairs(pay or {}) do
    if i <= 6 then
      parts[#parts + 1] = string.format("[item=%s,quality=%s]×%d ", it.name, it.quality or "normal", it.count)
    end
  end
  return parts
end

-- Auftrag `i` des Zivilschiffs `index` annehmen.
function civil.accept(player, index, i)
  local s = state().ships[index]
  local job = s and s.jobs and s.jobs[i]
  if not job or job.taken then return false end
  -- Stufe 3: Annehmen gibt eine Spur; die Mission entsteht, wenn ein Satellit dort ankommt (scripts/intel.lua)
  -- Vertrag: Sonderziel des Auftraggebers, Frist ab jetzt (läuft schon, bevor der Satellit ankommt)
  local contract = {goal = job.goal, client = s.platform.name, force = player.force.index,
    due = job.deadline and game.tick + config.ticks(job.deadline * 3600) or nil}
  local slot = intel.add(player.force, "civil", {planet = job.planet, tier = job.tier, pay = job.pay, kind = "job",
    job = contract})
  if not slot then
    player.print({"nomad-hive.job-no-slot"})
    return false
  end
  job.taken = player.force.index
  config.tell(player.force, {"nomad-hive.job-accepted", player.name, s.platform.name,
    config.loc_name(sites.location(slot)), job.tier})
  return true
end

-- ===== Erster Auftrag (von Anfang an, ohne Zivilschiff) =====

local function first()
  storage.nh_first_job = storage.nh_first_job or {}
  return storage.nh_first_job
end

local function first_tick()
  if not config.opt("missions") then return end
  -- angenommen, aber die Mission läuft nicht mehr (abgebrochen, Platz weg) → wieder anbieten; erledigt → done
  if game.tick % 600 < 60 then
    for index, fj in pairs(first()) do
      local f = game.forces[index]
      if fj.state == "taken" and fj.slot and f and game.tick - (fj.at or 0) > 600 then
        local st = sites.status(fj.slot)
        local p = st and st.progress
        if p and p.done and not p.aborted then
          fj.state = "done"
        elseif not p or p.aborted then
          fj.state, fj.slot = "offered", nil
          config.tell(f, {"nomad-hive.first-job-offer"}, {sound_path = "utility/new_objective"})
        end
      end
    end
  end
  for _, f in pairs(game.forces) do
    if ships.is_target_force(f) and #f.players > 0 and not first()[f.index]
      and game.tick >= config.ticks(config.FIRST_JOB.delay * 3600) then
      first()[f.index] = {state = "offered"}
      config.tell(f, {"nomad-hive.first-job-offer"}, {sound_path = "utility/new_objective"})
    end
  end
end

function civil.accept_first(player)
  local fj = first()[player.force.index]
  if not fj or fj.state ~= "offered" then return false end
  local surf = player.surface
  local planet = (surf.platform and surf.platform.space_location and surf.platform.space_location.name)
    or (surf.planet and surf.planet.name) or "nauvis"
  planet = sites.planet_of(planet:gsub("^nh%-hive%-", ""))
  local reward = {}
  for _, it in pairs(config.FIRST_JOB.reward) do
    if prototypes.item[it.name] then reward[#reward + 1] = {name = it.name, count = it.count} end
  end
  local slot = sites.open_job(player.force, planet, config.FIRST_JOB.tier, reward)
  if not slot then
    player.print({"nomad-hive.job-no-slot"})
    return false
  end
  fj.state, fj.slot, fj.at = "taken", slot, game.tick
  add_open(player.force, slot, "first")
  config.tell(player.force, {"nomad-hive.first-job-accepted", config.loc_name(sites.location(slot))},
    {sound_path = "utility/new_objective"})
  -- dazu gleich eine Spur für die Satelliten aus der Belohnung (Bauplan: „liefert gleich einen Pin mit“)
  intel.add(player.force, "first", {planet = planet})
  return true
end

-- Abschnitt „Aufträge“ im Hive-Fenster (scripts/windows.lua, erster Reiter; User 2026-12-06 „überholen“):
-- 1. erster Auftrag (Stand), 2. Aufträge der Zivilschiffe, die gerade da sind (direkt annehmen; erst nach dem ersten
-- Auftrag), 3. Ruf, 4. Spurenbuch (farbig nach Stand).
local DIM, GOOD, PIN, OPEN = {0.65, 0.65, 0.65}, {0.55, 1, 0.55}, {0.55, 0.8, 1}, {1, 0.8, 0.35}
local function line(parent, caption, color, font)
  local l = parent.add{type = "label", caption = caption}
  l.style.single_line = false
  l.style.maximal_width = 560
  if color then l.style.font_color = color end
  if font then l.style.font = font end
  return l
end

function civil.fill_jobs(parent, player)
  local force = player.force
  local fj = first()[force.index]
  -- 1. Erster Auftrag
  if config.opt("missions") then
    if not fj then
      line(parent, {"nomad-hive.first-job-soon"}, DIM)
    elseif fj.state == "offered" then
      local row = parent.add{type = "flow", direction = "horizontal"}
      row.style.vertical_align = "center"
      row.style.horizontal_spacing = 8
      local l = row.add{type = "label", caption = {"nomad-hive.first-job-text", pay_icons(config.FIRST_JOB.reward)}}
      l.style.single_line = false
      l.style.maximal_width = 420
      l.style.font = "default-bold"
      local push = row.add{type = "empty-widget"}
      push.style.horizontally_stretchable = true
      row.add{type = "button", style = "green_button", caption = {"nomad-hive.job-accept"}, tags = {nh = "civil_first"}}
    elseif fj.state == "taken" then
      line(parent, {"nomad-hive.first-job-running", fj.slot and config.loc_name(sites.location(fj.slot)) or "?"}, OPEN,
        "default-bold")
    end
  end
  -- 2. Aufträge der Zivilschiffe
  if not civil.first_done(force) then
    line(parent, {"nomad-hive.first-job-gate"}, DIM)
  else
    local any = false
    local free = sites.free_job_slots(force) > 0
    for index, s in pairs(state().ships) do
      if s.platform and s.platform.valid and s.jobs then
        for i, job in ipairs(s.jobs) do
          if not job.taken and not (job.declined and job.declined[force.index]) then
            any = true
            local row = parent.add{type = "flow", direction = "horizontal"}
            row.style.vertical_align = "center"
            row.style.horizontal_spacing = 8
            local l = row.add{type = "label", caption = {"nomad-hive.job-line-ship", s.platform.name,
              config.loc_name(s.location), config.loc_name(job.planet), job.tier, pay_icons(job.pay)}}
            l.style.single_line = false
            l.style.maximal_width = 420
            local push = row.add{type = "empty-widget"}
            push.style.horizontally_stretchable = true
            row.add{type = "button", style = "green_button", caption = {"nomad-hive.job-accept"}, enabled = free,
              tooltip = not free and {"nomad-hive.job-no-slot"} or {"nomad-hive.job-accept-tooltip"},
              tags = {nh = "civil_job", platform = index, job = i}}
          end
        end
      end
    end
    if not any then
      local nxt = config.opt("civil-ships") and state().next_at
      line(parent, nxt and {"nomad-hive.job-none-next", math.max(1, math.ceil((nxt - game.tick) / 3600))}
        or {"nomad-hive.job-none"}, DIM)
    end
  end
  -- 3. Ruf
  line(parent, reputation.caption(force))
  -- 4. Spurenbuch
  local list = intel.list(force)
  if #list > 0 then parent.add{type = "label", caption = {"nomad-hive.intel-head"}, style = "caption_label"} end
  for i = #list, math.max(1, #list - 7), -1 do
    local e = list[i]
    line(parent, {"nomad-hive.intel-line", config.loc_name(sites.location(e.slot)),
      {"nomad-hive.intel-source-" .. e.source}, {"nomad-hive.intel-state-" .. (e.state or "open")}, e.tier or 0},
      e.state == "pin" and PIN or OPEN)
  end
end

-- ===== Kontakt-Fenster (Funkspruch) =====

local GREET = 4  -- Zahl der Grußtexte civil-greet-1..n

-- ===== Sonderhandel (config.CIVIL.deal) =====
local DEAL_KIND = {freighter = "sale", liner = "mercs", explorer = "chart", salvager = "wreck"}

local function make_deal(force, kind, what)
  local D = config.CIVIL.deal
  local api = trader.api
  local T = config.TRADER
  local tier = progress.tier(force)
  what = what or (math.random() < D.wanted and "wanted" or DEAL_KIND[kind] or "sale")
  if what == "sale" then  -- Restposten: ein Gebäude zum halben Preis
    local p, cur = api.pools(force), api.currencies(force)
    local cap = T.budget * (1 + tier) ^ T.budget_exp * T.max_over * D.sale_size
    local item = api.pick_item(#p.big > 0 and p.big or p.bulk, {}, {}, cap)
    local o = item and api.make_offer(force, tier, item, cur, {cap = cap})
    if not o then return nil end
    for _, c in pairs(o.costs) do c.count = math.max(1, math.floor(c.count * D.sale + 0.5)) end
    o.what, o.off = "sale", math.floor((1 - D.sale) * 100 + 0.5)
    return o
  elseif what == "mercs" and prototypes.item["nh-ally-soldier"] then  -- Söldner unter den Passagieren
    local n = math.random(D.mercs[1], D.mercs[2])
    return {what = "mercs", item = "nh-ally-soldier", count = n, quality = "normal",
      costs = {{name = "nh-hive-core", count = math.max(1, math.ceil(n * D.merc_core))}}}
  elseif what == "chart" then  -- Sternenkarte: eine Spur zu einem Hive-Platz
    return {what = "chart", costs = {{name = "nh-hive-data", count = math.random(D.chart_data[1], D.chart_data[2])}}}
  elseif what == "wreck" then  -- aus einem Hive-Wrack geborgen
    local w = config.random_hive_weapon()
    if w and prototypes.item[w] then
      return {what = "wreck", item = w, count = 1, quality = config.hive_weapon_quality(tier, 0),
        costs = {{name = "nh-hive-core", count = math.random(D.wreck_core[1], D.wreck_core[2])}}}
    end
  end
  -- Gesuch: sie brauchen eine Ware (Munition oder Kleinzeug), zahlen mit Ladung und Hive-Daten
  local p = api.pools(force)
  local list = (#p.ammo > 0 and math.random() < 0.5) and p.ammo or p.bulk
  local item = #list > 0 and api.pick_item(list, {}, {}, D.wanted_value * (1 + tier) / 20)
  if not item then return nil end
  local count = api.nice(math.max(20, math.min(item.stack_size * 4, D.wanted_value * (1 + tier) / api.value(item.name))))
  -- Bezahlung nach Wert (User 2026-12-10: 38 kleine Strommasten gegen 5 epische Bohrer war „krank“): Ladung bis
  -- höchstens wanted_pay × Wert der verlangten Ware, Qualität zählt mit (Stufe + 1)
  local function worth(it)
    local q = prototypes.quality[it.quality or "normal"]
    return math.max(0.01, api.value(it.name)) * (1 + (q and q.level or 0))
  end
  local budget = api.value(item.name) * count * D.wanted_pay
  local reward = {}
  local loot = cargo(force, kind)
  for i = #loot, 2, -1 do local j = math.random(i) loot[i], loot[j] = loot[j], loot[i] end
  for _, it in ipairs(loot) do
    local n = math.min(it.count, math.floor(budget / worth(it)))
    if n >= 1 then
      reward[#reward + 1] = {name = it.name, count = n, quality = it.quality}
      budget = budget - n * worth(it)
    end
  end
  reward[#reward + 1] = {name = "nh-hive-data", count = D.wanted_data + math.floor(tier / 3)}
  return {what = "wanted", costs = {{name = item.name, count = count}}, reward = reward, rep = D.wanted_rep}
end

-- Angebote des Schiffs `s` für `force` (einmal gewürfelt, dann gemerkt; Liste, evtl. leer). User 2026-12-07:
-- „Zivilschiffe sollten mehr als eine Option haben“ → jedes Schiff hat mindestens ein Angebot (Restposten oder
-- Gesuch), mit Sonderangebot (has_deal) dazu das Angebot seiner Art und deal.extra weitere.
function civil.deals_for(s, force)
  if not s then return {} end
  s.deals = s.deals or {}
  local list = s.deals[force.index]
  if type(list) ~= "table" or list.what then  -- alte Spielstände: ein einzelnes Angebot bzw. false
    list = type(list) == "table" and {list} or nil
  end
  if not list then
    local D = config.CIVIL.deal
    local whats = {}
    local special = s.has_deal and DEAL_KIND[s.kind]
    if special and special ~= "sale" then whats[#whats + 1] = special end
    local rest = {"wanted", "sale"}
    if math.random() < 0.5 then rest = {"sale", "wanted"} end
    local n = s.has_deal and math.random(D.extra[1], D.extra[2]) or 1
    for i = 1, n do whats[#whats + 1] = rest[(i - 1) % #rest + 1] end
    list = {}
    for _, what in ipairs(whats) do
      local d = make_deal(force, s.kind, what)
      if d then list[#list + 1] = d end
    end
  end
  s.deals[force.index] = list
  return list
end

function civil.deal_for(s, force, i)
  return civil.deals_for(s, force)[i or 1]
end

local function deal_line(d)
  local give = {""}
  if d.what == "chart" then give = {"nomad-hive.deal-chart-give"}
  elseif d.reward then give = pay_icons(d.reward)
  else give = {"", string.format("[item=%s,quality=%s]×%d", d.item, d.quality or "normal", d.count)} end
  return give, pay_icons(d.costs)
end

-- Bezahlen (User 2026-12-07: „sagte nicht genug im Hub, war gelogen“): jede Qualität zählt, dazu das Inventar der
-- eigenen Figur und das Beute-Lager. Fehlt etwas, sagt die Meldung genau, was.
local function stock_of(force, hinv, player, name)
  local n = 0
  for q in pairs(prototypes.quality) do
    if hinv then n = n + hinv.get_item_count({name = name, quality = q}) end
    n = n + loottab.count(force, name, q)
    local pinv = player and player.character and player.get_main_inventory()
    if pinv then n = n + pinv.get_item_count({name = name, quality = q}) end
  end
  return n
end

local function pay_any(force, hinv, player, name, count)
  local pinv = player and player.character and player.get_main_inventory()
  local qs = {}
  for q, proto in pairs(prototypes.quality) do qs[#qs + 1] = {q, proto.level} end
  table.sort(qs, function(a, b) return a[2] < b[2] end)  -- schlechteste zuerst
  for _, src in ipairs({"hub", "player", "loot"}) do
    for _, qq in ipairs(qs) do
      if count <= 0 then return end
      local q = qq[1]
      if src == "hub" and hinv then
        count = count - hinv.remove{name = name, count = count, quality = q}
      elseif src == "player" and pinv then
        count = count - pinv.remove{name = name, count = count, quality = q}
      elseif src == "loot" then
        local got = math.min(count, loottab.count(force, name, q))
        if got > 0 then loottab.take(force, name, got, q) count = count - got end
      end
    end
  end
end

-- Handeln: aus dem Hub eines eigenen Schiffs am Ort, der Figur bzw. dem Beute-Lager bezahlen, Ware per Kapsel.
function civil.deal_buy(force, index, own, player, i)
  local s = state().ships[index]
  local d = s and civil.deal_for(s, force, i)
  local function fail(msg)
    if player then player.create_local_flying_text{text = msg, create_at_cursor = true} end
    return false, msg
  end
  if not d or d.done or d.declined then return fail({"nomad-hive.deal-gone"}) end
  if not (own and own.valid and own.hub) then return fail({"nomad-hive.civil-no-ship"}) end
  local api = trader.api
  local hinv = own.hub.get_inventory(defines.inventory.hub_main)
  local missing = {""}
  for _, c in pairs(d.costs) do
    local have = stock_of(force, hinv, player, c.name)
    if have < c.count then
      missing[#missing + 1] = string.format("[item=%s]×%d ", c.name, c.count - have)
    end
  end
  if #missing > 1 then return fail({"nomad-hive.deal-missing", missing}) end
  if d.what == "chart" then
    local slot = intel.add(force, "chart")
    if not slot then return fail({"nomad-hive.job-no-slot"}) end
  end
  for _, c in pairs(d.costs) do pay_any(force, hinv, player, c.name, c.count) end
  d.done = true
  if d.reward then api.send_pod(own, d.reward)
  elseif d.item then api.send_pod(own, {{name = d.item, count = d.count, quality = d.quality}}) end
  if d.rep then reputation.add(force, d.rep) end
  config.tell(force, {"nomad-hive.deal-done-" .. d.what, player and player.name or "", s.platform.name})
  return true
end

-- Test/Remote: Angebote aller Zivilschiffe für `force`
function civil.debug_deals(force, fresh)
  local out = {}
  local w = config.CIVIL.deal.wanted
  if fresh then config.CIVIL.deal.wanted = 0 end
  for index, s in pairs(state().ships) do
    s.has_deal = true
    if fresh and s.deals then s.deals[force.index] = nil end
    local list = civil.deals_for(s, force)
    out[#out + 1] = {index = index, kind = s.kind, deal = list[1], deals = list}
  end
  config.CIVIL.deal.wanted = w
  return out
end

function civil.close(player)
  local w = player.gui.screen[WIN]
  if w then w.destroy() end
end

function civil.open(player, platform)
  civil.close(player)
  if not (platform and platform.valid) then return end
  local s = state().ships[platform.index]
  local kind = s and s.kind or "freighter"
  local frame = player.gui.screen.add{type = "frame", name = WIN, direction = "vertical", caption = {"nomad-hive.civil-title"},
    tags = {platform = platform.index}}
  config.place_radio(player, frame, 520)
  local inner = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  inner.style.maximal_width = 496
  local who = inner.add{type = "label", caption = {"nomad-hive.civil-who", platform.name, {"nomad-hive.civil-kind-" .. kind}},
    style = "caption_label"}
  who.style.single_line = false
  local msg = inner.add{type = "label", caption = {"nomad-hive.civil-greet-" .. math.random(GREET)}}
  msg.style.single_line = false
  local entry = ships.get(platform)
  if entry and entry.ends_at then
    inner.add{type = "label", caption = {"nomad-hive.civil-stays", math.max(1, math.ceil((entry.ends_at - game.tick) / 3600))}}
  end
  if s and s.jobs and #s.jobs > 0 then
    inner.add{type = "label", caption = {"nomad-hive.job-head"}, style = "caption_label"}
    local free = sites.free_job_slots(player.force) > 0
    for i, job in ipairs(s.jobs) do
      local row = inner.add{type = "flow", direction = "horizontal"}
      row.style.vertical_align = "center"
      row.style.horizontal_spacing = 8
      local cap = {"nomad-hive.job-line", config.loc_name(job.planet), job.tier, pay_icons(job.pay)}
      if job.goal then cap = {"", cap, "\n", {"nomad-hive.job-goal-" .. job.goal}} end
      if job.deadline then cap = {"", cap, "  ", {"nomad-hive.job-deadline", job.deadline}} end
      local l = row.add{type = "label", caption = cap}
      l.style.single_line = false
      l.style.maximal_width = 300
      local push = row.add{type = "empty-widget"}
      push.style.horizontally_stretchable = true
      if job.taken then
        row.add{type = "label", caption = {"nomad-hive.job-taken"}}
      elseif job.declined and job.declined[player.force.index] then
        row.add{type = "label", caption = {"nomad-hive.deal-declined"}}
      else
        row.add{type = "button", style = "green_button", caption = {"nomad-hive.job-accept"}, enabled = free,
          tooltip = not free and {"nomad-hive.job-no-slot"} or {"nomad-hive.job-accept-tooltip"},
          tags = {nh = "civil_job", platform = platform.index, job = i}}
        row.add{type = "button", style = "red_button", caption = {"nomad-hive.deal-decline"},
          tags = {nh = "civil_job_no", platform = platform.index, job = i}}
      end
    end
  end
  -- Handel (mehrere Angebote, jedes annehmen oder ablehnen)
  for i, d in ipairs(civil.deals_for(s, player.force)) do
    inner.add{type = "label", caption = {"nomad-hive.deal-head-" .. d.what}, style = "caption_label"}
    local give, cost = deal_line(d)
    local row = inner.add{type = "flow", direction = "horizontal"}
    row.style.vertical_align = "center"
    row.style.horizontal_spacing = 8
    local l = row.add{type = "label", caption = {"nomad-hive.deal-text-" .. d.what, give, cost, d.off or 0}}
    l.style.single_line = false
    l.style.maximal_width = 260
    local push = row.add{type = "empty-widget"}
    push.style.horizontally_stretchable = true
    if d.done then
      row.add{type = "label", caption = {"nomad-hive.deal-sold"}}
    elseif d.declined then
      row.add{type = "label", caption = {"nomad-hive.deal-declined"}}
    else
      row.add{type = "button", style = "green_button", caption = {"nomad-hive.deal-buy-" .. d.what},
        tooltip = {"nomad-hive.deal-buy-tooltip"}, tags = {nh = "civil_deal", platform = platform.index, deal = i}}
      row.add{type = "button", style = "red_button", caption = {"nomad-hive.deal-decline"},
        tooltip = {"nomad-hive.deal-decline-tooltip"}, tags = {nh = "civil_deal_no", platform = platform.index, deal = i}}
    end
  end
  inner.add{type = "label", caption = reputation.caption(player.force)}
  local note = inner.add{type = "label", caption = {"nomad-hive.civil-peaceful"}}
  note.style.single_line = false
  note.style.font_color = {0.7, 0.7, 0.7}
  local row = frame.add{type = "flow", direction = "horizontal"}
  row.style.horizontal_spacing = 8
  row.style.top_padding = 4
  row.add{type = "button", caption = {"nomad-hive.civil-view"}, tags = {nh = "civil_view", platform = platform.index}}
  row.add{type = "button", caption = {"nomad-hive.civil-ignore"}, tags = {nh = "civil_ignore"}}
  local push = row.add{type = "empty-widget"}
  push.style.horizontally_stretchable = true
  row.add{type = "button", style = "red_button", caption = {"nomad-hive.civil-attack"},
    tooltip = {"nomad-hive.civil-attack-tooltip", config.REPUTATION.kill}, tags = {nh = "civil_attack", platform = platform.index}}
end

local function platform_by_index(index)
  for _, s in pairs(game.surfaces) do
    local p = s.platform
    if p and p.index == index then return p end
  end
end

-- Eigenes Schiff von `player` am Ort von `enemy` (das, auf dem er steht, sonst irgendeins der Force).
local function own_ship(player, enemy)
  local loc = enemy.space_location and enemy.space_location.name
  for _, surf in pairs({player.physical_surface, player.surface}) do
    local here = surf and surf.platform
    if here and here.valid and here.force == player.force and here.space_location and here.space_location.name == loc
      and here.hub then
      return here
    end
  end
  for _, p in pairs(player.force.get_space_platforms(loc)) do if p.valid and p.hub then return p end end
end

-- Angriff durch `player` (Kontakt-Fenster oder Kampf-Fenster).
function civil.attack(player, enemy)
  local own = enemy and enemy.valid and own_ship(player, enemy)
  if not own then
    player.create_local_flying_text{text = {"nomad-hive.civil-no-ship"}, create_at_cursor = true}
    return false
  end
  combat.engage(own, enemy)
  return true
end

function civil.on_click(event)
  local el = event.element
  local tags = el and el.valid and el.tags
  local nh = tags and tags.nh
  if not (nh == "civil_view" or nh == "civil_ignore" or nh == "civil_attack" or nh == "civil_job"
    or nh == "civil_first" or nh == "civil_deal" or nh == "civil_deal_no" or nh == "civil_job_no"
    or nh == "bounty_pay" or nh == "bounty_close") then return false end
  local player = game.get_player(event.player_index)
  if not player then return true end
  if nh == "civil_first" then
    civil.accept_first(player)
    if civil.on_jobs_changed then civil.on_jobs_changed(player) end
    return true
  end
  if nh == "civil_job" then
    local s = state().ships[tags.platform]
    if civil.accept(player, tags.platform, tags.job) and s and s.platform.valid then
      for _, p in pairs(player.force.connected_players) do
        local w = p.gui.screen[WIN]
        if w and w.tags and w.tags.platform == tags.platform then civil.open(p, s.platform) end
      end
      if civil.on_jobs_changed then civil.on_jobs_changed(player) end
    end
    return true
  end
  if nh == "civil_ignore" then civil.close(player) return true end
  if nh == "bounty_close" then
    local w = player.gui.screen.nh_bounty
    if w then w.destroy() end
    return true
  end
  if nh == "bounty_pay" then
    local bp = platform_by_index(tags.platform)
    if bp and bp.valid and civil.bounty_buy(player.force, bp, own_ship(player, bp), player) then
      for _, p in pairs(player.force.connected_players) do
        if p.gui.screen.nh_bounty then civil.bounty_open(p, bp) end
      end
    end
    return true
  end
  local function reopen(s)
    if not (s and s.platform and s.platform.valid) then return end
    for _, p in pairs(player.force.connected_players) do
      local w = p.gui.screen[WIN]
      if w and w.tags and w.tags.platform == tags.platform then civil.open(p, s.platform) end
    end
  end
  if nh == "civil_deal" then
    local s = state().ships[tags.platform]
    local enemy0 = s and s.platform
    if enemy0 and enemy0.valid
      and civil.deal_buy(player.force, tags.platform, own_ship(player, enemy0), player, tags.deal) then
      reopen(s)
    end
    return true
  end
  if nh == "civil_deal_no" then
    local s = state().ships[tags.platform]
    local d = s and civil.deal_for(s, player.force, tags.deal)
    if d and not d.done then d.declined = true end
    reopen(s)
    return true
  end
  if nh == "civil_job_no" then
    local s = state().ships[tags.platform]
    local job = s and s.jobs and s.jobs[tags.job]
    if job and not job.taken then
      job.declined = job.declined or {}
      job.declined[player.force.index] = true
    end
    reopen(s)
    return true
  end
  local enemy = platform_by_index(tags.platform)
  if not (enemy and enemy.valid) then civil.close(player) return true end
  if nh == "civil_view" then
    player.force.chart_all(enemy.surface)
    player.set_controller{type = defines.controllers.remote, surface = enemy.surface, position = {0, 0}}
  elseif nh == "civil_attack" then
    if civil.attack(player, enemy) then civil.close(player) end
  end
  return true
end

-- ===== Ablauf (jede Sekunde) =====

local function close_all(index)
  for _, player in pairs(game.connected_players) do
    local w = player.gui.screen[WIN]
    if w and w.tags and w.tags.platform == index then w.destroy() end
  end
end

-- Hive greift ein Zivilschiff an, während ein Spieler am Ort ist: einmal je Force melden.
local function watch_fights(index, s)
  local p = s.platform
  for _, f in pairs(combat.list()) do
    local other = (f.a == p and f.b) or (f.b == p and f.a)
    if other and other.valid then
      if other.force.name == config.FORCE then
        s.hive_foes = s.hive_foes or {}
        s.hive_foes[other.index] = true  -- für die Rettung (civil.on_won)
      end
      if other.force.name == config.FORCE and not s.hive_told then
        s.hive_told = true
        for _, force in pairs(forces_at(s.location)) do
          config.tell(force, {"nomad-hive.civil-under-attack", p.name, other.name})
        end
      elseif ships.is_target_force(other.force) and not s.told[other.force.index] then
        s.told[other.force.index] = true
        close_all(index)
      end
    end
  end
end

-- ===== Rettung, Abschuss, Kopfgeldjäger (Stufe 2) =====

-- Ein besiegtes Schiff (combat.on_won über control.lua). `force` = Sieger, `entry` = Verlierer, `platform` seine
-- Plattform. Gibt true zurück, wenn hier erledigt (dann keine Hive-Sieg-Folgen).
function civil.on_won(force, entry, platform)
  if not entry then return false end
  if entry.civil then
    if ships.is_target_force(force) then
      local v = reputation.add(force, config.REPUTATION.kill)
      config.tell(force, {"nomad-hive.rep-dropped", -config.REPUTATION.kill, reputation.caption(force)})
      if v <= config.REPUTATION.bounty_below then config.tell(force, {"nomad-hive.rep-hunted"}) end
    end
    return true
  end
  if entry.bounty then return true end
  -- Hive-Schiff besiegt: Zivilschiffe, die es angegriffen hat, sind gerettet
  if platform and ships.is_target_force(force) then
    for _, s in pairs(state().ships) do
      local p = s.platform
      if p.valid and s.hive_foes and s.hive_foes[platform.index] and not s.rescued then
        s.rescued = true
        civil.rescue(force, s)
      end
    end
  end
  return config.is_ai(force)
end

function civil.rescue(force, s)
  local p = s.platform
  local entry = ships.get(p)
  local now = p.surface.count_entities_filtered{force = p.force}
  local share = s.buildings and s.buildings > 0 and math.min(1, now / s.buildings) or 1
  reputation.add(force, config.REPUTATION.rescue)
  local items = {}
  if share >= config.CIVIL.rescue_min and entry then
    for _, it in pairs(entry.loot or {}) do
      local n = math.floor(it.count * share + 0.5)
      if n > 0 then items[#items + 1] = {name = it.name, count = n, quality = it.quality} end
    end
    entry.loot = {}  -- die Ladung ist verschenkt (ein späterer Abschuss bringt nichts mehr)
  end
  local hub
  for _, own in pairs(force.get_space_platforms(s.location)) do
    if own.valid and own.hub then hub = own.hub break end
  end
  if hub and #items > 0 then lootfly.send(hub, items) end
  config.tell(force, {"nomad-hive.civil-rescued", p.name, math.floor(share * 100 + 0.5),
    #items > 0 and pay_icons(items) or {"nomad-hive.civil-rescued-nothing"}, reputation.caption(force)},
    {sound_path = "utility/achievement_unlocked"})
end

local function bounty_force()
  local b = game.forces[config.BOUNTY_FORCE] or game.create_force(config.BOUNTY_FORCE)
  for _, name in pairs{config.CIVIL_FORCE, config.FORCE, "enemy"} do
    local f = game.forces[name]
    if f then
      b.set_cease_fire(f, true)
      f.set_cease_fire(b, true)
    end
  end
  return b
end

-- Kopfgeldjäger auf `force` hetzen (an ein Schiff im Orbit). Gibt die Plattform zurück.
function civil.spawn_bounty(force, by)
  local loc
  for _, p in pairs(force.platforms) do
    local l = p.valid and p.hub and p.space_location and p.space_location.name
    if l and not l:find("^nh%-hive") then loc = l break end
  end
  if not loc then return nil, "no-ship" end
  local c = config.REPUTATION
  local tier, cls = progress.tier(force), "class:frigate"
  for _, b in ipairs(c.bounty_class) do if tier >= b[1] then cls = b[2] end end
  local kind = config.resolve(cls) or config.resolve("class:frigate")
  if not kind then return nil, "no-design" end
  local platform = ships.spawn(kind, loc, nil, {title = "Kopfgeldjäger", force = bounty_force()})
  if not platform then return nil, "failed" end
  local entry = ships.get(platform)
  entry.bounty = true
  -- Auftraggeber: bei schlechtem Ruf die Zivilen, sonst die Hive (Kopfgeld auf die Störenfriede)
  local lvl = reputation.level(force)
  entry.bounty_by = by or ((lvl == "hated" or lvl == "bad") and "civil" or "hive")
  local B = c.bounty_buyout
  entry.bounty_cost = math.ceil((B.cores + B.per_tier * tier) * (lvl == "hated" and B.hated or 1))
  entry.attacker = true
  entry.only_force = force.index
  entry.ends_at = game.tick + c.bounty_stay * 3600
  entry.loot = {}
  for _ = 1, c.bounty_loot do
    for _, it in pairs(cargo(force, "salvager")) do entry.loot[#entry.loot + 1] = it end
  end
  config.tell(force, {"nomad-hive.bounty-arrived-" .. entry.bounty_by, platform.name, config.loc_name(loc)},
    {sound_path = "utility/alert_destroyed"})
  for _, player in pairs(force.connected_players) do civil.bounty_open(player, platform) end
  return platform
end

-- Abstand nach Ruf: „hated“ oft, schlechter Ruf öfter, neutral selten, guter Ruf sehr selten (dann zahlt die Hive).
-- Wechselt die Stufe, wird neu geplant (Ruf wird schlecht → bald; gut → später).
local function bounty_tick()
  storage.nh_bounty_at = storage.nh_bounty_at or {}
  storage.nh_bounty_lvl = storage.nh_bounty_lvl or {}
  local at, lv = storage.nh_bounty_at, storage.nh_bounty_lvl
  local c = config.REPUTATION
  if game.tick < config.ticks(c.bounty_after * 3600) then return end
  for _, f in pairs(game.forces) do
    if ships.is_target_force(f) and #f.players > 0 then
      local lvl = reputation.level(f)
      if lv[f.index] ~= lvl then
        lv[f.index] = lvl
        local first = lvl == "hated" and c.bounty_first or c.bounty_by_level[lvl] or c.bounty_by_level.neutral
        local due = game.tick + minutes(first)
        if not at[f.index] or due < at[f.index] or lvl == "good" then at[f.index] = due end
      end
      if game.tick >= (at[f.index] or math.huge) then
        at[f.index] = game.tick + minutes(c.bounty_by_level[lvl] or c.bounty_by_level.neutral)
        civil.spawn_bounty(f)
      end
    end
  end
end

-- Vertrag erfüllt (missions finish): Ruf je nach Frist, Forschungsdaten geben eine neue Spur
require("scripts.missions").on_job_done = function(parent, site, ontime)
  local job = site.job
  local f = job and job.force and game.forces[job.force]
  if not f then return end
  local J = config.CIVIL.job
  if job.due then
    reputation.add(f, ontime and J.ontime_rep or J.late_rep)
    config.tell(f, {ontime and "nomad-hive.job-ontime" or "nomad-hive.job-late", job.client or "?",
      ontime and J.ontime_rep or J.late_rep})
  end
  if job.goal == "data" then intel.add(f, "job-data") end
end

-- ===== Kopfgeldjäger: Funk-Fenster mit Freikaufen =====
local BWIN = "nh_bounty"

function civil.bounty_open(player, platform)
  local old = player.gui.screen[BWIN]
  if old then old.destroy() end
  local entry = platform and platform.valid and ships.get(platform)
  if not (entry and entry.bounty) then return end
  local frame = player.gui.screen.add{type = "frame", name = BWIN, direction = "vertical",
    caption = {"nomad-hive.bounty-title"}, tags = {platform = platform.index}}
  config.place_radio(player, frame, 460)
  local inner = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  inner.style.maximal_width = 420
  local l = inner.add{type = "label", caption = {"nomad-hive.bounty-says-" .. (entry.bounty_by or "civil"), platform.name}}
  l.style.single_line = false
  local paid = entry.bounty_paid
  local cost = inner.add{type = "label", caption = paid and {"nomad-hive.bounty-paid"} or
    {"nomad-hive.bounty-offer", entry.bounty_cost or 5}}
  cost.style.single_line = false
  inner.add{type = "label", caption = reputation.caption(player.force)}
  local row = frame.add{type = "flow", direction = "horizontal"}
  row.style.horizontal_spacing = 8
  row.style.top_padding = 4
  if not paid then
    row.add{type = "button", style = "green_button", caption = {"nomad-hive.bounty-pay", entry.bounty_cost or 5},
      tooltip = {"nomad-hive.deal-buy-tooltip"}, tags = {nh = "bounty_pay", platform = platform.index}}
  end
  local push = row.add{type = "empty-widget"}
  push.style.horizontally_stretchable = true
  row.add{type = "button", style = paid and "button" or "red_button",
    caption = {paid and "nomad-hive.bounty-close" or "nomad-hive.bounty-fight"}, tags = {nh = "bounty_close"}}
end

-- Freikaufen: Hive-Kerne aus dem Hub eines eigenen Schiffs am Ort bzw. dem Beute-Lager; er zieht sofort ab.
function civil.bounty_buy(force, platform, own, player)
  local entry = platform and platform.valid and ships.get(platform)
  if not (entry and entry.bounty) or entry.bounty_paid then return false end
  if not (own and own.valid and own.hub) then
    if player then player.create_local_flying_text{text = {"nomad-hive.civil-no-ship"}, create_at_cursor = true} end
    return false
  end
  local api = trader.api
  local hinv = own.hub.get_inventory(defines.inventory.hub_main)
  local costs = {{name = "nh-hive-core", count = entry.bounty_cost or 5}}
  if api.have(hinv, "nh-hive-core", force) < costs[1].count then
    if player then player.create_local_flying_text{text = {"nomad-hive.trader-cant-afford"}, create_at_cursor = true} end
    return false
  end
  api.pay_costs(hinv, force, costs)
  entry.bounty_paid = true
  entry.attacker = false
  entry.loot = {}
  entry.ends_at = game.tick + 60  -- zieht ab (auch mitten im Kampf, combat.tick)
  config.tell(force, {"nomad-hive.bounty-bought", player and player.name or "", platform.name, costs[1].count})
  return true
end

function civil.tick()
  local st = state()
  first_tick()
  if game.tick % 3600 < 60 then
    reputation.tick()
    bounty_tick()
  end
  -- Kopfgeld-Fenster schließen, sobald der Jäger besiegt, abgezogen oder weg ist
  for _, player in pairs(game.connected_players) do
    local w = player.gui.screen[BWIN]
    if w then
      local bp = w.tags and w.tags.platform and platform_by_index(w.tags.platform)
      local entry = bp and bp.valid and ships.get(bp)
      if not (entry and entry.bounty) then w.destroy() end
    end
  end
  for index, s in pairs(st.ships) do
    local p = s.platform
    if not (p and p.valid) then
      -- abgeschossen oder abgeflogen (combat/ships.expired)
      st.ships[index] = nil
      close_all(index)
    else
      watch_fights(index, s)
      local entry = ships.get(p)
      if entry and entry.ends_at and game.tick >= entry.ends_at - 60 and not combat.in_fight(p) and not s.leaving then
        s.leaving = true
        for _, f in pairs(forces_at(s.location)) do config.tell(f, {"nomad-hive.civil-left", p.name}) end
      end
    end
  end
  if not config.opt("civil-ships") then return end
  local c = config.CIVIL
  st.next_at = st.next_at or game.tick + minutes(c.first)
  if game.tick < st.next_at then return end
  st.next_at = game.tick + minutes(c.every)
  if table_size(st.ships) >= c.max then return end
  civil.spawn()
end

function civil.status()
  local out = {next_in = state().next_at and math.max(0, state().next_at - game.tick) or nil, ships = {}}
  for _, s in pairs(state().ships) do
    if s.platform.valid then
      local e = ships.get(s.platform)
      out.ships[#out.ships + 1] = {name = s.platform.name, kind = s.kind, location = s.location,
        fighting = combat.in_fight(s.platform), leaves_in = e and e.ends_at and e.ends_at - game.tick, loot = e and e.loot,
        jobs = s.jobs, rescued = s.rescued, index = s.platform.index}
    end
  end
  return out
end

return civil
