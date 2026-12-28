-- Weapons left on the aircraft with two players, by Pipo. Used by weapon_system.lua.
-- DCS takes a fired weapon only from the stock of the pilot's PC. The PC of the rear player keeps the old number, so there the
-- numbers of the pilot are used.
local present = crew_watch()
local pilot_a, pilot_b      -- received from the pilot
local here = false
local own_a, own_b = 0, 0
local ROUNDS_TIME = 0.5     -- s between two numbers of rounds during a burst
local own_rounds, rounds_wait = 0, 0

local STATIONS = 5          -- 0 to 4; the FLIR (5) is not a weapon

local function part(value, position, size) return math.floor(value / position) % size end

-- A: stations 0 to 2, 5 bits each, and the rounds of one gun. B: stations 3 and 4, and a bit for each launcher still there
local share_a = crew_share("STORES_A", function() if get_player_crew_index() == 0 then return own_a end end, function(v) pilot_a = v end)
local share_b = crew_share("STORES_B", function() if get_player_crew_index() == 0 then return own_b end end, function(v) pilot_b = v end)

-- One line in dcs.log when something changes. The number of a weapon must be the same in the logs of both players: if it is not,
-- DCS cannot show the weapon of one player to the other.
local last_line
local function log_stores(infos)
    local parts = {}
    for i = 0, STATIONS - 1 do
        local w = infos[i].weapon or {}
        parts[#parts + 1] = string.format("%d: %s x%s type %s,%s,%s,%s", i, tostring(infos[i].CLSID), tostring(infos[i]["count"]),
            tostring(w.level1), tostring(w.level2), tostring(w.level3), tostring(w.level4))
    end
    local line = table.concat(parts, " | ")
    if line ~= last_line and log and log.info then log.info("A-29B crew: stores of this PC "..line) end
    last_line = line
end

-- infos: get_station_info() of the stations 0 to 4 of this PC, by index; rounds: of one gun
function crew_weapons_update(step, infos, rounds)
    local count = function(i) return math.max(0, math.min(31, infos[i]["count"] or 0)) end
    local kept = 0
    for i = 0, STATIONS - 1 do if infos[i].container then kept = kept + 2 ^ i end end
    rounds_wait = rounds_wait - step
    if rounds_wait <= 0 then own_rounds, rounds_wait = math.max(0, math.min(255, rounds)), ROUNDS_TIME end
    own_a = count(0) + count(1) * 32 + count(2) * 1024 + own_rounds * 32768
    own_b = count(3) + count(4) * 32 + kept * 1024
    share_a.update(step)
    share_b.update(step)
    here = present(step)
    if here then log_stores(infos) end
    if not here then pilot_a, pilot_b = nil, nil end
end

local function follow() return here and pilot_a and pilot_b and get_player_crew_index() ~= 0 end

-- Number and launcher of the pilot in place of the ones of this PC
function crew_weapons_station(i, info)
    if i < STATIONS and follow() then
        info["count"] = i < 3 and part(pilot_a, 32 ^ i, 32) or part(pilot_b, 32 ^ (i - 3), 32)
        info.container = part(pilot_b, 1024 * 2 ^ i, 2) == 1
    end
    return info
end

function crew_weapons_rounds(rounds)
    return follow() and part(pilot_a, 32768, 256) or rounds
end
