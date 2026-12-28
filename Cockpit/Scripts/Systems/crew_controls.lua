-- Throttle, stick and pedals with two players, by Pipo. Used by crew_sync.lua.
-- Only the player who has the control of the aircraft moves them; the PC of the other one follows him: flight model, engine
-- sound, EICAS and the levers in the cockpit. J (request aircraft control) turns it around.
-- A29B_EFM.dll writes EFM_CTL_* and reads CREW_FOLLOW and CREW_CTL_*.
local crew_control = get_param_handle("CREW_CONTROL")   -- crew.lua: seat that has the control
local follow = get_param_handle("CREW_FOLLOW")          -- 1 = the other player flies
local present = crew_watch()

local REPEAT = 2        -- s: a value that did not change is sent again, for a player who has just joined
local BLANK_TIME = 0.1  -- s with "no value" before that
local LIMIT = 6         -- s without anything from the other player: use the own controls again

local function control(name, low, high, steps)
    return {
        low = low, high = high, steps = steps,
        own = get_param_handle("EFM_CTL_"..name),
        other = get_param_handle("CREW_CTL_"..name),    -- 0 = none, else value - low + 1
        shared = get_param_handle("SYNC_CTL_"..name.."_TX"),        -- step + 1, 0 = no value. The DLL also writes what it receives here
        count = get_param_handle("SYNC_CTL_"..name.."_N"),
        still = 0,
    }
end
local controls = {control("THROTTLE", 0, 1, 200), control("PITCH", -1, 1, 400), control("ROLL", -1, 1, 400), control("YAW", -1, 1, 400)}

local time, heard_at, count_before, following = 0, -100, nil, false

local function say(text)
    if log and log.info then log.info("A-29B crew: "..text) end
end

local function send(c, step)
    local value = math.floor((c.own:get() - c.low) / (c.high - c.low) * c.steps + 0.5)
    value = math.max(0, math.min(c.steps, value)) + 1
    c.still = value == c.last and c.still + step or 0
    c.last = value
    if c.still > REPEAT + BLANK_TIME then c.still = 0 end
    c.shared:set(c.still > REPEAT and 0 or value)
end

local function release()
    for _, c in ipairs(controls) do c.other:set(0) end
end

function crew_controls_update(step)
    time = time + step
    local count = 0
    for _, c in ipairs(controls) do count = count + c.count:get() end
    if count_before and count ~= count_before then heard_at = time end
    count_before = count

    local here = present(step)
    local mine = crew_control:get() == get_player_crew_index()
    local other_flies = here and not mine and time - heard_at < LIMIT
    if other_flies ~= following then
        following = other_flies
        follow:set(following and 1 or 0)
        say(following and "controls: following the other player" or "controls: mine")
        if not following then release() end
    end
    if following then
        for _, c in ipairs(controls) do
            local value = math.floor(c.shared:get() + 0.5) - 1
            if value >= 0 then c.other:set(value / c.steps * (c.high - c.low) + 1) end      -- "no value": keep the last one
        end
    elseif here and mine then
        for _, c in ipairs(controls) do send(c, step) end
    end
end
