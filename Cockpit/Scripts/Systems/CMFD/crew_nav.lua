-- Waypoints shared between the two players, by Pipo. Loaded by nav.lua.
-- Each PC looks for changes in its own list and sends the whole waypoint. Each seat has its own set of values, so the two
-- never cross. The other PC answers with the number of the message (ACK), and only then the next waypoint goes.
dofile(LockOn_Options.script_path.."Systems/crew_sync_api.lua")

local POINTS = 100              -- waypoints, marks and airfields; the lines and areas of the HSD are not shared
local FIRST_AIRFIELD = 91       -- index in the list; each PC fills these with the airfields closest to where it started
local SCAN = 5                  -- points looked at in each update
local ANSWER_TIME = 5           -- s without the answer: send again
local CONFLICT_TIME = 2         -- s: both players changed the same point, the one of the pilot wins
local FIELDS = {"LAT", "LON", "ALT", "TIME", "OAPB", "OAPR", "OAPE"}

local function round(value) return math.floor(value + 0.5) end
local function within(value, max) return math.max(0, math.min(max, value)) end
local function seat() return get_player_crew_index() == 0 and 0 or 1 end

local lanes = {[0] = {}, {}}
for s, lane in pairs(lanes) do
    for _, name in ipairs(FIELDS) do lane[name] = get_param_handle("SYNC_WP"..s.."_"..name.."_TX") end
    lane.HEAD, lane.ACK = get_param_handle("SYNC_WP"..s.."_HEAD_TX"), get_param_handle("SYNC_WP"..s.."_ACK_TX")
    for _, h in pairs(lane) do h:set(0) end
end

-- Whole numbers from 0. Latitude and longitude in 1/1000 of a minute, what the pilot types; their last
-- bits go with the time, because a value is only exact up to 2^23.
local function encode(p)
    local lat, lon = within(round((p.lat + 90) * 60000), 10800000), within(round((p.lon + 180) * 60000), 21600000)
    return {
        LAT = math.floor(lat / 2), LON = math.floor(lon / 4),
        ALT = within(round(p.altitude or 0) + 10000, 200000), TIME = within(math.floor(p.time or 0), 1000000) * 8 + lat % 2 * 4 + lon % 4,
        OAPB = p.oap_brg and within(round(p.oap_brg * 10), 3600) + 1 or 0,
        OAPR = within(round(p.oap_rng or 0), 8000000), OAPE = within(round(p.oap_elev or 0) + 10000, 200000),
    }
end

local function same(a, b)
    if not a or not b then return a == b end
    for _, name in ipairs(FIELDS) do if a[name] ~= b[name] then return false end end
    return true
end

-- The values of one message can arrive apart: the head carries a sum of all of them
local function sum(r)
    local total = 0
    for i, name in ipairs(FIELDS) do total = total + r[name] * (2 * i + 1) end
    return total % 4999
end

local time = 0
local present = crew_watch()
local was_present = false
local known = {}                -- last record seen in each point of the list
local position, scanned = 1, false
local changed, edited_at = {}, {}
local queue = {}
local sending, sent_at          -- the message on the way
local number = 0
local answered

local function enqueue(index, again)
    for _, q in ipairs(queue) do
        if q.index == index then q.again = q.again and again return end
    end
    queue[#queue + 1] = {index = index, again = again}
end

local function look_for_changes()
    for _ = 1, SCAN do
        local point = nav_fyt_list[position]
        local record = point and point.lat and point.lon and encode(point) or nil
        if scanned and record and not same(record, known[position]) then
            changed[position], edited_at[position] = true, time
            enqueue(position, false)
        end
        known[position] = record
        position = position + 1
        if position > POINTS then position, scanned = 1, true end
    end
end

local function send(lane)
    if sending and lanes[1 - seat()].ACK:get() == sending.head then sending = nil end
    if sending then
        if time - sent_at < ANSWER_TIME then return end
        enqueue(sending.index, sending.again)
        sending = nil
    end
    local item = table.remove(queue, 1)
    local record = item and known[item.index]
    if not record then return end
    number = number % 7 + 1
    for _, name in ipairs(FIELDS) do lane[name]:set(record[name] + 1) end
    item.head = 1 + (item.index - 1) + (item.again and 100 or 0) + 200 * number + 1600 * sum(record)
    lane.HEAD:set(item.head)
    sending, sent_at = item, time
end

local function receive(lane)
    local head = lane.HEAD:get()
    if head <= 0 or head == answered then return end
    local record = {}
    for _, name in ipairs(FIELDS) do record[name] = lane[name]:get() - 1 end
    if math.floor((head - 1) / 1600) ~= sum(record) then return end     -- a part of it is still on the way
    answered = head
    lanes[seat()].ACK:set(head)

    local index = (head - 1) % 100 + 1
    local again = math.floor((head - 1) / 100) % 2 == 1
    if seat() == 0 then
        if again and changed[index] then return end
        if not again and edited_at[index] and time - edited_at[index] < CONFLICT_TIME then return enqueue(index, false) end
    end
    changed[index] = true
    if same(record, known[index]) then return end
    local bits = record.TIME % 8
    nav_set_waypoint(index, (record.LAT * 2 + math.floor(bits / 4)) / 60000 - 90, (record.LON * 4 + bits % 4) / 60000 - 180,
        record.ALT - 10000, math.floor(record.TIME / 8))
    local point = nav_fyt_list[index]
    if index >= FIRST_AIRFIELD then point.code = nav_airfield_code(point.lat_m, point.lon_m) end
    if record.OAPB > 0 then point.oap_brg, point.oap_rng, point.oap_elev = (record.OAPB - 1) / 10, record.OAPR, record.OAPE - 10000 end
    known[index] = encode(point)
    for i = #queue, 1, -1 do if queue[i].index == index then table.remove(queue, i) end end
    -- The WPT page of the UFCP reads the point again
    local shown = get_param_handle("UFCP_WPT_NUM_LAST")
    if shown:get() == index - 1 then shown:set(-1) end
end

-- Selected waypoint. It can be one that is still on the way.
local wanted, wanted_until
local fyt = crew_share("FYT", function() return nav_fyt end, function(value) wanted, wanted_until = value, time + 15 end)
local function update_fyt(step)
    fyt.update(step)
    if not wanted then return end
    if nav_fyt_list[wanted + 1] then nav_fyt, wanted = wanted, nil
    elseif time > wanted_until then wanted = nil end
end

local function update(step)
    time = time + step
    look_for_changes()
    local here = present(step)
    if here and not was_present and scanned then
        -- He has just arrived, or is back: everything changed so far. The pilot also sends his airfields.
        was_present, sending = true, nil
        for index = 1, POINTS do
            if index >= FIRST_AIRFIELD and seat() == 0 or index < FIRST_AIRFIELD and changed[index] then enqueue(index, true) end
        end
    elseif not here then
        was_present = false
    end
    if here then
        receive(lanes[1 - seat()])
        if was_present then send(lanes[seat()]) end
    end
    update_fyt(step)
end

-- The automatic change to the next waypoint is done by the pilot's PC only
function crew_nav_follower() return was_present and seat() == 1 end

local failed = false
function crew_nav_update(step)
    if failed then return end
    local ok, err = pcall(update, step)
    if not ok then      -- the navigation must go on without it
        failed, was_present = true, false
        if log and log.info then log.info("A-29B crew: waypoints not shared: "..tostring(err)) end
    end
end
