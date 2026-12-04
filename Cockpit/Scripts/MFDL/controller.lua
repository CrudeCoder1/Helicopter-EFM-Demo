-- SPDX-License-Identifier: GPL-3.0-only
-- One ROOT-owned controller for both heads. No DCS globals or hidden commands.
-- Callbacks are injected by the candidate NAV integration, not by model code.
local M={}
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
local function clamp(v,a,b)return math.max(a,math.min(b,v))end
function M.new(layout,services)
    local c={heads={},owners={},layout=layout,services=services}
    for side=1,2 do c.heads[side]={menu='MAIN',sym=1,pnl=.7,mode=0,down={},presses={},held={},headingHeld={},notice='',page=nil}end
    function c:release(side,key)
        local h=self.heads[side]
        if h.headingHeld[key]then
            services.heading(side,h.headingHeld[key],false);h.headingHeld[key]=nil
        end
        local action=h.held[key];if not action then return end
        h.held[key]=nil;local owner=side..':'..key;local owners=self.owners[action]
        if owners then
            owners[owner]=nil
            if not next(owners)then self.owners[action]=nil;services.root(action,0)end
        end
    end
    function c:cancel(side)
        local h=self.heads[side]
        if services.cancel then services.cancel(side)end
        for key in pairs(h.held)do self:release(side,key)end
        for key in pairs(h.headingHeld)do self:release(side,key)end
        -- Keep physical down latches until release: page/unfold must NOT acquire
        -- a key already held while its old context was unavailable.
        h.menu='MAIN'
    end
    function c:update()
        for side=1,2 do
            local h=self.heads[side];local s=services.read(side)
            if not(s.power and s.ready and s.dc)or h.page~=s.page or(s.page=='TGP'and not s.sensor)then self:cancel(side)end
            if s.page~='FLT'or s.hover or h.menu~='MAIN'then
                for key in pairs(h.headingHeld)do self:release(side,key)end
            end
            if not s.power then h.mode=0 elseif h.mode==0 then h.mode=2 end
            h.page=s.page
        end
    end
    function c:invoke(side,key,row)
        if not row then return end
        local h=self.heads[side]
        if row.root then
            if row.hold then
                h.held[key]=row.root;local owners=self.owners[row.root]
                if not owners then owners={};self.owners[row.root]=owners;services.root(row.root,1)end
                owners[side..':'..key]=true
            else
                for held in pairs(h.held)do self:release(side,held)end
                services.root(row.root,1);services.root(row.root,0)
            end
        elseif row.nav then services.nav(side,row.nav)
        elseif row.service then
            for held in pairs(h.held)do self:release(side,held)end
            local ok,message=services.action(side,row.service);h.notice=message or''
        elseif row['local']then
            local action=row['local']
            if action=='SYM_UP'then h.sym=clamp(h.sym+.05,.15,1)
            elseif action=='SYM_DOWN'then h.sym=clamp(h.sym-.05,.15,1)
            elseif action=='PNL_UP'then h.pnl=clamp(h.pnl+.05,0,1)
            elseif action=='PNL_DOWN'then h.pnl=clamp(h.pnl-.05,0,1)
            elseif action=='DAY'then h.mode=2
            elseif action=='NIGHT'then h.mode=1
            elseif action=='DISPLAY_RESET'then h.sym=1;h.pnl=.7;h.mode=2
            else self:cancel(side);h.menu=action end
        end
    end
    function c:receive(command,value)
        -- Input-profile commands use the normal cockpit range. Child mouse
        -- clicks arrive already translated by the native bridge. Both converge
        -- here BEFORE page/power/menu processing, never on a store/nav shortcut.
        local source='MOUSE'
        for side,base in ipairs(layout.raw_bases)do
            if command>base and command<=base+#layout.controls then
                command=layout.semantic_base+(side-1)*#layout.controls+command-base
                source='BIND_POS';break
            end
        end
        if command>=3913 and command<=3922 then
            if not finite(value)then return true end
            local offset=command-3913;local side=math.floor(offset/5)
            command=layout.semantic_base+side*#layout.controls+17+offset%5
            value=-value;source='BIND_NEG'
        end
        if command==3979 then command=54083 elseif command==3980 then command=54084 end
        for side,id in ipairs({54083,54084})do
            if command==id then
                if not finite(value)then return true end
                self:update();local h=self.heads[side];local key='MARK_BIND'
                if value==0 then h.down[key]=nil;return true end
                if value~=1 or h.down[key]then return true end
                h.down[key]=true
                local s=services.read(side)
                if s.power and s.ready and s.dc and s.sensor and s.page=='TGP'and h.menu=='MAIN'then
                    if services.input then services.input(side,key,s,h.menu)end
                    self:invoke(side,key,{service='MARK'})
                end
                return true
            end
        end
        for side,id in ipairs(layout.cancel_commands)do
            if command==id then
                if services.input then services.input(side,'CANCEL',services.read(side),self.heads[side].menu)end
                self:cancel(side);return true
            end
        end
        local index=command-layout.semantic_base
        if not finite(index)or index%1~=0 or index<1 or index>#layout.controls*2 then return false end
        if not finite(value)then return true end
        local side=math.floor((index-1)/#layout.controls)+1
        local row=layout.controls[(index-1)%#layout.controls+1];local key=row.key;local h=self.heads[side]
        if value~=0 and value~=1 and not(value==-1 and row.kind~='button')then return true end
        self:update()
        local presses=h.presses[key]or{};h.presses[key]=presses
        -- Keep mouse and keyboard/HOTAS ownership distinct. Knob directions
        -- also release independently; the first held direction owns the step.
        if value==0 then
            presses[source]=nil
            if next(presses)then return true end
            h.down[key]=nil;self:release(side,key);return true
        end
        local owner=source
        if presses[owner]then return true end
        presses[owner]=true
        if h.down[key]then return true end
        h.down[key]=true
        local s=services.read(side)
        if not s.ready or not s.dc then return true end
        if services.input then services.input(side,key,s,h.menu)end
        if key=='MODE'then
            local mode=clamp(h.mode+(value>0 and 1 or-1),0,2)
            if (mode>0)~=s.power then
                self:cancel(side);services.root(layout.power_commands[side],1);services.root(layout.power_commands[side],0)
            end
            h.mode=mode;return true
        end
        if not s.power then return true end
        if row.kind=='rotary'then
            if key=='SYM'then h.sym=clamp(h.sym+(value>0 and .05 or-.05),.15,1)
            elseif key=='PNL'then h.pnl=clamp(h.pnl+(value>0 and .05 or-.05),0,1)
            elseif s.page=='TGP'and s.sensor then
                local action=key=='BRT'and(value>0 and 3967 or 3966)or(value>0 and 3969 or 3968)
                services.root(action,1);services.root(action,0)
            end
            return true
        end
        local page=({B1='FLT',B2='TGP',B3='HSD'})[key]
        if page then
            if services.home then services.home(side,page)end
            self:cancel(side);h.notice=''
            services.root(layout.page_commands[page][side],1);services.root(layout.page_commands[page][side],0)
            return true
        end
        if key=='B4'then
            local was=h.menu
            self:cancel(side)
            if s.page=='FLT'then h.menu='SYSTEMS'
            elseif s.page=='HSD'then services.nav(side,s.navpage==0 and'SETUP'or'BACK')
            else h.menu=was=='MAIN'and'SETTINGS'or'MAIN'end
            return true
        end
        if s.page=='HSD'then services.nav(side,key=='L6'and'INIT'or key);return true end
        if s.page=='FLT'then
            if h.menu=='SYSTEMS'then
                local menu=({L1='ENG',L2='FUEL',L3='WPN',L4='LSR',R1='SETTINGS'})[key]
                if menu then self:cancel(side);h.menu=menu end
            elseif h.menu=='ENG'or h.menu=='FUEL'or h.menu=='WPN'or h.menu=='LSR'then
                if services.system then services.system(side,key)end
            elseif h.menu=='SETTINGS'then self:invoke(side,key,layout.display[key])
            elseif key=='L1'or(s.hover and(key=='L3'or key=='L4'))then self:invoke(side,key,layout.flt[key])
            elseif not s.hover then
                local action=({L2='HDG_DOWN',L3='HDG_UP',R1='HSI_MODE'})[key]
                if action then
                    if action~='HSI_MODE'and services.heading then
                        h.headingHeld[key]=action;services.heading(side,action,true)
                    else services.nav(side,action)end
                end
            end
            return true
        end
        if s.page~='TGP'or not s.sensor then return true end
        local context=h.menu=='MAIN'and layout.tgp or h.menu=='SETTINGS'and layout.settings or layout.targets
        self:invoke(side,key,context[key]);return true
    end
    function c:labels(side)
        self:update();local h=self.heads[side];local s=services.read(side);local out={}
        for _,row in ipairs(layout.controls)do if row.kind=='button'then out[row.key]=''end end
        out.B1='FLT';out.B2='TGP';out.B3='HSD';out.B4='MENU'
        if not(s.power and s.ready and s.dc)then return out end
        local context
        if s.page=='TGP'and s.sensor then
            context=h.menu=='MAIN'and layout.tgp or h.menu=='SETTINGS'and layout.settings or layout.targets
        elseif s.page=='FLT'then
            if h.menu=='SYSTEMS'then
                out.L1='ENG';out.L2='FUEL';out.L3='WPN';out.L4='LSR';out.R1='DISPLAY';return out
            elseif h.menu=='FUEL'then out.L1='RSV LB';out.L2='RSV MIN';out.L3='RSV RESET';return out
            elseif h.menu=='LSR'then out.L1='CODE';return out
            elseif h.menu=='ENG'or h.menu=='WPN'then return out end
            context=h.menu=='SETTINGS'and layout.display or layout.flt
        elseif s.page=='HSD'then
            for _,row in ipairs(layout.controls)do if row.key:match('^[LR]')then out[row.key]=services.navLabel(side,row.key)or''end end
            out.L6='STATUS';return out
        end
        for key,row in pairs(context or{})do
            if s.page~='FLT'or h.menu=='SETTINGS'or key=='L1'or(s.hover and(key=='L3'or key=='L4'))then out[key]=row.label end
        end
        if s.page=='FLT'and h.menu=='MAIN'and not s.hover then out.L2='HDG -';out.L3='HDG +';out.R1=s.hsiMode or'COURSE'end
        if s.page=='TGP'and h.menu=='MAIN'and s.sensor then
            out.R5=s.locked and'RELEASE'or'GND LOCK'
            out.R6=s.laser==2 and'LSR INHIB'or s.laser==1 and'LSR ON'or'LSR OFF'
        end
        return out
    end
    return c
end
return M
