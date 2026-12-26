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
local RANGES = {5, 10, 20, 40, 80, 160}             -- NM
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
local range_index = 3
local groups = {[PHONE_APP.CHECKLIST] = PHONE_CHECKLISTS, [PHONE_APP.WEAPONS] = PHONE_GUIDES}
local TITLES = {[PHONE_APP.HOME] = "Home", [PHONE_APP.SA] = "Situation", [PHONE_APP.CHECKLIST] = "Checklist",
    [PHONE_APP.AIRFIELDS] = "Nearest airfields", [PHONE_APP.WEAPONS] = "Weapons guide"}
local place = {}            -- per app: selected line of the list, and page open with its line
local shown = {first = 1, count = 0, list = false}      -- lines on the screen, for the touch zones
local shown_page
local done = {}             -- checklist items already ticked: done[group][item]
local airfields, radios = {}, nil
for id in pairs(TITLES) do place[id] = {list = 1, open = nil, line = 1} end

local function clamp(value, low, high) return math.max(low, math.min(high, value)) end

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
        put_text("PHONE_ROW" .. i .. "_TEXT", line and line[1])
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
        lines[i] = {airfields[i].name:sub(1, 18), string.format("%03.0f  %3.0f NM", bearing, distance * NM)}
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

local function show()
    local state = place[app]
    local title = TITLES[app]
    put("PHONE_APP", app)
    put("PHONE_HOME_SEL", home_sel)
    local time = math.floor(get_absolute_model_time() / 60) % 1440
    put_text("PHONE_CLOCK", string.format("%02d:%02d", math.floor(time / 60), time % 60))
    if app == PHONE_APP.HOME or app == PHONE_APP.SA then show_lines({}) end
    if app == PHONE_APP.SA then
        show_sa()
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
        home_sel = (home_sel - 1 + step) % 4 + 1
    elseif app == PHONE_APP.SA then
        range_index = clamp(range_index - (step > 0 and 1 or -1), 1, #RANGES)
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
        local column = (zone - 1) % PHONE.COLUMNS < PHONE.COLUMNS / 2 and 1 or 2        -- half of the screen
        if app == PHONE_APP.HOME then       -- icons: lines 2 to 6 and 8 to 12
            local line = row >= 2 and row <= 6 and 0 or row >= 8 and row <= 12 and 1
            if line then
                home_sel = line * 2 + column
                select(true)
            end
        elseif app == PHONE_APP.SA then     -- the range is in line 2
            if row <= 2 then range_index = range_index % #RANGES + 1 end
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
for _, name in ipairs({"CLOCK", "TITLE", "SA_RANGE", "SA_HEADING", "SA_DATA"}) do put_text("PHONE_" .. name, " ") end
show_lines({})
put("PHONE_APP", app)
for _, name in ipairs({"TOGGLE", "UP", "DOWN", "SELECT", "BACK", "STOW", "TAKE"}) do dev:listen_command(device_commands["PHONE_" .. name]) end
for i = 1, PHONE.TOUCH do dev:listen_command(device_commands["PHONE_TOUCH_" .. i]) end

need_to_be_closed = false
