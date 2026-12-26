-- Phone on a cockpit mount, by Pipo. Shared by Systems/PHONE/phone.lua, Systems/CMFD/map.lua and PHONE/page.lua.
-- Screen units: 1 is half the distance between the sides of the touch area (0.036 m).
-- The body, the screen connectors and the touch zones PNT_PHONE_* are in Cockpit_A-29B.EDM.

-- If DCS stops loading the cockpit because of the phone, set PHONE_INSTALLED to false: it also hides the body.
PHONE_INSTALLED = true

PHONE = {
    TEST = false,           -- true for tests in DCS: starts switched on and shows a message for each button
    ROWS = 17,              -- lines of text
    COLUMNS = 6,            -- touch zones in each line
    TOUCH = 106,            -- touch zones: 6 x 17 lines, then BACK, HOME, UP and DOWN
    MOVE_TIME = 0.8,        -- s to come out of the recess or to go back
    PAGE_STEP = 8,          -- lines moved by UP and DOWN of the screen
    MAP_LINES = 160,        -- shared by all the circles of the map
    MAP_WAYPOINTS = 24,
    MAP_AIRFIELDS = 10,
    MAP_ROUTE = 24,         -- legs of the route
    MAP_Y = -0.2, MAP_RADIUS = 0.88, MAP_EDGE = 0.96,
}

PHONE_APP = {HOME = 0, SA = 1, CHECKLIST = 2, AIRFIELDS = 3, WEAPONS = 4}
PHONE_STYLE = {NORMAL = 1, DIM = 2, GREEN = 3, HEADING = 4}
