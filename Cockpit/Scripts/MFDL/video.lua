-- SPDX-License-Identifier: GPL-3.0-only
-- Fill the physical aperture without stretching; centre-crop the source frame.
-- No header/footer masks or reserved softkey bays: labels overlay the video.
return function(w,h,add)
    for channel,aspect in ipairs({16/9,5/4})do
        local viewport=w/h;local u,v=1,1
        if aspect>viewport then u=viewport/aspect else v=aspect/viewport end
        local left,right=(1-u)/2,(1+u)/2;local top,bottom=(1-v)/2,(1+v)/2
        local image=CreateElement'ceTexPoly';image.name='TGP_live_scene_'..channel;image.material='render_target_1'
        image.vertices={{-w,h},{w,h},{w,-h},{-w,-h}};image.indices={0,1,2,0,2,3}
        image.tex_coords={{left,top},{right,top},{right,bottom},{left,bottom}}
        image.element_params={'AH6LCAMERA_SENSOR_CHANNEL'}
        image.controllers={{'parameter_in_range',0,channel-1.4,channel-.6}}
        add(image)
    end
end
