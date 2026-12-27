-- Sounds of the airframe in the cockpit: buffet before the stall and at high G, and the air around gear and flaps.
-- The engine, propeller and wind are in Sounds/Sounders/Aircraft/Planes/A-29B.lua.
dofile(LockOn_Options.common_script_path.."devices_defs.lua")

local dev = GetSelf()
local update_time_step = 0.05
make_default_activity(update_time_step)

local sensor_data = get_base_data()
local MPS_KT = 1.943844
local STALL_AOA = 13.6      -- degrees, STALL_A0 of the flight model
local SMOOTH = 0.2

local buffet, drag
local buffet_gain, drag_gain = 0, 0

local function ramp(x, a, b) return math.max(0, math.min(1, (x - a) / (b - a))) end

local function play(snd, gain, pitch)
    if gain < 0.02 then
        if snd:is_playing() then snd:stop() end
        return
    end
    snd:update(pitch, gain, nil)
    if not snd:is_playing() then snd:play_continue() end
end

function post_initialize()
    local host = create_sound_host("COCKPIT_AIRFRAME", "2D", 0, 0, 0)
    buffet = host:create_sound("Aircrafts/A-29B/Engine/cpt_buffet")
    drag = host:create_sound("Aircrafts/A-29B/Engine/cpt_drag")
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
        local stall = STALL_AOA - 1.5 * flaps
        shake = math.max(ramp(aoa, stall - 2, stall + 3), 0.7 * ramp(sensor_data.getVerticalAcceleration(), 5, 7.5)) * (0.5 + 0.5 * ramp(ias, 60, 180))
    end
    buffet_gain = buffet_gain + (shake - buffet_gain) * SMOOTH
    drag_gain = drag_gain + (ramp(ias, 60, 200) * math.min(1, 0.7 * gear + 0.5 * flaps) - drag_gain) * SMOOTH

    play(buffet, buffet_gain, 0.9 + 0.2 * buffet_gain)
    play(drag, drag_gain, 0.85 + 0.3 * ramp(ias, 60, 200))
end

need_to_be_closed = false
