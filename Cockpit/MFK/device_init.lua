creators={};indicators={};MainPanel=nil
if not dofile(LockOn_Options.script_path..'scope.lua').allowed()then return end
MainPanel={'ccMainPanel',LockOn_Options.script_path..'mainpanel_init.lua'}
creators[1]={'avLuaDevice',LockOn_Options.script_path..'device.lua'}
