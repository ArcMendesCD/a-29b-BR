-- Takeoff and landing speeds for the present weight. JOY RIGHT changes the page.
-- Reference: stall of A29B_EFM.dll at 4,000 kg, 98.7 kt clean and 93.7 kt with gear and flaps.
-- The stall speed changes with the square root of the weight.
local EFM_MASS = get_param_handle("EFM_MASS")

local function speeds()
    local k = math.sqrt(math.max(EFM_MASS:get(), 2500) / 4000)
    local clean, flaps = 98.7 * k, 93.7 * k
    return {clean = clean, flaps = flaps, rotate = 0.97 * flaps, approach = 1.2 * flaps, touchdown = 1.147 * flaps}
end

function update_tk_l()
    local v = speeds()
    if ufcp_sel_format == UFCP_FORMAT_IDS.TK_L_TKOF then
        UFCP_TEXT:set(string.format("TK/L TKOF\nWEIGHT %4.0fKG\nROTATE %3.0fKT\nSTALL  %3.0fKT FLAPS DN", EFM_MASS:get(), v.rotate, v.flaps))
    elseif ufcp_sel_format == UFCP_FORMAT_IDS.TK_L_LAND then
        UFCP_TEXT:set(string.format("TK/L LAND\nWEIGHT %4.0fKG\nAPPROACH  %3.0fKT\nTOUCHDOWN %3.0fKT", EFM_MASS:get(), v.approach, v.touchdown))
    else
        UFCP_TEXT:set(string.format("TK/L DATA\nWEIGHT %4.0fKG\nSTALL %3.0fKT FLAPS UP\nSTALL %3.0fKT FLAPS DN", EFM_MASS:get(), v.clean, v.flaps))
    end
end

function SetCommandTkL(command,value)
    if command == device_commands.UFCP_JOY_RIGHT and value == 1 then
        ufcp_sel_format = ufcp_sel_format + 1
        if ufcp_sel_format > UFCP_FORMAT_IDS.TK_L_LAND then ufcp_sel_format = UFCP_FORMAT_IDS.TK_L_DATA end
    end
end
