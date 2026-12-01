-- SPDX-License-Identifier: GPL-3.0-only
-- Frequency-selected AM/FM; the low AM segment provides VOR voice reception only.
local M={}
function M.channel(hz)
    if type(hz)~='number'or hz~=hz or math.abs(hz)==math.huge then return nil end
    local channel=math.floor(hz/25000+.5)*25000
    if math.abs(channel-hz)>1 then return nil end
    if channel>=30e6 and channel<=87.975e6 then return channel,1,true end
    if channel>=108e6 and channel<=151.975e6 then return channel,0,channel>=116e6 end
    return nil
end
return M
