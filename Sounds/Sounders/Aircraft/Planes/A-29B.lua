-- Engine and propeller sounds of the A-29B (by Pipo), named by sounderName in A-29B.lua.
-- It replaces the sounds DCS uses for an unknown turboprop: the P-51 propeller outside and the Su-25 jet inside.
-- The loops in Effects/Aircrafts/A-29B/Engine are recorded at 2000 propeller RPM and 100% Ng (pitch 1.0).

dofile("Aircraft/Planes/Plane.lua")

local FOLDER = "Aircrafts/A-29B/Engine/"
local IDLE_NG = 0.646       -- same as the flight model
local SMOOTH = 0.25         -- share of the way to the new value in each update

local function clamp(x, low, high)
    if x < low then return low elseif x > high then return high end
    return x
end

-- 0 at a, 1 at b
local function ramp(x, a, b) return clamp((x - a) / (b - a), 0, 1) end

-- s: np (propeller), ng (gas generator), power, v (m/s). Each layer returns pitch, gain
local outside = {
    {name = "ext_prop_side",  f = function(s) return s.np, ramp(s.np, 0.30, 0.95) * (0.40 + 0.60 * s.power) end},
    {name = "ext_prop_front", f = function(s) return s.np, ramp(s.np, 0.45, 1.00) * (0.15 + 0.85 * s.power) * (0.45 + 0.55 * ramp(s.v, 20, 110)) end},
    {name = "ext_prop_body",  f = function(s) return s.np, ramp(s.np, 0.04, 0.60) * (0.45 + 0.55 * s.power) end},
    {name = "ext_exhaust",    f = function(s) return 0.75 + 0.25 * s.power, ramp(s.ng, 0.15, 0.70) * (0.30 + 0.70 * s.power) end},
    {name = "ext_whine",      f = function(s) return s.ng, ramp(s.ng, 0.12, 0.64) ^ 2 * (1.00 - 0.35 * s.power) end},
    {name = "ext_low",        f = function(s) return s.np, ramp(s.np, 0.15, 0.80) * (0.35 + 0.65 * s.power) end},
    {name = "ext_far",        f = function(s) return s.np, ramp(s.np, 0.30, 0.95) * (0.35 + 0.65 * s.power) end},
}
local inside = {
    {name = "cpt_prop",       f = function(s) return s.np, ramp(s.np, 0.05, 0.75) * (0.62 + 0.33 * s.power) end},
    {name = "cpt_power",      f = function(s) return s.np, ramp(s.np, 0.35, 0.95) * s.power end},
    {name = "cpt_low",        f = function(s) return s.np, ramp(s.np, 0.15, 0.80) * (0.35 + 0.65 * s.power) end},
    {name = "cpt_whine",      f = function(s) return s.ng, ramp(s.ng, 0.12, 0.64) ^ 2 * (1.00 - 0.40 * s.power) end},
    {name = "cpt_wind",       f = function(s) return 0.80 + 0.35 * ramp(s.v, 30, 160), ramp(s.v, 18, 150) ^ 1.5 end},
    {name = "cpt_avionics",   f = function(s) return 1, ramp(s.ng, 0.30, 0.62) * 0.8 end},
}

local function create(layers, host)
    for _, layer in ipairs(layers) do
        layer.snd = ED_AudioAPI.createSource(host, FOLDER .. layer.name)
    end
end

local function control(layers, state)
    for _, layer in ipairs(layers) do
        if layer.snd ~= nil then
            local pitch, gain = layer.f(state)
            if gain < 0.01 then
                if ED_AudioAPI.isSourcePlaying(layer.snd) then ED_AudioAPI.stopSource(layer.snd) end
            else
                ED_AudioAPI.setSourcePitch(layer.snd, clamp(pitch, 0.05, 1.5))
                ED_AudioAPI.setSourceGain(layer.snd, gain)
                if not ED_AudioAPI.isSourcePlaying(layer.snd) then ED_AudioAPI.playSourceLooped(layer.snd) end
            end
        end
    end
end

PT6A68C = {}
PT6A68C.__index = PT6A68C

function PT6A68C:new()
    return setmetatable({state = nil, cold = false}, self)
end

function PT6A68C:init(number, host)
    create(outside, host)
    self.light_off = ED_AudioAPI.createSource(host, FOLDER .. "ext_lightoff")
end

function PT6A68C:createSoundsCpt(host)
    create(inside, host)
    self.light_off_cpt = ED_AudioAPI.createSource(host, FOLDER .. "cpt_lightoff")
end

function PT6A68C:destroySoundsCpt()
    for _, layer in ipairs(inside) do
        if layer.snd ~= nil then ED_AudioAPI.destroySource(layer.snd) end
        layer.snd = nil
    end
    if self.light_off_cpt ~= nil then ED_AudioAPI.destroySource(self.light_off_cpt) end
    self.light_off_cpt = nil
end

function PT6A68C:initCptNames() end

function PT6A68C:DBGstop()
    for _, layers in ipairs({outside, inside}) do
        for _, layer in ipairs(layers) do
            if layer.snd ~= nil then ED_AudioAPI.stopSource(layer.snd) end
        end
    end
end

function PT6A68C:update(coreRPM, fanRPM, turbPower, thrust, flame, vTrue)
    local ng = clamp(coreRPM or fanRPM or 0, 0, 1.1)
    local new = {
        ng = ng,
        np = clamp(fanRPM or coreRPM or 0, 0, 1.1),
        power = ramp(ng, IDLE_NG + 0.05, 1.0) ^ 1.3,
        v = math.max(vTrue or 0, 0),
    }
    local s = self.state
    if s == nil then
        s = new
        self.state = s
    else
        for key, value in pairs(new) do s[key] = s[key] + (value - s[key]) * SMOOTH end
    end

    -- the fuel lights during the start: once per start, only from a stopped engine
    if ng < 0.05 then
        self.cold = true
    elseif self.cold and ng > 0.18 then
        self.cold = false
        if self.light_off ~= nil then ED_AudioAPI.playSourceOnce(self.light_off) end
        if self.light_off_cpt ~= nil then ED_AudioAPI.playSourceOnce(self.light_off_cpt) end
    end

    control(outside, s)
    control(inside, s)
end

A29B = plane:new()

function A29B:createEngines()
    self.engines[1] = PT6A68C:new()
    self.engines[1]:init(1, host)
end

A29B:createEngines()

function onUpdate(params)
    A29B:onUpdate(params)
end
