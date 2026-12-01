-- Optional exterior store/station declaration, installed for user fit tuning.
-- Does not implement mounted-state avionics gating or live store animation.
local M={}

function M.loadout(config)
    assert(config.station==7 and config.clsid and config.shape)
    -- A weapon-system store, using the non-firing category of stock targeting
    -- pods. The entire saddle/turret belongs to this loadout, not the aircraft.
    return {
        category=CAT_PODS,CLSID=config.clsid,attribute={4,15,44,WSTYPE_PLACEHOLDER},
        Count=1,Weight=config.mass.turret_kg+config.mass.mount_and_wiring_kg,
        Cx_pil=config.provisional_Cx_pil,displayName=_(config.display_name),
        Picture='AH6LMX15D_Chin_loadout.png',
        shape_table_data={{file=config.shape,username=config.shape,index=WSTYPE_PLACEHOLDER,life=1,fire={0,1}}},
        Elements={{ShapeName=config.shape}},
        -- No gun_mounts, launchers, donor targeting device or invented weapon.
        -- This loadout declaration does NOT implement the pod's video/laser.
    }
end

function M.addStation(aircraft,config)
    assert(type(aircraft)=='table'and type(aircraft.Pylons)=='table')
    assert(config.station==7 and #aircraft.Pylons==6,'Do not reorder or overwrite existing stations')
    local p=config.provisional_mount_aircraft_m
    assert(type(p)=='table'and #p==3)
    aircraft.Pylons[7]=pylon(7,0,p[1],p[2],p[3],
        {DisplayName='TGP',use_full_connector_position=false},
        {{CLSID='<CLEAN>'},{CLSID=config.clsid}})
    -- Explicit clean choice: no shape, aircraft visibility argument or negative
    -- mass adjustment. The mount/saddle are included in the removable store.
    -- No changes to Aux, Plank, armament defaults, gun triggers or release code.
    -- Non-jettison behavior and mass/CG accounting remain runtime test gates.
end

return M
