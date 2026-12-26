-- Map drawn over the HSD page and the lower part of the ADHSI page (Indicator/CMFD_MAP.lua):
-- avoid areas of the DTC, SAM sites of the mission (threats.lua) and, on the ADHSI, the waypoints.
-- Each CMFD has its own map, with the centre and the range of the page it shows. The SA page of the phone is one more map.
dofile(LockOn_Options.script_path.."CMFD/CMFD_MAP_defs.lua")
dofile(LockOn_Options.script_path.."CMFD/CMFD_HSD_ID_defs.lua")
dofile(LockOn_Options.script_path.."PHONE/PHONE_defs.lua")
dofile(LockOn_Options.script_path.."Systems/CMFD/threats.lua")

local PERIOD = 0.1              -- s between updates
local NM = 0.000539957          -- NM in 1 m
local ROUNDNESS = 0.0015        -- largest gap between a line and the true circle, in screen units

local HSD_RAD_SEL = get_param_handle("HSD_RAD_SEL")
local HSD_FORMAT = get_param_handle("CMFD_HSD_FORMAT")
local HSD_INT_CHECKED = get_param_handle("CMFD_HSD_INT_CHECKED")
local ADHSI_RAD_SEL = get_param_handle("ADHSI_RAD_SEL")
local HSD_HSI_ORIGIN = get_param_handle("HSD_HSI_ORIGIN")
local AVIONICS_HDG = get_param_handle("AVIONICS_HDG")
local CMFD_NAV_FYT = get_param_handle("CMFD_NAV_FYT")

local PHONE_ON = get_param_handle("PHONE_ON")
local PHONE_APP_SHOWN = get_param_handle("PHONE_APP")
local PHONE_RANGE = get_param_handle("PHONE_RANGE")
local PHONE_MAP_X = get_param_handle("PHONE_MAP_X")          -- centre of the map of the waypoint app
local PHONE_MAP_Z = get_param_handle("PHONE_MAP_Z")
local PHONE_WPT_NUMBER = get_param_handle("PHONE_WPT_NUMBER")
local PHONE_WPT_USED = get_param_handle("PHONE_WPT_USED")
local PHONE_WPT_FREE = get_param_handle("PHONE_WPT_FREE")
PHONE_WPT_FREE:set(1)
local PHONE_THREAT = get_param_handle("PHONE_SA_THREAT")
PHONE_THREAT:set(" ")

local FIRST_AIRFIELD, LAST_AIRFIELD = 91, 100       -- nearest airfields at the start, in nav_fyt_list (nav.lua)

local threats = {}
local route = {}
local displays = {}
local elapsed = PERIOD

local function handles(prefix, count, fields)
    local list = {}
    for i = 1, count do
        list[i] = {}
        for _, field in ipairs(fields) do list[i][field] = get_param_handle(prefix .. i .. "_" .. field) end
    end
    return list
end

local function bearing(x, y) return math.deg(math.atan2(y, x)) % 360 end

local function phone_map()
    local app = PHONE_APP_SHOWN:get()
    if PHONE_ON:get() ~= 1 or app ~= PHONE_APP.SA and app ~= PHONE_APP.WAYPOINT then return nil end
    local x, z
    if app == PHONE_APP.WAYPOINT then
        x, z = PHONE_MAP_X:get(), PHONE_MAP_Z:get()
        local free = 1
        while free < 79 and nav_fyt_list[free + 1] do free = free + 1 end       -- 80 to 89 are the MARK points
        PHONE_WPT_FREE:set(free)
        PHONE_WPT_USED:set(nav_fyt_list[PHONE_WPT_NUMBER:get() + 1] and 1 or 0)
    end
    return {x = x, z = z, y = PHONE.MAP_Y, radius = PHONE.MAP_RADIUS, edge = PHONE.MAP_EDGE, range = PHONE_RANGE:get(), areas = true, waypoints = true}
end

-- What this CMFD shows. y: centre of the map; radius: compass rose; edge: limit of the map;
-- bottom: lowest point, from the centre (screen units)
local function cmfd_map(display)
    local page = display.FORMAT:get()
    if page == SUB_PAGE_ID.HSD then
        local format = HSD_FORMAT:get()
        if format ~= CMFD_HSD_FORMAT_IDS.HSD and format ~= CMFD_HSD_FORMAT_IDS.DCTL then return nil end
        local y = HSD_HSI_ORIGIN:get()
        return {y = y, radius = CMFD_MAP.HSD_RADIUS, edge = CMFD_MAP.HSD_EDGE, range = HSD_RAD_SEL:get(),
            bottom = CMFD_MAP.HSD_BOTTOM - y, areas = HSD_INT_CHECKED:get() == 0}
    elseif page == SUB_PAGE_ID.ADHSI then
        local view = display.VIEW:get()
        if view == ADHSI_VIEW_IDS.ADI then return nil end
        local full = view == ADHSI_VIEW_IDS.HSI
        local radius = full and CMFD_MAP.HSI_RADIUS or CMFD_MAP.SPLIT_RADIUS
        return {y = full and CMFD_MAP.HSI_Y or CMFD_MAP.SPLIT_Y, radius = radius, edge = radius * CMFD_MAP.ADHSI_EDGE,
            range = ADHSI_RAD_SEL:get(), areas = display.DCLT:get() == 0, waypoints = display.DCLT:get() == 0}
    end
end

-- Height on the screen of a point of the map, from its centre. x: north, y: east
local function height(x, y)
    local heading = math.rad(AVIONICS_HDG:get())
    return x * math.cos(heading) + y * math.sin(heading)
end

-- Cuts the part of the line below the bottom of the map
local function cut_line(map, x1, y1, x2, y2)
    if not map.bottom then return x1, y1, x2, y2 end
    local h1, h2 = height(x1, y1) - map.bottom, height(x2, y2) - map.bottom
    if h1 <= 0 and h2 <= 0 then return nil end
    if h1 < 0 or h2 < 0 then
        local t = h1 / (h1 - h2)
        local x, y = x1 + t * (x2 - x1), y1 + t * (y2 - y1)
        if h1 < 0 then x1, y1 = x, y else x2, y2 = x, y end
    end
    return x1, y1, x2, y2
end

local function valid(point)
    return point and point.lat and point.lon and math.abs(point.lat) <= 90 and math.abs(point.lon) <= 180
end

-- The DTC has priority; the nearest SAM sites use the free circles
local function find_circles(own_x, own_y)
    for _, threat in ipairs(threats) do
        threat.distance = math.sqrt((threat.x - own_x) ^ 2 + (threat.y - own_y) ^ 2) - threat.range
    end
    table.sort(threats, function(a, b) return a.distance < b.distance end)
    local circles = {}
    for k = 110, 130 do
        local area = nav_fyt_list[k]
        if valid(area) and area.radius then
            circles[#circles + 1] = {number = k - 110, x = area.lat_m, y = area.lon_m, range = area.radius / NM}
        end
    end
    for _, threat in ipairs(threats) do
        if #circles >= CMFD_MAP.CIRCLES then break end
        circles[#circles + 1] = threat
    end
    return circles
end

-- Part of the circle inside the map: middle and half of the arc, in rad, seen from the centre of the circle
local function visible_arc(x, y, radius, edge)
    local distance = math.sqrt(x * x + y * y)
    if distance + radius <= edge then return 0, math.pi end
    if distance >= edge + radius or radius >= edge + distance then return nil end
    return math.atan2(-y, -x), math.acos((distance ^ 2 + radius ^ 2 - edge ^ 2) / (2 * distance * radius))
end

local function draw_circles(display, map, circles, own_x, own_y, scale)
    local arcs, wanted = {}, 0
    for i, label in ipairs(display.circles) do
        local circle = map.areas and circles[i]
        local kind = 0
        if circle then
            local x, y, radius = (circle.x - own_x) * scale, (circle.y - own_y) * scale, circle.range * scale
            local distance = math.sqrt(x * x + y * y)
            if distance < map.edge and (not map.bottom or height(x, y) > map.bottom) then
                kind = circle.name and 2 or 1
                label.NAME:set(circle.name or "-")
                label.NUMBER:set(circle.number or 0)
                label.BRG:set(bearing(x, y))
                label.DIST:set(distance)
            end
            local middle, half = visible_arc(x, y, radius, map.edge)
            if middle and radius > ROUNDNESS then
                local lines = math.max(6, math.ceil(half / math.acos(1 - ROUNDNESS / radius)))
                wanted = wanted + lines
                arcs[#arcs + 1] = {x = x, y = y, radius = radius, middle = middle, half = half, lines = lines}
            end
        end
        label.KIND:set(kind)
    end

    local share, used = math.min(1, #display.lines / math.max(wanted, 1)), 0
    for _, arc in ipairs(arcs) do
        local lines = math.max(3, math.floor(arc.lines * share))
        if used + lines > #display.lines then break end
        local step = 2 * arc.half / lines
        for i = 1, lines do
            local a = arc.middle - arc.half + (i - 1) * step
            local x1, y1, x2, y2 = cut_line(map, arc.x + arc.radius * math.cos(a), arc.y + arc.radius * math.sin(a),
                arc.x + arc.radius * math.cos(a + step), arc.y + arc.radius * math.sin(a + step))
            local line = display.lines[used + i]
            if x1 then
                line.BRG:set(bearing(x1, y1))
                line.DIST:set(math.sqrt(x1 * x1 + y1 * y1))
                line.BRG2:set(bearing(x2 - x1, y2 - y1))        -- to the other end
                line.LENGTH:set(math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2))
            else
                line.LENGTH:set(0)
            end
        end
        used = used + lines
    end
    for i = used + 1, display.used do display.lines[i].LENGTH:set(0) end
    display.used = used
end

local function draw_waypoints(display, map, own_x, own_y, scale)
    local used = 0
    if map.waypoints then
        local fyt = not display.airfields and CMFD_NAV_FYT:get()        -- already drawn by the CMFD page
        for k = 1, 100 do
            local point = nav_fyt_list[k]
            if used < #display.waypoints and k - 1 ~= fyt and not (display.airfields and k >= FIRST_AIRFIELD) and valid(point) and point.lat_m then
                local x, y = (point.lat_m - own_x) * scale, (point.lon_m - own_y) * scale
                local distance = math.sqrt(x * x + y * y)
                if distance < map.edge - 0.05 then
                    used = used + 1
                    local out = display.waypoints[used]
                    out.ON:set(1)
                    out.NUMBER:set(k - 1)
                    out.BRG:set(bearing(x, y))
                    out.DIST:set(distance)
                end
            end
        end
    end
    for i = used + 1, #display.waypoints do display.waypoints[i].ON:set(0) end
end

local function draw_airfields(display, map, own_x, own_y, scale)
    for i, out in ipairs(display.airfields) do
        local point = nav_fyt_list[FIRST_AIRFIELD + i - 1]
        local on = 0
        if valid(point) and point.lat_m and point.code then
            local x, y = (point.lat_m - own_x) * scale, (point.lon_m - own_y) * scale
            local distance = math.sqrt(x * x + y * y)
            if distance < map.edge - 0.05 then
                on = 1
                local code = tostring(point.code)
                out.NAME:set(code:find("^%a") and code or "A" .. code)       -- text that looks like a number crashes the drawing
                out.BRG:set(bearing(x, y))
                out.DIST:set(distance)
            end
        end
        out.ON:set(on)
    end
end

-- Legs of the mission route, cut at the edge of the map
local function draw_route(display, map, own_x, own_y, scale)
    for i, line in ipairs(display.legs) do
        local a, b = route[i], route[i + 1]
        local length = 0
        if a and b then
            local x, y = (a.x - own_x) * scale, (a.y - own_y) * scale
            local dx, dy = (b.x - a.x) * scale, (b.y - a.y) * scale
            local size = dx * dx + dy * dy
            local half = (x * dx + y * dy) / math.max(size, 1e-12)
            local inside = half * half - (x * x + y * y - map.edge * map.edge) / math.max(size, 1e-12)
            if size > 1e-12 and inside > 0 then
                local from, to = math.max(0, -half - math.sqrt(inside)), math.min(1, -half + math.sqrt(inside))
                if to > from then
                    length = (to - from) * math.sqrt(size)
                    x, y = x + from * dx, y + from * dy
                    line.BRG:set(bearing(x, y))
                    line.DIST:set(math.sqrt(x * x + y * y))
                    line.BRG2:set(bearing(dx, dy))
                end
            end
        end
        line.LENGTH:set(length)
    end
end

-- Nearest SAM ring: how far we are from it. threats is sorted by that distance
local function warn_threat()
    local threat = threats[1]
    if not threat then
        PHONE_THREAT:set("No known SAM")
    elseif threat.distance < 0 then
        PHONE_THREAT:set("INSIDE " .. threat.name .. " RANGE")
    else
        PHONE_THREAT:set(string.format("%s ring in %.0f NM", threat.name, threat.distance * NM))
    end
end

function update_map()
    elapsed = elapsed + update_time_step
    if elapsed < PERIOD then return end
    elapsed = 0

    local own_x, _, own_y = sensor_data.getSelfCoordinates()
    local circles
    for _, display in ipairs(displays) do
        local map = display.get_map(display)
        display.ON:set(map and 1 or 0)
        if map then
            circles = circles or find_circles(own_x, own_y)
            local scale = NM / map.range * map.radius
            display.Y:set(map.y)
            local x, y = map.x or own_x, map.z or own_y
            draw_circles(display, map, circles, x, y, scale)
            draw_waypoints(display, map, x, y, scale)
            if display.airfields then
                draw_airfields(display, map, x, y, scale)
                draw_route(display, map, x, y, scale)
                warn_threat()
            end
        end
    end
end

function post_initialize_map()
    threats = load_mission_threats()
    get_param_handle("CMFD_MAP_ZERO"):set(0)
    for i = 1, 4 do        -- 3 and 4: rear CMFDs
        local prefix = "CMFD" .. i
        displays[i] = {
            get_map = cmfd_map,
            used = CMFD_MAP.LINES,
            FORMAT = get_param_handle(prefix .. "Format"),
            DCLT = get_param_handle(prefix .. "DCLT"),
            VIEW = get_param_handle(prefix .. "_ADHSI_VIEW"),
            ON = get_param_handle(prefix .. "_MAP_ON"),
            Y = get_param_handle(prefix .. "_MAP_Y"),
            lines = handles(prefix .. "_MAP_LINE", CMFD_MAP.LINES, {"DIST", "BRG", "BRG2", "LENGTH"}),
            circles = handles(prefix .. "_MAP_CIRCLE", CMFD_MAP.CIRCLES, {"KIND", "NAME", "NUMBER", "DIST", "BRG"}),
            waypoints = handles(prefix .. "_MAP_WP", CMFD_MAP.WAYPOINTS, {"ON", "NUMBER", "DIST", "BRG"}),
        }
    end

    route = get_mission_route() or {}
    local phone = {
        get_map = phone_map,
        used = PHONE.MAP_LINES,
        ON = get_param_handle("PHONE_MAP_ON"),
        Y = get_param_handle("PHONE_MAP_Y"),
        lines = handles("PHONE_MAP_LINE", PHONE.MAP_LINES, {"DIST", "BRG", "BRG2", "LENGTH"}),
        legs = handles("PHONE_MAP_LEG", PHONE.MAP_ROUTE, {"DIST", "BRG", "BRG2", "LENGTH"}),
        circles = handles("PHONE_MAP_CIRCLE", CMFD_MAP.CIRCLES, {"KIND", "NAME", "NUMBER", "DIST", "BRG"}),
        waypoints = handles("PHONE_MAP_WP", PHONE.MAP_WAYPOINTS, {"ON", "NUMBER", "DIST", "BRG"}),
        airfields = handles("PHONE_MAP_AF", PHONE.MAP_AIRFIELDS, {"ON", "NAME", "DIST", "BRG"}),
    }
    displays[#displays + 1] = phone
    for _, display in ipairs(displays) do
        for _, circle in ipairs(display.circles) do circle.NAME:set("-") end
    end
    for _, airfield in ipairs(phone.airfields) do airfield.NAME:set("-") end
end
