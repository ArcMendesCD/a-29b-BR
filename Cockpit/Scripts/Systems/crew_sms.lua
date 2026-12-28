-- Master mode and settings of the SMS page with two players, by Pipo. Used by weapon_system.lua.
-- What one player selects changes for both, as with the other switches. If both change it at once, the pilot wins.
local ID = AVIONICS_MASTER_MODE_ID
local BASE_OF = {[ID.LANDING] = ID.NAV, [ID.GUN_R] = ID.GUN, [ID.DTOS_R] = ID.DTOS, [ID.CCIP_R] = ID.CCIP}
-- Not shared: the emergency jettison, the modes of the UFCP pages and the ones that last one update
local OWN = {[ID.EJ] = true, [ID.MARK] = true, [ID.MARK_R] = true, [ID.FIX] = true, [ID.FIX_R] = true, [ID.RALT] = true,
    [ID.ACAL] = true, [ID.A_G] = true, [ID.A_A] = true}

-- NAV and LANDING follow the landing gear of each PC, the modes with R follow WPN_RALT
local shared_mode = ID.NAV
local function get_mode()
    local mode = get_avionics_master_mode()
    if not OWN[mode] and mode > 0 then shared_mode = BASE_OF[mode] or mode end
    return shared_mode
end

local function set_mode(mode)
    if OWN[mode] or not AVIONICS_MASTER_MODE_STR[mode] then return end
    local now = get_avionics_master_mode()
    shared_mode = mode
    if now == ID.EJ then AVIONICS_MASTER_MODE_LAST:set(mode)    -- the jettison goes on and then returns to this one
    elseif (BASE_OF[now] or now) ~= mode then set_avionics_master_mode(mode) end
end

-- Several small settings in one number. fields: {how many values, get, set}
local function pack(name, fields)
    return crew_share(name, function()
        local all, size = 0, 1
        for _, f in ipairs(fields) do
            local value = math.floor((tonumber(f[2]()) or 0) + 0.5)
            all = all + math.max(0, math.min(f[1] - 1, value)) * size
            size = size * f[1]
        end
        return all
    end, function(all)
        for _, f in ipairs(fields) do
            local value = all % f[1]
            all = math.floor(all / f[1])
            if value ~= f[2]() then f[3](value) end
        end
    end)
end

local function param(size, name)
    local handle = get_param_handle(name)
    return {size, function() return handle:get() end, function(value) handle:set(value) end}
end

-- own: {ag = field, aa = {fields}} with the settings that weapon_system.lua keeps in its own variables
function crew_sms_create(own)
    local set_b = {}
    for i, field in ipairs(own.aa) do set_b[i] = field end      -- 6 * 3 * 2^5 values
    for i = 1, 5 do set_b[#set_b + 1] = param(2, "WPN_SJ_STO"..i.."_SEL") end
    local items = {
        crew_share("WPN_MODE", get_mode, set_mode),
        pack("WPN_AG", {own.ag}),
        pack("WPN_SET_A", {param(3, "WPN_LAUNCH_OP"), param(2, "WPN_RALT"), param(4, "SMS_FUSE_SEL"), param(100, "WPN_RP"), param(200, "WPN_SD")}),
        pack("WPN_SET_B", set_b),
        pack("WPN_IS_M", {param(1000, "WPN_IS_M")}),
        pack("WPN_IS_TIME", {param(10000, "WPN_IS_TIME")}),
    }
    return function(step)
        for _, item in ipairs(items) do item.update(step) end
    end
end
