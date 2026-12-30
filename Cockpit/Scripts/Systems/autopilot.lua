dofile(LockOn_Options.script_path.."command_defs.lua")
dofile(LockOn_Options.script_path.."REAR/REAR_switches.lua")
dofile(LockOn_Options.script_path.."Systems/electric_system_api.lua")
dofile(LockOn_Options.script_path.."functions.lua")
dofile(LockOn_Options.script_path.."Systems/avionics_api.lua")
dofile(LockOn_Options.script_path.."Systems/crew_sync_api.lua")

startup_print("autopilot: load")

local dev = GetSelf()

local update_time_step = 0.02 --update will be called 50 times per second
make_default_activity(update_time_step)

local sensor_data = get_base_data()


function post_initialize()
    startup_print("autopilot: postinit start")
    local birth = LockOn_Options.init_conditions.birth_place

    if birth=="GROUND_HOT" then
        -- dev:performClickableAction(device_commands.EnvTemp, 0.5, true)
    elseif birth=="AIR_HOT" then
    elseif birth=="GROUND_COLD" then
    end
    startup_print("autopilot: postinit end")
end

local ap_on = false
local ap_rp = false
local ap_hdg = false
local ap_alt = false
local ap_nav = false
local ap_apr = false
local ap_gs = false

local AP_RP = get_param_handle("AP_RP")
local AP_HDG = get_param_handle("AP_HDG")
local AP_ALT = get_param_handle("AP_ALT")
local AP_TEST = get_param_handle("AP_TEST")
local AP_NAV = get_param_handle("AP_NAV")
local AP_APR = get_param_handle("AP_APR")
local AP_GS = get_param_handle("AP_GS")
local AP_ON = get_param_handle("AP_ON")
local AP_HDG_ERR = get_param_handle("AP_HDG_ERR")
local AP_LAT_ACTIVE = get_param_handle("AP_LAT_ACTIVE")
local AP_LAT_BANK_DEG = get_param_handle("AP_LAT_BANK_DEG")
local AP_GS_ACTIVE = get_param_handle("AP_GS_ACTIVE")
local AP_GS_PITCH_DEG = get_param_handle("AP_GS_PITCH_DEG")
local ADHSI_HDG_SEL = get_param_handle("ADHSI_HDG_SEL")
local CMFD_NAV_FYT_DTK_BRG = get_param_handle("CMFD_NAV_FYT_DTK_BRG")
local CMFD_NAV_FYT_VALID = get_param_handle("CMFD_NAV_FYT_VALID")
local NAV_ILS_LOC_VALID = get_param_handle("NAV_ILS_LOC_VALID")
local NAV_ILS_LOC_DEV = get_param_handle("NAV_ILS_LOC_DEV")
local NAV_ILS_GS_VALID = get_param_handle("NAV_ILS_GS_VALID")
local NAV_ILS_GS_DEV = get_param_handle("NAV_ILS_GS_DEV")

-- Lights: 0 off, 1 yellow (armed, or on the way), 2 green (there). For AP: 1 red (on without a mode), 2 green.
-- The arguments of the cockpit model are in mainpanel_init.lua.
local LIGHTS = {}
for _, name in ipairs({"RP", "HDG", "ALT", "NAV", "APR", "GS", "ON"}) do
    LIGHTS[name] = {first = get_param_handle("AP_LT_" .. name .. "_1"), green = get_param_handle("AP_LT_" .. name .. "_2"),
        there = false, time = 0}
end

local LIGHT_DELAY = 0.5     -- s inside the limit before the green light
local alt_target            -- m, altitude that the EFM holds (S.ap_target_alt in A29B_EFM.cpp)

-- No light without electrical power
local function set_light(name, state)
    if not get_elec_emergency_ok() then state = 0 end
    LIGHTS[name].first:set(state == 1 and 1 or 0)
    LIGHTS[name].green:set(state == 2 and 1 or 0)
end

-- error: distance to what the mode looks for, nil when it has nothing to follow. It gets there below "near" and leaves above "far".
local function mode_light(name, selected, error, near, far)
    local light = LIGHTS[name]
    if not (selected and ap_on and error) or math.abs(error) > far then
        light.there, light.time = false, 0
    elseif math.abs(error) < near then
        light.time = light.time + update_time_step
        if light.time >= LIGHT_DELAY then light.there = true end
    elseif not light.there then
        light.time = 0
    end
    set_light(name, selected and (light.there and 2 or 1) or 0)
end

local function update_lights(hdg_err, nav_err)
    local _, altitude = sensor_data.getSelfCoordinates()
    local alt_err = alt_target and altitude - alt_target
    -- Passing through the altitude is not holding it
    if alt_err and not LIGHTS.ALT.there and math.abs(sensor_data.getVerticalVelocity()) > 1.5 then alt_err = 20 end

    mode_light("HDG", ap_hdg, hdg_err, 2, 5)
    mode_light("NAV", ap_nav, nav_err, 2, 5)
    mode_light("ALT", ap_alt, alt_err, 15, 40)
    mode_light("APR", ap_apr, NAV_ILS_LOC_VALID:get() > 0.5 and NAV_ILS_LOC_DEV:get() or nil, 0.25, 0.5)
    mode_light("GS", ap_gs, NAV_ILS_GS_VALID:get() > 0.5 and NAV_ILS_GS_DEV:get() or nil, 0.25, 0.5)
    set_light("RP", ap_rp and 2 or 0)       -- holds the present attitude: nothing to look for
    local any_mode = ap_rp or ap_hdg or ap_alt or ap_nav or ap_apr or ap_gs
    set_light("ON", ap_on and (any_mode and 2 or 1) or 0)
end

local function clamp_num(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi else return v end
end

local EFM_FAIL_AP = get_param_handle("EFM_FAIL_AP")

-- Two players: the modes are the same in both seats. Only the PC of the player who has the control
-- steers the aircraft; the other one is ready to go on when the control changes.
local command_efm
local function bit(on, value) return on and value or 0 end
local crew_ap = crew_share("AP", function()
    return bit(ap_on, 1) + bit(ap_rp, 2) + bit(ap_hdg, 4) + bit(ap_alt, 8) + bit(ap_nav, 16) + bit(ap_apr, 32) + bit(ap_gs, 64)
end, function(all)
    local function has(value) return math.floor(all / value) % 2 == 1 end
    ap_on, ap_rp, ap_hdg, ap_alt, ap_nav, ap_apr, ap_gs = has(1), has(2), has(4), has(8), has(16), has(32), has(64)
    command_efm()
end)

function update()
    crew_ap.update(update_time_step)
    if ap_on and EFM_FAIL_AP:get() == 1 then
        ap_on = false
        dispatch_action(nil, 408)       -- iCommandPlaneStabCancel
    end

    AP_RP:set(ap_rp and 1 or 0)
    AP_HDG:set(ap_hdg and 1 or 0)
    AP_ALT:set(ap_alt and 1 or 0)
    AP_NAV:set(ap_nav and 1 or 0)
    AP_APR:set(ap_apr and 1 or 0)
    AP_GS:set(ap_gs and 1 or 0)
    AP_ON:set(ap_on and 1 or 0)

    -- Shortest-turn signed heading error for ADHSI Heading Bug
    local cur_hdg = get_avionics_hdg()
    local sel_hdg = ADHSI_HDG_SEL:get()
    local hdg_err = (sel_hdg - cur_hdg + 540.0) % 360.0 - 180.0
    AP_HDG_ERR:set(hdg_err)
    local nav_err
    if CMFD_NAV_FYT_VALID:get() > 0.5 then nav_err = (CMFD_NAV_FYT_DTK_BRG:get() - cur_hdg + 540.0) % 360.0 - 180.0 end
    update_lights(hdg_err, nav_err)

    -- Unified lateral steering command (HDG / NAV Waypoint / APR ILS Localizer)
    local lat_active = 0
    local bank_deg   = 0.0
    if ap_on then
        if ap_hdg then
            lat_active = 1
            bank_deg   = clamp_num(hdg_err * 1.2, -25.0, 25.0)
        elseif ap_nav and nav_err then
            lat_active = 1
            bank_deg   = clamp_num(nav_err * 1.2, -25.0, 25.0)
        elseif ap_apr and NAV_ILS_LOC_VALID:get() > 0.5 then
            lat_active = 1
            bank_deg   = clamp_num(NAV_ILS_LOC_DEV:get() * 22.0, -20.0, 20.0)
        end
    end
    AP_LAT_ACTIVE:set(lat_active)
    AP_LAT_BANK_DEG:set(bank_deg)

    -- ILS Glideslope pitch coupling when AP ON + GS + valid glideslope
    if ap_on and ap_gs and NAV_ILS_GS_VALID:get() > 0.5 then
        AP_GS_ACTIVE:set(1)
        AP_GS_PITCH_DEG:set(-3.0 + clamp_num(NAV_ILS_GS_DEV:get() * 8.0, -6.0, 6.0))
    else
        AP_GS_ACTIVE:set(0)
        AP_GS_PITCH_DEG:set(0.0)
    end
end

local iCommandPlaneStabTangBank = 386
local iCommandPlaneStabHbar = 389
local iCommandPlaneStabCancel = 408
local iCommandPlaneAutopilotOverrideOn = 427
local iCommandPlaneAutopilotOverrideOff = 428


-- Tells the flight model what to hold
function command_efm()
    if ap_on then
        if ap_alt then
            dispatch_action(nil, iCommandPlaneStabHbar)
            local _, altitude = sensor_data.getSelfCoordinates()
            alt_target = altitude           -- the EFM takes the present altitude too
        elseif ap_rp or ap_hdg or ap_nav or ap_apr or ap_gs then dispatch_action(nil, iCommandPlaneStabTangBank)
        else dispatch_action(nil, iCommandPlaneStabCancel)
        end
    else
        dispatch_action(nil, iCommandPlaneStabCancel)
    end
end

dev:listen_command(device_commands.AP_RP)
dev:listen_command(device_commands.AP_HDG)
dev:listen_command(device_commands.AP_ALT)
dev:listen_command(device_commands.AP_TEST)
dev:listen_command(device_commands.AP_NAV)
dev:listen_command(device_commands.AP_APR)
dev:listen_command(device_commands.AP_GS)
dev:listen_command(device_commands.AP_ON)
dev:listen_command(Keys.APOvrd)
dev:listen_command(Keys.APDisengage)


function SetCommand(command,value)
    debug_message_to_user("autopilot: command "..tostring(command).." = "..tostring(value))
    
    if command == device_commands.AP_RP and value == 1 then
        if ap_rp then 
            ap_rp = false
        else
            ap_rp = true
            ap_hdg = false
            ap_alt = false
            ap_nav = false
            ap_apr = false
            ap_gs = false
        end
    elseif command == device_commands.AP_HDG and value == 1 then
        if ap_hdg then
            ap_hdg = false
        else
            ap_rp = false
            ap_hdg = true
            ap_nav = false
            ap_apr = false
        end
    elseif command == device_commands.AP_ALT and value == 1 then
        if ap_alt then
            ap_alt = false
        else
            ap_rp = false
            ap_alt = true
            ap_gs = false
        end
    elseif command == device_commands.AP_NAV and value == 1 then
        if ap_nav then
            ap_nav = false
        else
            ap_rp = false
            ap_hdg = false
            ap_nav = true
            ap_apr = false
        end
    elseif command == device_commands.AP_APR and value == 1 then
        if ap_apr then
            ap_apr = false
        else
            ap_rp = false
            ap_hdg = false
            ap_nav = false
            ap_apr = true
        end
    elseif command == device_commands.AP_GS and value == 1 then
        if ap_gs then
            ap_gs = false
        else
            ap_rp = false
            ap_alt = false
            ap_gs = true
        end
    elseif command == device_commands.AP_ON and value == 1 then
        if ap_on then
            ap_on = false
        else
            ap_on = EFM_FAIL_AP:get() ~= 1
        end
        -- dev:performClickableAction(device_commands.EngineStart, 0, true)
    elseif command == Keys.APDisengage and value == 1 then
        ap_on = false
    elseif command == Keys.APOvrd and value == 1 then
        dispatch_action(nil, iCommandPlaneAutopilotOverrideOn)
    elseif command == Keys.APOvrd and value == 0 then
        dispatch_action(nil, iCommandPlaneAutopilotOverrideOff)
    end

    command_efm()
end


startup_print("autopilot: load end")
install_rear_switches(dev)

need_to_be_closed = false -- close lua state after initialization


