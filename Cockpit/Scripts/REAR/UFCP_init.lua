-- Rear UFCP: repeats the front one
dofile(LockOn_Options.script_path.."UFCP/UFCP_pageID_defs.lua")
dofile(LockOn_Options.common_script_path.."devices_defs.lua")
dofile(LockOn_Options.script_path.."materials.lua")
dofile(LockOn_Options.script_path.."Indicator/utils.lua")

indicator_type = indicator_types.COMMON
purposes       = {render_purpose.GENERAL}
page_subsets   = {[SUB_PAGE_ID.BASE] = LockOn_Options.script_path.."REAR/UFCP_page.lua"}   -- a single one (Issue #15)
pages          = {[PAGE_ID] = {SUB_PAGE_ID.BASE}}
init_pageID    = PAGE_ID
