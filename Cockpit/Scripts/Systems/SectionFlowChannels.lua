-- Observer-only 0.1 s windows, not instantaneous blade samples.
local channels = {
    {'section_flow_time_s','SECTION_FLOW_TIME'},
    {'section_flow_sequence','SECTION_FLOW_SEQUENCE'},
    {'section_flow_ready','SECTION_FLOW_READY'},
}
local metrics = {
    {'min_aoa_deg','MIN_AOA'}, {'max_aoa_deg','MAX_AOA'},
    {'mean_speed_fts','MEAN_SPEED'}, {'max_abs_rate_dps','MAX_RATE'},
    {'valid_fraction','VALID_FRACTION'}, {'reverse_fraction','REVERSE_FRACTION'},
    {'rate_valid_fraction','RATE_VALID_FRACTION'},
}
for station=0,7 do
    for _, metric in ipairs(metrics) do
        channels[#channels+1] = {'section_'..station..'_'..metric[1], 'SECTION_FLOW_'..station..'_'..metric[2]}
    end
end
return channels
