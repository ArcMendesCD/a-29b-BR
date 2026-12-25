-- Drawing of the phone. Nothing is drawn while PHONE_ON is 0.
dofile(LockOn_Options.script_path .. "CMFD/CMFD_defs.lua")
dofile(LockOn_Options.script_path .. "Indicator/Indicator_defs.lua")
dofile(LockOn_Options.script_path .. "PHONE/PHONE_defs.lua")
dofile(LockOn_Options.script_path .. "CMFD/Indicator/MAP_draw.lua")

SetScale(FOV)       -- half the width of the screen, set by sw in device_init.lua

local RESOURCES = LockOn_Options.script_path .. "PHONE/Resources/"
local FONT_NAME = "font_dejavu_lgc_sans_22_white"
local TEXT = {0.0038, 0.5 * 0.0038, 0, 0}
local TITLE = {0.0052, 0.5 * 0.0052, 0, 0}
local SMALL = {0.0030, 0.5 * 0.0030, 0, 0}

DEFAULT_LEVEL = 8
stroke_thickness = 1.5
stroke_fuzziness = 0.6
additive_alpha = false

local function font(r, g, b) return MakeFont({used_DXUnicodeFontData = FONT_NAME}, {r, g, b, 255}) end
local WHITE = font(235, 240, 245)
local CYAN = font(90, 200, 255)
local FONTS = {
    [PHONE_STYLE.NORMAL] = WHITE,
    [PHONE_STYLE.DIM] = font(140, 150, 160),
    [PHONE_STYLE.GREEN] = font(80, 220, 120),
    [PHONE_STYLE.HEADING] = font(255, 190, 60),
}

local root = addPlaceholder(nil, {0, 0})
root.element_params = {"PHONE_ON"}
root.controllers = {{"parameter_compare_with_number", 0, 1}}
default_parent = root.name

-- x, y: centre; u, v: corners in the texture
local function add_picture(parent, material, x, y, w, h, u0, v0, u1, v1)
    local e = CreateElement "ceTexPoly"
    e.name = create_guid_string()
    e.parent_element = parent
    e.material = material
    e.init_pos = {x, y}
    e.primitivetype = "triangles"
    e.vertices = {{-w / 2, h / 2}, {w / 2, h / 2}, {w / 2, -h / 2}, {-w / 2, -h / 2}}
    e.indices = {0, 1, 2, 0, 2, 3}
    e.tex_coords = {{u0, v0}, {u1, v0}, {u1, v1}, {u0, v1}}
    e.level = DEFAULT_LEVEL
    e.h_clip_relation = h_clip_relations.COMPARE
    e.blend_mode = blend_mode.IBM_REGULAR
    e.additive_alpha = false
    e.use_mipfilter = true
    e.collimated = false
    e.isvisible = true
    Add(e)
    return e
end

local function add_app(id)
    local app = addPlaceholder(nil, {0, 0}, root.name)
    app.element_params = {"PHONE_APP"}
    app.controllers = {{"parameter_compare_with_number", 0, id}}
    return app.name
end

local function add_param_text(parent, param, size, align, x, y, material)
    local text = addText(nil, "", size, align, {x, y}, parent, nil, {"%s"}, material)
    text.element_params = {param}
    text.controllers = {{"text_using_parameter", 0, 0}}
    return text
end

-- Clip area first, as in the clock. It is drawn black in DCS, so it has the outline of the phone (textura.py)
local outline, triangles = {{0, 0}}, {}
for i, corner in ipairs({{1, 1}, {1, -1}, {-1, -1}, {-1, 1}}) do
    for step = 0, 6 do
        local a = math.rad((i - 1) * 90 + step * 15)
        outline[#outline + 1] = {corner[1] * 0.915 + 0.2 * math.sin(a), corner[2] * 2.015 + 0.2 * math.cos(a)}
    end
end
for i = 1, #outline - 1 do
    for _, k in ipairs({0, i, i % (#outline - 1) + 1}) do triangles[#triangles + 1] = k end
end
local function add_part(x0, y0, x1, y1)
    local n = #outline
    for _, point in ipairs({{x0, y1}, {x1, y1}, {x1, y0}, {x0, y0}}) do outline[#outline + 1] = point end
    for _, k in ipairs({0, 1, 2, 0, 2, 3}) do triangles[#triangles + 1] = n + k end
end
add_part(-0.155, -2.7, 0.155, -2.1)                 -- stalk
for _, y in ipairs({-1.1, 1.0}) do                  -- clamps
    add_part(-1.18, y - 0.21, -1.05, y + 0.21)
    add_part(1.05, y - 0.21, 1.18, y + 0.21)
end
local area = CreateElement "ceMeshPoly"
area.name = create_guid_string()
area.parent_element = root.name
area.material = MakeMaterial(nil, {0, 0, 0, 255})
area.primitivetype = "triangles"
area.vertices = outline
area.indices = triangles
area.level = DEFAULT_LEVEL
area.h_clip_relation = h_clip_relations.REWRITE_LEVEL
area.blend_mode = blend_mode.IBM_NO_WRITECOLOR
area.collimated = false
area.isvisible = true
Add(area)

-- Body and stalk: the picture is 2.4 x 5.4 units, with the centre of the screen 2.3 units below its top
add_picture(root.name, MakeMaterial(RESOURCES .. "a29b_phone.png", {255, 255, 255, 255}), 0, 2.3 - 2.7, 2.4, 5.4, 0, 0, 1, 1)

add_param_text(root.name, "PHONE_CLOCK", SMALL, "LeftCenter", -0.92, 2.0, WHITE)
addText(nil, "A-29B", SMALL, "RightCenter", {0.92, 2.0}, root.name, nil, nil, WHITE)
add_param_text(root.name, "PHONE_TITLE", TITLE, "LeftCenter", -0.92, 1.76, WHITE)
add_param_text(root.name, "PHONE_HINT", SMALL, "CenterCenter", 0, -1.98, FONTS[PHONE_STYLE.DIM])

-- Lines of text, used by all the apps
local HIGHLIGHT = MakeMaterial(nil, {10, 38, 80, 255})
for i = 1, PHONE.ROWS do
    local row, y = "PHONE_ROW" .. i, 1.48 - (i - 1) * 0.2
    local box = addFillBox(nil, 1.96, 0.19, "CenterCenter", {0, y}, root.name, nil, HIGHLIGHT)
    box.element_params = {"PHONE_ROW_SEL"}
    box.controllers = {{"parameter_compare_with_number", 0, i}}
    for style, material in pairs(FONTS) do
        local text = add_param_text(root.name, row .. "_TEXT", TEXT, "LeftCenter", -0.92, y, material)
        text.element_params = {row .. "_TEXT", row .. "_STYLE"}
        text.controllers = {{"parameter_compare_with_number", 1, style}, {"text_using_parameter", 0, 0}}
    end
    local value = add_param_text(root.name, row .. "_VALUE", TEXT, "RightCenter", 0.92, y, CYAN)
    value.element_params = {row .. "_VALUE", row .. "_STYLE"}
    value.controllers = {{"parameter_in_range", 1, 0.5, 9}, {"text_using_parameter", 0, 0}}
end

-- Home
local home = add_app(PHONE_APP.HOME)
local ICONS = MakeMaterial(RESOURCES .. "a29b_phone_icons.png", {255, 255, 255, 255})
for i, name in ipairs({"SA", "Checklist", "Airfields", "Weapons"}) do
    local col, line = (i - 1) % 2, math.floor((i - 1) / 2)
    local x, y = -0.47 + col * 0.94, 0.9 - line * 1.15
    local frame = addFillBox(nil, 0.78, 0.78, "CenterCenter", {x, y}, home, nil, MakeMaterial(nil, {90, 200, 255, 255}))
    frame.element_params = {"PHONE_HOME_SEL"}
    frame.controllers = {{"parameter_compare_with_number", 0, i}}
    add_picture(home, ICONS, x, y, 0.72, 0.72, col / 2, line / 2, (col + 1) / 2, (line + 1) / 2)
    addText(nil, name, TEXT, "CenterCenter", {x, y - 0.48}, home, nil, nil, WHITE)
end

-- SA: map with the heading up
local sa = add_app(PHONE_APP.SA)
local center = addPlaceholder(nil, {0, PHONE.MAP_Y}, sa)
local GREY = MakeMaterial(nil, {45, 58, 72, 255})
local function add_ring(radius)
    local ring = addMesh(nil, nil, nil, {0, 0}, "triangles", center.name, nil, GREY)
    SetCircleMeshStartEnd(ring, radius + 0.006, radius - 0.006, 0, 360)
end
add_ring(PHONE.MAP_RADIUS)
add_ring(PHONE.MAP_RADIUS / 2)
local rose = addPlaceholder(nil, {0, 0}, center.name)
rose.element_params = {"AVIONICS_HDG"}
rose.controllers = {{"rotate_using_parameter", 0, math.rad(1)}}
for i, letter in ipairs({"N", "E", "S", "W"}) do
    local a = math.rad((i - 1) * 90)
    addText(nil, letter, TEXT, "CenterCenter", {0.78 * math.sin(a), 0.78 * math.cos(a)}, rose.name, nil, nil, WHITE).init_rot = {-(i - 1) * 90}
end
draw_map("PHONE", center.name, {
    param = "PHONE_ON", lines = PHONE.MAP_LINES, circles = CMFD_MAP.CIRCLES, waypoints = PHONE.MAP_WAYPOINTS,
    airfields = PHONE.MAP_AIRFIELDS, route = PHONE.MAP_ROUTE, text = SMALL, width = 0.012,
    red = font(255, 90, 80), magenta = font(255, 130, 250), cyan = CYAN,
})
addMesh(nil, {{0, 0.09}, {0.07, -0.08}, {0, -0.04}, {-0.07, -0.08}}, {0, 1, 2, 0, 2, 3}, {0, 0}, "triangles", center.name, nil,
    MakeMaterial(nil, {255, 255, 255, 255}))
add_param_text(sa, "PHONE_SA_RANGE", TEXT, "LeftCenter", -0.92, 1.3, CYAN)
add_param_text(sa, "PHONE_SA_HEADING", TEXT, "CenterCenter", 0, 0.92, WHITE)
add_param_text(sa, "PHONE_SA_DATA", TEXT, "LeftCenter", -0.92, -1.35, WHITE)
add_param_text(sa, "PHONE_SA_THREAT", TEXT, "LeftCenter", -0.92, -1.58, font(255, 90, 80))
