-- Independent AH-6L guidance with COURSE/DIRECT HSI semantics.
-- No autopilot commands; compass reference and unavailable leg data are explicit.
local M={CDI_FULL_SCALE_M=1852}
local pi=math.pi
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
local function angle(v)return finite(v)and math.abs(v)<=2*pi+.01 end
local function coord(v)return finite(v)and math.abs(v)<=1e8 end
local function signed(v)return(v+pi)%(2*pi)-pi end
local function degrees(v)return math.floor(math.deg(v)%360+.5)%360 end
function M.frame(s,own)
    own=own or{}
    local f={HEADING_VALID=0,NAV_VALID=0,CDI_VALID=0,BUG_VALID=0,ROSE=0,POINTER=0,CDI=0,BUG_ANGLE=0,
        HEADING_NUM=0,REFERENCE='HDG ---',COURSE='CRS ---',SELECTED_HDG='HDG ---',TO_FROM='NO LEG',OFFSCALE='',
        MODE=s.direct and'DIRECT'or s.guidanceMode or'COURSE',DEST='NO WAYPOINT'}
    local grid=angle(own.yaw)and(-own.yaw)%(2*pi)or nil
    local magnetic=angle(own.magnetic)and own.magnetic%(2*pi)or nil
    local heading=magnetic or grid;local ref=magnetic and'M'or'G'
    if heading then f.HEADING_VALID=1;f.HEADING_NUM=degrees(heading);f.ROSE=heading;f.REFERENCE='HDG '..ref end
    local bug=s.headingBug
    if bug then
        f.SELECTED_HDG=string.format('HDG %03d%s',bug.deg,bug.ref)
        local bugRef=bug.ref=='M'and magnetic or bug.ref=='G'and grid or nil
        if bugRef then f.BUG_VALID=1;f.BUG_ANGLE=-signed(math.rad(bug.deg)-bugRef)end
    end
    local target=s.route[s.selected];if not target then return f end
    f.DEST=string.format('%03d %s',s.selected,target.label:sub(1,10))
    if not(coord(own.x)and coord(own.z)and coord(target.x)and coord(target.z))then return f end
    local dx,dz=target.x-own.x,target.z-own.z;local distance=math.sqrt(dx*dx+dz*dz)
    local steering=math.atan2(dz,dx);local label='BRG'
    if f.MODE=='COURSE'then
        local a=s.previousPlanPoint and s:previousPlanPoint()
        if not a then return f end
        dx,dz=target.x-a.x,target.z-a.z;local length=math.sqrt(dx*dx+dz*dz)
        if length<=1 then return f end
        steering=math.atan2(dz,dx);label='CRS'
        local error=(dx*(own.z-a.z)-dz*(own.x-a.x))/length
        local along=((own.x-a.x)*dx+(own.z-a.z)*dz)/length
        f.CDI_VALID=1;f.CDI=math.max(-1,math.min(1,-error/M.CDI_FULL_SCALE_M))
        f.TO_FROM=along>length and'FROM'or'TO';f.OFFSCALE=math.abs(error)>M.CDI_FULL_SCALE_M and'OFFSCALE'or''
    else f.TO_FROM='DIRECT'end
    if not grid or distance<1 then f.CDI_VALID=0;return f end
    f.NAV_VALID=1;f.POINTER=-signed(steering-grid)
    local bearing=magnetic and steering+signed(magnetic-grid)or steering
    f.COURSE=string.format('%s %03d%s',label,degrees(bearing),ref)
    return f
end
function M.adjustBug(s,own,delta)
    local f=M.frame(s,own)
    if f.HEADING_VALID~=1 then return false,'HEADING UNAVAILABLE'end
    local ref=f.REFERENCE:sub(-1)
    local old=s.headingBug
    s.headingBug={deg=((old and old.ref==ref and old.deg or f.HEADING_NUM)+delta)%360,ref=ref}
    return true
end
return M
