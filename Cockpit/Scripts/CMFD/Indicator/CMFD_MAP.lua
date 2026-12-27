-- Map drawn over the HSD and ADHSI pages. Contents: Systems/CMFD/map.lua
dofile(LockOn_Options.script_path .. "CMFD/CMFD_defs.lua")
dofile(LockOn_Options.script_path .. "CMFD/CMFD_pageID_defs.lua")
dofile(LockOn_Options.script_path .. "CMFD/CMFD_MAP_defs.lua")
dofile(LockOn_Options.script_path .. "Indicator/Indicator_defs.lua")
dofile(LockOn_Options.script_path .. "CMFD/Indicator/MAP_draw.lua")

local CMFD = "CMFD" .. tostring(get_param_handle("CMFDNumber"):get())
local BRIGHT = CMFD .. "_BRIGHT"

DEFAULT_LEVEL = 9
default_material = CMFD_FONT_DEF
stroke_font = "cmfd_font_def"
stroke_material = "HUD"
stroke_thickness = 1.5
stroke_fuzziness = 0.6
additive_alpha = true
default_element_params = {BRIGHT}
default_controllers = {{"opacity_using_parameter", 0}}

local page_root = create_page_root()
page_root.element_params = {CMFD .. "_MAP_ON"}
page_root.controllers = {{"parameter_compare_with_number", 0, 1}}
default_parent = page_root.name

local center = addPlaceholder(nil, {0, 0}, page_root.name)
center.element_params = {CMFD .. "_MAP_Y"}
center.controllers = {{"move_up_down_using_parameter", 0, GetScale()}}

draw_map(CMFD, center.name, {
    param = BRIGHT, opacity = true, lines = CMFD_MAP.LINES, circles = CMFD_MAP.CIRCLES, waypoints = CMFD_MAP.WAYPOINTS, route = CMFD_MAP.LEGS,
    text = CMFD_STRINGDEFS_DEF_X08, width = 0.005, red = CMFD_FONT_R, magenta = CMFD_FONT_MAGENTA,
})
