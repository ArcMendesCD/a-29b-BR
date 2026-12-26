-- Rear seat, by Pipo. The connectors REAR_* are in Cockpit_A-29B.EDM (copies of the front ones).

-- If DCS stops loading the cockpit because of the rear displays, set REAR_DISPLAYS_INSTALLED to false.
REAR_DISPLAYS_INSTALLED = true

-- "seat": drawn only for who sits behind, so the front seat keeps its frame rate. "always": drawn for both seats.
REAR_DISPLAYS_MODE = "seat"

-- Clickable points of the rear cockpit. Each seat only clicks on its own controls.
REAR_CLICKS_INSTALLED = true

CREW_FRONT = 0      -- values of get_player_crew_index()
CREW_REAR  = 1
