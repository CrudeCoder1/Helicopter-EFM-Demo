-- Presentation only. Physical screens, bezel locations and input IDs stay fixed.
local M={ASPECT=.56,INK=.00012,TITLE=.0075,KEY=.0064,BOTTOM=.0054,
    VALUE=.0080,BODY=.0070,SMALL=.0060,MAP_LABEL=.0054,
    LABEL_BOX={-.0006,.0140,-.0038,.0038}}
-- Wrap display copies, NEVER the editor scratch/database or mailbox payload.
function M.wrap(text,columns,limit)
    text=tostring(text or'');local lines={}
    for line in (text..'\n'):gmatch('(.-)\n')do
        while #line>columns do
            local cut=line:sub(1,columns+1):match('^.*()%s')
            if not cut or cut<columns/2 then cut=columns+1 end
            lines[#lines+1]=line:sub(1,cut-1);line=line:sub(cut):gsub('^%s+','')
        end
        lines[#lines+1]=line
    end
    if limit and #lines>limit then
        while #lines>limit do table.remove(lines)end
        lines[limit]=lines[limit]:sub(1,columns-3)..'...'
    end
    return table.concat(lines,'\n')
end
function M.frame(f)
    local out={}
    out.MESSAGE=M.wrap(f.ERROR~=''and f.ERROR or f.NOTICE,36,2)
    out.DETAIL_DISPLAY=M.wrap(f.DETAIL,28,8)
    out.CONFIRM_DISPLAY=M.wrap(f.CONFIRM,26,3)
    out.PROMPT_DISPLAY=M.wrap(f.PROMPT,28,2)
    out.ENTRY_DISPLAY=M.wrap(f.ENTRY,30,2)
    for i=1,4 do out['FIELD'..i..'_DISPLAY']=M.wrap(f['FIELD'..i],24,2)end
    return out
end
return M
