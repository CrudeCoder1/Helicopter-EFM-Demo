-- Optional plain-text paste transport. No OS access, files, execution or STORE.
local M={MAX_BYTES=4096}
function M.enabled(reader)
    if type(reader)~='function'then return false end
    local ok,value=pcall(reader,'AH-6L','enableClipboard','local')
    return ok and value==true
end
function M.consumer(get,set,channel,ready,paste)
    local prefix='AH6L_CLIPBOARD_';local seen=get(prefix..'SEQ')
    local c={}
    function c:update()
        local token=ready()or'';set(prefix..channel..'_READY',token)
        local seq=get(prefix..'SEQ')
        if type(seq)~='number'or seq~=seq or seq%1~=0 or seq<0 or seq==seen then return end
        seen=seq -- Never replay a request after focus/power changes.
        if get(prefix..'TARGET')~=channel then return end
        local captured=get(prefix..'TOKEN')
        local payload=get(prefix..'TEXT')
        if get(prefix..'SEQ')~=seq or type(payload)~='string'or payload:sub(1,5)~='TEXT:'then return end
        set(prefix..'TEXT','TEXT:');set(prefix..'TOKEN','')
        if token==''or captured~=token then return end
        local text=payload:sub(6)
        if #text==0 or #text>M.MAX_BYTES or text:find('%z')then return end
        paste(text)
        set(prefix..channel..'_READY',ready()or'')
    end
    return c
end
return M
