-- Namen der Hive-Schiffe (User, 2026-12-02: „die Namen der Gegnerschiffe müssen cooler klingen“, Stil „Mischung“):
-- deutscher Klassen-Titel + fremdartiger Eigenname in Hive-Sprache, z. B. Fregatte „Vex'Karath“.
-- Plattformnamen sind einfacher Text (nicht übersetzbar). Namen werden je Spiel nicht doppelt vergeben, solange
-- der Vorrat reicht (storage.nh_ship_names).

local config = require("scripts.config")

local names = {}

local FIRST = {"Vex", "Zhul", "Thrak", "Kor", "Ssa", "Az", "Xel", "Mor", "Nyx", "Ghal", "Vor", "Kael", "Zar", "Ish",
  "Drak", "Ul", "Qor", "Sev", "Tyr", "Xan", "Rhaz", "Ka", "Oth", "Yss", "Grul", "Neth", "Vash", "Zir", "Krel", "Ath"}
local SECOND = {"karath", "morrak", "nyssa", "vaxis", "ghalor", "thul", "rikk", "zhar", "ossa", "kaal", "vyr",
  "threx", "unak", "oth", "sirr", "maal", "drath", "yxa", "goroth", "lith", "skarn", "vael", "murr", "esh", "tuun",
  "khet", "ravex", "zul", "ionn", "akhar"}
local SEP = {"'", "'", "-", ""}

-- Titel nach Klasse (Generator-Entwürfe) bzw. nach Art (feste Entwürfe / SW-Testschiffe).
local CLASS = {scout = "Späher", corvette = "Korvette", frigate = "Fregatte", destroyer = "Zerstörer",
  cruiser = "Kreuzer", battleship = "Schlachtschiff", dreadnought = "Dreadnought", mission = "Wachstation"}
local KIND = {scout = "Späher", raider = "Plünderer", breaker = "Mauerbrecher", warship = "Kriegsschiff"}

local function alien()
  local a = FIRST[math.random(1, #FIRST)]
  local b = SECOND[math.random(1, #SECOND)]
  local sep = SEP[math.random(1, #SEP)]
  if sep == "" then return a .. b end
  return a .. sep .. b:sub(1, 1):upper() .. b:sub(2)
end

-- Fraktions-Schiffe (ERM, scripts/faction-ships.lua) tragen den Namen ihrer Rasse statt der Klasse.
local FACTION = {zerg = "Zerg-Brutschiff", toss = "Protoss-Träger", redarmy = "Kanonenboot der Roten Armee"}

function names.title(kind)
  local def = config.SHIPS[kind] or {}
  if def.faction then return FACTION[def.faction] or "Fraktions-Schiff" end
  return CLASS[def.class or ""] or CLASS[def.size_class or ""] or KIND[kind] or "Hive-Schiff"
end

-- `title` (optional): Titel statt der Klasse, z. B. „Wachstation“, „Kolonieschiff“, „Landungsschiff“.
function names.make(kind, title)
  storage.nh_ship_names = storage.nh_ship_names or {}
  local used = storage.nh_ship_names
  local name
  for _ = 1, 30 do
    name = alien()
    if not used[name] then break end
  end
  used[name] = true
  return (title or names.title(kind)) .. " „" .. name .. "“"
end

return names
