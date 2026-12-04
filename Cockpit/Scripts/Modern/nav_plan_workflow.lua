-- Optional modern NAV extension: mission-local plan draft and facility browser.
-- Legacy point editing/target selection retains its original owner and commands.
local M={}
function M.attach(ui,state,Guidance,Catalogue,services)
    local originalButton,originalFrame,originalAvailability,originalStore=ui.button,ui.frame,ui.availability,ui.store
    local originalHome=ui.home
    function ui:home(side,page)
        self.heads[side].planEdit=nil
        originalHome(self,side,page)
    end
    local function openPlan(side)
        local h=ui.heads[side]
        h.planEdit=state:planDraft();h.planEdit.browse=state.activePlanIndex or 1;h.page='FPL';h.notice='DRAFT / ACTIVATE TO USE'
    end
    local function facilities(h)
        local cat=services.catalogue();local rows=cat and cat:list(services.own(),h.facFilter or 1,h.facSearch)or{}
        local selected=h.facBrowse or 1
        if h.facId then for i,row in ipairs(rows)do if row.point.id==h.facId then selected=i;break end end end
        selected=math.max(1,math.min(#rows,selected));h.facBrowse=selected
        h.facId=rows[selected]and rows[selected].point.id or nil
        return rows,selected,cat
    end
    local function browse(h,key,count,field)
        local delta=({L1=-8,L2=-1,L3=1,L4=8})[key]
        if not delta then return false end
        h[field]=math.max(1,math.min(count,(h[field]or 1)+delta));return true
    end
    local function insert(side,index)
        local h=ui.heads[side];local draft=h.planEdit;local point=state.route[index]
        if not draft or not point then h.notice='NO POINT TO INSERT';return end
        if #draft.rows>=128 then h.notice='FLIGHT PLAN FULL';return end
        local at=#draft.rows==0 and 1 or math.min(#draft.rows+1,draft.browse+1)
        if(draft.rows[at-1]and draft.rows[at-1].id==point.id)or(draft.rows[at]and draft.rows[at].id==point.id)then
            h.notice='ADJACENT DUPLICATE POINT';return
        end
        table.insert(draft.rows,at,{id=point.id,legId=state:allocateLegId(),breakBefore=false})
        draft.browse=at;draft.dirty=true;h.page='FPL';h.notice='POINT INSERTED / NOT ACTIVE'
    end
    function ui:flightButton(side,key,own)
        local h=self.heads[side]
        if not self.flt[side]or h.hover then return false end
        key=({R1='HSI_MODE',L2='HDG_DOWN',L3='HDG_UP'})[key]or key
        if key=='HSI_MODE'then
            if state.direct then h.notice='RESUME FPL FOR COURSE'
            else state.guidanceMode=state.guidanceMode=='COURSE'and'DIRECT'or'COURSE';h.notice=state.guidanceMode..' GUIDANCE'end
        elseif key=='HDG_DOWN'or key=='HDG_UP'then
            local ok,err=Guidance.adjustBug(state,own or services.own(),key=='HDG_UP'and 1 or-1)
            h.notice=ok and'HEADING BUG / NO AUTOPILOT'or err
        else return false end
        return true
    end
    function ui:availability(side,power,page)
        local active=self.active[side]
        originalAvailability(self,side,power,page)
        if active and not self.active[side]then
            local h=self.heads[side]
            if h.planEdit then h.planEdit=nil;h.confirm=nil;h.page='HSD';h.notice='PLAN DRAFT CANCELLED'end
        end
    end
    function ui:store(side,convert)
        local form=self.heads[side].form;originalStore(self,side,convert)
        if form and form.original and not self.heads[side].form then state.planRevision=state.planRevision+1 end
    end
    function ui:button(side,key,convert,describe,supplied)
        if not(self.heads[side].page=='FORM'and key:match('^L[1-4]$'))then self.scratch:cancelDelete()end
        if self:flightButton(side,key)then return end
        local h=self.heads[side]
        if not self.active[side]then return originalButton(self,side,key,convert,describe,supplied)end
        if h.page=='CONFIRM'and h.confirm and h.confirm.kind=='PLAN_DISCARD'then
            if key=='R5'then h.planEdit=nil;h.page=h.confirm.destination;h.confirm=nil;h.notice='PLAN DRAFT DISCARDED'
            elseif key=='L5'or key=='BACK'or key=='R6'then h.page='FPL';h.confirm=nil end
            return
        end
        if(h.page=='FPL'or h.page=='PICK'or(h.page=='FAC'and h.planEdit))and(key=='BACK'or key=='R6'or key=='SETUP'or key=='INIT')then
            if h.page~='FPL'and key~='SETUP'and key~='INIT'then h.page='FPL'
            elseif h.planEdit and h.planEdit.dirty then
                h.confirm={kind='PLAN_DISCARD',destination=key=='SETUP'and'SETUP'or key=='INIT'and'INIT'or'HSD',previous='FPL'};h.page='CONFIRM'
            else h.planEdit=nil;h.page=key=='SETUP'and'SETUP'or key=='INIT'and'INIT'or'HSD'end
            return
        end
        if h.page=='HSD'and(key=='L2'or key=='L3')then state:stepPlan(key=='L2'and-1 or 1);return end
        if h.page=='FAC'and not h.planEdit and(key=='SETUP'or key=='INIT')then h.page=key;return end
        if(h.page=='SETUP'and key=='L4')or(h.page=='HSD'and key=='R5'and not state.direct)then openPlan(side);return end
        if h.page=='SETUP'and key=='L5'then h.page='FAC';h.facId=nil;h.facBrowse=1;return end
        if h.page=='FPL'then
            local draft=h.planEdit;if not draft then openPlan(side);return end
            if browse(draft,key,#draft.rows,'browse')then return end
            local i=draft.browse
            if key=='L5'and draft.rows[i]then table.remove(draft.rows,i);draft.browse=math.max(1,math.min(i,#draft.rows));draft.dirty=true
            elseif key=='R1'then h.page='PICK';h.browse=math.max(1,state.selected)
            elseif(key=='R2'or key=='R3')and draft.rows[i]then
                local other=i+(key=='R2'and-1 or 1)
                if draft.rows[other]then draft.rows[i],draft.rows[other]=draft.rows[other],draft.rows[i];draft.browse=other;draft.dirty=true end
            elseif key=='R4'and draft.rows[i]and i>1 then draft.rows[i].breakBefore=not draft.rows[i].breakBefore;draft.dirty=true
            elseif key=='R5'then
                local ok,message=state:activatePlan(draft);h.notice=message
                if ok then h.planEdit=nil;h.page='HSD'end
            end
            return
        elseif h.page=='PICK'then
            if browse(h,key,#state.route,'browse')then return end
            if key=='R1'then h.page='FAC';h.facId=nil;h.facBrowse=1
            elseif key=='R5'then insert(side,h.browse)end
            return
        elseif h.page=='FAC'then
            local rows,i,cat=facilities(h)
            if browse(h,key,#rows,'facBrowse')then h.facId=rows[h.facBrowse]and rows[h.facBrowse].point.id;return end
            if key=='R1'then
                h.facFilter=(h.facFilter or 1)%#Catalogue.FILTERS+1;h.facId=nil;h.facBrowse=1;h.notice=''
            elseif key=='L5'then
                local function apply(query)h.facSearch=query;h.facId=nil;h.facBrowse=1;h.notice='';return true end
                if self.scratch.text==''and not self.scratch.fault then
                    apply('');self.scratch:clear()
                else self.scratch:apply(function(raw)
                    local query,err=Catalogue.searchQuery(raw)
                    if query==nil then return false,err end
                    return apply(query)
                end)end
            elseif key=='R4'then h.page=h.planEdit and'PICK'or'LIST'
            elseif key=='R6'or key=='BACK'then h.page=h.planEdit and'PICK'or'SETUP'
            elseif cat and rows[i]and(key=='R3'or key=='R5'or(key=='R2'and not h.planEdit))then
                local index,message=cat:store(state,rows[i].point);h.notice=message
                if index and key=='R2'then state:directTo(index);h.page='HSD';h.notice='DIRECT TO FACILITY / PLAN SUSPENDED'
                elseif index and key=='R5'and h.planEdit then insert(side,index)end
            end
            return
        end
        return originalButton(self,side,key,convert,describe,supplied)
    end
    function ui:frame(side)
        local f=originalFrame(self,side);local h=self.heads[side]
        if h.page=='HSD'and not state.direct then f.R5='FLIGHT PLAN'
        elseif h.page=='SETUP'then f.L4='FLIGHT PLAN';f.L5='FACILITIES'
        elseif h.page=='FPL'or h.page=='PICK'or h.page=='FAC'then
            f.PAGE_ID=({FPL=6,FAC=7,PICK=8})[h.page]
            f.TITLE=({FPL='FLIGHT PLAN / DRAFT',FAC='TERRAIN FACILITIES',PICK='INSERT DATABASE POINT'})[h.page]
            f.L1='PREV PAGE';f.L2='PREV';f.L3='NEXT';f.L4='NEXT PAGE';f.L5=''
            f.R1='';f.R2='';f.R3='';f.R4='';f.R5='';f.R6=h.planEdit and'FLIGHT PLAN'or'NAV SETUP'
            local rows,selected
            if h.page=='FPL'then
                local draft=h.planEdit;rows=draft and draft.rows or{};selected=draft and draft.browse or 1
                f.L5='REMOVE';f.R1='INSERT';f.R2='MOVE UP';f.R3='MOVE DOWN';f.R4='JOIN / GAP';f.R5='ACTIVATE'
                f.DETAIL='R5 ACTIVATES / '..#rows..' LEGS';f.TARGET_NAME='DRAFT / NAV UNCHANGED';f.R6='CANCEL DRAFT'
            elseif h.page=='PICK'then
                rows=state.route;selected=h.browse;f.R1='FACILITIES';f.R5='ADD AFTER'
                f.DETAIL='ADD AFTER SELECTED ROW';f.TARGET_NAME='STORED POINT DATABASE'
            else
                rows,selected=facilities(h);local filter=Catalogue.FILTERS[h.facFilter or 1]
                f.L5='SEARCH';f.R1='FILTER\n'..filter;f.R2=not h.planEdit and'DIRECT'or'';f.R3='STORE WPT';f.R4='WPT LIST';f.R5=h.planEdit and'ADD AFTER'or''
                f.DETAIL=rows[selected]and Catalogue.description(rows[selected].point)or'NO MATCHING FACILITIES'
                f.FACILITY_DETAIL=f.DETAIL
                f.DETAIL=rows[selected]and Catalogue.description(rows[selected].point):match('^[^\n]+')or'NO MATCHING FACILITIES'
                local p=rows[selected]and rows[selected].point
                f.TARGET_NAME=string.format('FILTER %s / %d FOUND',filter,#rows)
                if h.facSearch and h.facSearch~=''then
                    f.TARGET_NAME=f.TARGET_NAME..'\nFIND '..h.facSearch:sub(1,26)..(#h.facSearch>26 and'...'or'')
                end
                f.FACILITY_NAME=p and(p.name:sub(1,32)..(#p.name>32 and'...'or''))or'NO MATCHING FACILITIES'
            end
            local start=math.floor((selected-1)/8)*8+1
            for row=1,8 do
                local i=start+row-1;local record=rows[i];local point
                if record then
                    if h.page=='FAC'then point=record.point
                    elseif h.page=='FPL'then point=state:findId(record.id)
                    else point=record end
                end
                local kind=point and(point.navKind or point.kind or(point.target and'TARGET'or point.routePoint and'MISSION'or'USER'))
                local short=({AIRPORT='APT',HELIPORT='HELI',MISSION='MSN',TARGET='TGT'})[kind]or kind or''
                f['ROW'..row]=point and string.format('%s%03d %-10s %s%s',i==selected and'>'or' ',i,point.label:sub(1,10),
                    short,h.page=='FPL'and record.breakBefore and' /G'or'')or(record and string.format('%s%03d MISSING POINT',i==selected and'>'or' ',i)or'')
                f['ROW'..row..'_SELECTED']=point and i==selected and 1 or 0
            end
        elseif h.page=='CONFIRM'and h.confirm and h.confirm.kind=='PLAN_DISCARD'then f.CONFIRM='DISCARD PLAN CHANGES?'end
        return f
    end
    return ui
end
return M
