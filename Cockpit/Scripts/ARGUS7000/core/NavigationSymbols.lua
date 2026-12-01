-- Original vector artwork, drawn from visible conventions, not third-party assets.
-- Static linework becomes filled quads: DCS line-list width is not reliable.
local M={}
function M.mesh(points,lines,thickness)
    local vertices,indices={},{}
    for i=1,#lines,2 do
        local a,b=points[lines[i]+1],points[lines[i+1]+1]
        local dx,dy=b[1]-a[1],b[2]-a[2]
        local length=math.sqrt(dx*dx+dy*dy)
        if length>1e-12 then
            local x,y=-dy/length*thickness/2,dx/length*thickness/2
            local n=#vertices
            vertices[n+1]={a[1]+x,a[2]+y};vertices[n+2]={a[1]-x,a[2]-y}
            vertices[n+3]={b[1]+x,b[2]+y};vertices[n+4]={b[1]-x,b[2]-y}
            -- Same clockwise winding as the existing DCS display quads.
            for _,index in ipairs({n,n+2,n+1,n+2,n+3,n+1}) do indices[#indices+1]=index end
        end
    end
    return vertices,indices
end
function M.aircraft(scale)
    -- Top-view helicopter: open fuselage, crossed rotor, skids and tail rotor.
    local points={{0,.08},{.026,.045},{.023,-.03},{0,-.065},{-.023,-.03},{-.026,.045},
        {-.070,.045},{.070,-.045},{-.070,-.045},{.070,.045},
        {0,-.12},{-.03,-.105},{.03,-.105},
        {-.04,.025},{-.04,-.065},{.04,.025},{.04,-.065},
        {-.024,0},{.024,0}}
    for _,p in ipairs(points) do p[1]=p[1]*scale;p[2]=p[2]*scale end
    return points,{0,1,1,2,2,3,3,4,4,5,5,0,6,7,8,9,3,10,11,12,13,14,15,16,13,17,15,18}
end
function M.waypoint(scale)
    -- Open diamond with four short outward strokes, leaving its centre empty.
    local points={{0,.029},{.029,0},{0,-.029},{-.029,0},
        {0,.046},{.046,0},{0,-.046},{-.046,0}}
    for _,p in ipairs(points) do p[1]=p[1]*scale;p[2]=p[2]*scale end
    return points,{0,1,1,2,2,3,3,0,0,4,1,5,2,6,3,7}
end
function M.compass(radius,scale)
    local points,indices={},{}
    for i=0,71 do
        local a=math.rad(i*5)
        local length=scale*(i%6==0 and .10 or i%2==0 and .065 or .035)
        local n=#points
        points[n+1]={(radius-length)*math.sin(a),(radius-length)*math.cos(a)}
        points[n+2]={radius*math.sin(a),radius*math.cos(a)}
        indices[#indices+1]=n;indices[#indices+1]=n+1
    end
    return points,indices
end
return M
