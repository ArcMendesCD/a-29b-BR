-- Map of the HSD and ADHSI pages. Shared by Systems/CMFD/map.lua, Indicator/CMFD_MAP.lua and Indicator/CMFD_ADHSI.lua.
-- Screen units: 1 is half the width of the CMFD.
CMFD_MAP = {
    LINES = 320,            -- shared by all the circles of one CMFD
    CIRCLES = 21,
    WAYPOINTS = 24,

    LEGS = 24,              -- lines of the route on the HSD

    HSD_DEP_Y = -0.25, HSD_DEP_RADIUS = 0.9,    -- centre and compass rose of the HSD, depressed: more of what is ahead
    HSD_CTR_Y = 0.04, HSD_CTR_RADIUS = 0.62,    -- centred: the same in all directions
    HSD_SIDE = 0.74, HSD_BOTTOM = -0.70,        -- limits of the map: button labels and line above the data
    SPLIT_Y = -0.61, SPLIT_RADIUS = 0.445,      -- lower half of the ADHSI
    HSI_Y = 0, HSI_RADIUS = 0.68,               -- full page
    ADHSI_EDGE = 1.42,                          -- in radii: keeps the map below the dividing line
}

ADHSI_VIEW_IDS = {SPLIT = 0, ADI = 1, HSI = 2}
