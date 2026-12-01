-- Original common MFD primitives. Build arrays locally; native arrays are opaque.
return function(prefix,palette)
    local D={}
    local style=dofile(LockOn_Options.script_path..'Modern/readability.lua')
    local Fonts=dofile(LockOn_Options.script_path..'Modern/display_fonts.lua')
    local material,font={},{}
    for k,c in pairs(palette)do
        material[k]=MakeMaterial(nil,c)
        font[k]=Fonts.make(c,prefix..'FONT_'..k)
    end
    function D.root(name,parent,params,controllers,pos)
        local e=CreateElement 'ceSimple';e.name=prefix..name;e.parent_element=parent
        e.element_params=params or{};e.controllers=controllers or{};e.init_pos=pos or{0,0,0}
        e.collimated=false;Add(e);return e.name
    end
    function D.mesh(name,parent,v,i,color,level,relation)
        local e=CreateElement 'ceMeshPoly';e.name=prefix..name;e.parent_element=parent
        e.vertices=v;e.indices=i;e.material=material[color or'white'];e.collimated=false
        e.additive_alpha=false;e.level=level or 8;e.h_clip_relation=relation or h_clip_relations.COMPARE;Add(e)
    end
    function D.rect(name,parent,x1,y1,x2,y2,color,level,relation)
        D.mesh(name,parent,{{x1,y1},{x1,y2},{x2,y2},{x2,y1}},{0,1,2,0,2,3},color,level,relation)
    end
    function D.line(name,parent,points,indices,color,width,level)
        local v,t={},{};width=width or .0005
        for n=1,#indices,2 do
            local a,b=points[indices[n]+1],points[indices[n+1]+1]
            local dx,dy=b[1]-a[1],b[2]-a[2];local length=math.sqrt(dx*dx+dy*dy)
            if length>1e-12 then
                local x,y=-dy/length*width/2,dx/length*width/2;local k=#v
                v[k+1]={a[1]+x,a[2]+y};v[k+2]={a[1]-x,a[2]-y}
                v[k+3]={b[1]+x,b[2]+y};v[k+4]={b[1]-x,b[2]-y}
                for _,i in ipairs({k,k+2,k+1,k+2,k+3,k+1})do t[#t+1]=i end
            end
        end
        D.mesh(name,parent,v,t,color,level)
    end
    function D.text(name,parent,value,param,x,y,size,color,align,level,format)
        -- Single glyph pass for the narrow-font comparison; no offset bolding.
        for i,offset in ipairs({{0,0}})do
            local e={};e.name=prefix..name..(i==1 and''or('_ink'..i));e.parent_element=parent
            e.material=font[color or'white'];e.init_pos={x+offset[1],y+offset[2],0};e.stringdefs={size,size*style.ASPECT,0,0}
            e.value=value;e.formats={format or'%s'};e.element_params=param and{param}or{}
            e.controllers=param and{{'text_using_parameter',0,0}}or{};e.collimated=false
            e.use_mipfilter=false;e.additive_alpha=false
            e.level=level or 8;e.h_clip_relation=h_clip_relations.COMPARE;e.alignment=align or'LeftCenter';Fonts.add(e,font[color or'white'])
        end
    end
    function D.circle(name,parent,r,color,width,level)
        local p,i={},{}
        for n=0,64 do local a=n*2*math.pi/64;p[#p+1]={r*math.sin(a),r*math.cos(a)}
            if n>0 then i[#i+1]=n-1;i[#i+1]=n end
        end
        D.line(name,parent,p,i,color,width,level)
    end
    function D.segment(name,parent,key,color,width)
        local e=CreateElement 'ceSimpleLineObject';e.name=prefix..name;e.parent_element=parent
        e.material=material[color];e.width=width;e.vertices={{0,0},{0,0}};e.collimated=false;e.level=8
        e.h_clip_relation=h_clip_relations.COMPARE
        e.element_params={key..'VISIBLE',key..'X1',key..'Y1',key..'X2',key..'Y2'}
        e.controllers={{'parameter_in_range',0,.5,1.5},{'line_object_set_point_using_parameters',0,1,2,1,1},
            {'line_object_set_point_using_parameters',1,3,4,1,1}};Add(e)
    end
    return D
end
