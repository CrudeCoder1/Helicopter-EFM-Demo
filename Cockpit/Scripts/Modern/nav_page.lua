-- Kiowa-inspired HSD/SETUP/LIST/field-entry workflow, adapted to our real bezel.
return function(prefix,parent)
    local root=LockOn_Options.script_path..'Modern/'
    local palette=dofile(root..'palette.lua')
    local D=dofile(root..'drawing.lua')(prefix..'NAV_',palette)
    local L=dofile(root..'readability.lua')
    local Map=dofile(root..'navigation.lua')
    local side=prefix:find('COPILOT',1,true)and'COPILOT'or'PILOT'
    local p='AH6LNAV_'..side..'_'
    local base=D.root('ROOT',parent,{p..'READY'},{{'parameter_in_range',0,.5,1.5}})
    D.rect('BG',base,-.1016,-.0762,.1016,.0762,'black',7,h_clip_relations.INCREASE_IF_LEVEL)
    local subTitle=D.root('SUBPAGE_TITLE',base,{p..'PAGE_ID'},{{'parameter_in_range',0,.9,8.1}})
    D.text('TITLE',subTitle,nil,p..'TITLE',0,.071,L.TITLE,'white','CenterCenter')
    local function page(name,id)
        return D.root(name,base,{p..'PAGE_ID'},{{'parameter_in_range',0,id-.1,id+.1}})
    end
    local hsd=page('HSD',0)
    D.text('HSD_TITLE',hsd,'HSD',nil,-.061,.069,L.TITLE,'cyan')
    D.text('DEST',hsd,nil,p..'DEST',.061,.069,L.VALUE,'magenta','RightCenter')
    D.text('BEARING',hsd,nil,p..'BRG',-.061,.056,.0063,'white')
    D.text('DISTANCE',hsd,nil,p..'DIST',.061,.056,.0063,'white','RightCenter')
    D.text('SEQUENCE',hsd,nil,p..'SEQUENCE',0,.056,.0055,'cyan','CenterCenter')
    local map=D.root('MAP',hsd,{p..'VALID'},{{'parameter_in_range',0,.5,1.5}},{0,Map.MAP_CENTER_Y,0})
    for i,r in ipairs({Map.MAP_RADIUS/2,Map.MAP_RADIUS})do D.circle('RING'..i,map,r,'dim',.0003)end
    -- Planned legs are dashed; direct guidance is a solid, heavier cyan line.
    for i=1,96 do
        local key=p..'L'..i..'_'
        for kind=1,2 do
            local g=D.root('L'..i..'K'..kind,map,{key..'KIND'},{{'parameter_in_range',0,kind-.1,kind+.1}})
            D.segment('LINE'..i..'K'..kind,g,key,kind==1 and'route'or'cyan',kind==1 and .0004 or .00075)
        end
    end
    for i=1,32 do
        local key=p..'W'..i..'_'
        local g=D.root('W'..i,map,{key..'VISIBLE',key..'X',key..'Y'},
            {{'parameter_in_range',0,.5,1.5},{'move_left_right_using_parameter',1,1},{'move_up_down_using_parameter',2,1}})
        local symbol=D.root('W'..i..'SYMBOL',g,{key..'SPI',key..'CANDIDATE'},
            {{'parameter_in_range',0,-.1,.1},{'parameter_in_range',1,-.1,.1}})
        for selected=0,1 do
            local r=selected==1 and .0028 or .0016
            local s=D.root('W'..i..'SEL'..selected,symbol,{key..'SELECTED'},{{'parameter_in_range',0,selected-.1,selected+.1}})
            local waypoint=D.root('W'..i..'WPT'..selected,s,{key..'TARGET'},{{'parameter_in_range',0,-.1,.1}})
            if selected==1 then
                -- Selection is a filled diamond, not a diamond plus halo.
                D.mesh('W'..i..'SHAPE'..selected,waypoint,{{0,r},{r,0},{0,-r},{-r,0}},
                    {0,1,2,0,2,3},'magenta')
            else
                D.line('W'..i..'SHAPE'..selected,waypoint,{{0,r},{r,0},{0,-r},{-r,0},{0,r}},
                    {0,1,1,2,2,3,3,4},'route',.00055)
            end
            local target=D.root('W'..i..'TGT'..selected,s,{key..'TARGET'},{{'parameter_in_range',0,.5,1.5}})
            D.line('W'..i..'TARGET_SHAPE'..selected,target,{{-r,-r},{-r,r},{r,r},{r,-r},{-r,-r},{-r,0},{r,0},{0,-r},{0,r}},
                {0,1,1,2,2,3,3,4,5,6,7,8},selected==1 and'magenta'or'route',.00055)
        end
        local label=D.root('W'..i..'LABEL_ROOT',g,{key..'LABEL_VISIBLE',key..'LABEL_DX',key..'LABEL_DY'},
            {{'parameter_in_range',0,.5,1.5},{'move_left_right_using_parameter',1,1},{'move_up_down_using_parameter',2,1}})
        local box=L.LABEL_BOX
        D.rect('W'..i..'LABEL_BG',label,box[1],box[3],box[2],box[4],'black')
        local words=D.root('W'..i..'LABEL_TEXT',label,{key..'LABEL_IS_NUMBER'},{{'parameter_in_range',0,-.1,.1}})
        D.text('W'..i..'LABEL',words,nil,key..'LABEL',0,0,L.MAP_LABEL,'white')
        local number=D.root('W'..i..'LABEL_NUMBER',label,{key..'LABEL_IS_NUMBER'},{{'parameter_in_range',0,.5,1.5}})
        D.text('W'..i..'LABEL_DIGITS',number,nil,key..'LABEL_NUMBER',0,0,L.MAP_LABEL,'white',nil,nil,'%03.0f')
    end
    -- Candidate: selected database point, NOT proof of the live TGP position.
    -- This outline survives declutter/point-slot limits and sensor loss. The
    -- filled SPI suppresses it when coincident; neither overlay moves NAV/TGP.
    local candidate=D.root('CANDIDATE',map,{p..'CANDIDATE_VISIBLE',p..'CANDIDATE_X',p..'CANDIDATE_Y'},
        {{'parameter_in_range',0,.5,1.5},{'move_left_right_using_parameter',1,1},{'move_up_down_using_parameter',2,1}})
    local cr=.0028
    D.line('CANDIDATE_DIAMOND',candidate,{{0,cr},{cr,0},{0,-cr},{-cr,0},{0,cr}},
        {0,1,1,2,2,3,3,4},'yellow',.00075)
    local candidateLabel=D.root('CANDIDATE_LABEL_ROOT',candidate,
        {p..'CANDIDATE_LABEL_VISIBLE',p..'CANDIDATE_LABEL_DX',p..'CANDIDATE_LABEL_DY'},
        {{'parameter_in_range',0,.5,1.5},{'move_left_right_using_parameter',1,1},{'move_up_down_using_parameter',2,1}})
    local cb=L.LABEL_BOX
    D.rect('CANDIDATE_LABEL_BG',candidateLabel,cb[1],cb[3],cb[2],cb[4],'black')
    D.text('CANDIDATE_LABEL',candidateLabel,nil,p..'CANDIDATE_LABEL',0,0,L.MAP_LABEL,'yellow')
    -- SPI wins at a co-located waypoint/target/candidate: no stacked glyphs.
    local spi=D.root('SPI',map,{p..'SPI_VISIBLE',p..'SPI_X',p..'SPI_Y'},
        {{'parameter_in_range',0,.5,1.5},{'move_left_right_using_parameter',1,1},{'move_up_down_using_parameter',2,1}})
    local r=.0028
    D.mesh('SPI_DIAMOND',spi,{{0,r},{r,0},{0,-r},{-r,0}},{0,1,2,0,2,3},'yellow')
    local spiLabel=D.root('SPI_LABEL_ROOT',spi,{p..'SPI_LABEL_VISIBLE',p..'SPI_LABEL_DX',p..'SPI_LABEL_DY'},
        {{'parameter_in_range',0,.5,1.5},{'move_left_right_using_parameter',1,1},{'move_up_down_using_parameter',2,1}})
    local b=L.LABEL_BOX
    D.rect('SPI_LABEL_BG',spiLabel,b[1],b[3],b[2],b[4],'black')
    D.text('SPI_LABEL',spiLabel,'SPI',nil,0,0,L.MAP_LABEL,'yellow')
    local own=D.root('OWN',map,{p..'OWN_VALID',p..'OWN_ANGLE'},{{'parameter_in_range',0,.5,1.5},{'rotate_using_parameter',1,1}})
    D.line('OWN_SHIP',own,{{0,.0045},{-.003,-.003},{0,-.001},{.003,-.003},{0,.0045}},
        {0,1,1,2,2,3,3,4},'white',.00075)
    local invalid=D.root('POS_INVALID',hsd,{p..'VALID'},{{'parameter_in_range',0,-.1,.1}})
    D.text('POS_FAIL',invalid,'POSITION\nUNAVAILABLE',nil,0,0,.0090,'yellow','CenterCenter')
    D.text('TIME',hsd,nil,p..'TIME',-.061,-.052,.0058,'white')
    D.text('XTK',hsd,nil,p..'XTK',.095,-.052,.0058,'cyan','RightCenter')
    D.text('GS',hsd,nil,p..'GS',0,-.052,.0058,'white','CenterCenter')
    D.text('RANGE',hsd,nil,p..'RANGE',-.061,.045,L.SMALL,'white')
    D.text('UP',hsd,nil,p..'ORIENTATION_DISPLAY',.061,.045,L.SMALL,'cyan','RightCenter')
    local setup=page('SETUP',1)
    for i,item in ipairs({{'L1  CREATE WAYPOINT','Enter position and elevation'},
        {'L2  WAYPOINT LIST','Browse / DIRECT / edit / delete'},
        {'L3  STORE TGP POINT','Fresh terrain LOS / no laser'},
        {'L4  FLIGHT PLAN','Insert / remove / order / activate'},
        {'L5  TERRAIN FACILITIES','Airports / heliports / navaids'}})do
        local y=.050-(i-1)*.021
        D.line('SETUP_RULE'..i,setup,{{-.059,y-.015},{.059,y-.015}},{0,1},'dim',.00035)
        D.text('SETUP_ACTION'..i,setup,item[1],nil,0,y,.0070,'menu','CenterCenter')
        D.text('SETUP_HELP'..i,setup,item[2],nil,0,y-.009,.0058,'menu','CenterCenter')
    end
    local list=page('LIST',2)
    D.text('LIST_TARGET',list,nil,p..'TARGET_NAME',0,.055,L.SMALL,'white','CenterCenter')
    D.text('LIST_HEADER',list,nil,p..'DETAIL',0,.0435,L.SMALL,'white','CenterCenter')
    for i=1,8 do
        local y=.0325-(i-1)*.0104
        local chosen=D.root('ROW'..i..'CHOSEN',list,{p..'ROW'..i..'_SELECTED'},{{'parameter_in_range',0,.5,1.5}})
        D.line('ROW'..i..'BOX',chosen,{{-.061,y-.0048},{.061,y-.0048},{.061,y+.0048},{-.061,y+.0048},{-.061,y-.0048}},
            {0,1,1,2,2,3,3,4},'magenta',.00035)
        D.text('ROW'..i,list,nil,p..'ROW'..i,-.059,y,L.BODY,'white')
    end
    D.text('LIST_LEGEND',list,'* NAV  S SELECTED TGT  T TGP LIST',nil,0,-.051,.0054,'menu','CenterCenter')
    for _,spec in ipairs({{'FPL',6},{'FAC',7},{'PICK',8}})do
        local owner=page(spec[1],spec[2])
        D.text(spec[1]..'_META',owner,nil,p..'TARGET_NAME',0,.055,L.SMALL,'cyan','CenterCenter')
        D.text(spec[1]..'_DETAIL',owner,nil,p..'DETAIL',0,.0435,L.SMALL,'white','CenterCenter')
        for i=1,8 do
            local y=.030-(i-1)*.0104
            local chosen=D.root(spec[1]..'_ROW'..i..'_CHOSEN',owner,{p..'ROW'..i..'_SELECTED'},{{'parameter_in_range',0,.5,1.5}})
            D.rect(spec[1]..'_ROW'..i..'_BG',chosen,-.061,y-.0048,.061,y+.0048,'black')
            D.line(spec[1]..'_ROW'..i..'_BOX',chosen,{{-.061,y-.0048},{.061,y-.0048},{.061,y+.0048},{-.061,y+.0048},{-.061,y-.0048}},
                {0,1,1,2,2,3,3,4},'magenta',.00035)
            D.text(spec[1]..'_ROW'..i,owner,nil,p..'ROW'..i,-.059,y,L.BODY,'white')
        end
        D.text(spec[1]..'_HELP',owner,spec[1]=='FPL'and'/G GAP / R4 JOINS LEG'or'BROWSE ONLY / NAV UNCHANGED',nil,0,-.052,.0054,'menu','CenterCenter')
    end
    local form=page('FORM',3)
    for i=1,4 do
        local y=.061-(i-1)*.0244
        local half=(i==2 or i==3)and .0106 or .006
        D.line('FIELD_BOX'..i,form,{{-.058,y-half},{.058,y-half},{.058,y+half},{-.058,y+half},{-.058,y-half}},
            {0,1,1,2,2,3,3,4},'dim',.00028)
        D.text('FIELD'..i,form,nil,p..'FIELD'..i..'_DISPLAY',-.054,y,(i==1 or i==4)and L.VALUE or .0078,'white')
    end
    local noEntry=D.root('FORM_NO_ENTRY',form,{p..'ENTRY_ACTIVE'},{{'parameter_in_range',0,-.1,.1}})
    D.text('FORM_HELP',noEntry,'RTN ACCEPTS FIELD\nR5 STORES WAYPOINT',nil,0,-.032,.0065,'menu','CenterCenter')
    local confirm=page('CONFIRM',4)
    D.text('CONFIRM_TEXT',confirm,nil,p..'CONFIRM_DISPLAY',0,.020,.0095,'yellow','CenterCenter')
    D.text('CONFIRM_HELP',confirm,'L5 CANCEL / R5 CONFIRM',nil,0,-.015,.0070,'menu','CenterCenter')
    local init=page('INIT',5)
    for i,item in ipairs({{'POSITION','INIT_POSITION'},{'HEADING','INIT_HEADING'},
        {'DC SUPPLY','INIT_POWER'},{'DATABASE','INIT_DATABASE'}})do
        local y=.045-(i-1)*.023
        D.text('INIT_LABEL'..i,init,item[1],nil,-.066,y,.0076,'menu')
        D.text('INIT_VALUE'..i,init,nil,p..item[2],.066,y,.0085,'white','RightCenter')
        D.line('INIT_RULE'..i,init,{{-.070,y-.010},{.070,y-.010}},{0,1},'dim',.00035)
    end
    -- Shared MFK scratchpad only appears on the head which owns the field.
    local entry=D.root('ENTRY',base,{p..'ENTRY_ACTIVE'},{{'parameter_in_range',0,.5,1.5}})
    D.rect('ENTRY_BG',entry,-.065,-.053,.065,-.020,'black')
    D.line('ENTRY_RULE',entry,{{-.064,-.0525},{.064,-.0525}},{0,1},'cyan',.0004)
    D.text('ENTRY_PROMPT',entry,nil,p..'PROMPT_DISPLAY',0,-.027,.0058,'menu','CenterCenter')
    D.text('ENTRY_VALUE',entry,nil,p..'ENTRY_DISPLAY',-.061,-.044,.0072,'white')
    D.text('MESSAGE',base,nil,p..'MESSAGE',0,-.062,.0058,'yellow','CenterCenter')
    local other=D.root('OTHER_ENTRY',base,{p..'BUSY'},{{'parameter_in_range',0,.5,1.5}})
    D.text('OTHER_ENTRY_TEXT',other,'OTHER MFD HAS MFK',nil,0,-.044,.0065,'white','CenterCenter')
end
