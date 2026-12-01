-- Read-only snapshot from the same native weapon device that owns release.
-- No guessed receiver codes, mission-loadout fallback or new weapon commands.
local M={}
local names={['{AH6L_M134}']='M134',['{AH6LGAU-19}']='GAU-19',
    OH58D_AGM_114_L='AGM-114K',OH58D_AGM_114_R='AGM-114K',
    OH58D_AGM_114_L1='AGM-114K',OH58D_AGM_114_R1='AGM-114K',
    OH58D_FIM_92_L='FIM-92',OH58D_FIM_92_R='FIM-92',
    ['{M260_APKWS_M151}']='APKWS',
    ['{A021F29D-18AB-4d3e-985C-FC9C60E35E9E}']='M151',
    ['{4F977A2A-CD25-44df-90EF-164BFA2AE72F}']='MK156',
    ['{FD90A1DC-9147-49FA-BF56-CB83EF0BD32B}']='M151'}
local function count(v)return type(v)=='number'and v==v and v>=0 and v<1000000 and v%1==0 end
function M.new(dev,set,types,legacy,releaseType)
    return function(g)
        set('READY',0)
        set('POWER',g.power and 1 or 0);set('MASTER',g.arm and 1 or 0)
        set('DC',g.dc and 1 or 0);set('SELECTOR',g.selector)
        set('MODE',(g.ripple and 'RIPPLE / 'or'SINGLE / ')..(g.pair and'PAIR'or'ALTERNATE'))
        for i,station in ipairs({0,1,4,5})do
            local p='S'..i..'_';local ok,info=pcall(function()return dev:get_station_info(station)end)
            local valid=ok and type(info)=='table'and type(info.weapon)=='table'and count(info.count)
            local kind=valid and info.weapon.level2;local id=valid and info.CLSID or''
            local label=names[id]
            if valid and kind==types.missile and info.weapon.level3==types.asMissile and info.weapon.level4==types.hellfire then label='AGM-114K'end
            if type(id)=='string'and id:find('AH6L_GIAT_M621_',1,true)then label='GIAT M621'
            elseif type(id)=='string'and id:find('AH6L_FN_HMP400',1,true)then label='HMP400'end
            if not label and valid then
                label=kind==types.shell and'GUN'or kind==types.rocket and'ROCKET'or kind==types.missile and'MISSILE'or info.count==0 and'EMPTY'or'TYPE N/A'
            end
            local left=i<=2;local side=left and g.left or g.right
            local gun=valid and kind==types.shell and not legacy[id]
            local projectile=valid and(station==0 or station==5)and releaseType(station,true)~=nil
            local selected=left and g.selector<=0 or not left and g.selector>=0
            local active=valid and info.count>0 and g.power and g.arm and g.dc and side.power
                and((gun and side.normal)or(projectile and side.arm and selected))
            set(p..'TYPE',label or'DATA N/A');set(p..'COUNT',valid and info.count or 0)
            set(p..'VALID',valid and 1 or 0);set(p..'ACTIVE',active and 1 or 0)
        end
        for i,side in ipairs({g.left,g.right})do
            set('SIDE'..i,(side.power and'PWR ON'or'PWR OFF')..' / '..(side.arm and'ARM'or'SAFE')..' / '..(side.normal and'NORM'or'CLEAR'))
        end
        set('READY',1)
    end
end
return M
