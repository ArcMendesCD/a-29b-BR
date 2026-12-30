A-29B Super Tucano - DCSBrasil: Stream Deck profile
===================================================

Optional. The aircraft works without it.

WHAT IS INSIDE
  A-29B_XL.streamDeckProfile   profile for the Stream Deck XL (32 keys)
  A-29B.lua                    connects the A-29B to the Stream Deck

PAGES
  START           engine start and avionics, numbered in the order of the procedure
  LIGHTS & AIR    lights, ice protection, air conditioning and brightness
  FLIGHT          gear, flaps, autopilot, altimeter setting, volumes and heading
  MFD 1, MFD 2    the 28 buttons of each display, with the text of the display on the keys

YOU NEED
  1. DCS-ExportScript
     https://github.com/s-d-a/DCS-ExportScripts
  2. The DCS Interface plugin for the Stream Deck (made with version 1.0.4)
     https://github.com/charlestytler/streamdeck-dcs-interface/releases

INSTALLATION
  1. Install the two programs above, with their own instructions.
  2. In Saved Games\DCS\Scripts\DCS-ExportScript\Config.lua, IkarusPort must be 1725.
  3. Close DCS. Copy A-29B.lua to
     Saved Games\DCS\Scripts\DCS-ExportScript\ExportsModules\
  4. Double-click A-29B_XL.streamDeckProfile.
  5. Start DCS and enter the A-29B.

UPDATE
  Use the files that come with your version of the aircraft. Replace A-29B.lua,
  delete the old profile in the Stream Deck app and import the new one.

GOOD TO KNOW
  - A knob uses two keys, up and down. The lower key shows its position.
  - The HDG keys of the FLIGHT page need the ADHSI page open on one of the front displays.
    Without it, the key shows "ADHSI".
  - On the FLIR page, most texts appear only when the FLIR is ready.
  - Keys work but show no text: A-29B.lua is missing or old. Copy it again and restart DCS.
