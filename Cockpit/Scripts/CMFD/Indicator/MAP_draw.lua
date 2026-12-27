-- Drawing of the map used by the CMFDs (CMFD_MAP.lua) and by the phone (PHONE/page.lua). Contents: Systems/CMFD/map.lua
dofile(LockOn_Options.script_path .. "CMFD/CMFD_MAP_defs.lua")

-- Our own aircraft seen from above, in thin lines. The parent is at the crossing of the wing with the fuselage
function add_ownship(parent)
    local symbol = addStrokeLine(nil, 0, {0, 0}, 0, parent, nil, nil, nil, nil, "CMFD_IND_WHITE")
    symbol.vertices = {{0, 0.035}, {0, -0.15}, {-0.09, 0}, {0.09, 0}, {-0.028, -0.13}, {0.028, -0.13}}
    symbol.indices = {0, 1, 2, 3, 4, 5}
    return symbol
end

-- prefix: start of the names of the parameters; center: element at our own position. Options:
--   param              parameter of the brightness (opacity = true) or that shows the map when it is 1
--   lines, circles, waypoints, airfields, route      how many of each (airfields and route are optional)
--   text, width        size of the text and of the lines
--   red, magenta, cyan fonts of the threats, of the waypoints and of the airfields
function draw_map(prefix, center, options)
    local SCALE = GetScale()        -- the controllers that move work in metres
    local shown = options.opacity and {"opacity_using_parameter", 0} or {"parameter_compare_with_number", 0, 1}
    local param = options.param
    local object

    local north = addPlaceholder(nil, {0, 0}, center)
    north.element_params = {"AVIONICS_HDG"}
    north.controllers = {{"rotate_using_parameter", 0, math.rad(1)}}

    local function add_lines(name, count, material)
        for i = 1, count do
            local line = prefix .. name .. i
            object = addSimpleLine(nil, 0.2, {0, 0}, 0, north.name, nil, options.width, nil, nil, false, material)
            object.element_params = {param, line .. "_DIST", line .. "_BRG", line .. "_BRG2", "CMFD_MAP_ZERO", line .. "_LENGTH"}
            object.controllers = {shown, {"parameter_in_range", 5, 0.00001, 100},
                {"rotate_using_parameter", 2, -math.rad(1)}, {"move_up_down_using_parameter", 1, SCALE}, {"rotate_using_parameter", 2, math.rad(1)},
                {"rotate_using_parameter", 3, -math.rad(1)}, {"line_object_set_point_using_parameters", 1, 4, 5, SCALE, SCALE}}
        end
    end

    -- Upright text at a point of the map
    local function add_text(point, field, format, align, font, shown_field, shown_value)
        object = addStrokeText(nil, "", options.text, align, {0, 0}, north.name, nil, {format}, font)
        object.element_params = {param, point .. "_DIST", point .. "_BRG", point .. field, "AVIONICS_HDG", point .. shown_field}
        object.controllers = {shown, {"parameter_compare_with_number", 5, shown_value}, {"text_using_parameter", 3, 0},
            {"rotate_using_parameter", 2, -math.rad(1)}, {"move_up_down_using_parameter", 1, SCALE}, {"rotate_using_parameter", 2, math.rad(1)},
            {"rotate_using_parameter", 4, -math.rad(1)}}
    end

    local function add_points(name, count, material, field, format, font)
        for i = 1, count do
            local point = prefix .. name .. i
            object = addStrokeCircle(nil, 0.03, {0, 0}, north.name, nil, nil, 0.5, 0.5, false, material)
            object.thickness = 0.01
            object.element_params = {param, point .. "_DIST", point .. "_BRG", point .. "_ON"}
            object.controllers = {shown, {"parameter_compare_with_number", 3, 1},
                {"rotate_using_parameter", 2, -math.rad(1)}, {"move_up_down_using_parameter", 1, SCALE}}
            add_text(point, field, format, "LeftCenter", font, "_ON", 1)
        end
    end

    add_lines("_MAP_LEG", options.route or 0, "CMFD_IND_MAGENTA")
    add_lines("_MAP_LINE", options.lines, "CMFD_IND_RED")
    for i = 1, options.circles do
        local circle = prefix .. "_MAP_CIRCLE" .. i
        add_text(circle, "_NUMBER", "%2.0f", "CenterCenter", options.red, "_KIND", 1)
        add_text(circle, "_NAME", "%s", "CenterCenter", options.red, "_KIND", 2)
    end
    add_points("_MAP_AF", options.airfields or 0, "CMFD_IND_CYAN", "_NAME", "  %s", options.cyan)
    add_points("_MAP_WP", options.waypoints, "CMFD_IND_MAGENTA", "_NUMBER", " %02.0f", options.magenta)
end
