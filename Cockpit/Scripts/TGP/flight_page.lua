-- Original AH-6L flight/engine presentation inspired by the MFD-TR example,
-- not copied aircraft avionics. Read-only, single-engine data; no invented bugs,
-- flight director, twin-engine channels, autopilot or synthetic nav guidance.
return function(prefix,parent,w,h)
    local Symbols=dofile(LockOn_Options.script_path..'ARGUS7000/core/NavigationSymbols.lua')
    local colors=dofile(LockOn_Options.script_path..'Modern/palette.lua')
    local Fonts=dofile(LockOn_Options.script_path..'Modern/display_fonts.lua')
    -- Internal legacy colour names retained; semantics no longer need red/green.
    colors.green=colors.white;colors.red=colors.warning
    local materials,fonts={},{}
    for key,color in pairs(colors)do
        materials[key]=MakeMaterial(nil,color)
        fonts[key]=Fonts.make(color,prefix..'FLT_FONT_'..key)
    end
    local function root(name,owner,params,controllers,pos)
        local e=CreateElement 'ceSimple';e.name=prefix..'FLT_'..name;e.parent_element=owner
        e.collimated=false;e.element_params=params or{};e.controllers=controllers or{};e.init_pos=pos or{0,0,0};Add(e)
        return e.name
    end
    local base=root('ROOT',parent,{prefix..'PAGE'},{{'parameter_in_range',0,1.9,2.1}})
    local function mesh(name,vertices,indices,color,owner,level)
        local e=CreateElement 'ceMeshPoly';e.name=prefix..'FLT_'..name;e.parent_element=owner or base
        e.vertices=vertices;e.indices=indices;e.material=materials[color or'white'];e.collimated=false
        e.level=level or 8;e.h_clip_relation=h_clip_relations.COMPARE;e.additive_alpha=false;Add(e)
    end
    local function rect(name,x1,y1,x2,y2,color,owner,level)
        mesh(name,{{x1,y1},{x1,y2},{x2,y2},{x2,y1}},{0,1,2,0,2,3},color,owner,level)
    end
    local function line(name,points,indices,color,owner,level,thick)
        local v,i=Symbols.mesh(points,indices,thick or .00065);mesh(name,v,i,color,owner,level)
    end
    local function text(name,value,param,x,y,size,color,align,owner,level,format,aspect)
        for i,dx in ipairs({0})do
            local e={};e.name=prefix..'FLT_'..name..'_'..i
            e.parent_element=owner or base;e.material=fonts[color or'white'];e.init_pos={x+dx,y,0}
            e.alignment=align or'CenterCenter';e.stringdefs={size or .008,(size or .008)*(aspect or .65),0,0}
            e.value=value;e.formats={format or'%s'};e.collimated=false;e.level=level or 8
            e.h_clip_relation=h_clip_relations.COMPARE;e.additive_alpha=true
            e.element_params=param and{param}or{};e.controllers=param and{{'text_using_parameter',0,0}}or{};Fonts.add(e,fonts[color or'white'])
        end
    end
    local clip=CreateElement 'ceMeshPoly';clip.name=prefix..'FLT_SCREEN_CLIP';clip.parent_element=base
    clip.vertices={{-w,-h},{-w,h},{w,h},{w,-h}};clip.indices={0,1,2,0,2,3};clip.material=materials.black
    clip.isvisible=false;clip.collimated=false;clip.level=7;clip.h_clip_relation=h_clip_relations.REWRITE_LEVEL;Add(clip)
    local bg=CreateElement 'ceMeshPoly';bg.name=prefix..'FLT_SCREEN_BACKGROUND';bg.parent_element=base
    bg.vertices={{-w,-h},{-w,h},{w,h},{w,-h}};bg.indices={0,1,2,0,2,3};bg.material=materials.black
    bg.collimated=false;bg.level=7;bg.h_clip_relation=h_clip_relations.INCREASE_IF_LEVEL;bg.additive_alpha=false;Add(bg)
    text('TITLE','FLIGHT / ENGINE',nil,0,.0727,.0060,'cyan')
    text('GS',nil,'AH6LFLT_GS',-.098,.068,.011,'green','LeftCenter',nil,nil,nil,.60)
    text('RA',nil,'AH6LFLT_RA',.098,.068,.011,'green','RightCenter',nil,nil,nil,.60)

    -- Attitude window: rotate the world, then translate its pitch ladder locally.
    -- The aircraft reference stays fixed; explicit stencil prevents sky/ground spill.
    local adiScale=.70
    local adi=root('ADI_POSITION',base,nil,nil,{0,.029,0})
    local mask=CreateElement 'ceMeshPoly';mask.name=prefix..'FLT_ADI_CLIP';mask.parent_element=adi
    local adiVertices={{-.041,-.025},{-.041,.025},{-.035,.031},{.035,.031},{.041,.025},{.041,-.025},{.035,-.031},{-.035,-.031}}
    for _,point in ipairs(adiVertices)do point[1]=point[1]*adiScale;point[2]=point[2]*adiScale end
    mask.vertices=adiVertices
    mask.indices={0,1,2,0,2,3,0,3,4,0,4,5,0,5,6,0,6,7};mask.material=materials.black
    mask.isvisible=false;mask.collimated=false;mask.level=8;mask.h_clip_relation=h_clip_relations.INCREASE_IF_LEVEL;Add(mask)
    local valid=root('ATT_VALID',adi,{'AH6LFLT_ATT_VALID'},{{'parameter_in_range',0,.5,1.5}})
    local roll=root('WORLD_ROLL',valid,{'AH6LFLT_ROLL'},{{'rotate_using_parameter',0,1}})
    local pitch=root('WORLD_PITCH',roll,{'AH6LFLT_HORIZON_Y'},{{'move_up_down_using_parameter',0,adiScale}})
    rect('SKY',-.20,0,.20,.25,'sky',pitch,9);rect('GROUND',-.20,-.25,.20,0,'ground',pitch,9)
    line('HORIZON',{{-.15,0},{.15,0}},{0,1},'white',pitch,9,.00085)
    for degrees=-80,80,5 do
        if degrees~=0 then
            local yy=degrees*.00085*adiScale;local half=(degrees%10==0 and .015 or .008)*adiScale
            line('PITCH_'..degrees,{{-half,yy},{-.004*adiScale,yy},{.004*adiScale,yy},{half,yy}},{0,1,2,3},'white',pitch,9,.0005)
            if degrees%10==0 then text('PITCH_TEXT_'..degrees,tostring(math.abs(degrees)),nil,-.020*adiScale,yy,.0045,'white',nil,pitch,9)end
        end
    end
    line('AIRCRAFT',{{-.024*adiScale,0},{-.007*adiScale,0},{0,-.004*adiScale},{.007*adiScale,0},{.024*adiScale,0}},
        {0,1,1,2,2,3,3,4},'yellow',adi,9,.0010)
    local invalid=root('ATT_INVALID',adi,{'AH6LFLT_ATT_VALID'},{{'parameter_in_range',0,-.1,.1}})
    text('ATT_FAIL','ATT DATA',nil,0,0,.0075,'red',nil,invalid,9)
    local p,l={},{}
    for _,degrees in ipairs({-60,-45,-30,-20,-10,0,10,20,30,45,60})do
        local a=math.rad(degrees);local n=#p
        p[n+1]={.028*adiScale*math.sin(a),.028*adiScale*math.cos(a)};p[n+2]={.031*adiScale*math.sin(a),.031*adiScale*math.cos(a)}
        l[#l+1]=n;l[#l+1]=n+1
    end
    line('BANK_TICKS',p,l,'white',adi,9)
    line('BANK_INDEX',{{0,.025*adiScale},{-.002*adiScale,.022*adiScale},{.002*adiScale,.022*adiScale}},{0,1,1,2,2,0},'yellow',adi,9)

    local function dial(name,cx,cy,r,maximum,step,angleParam,readout,label)
        local owner=root(name,base,nil,nil,{cx,cy,0})
        local points,indices={},{}
        local minor=name=='ALT'and 20 or 5
        for v=0,maximum-(name=='ALT'and minor or 0),minor do
            local a=math.rad(name=='ALT'and v/maximum*360 or -150+v/maximum*300);local n=#points
            local rr=r-(v%step==0 and .0040 or .0018)
            points[n+1]={rr*math.sin(a),rr*math.cos(a)};points[n+2]={r*math.sin(a),r*math.cos(a)}
            indices[#indices+1]=n;indices[#indices+1]=n+1
        end
        line(name..'_TICKS',points,indices,'white',owner)
        local rim,segments={},{}
        for i=0,60 do
            local a=math.rad(name=='ALT'and i*6 or -150+i*5)
            rim[#rim+1]={(r+.0008)*math.sin(a),(r+.0008)*math.cos(a)}
            if i>0 then segments[#segments+1]=i-1;segments[#segments+1]=i end
        end
        line(name..'_RIM',rim,segments,'white',owner,8,.00055)
        for v=0,maximum-(name=='ALT'and step or 0),step do
            local a=math.rad(name=='ALT'and v/maximum*360 or -150+v/maximum*300)
            text(name..'_N'..v,string.format('%d',name=='ALT'and v/100 or v),nil,(r-.0065)*math.sin(a),(r-.0065)*math.cos(a),.0065,'white',nil,owner,nil,nil,.58)
        end
        local needle=root(name..'_NEEDLE',owner,{angleParam,'AH6LFLT_'..name..'_VALID'},
            {{'rotate_using_parameter',0,1},{'parameter_in_range',1,.5,1.5}})
        line(name..'_POINTER',{{0,0},{0,r-.003}},{0,1},'white',needle,8,.00085)
        -- Narrower boxes leave the side scale labels visible. Tall condensed
        -- digits keep full altitude values readable without masking the ring.
        local half=name=='ALT'and .0205 or .0175
        rect(name..'_BOX',-half,-.008,half,.008,'black',owner)
        local digitRoot=root(name..'_DIGIT_VALID',owner,{'AH6LFLT_'..name..'_VALID'},{{'parameter_in_range',0,.5,1.5}})
        text(name..'_VALUE',nil,'AH6LFLT_'..name..'_NUM',0,0,.0155,'white',nil,digitRoot,8,'%.0f',name=='ALT'and .50 or .60)
        local invalidRoot=root(name..'_DIGIT_INVALID',owner,{'AH6LFLT_'..name..'_VALID'},{{'parameter_in_range',0,-.1,.1}})
        text(name..'_INVALID','---',nil,0,0,.011,'red',nil,invalidRoot)
        text(name..'_LABEL',label,nil,0,-.012,.0065,'cyan',nil,owner,nil,nil,.58)
    end
    dial('IAS',-.066,.025,.0325,160,20,'AH6LFLT_IAS_ANGLE','AH6LFLT_IAS','IAS KT')
    dial('ALT',.066,.025,.0325,1000,100,'AH6LFLT_ALT_ANGLE','AH6LFLT_ALT','BARO FT')
    rect('HEADING_BOX',-.025,-.016,.025,0,'black')
    text('HDG',nil,'AH6LFLT_HDG',0,-.008,.014,'white',nil,nil,nil,nil,.58)
    text('VS',nil,'AH6LFLT_VS',.098,-.003,.0078,'cyan','RightCenter',nil,nil,nil,.55)

    -- Lower compass, kept circular in meters. No heading/altitude bug or FD cues.
    local compass=root('COMPASS',base,{'AH6LFLT_HDG_VALID'},{{'parameter_in_range',0,.5,1.5}},{0,-.042,0})
    local rose=root('ROSE',compass,{'AH6LFLT_HDG_RAD'},{{'rotate_using_parameter',0,1}})
    local cp,ci=Symbols.compass(.0195,.0195)
    line('COMPASS_TICKS',cp,ci,'white',rose,8,.00055)
    for i=0,11 do
        local a=math.rad(i*30);local label=({[0]='N',[3]='E',[6]='S',[9]='W'})[i]or tostring(i*3)
        -- The carrier orbits with the card, but counter-rotates its glyphs so
        -- every number/cardinal stays upright relative to the screen.
        local carrier=root('ROSE_LABEL_'..i,rose,{'AH6LFLT_HDG_RAD'},{{'rotate_using_parameter',0,-1}},
            {.013*math.sin(a),.013*math.cos(a),0})
        text('ROSE_N'..i,label,nil,0,0,.0050,'white',nil,carrier,nil,nil,.58)
    end
    line('HDG_INDEX',{{0,.0205},{-.002,.0235},{.002,.0235}},{0,1,1,2,2,0},'yellow',compass)
    local ap,ai=Symbols.aircraft(.042);line('OWN_SHIP',ap,ai,'white',compass,8,.0007)

    local function warning_layers(name)
        local normal=root(name..'_COLOUR_NORMAL',base,{'AH6LFLT_'..name..'_RED'},{{'parameter_in_range',0,-.1,.1}})
        local red=root(name..'_COLOUR_RED',base,{'AH6LFLT_'..name..'_RED'},{{'parameter_in_range',0,.5,1.5}})
        return{{suffix='',owner=normal,color='green',frame='dim',caption='cyan',maximum='white'},
            {suffix='_RED',owner=red,color='red',frame='red',caption='red',maximum='red'}}
    end
    local function bar(name,x,label,param,value,maximum)
        for _,layer in ipairs(warning_layers(name))do
            local key=name..layer.suffix
            line(key..'_FRAME',{{x-.0055,-.061},{x-.0055,-.033},{x+.0055,-.033},{x+.0055,-.061}},
                {0,1,1,2,2,3,3,0},layer.frame,layer.owner)
            local owner=root(key..'_FILL',layer.owner,{param,'AH6LFLT_'..name..'_VALID'},
                {{'move_up_down_using_parameter',0,.024},{'parameter_in_range',1,.5,1.5}})
            line(key..'_MARK',{{x-.0055,-.059},{x+.0055,-.059}},{0,1},layer.color,owner,8,.0017)
            text(key..'_CAP',label,nil,x,-.027,.0065,layer.caption,nil,layer.owner,nil,nil,.58)
            text(key..'_MAX',maximum,nil,x,-.037,.0050,layer.maximum,nil,layer.owner,nil,nil,.55)
            text(key..'_VAL',nil,value,x,-.0665,.0082,layer.color,nil,layer.owner,nil,nil,.48)
        end
    end
    bar('TRQ',-.089,'Q PSI','AH6LFLT_TRQ_BAR','AH6LFLT_TRQ_SHORT','70')
    bar('TOT',-.064,'TOT C','AH6LFLT_TOT_BAR','AH6LFLT_TOT_SHORT','1000')
    bar('N1',-.039,'N1 %','AH6LFLT_N1_BAR','AH6LFLT_N1_SHORT','110')
    local function rpm(name,x0)
        local width,y=.034,-.0165
        for _,layer in ipairs(warning_layers(name))do
            local key=name..layer.suffix
            text(key,nil,'AH6LFLT_'..name,x0+width/2,-.009,.0075,layer.color,nil,layer.owner,nil,nil,.50)
            line(key..'_RPM_SCALE',{{x0,y},{x0+width,y}},{0,1},layer.frame,layer.owner,8,.0005)
            for percent=0,120,20 do
                local x=x0+width*percent/120
                line(key..'_RPM_TICK_'..percent,{{x,y-.0009},{x,y+.0009}},{0,1},
                    percent==100 and layer.maximum or layer.frame,layer.owner,8,percent==100 and .00075 or .00035)
            end
            text(key..'_RPM_ZERO','0',nil,x0,y-.0038,.0041,layer.maximum,'LeftCenter',layer.owner)
            text(key..'_RPM_MAX','120',nil,x0+width,y-.0038,.0041,layer.maximum,'RightCenter',layer.owner)
            local pointer=root(key..'_RPM_POINTER',layer.owner,{'AH6LFLT_'..name..'_BAR','AH6LFLT_'..name..'_VALID'},
                {{'move_left_right_using_parameter',0,width},{'parameter_in_range',1,.5,1.5}},{x0,y,0})
            mesh(key..'_RPM_MARKER',{{-.0011,.0018},{.0011,.0018},{0,-.0005}},{0,1,2},layer.color,pointer,8)
        end
    end
    rpm('N2',-.099);rpm('NR',-.059)
    text('FUEL_CAP','FUEL',nil,.030,-.016,.0075,'cyan','LeftCenter',nil,nil,nil,.58)
    text('FUEL',nil,'AH6LFLT_FUEL',.098,-.016,.0100,'green','RightCenter',nil,nil,nil,.58)
    text('TANKS',nil,'AH6LFLT_TANKS',.030,-.0265,.0063,'green','LeftCenter',nil,nil,nil,.58)
    local nav=root('NAV',base,{'AH6LNAV_VALID'},{{'parameter_in_range',0,.5,1.5}})
    text('NAV_SOURCE','MODERN NAV',nil,.030,-.035,.0063,'cyan','LeftCenter',nav,nil,nil,.58)
    text('NAV_DEST',nil,'AH6LNAV_DEST',.030,-.044,.0055,'magenta','LeftCenter',nav,nil,nil,.58)
    text('NAV_BRG',nil,'AH6LNAV_BRG',.030,-.0545,.0055,'cyan','LeftCenter',nav,nil,nil,.55)
    text('NAV_DIST',nil,'AH6LNAV_DIST',.098,-.0545,.0055,'cyan','RightCenter',nav,nil,nil,.55)
    text('NAV_TIME',nil,'AH6LNAV_TIME',.030,-.0655,.0060,'white','LeftCenter',nav,nil,nil,.55)
    local navOff=root('NAV_OFF',base,{'AH6LNAV_VALID'},{{'parameter_in_range',0,-.1,.1}})
    text('NAV_OFF_LABEL','NAV DATA UNAVAILABLE',nil,.030,-.044,.0050,'white','LeftCenter',navOff,nil,nil,.55)
    text('ALERT',nil,'AH6LFLT_ALERT',0,-.074,.0050,'yellow')
    text('PAGE_ID','FLT',nil,-.098,-.073,.0050,'cyan','LeftCenter')
end
