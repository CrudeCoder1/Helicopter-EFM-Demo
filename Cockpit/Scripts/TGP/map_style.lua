-- Physical MFD layout. Both map axes use ONE metric unit: never stretch a rose
-- or a geographical vector to the screen's separate horizontal/vertical sizes.
return function(w,h)
    local s={width=w,height=h,mapTop=h*.66,mapBottom=-h*.66}
    s.unit=s.mapTop/.94
    s.box={-w*.96/s.unit,w*.96/s.unit,s.mapBottom/s.unit,s.mapTop/s.unit}
    s.enrouteOrigin=-.60
    s.stroke=.00085
    s.bold=.00024
    s.fonts={
        readout={.0125,.0082,0,0},heading={.015,.0104,0,0},
        caption={.0075,.0050,0,0},time={.0110,.0072,0,0},
        map={s.unit*.15,s.unit*.115,0,0},compass={.0098,.0074,0,0},
        footer={.0090,.0055,0,0},panel={.0078,.0052,0,0},
    }
    return s
end
