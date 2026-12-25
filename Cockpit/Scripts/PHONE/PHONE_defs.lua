-- Phone on a cockpit mount, by Pipo. Shared by Systems/PHONE/phone.lua, Systems/CMFD/map.lua and PHONE/page.lua.
-- Screen units: 1 is half the width of the phone screen.
PHONE = {
    TEST = true,            -- first tests in DCS: starts open and shows a message for each button
    ROWS = 17,              -- lines of text
    MAP_LINES = 160,        -- shared by all the circles of the map
    MAP_WAYPOINTS = 24,
    MAP_AIRFIELDS = 10,
    MAP_ROUTE = 24,         -- legs of the route
    MAP_Y = -0.2, MAP_RADIUS = 0.88, MAP_EDGE = 0.96,
}

PHONE_APP = {HOME = 0, SA = 1, CHECKLIST = 2, AIRFIELDS = 3, WEAPONS = 4}
PHONE_STYLE = {NORMAL = 1, DIM = 2, GREEN = 3, HEADING = 4}
