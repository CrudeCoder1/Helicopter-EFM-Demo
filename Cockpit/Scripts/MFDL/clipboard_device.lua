-- Candidate-only native clipboard handoff; no disk/OS access or text evaluation.
local clipboard=dofile(LockOn_Options.script_path..'Modern/clipboard.lua')
local clipboardEnabled=clipboard.enabled(get_plugin_option_value)
AH6L_CLIPBOARD_ENABLED=clipboardEnabled
local handles={};local sequence=0
local function param(key)
    if not handles[key]then handles[key]=get_param_handle('AH6L_CLIPBOARD_'..key)end
    return handles[key]
end
function AH6L_CLIPBOARD_CONTEXT(channel)
    if not clipboardEnabled or(channel~='MFK'and channel~='TNL')then return''end
    local token=param(channel..'_READY'):get()
    return type(token)=='string'and token or''
end
function AH6L_CLIPBOARD_DELIVER(channel,token,text)
    if type(text)~='string'or #text==0 or #text>clipboard.MAX_BYTES or text:find('%z')then return false end
    if token==''or AH6L_CLIPBOARD_CONTEXT(channel)~=token then return false end
    sequence=sequence+1
    param('TARGET'):set(channel);param('TOKEN'):set(token)
    -- Native param setters must never receive numeric-looking text strings.
    param('TEXT'):set('TEXT:'..text);param('SEQ'):set(sequence)
    return true
end
