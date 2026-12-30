-- Tones of the radar warning receiver, run by alarm.lua, in their own channel so the voice alarms are still heard.
-- A radar locked on us: lock tone. A radar guiding a missile: launch tone, which replaces the lock tone.
-- A radar that was not there before: one short tone, not played over the other two.
-- The lock and launch tones stop by themselves STOP_TIME after the threat ends, or at once when the pilot presses the WARNING button.
-- After the button they return only with a worse threat, or with a new one after the last is gone.
local RWR_ON = get_param_handle("RWR_ON")
local MAX_THREATS = 16      -- MaxThreats of Systems/rwr.lua
local MIN_VOLUME = 0.4      -- the VOLUME knob cannot silence them
local STOP_TIME = 1         -- s without the threat before its tone stops
local GONE_TIME = 3         -- s without the threat before it counts as a new one, after the WARNING button
local FORGET_TIME = 30      -- s without a radar before it counts as a new one, longer than the turn of a search antenna

local contacts = {}
for i = 1, MAX_THREATS do
    contacts[i] = {
        signal = get_param_handle(string.format("RWR_CONTACT_%02d_SIGNAL", i)),
        power = get_param_handle(string.format("RWR_CONTACT_%02d_POWER", i)),
        unit = get_param_handle(string.format("RWR_CONTACT_%02d_UNIT_TYPE", i)),
    }
end

-- By threat level. time: length of the sound; without it, the sound itself says when it ends.
-- DCS's own lock sound (LockNewUS) was not heard in the game, so this one is ours.
local tones = {
    [2] = {sound = "Aircrafts/A-29B/ToneRwrLock", time = 1.0},
    [3] = {sound = "Aircrafts/Cockpits/RWR/LaunchWarningUS"},
}
local new_contact = {sound = "Aircrafts/A-29B/ToneRwrNew"}
local sounding = 0          -- level of the tone being played
local silenced = 0          -- level the pilot has silenced
local gone, fading, left = 0, 0, 0

function alarm_rwr_init()
    local host = create_sound_host("COCKPIT_RWR", "HEADPHONES", 0, 0, 0)
    for _, tone in pairs(tones) do tone.snd = host:create_sound(tone.sound) end
    new_contact.snd = host:create_sound(new_contact.sound)
end

-- A contact without a unit is not a threat: the EW page (Systems/CMFD/ew.lua) does not show it either
-- Returns the threat level and the number of radars of each unit type
local function read_contacts()
    local level, seen = 0, {}
    for _, c in ipairs(contacts) do
        local signal, power, unit = c.signal:get(), c.power:get(), c.unit:get()
        local valid = type(power) == "number" and power > 0 and unit ~= nil and unit ~= "" and unit ~= 0
        if valid then
            seen[unit] = (seen[unit] or 0) + 1
            if type(signal) == "number" then level = math.max(level, signal) end
        end
    end
    return level >= 3 and 3 or level >= 2 and 2 or 0, seen
end

-- Counted by unit type, because a radar may change its place in the list
local known = {}            -- unit type: count = radars already announced, missing = s with fewer than that
local function new_radar(seen, dt)
    local new = false
    for unit, count in pairs(seen) do
        local k = known[unit] or {count = 0, missing = 0}
        known[unit] = k
        if count > k.count then k.count, new = count, true end
    end
    for unit, k in pairs(known) do
        local count = seen[unit] or 0
        k.missing = count < k.count and k.missing + dt or 0
        if k.missing > FORGET_TIME then
            k.count, k.missing = count, 0
            if count == 0 then known[unit] = nil end
        end
    end
    return new
end

local function play(snd)
    snd:stop()
    snd:update(nil, MIN_VOLUME + (1 - MIN_VOLUME) * switch_value(770), nil)
    snd:play_once()
end

local function set_tone(level)
    if level == sounding then return end
    if tones[sounding] then tones[sounding].snd:stop() end
    if tones[level] then new_contact.snd:stop() end
    sounding, left = level, 0
end

-- The WARNING light flashes with the launch tone (alarm.lua)
function alarm_rwr_launch()
    return sounding >= 3
end

function alarm_rwr_silence()
    silenced = math.max(silenced, sounding)
    set_tone(0)
end

function alarm_rwr_update(dt)
    if RWR_ON:get() ~= 1 then
        silenced, known = 0, {}
        return set_tone(0)
    end

    local level, seen = read_contacts()
    gone = level < silenced and gone + dt or 0
    if gone > GONE_TIME then silenced = level end
    fading = level < sounding and fading + dt or 0
    if level > silenced and level > sounding then
        set_tone(level)
    elseif fading > STOP_TIME then
        set_tone(level > silenced and level or 0)
    end

    local new = new_radar(seen, dt)
    local tone = tones[sounding]
    if not tone then
        if new then play(new_contact.snd) end
        return
    end
    left = left - dt
    if left <= 0 and (tone.time or not tone.snd:is_playing()) then
        play(tone.snd)
        left = tone.time or 0.1
    end
end
