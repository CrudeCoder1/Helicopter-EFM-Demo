-- Default MFD font: B612 Mono Bold. Never rewrite text to fit a limited atlas.
local M={ASPECT=96/176,NAME='AH6L_B612Mono_Bold'}
function M.descriptor()return {used_DXUnicodeFontData=M.NAME}end
function M.supports(text)
    if type(text)~='string'then return false end
    -- Printable ASCII + UTF-8 Latin-1; newline is a layout control, not a glyph.
    -- Reject malformed UTF-8 and other scripts so the general font can fall back.
    local ascii=text:gsub('\194[\160-\191]',''):gsub('\195[\128-\191]','')
    return not ascii:find('[^\032-\126\n]')
end
function M.flag(name)return name..'_B612'end
function M.make(color,name)
    local old=fontdescription_cmn.font_general_loc.default or {96,146}
    return {fallback=MakeFont(fontdescription_cmn.font_general_loc,color,name),
        primary=MakeFont(M.descriptor(),color,name..'_B612_BOLD'),
        widthScale=old[1]/old[2]/M.ASPECT}
end
function M.publish(name,value,set)
    if type(value)=='string'then set(M.flag(name),M.supports(value)and 1 or 0)end
end
-- Call with author-owned fields, NOT a native element: native array getters are
-- opaque. Each copy is constructed before Add and retains every ink/clip gate.
function M.add(fields,fonts)
    local parameter,format
    for _,c in ipairs(fields.controllers or{})do
        if c[1]=='text_using_parameter'then
            parameter=fields.element_params[c[2]+1];format=fields.formats[c[3]+1];break
        end
    end
    local dynamic=parameter and format=='%s'
    local supported=M.supports(fields.value or'')
    if parameter and not dynamic then
        -- Existing numeric publishers provide finite values. Signed numeric
        -- readouts are covered; an unknown conversion keeps the old atlas.
        local literal,n=format:gsub('%%[%d%.%-%+ ]*[df]','')
        supported=n>0 and M.supports(literal)and not literal:find('%%')
    end
    local function emit(primary,gate)
        local e=CreateElement'ceStringPoly'
        for k,v in pairs(fields)do if k~='material'then e[k]=v end end
        if primary and gate then
            -- Keep weight-pass suffixes at the end for diagnostics/review tools.
            local stem,ink=fields.name:match('^(.-)(_ink%d+)$')
            if not stem then stem,ink=fields.name:match('^(.-)(_bold_%d+)$')end
            e.name=(stem or fields.name)..'_b612'..(ink or'')
        end
        e.material=primary and fonts.primary or fonts.fallback
        if primary then
            local s=fields.stringdefs;e.stringdefs={s[1],s[2]*fonts.widthScale,s[3],s[4]}
        end
        if gate then
            local p,c={},{}
            for i,v in ipairs(fields.element_params or{})do p[i]=v end
            for i,v in ipairs(fields.controllers or{})do c[i]=v end
            p[#p+1]=M.flag(parameter)
            c[#c+1]={'parameter_in_range',#p-1,primary and .5 or -.1,primary and 1.5 or .1}
            e.element_params=p;e.controllers=c
        end
        Add(e)
    end
    if not fonts.primary then emit(false,false)
    elseif dynamic then emit(false,true);emit(true,true)
    else emit(supported,false)end
end
return M
