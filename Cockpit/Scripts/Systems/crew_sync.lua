-- Shares the laser code between the players in one aircraft, by Pipo.
-- The device class A29B::avSyncDevice (bin/A29B_sync.dll, source in SYNC/src) sends the SYNC_* params through the crew
-- synchronisation of DCS. Without the DLL, or if it finds a different DCS, SYNC_STATE is not 1 and this script does nothing.
dofile(LockOn_Options.script_path.."FLIR/flir_config.lua")

local STEP = 0.1
make_default_activity(STEP)

local CONFLICT_TIME = 1     -- s: both players changed the code in this time, the one of the pilot wins
local CONFIRM_TIME = 1      -- s after any change: the pilot's copy sends the code in use once more, so both always end equal
local APPLY_TIME = 1        -- s for flir.lua to accept a received code

get_param_handle("SYNC_CONFIG"):set("LASER,0,4095,4096")    -- NAME,min,max,steps: the DLL reads it after this script loads

local sync_state = get_param_handle("SYNC_STATE")
local shared = get_param_handle("SYNC_LASER_TX")            -- 0 = no code yet
local received = get_param_handle("SYNC_LASER_RX")
local received_count = get_param_handle("SYNC_LASER_N")
local code_now = get_param_handle("FLIR_LASER_CODE")
local code_request = get_param_handle("FLIR_LASER_CODE_SET")

shared:set(0)

local time = 0
local known                 -- code that both players have, as far as this aircraft copy knows
local seen = 0
local changed_at = -10      -- last change made on this PC
local waiting_until         -- a received code was requested and flir.lua has not taken it yet
local replaced              -- code in use when that request was made
local confirm_at            -- only on the pilot's PC

local function say(text)
    if log and log.info then log.info("A-29B crew: "..text) end
end

local function is_pilot() return get_player_crew_index() == 0 end

local function check_received()
    if received_count:get() == seen then return end
    seen = received_count:get()
    local code = math.floor(received:get() + 0.5)
    if not flir_laser_code_valid(string.format("%04.0f", code)) then return end
    if is_pilot() and code ~= known and time - changed_at < CONFLICT_TIME then
        say(string.format("laser code %d refused, the pilot has just set %d", code, known))
    else
        if code ~= known then say(string.format("laser code %d received", code)) end
        known = code
        if code_now:get() ~= code then
            code_request:set(code)
            waiting_until, replaced = time + APPLY_TIME, code_now:get()
        end
    end
end

function update()
    if sync_state:get() ~= 1 then return end
    time = time + STEP
    local count = seen
    check_received()
    if is_pilot() and seen ~= count then confirm_at = time + CONFIRM_TIME end

    local code = code_now:get()
    if not known then
        -- A player who joins later must take the code in use and not send the default one: only the pilot sends it
        known = code
        if is_pilot() then shared:set(code) end
    elseif waiting_until and (code == known or code == replaced) then
        if code == known or time > waiting_until then known, waiting_until = code, nil end
    elseif code ~= known then
        known, changed_at, waiting_until = code, time, nil
        shared:set(code)
        if is_pilot() then confirm_at = time + CONFIRM_TIME end
        say(string.format("laser code %d sent", code))
    end

    -- 0 in one update and the code in the next one: a value that does not change is not sent
    if confirm_at and not waiting_until and time > confirm_at then
        if shared:get() ~= 0 then
            shared:set(0)
        else
            shared:set(known)
            confirm_at = nil
        end
    end
end

need_to_be_closed = false
