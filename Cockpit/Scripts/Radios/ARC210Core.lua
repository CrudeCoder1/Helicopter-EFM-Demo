-- SPDX-License-Identifier: GPL-3.0-only
-- Conventional 25-kHz subset. No hopping, encryption, SATCOM or invented signals.
local M={}
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
-- Model argument 107 spans seven 45-degree positions, not six even detents:
-- ZRO(pull), OFF, TEST, TR+G, TR, ADF, CHNG PRST. Keep logical modes stable.
local functionModes={[0]=6,[1]=0,[2]=5,[3]=1,[4]=2,[5]=3,[6]=4}
function M.accepts(hz,mod)
    if not finite(hz)or(mod~=0 and mod~=1)or math.abs(hz/25000-math.floor(hz/25000+.5))>.00001 then return false end
    return (hz>=30e6 and hz<=87.975e6 and mod==1)or
        (hz>=108e6 and hz<=135.975e6 and mod==0)or
        (hz>=136e6 and hz<=155.975e6)or(hz>=156e6 and hz<=173.975e6 and mod==1)or
        (hz>=225e6 and hz<=399.975e6)
end
-- Explicit branches avoid Lua's boolean-valued 'and/or' trap for the low band.
function M.defaultMod(hz)if hz<108e6 or(hz>=156e6 and hz<174e6)then return 1 end;return 0 end
function M.new(channels)
    local s={mode=0,freqMode=4,channel=1,manual=305e6,mod=0,cursor=6,page=0,tuneIndex=0,
        volume=1,squelch=true,presets={},revision=0,message=''}
    for i=1,25 do
        local item=type(channels)=='table'and channels[i]or nil
        local hz=finite(item)and item*1e6 or 305e6+(i-1)*25000
        local mod=M.defaultMod(hz)
        if not M.accepts(hz,mod)then hz=305e6+(i-1)*25000;mod=0 end
        s.presets[i]={hz=hz,mod=mod}
    end
    function s:tuning()
        if self.freqMode==3 and self.mode~=4 then local p=self.presets[self.channel];return p.hz,p.mod end
        if self.freqMode==5 then return 243e6,0 end
        if self.freqMode==6 then return 121.5e6,0 end
        return self.manual,self.freqMode==2 and 1 or self.mod
    end
    function s:available()
        local hz,mod=self:tuning()
        return self.mode>=1 and self.mode<=4 and self.freqMode>=2 and M.accepts(hz,mod)and
            (self.freqMode~=2 or(hz>=156e6 and hz<=173.975e6))
    end
    function s:command(key,value)
        if not finite(value)then return false end
        if key~='load'then self.message=''end
        local oldHz,oldMod=self:tuning();local oldMode,oldFM=self.mode,self.freqMode
        if key=='function' then self.mode=functionModes[math.max(0,math.min(6,math.floor(value*6+.5)))]
        elseif key=='freqMode'then self.freqMode=math.max(0,math.min(6,math.floor(value*6+.5)))
        elseif key=='volume'then self.volume=math.max(0,math.min(1,value))
        elseif key=='squelch'then self.squelch=value>0
        elseif key=='modulation'then self.mod=value>0 and 1 or 0
        elseif key=='cursor'and value==1 then self.cursor=self.cursor%6+1
        elseif key=='page'and value==1 then self.page=(self.page+1)%3
        elseif key=='load'and value==1 then
            if self.page==2 then self.mod=1-self.mod
            elseif self.mode==4 and M.accepts(self.manual,self.mod)then
                self.presets[self.channel]={hz=self.manual,mod=self.mod};self.message='SAVED'
            end
        elseif key=='tune'then
            local index=math.floor(value/.05+.5)%20;local delta=(index-self.tuneIndex+10)%20-10
            self.tuneIndex=index
            if delta~=0 then
                if self.page==2 then self.mod=delta>0 and 1 or 0
                elseif self.freqMode==3 and self.mode~=4 or self.page==1 then
                    self.channel=(self.channel-1+delta)%25+1
                elseif self.freqMode==4 or self.mode==4 or self.freqMode==2 then
                    local step=({100e6,10e6,1e6,100e3,25e3,25e3})[self.cursor]
                    local hz=math.max(30e6,math.min(399.975e6,self.manual+delta*step))
                    self.manual=math.floor(hz/25000+.5)*25000
                end
            end
        end
        local hz,mod=self:tuning()
        if hz~=oldHz or mod~=oldMod or self.mode~=oldMode or self.freqMode~=oldFM then self.revision=self.revision+1 end
        return true
    end
    function s:rows()
        if self.mode==5 then return 'TEST 888.888','DISPLAY TEST' end
        if self.mode==6 then return 'ZRO UNSUPPORTED','NO CRYPTO KEYS' end
        if self.freqMode<2 then return 'AJ UNSUPPORTED','SELECT MAN OR PRST' end
        local hz,mod=self:tuning()
        local row=string.format('CH%02d %07.3f %s',self.channel,hz/1e6,mod==1 and'FM'or'AM')
        if not self:available()then return row,'INVALID BAND OR MODE' end
        local detail=self.page==2 and'AM/FM: TURN OR LOAD'or self.page==1 and'CHANNEL: TURN KNOB'or
            ('DIGIT '..self.cursor..'  '..({'OFF','TR+G','TR','ADF','CHNG PRST','TEST'})[self.mode+1])
        return row,self.message~=''and self.message or detail
    end
    return s
end
return M
