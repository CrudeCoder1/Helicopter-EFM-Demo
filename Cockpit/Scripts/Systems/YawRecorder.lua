-- Independent read-only recorder: existing Debug Readout toggle/marker control it.
-- Never dispatches commands, changes the FM or overwrites a prior capture.
local channels=dofile(LockOn_Options.script_path.."Systems/YawChannels.lua")
local EngineStatusRecorder=dofile(LockOn_Options.script_path.."Systems/EngineStatusRecorder.lua")
local engineStatus=EngineStatusRecorder.new(get_param_handle)
local lfs=require("lfs")
local enable=get_param_handle("AH6L_YAW_RECORD_ENABLE")
local mark=get_param_handle("AH6L_YAW_RECORD_MARK")
local revision=get_param_handle("FM_PHYSICS_REVISION")
local sequence=get_param_handle("AH6L_YAW_SEQ")
local handles={}
local header={"lua_time_s","physics_revision","marker_id","marker_delta"}
for i,c in ipairs(channels) do
 handles[i]=get_param_handle("AH6L_YAW_"..c[2]);header[#header+1]=c[1]
end
for _,name in ipairs(EngineStatusRecorder.headers) do header[#header+1]=name end
local maxRows=15000 -- five minutes at requested 50 Hz; save parts to bound memory
local active,failed=false,false
local rows={}
local lastSequence,lastClock,lastMark=0,nil,0
local stamp=""
local serial=0
make_default_activity(.02)
need_to_be_closed=false
local function finite(v) return type(v)=="number" and v==v and v~=math.huge and v~=-math.huge end
local function message(text)
 if log and log.write then pcall(log.write,"AH6L_YAW_RECORDER",log.INFO,text) end
 if print_message_to_user then print_message_to_user("AH-6L yaw recorder: "..text,5) end
end
local function savePart()
 if #rows==0 then return true end
 local path
 repeat
  serial=serial+1
  path=lfs.writedir().."Logs/AH6L_Yaw_"..stamp..string.format("_%04d.csv",serial)
 until not lfs.attributes(path)
 local file,err=io.open(path,"wb") -- exact bytes; no Windows text-mode newline translation
 if not file then failed=true;message("SAVE FAILED: "..tostring(err));return false end
 local headerText=table.concat(header,",").."\n"
 local stage="header write"
 local ok,why=pcall(function()
  -- DCS file APIs need not return a file/true on success. Check explicit error
  -- strings, then verify persisted bytes, rather than assert(write/flush/close).
  local _,reason=file:write(headerText);assert(type(reason)~="string",reason)
  stage="payload write"
  for first=1,#rows,128 do
   local _,reason=file:write(table.concat(rows,"",first,math.min(#rows,first+127)))
   assert(type(reason)~="string",reason)
  end
  stage="flush"
  if file.flush then local _,reason=file:flush();assert(type(reason)~="string",reason) end
 end)
 local closed,closeResult,closeError=pcall(function()return file:close()end)
 if not ok or not closed or type(closeError)=="string" then
  failed=true;message("SAVE FAILED at "..stage.."; buffered data retained: "..tostring(why or closeError or closeResult));return false
 end
 stage="read-back verification"
 local checked,verification=pcall(function()
  local saved,reason=io.open(path,"rb");assert(saved,reason)
  local readOk,readError=pcall(function()
   assert(saved:read(#headerText)==headerText,"saved header differs")
   for first=1,#rows,128 do
    local expected=table.concat(rows,"",first,math.min(#rows,first+127))
    assert(saved:read(#expected)==expected,"saved payload differs at row "..first)
   end
   local extra=saved:read(1)
   assert(extra==nil or extra=="","unexpected bytes after capture")
  end)
  pcall(function()saved:close()end)
  assert(readOk,readError)
 end)
 if not checked then
  failed=true;message("SAVE FAILED at "..stage.."; buffered data retained: "..tostring(verification));return false
 end
 rows={};failed=false;message("saved "..path)
 return true
end
local function begin()
 if #rows>0 and not savePart() then active=true;return false end
 rows={};failed=false;active=true
 stamp=os.date("!%Y%m%dT%H%M%SZ")
 lastSequence=sequence:get();lastClock=nil;lastMark=mark:get() or 0
 message("ON (50 Hz requested; stop Debug Readout to save)")
 return true
end
function update()
 local on=(enable:get() or 0)>.5
 if not on then
  if active then savePart();active=false end
  return
 end
 if not active and not begin() then return end
 if failed then return end
 local seq=sequence:get()
 if not finite(seq) or seq<=0 or seq==lastSequence then return end
 local values={get_model_time(),revision:get(),mark:get() or 0,0}
 local complete=true
 for i,h in ipairs(handles) do
  local v=h:get();if not finite(v) then complete=false;break end
  values[i+4]=v
 end
 if not complete or sequence:get()~=seq then return end
 if values[5]~=1 or values[6]~=seq then return end -- schema and native sequence
 local clock=values[7]
 if lastClock and clock<=lastClock then
  if clock==lastClock then return end
  if not savePart() then return end
  lastMark=values[3] -- new native clock/aircraft segment, not a negative marker delta
 end
 -- Engine fields are read-only cockpit-time samples, not native observer fields.
 -- Invalid/missing health marks this block invalid without dropping the aero row.
 for _,value in ipairs(engineStatus:read(values[1])) do values[#values+1]=value end
 if sequence:get()~=seq then return end
 values[4]=math.max(0,values[3]-lastMark)
 local observedMark=values[3]
 for i,v in ipairs(values) do
  if not finite(v) then return end
  values[i]=string.format("%.12g",v)
 end
 rows[#rows+1]=table.concat(values,",").."\n"
 lastSequence=seq;lastClock=clock;lastMark=observedMark
 if #rows>=maxRows then savePart() end
end
function release()
 if active or #rows>0 then savePart() end
 active=false
end
