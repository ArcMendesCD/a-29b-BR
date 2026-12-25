-- Phone screen. Position: device_init.lua. Contents: Systems/PHONE/phone.lua
dofile(LockOn_Options.common_script_path.."devices_defs.lua")

indicator_type = indicator_types.COMMON
purposes       = {render_purpose.GENERAL}

-- Single page_subset on purpose: parallel subsets hang DCS 2.9 MT (Issue #15)
page_subsets = {
    [1] = LockOn_Options.script_path.."PHONE/page.lua",
}
pages = {
    [1] = {1},
}
init_pageID = 1
