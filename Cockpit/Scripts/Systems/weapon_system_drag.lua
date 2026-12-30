-- Drag index of the pylons and stores, by Pipo. A29B_EFM.dll reads WPN_DRAG_INDEX: 0 = not known, else index + 1.
-- The two guns are always on the aircraft: the DLL adds them. Some values are estimates by likeness, marked "est."
local WPN_DRAG_INDEX = get_param_handle("WPN_DRAG_INDEX")

local PYLON = 3.5                                       -- each underwing pylon; the ventral one costs nothing
local PYLON_ARG = {[0] = 308, 309, 310, 311, 312}       -- 1 = pylon removed ("<CLEAN>" in A-29B.lua)
local VENTRAL, FLIR = 2, 5                              -- stations counted from 0

-- {under the inner wing or the belly, under the outer wing, what stays when it is empty, under the belly if different}
local TANK, POD7, POD19, MISSILE = {13.6, 13.6, 0, 18.6}, {20, 20, 20}, {37.9, 37.9, 37.9}, {12.5, 12.5, 5.6, fixed = true}   -- fixed: the launcher stays
local INDEX = {
    ["{A-29B TANK}"]                           = TANK,
    ["{A-29B TANK VENTRAL}"]                   = TANK,
    ["{6CEB49FC-DED8-4DED-B053-E1F033FF72D3}"] = MISSILE,               -- AIM-9, est.
    ["{AIM-9M-ON-ADAPTER}"]                    = MISSILE,               -- AIM-9M on a LAU-7 rail, est.
    ["{A29B_MAA1B}"]                           = MISSILE,               -- est. from the MAA-1A
    ["{90321C8E-7ED1-47D4-A160-E074D5ABD902}"] = {4.2, 5.3, 0},         -- Mk-81
    ["{BCE4E030-38E9-423E-98ED-24BE3DA87C32}"] = {4.6, 6.0, 0},         -- Mk-82
    ["{Mk82SNAKEYE}"]                          = {5.2, 6.6, 0},         -- est.
    ["{00F5DAC4-0466-4122-998F-B1A298E34113}"] = {8, 9.5, 0},           -- M-117, est.
    ["{DB769D48-67D7-42ED-A2BE-108D566C8B1E}"] = {8, 10, 0},            -- GBU-12, est.
    ["{0D33DDAE-524F-4A4E-B5B8-621754FE3ADE}"] = {12, 14, 0},           -- GBU-16, est., old missions
    ["{ADD3FAE1-EBF6-4EF9-8EFC-B36B5DDF1E6B}"] = {14.8, 14.8, 0},       -- Mk-20, est.
    ["{5335D97A-35A5-4643-9D9B-026C75961E52}"] = {14.8, 14.8, 0},       -- CBU-97, est.
    ["{4F977A2A-CD25-44df-90EF-164BFA2AE72F}"] = POD7,
    ["{A021F29D-18AB-4d3e-985C-FC9C60E35E9E}"] = POD7,
    ["{LAU-131 - 7 AGR-20A}"]                  = POD7,                  -- est.
    ["{LAU-131 - 7 AGR-20 M282}"]              = POD7,                  -- est.
    ["{FD90A1DC-9147-49FA-BF56-CB83EF0BD32B}"] = POD19,
    ["{A29B_AGM114Kx2}"]                       = {16, 16, 8},           -- est.
    ["{FLIR-STAR-SAFIRE}"]                     = {68, 68, 0},
}

-- station: 0 to 5. info: get_station_info(station), where "container" is false after a rocket pod is jettisoned
function wpn_station_drag(station, info)
    local pylon = PYLON_ARG[station] and get_aircraft_draw_argument_value(PYLON_ARG[station]) < 0.5
    local drag = (pylon and station ~= VENTRAL and station ~= FLIR) and PYLON or 0
    local item = INDEX[info["CLSID"]]
    if not item then return drag end
    if (info["count"] or 0) <= 0 then return drag + ((info.container or item.fixed) and item[3] or 0) end
    if station == VENTRAL and item[4] then return drag + item[4] end
    return drag + ((station == 0 or station == 4) and item[2] or item[1])
end

function set_wpn_drag(total) WPN_DRAG_INDEX:set(total + 1) end
