-- SPDX-License-Identifier: GPL-3.0-only
-- DCS owns avIntercom. No microphone/VOIP API is connected by this script.
GUI={}
log.write('AH6L_STOCK_RADIO',log.INFO or 3,'phase=intercom_script_loaded status=DEFERRED_UNTIL_UPDATE')
function post_initialize()
    log.write('AH6L_STOCK_RADIO',log.INFO or 3,'phase=intercom_post_initialize status=DEFERRED_UNTIL_UPDATE')
end
function SetCommand()end
need_to_be_closed=false
