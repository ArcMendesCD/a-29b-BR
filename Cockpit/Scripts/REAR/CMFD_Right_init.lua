-- Rear CMFD, Right side: number 4, with its own pages
dofile(LockOn_Options.script_path.."CMFD/CMFD_init_COMMON.lua")

purposes     = {render_purpose.GENERAL}
page_subsets = {[SUB_PAGE_ID.BASE] = LockOn_Options.script_path.."REAR/CMFD_Right_page.lua"}   -- a single one (Issue #15)
pages        = {[PAGE_ID] = {SUB_PAGE_ID.BASE}}
init_pageID  = PAGE_ID
