-- The rear displays reuse the pages of the front ones. rear_page_begin / rear_page_end go around the front page.

local saved

-- cmfd: 3 for the left CMFD, 4 for the right one, nil for the other displays
function rear_page_begin(cmfd)
    saved = {Add = Add, get_param_handle = get_param_handle}
    if cmfd then
        -- The front CMFDs count themselves with CMFDNumber: the rear ones must not take part in it
        local number = {get = function() return cmfd end, set = function() end}
        get_param_handle = function(name)
            if name == "CMFDNumber" then return number end
            return saved.get_param_handle(name)
        end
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
    Add, get_param_handle = saved.Add, saved.get_param_handle
end
