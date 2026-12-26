-- Switches of the rear cockpit, by Pipo. Each cockpit has its own levers; the aircraft obeys the last one that was moved.
-- The rear lever uses the cockpit argument of the front one + REAR_ARG and its own command, device_commands.REAR_SWITCH_<line
-- of the table>. The device receives it as the front command, and the param SW_REAR_<argument> tells which
-- lever moved last: 1 = the rear one.
-- Not here: canopy, stick, throttle, flaps and gear (one lever moves with the other) and the CMFDs (own commands in cmfds.lua).
-- Same arguments as in Cockpit_A-29B.EDM. New lines only at the end: the order gives the command numbers.
REAR_ARG = 1000
REAR_SWITCHES = {
    {951, "BFI_BRIGHT"}, {952, "AltPressureStd"}, {953, "AltPressureKnob"},
    {991, "IcePropeller"}, {992, "IceWindshield"}, {993, "IcePitotPri"}, {994, "IcePitotSec"},
    {941, "IntLightPnl"}, {942, "IntLightStorm"}, {943, "IntLightCsl"}, {944, "IntLightAlm"}, {945, "IntLightChart"}, {946, "IntLightNvg"},
    {931, "ExtLightSearch"}, {932, "ExtLightBeacon"}, {933, "ExtLightStrobe"}, {934, "ExtLightInfrared"},
    {935, "ExtLightNormal"}, {936, "ExtLightNav"}, {937, "ExtLightTaxi"}, {938, "ExtLightLng"},
    {871, "FuelHydBleed"}, {901, "TrimEmerAil"}, {902, "TrimEmerElev"}, {903, "AutoRudder"}, {891, "SeatAdj"}, {881, "EmerSpdBrk"},
    {841, "AviMdp1"}, {842, "AviMdp2"}, {843, "AviMst"}, {844, "AviSms"}, {845, "AviVuhf"},
    {831, "EnvTemp"}, {832, "EnvAC"}, {833, "EnvECS"}, {834, "EnvRecFan"},
    {822, "LndGearBeep"}, {823, "LndGearOvr"}, {801, "FuelMain"}, {802, "FuelAux"}, {803, "FuelXfr"}, {791, "EmerParkBrake"},
    {781, "Mass"}, {782, "LateArm"}, {811, "Salvo"}, {741, "EltOn"}, {742, "PicNavMan"}, {743, "PicNavSlave"},
    {761, "AudioNormal"}, {762, "AUDIO_COM1_VOL"}, {763, "AUDIO_COM2_VOL"}, {764, "AUDIO_COM3_VOL"}, {765, "AUDIO_COM4_VOL"},
    {766, "AUDIO_ADF_VOL"}, {767, "AUDIO_NAV_VOL"}, {768, "AUDIO_MSL_VOL"}, {769, "AUDIO_MKR_VOL"}, {770, "AUDIO_VOL"}, {771, "AUDIO_VOX"},
    {756, "ASICage"}, {755, "ASIAdjust"}, {491, "ClockSel"}, {492, "ClockCtrl"},
    {451, "UFCP_COM1"}, {452, "UFCP_COM2"}, {453, "UFCP_NAVAIDS"}, {454, "UFCP_A_G"}, {455, "UFCP_NAV"}, {456, "UFCP_A_A"},
    {457, "UFCP_BARO_RALT"}, {458, "UFCP_IDNT"}, {459, "UFCP_1"}, {460, "UFCP_2"}, {461, "UFCP_3"}, {462, "UFCP_4"},
    {463, "UFCP_5"}, {464, "UFCP_6"}, {465, "UFCP_7"}, {466, "UFCP_8"}, {467, "UFCP_9"}, {468, "UFCP_0"},
    {469, "UFCP_CLR"}, {470, "UFCP_ENTR"}, {471, "UFCP_CZ"}, {472, "UFCP_AIRSPD"}, {473, "UFCP_WARNRST"}, {474, "UFCP_UP"}, {475, "UFCP_DOWN"},
    {476, "UFCP_DAY_NIGHT"}, {477, "UFCP_RALT"}, {478, "UFCP_DVR"}, {479, "UFCP_EGI"}, {480, "UFCP_UFC"},
    {483, "UFCP_HUD_BRIGHT"}, {484, "UFCP_SBS_ADJUST"},
    {485, "UFCP_JOY_RIGHT"}, {486, "UFCP_JOY_LEFT"}, {487, "UFCP_JOY_UP"}, {488, "UFCP_JOY_DOWN"},
    {441, "WARNING_PRESS"}, {442, "CAUTION_PRESS"},
    {431, "AP_RP"}, {432, "AP_HDG"}, {433, "AP_ALT"}, {435, "AP_NAV"}, {436, "AP_APR"}, {437, "AP_GS"}, {438, "AP_ON"},
}
-- avSimplestRadio only knows the number of the front command: these two rear knobs send that one
REAR_SAME_COMMAND = {AUDIO_COM1_VOL = true, AUDIO_COM2_VOL = true}

local line = {}
for i, switch in ipairs(REAR_SWITCHES) do line[switch[2]] = i end

-- Command of the rear lever, from the name of the front one
function rear_switch_command(name)
    return device_commands["REAR_SWITCH_"..line[name]]
end

local moved_last = {}       -- argument of the front lever -> param

local function rear_moved_last(argument)
    local param = moved_last[argument]
    if not param then
        param = get_param_handle("SW_REAR_"..argument)
        moved_last[argument] = param
    end
    return param
end

-- What the aircraft obeys: position of the lever that was moved last. "argument" is the one of the front lever.
function switch_value(argument)
    if rear_moved_last(argument):get() == 1 then argument = argument + REAR_ARG end
    return get_cockpit_draw_argument_value(argument)
end

-- Position of the lever in the cockpit where this player sits, for the keys that move it (CREW_SEAT: crew.lua)
local crew_seat
local function in_rear_seat()
    crew_seat = crew_seat or get_param_handle("CREW_SEAT")
    return crew_seat:get() == 1
end

function own_switch_value(argument)
    return get_cockpit_draw_argument_value(in_rear_seat() and argument + REAR_ARG or argument)
end

local twin = {}             -- front command -> rear command

-- Moves the lever of the cockpit where this player sits
function move_own_switch(device, command, value)
    device:performClickableAction(in_rear_seat() and twin[command] or command, value, true)
end

-- Last call of a device script, after its SetCommand and post_initialize.
-- "heard": commands of another device that this script also listens to.
function install_rear_switches(device, heard)
    dofile(LockOn_Options.script_path.."REAR/REAR_defs.lua")
    if not REAR_CLICKS_INSTALLED then return end

    local front, argument_of = {}, {}
    for _, switch in ipairs(REAR_SWITCHES) do
        local command = device_commands[switch[2]]
        argument_of[command] = switch[1]
        if not REAR_SAME_COMMAND[switch[2]] then
            local rear = rear_switch_command(switch[2])
            twin[command], front[rear] = rear, command
        end
    end
    for _, name in ipairs(heard or {}) do device:listen_command(rear_switch_command(name)) end

    local set_command, initialize = SetCommand, post_initialize
    local start_positions       -- front levers moved by post_initialize
    local quiet = false         -- the rear lever is only following them

    function SetCommand(command, value)
        local front_command = front[command]
        if front_command then
            if quiet then return end
            rear_moved_last(argument_of[front_command]):set(1)
            return set_command(front_command, value)
        end
        local argument = argument_of[command]
        if argument then
            if start_positions and twin[command] then start_positions[command] = value end
            rear_moved_last(argument):set(0)
        end
        return set_command(command, value)
    end

    function post_initialize()
        start_positions = {}
        if initialize then initialize() end
        local positions = start_positions
        start_positions = nil
        quiet = true
        for command, value in pairs(positions) do device:performClickableAction(twin[command], value, true) end
        quiet = false
    end
end
