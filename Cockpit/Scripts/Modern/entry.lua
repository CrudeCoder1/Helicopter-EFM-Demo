-- Shared physical MFK field editor. Pure Lua; never writes a navigation point.
local M={}
M.fields={
    {name='NAME',limit=16,kind='name'},
    {name='LAT +/-DEG',limit=12,kind='number',low=-89.9,high=89.9},
    {name='LON +/-DEG',limit=12,kind='number',low=-180,high=180},
    {name='ELEV FT MSL',limit=12,kind='number',low=-1500,high=30000},
    {name='GRID POSITION',limit=32,kind='grid'},
}
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
function M.format(field,value)
    if value==nil then return''end
    if M.fields[field].kind=='number'and finite(value)then
        return string.format('%.7f',value):gsub('0+$',''):gsub('%.$','')
    end
    return tostring(value)
end
function M.validate(field,text)
    local spec=M.fields[field]
    if spec and spec.kind=='number'and finite(text)then
        if text>=spec.low and text<=spec.high then return text end
        return nil,string.format('%s TO %s',spec.low,spec.high)
    end
    if not spec or type(text)~='string'then return nil,'INVALID FIELD'end
    if #text>spec.limit then return nil,'MAX '..spec.limit..' CHARACTERS'end
    if spec.kind=='name'then
        if text:find('[^A-Z0-9 %-]')or not text:find('[A-Z0-9]')then return nil,'NAME REQUIRED / A-Z 0-9'end
        return text:match('^%s*(.-)%s*$')
    end
    if spec.kind=='grid'then
        if text:find('[^A-Z0-9 %.%-]')or not text:find('%d')then return nil,'FULL GRID REFERENCE REQUIRED'end
        return text:match('^%s*(.-)%s*$')
    end
    if not(text:match('^%-?%d+%.?%d*$')or text:match('^%-?%.%d+$'))then return nil,'SIGNED DECIMAL REQUIRED'end
    local value=tonumber(text)
    if not finite(value)or value<spec.low or value>spec.high then
        return nil,string.format('%s TO %s',spec.low,spec.high)
    end
    return value
end
function M.new(field,initial)
    local spec=assert(M.fields[field]);local text=M.format(field,initial)
    local e={field=field,text=text,cursor=#text,error='',limit=spec.limit}
    function e:paste(value)
        if type(value)~='string'or #value==0 or #value>self.limit then self.error='CLIPBOARD TOO LONG / EMPTY';return false end
        -- Preflight on an independent editor, using EXACTLY the normal key path.
        -- Reject the entire paste rather than silently truncating coordinates.
        local trial=M.new(self.field);trial.text=self.text;trial.cursor=self.cursor
        for char in value:gmatch('.')do
            trial:key(char==' 'and'SPC'or char=='.'and'DOT'or char=='-'and'MINUS'or char)
            if trial.error~=''then self.error=trial.error;return false end
        end
        self.text,self.cursor,self.error=trial.text,trial.cursor,'';return true
    end
    function e:display()return self.text:sub(1,self.cursor)..'_'..self.text:sub(self.cursor+1)end
    function e:key(key)
        if type(key)~='string'then return end
        self.error=''
        if key=='LEFT'then self.cursor=math.max(0,self.cursor-1)
        elseif key=='RIGHT'then self.cursor=math.min(#self.text,self.cursor+1)
        elseif key=='CLR'then
            if self.text==''then return'cancel'end
            self.text='';self.cursor=0
        elseif key=='DEL'then
            if self.cursor>0 then
                self.text=self.text:sub(1,self.cursor-1)..self.text:sub(self.cursor+1)
                self.cursor=self.cursor-1
            end
        elseif key=='RTN'then
            local value,err=M.validate(self.field,self.text)
            if value==nil then self.error=err else return'commit',value end
        else
            local char=key=='SPC'and' 'or key=='DOT'and'.'or key=='MINUS'and'-'or key
            local allowed=spec.kind=='name'and char:match('^[A-Z0-9 %-]$')or
                (spec.kind=='number'and char:match('^[0-9%.%-]$'))or
                (spec.kind=='grid'and char:match('^[A-Z0-9 %.%-]$'))
            if not allowed then self.error=spec.kind=='number'and'NUMERIC FIELD'or'INVALID CHARACTER';return end
            if #self.text>=self.limit then self.error='MAX '..self.limit..' CHARACTERS';return end
            self.text=self.text:sub(1,self.cursor)..char..self.text:sub(self.cursor+1);self.cursor=self.cursor+1
        end
    end
    return e
end
return M
