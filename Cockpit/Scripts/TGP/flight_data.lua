-- Pure AH-6L presentation conversions, not a flight/engine model. All inputs
-- are read-only cockpit publications/base sensors. Missing/invalid -> dashes.
local M={}
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
local function bounded(v,a,b)return finite(v)and v>=a and v<=b end
local function clamp(v,a,b)return math.max(a,math.min(b,v))end
local function text(v,format,fallback)return finite(v)and string.format(format,v)or(fallback or'---')end
function M.frame(v)
    local power=finite(v.dc)and v.dc>18
    local efm=power and finite(v.revision)and v.revision>0
    local f={POWER=power and 1 or 0,ATT_VALID=0,IAS_VALID=0,ALT_VALID=0,RA_VALID=0,HDG_VALID=0,
        TRQ_VALID=0,TOT_VALID=0,N1_VALID=0,N2_VALID=0,NR_VALID=0,
        TRQ_RED=0,TOT_RED=0,N1_RED=0,N2_RED=0,NR_RED=0,
        ROLL=0,HORIZON_Y=0,IAS_ANGLE=0,ALT_ANGLE=0,HDG_RAD=0,VS_ANGLE=0,IAS_NUM=0,ALT_NUM=0,RA_NUM=0,
        TRQ_BAR=0,TOT_BAR=0,N1_BAR=0,N2_BAR=0,NR_BAR=0,IAS='--- KT',ALT='----- FT',HDG='--- M',
        RA='RA ---- FT',BARO='BARO ----- FT',VS='V/S ---- FPM',GS='GS --- KT',TRQ='--- PSI',TOT='--- C',
        N1='--- %',N2='N2 --- %',NR='NR --- %',FUEL='--- LB',TANKS='MAIN ---  AFT ---',
        TRQ_SHORT='---',TOT_SHORT='---',N1_SHORT='---',ALERT=power and 'DATA UNAVAILABLE'or'NO DC POWER'}
    if not power then return f end
    if bounded(v.pitch,-math.pi/2-.01,math.pi/2+.01)and finite(v.roll)then
        f.ATT_VALID=1;f.ROLL=(v.roll+math.pi)%(2*math.pi)-math.pi
        f.HORIZON_Y=-math.deg(v.pitch)*.00085
    end
    if bounded(v.ias,0,250)then
        local knots=v.ias*1.94384449
        f.IAS_VALID=1;f.IAS_NUM=knots;f.IAS=text(knots,'%.0f KT');f.IAS_ANGLE=-math.rad(-150+clamp(knots/160,0,1)*300)
    end
    if efm and bounded(v.alt,-1000,99999.999)then
        -- The existing cockpit publishes adjusted altitude modulo 100,000 ft.
        -- Resolve its wrap nearest to DCS barometric altitude, without inventing
        -- a second pressure setting (important for below-sea-level airfields).
        local alt=v.alt
        local baroValid=bounded(v.baro,-5000,50000)
        if baroValid then alt=alt+100000*math.floor((v.baro*3.2808399-alt)/100000+.5)end
        if (baroValid or alt<50000)and bounded(alt,-5000,99999.999)then
            f.ALT_VALID=1;f.ALT_NUM=alt;f.ALT=text(alt,'%.0f FT');f.ALT_ANGLE=-2*math.pi*(alt%1000)/1000
            f.BARO=text(alt,'BARO %.0f FT')
        end
    end
    if finite(v.heading)then
        f.HDG_VALID=1;f.HDG_RAD=v.heading%(2*math.pi)
        f.HDG=string.format('%03d M',math.floor(math.deg(f.HDG_RAD)+.5)%360)
    end
    if bounded(v.vs,-150,150)then
        local vs=v.vs*196.850394;f.VS=text(vs,'V/S %+.0f FPM');f.VS_ANGLE=clamp(vs/2000,-1,1)*1.1
    end
    if finite(v.vx)and finite(v.vz)then f.GS=text(math.sqrt(v.vx*v.vx+v.vz*v.vz)*1.94384449,'GS %.0f KT')end
    if f.ATT_VALID==1 and math.abs(math.deg(v.pitch))<35 and math.abs(math.deg(v.roll))<45 and bounded(v.ralt,0,460)then
        local feet=v.ralt*3.2808399-5
        if feet<=1500 then
            -- Preserve the existing range, attitude and five-foot offset rules.
            -- Numeric publication lets the larger readout use a native-safe
            -- numeric format; invalid RA never substitutes barometric altitude.
            f.RA_VALID=1;f.RA_NUM=math.max(0,feet);f.RA=text(f.RA_NUM,'RA %.0f FT')
        end
    end
    if efm then
        if bounded(v.trq,-5,200)then f.TRQ_VALID=1;f.TRQ=text(v.trq,'%.1f PSI');f.TRQ_SHORT=text(v.trq,'%.1fP');f.TRQ_BAR=clamp(v.trq/70,0,1)end
        if bounded(v.tot,-100,1500)then f.TOT_VALID=1;f.TOT=text(v.tot,'%.0f C');f.TOT_SHORT=text(v.tot,'%.0fC');f.TOT_BAR=clamp(v.tot/1000,0,1)end
        if bounded(v.n1,0,200)then f.N1_VALID=1;f.N1=text(v.n1,'%.1f %%');f.N1_SHORT=text(v.n1,'%.1f%%');f.N1_BAR=clamp(v.n1/110,0,1)end
        if bounded(v.n2,0,200)then f.N2_VALID=1;f.N2=text(v.n2,'N2 %.1f %%');f.N2_BAR=clamp(v.n2/120,0,1)end
        if bounded(v.nr,0,200)then f.NR_VALID=1;f.NR=text(v.nr,'NR %.1f %%');f.NR_BAR=clamp(v.nr/120,0,1)end
        -- Mirror the ORIGINAL VIDS's currently published coloured segments,
        -- not different EFM advisory limits. Bounds include the original 0.1%
        -- controller tolerance. VIDS test mode is also a colour test, never a
        -- replacement for the MFD's actual numerical/engine/rotor data.
        local test=bounded(v.vidsMode,.9,1.1)
        f.TRQ_RED=f.TRQ_VALID==1 and bounded(v.vidsTrq,64,2000)and 1 or 0
        f.TOT_RED=f.TOT_VALID==1 and bounded(v.vidsTot,test and 825 or 925,2000)and 1 or 0
        f.N2_RED=f.N2_VALID==1 and(bounded(v.vidsN2,9.9,test and 889 or 96)or bounded(v.vidsN2,106.9,130))and 1 or 0
        f.NR_RED=f.NR_VALID==1 and(bounded(v.vidsNr,9.9,test and 889 or 87)or bounded(v.vidsNr,106.9,130))and 1 or 0
        -- N1 has no VIDS channel; use its existing aircraft limit publication.
        f.N1_RED=f.N1_VALID==1 and finite(v.n1High)and v.n1High>.5 and 1 or 0
        if bounded(v.main,0,1000)and bounded(v.aft,0,1000)then
            f.FUEL=text(v.main+v.aft,'%.0f LB');f.TANKS=string.format('M %.0f  A %.0f LB',v.main,v.aft)
        end
    end
    f.ALERT=not efm and 'ENG DATA'or''
    -- MFD rotor alerts use the accepted 98..105% band (inclusive). Other
    -- annunciations still mirror EFM flags; VIDS colours/aircraft limits stay unchanged.
    local rotorAlerts={nrLow=f.NR_VALID==1 and v.nr<98,nrHigh=f.NR_VALID==1 and v.nr>105}
    for _,alert in ipairs({{'engOut','ENGINE OUT'},{'nrLow','LOW ROTOR RPM'},{'nrHigh','ROTOR RPM HIGH'},
        {'totMax','TOT LIMIT'},{'trqMax','TORQUE LIMIT'}})do
        local active=rotorAlerts[alert[1]]
        if active==nil then active=finite(v[alert[1]])and v[alert[1]]>.5 end
        if efm and active then f.ALERT=alert[2];break end
    end
    return f
end
return M
