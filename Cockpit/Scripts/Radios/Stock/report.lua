-- SPDX-License-Identifier: GPL-3.0-only
-- Bounded startup receipts only, not an observer or automatic test controller.
return function(api)
    return function(phase,detail)
        local parts={'phase='..phase}
        if detail then parts[#parts+1]='detail='..detail end
        if phase:match('update_')then
            local ok,snapshot=pcall(api.snapshot)
            if ok and type(snapshot)=='table'then
                for _,key in ipairs({'status','version_gate','topology_observed','caller_id','receiver_id_upper_bound','all_registered',
                    'radio1_hz','radio2_hz','radio1_on','radio2_on','radio1_registry_index','radio2_registry_index',
                    'radio1_registry_matches','radio2_registry_matches','radio3_hz','radio3_on','radio3_registry_index','radio3_registry_matches','native_audio_validated'})do
                    parts[#parts+1]=key..'='..tostring(snapshot[key])
                end
                if snapshot.caller_id==19 then
                    local signals=api.read_signals()
                    for _,key in ipairs({'radio1_gain','radio2_gain','radio3_gain','radio1_knob','radio2_knob','radio3_knob','radio1_squelch','radio2_squelch','radio3_squelch'})do
                        parts[#parts+1]=key..'='..tostring(signals[key])
                    end
                end
            else parts[#parts+1]='status=SNAPSHOT_FAILED'end
        else parts[#parts+1]='status=DEFERRED_UNTIL_UPDATE'end
        log.write('AH6L_STOCK_RADIO',log.INFO or 3,table.concat(parts,' '))
    end
end
