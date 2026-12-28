-- Sounds of the airframe in the cockpit: buffet before the stall and at high G, the air around gear and flaps,
-- and the outside sounds that come in when the canopy is open or lost.
-- The engine, propeller and wind are in Sounds/Sounders/Aircraft/Planes/A-29B.lua.
dofile(LockOn_Options.common_script_path.."devices_defs.lua")
dofile(LockOn_Options.script_path.."Systems/engine_api.lua")

local dev = GetSelf()
local update_time_step = 0.05
make_default_activity(update_time_step)

local sensor_data = get_base_data()
local MPS_KT = 1.943844
local STALL_AOA = 11.6      -- degrees, STALL_A0 of the flight model
local SMOOTH = 0.2
local CANOPY_ARG = 38       -- 0 closed, 0.9 open, more than 0.95 lost
local IDLE_NG = 0.646       -- same as the flight model

local buffet, drag
local buffet_gain, drag_gain = 0, 0
local open_state = {canopy = 0, np = 0, ng = 0, power = 0, ias = 0}

local function ramp(x, a, b) return math.max(0, math.min(1, (x - a) / (b - a))) end

local function play(snd, gain, pitch)
    if gain < 0.02 then
        if snd:is_playing() then snd:stop() end
        return
    end
    snd:update(pitch, gain, nil)
    if not snd:is_playing() then snd:play_continue() end
end

-- Outside sounds in the cockpit. s: canopy (0 closed, 1 open), np (propeller), ng (turbine), power, ias (kt). Pitch, gain.
-- They grow less at high power, where the closed cockpit is already close to full scale.
local open_layers = {
    {name = "cpt_open_prop",    f = function(s) return s.np, ramp(s.np, 0.10, 0.65) * (0.78 - 0.28 * s.power) end},
    {name = "cpt_open_exhaust", f = function(s) return 0.75 + 0.25 * s.power, ramp(s.ng, 0.15, 0.70) * (0.75 - 0.15 * s.power) end},
    {name = "cpt_open_whine",   f = function(s) return s.ng, ramp(s.ng, 0.12, 0.64) ^ 2 * (1.00 - 0.35 * s.power) end},
    {name = "cpt_open_wind",    f = function(s) return 0.75 + 0.35 * ramp(s.ias, 40, 260), math.max(ramp(s.ias, 15, 220) ^ 0.8 * (1.00 - 0.40 * s.power), 0.22 * s.np * s.power) end},
}

local function update_open_canopy(ias)
    local ng = get_engine_ng()
    local new = {
        -- a small gap already lets most of the sound in
        canopy = ramp(get_aircraft_draw_argument_value(CANOPY_ARG), 0, 0.9) ^ 0.6,
        np = math.max(0, math.min(1.1, sensor_data.getEngineLeftRPM())),
        ng = math.max(0, math.min(1.1, ng)),
        power = ramp(ng, IDLE_NG + 0.05, 1.0) ^ 1.3,
        ias = ias,
    }
    local s = open_state
    for key, value in pairs(new) do s[key] = s[key] + (value - s[key]) * SMOOTH end
    for _, layer in ipairs(open_layers) do
        if layer.snd then
            local pitch, gain = layer.f(s)
            play(layer.snd, gain * s.canopy, math.max(0.05, pitch))
        end
    end
end

function post_initialize()
    local host = create_sound_host("COCKPIT_AIRFRAME", "2D", 0, 0, 0)
    buffet = host:create_sound("Aircrafts/A-29B/Engine/cpt_buffet")
    drag = host:create_sound("Aircrafts/A-29B/Engine/cpt_drag")
    for _, layer in ipairs(open_layers) do
        layer.snd = host:create_sound("Aircrafts/A-29B/Engine/" .. layer.name)
    end
end

function update()
    if not buffet or not drag then return end
    local ias = sensor_data.getIndicatedAirSpeed() * MPS_KT
    local ground = sensor_data.getWOW_LeftMainLandingGear() > 0 or sensor_data.getWOW_RightMainLandingGear() > 0
    local flaps = math.max(get_aircraft_draw_argument_value(9), 0)
    local gear = get_aircraft_draw_argument_value(0)

    local shake = 0
    if not ground and ias > 50 then
        local aoa = math.deg(sensor_data.getAngleOfAttack())
        local stall = STALL_AOA - 2 * flaps - 0.7 * gear
        shake = math.max(ramp(aoa, stall - 2, stall + 3), 0.7 * ramp(sensor_data.getVerticalAcceleration(), 5, 7.5)) * (0.5 + 0.5 * ramp(ias, 60, 180))
    end
    buffet_gain = buffet_gain + (shake - buffet_gain) * SMOOTH
    drag_gain = drag_gain + (ramp(ias, 60, 200) * math.min(1, 0.7 * gear + 0.5 * flaps) - drag_gain) * SMOOTH

    play(buffet, buffet_gain, 0.9 + 0.2 * buffet_gain)
    play(drag, drag_gain, 0.85 + 0.3 * ramp(ias, 60, 200))
    update_open_canopy(ias)
end

need_to_be_closed = false
