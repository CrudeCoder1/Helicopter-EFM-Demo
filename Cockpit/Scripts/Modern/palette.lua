-- Conservative dark-display palette. State also uses shapes, patterns and text.
-- No red/green distinction is required to understand flight/navigation state.
return {
    black={0,0,0,255},white={255,255,255,255},menu={160,160,160,255},cyan={80,220,255,255},
    yellow={255,225,60,255},magenta={247,72,165,255}, -- Pilot-selected #F748A5; pale pink appeared grey.
    route={125,190,245,255},dim={125,145,160,255},warning={255,225,60,255}, -- Match pilot-approved CRS yellow #FFE13C.
    sky={0,105,175,255},ground={150,83,32,255},
    -- Alignment-page colour patches, not operational status indicators.
    red={255,70,70,255},green={70,255,120,255},blue={60,100,255,255},
}
