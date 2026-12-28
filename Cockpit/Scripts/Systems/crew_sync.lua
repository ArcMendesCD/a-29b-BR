-- Script of the device A29B::avSyncDevice, by Pipo: tells the DLL which values to share and shares the laser code.
-- The radios are shared by UFCP/crew_com.lua. The rules are in crew_sync_api.lua.
dofile(LockOn_Options.script_path.."FLIR/flir_config.lua")
dofile(LockOn_Options.script_path.."Systems/crew_sync_api.lua")
dofile(LockOn_Options.script_path.."Systems/crew_controls.lua")

local STEP = 0.05      -- the DLL sends and receives at this rate
make_default_activity(STEP)

-- NAME,min,max,steps|...: the DLL reads it after this script loads. One more than the largest value: 0 is "no value".
-- DCS scales each value with 24 bit numbers. With a range that is a power of 2, up to 2^23, every whole number arrives exact.
local config = {}
for i, value in ipairs(CREW_SYNC_VALUES) do
    local range = 1
    while range < value[2] + 1 do range = range * 2 end
    if range > 2 ^ 23 then range = value[2] + 1 end     -- only the point of the FLIR: it may arrive 0.5 m off
    config[i] = string.format("%s,0,%d,%d", value[1], range, range + 1)
end
get_param_handle("SYNC_CONFIG"):set(table.concat(config, "|"))

local code_now = get_param_handle("FLIR_LASER_CODE")
local code_request = get_param_handle("FLIR_LASER_CODE_SET")

local laser = crew_share("LASER", function() return code_now:get() end, function(code)
    if flir_laser_code_valid(string.format("%04.0f", code)) then code_request:set(code) end
end)

function update()
    laser.update(STEP)
    crew_controls_update(STEP)
end

need_to_be_closed = false
