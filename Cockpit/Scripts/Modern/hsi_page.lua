-- SPDX-License-Identifier: GPL-3.0-only
-- Copyright 2026 AH-6L contributors.
-- AH-6L HSI drawing: private NAV parameters, units/layout,
-- original drawing/font helpers and explicit invalid-source gates. No external state.
return function(D,parent)
    local p='AH6LNAV_HSI_'
    -- Presentation-only 15% enlargement; navigation angles/CDI units unchanged.
    local scale=1.15
    local function line(name,owner,vertices,indices,color,width)
        local points={};for i,v in ipairs(vertices)do points[i]={v[1]*scale,v[2]*scale}end
        return D.line(name,owner,points,indices,color,width*scale)
    end
    local compass=D.root('HSI',parent,nil,nil,{0,-.022,0})
    D.circle('HSI_RIM',compass,.026*scale,'white',.0004*scale)
    local heading=D.root('HSI_HEADING_VALID',compass,{p..'HEADING_VALID'},{{'parameter_in_range',0,.5,1.5}})
    local rose=D.root('HSI_ROSE',heading,{p..'ROSE'},{{'rotate_using_parameter',0,1}})
    for degree=0,355,5 do
        local a=math.rad(degree);local inner=degree%30==0 and .021 or .023
        line('HSI_TICK_'..degree,rose,{{inner*math.sin(a),inner*math.cos(a)},{.025*math.sin(a),.025*math.cos(a)}},{0,1},'white',.0004)
        if degree%30==0 then
            local caption=({[0]='N',[90]='E',[180]='S',[270]='W'})[degree]or tostring(degree/10):gsub('%.0$','')
            local label=D.root('HSI_LABEL_'..degree,rose,{p..'ROSE'},{{'rotate_using_parameter',0,-1}},{.018*scale*math.sin(a),.018*scale*math.cos(a),0})
            D.text('HSI_CAPTION_'..degree,label,caption,nil,0,0,.0052*scale,'white','CenterCenter')
        end
    end
    -- Inset index/bug: the complete rotating bug must clear the scratchpad at
    -- every heading, not only the default north-up drawing position.
    line('HSI_INDEX',compass,{{0,.024},{-.0018,.026},{.0018,.026}},{0,1,1,2,2,0},'white',.0005)
    local bug=D.root('HSI_BUG',heading,{p..'BUG_VALID',p..'BUG_ANGLE'},{{'parameter_in_range',0,.5,1.5},{'rotate_using_parameter',1,1}})
    line('HSI_BUG_MARK',bug,{{-.0027,.0235},{-.0027,.0255},{.0027,.0255},{.0027,.0235}},{0,1,1,2,2,3},'magenta',.0007)
    local pointer=D.root('HSI_COURSE',heading,{p..'NAV_VALID',p..'POINTER'},{{'parameter_in_range',0,.5,1.5},{'rotate_using_parameter',1,1}})
    line('HSI_POINTER',pointer,{{0,.009},{0,.023},{-.002,.019},{0,.023},{.002,.019},{0,-.009},{0,-.023}},
        {0,1,2,3,3,4,5,6},'yellow',.0009)
    local cdi=D.root('HSI_CDI_VALID',pointer,{p..'CDI_VALID'},{{'parameter_in_range',0,.5,1.5}})
    for i=-2,2 do
        D.circle('HSI_DOT_'..i,D.root('HSI_DOT_POS_'..i,cdi,nil,nil,{i*.006*scale,0,0}),.0007*scale,'white',.0004*scale)
    end
    local bar=D.root('HSI_CDI',cdi,{p..'CDI'},{{'move_left_right_using_parameter',0,.012*scale}})
    line('HSI_BAR',bar,{{0,-.009},{0,.009}},{0,1},'yellow',.0009)
    line('HSI_AIRCRAFT',compass,{{0,.006},{0,-.006},{-.005,0},{.005,0},{-.003,-.004},{.003,-.004}},{0,1,2,3,4,5},'white',.0007)
    D.text('HSI_TO_FROM',compass,nil,p..'TO_FROM',0,-.011*scale,.0040*scale,'yellow','CenterCenter')
    D.text('HSI_OFFSCALE',compass,nil,p..'OFFSCALE',0,-.0235*scale,.0035*scale,'yellow','CenterCenter')
    local current=D.root('HSI_CURRENT',parent,{p..'HEADING_VALID'},{{'parameter_in_range',0,.5,1.5}})
    D.text('HSI_HEADING_VALUE',current,nil,p..'HEADING_NUM',0,.0125,.0075,'white','CenterCenter',nil,'%03.0f')
    local missing=D.root('HSI_CURRENT_MISSING',parent,{p..'HEADING_VALID'},{{'parameter_in_range',0,-.1,.1}})
    D.text('HSI_HEADING_MISSING',missing,'---',nil,0,.0125,.0075,'yellow','CenterCenter')
    D.text('HSI_REFERENCE',parent,nil,p..'REFERENCE',-.013,.0125,.0035,'white','RightCenter')
end
