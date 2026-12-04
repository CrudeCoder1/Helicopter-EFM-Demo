-- One aircraft-wide, bounded MFK buffer. No field, database or native writes.
local M={MAX=256,COLUMNS=36}
function M.new()
    local s={text='',cursor=0,delete=false,error='',revision=0,fault=false}
    function s:clear(message)
        self.text='';self.cursor=0;self.delete=false;self.error=message or'';self.revision=self.revision+1;self.fault=false
    end
    function s:invalidate(message)self:clear(message);self.fault=true end
    function s:cancelDelete(message)
        if self.delete then self.delete=false;self.error=message or'';self.revision=self.revision+1 end
    end
    function s:visible()return self.text~=''or self.delete end
    function s:paste(text)
        if type(text)~='string'or #text==0 or text:find('%z')or text:find('[\1-\8\11\12\14-\31\127-\255]')then
            self.error='UNSUPPORTED SCRATCHPAD TEXT';return false
        end
        if #self.text+#text>M.MAX then self.error='SCRATCHPAD MAX '..M.MAX..' CHARACTERS';return false end
        self.text=self.text:sub(1,self.cursor)..text..self.text:sub(self.cursor+1)
        self.cursor=self.cursor+#text;self.delete=false;self.error='';self.fault=false;self.revision=self.revision+1;return true
    end
    function s:key(key)
        if key=='RTN'or key=='ENT'then return end -- Reserved for the existing Ctrl+V bridge; never commit.
        if key=='CLR'then self:clear();return end
        if key=='DEL'then local active=not self.delete;self:clear();self.delete=active;return end
        if key=='LEFT'or key=='RIGHT'then
            self.cursor=math.max(0,math.min(#self.text,self.cursor+(key=='LEFT'and-1 or 1)))
            self.error='';self.revision=self.revision+1;return
        end
        if type(key)~='string'then return end
        local char=key=='SPC'and' 'or key=='DOT'and'.'or key=='MINUS'and'-'or key
        if char:match('^[A-Z0-9 %.%-]$')then return self:paste(char)end
    end
    function s:apply(accept)
        if self.fault then self.error='INPUT LOST / CLR OR RETYPE FIRST';return false end
        local deleting=self.delete
        if deleting then self.delete=false;self.revision=self.revision+1
        elseif self.text==''then return false end -- Empty field clicks never open an entry tutorial.
        local ok,message=accept(self.text,deleting)
        if ok then self:clear();return true end
        self.error=message or'FIELD FORMAT INVALID';return false
    end
    function s:display()
        if self.delete then return'DEL'end
        local value=self.text:gsub('%s',' ')
        value=value:sub(1,self.cursor)..'_'..value:sub(self.cursor+1)
        local start=math.max(1,math.min(self.cursor-24+1,#value-M.COLUMNS+1))
        local window=value:sub(start,start+M.COLUMNS-1)
        if start>1 then window='<'..window:sub(2)end
        if start+M.COLUMNS-1<#value then window=window:sub(1,-2)..'>'end
        return'SP '..window
    end
    return s
end
return M
