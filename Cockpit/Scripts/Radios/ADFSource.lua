-- SPDX-License-Identifier: GPL-3.0-only
-- Select metadata only; never pick a radio based on which one has reception.
return function(get)
    local df182,df210=get('ARC182_DF_SELECTED')>.5,get('ARC210_DF_SELECTED')>.5
    local use210=df210 and(not df182 or get('AH6L_ICS_SELECTED_DEVICE')==24)
    return use210 and 24 or 18,df182 or df210,use210 and'ARC210_'or'ARC182_'
end
