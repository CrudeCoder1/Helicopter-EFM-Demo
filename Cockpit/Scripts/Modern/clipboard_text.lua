-- Bounded clipboard-to-field conversion. Never evaluates text or writes points.
local M={}
local function trim(s)return(s:gsub('^%s+',''):gsub('%s+$',''))end
function M.clean(text)
    if type(text)~='string'or #text==0 or #text>4096 or text:find('%z')then return nil,'CLIPBOARD TEXT INVALID'end
    -- Clipboard UI spacing/punctuation is not necessarily ASCII. Normalize only
    -- reviewed separators; other non-ASCII/control data still fails atomically.
    for _,space in ipairs({'\194\160','\226\128\175','\226\128\137','\226\128\135'})do text=text:gsub(space,' ')end
    text=text:gsub('\194\176',' '):gsub('\226\128\178',"'"):gsub('\226\128\179','"')
        :gsub('\226\128\152',"'"):gsub('\226\128\153',"'"):gsub('\226\128\156','"'):gsub('\226\128\157','"')
    if text:find('[\128-\255]')or text:find('[\1-\8\11\12\14-\31\127]')then return nil,'CLIPBOARD CHARACTER UNSUPPORTED'end
    return trim(text:upper())
end
local function angle(parts,hemisphere,axis)
    parts=trim(parts:gsub("['\"]",' '));local words={}
    for word in parts:gmatch('%S+')do
        if not word:match('^%d+%.?%d*$')then return end
        words[#words+1]=word
    end
    if #words<1 or #words>3 then return end
    local maxDegrees=axis=='lat'and 2 or 3
    local function whole(word)return word and word:match('^%d+$')end
    local function integerDigits(word)return word:match('^(%d+)')end
    local function degrees(word)return whole(word)and #word<=maxDegrees end
    local function compact(word,tail)
        local digits=integerDigits(word);local count=#digits-tail
        -- DDM = DDMM.mmm / DDDMM.mmm; DMS = DDMMSS.ss / DDDMMSS.ss.
        -- Longitude degrees may be two or three digits, including a leading 0.
        if count~=2 and not(axis=='lon'and count==3)then return end
        local d=tonumber(word:sub(1,count))
        if tail==2 then return d,tonumber(word:sub(count+1))end
        return d,tonumber(word:sub(count+1,count+2)),tonumber(word:sub(count+3))
    end
    local d,m,s,n
    if #words==1 then
        local digits=integerDigits(words[1])
        if #digits<=maxDegrees then d=tonumber(words[1]);n=1
        else
            d,m=compact(words[1],2);n=2
            if not d then d,m,s=compact(words[1],4);n=3 end
        end
    elseif #words==2 then
        if degrees(words[1])then
            d=tonumber(words[1]);local digits=integerDigits(words[2])
            if #digits<=2 then m=tonumber(words[2]);n=2
            elseif #digits==4 then m=tonumber(words[2]:sub(1,2));s=tonumber(words[2]:sub(3));n=3 end
        elseif whole(words[1])and #integerDigits(words[2])<=2 then
            d,m=compact(words[1],2);s=tonumber(words[2]);n=3
        end
    elseif degrees(words[1])and whole(words[2])and #words[2]<=2 and #integerDigits(words[3])<=2 then
        d,m,s=tonumber(words[1]),tonumber(words[2]),tonumber(words[3]);n=3
    end
    if not d or not n or n>=2 and not m or n==3 and not s then return end
    m,s=m or 0,s or 0
    if n>1 and d%1~=0 or n>2 and m%1~=0 or m>=60 or s>=60 then return end
    local value=d+m/60+s/3600;local limit=axis=='lat'and 89.9 or 180
    if value>limit then return end
    return(hemisphere=='S'or hemisphere=='W')and-value or value,n
end
function M.coordinate(text,axis)
    local cleaned,err=M.clean(text);if not cleaned then return nil,err end
    if axis~='lat'and axis~='lon'then return nil,'INVALID COORDINATE AXIS'end
    local hemi=axis=='lat'and'NS'or'EW';local best,score,found
    local function accept(h,parts)
        found=true
        local value,n=angle(parts,h,axis)
        if value==nil then return false,'INVALID '..axis:upper()..' IN CLIPBOARD'end
        if best and math.abs(value-best)>.001 then return false,'CONFLICTING CLIPBOARD COORDINATES'end
        if not score or n>score then best,score=value,n end
        return true
    end
    for line in (cleaned..'\n'):gmatch('([^\r\n]+)')do
        -- UTM's N/S denotes a grid hemisphere, not another latitude in the
        -- same F10 block. Do not mistake labelled grid records for LL text.
        if not line:match('^%s*UTM%f[^%a]')and not line:match('^%s*MGRS%f[^%a]')then
            local prefix,markers,parsed=false,0,0
            for h in line:gmatch('%f[%a]([NSEW])%f[^%a]')do
                if hemi:find(h,1,true)then markers=markers+1;found=true end
            end
            for h,parts,ending in line:gmatch('%f[%a]([NSEW])%f[^%a]%s*(%d[%d%.%s\'\"]*)()')do
                prefix=true
                if hemi:find(h,1,true)then
                    -- Do not silently accept the numeric prefix of malformed text.
                    local nextChar=line:sub(ending,ending)
                    if nextChar~=''and not line:sub(ending):match('^[NSEW]%s*%d')then
                        return nil,'INVALID '..axis:upper()..' IN CLIPBOARD',true
                    end
                    local ok,message=accept(h,parts);if not ok then return nil,message,true end
                    parsed=parsed+1
                end
            end
            -- Retain the earlier standalone suffix form, without confusing a
            -- prefix pair (N ... E ...) with a suffix-labelled coordinate.
            if not prefix then
                local parts,h=line:match('^%s*(%d[%d%.%s\'\"]*)%s*(['..hemi..'])%s*$')
                if h then
                    local ok,message=accept(h,parts);if not ok then return nil,message,true end
                    parsed=parsed+1
                end
            end
            if markers>parsed then return nil,'INVALID '..axis:upper()..' IN CLIPBOARD',true end
        end
    end
    if best~=nil then return best,nil,true end
    if cleaned:match('^%-?%d+%.?%d*$')or cleaned:match('^%-?%.%d+$')then
        local value=tonumber(cleaned);local limit=axis=='lat'and 89.9 or 180
        if value and math.abs(value)<=limit then return value,nil,false end
    end
    return nil,'NO VALID '..axis:upper()..' IN CLIPBOARD',found==true
end
function M.field(field,text,mode,Coordinates)
    local cleaned,err=M.clean(text);if not cleaned then return nil,err end
    if field==2 or field==3 then
        -- Preserve ordinary character-by-character decimal editing. Convert only
        -- explicitly hemisphere-labelled copied DDM/DMS/F10 text.
        if cleaned:match('^[%d%.%-]+$')then return cleaned end
        local value,message=M.coordinate(cleaned,field==2 and'lat'or'lon')
        if value==nil then return nil,message end
        return(string.format('%.7f',value):gsub('0+$',''):gsub('%.$',''))
    elseif field==5 and Coordinates then
        local parse=mode=='UTM'and Coordinates.parseUTM or Coordinates.parseMGRS
        local function grid(line)
            local candidate=trim(line:gsub('^%s*'..mode..'%s*:?%s*',''))
            -- Validate separated E/N precision BEFORE removing whitespace.
            if parse(candidate)then return mode=='MGRS'and candidate:gsub('%s+','')or candidate end
        end
        for line in (cleaned..'\n'):gmatch('([^\r\n]+)')do
            local candidate=grid(line);if candidate then return candidate end
        end
        local candidate=grid(cleaned);if candidate then return candidate end
        return nil,'NO VALID '..tostring(mode)..' IN CLIPBOARD'
    end
    return cleaned
end
return M
