-- One position for each switch in the two cockpits, by Pipo. Loaded by crew.lua.
-- In the real aircraft each cockpit has its own switches. Here the switch of the other cockpit moves too, also on the PC of
-- the other player, so the two never ask the aircraft for different things.
-- Not here: buttons, UFCP, volumes, brightness and interior lights, which belong to each seat.
dofile(LockOn_Options.script_path.."Systems/crew_sync_api.lua")

local ON_OFF = {0, 1}
local THREE = {-1, 0, 1}
local function steps(count, size) local t = {} for i = 1, count do t[i] = (i - 1) * size end return t end

-- One shared value for each group: SWITCH_A to SWITCH_C in crew_sync_api.lua. {name in REAR_SWITCHES, device, positions}
local GROUPS = {
    A = {
        {"IcePropeller", "ICEPROT", ON_OFF}, {"IcePitotPri", "ICEPROT", ON_OFF}, {"IcePitotSec", "ICEPROT", ON_OFF},
        {"EnvAC", "ENVIRON", ON_OFF}, {"EnvECS", "ENVIRON", ON_OFF}, {"EnvRecFan", "ENVIRON", ON_OFF},
        {"AviMdp1", "ELECTRIC_SYSTEM", ON_OFF}, {"AviMdp2", "ELECTRIC_SYSTEM", ON_OFF}, {"AviMst", "ELECTRIC_SYSTEM", ON_OFF},
        {"AviSms", "ELECTRIC_SYSTEM", ON_OFF}, {"AviVuhf", "ELECTRIC_SYSTEM", ON_OFF}, {"FuelMain", "FUEL", ON_OFF},
        {"ExtLightSearch", "EXTLIGHTS", ON_OFF}, {"ExtLightBeacon", "EXTLIGHTS", ON_OFF}, {"ExtLightStrobe", "EXTLIGHTS", ON_OFF},
        {"ExtLightInfrared", "EXTLIGHTS", ON_OFF}, {"ExtLightNav", "EXTLIGHTS", ON_OFF}, {"ExtLightLng", "EXTLIGHTS", ON_OFF},
    },
    B = {
        {"IceWindshield", "ICEPROT", THREE}, {"FuelHydBleed", "ENGINE", THREE}, {"AutoRudder", "AVIONICS", THREE},
        {"EmerSpdBrk", "EXTANIM", THREE}, {"FuelXfr", "FUEL", THREE}, {"EmerParkBrake", "BRAKES", THREE},
        {"Mass", "WEAPON_SYSTEM", THREE}, {"LateArm", "WEAPON_SYSTEM", THREE}, {"EltOn", "EXTANIM", THREE},
        {"PicNavSlave", "EXTANIM", THREE}, {"ExtLightNormal", "EXTLIGHTS", THREE}, {"ExtLightTaxi", "EXTLIGHTS", THREE},
    },
    C = {{"FuelAux", "FUEL", steps(4, 0.25)}, {"EnvTemp", "ENVIRON", steps(21, 0.05)}},
}
local MOVE_TIME = 1         -- s for a lever moved from here to arrive
local START_TIME = 2        -- s after the start: the scripts put the switches in place

local argument_of = {}
for _, switch in ipairs(REAR_SWITCHES) do argument_of[switch[2]] = switch[1] end

local time = 0

-- Index of the position nearest to the lever
local function read(switch, lever)
    local value = get_cockpit_draw_argument_value(switch.argument + lever * REAR_ARG)
    local best, distance = 1, math.huge
    for i, position in ipairs(switch.positions) do
        local d = math.abs(position - value)
        if d < distance then best, distance = i, d end
    end
    return best
end

local function move(switch, lever, position)
    local command = lever == 1 and rear_switch_command(switch.name) or device_commands[switch.name]
    GetDevice(devices[switch.device]):performClickableAction(command, switch.positions[position], true)
    switch.moving[lever] = time + MOVE_TIME
end

-- A lever counts as moved when it is seen twice in the same new position: before that it may be on its way
local function look(switch)
    for lever = 0, 1 do
        local position = read(switch, lever)
        if switch.moving[lever] and (position == switch.now or time > switch.moving[lever]) then switch.moving[lever] = nil end
        if not switch.moving[lever] and position ~= switch.now and position == switch.last[lever] then
            switch.now = position
            if read(switch, 1 - lever) ~= position then move(switch, 1 - lever, position) end
        end
        switch.last[lever] = position
    end
end

local groups = {}
for name, list in pairs(GROUPS) do
    local group = {}
    for i, s in ipairs(list) do
        group[i] = {name = s[1], device = s[2], positions = s[3], argument = argument_of[s[1]], moving = {}, last = {}}
    end
    group.item = crew_share("SWITCH_"..name, function()
        local code, unit = 0, 1
        for _, switch in ipairs(group) do
            code = code + (switch.now - 1) * unit
            unit = unit * #switch.positions
        end
        return code
    end, function(code)
        for _, switch in ipairs(group) do
            local position = code % #switch.positions + 1
            code = math.floor(code / #switch.positions)
            if position ~= switch.now then
                switch.now = position
                for lever = 0, 1 do move(switch, lever, position) end
            end
        end
    end)
    groups[#groups + 1] = group
end

local started, failed = false, false
local function update(step)
    time = time + step
    if time < START_TIME then return end
    for _, group in ipairs(groups) do
        for _, switch in ipairs(group) do
            if not started then
                switch.now = read(switch, 0)
                if read(switch, 1) ~= switch.now then move(switch, 1, switch.now) end
            end
            look(switch)
        end
        group.item.update(step)
    end
    started = true
end

function update_crew_switches(step)
    if failed or not REAR_CLICKS_INSTALLED then return end
    local ok, err = pcall(update, step)
    if not ok then
        failed = true
        if log and log.info then log.info("A-29B crew: switches not shared: "..tostring(err)) end
    end
end
