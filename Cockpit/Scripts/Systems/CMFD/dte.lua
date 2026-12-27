dofile(LockOn_Options.script_path.."CMFD/CMFD_DTE_ID_defs.lua")

local DTE_TEXT = get_param_handle("CMFD_DTE_TEXT")

local DTE_FORMAT = get_param_handle("CMFD_DTE_FORMAT")
local DTE_DVR_STATE = get_param_handle("CMFD_DTE_DVR_STATE")
local DTE_MPD_STATE = get_param_handle("CMFD_DTE_MPD_STATE")
local DTE_DB_STATE = get_param_handle("CMFD_DTE_DB_STATE")
local DTE_PROG_STATE = get_param_handle("CMFD_DTE_PROG_STATE")
local DTE_INV_STATE = get_param_handle("CMFD_DTE_INV_STATE")
local DTE_HSD_STATE = get_param_handle("CMFD_DTE_HSD_STATE")
local DTE_SIM_INV_STATE = get_param_handle("CMFD_DTE_SIM_INV_STATE")
local DTE_MSMD_STATE = get_param_handle("CMFD_DTE_MSMD_STATE")

local DTE_MPD_BLINK = get_param_handle("CMFD_DTE_MPD_BLINK")
local DTE_DB_BLINK = get_param_handle("CMFD_DTE_DB_BLINK")
local DTE_PROG_BLINK = get_param_handle("CMFD_DTE_PROG_BLINK")
local DTE_INV_BLINK = get_param_handle("CMFD_DTE_INV_BLINK")
local DTE_HSD_BLINK = get_param_handle("CMFD_DTE_HSD_BLINK")
local DTE_SIM_INV_BLINK = get_param_handle("CMFD_DTE_SIM_INV_BLINK")
local DTE_MSMD_BLINK = get_param_handle("CMFD_DTE_MSMD_BLINK")

local UFCP_LMT_MAX_G = get_param_handle("UFCP_LMT_MAX_G")
local UFCP_LMT_MIN_VEL = get_param_handle("UFCP_LMT_MIN_VEL")
local UFCP_LMT_MAX_VEL = get_param_handle("UFCP_LMT_MAX_VEL")
local UFCP_LMT_MAX_AOA = get_param_handle("UFCP_LMT_MAX_AOA")
local UFCP_LMT_MAX_AOA_FLAPS = get_param_handle("UFCP_LMT_MAX_AOA_FLAPS")
local UFCP_LMT_MAX_MACH = get_param_handle("UFCP_LMT_MAX_MACH")

local UFCP_DAH_BARO = get_param_handle("UFCP_DAH_BARO")
local UFCP_DAH_RALT = get_param_handle("UFCP_DAH_RALT")

local UFCP_WS = get_param_handle("UFCP_WS")

local EICAS_FUEL_JOKER = get_param_handle("EICAS_FUEL_JOKER")

-- TODO get bingo and hmpt from UFCP FUEL
local UFCP_FUEL_BINGO = get_param_handle("UFCP_FUEL_BINGO")
local UFCP_FUEL_HMPT = get_param_handle("UFCP_FUEL_HMPT")

-- When setting it to the DTC file path, the other systems will try to read their files
local UFCP_COM1_DTC_READ = get_param_handle("UFCP_COM1_DTC_READ")
local UFCP_COM2_DTC_READ = get_param_handle("UFCP_COM2_DTC_READ")
local UFCP_NAVAIDS_DTC_ADF_READ = get_param_handle("UFCP_NAVAIDS_DTC_ADF_READ")
local UFCP_NAVAIDS_DTC_VOR_READ = get_param_handle("UFCP_NAVAIDS_DTC_VOR_READ")
local UFCP_XPDR_DTC_READ = get_param_handle("UFCP_XPDR_DTC_READ")
local CMFD_NAV_DTC_CNTLINE_READ = get_param_handle("CMFD_NAV_DTC_CNTLINE_READ")
local CMFD_NAV_DTC_WAYPOINT_READ = get_param_handle("CMFD_NAV_DTC_WAYPOINT_READ")
local CMFD_NAV_DTC_FLTAREA_READ = get_param_handle("CMFD_NAV_DTC_FLTAREA_READ")
local CMFD_NAV_DTC_AVDAREA_READ = get_param_handle("CMFD_NAV_DTC_AVDAREA_READ")
UFCP_COM1_DTC_READ:set("")
UFCP_COM2_DTC_READ:set("")
UFCP_NAVAIDS_DTC_ADF_READ:set("")
UFCP_NAVAIDS_DTC_VOR_READ:set("")
UFCP_XPDR_DTC_READ:set("")
CMFD_NAV_DTC_CNTLINE_READ:set("")
CMFD_NAV_DTC_WAYPOINT_READ:set("")
CMFD_NAV_DTC_FLTAREA_READ:set("")
CMFD_NAV_DTC_AVDAREA_READ:set("")

local mission = ""
local pilot = ""
local copilot = ""
local dtcid = ""

local format = CMFD_DTE_FORMAT_IDS.DTE

local dvr_state = CMFD_DTE_DVR_STATE_IDS.DTE
local mpd_state = CMFD_DTE_STATE_IDS.UNLOADED
local db_state = CMFD_DTE_STATE_IDS.UNLOADED
local prog_state = CMFD_DTE_STATE_IDS.UNLOADED
local inv_state = CMFD_DTE_STATE_IDS.LOADED
local hsd_state = CMFD_DTE_STATE_IDS.UNLOADED
local sim_inv_state = CMFD_DTE_STATE_IDS.UNLOADED
local msmd_state = CMFD_DTE_STATE_IDS.UNLOADED

local mission_dir

-- TESTING
--local terrainVersion          = get_terrain_related_data("edterrainVersion") or 3.0
local theatre
local terrainAirdromes = get_terrain_related_data("Airdromes") or {};
--local terrain_path = get_terrain_related_data("KNEEBOARD") or "none"
--local user_path    = lfs.writedir().."Mission"
--local unit_name    = get_aircraft_type()

-- INV: Selected or loading
-- BOXED: Loaded
-- BLINKING: Failed
-- NORMAL: Ready to load
-- BLANK: DVR OFF OR BIT RUNNING

-- Reads a DTC file. An error (no file, or a bad one) is a failed load for the group of the button
local function read_file(file)
    local path = mission_dir .. file
    dofile(path)
    return path
end

-- Data that no system uses yet: an empty file has nothing to load, one with data can not be loaded
local function read_unused(file, get_data)
    read_file(file)
    if next(get_data()) ~= nil then error(file .. " is not supported") end
end

-- The inventory is automatic, from the loadout of the aircraft
local function read_ADD_RINV() end
local function read_REAL_INV() end
local function read_ADD_SINV() end
local function read_SIM_INV() end

-- Files read by the other systems: they get the path
local function read_ADF() UFCP_NAVAIDS_DTC_ADF_READ:set(read_file("ADF.lua")) end
local function read_VOR() UFCP_NAVAIDS_DTC_VOR_READ:set(read_file("VOR.lua")) end
local function read_COMM1() UFCP_COM1_DTC_READ:set(read_file("COMM1.lua")) end
local function read_COMM2() UFCP_COM2_DTC_READ:set(read_file("COMM2.lua")) end
local function read_IFF() UFCP_XPDR_DTC_READ:set(read_file("IFF.lua")) end
local function read_WAYPOINT() CMFD_NAV_DTC_WAYPOINT_READ:set(read_file("WAYPOINT.lua")) end
local function read_CNT_LINE() CMFD_NAV_DTC_CNTLINE_READ:set(read_file("CNT_LINE.lua")) end
local function read_FLT_AREA() CMFD_NAV_DTC_FLTAREA_READ:set(read_file("FLT_AREA.lua")) end
local function read_AVD_AREA() CMFD_NAV_DTC_AVDAREA_READ:set(read_file("AVD_AREA.lua")) end

local function read_WARNING() read_unused("WARNING.lua", function() return WARNING end) end
local function read_NAV_SYS() read_unused("NAV_SYS.lua", function() return WARNING end) end -- its table has this name
local function read_ALN_SLOT() read_unused("ALN_SLOT.lua", function() return ALN_SLOT end) end
local function read_AIRFIELD() read_unused("AIRFIELD.lua", function() return AIRFIELD end) end
local function read_DL_PTEXT() read_unused("DL_PTEXT.lua", function() return DL_PTEXT end) end
local function read_DL_SETUP() read_unused("DL_SETUP.lua", function() return DL_SETUP end) end
local function read_PROG() read_unused("PROG.lua", function() return Prog end) end
local function read_SMS_MISC() read_unused("SMS_MISC.lua", function() return MISC end) end
local function read_MSMD() read_unused("MSMD.lua", function() return MSMD_U end) end

local function read_GENERAL()
    dtcid = ""
    pilot = ""
    copilot = ""
    mission = ""
    
    dofile(mission_dir .. "GENERAL.lua")

    dtcid = string.sub(GENERAL["General"]["DTC_Name"]:upper(),1,12)
    pilot = string.sub(GENERAL["General"]["Pilot_1_Name"]:upper(),1,12)
    copilot = string.sub(GENERAL.General.Pilot_2_Name:upper(),1,12)
    mission = string.sub(GENERAL.General.Mission_Name:upper(),1,12)
end

-- Reads every file of the group, also after a failure
local function load_group(...)
    pcall(read_GENERAL)
    local state = CMFD_DTE_STATE_IDS.LOADED
    for _, read in ipairs({...}) do
        if not pcall(read) then state = CMFD_DTE_STATE_IDS.FAILED end
    end
    return state
end

function update_dte()
    local text = ""

    if format == CMFD_DTE_FORMAT_IDS.DTE then
        text = text .. "MISSION : " .. string.format("%-12s", mission) .. "\n\n"
        text = text .. "  PILOT : " .. string.format("%-12s", pilot) .. "\n\n"
        text = text .. "COPILOT : " .. string.format("%-12s", copilot) .. "\n\n"
        text = text .. " DTC ID : " .. string.format("%-12s", dtcid)
    elseif format == CMFD_DTE_FORMAT_IDS.QCHK then
        text = text .. "MAG G        " .. string.format("%4s", string.format("%3.1f", UFCP_LMT_MAX_G:get())) .. "\n\n"
        text = text .. "MAX AOA F UP " .. string.format("%4s", string.format("%4.1f", UFCP_LMT_MAX_AOA:get())) .. "\n\n"
        text = text .. "MAX AOA F DN " .. string.format("%4s", string.format("%4.1f", UFCP_LMT_MAX_AOA_FLAPS:get())) .. "\n\n"
        text = text .. "MAX VEL      " .. string.format("%4s", UFCP_LMT_MAX_VEL:get()) .. "\n\n"
        text = text .. "MAX MACH     " .. string.format("%4s", string.format("%4.2f", UFCP_LMT_MAX_MACH:get())) .. "\n\n"
        text = text .. "MIN VEL      " .. string.format("%4s", UFCP_LMT_MIN_VEL:get()) .. "\n\n"

        text = text .. "\n\n"

        text = text .. "DA\\H BARO    " .. string.format("%4s", UFCP_DAH_BARO:get()) .. "\n\n"
        text = text .. "DA\\H RALT    " .. string.format("%4s", UFCP_DAH_RALT:get()) .. "\n\n"

        text = text .. "\n\n"

        text = text .. "WING SPAN    " .. string.format("%4s", string.format("%4.1f", UFCP_WS:get())) .. "\n\n"

        text = text .. "\n\n"

        text = text .. "JOKER        " .. string.format("%4s", EICAS_FUEL_JOKER:get()) .. "\n\n"
        text = text .. "BINGO        " .. string.format("%4s", UFCP_FUEL_BINGO:get()) .. "\n\n"
        text = text .. "HMPT         " .. string.format("%4s", UFCP_FUEL_HMPT:get()) .. "\n\n"
    end

    DTE_FORMAT:set(format)
    DTE_DVR_STATE:set(dvr_state)
    DTE_MPD_STATE:set(mpd_state)
    DTE_DB_STATE:set(db_state)
    DTE_PROG_STATE:set(prog_state)
    DTE_INV_STATE:set(inv_state)
    DTE_HSD_STATE:set(hsd_state)
    DTE_SIM_INV_STATE:set(sim_inv_state)
    DTE_MSMD_STATE:set(msmd_state)

    -- Make OSS text blink if failed
    local interval = math.floor(2 * get_absolute_model_time() % 2)

    DTE_MPD_BLINK:set(mpd_state == CMFD_DTE_STATE_IDS.FAILED and interval == 0 and 1 or 0)
    DTE_DB_BLINK:set(db_state == CMFD_DTE_STATE_IDS.FAILED and interval == 0 and 1 or 0)
    DTE_PROG_BLINK:set(prog_state == CMFD_DTE_STATE_IDS.FAILED and interval == 0 and 1 or 0)
    DTE_INV_BLINK:set(inv_state == CMFD_DTE_STATE_IDS.FAILED and interval == 0 and 1 or 0)
    DTE_HSD_BLINK:set(hsd_state == CMFD_DTE_STATE_IDS.FAILED and interval == 0 and 1 or 0)
    DTE_SIM_INV_BLINK:set(sim_inv_state == CMFD_DTE_STATE_IDS.FAILED and interval == 0 and 1 or 0)
    DTE_MSMD_BLINK:set(msmd_state == CMFD_DTE_STATE_IDS.FAILED and interval == 0 and 1 or 0)

    DTE_TEXT:set(text)
end

local function load_mpd()
    -- Not used yet: GPS delta zone, DA, DH, BINGO, JOKER, HOMEPLATE, limits (G, speed, mach, AOA), SLOT, DTK, TIP, TOD, MAG DEC, weight
    mpd_state = load_group(read_WAYPOINT, read_WARNING, read_NAV_SYS, read_ALN_SLOT, read_AIRFIELD)
end

local function load_db()
    -- Not used yet: DL config, TDMA ID, formation names, DL messages
    db_state = load_group(read_COMM1, read_COMM2, read_IFF, read_ADF, read_VOR, read_DL_PTEXT, read_DL_SETUP)
end

local function load_prog()
    -- Not used yet: 5 profiles (mode, weapon, sgl/pair/salvo, N/T/N+T, rp, ripple), sight depression, wingspan, range rate, A/A GUN mode
    prog_state = load_group(read_PROG, read_SMS_MISC)
end

local function load_inv()
    inv_state = load_group(read_ADD_RINV, read_REAL_INV)
end

local function load_hsd()
    -- Contact line (5 points), flight areas and avoid areas (30)
    hsd_state = load_group(read_CNT_LINE, read_FLT_AREA, read_AVD_AREA)
end

local function load_sim_inv()
    sim_inv_state = load_group(read_ADD_SINV, read_SIM_INV)
end

local function load_msmd()
    -- Not used yet: default of each master mode
    msmd_state = load_group(read_MSMD)
end

local function load_all()
    load_mpd()
    load_db()
    load_prog()
    load_inv()
    load_hsd()
    load_sim_inv()
end

local function clear_all()
    if mpd_state < CMFD_DTE_STATE_IDS.LOADED then mpd_state = CMFD_DTE_STATE_IDS.UNLOADED end
    if db_state < CMFD_DTE_STATE_IDS.LOADED then db_state = CMFD_DTE_STATE_IDS.UNLOADED end
    if prog_state < CMFD_DTE_STATE_IDS.LOADED then prog_state = CMFD_DTE_STATE_IDS.UNLOADED end
    if inv_state < CMFD_DTE_STATE_IDS.LOADED then inv_state = CMFD_DTE_STATE_IDS.UNLOADED end
    if hsd_state < CMFD_DTE_STATE_IDS.LOADED then hsd_state = CMFD_DTE_STATE_IDS.UNLOADED end
    if sim_inv_state < CMFD_DTE_STATE_IDS.LOADED then sim_inv_state = CMFD_DTE_STATE_IDS.UNLOADED end
    if msmd_state < CMFD_DTE_STATE_IDS.LOADED then msmd_state = CMFD_DTE_STATE_IDS.UNLOADED end
end

function SetCommandDte(command,value, CMFD)
    if value == 1 then
        if (command==device_commands.CMFD1OSS3 or command==device_commands.CMFD2OSS3) then
            clear_all()
        elseif (command==device_commands.CMFD1OSS4 or command==device_commands.CMFD2OSS4) then
            format = 1 - format
        elseif (command==device_commands.CMFD1OSS5 or command==device_commands.CMFD2OSS5) then
            load_all()
        elseif (command==device_commands.CMFD1OSS7 or command==device_commands.CMFD2OSS7) then
            load_sim_inv()
        elseif (command==device_commands.CMFD1OSS11 or command==device_commands.CMFD2OSS11) then
            load_msmd()
        elseif (command==device_commands.CMFD1OSS24 or command==device_commands.CMFD2OSS24) then
            load_hsd()
        elseif (command==device_commands.CMFD1OSS25 or command==device_commands.CMFD2OSS25) then
            load_inv()
        elseif (command==device_commands.CMFD1OSS26 or command==device_commands.CMFD2OSS26) then
            load_prog()
        elseif (command==device_commands.CMFD1OSS27 or command==device_commands.CMFD2OSS27) then
            load_db()
        elseif (command==device_commands.CMFD1OSS28 or command==device_commands.CMFD2OSS28) then
            load_mpd()
        end
    end
end

function post_initialize_dte()
    theatre = get_terrain_related_data("name")

    -- I can't get the terrain name or kneeboard from Syria. Syria has an airport called OS57, so I'll use it as reference.
    if theatre == nil and terrainAirdromes then
        for i,airdrome in pairs(terrainAirdromes) do
            local code = airdrome.code or string.sub(airdrome.id,1,4)
            if code == "OS57" then
                theatre = "Syria"
                break
            end
        end
    end
    if theatre == nil then
        theatre = "none"
    end

    -- Set DTC dir. It will look for the theatre dir inside DTC, otherwise will load the files inside DTC. 
    -- Is this the ideal way? Or should it be in the user dir? People should have their own DTC files, although
    -- I doubt anyone is gonna make them.

    if theatre ~= "none" then
        mission_dir = LockOn_Options.script_path.."../../DTC/" .. theatre .. "/"
    else
        mission_dir = LockOn_Options.script_path.."../../DTC/"
    end

    pcall(read_GENERAL) -- names of the first page; read again with each load button
end
