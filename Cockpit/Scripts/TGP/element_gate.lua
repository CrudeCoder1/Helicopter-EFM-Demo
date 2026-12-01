-- Native element getters are not a round-trip API (unset arrays return "").
-- Retain the Lua-assigned values in a temporary proxy while constructing the
-- page, then pass ONLY the original native element to Add. No renderer memory,
-- pointer ownership or extra camera/parser is involved.
local originalCreate=CreateElement
local records=setmetatable({},{__mode='k'})
CreateElement=function(kind)
    local native=originalCreate(kind);local fields={}
    local proxy=setmetatable({},{
        __index=function(_,key)if fields[key]~=nil then return fields[key] end;return native[key]end,
        __newindex=function(_,key,value)fields[key]=value;native[key]=value end,
    })
    records[proxy]={native=native,fields=fields}
    return proxy
end
local M={}
function M.native(proxy,side)
    local record=assert(records[proxy],'Element must be created in this page scope')
    local params,controllers={},{}
    for i,value in ipairs(record.fields.element_params or {})do params[i]=value end
    for i,value in ipairs(record.fields.controllers or {})do controllers[i]=value end
    params[#params+1]='AH6LMFD_'..side..'_TGP'
    controllers[#controllers+1]={'parameter_in_range',#params-1,.5,1.5}
    record.native.element_params=params;record.native.controllers=controllers
    return record.native
end
function M.restore()CreateElement=originalCreate end
return M
