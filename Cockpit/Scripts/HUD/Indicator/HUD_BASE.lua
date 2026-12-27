dofile(LockOn_Options.script_path .. "HUD/Indicator/HUD_defs.lua")
dofile(LockOn_Options.script_path .. "Indicator/Indicator_defs.lua")

local SHOW_MASKS = false

local hw = GetScale()
local hh = GetAspect() * hw

local num_points = 64
local step       = math.rad(360.0/num_points)
local TFOV       = math.rad(20.0/2) * 1000.0

local CLIPFOV = math.rad(20/2) * 1000.0
local Rs      = 0.955 * CLIPFOV -- side gap
local Rl      = Rs * math.sin(math.rad(44.5))

local verts = {}
local inds = {}


-- verts上半部分
j = 0
for i = 0, num_points do
    verts[j+1] = { Rl * math.cos(i * step), Rs * math.sin(i * step)}
    j = j + 1
end
--[[
-- verts下半部分
j = #verts
for i = num_points/2 +  angle_offset/step , (num_points -  angle_offset/step) do
    verts[j+1] = { Rs * math.cos(i * step), Rl * math.sin(i * step)}
    j = j + 1
end
]]
-- inds

local larg = 110
local alt = 140
local rece = 30

verts = {{-larg, alt-rece}, {-larg+rece, alt }, { larg-rece, alt}, {larg, alt-rece}, {larg, -alt-rece}, {-larg, -alt-rece}}

j = 0
for i = 0, (#verts-3) do
    inds[j+1] = 0
    inds[j+2] = i + 1
    inds[j+3] = i + 2
    j = j + 3
end

-- Clip mask: the two combiner glasses, as in Cockpit_A-29B.EDM. The old mask was one flat shape wider than the glass
-- and away from it, so from the side the symbols showed outside of the glass.
-- Meters, in the axes of the cockpit model {forward, up, right}, 1 mm in front of the face on the pilot side.
local glass_plates = {
    { -- forward glass, UFCP_hud_glass_fwd_low
        {0.7030, -0.0668, -0.0648},
        {0.7065, -0.0696, -0.0639},
        {0.7094, -0.0720, -0.0614},
        {0.7114, -0.0735, -0.0576},
        {0.7121, -0.0741, -0.0531},
        {0.7121, -0.0741, 0.0492},
        {0.7114, -0.0735, 0.0537},
        {0.7094, -0.0720, 0.0575},
        {0.7065, -0.0696, 0.0600},
        {0.7030, -0.0668, 0.0609},
        {0.5446, 0.0600, 0.0609},
        {0.5411, 0.0628, 0.0600},
        {0.5382, 0.0652, 0.0575},
        {0.5362, 0.0668, 0.0537},
        {0.5355, 0.0673, 0.0492},
        {0.5355, 0.0673, -0.0531},
        {0.5362, 0.0668, -0.0576},
        {0.5382, 0.0652, -0.0614},
        {0.5411, 0.0628, -0.0639},
        {0.5446, 0.0600, -0.0648},
    },
    { -- aft glass, UFCP_hud_glass_aft_low
        {0.6538, -0.0880, -0.0648},
        {0.6572, -0.0908, -0.0639},
        {0.6602, -0.0931, -0.0614},
        {0.6622, -0.0947, -0.0576},
        {0.6629, -0.0953, -0.0531},
        {0.6629, -0.0953, 0.0492},
        {0.6622, -0.0947, 0.0537},
        {0.6602, -0.0931, 0.0575},
        {0.6572, -0.0908, 0.0600},
        {0.6538, -0.0880, 0.0609},
        {0.4954, 0.0388, 0.0609},
        {0.4919, 0.0416, 0.0600},
        {0.4889, 0.0440, 0.0575},
        {0.4870, 0.0456, 0.0537},
        {0.4863, 0.0461, 0.0492},
        {0.4863, 0.0461, -0.0531},
        {0.4870, 0.0456, -0.0576},
        {0.4889, 0.0440, -0.0614},
        {0.4919, 0.0416, -0.0639},
        {0.4954, 0.0388, -0.0648},
    },
}

for n, plate in ipairs(glass_plates) do
    local glass_verts, glass_inds = {}, {}
    for i, p in ipairs(plate) do
        glass_verts[i] = {p[3] / GetScale(), p[2] / GetScale(), p[1] / GetScale()}
    end
    for i = 1, #plate - 2 do
        glass_inds[#glass_inds + 1] = 0
        glass_inds[#glass_inds + 1] = i
        glass_inds[#glass_inds + 1] = i + 1
    end

    local glass           = CreateElement "ceMeshPoly"
    glass.name            = "hud_glass_" .. n
    glass.primitivetype   = "triangles"
    glass.vertices        = glass_verts
    glass.indices         = glass_inds
    glass.material        = HUD_MAT_BASE1
    glass.init_pos        = {0, 0, 0}
    glass.h_clip_relation = h_clip_relations.REWRITE_LEVEL
    glass.level           = HUD_NOCLIP_LEVEL
    glass.collimated      = false
    glass.isvisible       = false
    glass.z_enabled       = true -- no symbols where the frame hides the glass
    glass.controllers     = {{"set_origin_to_cockpit_shape"}}
    Add(glass)
end

-- Crop Area
local clipPoly               = CreateElement "ceMeshPoly"
clipPoly.name                = "clipPoly-1"
clipPoly.primitivetype       = "triangles"
clipPoly.init_pos            = {0, 0, 0}
clipPoly.init_rot            = {0, 0 , -44.5} -- degree NOT rad
clipPoly.vertices            = verts -- {{TFOV,TFOV},{TFOV,-TFOV-10},{-TFOV,-TFOV-10},{-TFOV,TFOV}}
clipPoly.indices             = inds
clipPoly.material            = HUD_MAT_BASE2
clipPoly.h_clip_relation     = h_clip_relations.INCREASE_IF_LEVEL
clipPoly.level               = HUD_NOCLIP_LEVEL
clipPoly.collimated          = false
clipPoly.isvisible           = false
clipPoly.change_opacity      = true
clipPoly.element_params = {"HUD_ON"}
clipPoly.controllers = {{"parameter_compare_with_number",0,1}}


Add(clipPoly)

-- 伪双眼效果
local fake_double_eye_view           = CreateElement "ceTexPoly"
fake_double_eye_view.material        = HUD_TEX_CLIP
fake_double_eye_view.name            = "fake_double_eye_view"
fake_double_eye_view.tex_coords      = HUD_tex_coord(0, 0, 512, 512, 512, 512)
fake_double_eye_view.init_pos        = {0, -1 * HUD_HALF_HEIGHT/2, 0}
fake_double_eye_view.vertices        = {{ TFOV, TFOV}, { TFOV, -TFOV}, {-TFOV, -TFOV},{-TFOV, TFOV}}
fake_double_eye_view.indices         = DEF_BOX_INDICES
fake_double_eye_view.h_clip_relation = h_clip_relations.COMPARE
fake_double_eye_view.level           = HUD_DEFAULT_LEVEL
-- fake_double_eye_view.controllers     = {{"hud_fake_eye_view"},}
fake_double_eye_view.collimated      = true
fake_double_eye_view.isvisible       = true
fake_double_eye_view.additive_alpha  = true
fake_double_eye_view.use_mipfilter   = true
-- Add(fake_double_eye_view)

