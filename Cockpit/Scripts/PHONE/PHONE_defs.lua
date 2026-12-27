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
    MOVE_TIME = 1.0,        -- s to come from the shelf or to go back
    PAGE_STEP = 8,          -- lines moved by UP and DOWN of the screen
    MAP_LINES = 160,        -- shared by all the circles of the map
    MAP_WAYPOINTS = 24,
    MAP_AIRFIELDS = 10,
    MAP_ROUTE = 24,         -- legs of the route
    TEXT_WIDTH = 15.6,      -- space for one line of text, in heights of the font
    NOTES = 9,              -- lines of the notepad; the keyboard uses lines 11 to 17
    KEYS_ROW = 11,
    MAP_Y = -0.2, MAP_RADIUS = 0.88, MAP_EDGE = 0.96,
}

PHONE_APP = {HOME = 0, SA = 1, CHECKLIST = 2, AIRFIELDS = 3, WEAPONS = 4, NOTES = 5, WAYPOINT = 6,
    COORDS = 7}             -- opened from the waypoint app, without an icon
PHONE_KEYS = {}             -- six in each line
for key in ("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-/"):gmatch(".") do PHONE_KEYS[#PHONE_KEYS + 1] = key end
for _, key in ipairs({"SPACE", "DEL", "NEXT"}) do PHONE_KEYS[#PHONE_KEYS + 1] = key end
-- Map waypoint: buttons in lines 14-15 and 16-17. {text, first column, last column}
PHONE_WPT_BUTTONS = {
    {{"LEFT", 1, 1}, {"RIGHT", 2, 2}, {"UP", 3, 3}, {"DOWN", 4, 4}, {"OUT", 5, 5}, {"IN", 6, 6}},
    {{"WP -", 1, 1}, {"SAVE", 2, 4}, {"WP +", 5, 5}, {"ME", 6, 6}},
}
-- Coordinates of the waypoint: each line of keys uses two lines of text, from line 8. {text, first column, last column}
PHONE_COORD_ROW = 8
PHONE_COORD_KEYS = {
    {{"1", 1, 2}, {"2", 3, 4}, {"3", 5, 6}},
    {{"4", 1, 2}, {"5", 3, 4}, {"6", 5, 6}},
    {{"7", 1, 2}, {"8", 3, 4}, {"9", 5, 6}},
    {{"N/S E/W", 1, 2}, {"0", 3, 4}, {"DEL", 5, 6}},
    {{"NEXT", 1, 3}, {"SHOW", 4, 6}},
}
PHONE_STYLE = {NORMAL = 1, DIM = 2, GREEN = 3, HEADING = 4}
