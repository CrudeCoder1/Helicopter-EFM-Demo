-- Full replacement of flight symbology; bottom bezel remains owned by MFDL.
-- All text uses the common B612 font helper, including numeric quantities.
return function(prefix,parent)
    local path=LockOn_Options.script_path..'Modern/'
    local D=dofile(path..'drawing.lua')(prefix..'SYS_',dofile(path..'palette.lua'))
    local side=prefix:find('COPILOT',1,true)and'COPILOT'or'PILOT'
    local p='AH6LSYS_'..side..'_'
    local base=D.root('ROOT',parent,{prefix..'PAGE',p..'PAGE'},
        {{'parameter_in_range',0,1.9,2.1},{'parameter_in_range',1,.9,6.1}})
    D.rect('BG',base,-.1016,-.0762,.1016,.0762,'black',7,h_clip_relations.INCREASE_IF_LEVEL)
    local function gate(name,owner,param,a,b)return D.root(name,owner,{param},{{'parameter_in_range',0,a,b}})end
    local function text(name,owner,value,param,x,y,size,color,align,format)
        D.text(name,owner,value,param,x,y,size or .0060,color or'white',align or'CenterCenter',8,format)
    end
    local function panel(name,id,title)
        local g=gate(name,base,p..'PAGE',id-.1,id+.1)
        text(name..'_TITLE',g,title,nil,0,.058,.0078)
        D.line(name..'_RULE',g,{{-.065,.049},{.065,.049}},{0,1},'dim',.0004)
        return g
    end
    local menu=panel('MENU',1,'SYSTEMS')
    text('MENU_INFO',menu,'SELECT SYSTEM\nWITH SIDE KEY',nil,0,.006,.0065)
    local eng=panel('ENG',2,'ENGINE')
    for i,row in ipairs({{'N1','N2'},{'NR','TRQ'},{'TOT','OIL_PRESS'},{'OIL_TEMP'}})do
        for j,key in ipairs(row)do text('ENG_'..key,eng,nil,'AH6LSYS_'..key,j==1 and-.058 or .058,.035-(i-1)*.021,.0064,'white',j==1 and'LeftCenter'or'RightCenter')end
    end
    local fuel=panel('FUEL',3,'FUEL')
    for i,key in ipairs({'MAIN','AFT','TOTAL','FLOW','ENDUR','TO_RESERVE','RESERVE'})do
        text('FUEL_'..key,fuel,nil,'AH6LSYS_'..key,.013,.037-(i-1)*.012,.0060)
    end
    text('FUEL_BASIS',fuel,nil,'AH6LSYS_FUEL_BASIS',0,-.052,.0048,'cyan')
    local wpn=panel('WPN',4,'WEAPONS')
    text('WPN_COMMON',wpn,nil,'AH6LSYS_WPN_COMMON',0,.040,.0048)
    text('WPN_SELECT',wpn,nil,'AH6LSYS_WPN_SELECT',0,.031,.0056)
    local live=gate('WPN_LIVE',wpn,'AH6LSYS_WPN_VALID',.5,1.5)
    D.line('PLANK',live,{{-.067,.016},{-.018,.006},{0,.014},{.018,.006},{.067,.016}},
        {0,1,1,2,2,3,3,4},'white',.0007)
    for i,x in ipairs({-.052,-.0175,.0175,.052})do
        local key='AH6LWPN_S'..i..'_';local y=(i==1 or i==4)and .007 or-.003
        text('STATION'..i,live,({'1','2','5','6'})[i],nil,x,y+.016,.0048,'cyan')
        text('TYPE'..i,live,nil,key..'TYPE',x,y,.0052)
        local box=gate('ACTIVE'..i,live,key..'ACTIVE',.5,1.5)
        D.line('BOX'..i,box,{{x-.0165,y-.004},{x+.0165,y-.004},{x+.0165,y+.004},{x-.0165,y+.004}},
            {0,1,1,2,2,3,3,0},'white',.0010)
        local valid=gate('COUNT_VALID'..i,live,key..'VALID',.5,1.5)
        local missing=gate('COUNT_MISSING'..i,live,key..'VALID',-.1,.1)
        text('COUNT'..i,valid,nil,key..'COUNT',x,y-.011,.0065,'yellow',nil,'%.0f')
        text('COUNT_NA'..i,missing,'N/A',nil,x,y-.011,.0065,'yellow')
    end
    text('WPN_MODE',live,nil,'AH6LWPN_MODE',0,-.030,.0054,'cyan')
    text('WPN_LEFT',live,nil,'AH6LWPN_SIDE1',-.002,-.042,.0048,'white','RightCenter')
    text('WPN_RIGHT',live,nil,'AH6LWPN_SIDE2',.002,-.042,.0048,'white','LeftCenter')
    local lsr=panel('LSR',5,'LASER SETUP')
    text('LSR_CODE',lsr,nil,'AH6LSYS_LASER_CODE',0,.025,.0090)
    text('LSR_STATE',lsr,nil,'AH6LSYS_LASER_STATE',0,.007,.0058)
    -- DISPLAY's existing controls/values are drawn by the common presentation.
    panel('DISPLAY',6,'DISPLAY')
    text('LSR_NOTICE',lsr,nil,p..'NOTICE',0,-.054,.0054,'yellow')
    local edit=gate('EDIT',base,p..'EDIT',.5,1.5)
    D.rect('EDIT_BG',edit,-.067,-.050,.067,.043,'black',8,h_clip_relations.REWRITE_LEVEL)
    text('EDIT_TITLE',edit,nil,p..'EDIT_TITLE',0,.032,.0074)
    D.line('EDIT_BOX',edit,{{-.059,.015},{.059,.015},{.059,-.009},{-.059,-.009}},
        {0,1,1,2,2,3,3,0},'white',.0008)
    text('ENTRY',edit,nil,p..'ENTRY',0,.003,.0080,'yellow')
    text('NOTICE',edit,nil,p..'NOTICE',0,-.025,.0052,'yellow')
end
