-- COM 1 and COM 2 shared between the two players, by Pipo. Loaded by ufcp.lua, after the COM pages.
dofile(LockOn_Options.script_path.."Systems/crew_sync_api.lua")

local CHANNEL_BASE = 400000     -- see COMx_TUNE in crew_sync_api.lua
local REPLAY_PERIOD = 0.5       -- s, longer than the way to the other PC
local replays = {}
local POWERS = {[0] = 1, 5, 10}

local function khz(mhz) return math.floor(mhz * 1000 + 0.5) end

-- manual, next: function(mhz) that sets the variable of the COM page when it gets a value, and returns it
local function share_radio(name, device, manual, next_frequency, on_channel)
    local items = {}
    local function radio() return GetDevice(device) end
    local function add(value, get, set, options) items[#items + 1] = crew_share(name.."_"..value, get, set, options) end

    -- One value for both modes, so the mode and the frequency can not arrive apart
    add("TUNE", function()
        local r = radio()
        if r:get_channel_mode() then return CHANNEL_BASE + r:get_channel() end
        return khz(r:get_set_frequency() / 1e6)
    end, function(value)
        if value < CHANNEL_BASE then
            manual(value / 1000)
            radio():set_frequency(value * 1000)
        elseif radio():is_channel_in_range(value - CHANNEL_BASE) then
            on_channel(value - CHANNEL_BASE)
            radio():set_channel(value - CHANNEL_BASE)
        end
    end)

    add("CH", function()
        if not radio():get_channel_mode() then return radio():get_channel() end
    end, function(value)
        local r = radio()
        if r:get_channel_mode() or not r:is_channel_in_range(value) then return end
        local frequency = r:get_set_frequency()     -- same as the COM page: the channel changes, the frequency stays
        r:set_channel(value)
        on_channel(value)
        r:set_frequency(frequency)
    end, {confirm = 3})     -- after the one of TUNE: it is ignored while the other seat is in the other mode

    add("MAN", function()
        if radio():get_channel_mode() then return khz(manual()) end
    end, function(value)
        if radio():get_channel_mode() then manual(value / 1000) end
    end, {confirm = 3})

    add("NEXT", function() return khz(next_frequency()) end, function(value) next_frequency(value / 1000) end)

    add("PWR", function()
        local power = radio():get_transmitter_power()
        return power > 7 and 2 or power > 3 and 1 or 0
    end, function(value) radio():set_transmitter_power(POWERS[value]) end)

    add("MOD", function() return radio():get_modulation() == 0 and 0 or 1 end, function(value) radio():set_modulation(value) end)

    add("SQL", function() return radio():get_squelch() and 1 or 0 end, function(value) radio():set_squelch(value == 1) end)

    add("MODE", function()
        local r = radio()
        return not r:is_on() and 0 or r:get_guard_on_off() and 2 or 1
    end, function(value)
        radio():set_on_off(value > 0)
        radio():set_guard_on_off(value == 2)
    end)

    -- Preset frequency changed by hand. The channel goes in both halves, so that they are never joined with another channel.
    local presets = {}      -- last frequency seen in each channel, kHz
    local edited            -- {channel, frequency}
    local changed = {}      -- channels changed since the start, in order
    local halves = {}
    local function remember(channel)
        for i, c in ipairs(changed) do if c == channel then table.remove(changed, i) break end end
        changed[#changed + 1] = channel
    end
    local replay, replay_time = {}, 0
    replays[#replays + 1] = function()      -- all of them again, for a player who has just joined
        replay, replay_time = {unpack(changed)}, 0
    end
    local function get_half(half)
        if not edited then return end
        return edited[1] * 1000 + (half == "A" and edited[2] % 1000 or math.floor(edited[2] / 1000))
    end
    local function set_half(half, value)
        halves[half] = value
        local a, b = halves.A or get_half("A"), halves.B or get_half("B")
        if not a or not b or math.floor(a / 1000) ~= math.floor(b / 1000) then return end
        local channel, frequency = math.floor(a / 1000), b % 1000 * 1000 + a % 1000
        if not radio():is_channel_in_range(channel) or not radio():is_frequency_in_range(frequency * 1000) then return end
        radio():set_channel_frequency(channel, frequency * 1000)
        edited, presets[channel], halves = {channel, frequency}, frequency, {}
        remember(channel)
    end
    add("PRSTA", function() return get_half("A") end, function(value) set_half("A", value) end, {event = true})
    add("PRSTB", function() return get_half("B") end, function(value) set_half("B", value) end, {event = true})

    return function(step)
        local channel = radio():get_channel()
        local frequency = khz(radio():get_channel_frequency(channel) / 1e6)
        if presets[channel] and presets[channel] ~= frequency then
            edited, halves, replay = {channel, frequency}, {}, {}
            remember(channel)
        end
        presets[channel] = frequency
        replay_time = replay_time - step
        if replay[1] and replay_time <= 0 then
            local c = table.remove(replay, 1)
            edited, halves, replay_time = {c, khz(radio():get_channel_frequency(c) / 1e6)}, {}, REPLAY_PERIOD
        end
        for _, item in ipairs(items) do item.update(step) end
    end
end

local update_radio1 = share_radio("COM1", devices.VUHF1_RADIO,
    function(mhz) if mhz then ufcp_com1_frequency_manual = mhz end return ufcp_com1_frequency_manual end,
    function(mhz) if mhz then ufcp_com1_frequency_next = mhz end return ufcp_com1_frequency_next end,
    function() end)
local update_radio2 = share_radio("COM2", devices.VUHF2_RADIO,
    function(mhz) if mhz then ufcp_com2_frequency_manual = mhz end return ufcp_com2_frequency_manual end,
    function(mhz) if mhz then ufcp_com2_frequency_next = mhz end return ufcp_com2_frequency_next end,
    ufcp_com2_select_channel)

-- The player behind counts his joins, and the pilot sends again the presets changed before
local joins
local join = crew_share("JOIN", function() return joins end, function(value)
    joins = value
    if get_player_crew_index() == 0 then for _, start in ipairs(replays) do start() end end
end, {event = true})
local join_time = 0
local function update_join(step)
    join.update(step)
    if join_time > 6 or get_param_handle("SYNC_STATE"):get() ~= 1 then return end
    join_time = join_time + step
    if join_time > 6 and get_player_crew_index() ~= 0 then joins = (joins or 0) % 999 + 1 end
end

local failed = false
function update_crew_com(step)
    if failed then return end
    local ok, err = pcall(function()
        update_join(step)
        update_radio1(step)
        update_radio2(step)
    end)
    if not ok then      -- the UFCP must go on without it
        failed = true
        if log and log.info then log.info("A-29B crew: radios not shared: "..tostring(err)) end
    end
end
