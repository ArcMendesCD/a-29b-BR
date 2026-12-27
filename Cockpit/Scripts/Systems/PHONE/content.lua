-- Texts of the phone. {text, value}. A line without value is a heading in the guides.
-- A text that does not fit beside its value is cut with "..": see PHONE_TEXT_WIDTHS.
PHONE_CHECKLISTS = {
    {"Before start", {
        {"Parking brake", "SET"}, {"Throttle", "CUTOFF"}, {"Battery", "ON"}, {"Generator", "ON"},
        {"Fuel main pump", "AUTO"}, {"Fuel transfer", "AUTO"}, {"PMU", "AUTO"}, {"Ignition", "AUTO"}, {"Canopy", "CLOSED"},
    }},
    {"Engine start", {
        {"Throttle", "START"}, {"Starter", "ON"}, {"Ng above 57 %", "CHECK"}, {"T5 below 845 C", "CHECK"},
        {"Throttle", "IDLE"}, {"Avionics, 4 switches", "ON"}, {"Air conditioning", "ON"}, {"Pitot heat", "ON"},
        {"Beacon and strobe", "ON"},
    }},
    {"Before takeoff", {
        {"Flight controls", "FREE"}, {"Flaps", "HALF"}, {"Rudder trim", "RIGHT"}, {"Landing lights", "ON"},
        {"Cautions", "NONE"}, {"Parking brake", "RELEASED"},
    }},
    {"Takeoff and climb", {
        {"Throttle", "FULL"}, {"Rotate", "85-95 KT"}, {"Positive climb", "GEAR UP"}, {"Above 110 kt", "FLAPS UP"},
        {"Climb speed", "150-170 KT"}, {"Torque", "95 % MAX"},
    }},
    {"Attack", {
        {"Fuel and bingo", "CHECK"}, {"RWR", "ON"}, {"A/G or A/A mode", "SET"}, {"SMS weapon", "SELECT"},
        {"Laser code", "CHECK"}, {"Late arm", "ON"}, {"Master arm", "LIVE"},
    }},
    {"Approach and landing", {
        {"Master arm", "SAFE"}, {"Speed", "BELOW 150 KT"}, {"Landing gear", "3 GREEN"}, {"Flaps", "FULL"},
        {"Final speed", "95-105 KT"}, {"Touchdown", "85 KT"}, {"Reverse", "GROUND ONLY"},
    }},
    {"Shutdown", {
        {"Parking brake", "SET"}, {"Throttle", "IDLE"}, {"Lights and heat", "OFF"}, {"Avionics", "OFF"},
        {"Throttle", "CUTOFF"}, {"Fuel main pump", "OFF"}, {"Battery", "OFF"},
    }},
    {"Emergency: engine out", {
        {"Glide speed", "HOLD"}, {"Stores", "JETTISON"}, {"Fuel main pump", "AUTO"}, {"Restart", "TRY ONCE"},
        {"Nearest airfield", "SEE APP"}, {"Not possible", "EJECT"},
    }},
    {"Emergency: hydraulic", {
        {"Speed", "BELOW 150 KT"}, {"Gear emergency", "DOWN"}, {"Gear takes 9 s", "3 GREEN"}, {"Airbrake", "NOT AVAILABLE"},
        {"Wheel brakes", "WEAKER"},
    }},
}

PHONE_GUIDES = {
    {"GBU-12 (CCRP)", {
        {"PREPARE"}, {"Master arm", "LIVE"}, {"Late arm", "ON"}, {"Mode", "A/G"}, {"SMS page", "GBU-12, CCRP"},
        {"AIM"}, {"FLIR on target", "TDC DEPRESS"}, {"Laser code", "SET BEFORE"}, {"Laser", "ON"},
        {"RELEASE"}, {"HUD steering line", "FOLLOW"}, {"Weapon release", "HOLD"}, {"Laser until impact", "ON"},
    }},
    {"AGM-114K Hellfire", {
        {"PREPARE"}, {"Master arm", "LIVE"}, {"Late arm", "ON"}, {"Mode", "A/G"}, {"SMS page", "AGM-114"},
        {"AIM"}, {"FLIR on target", "TDC DEPRESS"}, {"Laser", "ON"}, {"Nose", "NEAR TARGET"},
        {"FIRE"}, {"Weapon release", "PRESS"}, {"Laser until impact", "ON"},
    }},
    {"APKWS rockets", {
        {"PREPARE"}, {"Master arm", "LIVE"}, {"Late arm", "ON"}, {"Mode", "A/G, CCIP"}, {"SMS page", "AGR20"},
        {"AIM"}, {"FLIR on target", "TDC DEPRESS"}, {"Laser", "ON"}, {"Nose", "ON TARGET"},
        {"FIRE"}, {"Weapon release", "PRESS"}, {"Laser until impact", "ON"},
    }},
    {"MAA-1B Piranha", {
        {"PREPARE"}, {"Master arm", "LIVE"}, {"Late arm", "ON"}, {"Mode", "A/A"}, {"Missile", "SELECT"},
        {"FIRE"}, {"Target in the seeker", "LOCK"}, {"Weapon release", "PRESS"}, {"Flares", "IF THREATENED"},
    }},
    {"FLIR and laser", {
        {"Active display", "DMS L / R"}, {"Move", "TDC"}, {"Track", "TDC DEPRESS"}, {"Zoom", "WIDE / NRW"},
        {"White or black hot", "POL"}, {"Look ahead", "CAGE"}, {"Laser", "LASR"}, {"Laser code", "CODE"},
    }},
    {"FLIR to a waypoint", {
        {"QUICK WAY"}, {"Choose the waypoint", "UFCP UP/DOWN"}, {"FLIR page", "PRESS WPT"}, {"Box around WPT", "MOVING"},
        {"Box gone", "ON THE POINT"}, {"Fine aim", "TDC"}, {"Stop the move", "WPT OR TDC"},
        {"ANY OTHER WAYPOINT"}, {"UFCP", "MENU, 0, 9"}, {"Cursor", "TO THE NUMBER"}, {"Number and", "ENTR"},
        {"Cursor", "UP TO WPT"}, {"Key", "0"},
        {"MESSAGES"}, {"NO WAYPOINT", "CREATE ONE"}, {"WPT NOT VISIBLE", "TURN AIRCRAFT"}, {"FLIR NOT READY", "WAIT FOR RDY"},
    }},
    {"Limits", {
        {"UP TO 300 KG OF STORES"}, {"G limit", "+7.0 / -3.5"}, {"Wing breaks", "+9.4 / -4.7"},
        {"MORE THAN 300 KG"}, {"G limit", "+5.5 / -2.5"}, {"Wing breaks", "+7.4 / -3.3"},
        {"SPEED"}, {"Gear and flaps", "150 KT"}, {"Alarm", "340 KT"}, {"Wing breaks", "385 KT"},
    }},
}

-- Width of the characters 32 to 126 of the font, in hundredths of its height
PHONE_TEXT_WIDTHS = {
    32, 40, 46, 84, 64, 95, 78, 27, 39, 39, 50, 84, 32, 36, 32, 34, 64, 64, 64, 64, 64, 64, 64, 64,
    64, 64, 34, 34, 84, 84, 84, 53, 100, 68, 69, 70, 77, 63, 58, 77, 75, 29, 29, 66, 56, 86, 75, 79,
    60, 79, 69, 63, 61, 73, 68, 99, 69, 61, 69, 39, 34, 39, 84, 50, 50, 61, 63, 55, 63, 62, 35, 63,
    63, 28, 28, 58, 28, 97, 63, 61, 63, 63, 41, 52, 39, 63, 59, 82, 59, 59, 52, 64, 34, 64, 84,
}
