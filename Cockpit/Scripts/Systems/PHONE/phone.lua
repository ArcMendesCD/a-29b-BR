-- Phone on a cockpit mount, by Pipo. It has its own battery and works without electrical power.
-- It lies on the shelf at the left of the CMFD and comes out with a click. Nothing is computed while it is there. The map of the SA page is drawn by Systems/CMFD/map.lua.
dofile(LockOn_Options.script_path.."command_defs.lua")
dofile(LockOn_Options.script_path.."PHONE/PHONE_defs.lua")
dofile(LockOn_Options.script_path.."Systems/PHONE/content.lua")

local Terrain = require('terrain')

local dev = GetSelf()
local MOVE_STEP = 0.02           -- s between updates, for a smooth movement
local UPDATE_TIME = 0.1          -- s between updates of the screen
make_default_activity(MOVE_STEP)
local sensor_data = get_base_data()

local NM = 0.000539957
local M_FT = 3.28084
local MPS_KT = 1.943844
local RANGES = {1, 2, 5, 10, 20, 40, 80, 160}       -- NM; 1 and 2 only to place a waypoint
local SA_FIRST_RANGE = 3
local LAST_WAYPOINT = 79                            -- 80 to 89 are the MARK points, 90 to 99 the airfields
local AIRFIELDS_LISTED = 30
local VHF_MIN, VHF_MAX, UHF_MIN, UHF_MAX = 118e6, 156e6, 225e6, 400e6

-- Parameters: only changes are sent. DCS turns text that looks like a number into a number, and drawing it
-- as text crashes the game, so every text starts with a letter, a space or a symbol.
local sent = {}
local handles = {}
local function put(name, value)
    if sent[name] == value then return end
    sent[name] = value
    handles[name] = handles[name] or get_param_handle(name)
    handles[name]:set(value)
end
local function put_text(name, text)
    text = tostring(text or "")
    if text == "" then text = " " end
    if tonumber(text) then text = text .. " ." end
    put(name, text)
end

local on = PHONE.TEST       -- taken out by the pilot
local out = 0               -- 0 on the shelf, 1 in front of the pilot; the screen lights up only at 1
local elapsed = 0
local stowed = false         -- phone and mount taken out of the cockpit
local app = PHONE_APP.HOME
local home_sel = 1
local range_index = 5
local notes, note_line = {}, 1
for i = 1, PHONE.NOTES do notes[i] = "" end
local wpt = {}              -- x, y: centre of the map (nil: our position); number: chosen by the pilot; saved, steer: last one
local groups = {[PHONE_APP.CHECKLIST] = PHONE_CHECKLISTS, [PHONE_APP.WEAPONS] = PHONE_GUIDES}
local TITLES = {[PHONE_APP.HOME] = "Home", [PHONE_APP.SA] = "Situation", [PHONE_APP.CHECKLIST] = "Checklist",
    [PHONE_APP.AIRFIELDS] = "Nearest airfields", [PHONE_APP.WEAPONS] = "Weapons guide",
    [PHONE_APP.NOTES] = "Notepad", [PHONE_APP.WAYPOINT] = "Map waypoint",
    [PHONE_APP.COORDS] = "Coordinates"}
local place = {}            -- per app: selected line of the list, and page open with its line
local shown = {first = 1, count = 0, list = false}      -- lines on the screen, for the touch zones
local shown_page
local done = {}             -- checklist items already ticked: done[group][item]
local airfields, radios = {}, nil
for id in pairs(TITLES) do place[id] = {list = 1, open = nil, line = 1} end

local function clamp(value, low, high) return math.max(low, math.min(high, value)) end

local function text_width(text)
    local width = 0
    for i = 1, #text do width = width + (PHONE_TEXT_WIDTHS[text:byte(i) - 31] or 100) end
    return width / 100
end

-- Cuts the text that would run over its value
local function fit(text, value)
    local space = PHONE.TEXT_WIDTH - (value and value ~= "" and text_width(value) + 0.4 or 0)
    if text_width(text) <= space then return text end
    while #text > 0 and text_width(text) > space - 0.7 do text = text:sub(1, -2) end
    return text .. ".."
end

-- lines: list of {text, value, style}. selected: line kept in sight and highlighted if show is true, else the first line
local function show_lines(lines, selected, show)
    selected = selected or 1
    local page = app .. "/" .. tostring(place[app].open)
    if page ~= shown_page then shown_page, shown.first = page, 1 end
    local first = show and clamp(shown.first, selected - PHONE.ROWS + 1, selected) or selected
    first = clamp(first, 1, math.max(1, #lines - PHONE.ROWS + 1))
    shown.first, shown.count, shown.list = first, #lines, show and true or false
    for i = 1, PHONE.ROWS do
        local line = lines[first + i - 1]
        put_text("PHONE_ROW" .. i .. "_TEXT", line and fit(line[1], line[2]))
        put_text("PHONE_ROW" .. i .. "_VALUE", line and line[2])
        put("PHONE_ROW" .. i .. "_STYLE", line and (line[3] or PHONE_STYLE.NORMAL) or 0)
    end
    put("PHONE_ROW_SEL", show and #lines > 0 and selected - first + 1 or 0)
end

------------------------------------------------------------------ airfields
local function position()
    local x, _, z = sensor_data.getSelfCoordinates()
    return x, z
end

local function bearing_distance(field)
    local x, y = position()
    local dx, dy = field.x - x, field.y - y
    return math.deg(math.atan2(dy, dx)) % 360, math.sqrt(dx * dx + dy * dy)
end

local function load_airfields()
    for id, info in pairs(get_terrain_related_data("Airdromes") or {}) do
        local point = info.reference_point
        if point and point.x and point.y and info.abandoned ~= true then
            local name = type(info.names) == "table" and info.names.en or info.display_name or info.code or info.id
            airfields[#airfields + 1] = {id = id, info = info, x = point.x, y = point.y,
                name = tostring(name or "Airfield"), code = tostring(info.code or "")}
        end
    end
end

local function sort_airfields()
    for _, field in ipairs(airfields) do _, field.distance = bearing_distance(field) end
    table.sort(airfields, function(a, b) return a.distance < b.distance end)
end

-- Runways and tower frequencies, read once, when the airfield is opened
local function airfield_details(field)
    if field.details then return field.details end
    local details = {}
    pcall(function()
        for _, runway in pairs(Terrain.getRunwayList(field.info.roadnet)) do
            local length = runway.edge1x and runway.edge2x
                and math.sqrt((runway.edge1x - runway.edge2x) ^ 2 + (runway.edge1y - runway.edge2y) ^ 2)
            details[#details + 1] = {"Runway " .. tostring(runway.edge1name) .. "/" .. tostring(runway.edge2name),
                length and string.format("%.0f m", length) or ""}
        end
    end)
    pcall(function()
        radios = radios or Terrain.getRadio() or {}
        local own = {["airfield" .. tostring(field.id) .. "_0"] = true}
        for _, id in pairs(field.info.radio or {}) do own[id] = true end
        for _, radio in pairs(radios) do
            if own[radio.radioId] then
                for _, frequency in pairs(radio.frequency or {}) do
                    local hz = frequency[2]
                    local band = hz >= VHF_MIN and hz <= VHF_MAX and "Tower VHF" or hz >= UHF_MIN and hz <= UHF_MAX and "Tower UHF"
                    if band then details[#details + 1] = {band, string.format("%.3f MHz", hz / 1e6)} end
                end
            end
        end
    end)
    pcall(function() field.elevation = Terrain.GetHeight(field.x, field.y) * M_FT end)
    field.details = details
    return details
end

local function show_airfields(state)
    if #airfields == 0 then return show_lines({{"No airfield data", "", PHONE_STYLE.DIM}}) end
    local lines = {}
    if state.open then
        local field = airfields[state.open]
        local bearing, distance = bearing_distance(field)
        local vx, _, vz = sensor_data.getSelfVelocity()
        local speed = math.sqrt(vx * vx + vz * vz)
        lines = {{field.name, field.code, PHONE_STYLE.HEADING}, {"Bearing", string.format("%03.0f deg", bearing)},
            {"Distance", string.format("%.1f NM", distance * NM)},
            {"Time at this speed", speed > 20 and string.format("%.0f min", distance / speed / 60) or "-"}}
        for _, line in ipairs(airfield_details(field)) do lines[#lines + 1] = line end
        lines[#lines + 1] = {"Elevation", field.elevation and string.format("%.0f ft", field.elevation) or "-"}
        return show_lines(lines, state.line)
    end
    for i = 1, math.min(#airfields, AIRFIELDS_LISTED) do
        local bearing, distance = bearing_distance(airfields[i])
        lines[i] = {airfields[i].name, string.format("%03.0f  %3.0f NM", bearing, distance * NM)}
    end
    show_lines(lines, state.list, true)
end

------------------------------------------------------------------ checklist and weapons
local function show_groups(state)
    local list, lines = groups[app], {}
    local ticks = app == PHONE_APP.CHECKLIST
    if not state.open then
        for i, group in ipairs(list) do
            local count = 0
            for _ in pairs(ticks and done[i] or {}) do count = count + 1 end
            local complete = ticks and count == #group[2]
            lines[i] = {group[1], ticks and (count .. " of " .. #group[2]) or ">", complete and PHONE_STYLE.GREEN or nil}
        end
        return show_lines(lines, state.list, true)
    end
    local marks = done[state.open] or {}
    for i, item in ipairs(list[state.open][2]) do
        if ticks then
            lines[i] = {(marks[i] and "[x] " or "[  ] ") .. item[1], item[2], marks[i] and PHONE_STYLE.GREEN or nil}
        else
            lines[i] = {item[1], item[2], not item[2] and PHONE_STYLE.HEADING or nil}
        end
    end
    show_lines(lines, state.line, ticks)
end

------------------------------------------------------------------ SA
local function show_sa()
    local vx, vy, vz = sensor_data.getSelfVelocity()
    put("PHONE_RANGE", RANGES[range_index])
    put_text("PHONE_SA_RANGE", "Range " .. RANGES[range_index] .. " NM")
    put_text("PHONE_SA_HEADING", string.format("HDG %03.0f", math.floor(get_param_handle("AVIONICS_HDG"):get() + 0.5) % 360))
    put_text("PHONE_SA_DATA", string.format("GS %.0f kt    ALT %.0f ft", math.sqrt(vx * vx + vz * vz) * MPS_KT,
        sensor_data.getBarometricAltitude() * M_FT))
end

------------------------------------------------------------------ notepad
-- Every line starts with "- ": text that looks like a number would crash the drawing
local function show_notes()
    local lines = {}
    for i, text in ipairs(notes) do lines[i] = {"- " .. text .. (i == note_line and "_" or "")} end
    show_lines(lines, note_line, true)
end

local function press_key(key)
    local text = notes[note_line]
    if key == "NEXT" then
        note_line = note_line % PHONE.NOTES + 1
    elseif key == "DEL" then
        if text == "" then note_line = math.max(1, note_line - 1) else notes[note_line] = text:sub(1, -2) end
    else
        text = text .. (key == "SPACE" and " " or key)
        if text_width("- " .. text .. "_") <= PHONE.TEXT_WIDTH then notes[note_line] = text end
    end
end

------------------------------------------------------------------ waypoint from the map
-- The cross is always in the centre: a touch on the map brings that point to the centre
local NAV = {}
for _, name in ipairs({"INDEX", "LAT", "LON", "ELV", "TIME"}) do NAV[name] = get_param_handle("CMFD_NAV_SET_" .. name) end
local NAV_FYT_SET = get_param_handle("CMFD_NAV_FYT_SET")
local UFCP_WPT_NUM_LAST = get_param_handle("UFCP_WPT_NUM_LAST")
local HEADING = get_param_handle("AVIONICS_HDG")
local WPT_FREE = get_param_handle("PHONE_WPT_FREE")         -- first free waypoint, from Systems/CMFD/map.lua
local WPT_USED = get_param_handle("PHONE_WPT_USED")         -- 1: PHONE_WPT_NUMBER exists

local function map_center()
    if wpt.x then return wpt.x, wpt.y end
    return position()
end

-- right, up: screen units of the page
local function pan(right, up)
    local x, y = map_center()
    local heading, scale = math.rad(HEADING:get()), RANGES[range_index] / NM / PHONE.MAP_RADIUS
    wpt.x = x + (up * math.cos(heading) - right * math.sin(heading)) * scale
    wpt.y = y + (up * math.sin(heading) + right * math.cos(heading)) * scale
    if wpt.saved then wpt.saved, wpt.steer, wpt.number = nil, nil, nil end
end

local function wpt_number()
    return wpt.saved or wpt.number or clamp(WPT_FREE:get(), 1, LAST_WAYPOINT)
end

local function change_number(step)
    wpt.number = (wpt_number() - 1 + step) % LAST_WAYPOINT + 1
    wpt.saved, wpt.steer = nil, nil
end

local function degrees(value, positive, negative, digits)
    local minutes = math.floor(math.abs(value) * 60000 + 0.5)
    return string.format("%s %0" .. digits .. "d %06.3f", value < 0 and negative or positive,
        math.floor(minutes / 60000), minutes % 60000 / 1000)
end

local function save_waypoint()
    local number = wpt_number()
    if wpt.saved then
        NAV_FYT_SET:set(number)
        wpt.steer = true
    elseif NAV.INDEX:get() < 0 then         -- same entry as the WPT page of the UFCP
        local x, y = map_center()
        local lat, lon = Terrain.convertMetersToLatLon(x, y)
        NAV.LAT:set(lat)
        NAV.LON:set(lon)
        NAV.ELV:set(Terrain.GetHeight(x, y) * M_FT)
        NAV.TIME:set(0)
        NAV.INDEX:set(number)
        UFCP_WPT_NUM_LAST:set(-1)           -- the UFCP reads it again
        wpt.saved, wpt.x, wpt.y = number, x, y
    end
end

local function show_waypoint()
    local x, y = map_center()
    local own_x, own_y = position()
    local dx, dy = x - own_x, y - own_y
    local heading, scale = math.rad(HEADING:get()), NM / RANGES[range_index] * PHONE.MAP_RADIUS
    local right, up = (dx * math.sin(heading) - dy * math.cos(heading)) * scale, -(dx * math.cos(heading) + dy * math.sin(heading)) * scale
    put("PHONE_OWN_X", right)
    put("PHONE_OWN_Y", up)
    put("PHONE_OWN_ON", right * right + up * up < PHONE.MAP_EDGE ^ 2 and 1 or 0)
    put("PHONE_RANGE", RANGES[range_index])
    put("PHONE_MAP_X", x)
    put("PHONE_MAP_Z", y)
    local lat, lon = Terrain.convertMetersToLatLon(x, y)
    put_text("PHONE_WPT_POS", degrees(lat, "N", "S", 2) .. "   " .. degrees(lon, "E", "W", 3))
    put_text("PHONE_WPT_FROM", string.format("BRG %03.0f   %.1f NM", math.floor(math.deg(math.atan2(dy, dx)) + 0.5) % 360,
        math.sqrt(dx * dx + dy * dy) * NM))
    put_text("PHONE_WPT_INFO", string.format("ELEV %.0f ft   Range %d NM", Terrain.GetHeight(x, y) * M_FT, RANGES[range_index]))
    local number = wpt_number()
    put("PHONE_WPT_NUMBER", number)
    put_text("PHONE_WPT_ACTION", (wpt.steer and "ACTIVE WP " or wpt.saved and "GO TO WP " or WPT_USED:get() == 1 and "REPLACE " or "SAVE WP ")
        .. string.format("%02d", number))
end

------------------------------------------------------------------ waypoint from typed coordinates
-- Degrees and minutes with three decimals, like the map waypoint page and the UFCP. Digits not typed count as zero.
local COORDS = {
    {name = "Latitude", key = "lat", degrees = 2, limit = 90, positive = "N", negative = "S"},
    {name = "Longitude", key = "lon", degrees = 3, limit = 180, positive = "E", negative = "W"},
}
local coord = {field = 1, message = nil}

local function open_coords()
    local lat, lon = Terrain.convertMetersToLatLon(map_center())
    coord = {field = 1, lat = {digits = "", negative = lat < 0}, lon = {digits = "", negative = lon < 0}}
    app = PHONE_APP.COORDS
end

local function coord_text(field)
    local entry = coord[field.key]
    local digits = entry.digits .. string.rep("_", field.degrees + 5 - #entry.digits)
    local d = field.degrees
    return string.format("%s %s %s.%s", entry.negative and field.negative or field.positive,
        digits:sub(1, d), digits:sub(d + 1, d + 2), digits:sub(d + 3))
end

-- nil without the degrees or out of the limits
local function coord_value(field)
    local entry = coord[field.key]
    local d = field.degrees
    if #entry.digits < d then return nil end
    local digits = entry.digits .. string.rep("0", d + 5 - #entry.digits)
    local minutes = tonumber(digits:sub(d + 1)) / 1000
    local value = tonumber(digits:sub(1, d)) + minutes / 60
    if minutes >= 60 or value > field.limit then return nil end
    return entry.negative and -value or value
end

local function show_coords_on_map()
    local values = {}
    for i, field in ipairs(COORDS) do
        values[i] = coord_value(field)
        if not values[i] then
            coord.field, coord.message = i, "Check the " .. field.name:lower()
            return
        end
    end
    local ok, x, y = pcall(Terrain.convertLatLonToMeters, values[1], values[2])
    if not ok or not x or not y then
        coord.message = "Not on this map"
        return
    end
    wpt = {x = x, y = y, number = not wpt.saved and wpt.number or nil}
    app = PHONE_APP.WAYPOINT
end

local function press_coord(key)
    local field = COORDS[coord.field]
    local entry = coord[field.key]
    coord.message = nil
    if key == "NEXT" then
        coord.field = coord.field % #COORDS + 1
    elseif key == "SHOW" then
        show_coords_on_map()
    elseif key == "DEL" then
        entry.digits = entry.digits:sub(1, -2)
    elseif key == "N/S E/W" then
        entry.negative = not entry.negative
    elseif #entry.digits < field.degrees + 5 then
        entry.digits = entry.digits .. key
        if coord.field == 1 and #entry.digits == field.degrees + 5 then coord.field = 2 end
    end
end

local function show_coords()
    local lines = {}
    for i, field in ipairs(COORDS) do lines[i] = {field.name, coord_text(field)} end
    lines[3] = {" "}
    lines[4] = {"Degrees, minutes 00 00.000", nil, PHONE_STYLE.DIM}
    lines[5] = {"SHOW: see it on the map", nil, PHONE_STYLE.DIM}
    lines[6] = {coord.message or " ", nil, PHONE_STYLE.HEADING}
    show_lines(lines, coord.field, true)
end

local function touch_coords(row, column)
    if row <= #COORDS then
        coord.field, coord.message = row, nil
        return
    end
    for _, key in ipairs(PHONE_COORD_KEYS[math.floor((row - PHONE_COORD_ROW) / 2) + 1] or {}) do
        if column >= key[2] and column <= key[3] then return press_coord(key[1]) end
    end
end

local WPT_ACTIONS = {
    ["LEFT"] = function() pan(-0.05, 0) end, ["RIGHT"] = function() pan(0.05, 0) end,
    ["UP"] = function() pan(0, 0.05) end, ["DOWN"] = function() pan(0, -0.05) end,
    ["OUT"] = function() range_index = math.min(range_index + 1, #RANGES) end,
    ["IN"] = function() range_index = math.max(range_index - 1, 1) end,
    ["WP -"] = function() change_number(-1) end, ["WP +"] = function() change_number(1) end,
    ["SAVE"] = save_waypoint, ["ME"] = function() wpt = {number = not wpt.saved and wpt.number or nil} end,
}

local function touch_waypoint(row, column)
    if row >= 14 then
        for _, button in ipairs(PHONE_WPT_BUTTONS[row <= 15 and 1 or 2]) do
            if column >= button[2] and column <= button[3] then WPT_ACTIONS[button[1]]() end
        end
    elseif row >= 4 then                    -- same places as the zones of the 3D model
        pan((column - 3.5) * 0.34, 1.48 - (row - 1) * 0.2 - PHONE.MAP_Y)
    else
        open_coords()
    end
end

local function show()
    local state = place[app]
    local title = TITLES[app]
    put("PHONE_APP", app)
    put("PHONE_HOME_SEL", home_sel)
    local time = math.floor(get_absolute_model_time() / 60) % 1440
    put_text("PHONE_CLOCK", string.format("%02d:%02d", math.floor(time / 60), time % 60))
    local map = app == PHONE_APP.SA or app == PHONE_APP.WAYPOINT
    put("PHONE_MAP_SHOWN", map and 1 or 0)
    if app == PHONE_APP.HOME or map then show_lines({}) end
    if app == PHONE_APP.SA then
        range_index = math.max(range_index, SA_FIRST_RANGE)
        put("PHONE_OWN_X", 0)
        put("PHONE_OWN_Y", 0)
        put("PHONE_OWN_ON", 1)
        show_sa()
    elseif app == PHONE_APP.WAYPOINT then
        show_waypoint()
    elseif app == PHONE_APP.COORDS then
        show_coords()
    elseif app == PHONE_APP.NOTES then
        show_notes()
    elseif app == PHONE_APP.AIRFIELDS then
        show_airfields(state)
    elseif groups[app] then
        show_groups(state)
        if state.open then title = groups[app][state.open][1] end
    end
    put_text("PHONE_TITLE", title)
end

------------------------------------------------------------------ buttons
local function move(step)
    local state = place[app]
    if app == PHONE_APP.HOME then
        home_sel = (home_sel - 1 + step) % PHONE_APP.WAYPOINT + 1
    elseif app == PHONE_APP.SA or app == PHONE_APP.WAYPOINT then
        range_index = clamp(range_index - (step > 0 and 1 or -1), app == PHONE_APP.SA and SA_FIRST_RANGE or 1, #RANGES)
    elseif app == PHONE_APP.NOTES then
        note_line = clamp(note_line + (step > 0 and 1 or -1), 1, PHONE.NOTES)
    elseif app == PHONE_APP.COORDS then
        coord.field = clamp(coord.field + (step > 0 and 1 or -1), 1, #COORDS)
    elseif not state.open then
        local count = groups[app] and #groups[app] or math.min(#airfields, AIRFIELDS_LISTED)
        if count > 0 then
            state.list = math.abs(step) == 1 and (state.list - 1 + step) % count + 1 or clamp(state.list + step, 1, count)
        end
    else
        state.line = clamp(state.line + step, 1, shown.list and shown.count or math.max(1, shown.count - PHONE.ROWS + 1))
    end
end

local function select(touched)
    local state = place[app]
    if app == PHONE_APP.HOME then
        app = home_sel          -- same order as PHONE_APP
        if app == PHONE_APP.AIRFIELDS then
            sort_airfields()
            place[app] = {list = 1, line = 1}
        end
    elseif app == PHONE_APP.NOTES then
        press_key("NEXT")
    elseif app == PHONE_APP.WAYPOINT then
        save_waypoint()
    elseif app == PHONE_APP.COORDS then
        press_coord("SHOW")
    elseif app ~= PHONE_APP.SA and not state.open then
        if groups[app] or airfields[state.list] then state.open, state.line = state.list, 1 end
    elseif app == PHONE_APP.CHECKLIST then
        local marks = done[state.open] or {}
        done[state.open] = marks
        marks[state.line] = not marks[state.line] and true or nil
        if marks[state.line] and not touched then move(1) end
    end
end

local function back()
    if app == PHONE_APP.HOME then
        on = false
    elseif place[app].open then
        place[app].open = nil
    elseif app == PHONE_APP.COORDS then
        app = PHONE_APP.WAYPOINT
    else
        app = PHONE_APP.HOME
    end
end

-- zone: six for each line, then BACK, HOME, UP and DOWN. Any touch picks the phone up from the shelf
local function touch(zone)
    local bar = zone - PHONE.COLUMNS * PHONE.ROWS
    if not on then
        on = true
    elseif bar == 1 then
        if app ~= PHONE_APP.HOME then back() end
    elseif bar == 2 then
        app = PHONE_APP.HOME
    elseif bar == 3 or bar == 4 then
        move((bar == 3 and -1 or 1) * (app == PHONE_APP.HOME and 1 or PHONE.PAGE_STEP))
    else
        local row = math.floor((zone - 1) / PHONE.COLUMNS) + 1
        local column = (zone - 1) % PHONE.COLUMNS + 1
        if app == PHONE_APP.HOME then       -- icons and their names: lines 1 to 5, 6 to 11 and 12 to 16
            if row <= 16 then
                home_sel = (row <= 5 and 0 or row <= 11 and 2 or 4) + (column <= PHONE.COLUMNS / 2 and 1 or 2)
                select(true)
            end
        elseif app == PHONE_APP.NOTES then
            local key = PHONE_KEYS[(row - PHONE.KEYS_ROW) * PHONE.COLUMNS + column]
            if row <= PHONE.NOTES then note_line = row elseif row >= PHONE.KEYS_ROW and key then press_key(key) end
        elseif app == PHONE_APP.WAYPOINT then
            touch_waypoint(row, column)
        elseif app == PHONE_APP.COORDS then
            touch_coords(row, column)
        elseif app == PHONE_APP.SA then     -- the range is in line 2
            if row <= 2 then range_index = range_index < #RANGES and range_index + 1 or SA_FIRST_RANGE end
        elseif shown.list and shown.first + row - 1 <= shown.count then
            local state = place[app]
            state[state.open and "line" or "list"] = shown.first + row - 1
            select(true)
        end
    end
end

-- The touch zones do not move with the phone: they are in the use pose and exist only while it is there.
-- The zone on the shelf exists only while the phone lies on it, or a touch would go through the screen to it.
local zones_state
local function update_zones()
    local state = stowed and "none" or out == 1 and "use" or out == 0 and "shelf" or "none"
    if state == zones_state then return end
    zones_state = state
    local function hide(name, value)
        local zone = get_clickable_element_reference(name)
        if zone then zone:hide(value) end
    end
    hide("PNT_PHONE_STOWED", state ~= "shelf")
    hide("PNT_PHONE_POWER", state ~= "use")
    for i = 1, PHONE.TOUCH do hide("PNT_PHONE_" .. i, state ~= "use") end
end

local function set_stowed(value)
    stowed = value
    if stowed then on, out = false, 0 end
    put("PHONE_OUT", out)
    put("PHONE_STOWED", stowed and 1 or 0)
    update_zones()
end

local TOUCH_FIRST = device_commands.PHONE_TOUCH_1
function SetCommand(command, value)
    if PHONE.TEST then print_message_to_user("Phone: button " .. command .. ", value " .. tostring(value)) end
    if value ~= 1 then return end
    if command == device_commands.PHONE_STOW then
        set_stowed(not stowed)
    elseif stowed then
        return
    elseif command >= TOUCH_FIRST and command < TOUCH_FIRST + PHONE.TOUCH then
        if out == (on and 1 or 0) then touch(command - TOUCH_FIRST + 1) end        -- not while it moves
    elseif command == device_commands.PHONE_TOGGLE then
        on = not on
    elseif command == device_commands.PHONE_TAKE then
        on = true
    elseif not on then
        return
    elseif command == device_commands.PHONE_UP then
        move(-1)
    elseif command == device_commands.PHONE_DOWN then
        move(1)
    elseif command == device_commands.PHONE_SELECT then
        select()
    elseif command == device_commands.PHONE_BACK then
        back()
    end
    local lit = on and out == 1
    if lit then show() end
    put("PHONE_ON", lit and 1 or 0)
end

function update()
    local target = on and 1 or 0
    if out ~= target then
        local step = MOVE_STEP / PHONE.MOVE_TIME
        out = clamp(out + (on and step or -step), 0, 1)
        put("PHONE_OUT", out * out * (3 - 2 * out))      -- slow at both ends
        elapsed = UPDATE_TIME
    end
    update_zones()
    if not on or out < 1 then return end
    elapsed = elapsed + MOVE_STEP
    if elapsed < UPDATE_TIME then return end
    elapsed = 0
    show()                  -- before it appears, so no old page is seen
    put("PHONE_ON", 1)
end

function post_initialize()
    load_airfields()
end

put("PHONE_ON", 0)
put("PHONE_STOWED", 0)
put("PHONE_OUT", 0)
put("PHONE_RANGE", RANGES[range_index])
for _, name in ipairs({"CLOCK", "TITLE", "SA_RANGE", "SA_HEADING", "SA_DATA", "WPT_POS", "WPT_FROM", "WPT_INFO", "WPT_ACTION"}) do put_text("PHONE_" .. name, " ") end
show_lines({})
put("PHONE_APP", app)
put("PHONE_MAP_SHOWN", 0)
put("PHONE_OWN_ON", 0)
put("PHONE_WPT_NUMBER", 1)
for _, name in ipairs({"TOGGLE", "UP", "DOWN", "SELECT", "BACK", "STOW", "TAKE"}) do dev:listen_command(device_commands["PHONE_" .. name]) end
for i = 1, PHONE.TOUCH do dev:listen_command(device_commands["PHONE_TOUCH_" .. i]) end

need_to_be_closed = false
