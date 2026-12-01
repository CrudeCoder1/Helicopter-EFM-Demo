-- Read-only Kiowa-inspired VSD/HVR. Aircraft-specific data/limits stay AH-6L's.
return function(prefix,parent)
    local root=LockOn_Options.script_path..'Modern/'
    local D=dofile(root..'drawing.lua')(prefix..'VSD_',dofile(root..'palette.lua'))
    local side=prefix:find('COPILOT',1,true)and'COPILOT'or'PILOT'
    local nav='AH6LNAV_'..side..'_';local hv='AH6LHVR_'..side..'_'
    local base=D.root('ROOT',parent,{prefix..'PAGE','AH6LSYS_'..side..'_PAGE'},
        {{'parameter_in_range',0,1.9,2.1},{'parameter_in_range',1,-.1,.1}})
    D.rect('BG',base,-.1016,-.0762,.1016,.0762,'black',7,h_clip_relations.INCREASE_IF_LEVEL)
    local function text(name,owner,value,param,x,y,size,color,align)
        D.text(name,owner or base,value,param,x,y,size or .0060,color or'white',align)
    end
    local function gate(name,owner,param,low,high)
        return D.root(name,owner,{param},{{'parameter_in_range',0,low,high}})
    end
    local vsd=gate('VSD',base,nav..'HOVER',-.1,.1)
    local hvr=gate('HVR',base,nav..'HOVER',.5,1.5)
    text('HVR_HDG',hvr,nil,'AH6LFLT_HDG',0,.050,.0100,'white','CenterCenter')
    local function engine(name,x,label,source,y,size)
        y=y or .070;size=size or .0060
        for flag=0,1 do
            local g=gate(name..flag,hvr,'AH6LFLT_'..name..'_RED',flag-.1,flag+.1)
            text(name..'VALUE'..flag,g,nil,source,x,y,size,flag==1 and'yellow'or'white')
            if flag==1 then text(name..'WARN',g,'!',nil,x<-.09 and x+.038 or x-.005,y,.0064,'yellow')end
        end
    end
    engine('NR',-.098,'NR','AH6LFLT_NR');engine('N2',-.025,'N2','AH6LFLT_N2')
    text('Q_LABEL',hvr,'Q',nil,.040,.070,.0060,'cyan');engine('TRQ',.050,'Q','AH6LFLT_TRQ')
    D.line('HEADER_RULE',base,{{-.098,.064},{.098,.064}},{0,1},'dim',.0003)
    text('TOT_LABEL',hvr,'TOT',nil,-.098,.055,.0056,'cyan')
    engine('TOT',-.081,'TOT','AH6LFLT_TOT',.055,.0058)
    text('N1_LABEL',hvr,'N1',nil,.050,.055,.0056,'cyan')
    engine('N1',.064,'N1','AH6LFLT_N1',.055,.0058)
    text('HVR_TITLE',hvr,'HVR',nil,-.098,.046,.0068,'cyan')
    text('HVR_VS',hvr,nil,'AH6LFLT_VS',.098,.046,.0058,'cyan','RightCenter')
    -- One stable navigation header; selected values no longer surround the HSI.
    text('SELECTED_HDG',vsd,nil,'AH6LNAV_HSI_SELECTED_HDG',-.098,.070,.0065,'magenta')
    text('NAV_DEST',vsd,nil,'AH6LNAV_HSI_DEST',0,.070,.0063,'magenta','CenterCenter')
    text('SELECTED_CRS',vsd,nil,'AH6LNAV_HSI_COURSE',.098,.070,.0065,'yellow','RightCenter')
    local adi=D.root('ADI',vsd,nil,nil,{0,.035,0})
    -- Dedicated nested stencil keeps the horizon out of IAS/ALT side columns.
    D.rect('ADI_MASK',adi,-.031,-.018,.031,.018,'black',8,h_clip_relations.INCREASE_IF_LEVEL)
    local valid=gate('ATT_VALID',adi,'AH6LFLT_ATT_VALID',.5,1.5)
    local roll=D.root('ROLL',valid,{'AH6LFLT_ROLL'},{{'rotate_using_parameter',0,1}})
    local pitch=D.root('PITCH',roll,{'AH6LFLT_HORIZON_Y'},{{'move_up_down_using_parameter',0,.7}})
    D.rect('SKY',pitch,-.3,0,.3,.3,'sky',9);D.rect('GROUND',pitch,-.3,-.3,.3,0,'ground',9)
    D.line('HORIZON',pitch,{{-.2,0},{.2,0}},{0,1},'white',.0007,9)
    for degree=-80,80,5 do
        if degree~=0 then
            local y=degree*.000595;local w=degree%10==0 and .011 or .0065
            D.line('PITCH'..degree,pitch,{{-w,y},{-.004,y},{.004,y},{w,y}},{0,1,2,3},'white',.00045,9)
            if degree%10==0 then D.text('PITCH_LABEL'..degree,pitch,tostring(math.abs(degree)),nil,-.025,y,.0052,'white',nil,9)end
        end
    end
    D.line('AIRCRAFT',adi,{{-.018,0},{-.005,0},{0,-.003},{.005,0},{.018,0}},
        {0,1,1,2,2,3,3,4},'yellow',.0010,9)
    -- Separate bank scale ABOVE the attitude stencil, not over pitch numerals.
    local bank=D.root('BANK',vsd,nil,nil,{0,.0515,0})
    local ticks,indices={},{}
    for _,degrees in ipairs({-60,-45,-30,-20,-10,0,10,20,30,45,60})do
        local a=math.rad(degrees);local n=#ticks
        ticks[n+1]={.008*math.sin(a),.008*math.cos(a)};ticks[n+2]={.0095*math.sin(a),.0095*math.cos(a)}
        indices[#indices+1]=n;indices[#indices+1]=n+1
    end
    D.line('BANK_SCALE',bank,ticks,indices,'white',.0004)
    local bankRoll=D.root('BANK_ROLL',bank,{'AH6LFLT_ROLL','AH6LFLT_ATT_VALID'},
        {{'rotate_using_parameter',0,1},{'parameter_in_range',1,.5,1.5}})
    D.line('BANK_POINTER',bankRoll,{{0,.0075},{-.0012,.0055},{.0012,.0055},{0,.0075}},
        {0,1,1,2,2,3},'yellow',.00045)
    local invalid=gate('ATT_INVALID',adi,'AH6LFLT_ATT_VALID',-.1,.1)
    D.text('ATT_FAIL',invalid,'ATT DATA',nil,0,0,.0065,'yellow','CenterCenter',9)
    -- Drop the dedicated ADI stencil back to the main page level afterwards.
    local sideLabel='RAD ALT FT'
    local iasValid=gate('IAS_VALID',vsd,'AH6LFLT_IAS_VALID',.5,1.5)
    local iasInvalid=gate('IAS_INVALID',vsd,'AH6LFLT_IAS_VALID',-.1,.1)
    D.text('IAS',iasValid,nil,'AH6LFLT_IAS_NUM',-.072,-.013,.0150,'white','CenterCenter',nil,'%.0f')
    text('IAS_MISSING',iasInvalid,'---',nil,-.072,-.013,.0150,'white','CenterCenter')
    text('IAS_LABEL',vsd,'IAS KT',nil,-.072,.001,.0063,'cyan','CenterCenter')
    local altValid=gate('ALT_VALID',vsd,'AH6LFLT_RA_VALID',.5,1.5)
    local altInvalid=gate('ALT_INVALID',vsd,'AH6LFLT_RA_VALID',-.1,.1)
    D.text('ALT',altValid,nil,'AH6LFLT_RA_NUM',.071,.013,.0150,'white','CenterCenter',nil,'%.0f')
    text('ALT_MISSING',altInvalid,'----',nil,.071,.013,.0150,'white','CenterCenter')
    text('ALT_LABEL',vsd,sideLabel,nil,.071,.031,.0063,'cyan','CenterCenter')
    -- Both altimeters use their own validity and native-safe numeric readouts.
    local baroValid=gate('BARO_VALID',vsd,'AH6LFLT_ALT_VALID',.5,1.5)
    local baroInvalid=gate('BARO_INVALID',vsd,'AH6LFLT_ALT_VALID',-.1,.1)
    D.text('BARO',baroValid,nil,'AH6LFLT_ALT_NUM',.071,-.027,.0125,'white','CenterCenter',nil,'%.0f')
    text('BARO_MISSING',baroInvalid,'-----',nil,.071,-.027,.0125,'white','CenterCenter')
    text('BARO_LABEL',vsd,'BARO FT',nil,.071,-.010,.0063,'cyan','CenterCenter')
    -- The HVR arrangement remains unchanged; this revision declutters FLT only.
    local hvrAlt=gate('HVR_ALT_VALID',hvr,'AH6LFLT_RA_VALID',.5,1.5)
    local hvrAltMissing=gate('HVR_ALT_INVALID',hvr,'AH6LFLT_RA_VALID',-.1,.1)
    D.text('HVR_ALT',hvrAlt,nil,'AH6LFLT_RA_NUM',.080,.010,.0105,'white','CenterCenter',nil,'%.0f')
    text('HVR_ALT_MISSING',hvrAltMissing,'-----',nil,.080,.010,.0105,'white','CenterCenter')
    text('HVR_ALT_LABEL',hvr,sideLabel,nil,.080,.026,.0058,'cyan','CenterCenter')
    text('HVR_BARO',hvr,nil,'AH6LFLT_BARO',0,-.035,.0068,'white','CenterCenter')
    text('GS',vsd,nil,'AH6LFLT_GS',-.098,-.035,.0062,'cyan')
    text('VS',vsd,nil,'AH6LFLT_VS',-.098,-.048,.0058,'cyan')
    text('FUEL',hvr,nil,'AH6LFLT_FUEL',.098,-.035,.0062,'white','RightCenter')
    text('HVR_FUEL_LABEL',hvr,'FUEL',nil,.098,-.044,.0056,'cyan','RightCenter')
    dofile(root..'hsi_page.lua')(D,vsd)
    text('NAV_DIST',vsd,nil,'AH6LNAV_DIST',.098,-.051,.0070,'cyan','RightCenter')
    text('NAV_TIME',vsd,nil,'AH6LNAV_TIME',0,-.064,.0060,'white','CenterCenter')
    local hoverRoot=D.root('HOVER',hvr,nil,nil,{0,.007,0})
    local gain=1.15 -- Display magnification ONLY; body-axis/20-kt/3-m/s2 semantics unchanged.
    for i,r in ipairs({.00725,.0145,.029})do D.circle('HVR_RING'..i,hoverRoot,r*gain,'dim',.00035)end
    D.line('HVR_AXES',hoverRoot,{{-.029*gain,0},{.029*gain,0},{0,-.029*gain},{0,.029*gain}},{0,1,2,3},'dim',.00035)
    D.circle('HVR_AIRCRAFT',hoverRoot,.0024,'white',.0006)
    local hvValid=gate('HVR_VALID',hoverRoot,hv..'VALID',.5,1.5)
    local velocity=D.root('VELOCITY',hvValid,{hv..'VX',hv..'VY'},
        {{'move_left_right_using_parameter',0,gain},{'move_up_down_using_parameter',1,gain}})
    D.circle('VELOCITY_CUE',velocity,.0022,'cyan',.0008)
    local acceleration=gate('ACC_VALID',hvValid,hv..'ACC_VALID',.5,1.5)
    local acc=D.root('ACCEL',acceleration,{hv..'AX',hv..'AY'},
        {{'move_left_right_using_parameter',0,gain},{'move_up_down_using_parameter',1,gain}})
    D.line('ACCEL_CUE',acc,{{-.0015,-.0015},{.0015,.0015},{-.0015,.0015},{.0015,-.0015}},
        {0,1,2,3},'yellow',.0005)
    text('HVR_SCALE',hvr,'RING 20 KT',nil,-.098,.033,.0058,'cyan')
    text('ACC_SCALE',hvr,'X ACCEL',nil,.098,.033,.0058,'yellow','RightCenter')
    text('HVR_FORWARD',hvr,nil,hv..'FORWARD',-.098,-.023,.0060,'white')
    text('HVR_RIGHT',hvr,nil,hv..'RIGHT',.098,-.023,.0060,'white','RightCenter')
    text('HVR_DRIFT',hvr,nil,hv..'DRIFT',0,-.048,.0071,'cyan','CenterCenter')
    text('HVR_HEIGHT',hvr,nil,hv..'HEIGHT',0,-.061,.0071,'white','CenterCenter')
    text('HVR_OFFSCALE',hvr,nil,hv..'OFFSCALE',0,.041,.0060,'yellow','CenterCenter')
end
