-- The rear displays reuse the pages of the front ones. rear_page_begin / rear_page_end go around the front page.

local saved

-- cmfd: 1 for the left CMFD, 2 for the right one, nil for the other displays
function rear_page_begin(cmfd)
    saved = {Add = Add, get_param_handle = get_param_handle, GetRenderTarget = GetRenderTarget}
    if cmfd then
        -- The front CMFDs count themselves with CMFDNumber: the rear ones must not take part in it
        local number = {get = function() return cmfd end, set = function() end}
        get_param_handle = function(name)
            if name == "CMFDNumber" then return number end
            return saved.get_param_handle(name)
        end
        -- FLIR picture of the front CMFD on the same side, so the camera is not drawn again
        GetRenderTarget = function() return cmfd end
    end

    local root = CreateElement "ceSimple"
    root.name           = "rear_root"
    root.element_params = {"REAR_DISPLAYS"}
    root.controllers    = {{"parameter_compare_with_number", 0, 1}}
    Add(root)

    -- Everything without a parent goes under rear_root, which switches the whole display
    Add = function(object)
        local parent = object.parent_element
        if parent == nil or parent == "" then object.parent_element = "rear_root" end
        return saved.Add(object)
    end
end

function rear_page_end()
    Add, get_param_handle, GetRenderTarget = saved.Add, saved.get_param_handle, saved.GetRenderTarget
end
