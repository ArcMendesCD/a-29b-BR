-- Drawing of the phone. Nothing is drawn while PHONE_ON is 0.
dofile(LockOn_Options.script_path .. "CMFD/CMFD_defs.lua")
dofile(LockOn_Options.script_path .. "Indicator/Indicator_defs.lua")
dofile(LockOn_Options.script_path .. "PHONE/PHONE_defs.lua")
dofile(LockOn_Options.script_path .. "CMFD/Indicator/MAP_draw.lua")

SetScale(FOV)       -- half the width of the screen, set by sw in device_init.lua

local RESOURCES = LockOn_Options.script_path .. "PHONE/Resources/"
local FONT_NAME = "font_dejavu_lgc_sans_22_white"
-- Width of 0.3 x the height: natural shape of this font, measured in DCS (0.5 looked stretched)
local function size(height) return {height, 0.296 * height, 0, 0} end
local TEXT, TITLE, SMALL, KEY_TEXT = size(0.0048), size(0.0062), size(0.0038), size(0.0034)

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

-- Clip area first, as in the clock. DCS draws it black: it is the screen inside the glass of the 3D body
local outline, triangles = {{0, 0}}, {}
for i, corner in ipairs({{1, 1}, {1, -1}, {-1, -1}, {-1, 1}}) do
    for step = 0, 6 do
        local a = math.rad((i - 1) * 90 + step * 15)
        outline[#outline + 1] = {corner[1] * 0.84 + 0.18 * math.sin(a), corner[2] * 1.94 + 0.18 * math.cos(a)}
    end
end
for i = 1, #outline - 1 do
    for _, k in ipairs({0, i, i % (#outline - 1) + 1}) do triangles[#triangles + 1] = k end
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

-- Background with the hole of the front camera
add_picture(root.name, MakeMaterial(RESOURCES .. "a29b_phone.png", {255, 255, 255, 255}), 0, 0, 2.04, 4.24, 0, 0, 1, 1)

add_param_text(root.name, "PHONE_CLOCK", SMALL, "LeftCenter", -0.92, 2.0, WHITE)
addText(nil, "A-29B", SMALL, "RightCenter", {0.92, 2.0}, root.name, nil, nil, WHITE)
add_param_text(root.name, "PHONE_TITLE", TITLE, "LeftCenter", -0.92, 1.76, WHITE)

-- Bar below the lines: BACK, HOME, UP and DOWN
local BAR = MakeMaterial(nil, {150, 160, 170, 255})
local function add_symbol(x, vertices, indices) return addMesh(nil, vertices, indices, {x, -1.94}, "triangles", root.name, nil, BAR) end
add_symbol(-0.75, {{-0.07, 0}, {0.05, 0.075}, {0.05, -0.075}}, {0, 1, 2})
SetCircleMeshStartEnd(add_symbol(-0.25), 0.075, 0.05, 0, 360)
add_symbol(0.25, {{0, 0.07}, {0.08, -0.05}, {-0.08, -0.05}}, {0, 1, 2})
add_symbol(0.75, {{0, -0.07}, {-0.08, 0.05}, {0.08, 0.05}}, {0, 1, 2})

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
for i, name in ipairs({"SA", "Checklist", "Airfields", "Weapons", "Notepad", "Waypoint"}) do
    local col, line = (i - 1) % 2, math.floor((i - 1) / 2)
    local x, y = -0.47 + col * 0.94, 1.05 - line * 1.05
    local frame = addFillBox(nil, 0.70, 0.70, "CenterCenter", {x, y}, home, nil, MakeMaterial(nil, {90, 200, 255, 255}))
    frame.element_params = {"PHONE_HOME_SEL"}
    frame.controllers = {{"parameter_compare_with_number", 0, i}}
    add_picture(home, ICONS, x, y, 0.64, 0.64, col / 2, line / 3, (col + 1) / 2, (line + 1) / 3)
    addText(nil, name, TEXT, "CenterCenter", {x, y - 0.43}, home, nil, nil, WHITE)
end

-- Map with the heading up, for the SA and the waypoint
local sa = add_app(PHONE_APP.SA)
local map = addPlaceholder(nil, {0, 0}, root.name)
map.element_params = {"PHONE_MAP_SHOWN"}
map.controllers = {{"parameter_compare_with_number", 0, 1}}
local center = addPlaceholder(nil, {0, PHONE.MAP_Y}, map.name)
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
local own = addMesh(nil, {{0, 0.09}, {0.07, -0.08}, {0, -0.04}, {-0.07, -0.08}}, {0, 1, 2, 0, 2, 3}, {0, 0}, "triangles", center.name, nil,
    MakeMaterial(nil, {255, 255, 255, 255}))
own.element_params = {"PHONE_OWN_ON", "PHONE_OWN_X", "PHONE_OWN_Y"}
own.controllers = {{"parameter_compare_with_number", 0, 1}, {"move_left_right_using_parameter", 1, GetScale()},
    {"move_up_down_using_parameter", 2, GetScale()}}
add_param_text(sa, "PHONE_SA_RANGE", TEXT, "LeftCenter", -0.92, 1.3, CYAN)
add_param_text(sa, "PHONE_SA_HEADING", TEXT, "CenterCenter", 0, 0.92, WHITE)
add_param_text(sa, "PHONE_SA_DATA", TEXT, "LeftCenter", -0.92, -1.35, WHITE)
add_param_text(sa, "PHONE_SA_THREAT", TEXT, "LeftCenter", -0.92, -1.58, font(255, 90, 80))

-- Touch keys: x, y of the centre
local KEY = MakeMaterial(nil, {28, 40, 56, 255})
local function add_key(parent, x, y, w, h, label, font_size)
    addFillBox(nil, w, h, "CenterCenter", {x, y}, parent, nil, KEY)
    if label then addText(nil, label, font_size, "CenterCenter", {x, y}, parent, nil, nil, WHITE) end
end

-- Notepad: the text uses the lines above
local notes = add_app(PHONE_APP.NOTES)
for i, key in ipairs(PHONE_KEYS) do
    local column, line = (i - 1) % PHONE.COLUMNS, math.floor((i - 1) / PHONE.COLUMNS)
    add_key(notes, (column - 2.5) * 0.32, 1.48 - (PHONE.KEYS_ROW - 1 + line) * 0.2, 0.30, 0.18, key, #key > 1 and KEY_TEXT or TEXT)
end

-- Waypoint from the map: the cross marks the point
local waypoint = add_app(PHONE_APP.WAYPOINT)
local CROSS = MakeMaterial(nil, {255, 210, 60, 255})
for _, box in ipairs({{0.12, 0, 0.12, 0.014}, {-0.12, 0, 0.12, 0.014}, {0, 0.12, 0.014, 0.12}, {0, -0.12, 0.014, 0.12}, {0, 0, 0.02, 0.02}}) do
    addFillBox(nil, box[3], box[4], "CenterCenter", {box[1], PHONE.MAP_Y + box[2]}, waypoint, nil, CROSS)
end
add_param_text(waypoint, "PHONE_WPT_POS", TEXT, "LeftCenter", -0.92, 1.5, WHITE)
add_param_text(waypoint, "PHONE_WPT_FROM", TEXT, "LeftCenter", -0.92, 1.3, CYAN)
add_param_text(waypoint, "PHONE_WPT_INFO", TEXT, "LeftCenter", -0.92, 1.1, CYAN)
add_key(waypoint, 0.72, 1.3, 0.46, 0.18, "TYPE", KEY_TEXT)        -- lines 1 to 3 open the coordinates
for line, buttons in ipairs(PHONE_WPT_BUTTONS) do
    for _, button in ipairs(buttons) do
        local x, y = ((button[2] + button[3]) / 2 - 3.5) * 0.32, line == 1 and -1.26 or -1.6
        add_key(waypoint, x, y, (button[3] - button[2] + 1) * 0.32 - 0.02, 0.3, button[1] ~= "SAVE" and button[1], KEY_TEXT)
        if button[1] == "SAVE" then add_param_text(waypoint, "PHONE_WPT_ACTION", TEXT, "CenterCenter", x, y, WHITE) end
    end
end

-- Coordinates of the waypoint: the text uses the lines above
local coords = add_app(PHONE_APP.COORDS)
for line, keys in ipairs(PHONE_COORD_KEYS) do
    for _, key in ipairs(keys) do
        add_key(coords, ((key[2] + key[3]) / 2 - 3.5) * 0.32, 1.38 - (PHONE_COORD_ROW - 1 + (line - 1) * 2) * 0.2,
            (key[3] - key[2] + 1) * 0.32 - 0.02, 0.38, key[1], #key[1] > 4 and KEY_TEXT or TEXT)
    end
end
