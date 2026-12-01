-- Presentation only: keep the full navigation/database strings in their source
-- parameters, but bound the large CRT readouts and wrap INFO instead of shrinking.
local M = {PANEL_COLUMNS=30,PANEL_ROWS=14,FOOTER_COLUMNS=12}
function M.short(text,columns)
    if tonumber(text)~=nil then text='ID '..text end
    if #text<=columns then return text end
    return text:sub(1,columns-3)..'...'
end
function M.wrap(text,columns)
    local lines={}
    while #text>columns do
        local cut=columns
        for i=columns,2,-1 do if text:sub(i,i)==' ' then cut=i;break end end
        lines[#lines+1]=text:sub(1,cut):gsub('%s+$','')
        text=text:sub(cut+1):gsub('^%s+','')
    end
    lines[#lines+1]=text
    return lines
end
function M.panel(rows)
    local out={}
    for i=1,math.max(8,#rows) do
        if rows[i]~=nil then
            for _,line in ipairs(M.wrap(rows[i],M.PANEL_COLUMNS)) do out[#out+1]=line end
        end
    end
    if #out>M.PANEL_ROWS then
        for i=#out,M.PANEL_ROWS,-1 do out[i]=nil end
        out[M.PANEL_ROWS]='DISPLAY TEXT LIMIT'
    end
    return out
end
return M
